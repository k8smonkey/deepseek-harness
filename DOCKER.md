# DeepSeek Harness — Docker (production)

Multi-stage image: `build` compiles the whole pnpm workspace (`pnpm build`:
host + client libraries and the web bundle); `runtime` ships only the built
tree, runs as the host UID/GID (`1000:1000` by default, so it can write the
bind-mounted host `~/.dsh`), and binds one concrete interface IP.
DSH rejects wildcard binds (`0.0.0.0`), so `docker-entrypoint.sh` resolves
the container's primary IP at startup and passes it to `dsh web --host`.

## Run

```bash
./build-and-up.sh            # build + start, wait for health
./build-and-up.sh --rebuild  # clean rebuild, then start
./build-and-up.sh --logs     # start, then follow logs
```

Then open **https://localhost:3080**.

### WSL → Windows

The compose mapping is `3080:3080` by default (all host interfaces, not
`127.0.0.1:`). Set `DSH_HOST_PORT` to publish on another host port while the
host DSH instance still occupies 3080 (e.g. `DSH_HOST_PORT=3081`).
Docker Desktop for Windows forwards published ports to the Windows host,
so the same `localhost:3080` URL works in the Windows browser. The server
advertises `--public-url https://localhost:3080` and trusts `localhost` /
`127.0.0.1` authorities for the browser-trust fence.

## HTTPS (self-signed)

The image serves HTTPS with a self-signed certificate generated at image
build time (`/etc/dsh-tls/cert.pem` + `key.pem`, SANs `localhost`,
`127.0.0.1`, `::1`, 10-year validity). Because the cert is baked into the
image, it is stable across restarts: accept the browser's certificate
warning once and it will not re-prompt. This also keeps the login page a
secure context, so Chrome no longer shows the "unsecured HTTP page"
autofill warning on every start. The cert is local-only — it is not
trusted by any other system; do not expose this port beyond the host.

## Shared state (host `~/.dsh`)

- Image is `dsh:local` — never pushed to a registry.
- The host's `~/.dsh` is bind-mounted at `/home/dsh/.dsh`, so host `dsh web`
  and the container share ONE profile/sessions/plugins/auth store and either
  launch type sees the other's data. No Docker named volume is used.
  **Run only one instance at a time** — both writers share session lock files.
- Agent work lives in `workspace/`; the native-addon cache is
  bind-mounted from `~/.cache/dsh-native` (disk-backed, host-owned).
- The host project tree is bind-mounted at the same path inside the
  container, so host paths the UI hands to the server as session working
  directories resolve there (without it, `mkdir -p` of a host path fails
  with `EACCES` against the root-owned container `/home`). Set
  `DSH_PROJECTS_DIR` in a local, gitignored `.env` (see `.env.example`);
  it defaults to `~/projects` when unset.
- Host-only `@local/*` profile bundles (`@local/nanobot-mcp`,
  `@local/central-ai-mcp`) resolve via symlinks/absolute paths under
  `~/projects` / `~/central-ai-ecosystem`, so the container logs
  "skipping profile bundle" and runs without them — core `dsh web` is unaffected.
  Mounting `central-ai-ecosystem` does **not** enable them: the MCP servers
  launch via host Python venvs (absolute symlinks into
  `~/.local/share/uv/python`, and the image has no Python) and drive host
  Chrome over CDP on `127.0.0.1:9333`/`9335`, which is the container's own
  loopback inside Docker. Use host `dsh web` for those tools.
- `host.docker.internal` maps to the host gateway for reaching local services.

## Notes

- The healthcheck probes the container's non-loopback interface IP over
  HTTPS (with `NODE_TLS_REJECT_UNAUTHORIZED=0`, probe-only), since DSH
  binds one concrete address and loopback is not listening.
- `NARB_NATIVE_CACHE_DIR` points the native-addon loader's cache at
  `/home/dsh/.cache` instead of `os.tmpdir()`: tmpfs `/tmp` breaks the
  loader's hard-link cache step and the container would crash-loop.
- `DSH_CLIENT_COMMIT_HASH` is passed as a build arg by `build-and-up.sh`
  (from `git rev-parse HEAD`); the build context contains no `.git`.

## Manage

```bash
docker compose -f docker-compose.yml ps
docker compose -f docker-compose.yml logs -f dsh
docker compose -f docker-compose.yml down        # state stays in ~/.dsh
```
