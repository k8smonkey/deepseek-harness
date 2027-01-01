# syntax=docker/dockerfile:1
# Production image for DeepSeek Harness Web (dsh web).
# Multi-stage: build compiles the whole pnpm workspace (lib + web bundle);
# runtime carries only the built tree + node_modules, as a non-root user.
# Everything stays local: no registry push, no external profile — the
# profile and agent workspace are local volumes (see docker-compose.yml).

ARG NODE_VERSION=24

# ---------- build ----------
FROM node:${NODE_VERSION}-bookworm-slim AS build
ENV PNPM_HOME=/pnpm COREPACK_ENABLE_DOWNLOAD_PROMPT=0
ENV PATH=${PNPM_HOME}:${PATH}
RUN corepack enable && corepack prepare pnpm@11.28.5 --activate \
    && apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates git python3 make g++ \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
# Manifests first for layer caching (pnpm install is the expensive step).
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY patches ./patches
COPY apps/cli/package.json apps/cli/package.json
COPY apps/web/package.json apps/web/package.json
COPY apps/desktop/package.json apps/desktop/package.json
COPY apps/desktop-host/package.json apps/desktop-host/package.json
COPY apps/desktop-publisher/package.json apps/desktop-publisher/package.json
COPY apps/plugin-market-generator/package.json apps/plugin-market-generator/package.json
COPY benchmarks/package.json benchmarks/package.json
COPY website/package.json website/package.json
COPY python/sdk-runtime/package.json python/sdk-runtime/package.json
COPY native/system/package.json native/system/package.json
# packages/*/*/package.json and vendor/* — glob copy in one layer below.
COPY packages ./packages
COPY vendor ./vendor
COPY native ./native
COPY scripts ./scripts
COPY tsconfig.json tsconfig.base.json tsconfig.base.client.json tsconfig.client.json tsconfig.host.json tsconfig.node.base.json ./
RUN pnpm install --frozen-lockfile --ignore-scripts=false
# Sources not needed for install (kept after it so the install layer caches).
# `pnpm build` stages docs from website/ and builds apps/cli + apps/web.
COPY apps ./apps
COPY website ./website
COPY benchmarks ./benchmarks
COPY python ./python
COPY snapshots ./snapshots
COPY docs ./docs
COPY tsdown.config.ts vitest.config.ts vitest.shared.ts vitest.web.config.ts vitest.e2e.config.ts vitest.expected.config.ts vitest.snapshot.config.ts vitest.bench.config.ts vitest.web-stress.config.ts vitest.web.perf.config.ts lefthook.yml Makefile ./
# Full production build: host + client libraries and the web bundle.
# The build embeds the source commit; there is no .git in the build context,
# so pass it as a build arg (build-and-up.sh sets it from git rev-parse HEAD).
ARG DSH_CLIENT_COMMIT_HASH=0000000
RUN DSH_CLIENT_COMMIT_HASH="$DSH_CLIENT_COMMIT_HASH" pnpm build

# ---------- runtime ----------
FROM node:${NODE_VERSION}-bookworm-slim AS runtime
ENV NODE_ENV=production \
    DSH_PROFILE=web \
    HOME=/home/dsh
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates git iproute2 \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 dsh && useradd --uid 10001 --gid dsh --create-home --home-dir /home/dsh dsh \
    && mkdir -p /data/profile /workspace && chown -R 10001:10001 /data /workspace /home/dsh
WORKDIR /app
COPY --from=build --chown=10001:10001 /app /app
# Self-signed TLS cert for the local web UI (SANs: localhost, 127.0.0.1,
# ::1). Generated at image build time so the cert is stable across
# restarts — the browser's "proceed anyway" exception then persists
# instead of re-prompting on every start. Local-only: never trusted by
# anyone else; see DOCKER.md.
RUN mkdir -p /etc/dsh-tls && openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout /etc/dsh-tls/key.pem -out /etc/dsh-tls/cert.pem \
        -days 3650 -subj "/CN=localhost" \
        -addext "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1" \
    && chmod 644 /etc/dsh-tls/cert.pem && chmod 644 /etc/dsh-tls/key.pem \
    && chown -R 10001:10001 /etc/dsh-tls
COPY --chown=10001:10001 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
# 755, not chmod +x: the COPY --chown file lands 711-ish (read only for the
# owner), so a non-owner compose `user:` (host UID) cannot read the script.
RUN chmod 755 /usr/local/bin/docker-entrypoint.sh
USER 10001:10001
VOLUME ["/data", "/workspace"]
EXPOSE 3080
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["web"]
# 401 = up (auth required); 200 also fine. DSH binds one concrete interface
# IP (no wildcard), so probe that address, not loopback. HTTPS with the
# image's self-signed cert: NODE_TLS_REJECT_UNAUTHORIZED=0 is probe-only.
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD NODE_TLS_REJECT_UNAUTHORIZED=0 node -e "const os=require('os');const ip=Object.values(os.networkInterfaces()).flat().find(i=>i.family==='IPv4'&&!i.internal)?.address;if(!ip)process.exit(1);fetch('https://'+ip+':3080/').then(r=>process.exit(r.status===401||r.status===200?0:1)).catch(()=>process.exit(1))"
