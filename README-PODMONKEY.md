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

## CI/CD is manual-trigger only

All 49 workflows in `.github/workflows/` are kept, but their automatic
triggers (`push`, `pull_request`, `pull_request_target`,
`pull_request_review`, `issues`, `issue_comment`, `schedule`,
`workflow_run`, …) were removed. Only `workflow_dispatch` (manual run from
the Actions tab) and `workflow_call` (reusable workflows, still callable by
other workflows) remain. Workflows that had no manual trigger gained a bare
`workflow_dispatch:`.

Why: the upstream workflows depend on infrastructure this fork does not
have — GitHub Apps (`DSH_ISSUE_APP_CLIENT_ID`, `DSH_APPROVAL_APP_CLIENT_ID`),
self-hosted runners, npm/PyPI publishing credentials, and Cloudflare preview
secrets. Automatic runs failed immediately (e.g. `Issue lifecycle` /
`Issue policy` erroring on the missing `client-id` variable). Manual-only
keeps the workflow definitions intact for reference and for occasional
deliberate runs, without burning CI minutes or failing on every push/PR.

The workflow specs in `scripts/` (`ci-workflow.spec.ts`,
`api-map-master.spec.ts`, `tests/ci-master-platforms.spec.ts`,
`tests/ci-release-selfhosted.spec.ts`, `preview-workflow.spec.ts`,
`review-workbench/tests/workflow.spec.ts`) were updated to assert the
manual-only trigger sets.
