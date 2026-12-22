# syntax=docker/dockerfile:1

FROM node:24-slim AS builder

ARG NEXT_PUBLIC_API_BASE_URL=http://localhost:8001

ENV NEXT_PUBLIC_API_BASE_URL=$NEXT_PUBLIC_API_BASE_URL \
    NEXT_TELEMETRY_DISABLED=1

WORKDIR /app

COPY apps/web/package.json apps/web/package-lock.json ./
RUN npm ci --include=dev

COPY apps/web ./
RUN npm run build


FROM node:24-slim AS runner

ARG NEXT_PUBLIC_API_BASE_URL=http://localhost:8001

ENV NODE_ENV=production \
    NEXT_PUBLIC_API_BASE_URL=$NEXT_PUBLIC_API_BASE_URL \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME="0.0.0.0"

WORKDIR /app

# Remove bundled npm/corepack/yarn CLI tools unused by the standalone node server.
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack /opt/yarn* \
    /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack /usr/local/bin/yarn /usr/local/bin/yarnpkg

COPY --from=builder --chown=node:node /app/.next/standalone ./
COPY --from=builder --chown=node:node /app/.next/static ./.next/static
COPY --from=builder --chown=node:node /app/public ./public

USER node

EXPOSE 3000

CMD ["node", "server.js"]
