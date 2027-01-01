#!/bin/sh
# Resolve this container's primary interface IP and bind DSH to it.
# DSH rejects wildcard binds (0.0.0.0) by design, so a concrete literal
# is required; the compose port mapping then forwards 3080 on the host.
# From WSL, Docker Desktop forwards published ports to Windows, so the
# app is reachable at http://localhost:3080 in the Windows browser.
set -eu
HOST_IP=$(hostname -i 2>/dev/null | awk '{print $1}')
if [ -z "${HOST_IP:-}" ] || [ "$HOST_IP" = "127.0.0.1" ]; then
  HOST_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i=="src") print $(i+1)}' | head -n1)
fi
[ -n "${HOST_IP:-}" ] || { echo 'docker-entrypoint: could not resolve container IP' >&2; exit 1; }
echo "docker-entrypoint: binding DSH web to ${HOST_IP}:3080 over HTTPS (reachable on Windows at https://localhost:3080)"
exec node /app/apps/cli/lib/bin.js web --no-open \
  --host "$HOST_IP" \
  --port "${DSH_WEB_PORT:-3080}" \
  --tls-cert /etc/dsh-tls/cert.pem \
  --tls-key /etc/dsh-tls/key.pem \
  --public-url "https://localhost:${DSH_WEB_PORT:-3080}" \
  --trusted-host localhost \
  --trusted-host "localhost:${DSH_WEB_PORT:-3080}" \
  --trusted-host 127.0.0.1 \
  --trusted-host "127.0.0.1:${DSH_WEB_PORT:-3080}"
