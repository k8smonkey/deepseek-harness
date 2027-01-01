#!/usr/bin/env bash
# Build the DSH container locally and launch it with Docker Compose.
# Usage:
#   docker/build-and-up.sh          # build (if needed) + start detached
#   docker/build-and-up.sh --rebuild  # force a clean rebuild, then start
#   docker/build-and-up.sh --logs     # start, then follow logs
# All state stays local: image dsh:local, named volume dsh-profile,
# bind mount ./docker/workspace. From WSL, open http://localhost:3080
# in the Windows browser (published port is forwarded by Docker Desktop).
set -euo pipefail
cd "$(dirname "$0")/.."
REBUILD=0; LOGS=0
for arg in "$@"; do case "$arg" in
  --rebuild) REBUILD=1 ;;
  --logs) LOGS=1 ;;
  -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
  *) echo "unknown flag: $arg" >&2; exit 2 ;;
esac; done
command -v docker >/dev/null || { echo 'docker not found in PATH' >&2; exit 1; }
docker compose version >/dev/null || { echo 'docker compose plugin not found' >&2; exit 1; }
mkdir -p docker/workspace
# Embed the source commit in the client build (no .git in the Docker context).
export DSH_CLIENT_COMMIT_HASH="${DSH_CLIENT_COMMIT_HASH:-$(git rev-parse HEAD 2>/dev/null || echo 0000000)}"
if [ "$REBUILD" = 1 ]; then
  echo '==> Rebuilding dsh image (no cache)...'
  docker compose -f docker/docker-compose.yml build --no-cache
else
  echo '==> Building dsh image (cached layers reused)...'
  docker compose -f docker/docker-compose.yml build
fi
echo '==> Starting dsh...'
docker compose -f docker/docker-compose.yml up -d
echo '==> Waiting for health (401/200 on 127.0.0.1:3080)...'
for i in $(seq 1 40); do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 http://127.0.0.1:3080/ 2>/dev/null || true)
  if [ "$code" = '401' ] || [ "$code" = '200' ]; then
    echo "==> Up. Open http://localhost:3080 in the Windows browser (WSL port forwarding)."
    docker compose -f docker/docker-compose.yml ps
    [ "$LOGS" = 1 ] && docker compose -f docker/docker-compose.yml logs -f dsh
    exit 0
  fi
  sleep 3
done
echo 'Timed out waiting for DSH. Last log lines:' >&2
docker compose -f docker/docker-compose.yml logs --tail 40 dsh >&2
exit 1
