# sandboxify

Disposable Docker sandboxes for running Claude Code against a local LLM
(LM Studio) with a small blast radius.

Each sandbox is a container whose only persistent storage is one fixed-size
disk image. It sees no host files, runs without privileges, and by default can
reach nothing on the network except the LM Studio server.

## Requirements

- Linux or WSL2 with Docker, `ssh`, `jq` and `curl`
- An LM Studio server

Two settings are read from your shell:

| Variable | Meaning |
|---|---|
| `LMSTUDIO_API_KEY` | The LM Studio API key. |
| `SANDBOX_LLM_URL` | The LM Studio server. Defaults to `http://server:1234`. |

Both are passed into each sandbox when it starts.

## Usage

```
./sandboxify <name> [options] [-- command]   create (if new), start, and SSH in
./sandboxify list                            show all sandboxes
./sandboxify stop <name>                     stop a sandbox (its disk is kept)
./sandboxify rm <name>                       delete a sandbox and its disk
./sandboxify cp <src> <dst>                  copy files; sandbox side is <name>:<path>
./sandboxify packs                           show the optional packs
./sandboxify build                           (re)build the images
```

Options, remembered per sandbox and applied at the next start:

| Option | Default | Meaning |
|---|---|---|
| `--size <N>` | `128M` | Disk size. Can be grown later, not shrunk. |
| `--net <mode>` | `llm` | `llm`: only the LM Studio server. `open`: public internet too; LAN and private addresses stay blocked. |
| `--memory <N>` | `2g` | RAM limit. |
| `--with <packs>` | none | Optional tool packs, comma-separated. See below. |
| `-y`, `--yes` | | Do not ask before creating a sandbox from a folder that has files. |

### Starting from an existing folder

If `<name>` is already a folder here with files in it, `./sandboxify <name>`
says so, asks for confirmation (skip with `--yes`), and copies those files
into the new sandbox at `~/<name>`. It is a one-time copy: the originals stay
where they are and nothing syncs back. Use `./sandboxify cp` to bring work
out. The disk must be big enough for the files; you are told what `--size` to
use if it is not.

Inside a sandbox, `ccb list`, `ccb switch <model>` and `ccb default` point
Claude Code at a local model or back at its defaults.

## How it works

- **Storage.** `<name>/.sandboxify/disk.img` is an ext4 image mounted as the home
  directory. The rest of the container is read-only, so the home directory is
  all the state there is, and it survives stops and image rebuilds.
- **Privileges.** The startup script (`image/entrypoint.sh`) runs as root just
  long enough to mount the disk and set the firewall, then irreversibly drops
  every capability and runs `sshd` as an unprivileged user. `seccomp.json` is
  Docker's default syscall filter with the extras that `SYS_ADMIN` would
  otherwise unlock (user namespaces, `bpf`, `perf_event_open`, `setns`) removed,
  keeping only `mount` and `umount` for the startup script.
- **Network.** iptables rules set at startup; see the `--net` modes above.
- **Access.** SSH on a random port bound to 127.0.0.1, with a key pair
  generated in `.keys/`. Agent forwarding is off.
- **Settings.** The API key and server address are never stored in the image
  or this repo. They are passed from the host environment at start and written
  to `~/.sandbox/env`.

## Tools and optional packs

Every sandbox has Claude Code, Python 3 with `venv`, git, curl and jq.

Anything bigger or more specialised is an optional pack, chosen per sandbox:

```
./sandboxify packs                             show the packs
./sandboxify <name> --with bintools,wine       create or change a sandbox with packs
./sandboxify <name> --with none                remove its packs
```

| Pack | Contents |
|---|---|
| `bintools` | binutils (`objdump`, `readelf`, `strings`, `nm`), `xxd`, `hexdump`, `hexedit` |
| `wine` | Wine 9 for 32- and 64-bit Windows console programs. Adds about 2G to the image. |

The choice is remembered. Changing it on an existing sandbox takes effect at
its next start, and the home directory is untouched.

Wine creates `~/.wine` on first use, which takes about 1.3G, so a sandbox that
uses it needs `--size 2G` or more.

A sandbox with packs runs an image with one extra layer per pack on top of the
base image. That image is built the first time it is needed and shared by
every sandbox with the same packs.

### Writing a pack

A pack is a shell script, `image/packs/<name>.sh`, run as root when the image
is built. Names use lowercase letters and digits only. A
`# description: ...` comment is what `./sandboxify packs` shows. For example:

```sh
# description: network inspection tools
apt-get install -y --no-install-recommends tcpdump nmap
```

After adding or editing a pack, run `./sandboxify build` to rebuild the images
in use, then stop and restart the sandboxes that use it.

## Adding tools

There is no root or `apt` inside a sandbox. To add a tool, put it in a pack
(see above), or in `image/Dockerfile` if every sandbox should have it. Then run
`./sandboxify build`, `./sandboxify stop <name>`, and reconnect. The home
directory is untouched.
