# syntax=docker/dockerfile:1

# Exact versions resolved from the `devEngines` ranges in package.json.
ARG NODE_VERSION
ARG PNPM_VERSION

# using alpine base image to avoid `sharp` memory leaks.
# @see https://sharp.pixelplumbing.com/install#linux-memory-allocator

# base
FROM node:${NODE_VERSION:?required}-alpine AS base

ARG PNPM_VERSION

RUN npm install --global "pnpm@${PNPM_VERSION:?required}"

RUN mkdir /app && chown -R node:node /app
WORKDIR /app

USER node

COPY --chown=node:node package.json pnpm-lock.yaml pnpm-workspace.yaml ./

# Node.js is provided by the base image.
ENV PNPM_CONFIG_RUNTIME=false

RUN pnpm fetch --prod
RUN pnpm install --frozen-lockfile --ignore-scripts --offline --prod

# build
FROM base AS build

RUN pnpm fetch --dev
RUN pnpm install --frozen-lockfile --offline

# This also imports the Astro cache when it is present; a cold build needs none.
COPY --chown=node:node ./ ./

ARG PUBLIC_APP_BASE_PATH
ARG PUBLIC_APP_BASE_URL
ARG PUBLIC_BOTS
ARG PUBLIC_GOOGLE_SITE_VERIFICATION
ARG PUBLIC_KEYSTATIC_GITHUB_APP_SLUG
ARG PUBLIC_KEYSTATIC_GITHUB_REPO_NAME
ARG PUBLIC_KEYSTATIC_GITHUB_REPO_OWNER
ARG PUBLIC_KEYSTATIC_MODE
ARG PUBLIC_MATOMO_BASE_URL
ARG PUBLIC_MATOMO_ID
ARG PUBLIC_REDMINE_ID

# disable validation for runtime environment variables
ENV ENV_VALIDATION=public

ENV NODE_ENV=production

RUN --mount=type=secret,id=KEYSTATIC_GITHUB_CLIENT_ID,env=KEYSTATIC_GITHUB_CLIENT_ID \
		--mount=type=secret,id=KEYSTATIC_GITHUB_CLIENT_SECRET,env=KEYSTATIC_GITHUB_CLIENT_SECRET \
		--mount=type=secret,id=KEYSTATIC_SECRET,env=KEYSTATIC_SECRET \
		pnpm run build

# Export build-generated assets separately so CI can persist the updated cache.
FROM scratch AS astro-cache

COPY --from=build /app/node_modules/.astro /

# serve
FROM node:${NODE_VERSION}-alpine AS serve

RUN mkdir /app && chown -R node:node /app
WORKDIR /app

USER node

COPY --from=base --chown=node:node /app/node_modules ./node_modules
COPY --from=build --chown=node:node /app/dist ./
# needed for registration form pdf
COPY --from=build --chown=node:node /app/public/assets/images/amc-logo.png ./public/assets/images/amc-logo.png

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=3000

EXPOSE 3000

CMD [ "node", "./server/entry.mjs" ]
