# syntax=docker/dockerfile:1.7
# Build for the cluster (x86_64) from an Apple Silicon Mac:
#   docker buildx build --platform linux/amd64 \
#     --build-arg CLOUDINARY_CLOUD_NAME=... \
#     --build-arg CLOUDINARY_API_KEY=... \
#     --build-arg CLOUDINARY_API_SECRET=... \
#     -t nexus-lan.keresifon.com/docker-hosted/akisok-site:<tag> --push .

FROM node:22-alpine AS deps
WORKDIR /app
RUN apk add --no-cache libc6-compat
COPY package.json package-lock.json ./
RUN npm ci

FROM node:22-alpine AS builder
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1 \
    NODE_OPTIONS=--max-old-space-size=4096
# Photos resolve during `next build` (`lib/images.ts`). Missing values fall back
# to local placeholders; pass the real Cloudinary trio for production images.
ARG CLOUDINARY_CLOUD_NAME
ARG CLOUDINARY_API_KEY
ARG CLOUDINARY_API_SECRET
ENV CLOUDINARY_CLOUD_NAME=$CLOUDINARY_CLOUD_NAME \
    CLOUDINARY_API_KEY=$CLOUDINARY_API_KEY \
    CLOUDINARY_API_SECRET=$CLOUDINARY_API_SECRET
RUN npm run build \
 && test -f .next/standalone/server.js

FROM node:22-alpine AS runner
# npm/yarn/corepack ship with the base image but are never used at runtime; their bundled deps
# (tar, cross-spawn, sigstore, ...) are what the censcan image scan flags. Drop them.
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
    /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-*
WORKDIR /app
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0
RUN addgroup -S -g 1001 nodejs && adduser -S -u 1001 -G nodejs nextjs
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static
COPY --from=builder --chown=nextjs:nodejs /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/content ./content
# Next.js writes image-optimizer and ISR output under .next at runtime.
# The COPYs above leave .next itself owned by root, so the app (uid 1001) couldn't create it.
RUN mkdir -p .next/cache .next/server/route-cache && chown -R nextjs:nodejs .next
USER 1001
EXPOSE 3000
CMD ["node", "server.js"]
