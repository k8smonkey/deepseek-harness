# Local changes (podmonkey)

This checkout diverges from upstream `deepseek-ai/deepseek-harness` only in
the following way. Upstream files are otherwise untouched.

## Docker setup moved to repo root

`docker/` was moved to the repository root:

| Upstream | Local |
|---|---|
| `docker/Dockerfile` | `Dockerfile` |
| `docker/docker-compose.yml` | `docker-compose.yml` |
| `docker/build-and-up.sh` | `build-and-up.sh` |
| `docker/docker-entrypoint.sh` | `docker-entrypoint.sh` |
| `docker/README.md` | `DOCKER.md` |
| `docker/workspace/` | `workspace/` |

Path references updated accordingly: compose build `context: .` /
`dockerfile: Dockerfile`, `Dockerfile` copies `docker-entrypoint.sh` from the
root, `build-and-up.sh` runs from its own directory and uses
`docker compose -f docker-compose.yml`, and `.dockerignore` excludes
`workspace/` instead of `docker/workspace/`.

Run with `./build-and-up.sh` from the repo root; see `DOCKER.md`.
