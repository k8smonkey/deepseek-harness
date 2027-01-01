# DeepSeek Harness — Docker (production)

Multi-stage image: `build` compiles the whole pnpm workspace (`pnpm build`:
host + client libraries and the web bundle); `runtime` ships only the built
tree, runs as non-root `10001:10001`, and binds one concrete interface IP.
DSH rejects wildcard binds (`0.0.0.0`), so `docker-entrypoint.sh` resolves
the container's primary IP at startup and passes it to `dsh web --host`.

## Run

```bash
docker/build-and-up.sh            # build + start, wait for health
docker/build-and-up.sh --rebuild  # clean rebuild, then start
docker/build-and-up.sh --logs     # start, then follow logs
```

Then open **http://localhost:3080**.

### WSL → Windows

The compose mapping is `3080:3080` by default (all host interfaces, not
`127.0.0.1:`). Set `DSH_HOST_PORT` to publish on another host port while the
host DSH instance still occupies 3080 (e.g. `DSH_HOST_PORT=3081`).
Docker Desktop for Windows forwards published ports to the Windows host,
so the same `localhost:3080` URL works in the Windows browser. The server
advertises `--public-url http://localhost:3080` and trusts `localhost` /
`127.0.0.1` authorities for the browser-trust fence.

## Local only

- Image is `dsh:local` — never pushed to a registry.
- Profile/sessions/plugins live in the local named volume `dsh-profile`
  (`DSH_PROFILE_DIR=/data/profile`); agent work lives in `docker/workspace/`.
- No host `~/.dsh` is mounted, so host and container profiles stay independent.
- `host.docker.internal` maps to the host gateway for reaching local services.

## Notes

- The healthcheck probes the container's non-loopback interface IP, since
  DSH binds one concrete address and loopback is not listening.
- `NARB_NATIVE_CACHE_DIR` points the native-addon loader's cache at
  `/home/dsh/.cache` instead of `os.tmpdir()`: tmpfs `/tmp` breaks the
  loader's hard-link cache step and the container would crash-loop.
- `DSH_CLIENT_COMMIT_HASH` is passed as a build arg by `build-and-up.sh`
  (from `git rev-parse HEAD`); the build context contains no `.git`.

## Manage

```bash
docker compose -f docker/docker-compose.yml ps
docker compose -f docker/docker-compose.yml logs -f dsh
docker compose -f docker/docker-compose.yml down        # keep volumes
docker compose -f docker/docker-compose.yml down -v     # also wipe profile
```
