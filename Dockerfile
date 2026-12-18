# syntax=docker.io/docker/dockerfile:1

ARG NODE_VERSION
FROM node:${NODE_VERSION}-alpine AS base

ENV PNPM_HOME="/pnpm"
ENV PATH="$PNPM_HOME:$PATH"
RUN corepack enable
# Check https://github.com/nodejs/docker-node/tree/b4117f9333da4138b03a546ec926ef50a31506c3#nodealpine to understand why libc6-compat might be needed.
RUN apk add --no-cache libc6-compat


FROM base AS builder

WORKDIR /app
# package.json carries packageManager, which corepack needs to pick the pinned pnpm
COPY package.json pnpm-lock.yaml /app/
RUN pnpm fetch

# Next.js collects completely anonymous telemetry data about general usage.
# Learn more here: https://nextjs.org/telemetry
# We disable it in the Dockerfile to avoid telemetry collection during build.
ENV NEXT_TELEMETRY_DISABLED=1

COPY . /app
# Copy those not starting with NEXT_PUBLIC_ to .env. They are just to bypass the requirement of runtime env vars.
RUN grep -v '^NEXT_PUBLIC_' .env.example > .env
# Make sure .env.static exists
RUN [ -f .env.static ] || { echo 'Error: .env.static file is required but not found'; exit 1; }
RUN cat .env.static >> .env

RUN pnpm install --offline
RUN pnpm run build

# Production image, copy all the files and run next
FROM base AS runner
WORKDIR /app

ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1

COPY --from=builder /app/public ./public

# Automatically leverage output traces to reduce image size
# https://nextjs.org/docs/advanced-features/output-file-tracing
COPY --from=builder --chown=node:node /app/.next/standalone ./
COPY --from=builder --chown=node:node /app/.next/static ./.next/static

USER node

EXPOSE 3000

ENV PORT=3000

# server.js is created by next build from the standalone output
# https://nextjs.org/docs/pages/api-reference/config/next-config-js/output
ENV HOSTNAME="0.0.0.0"
CMD ["node", "server.js"]
