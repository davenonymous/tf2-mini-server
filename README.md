# tf2-mini-server

A Team Fortress 2 dedicated server as a Docker image, made for automated tests: CI jobs that start a real TF2 server,
run a SourceMod plugin or a test client against it, and throw it away.

It is the image [`ghcr.io/melkortf/tf2-sourcemod/i386`](https://github.com/melkortf/tf2-servers) (TF2 with
Metamod:Source and SourceMod) without the files a dedicated server does not need: model render data, shaders, unused
bot navigation meshes and steamcmd. It adds two maps and can download more when the container starts.

|                            | melkortf image | tf2-mini-server                                      |
|----------------------------|----------------|------------------------------------------------------|
| Download size (compressed) | 1.81 GiB       | 0.53 GiB (zstd)                                      |
| Size on disk (unpacked)    | 4.34 GB        | 1.55 GB                                              |
| Maps                       | `cp_badlands`  | `cp_badlands`, `koth_product_final`, `pl_bloodwater` |

Everything else works as in the melkortf image: environment variables, command line, ports, paths, healthcheck. See
[melkortf/tf2-servers](https://github.com/melkortf/tf2-servers) for those.

## Quick start

```
docker run -d --name tf2 -p 27015:27015/udp -p 27015:27015/tcp ghcr.io/davenonymous/tf2-mini-server:latest
docker inspect --format '{{.State.Health.Status}}' tf2    # "healthy" once the map is loaded
docker rm -f tf2
```

The image is the 32-bit (i386) Linux server and needs an x86-64 host and Docker 23 or newer (its layer is
zstd-compressed). The container needs internet access for the Steam login.

## GitHub Actions

```yaml
- uses: davenonymous/tf2-mini-server@v1
  with:
    plugins: build/*.smx
- run: tfmini rcon sm plugins list
```

The action starts the server, waits until it is ready and installs `tfmini` to control it (RCON, change map, load
plugins, reset). By default it also installs `tfdemo`, `tfplayer` and `tfsourcetv` of
[tf-demo-parser-cpp](https://github.com/davenonymous/tf-demo-parser-cpp). See [docs/action.md](docs/action.md).

## Differences from the melkortf image

|                   | melkortf image    | tf2-mini-server                                                        |
|-------------------|-------------------|------------------------------------------------------------------------|
| Entrypoint        | `./entrypoint.sh` | `./mini-entrypoint.sh`, downloads maps and then runs `./entrypoint.sh` |
| Model render data | Present           | Removed                                                                |
| steamcmd          | Update on start   | Removed                                                                |
| Image layers      | Many              | One                                                                    |

The `tf2_misc` and `hl2_misc` game archives are replaced by loose files under `tf/` and `hl2/`.

### `EXTRA_MAPS`

Maps to download before the server starts.

- Map names without `.bsp`, separated by spaces or commas: `EXTRA_MAPS="cp_sunshine,koth_viaduct"`.
- Downloaded from `${DOWNLOAD_URL}/maps/<map>.bsp` to `/home/tf2/server/tf/maps/`.
- A map already in `tf/maps` is not downloaded again.
