# sandboxify

Disposable Docker sandboxes for running a coding agent with a small blast
radius. Claude Code is installed in every sandbox.

Each sandbox is a container whose only persistent storage is one fixed-size
disk image. It sees no host files and none of your environment, runs without
privileges, and by default can reach nothing on the network except the hosts
you list.

## Requirements

- Linux or WSL2 with Docker and `ssh`

## Settings: `vars.sh`

A sandbox gets nothing from your shell unless you say so in `vars.sh`. Copy
`vars.sh.example` to `vars.sh` (git ignores it) and edit it. It is a shell
script that `sandboxify` sources on the host each time a sandbox starts:

- **Every variable it exports is set in the sandbox's login shells.** Use
  `export NAME=value` for a fixed value, `export NAME` to pass a variable
  through from your own shell without storing it in the file, or
  `export NAME=$(command)` to compute it.
- **`SANDBOX_ALLOW="host:port ..."`** lists the private hosts a sandbox may
  reach, such as a local model server. `sandboxify` reads this one itself; it
  is not pushed in. It can also be set in your shell.

For settings that apply to one sandbox, put a second file at
`<name>/.sandboxify/vars.sh`. It is sourced after the main one, so it can add
to or replace what that set.

```sh
# vars.sh: Claude Code against a model server on the local network
SANDBOX_ALLOW="server:8080"
export ANTHROPIC_BASE_URL=http://server:8080
export ANTHROPIC_AUTH_TOKEN="$SERVER_API_KEY"   # from your shell, not stored here
export ANTHROPIC_MODEL=model-name
```

`./sandboxify vars [<name>]` shows the allowed hosts and the variable names
(not values) a sandbox would get. Changes apply at the sandbox's next start.

Anything pushed in can be read by whatever runs in the sandbox, so push only
what the sandbox needs. The values are written over SSH to `~/.sandbox/env`
at each start. They are not stored in the image, in the container's
configuration, or on the host.

## Usage

```
./sandboxify <name> [options] [-- command]   create (if new), start, and SSH in
./sandboxify list                            show all sandboxes
./sandboxify stop <name>                     stop a sandbox (its disk is kept)
./sandboxify rm <name>                       delete a sandbox and its disk
./sandboxify clone <name> <new> [--reset]    copy a sandbox under a new name
./sandboxify cp <src> <dst>                  copy files; sandbox side is <name>:<path>
./sandboxify packs                           show the optional packs
./sandboxify vars [<name>]                   show what vars.sh gives a sandbox
./sandboxify build                           (re)build the images
```

Options, remembered per sandbox and applied at the next start:

| Option | Default | Meaning |
|---|---|---|
| `--size <N>` | `128M` | Disk size. Can be grown later, not shrunk. |
| `--net <mode>` | `closed` | `closed`: only the hosts in `SANDBOX_ALLOW`. `open`: public internet too; other LAN and private addresses stay blocked. |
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
- **Settings.** See `vars.sh` above.
- **Home directory.** A new sandbox's home is seeded from `image/skel/`
  (`.profile`, `.bashrc`, and Claude Code defaults in `.claude/`: a
  `settings.json` and the status line script it points to). Edit those files
  to change the defaults for new sandboxes; existing ones keep their own
  copies.

### Copying a sandbox

`./sandboxify clone <name> <new>` makes a second sandbox with the same
settings (disk size, network mode, memory, packs), the same `pack.sh` and
`vars.sh` if the original has its own, and a copy of its disk. Stop the
original first: a disk in use cannot be copied safely.

With `--reset`, the copy gets a new disk instead of a copy, and the original
can stay running. The new disk is filled the way a new sandbox's is: if the
original's folder holds files, they are copied to the new folder and into the
new sandbox at `~/<new>` when it first starts.

The two sandboxes are independent afterwards.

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
| `browser` | Headless Chromium and Firefox with Playwright (`playwright`, `@playwright/test`), for testing web pages and browser code. Uses the `node` pack, which is added for you. Adds about 2.3G to the image. See the note below. |
| `debug` | C compiler and debuggers: `gcc`, `make`, `gdb`, `gdbserver`, `strace`, `ltrace`, `valgrind`. Adds about 500M to the image. See the note below. |
| `disasm` | Disassemblers for 16-, 32- and 64-bit x86, `ndisasm` and radare2 (`r2`, `rasm2`, `rabin2`), and Ghidra 12 with JDK 25 for decompiling. Adds about 1.9G to the image. See the note below. |
| `display` | A virtual screen for graphical programs (Xvfb), with screenshots and `xdotool`. Adds about 380M to the image. |
| `node` | Node.js 26 (LTS) with `npm` and `npx`, and a stock set of packages: `typescript`, `vite`, `react`, `react-dom`, `@vitejs/plugin-react`, `ws`, `fastify`, and the `@types` packages for them. Adds about 450M to the image. See the note below. |
| `wine` | Wine 9 for 16-, 32- and 64-bit Windows programs. Console programs work on their own; graphical ones need `display` too. Adds about 2G to the image. |

The choice is remembered. Changing it on an existing sandbox takes effect at
its next start, and the home directory is untouched.

With the `node` pack, the stock packages are in the image, so a sandbox
without internet access has them. `require()` finds them from any folder, and
`tsc` and `vite` are commands. `import`, TypeScript and Vite look only in the
project's own `node_modules`, so link the packages there first:

```
nodelink                     link all of them into ./node_modules
nodelink react react-dom     link only these
nodelink -l                  list them
```

`npm install -g` in a sandbox installs into `~/.npm-global`, and needs
`--net open`.

With the `browser` pack, `require('playwright')` and `playwright test` work
from any folder, and `chromium` and `firefox` are commands too. For `import`,
run `nodelink playwright` in the project.

Chromium runs without its own process sandbox, which needs privileges a
sandbox does not have. A `closed` sandbox reaches only pages it serves itself
and the hosts in `SANDBOX_ALLOW`.

With the `disasm` pack, Ghidra is in `/opt/ghidra` and its command-line tool,
`analyzeHeadless`, is on the path. It imports and analyses a program, and
runs the scripts you give it for anything more, such as writing out
decompiled code. Ghidra's graphical program is not usable: the pack has the
headless JDK. Give a sandbox that runs Ghidra `--memory 4g` or more.

With the `debug` pack, start a program under the debugger (`gdb ./prog`,
`strace ./prog`, `gdbserver :9999 ./prog`). Attaching to a process that is
already running (`gdb -p`, `strace -p`) is refused on hosts where
`kernel.yama.ptrace_scope` is 1, the usual default, because the sandbox has
no capabilities.

Wine creates `~/.wine` on first use, which takes about 1.3G, so a sandbox that
uses it needs `--size 2G` or more.

A sandbox has no monitor. With the `display` pack, graphical programs draw on
a virtual screen that exists only in memory, and `vdisplay` drives it:

```
vdisplay run wine program.exe     start the screen if needed and run a program on it
vdisplay shot                     save a picture of the screen to /tmp/screen.png
xdotool mousemove 200 150 click 1 click, type or press keys
vdisplay help                     the rest
```

An agent uses the screen by taking a shot, opening the PNG, acting with
`xdotool` and taking another shot. That needs a model that accepts images.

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

A pack built on another names it in a `# requires: ...` comment
(comma-separated). Required packs are added to the sandbox and built first;
packs that require others are built after those that do not:

```sh
# description: TypeScript compiler
# requires: node
npm install -g typescript@5
```

After editing a pack, stop and restart the sandboxes that use it. Their image
is rebuilt at that start.

### A pack for one sandbox

For tools only one sandbox needs, write the same kind of script at
`<name>/.sandboxify/pack.sh`. It is not part of this repo. It runs as root on
top of the sandbox's other packs, in an image only that sandbox uses, so it
can rely on what those packs install:

```sh
# <name>/.sandboxify/pack.sh, for a sandbox that uses the node pack
npm install -g typescript@5
```

Stop and restart the sandbox after writing or editing the file; the image is
built at that start. `./sandboxify list` shows `pack.sh` in the PACKS column,
and deleting the file removes the tools at the next start.

## Adding tools

There is no root or `apt` inside a sandbox. To add a tool, put it in a pack
(see above), or in `image/Dockerfile` if every sandbox should have it. Then run
`./sandboxify build`, `./sandboxify stop <name>`, and reconnect. The home
directory is untouched.

## License

MIT; see `LICENSE`. `seccomp.json` is derived from the Moby project's default
seccomp profile and remains under the Apache License 2.0; see `NOTICE`.
