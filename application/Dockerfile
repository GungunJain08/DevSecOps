# Hardened multi-stage Dockerfile for UC08 Secure DevSecOps Pipeline
FROM node:26-alpine3.23 AS builder

WORKDIR /build

COPY package.json package-lock.json* ./
RUN if [ -f package-lock.json ]; then npm ci --omit=dev; else npm install --omit=dev; fi

COPY src/ ./src/

FROM node:26-alpine3.23 AS runtime

ENV NODE_ENV=production \
    PORT=3000

# Upgrade OS packages to patched versions, create unprivileged user/group, and remove build-time tools/headers not needed at runtime
RUN apk upgrade --no-cache \
    && addgroup -S appgroup && adduser -S appuser -G appgroup \
    && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
              /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
              /usr/local/include

WORKDIR /app

COPY --from=builder --chown=appuser:appgroup /build/node_modules ./node_modules
COPY --from=builder --chown=appuser:appgroup /build/package.json ./package.json
COPY --from=builder --chown=appuser:appgroup /build/src ./src

USER appuser

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:3000/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

CMD ["node", "src/server.js"]
