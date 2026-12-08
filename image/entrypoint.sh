#!/bin/bash
# Container startup. Runs as root for a few privileged setup steps, then
# permanently drops every privilege and runs sshd as the unprivileged user.
# Nothing the user (or Claude Code) starts can get those privileges back.
set -euo pipefail

log() { echo "sandbox: $*" >&2; }
die() { log "$*"; exit 1; }

U=$(cat /etc/sandbox-user)
[[ "$U" =~ ^[a-z_][a-z0-9_-]*$ ]] && id "$U" >/dev/null 2>&1 || die "invalid sandbox user '$U'"
H=/home/$U
IMG=/state/disk.img
STATE=$H/.sandbox

as_user() { setpriv --reuid "$U" --regid "$U" --init-groups "$@"; }

# --- 1. Home directory: a fixed-size disk image, the only persistent storage ---
[ -f "$IMG" ] || die "no disk image at $IMG"
[ -e /dev/loop-control ] || mknod -m 600 /dev/loop-control c 10 237
dev=
for _ in 1 2 3 4 5 6 7 8; do
    cand=$(losetup -f)
    [ -b "$cand" ] || mknod -m 600 "$cand" b 7 "${cand#/dev/loop}"
    if losetup "$cand" "$IMG" 2>/dev/null; then dev=$cand; break; fi
    sleep 0.3   # another sandbox grabbed that loop device first; try the next
done
[ -n "$dev" ] || die "could not attach $IMG to a loop device"

if ! blkid "$dev" >/dev/null 2>&1; then
    log "formatting new disk"
    mkfs.ext4 -q -m 0 -L sandbox -E "root_owner=$(id -u "$U"):$(id -g "$U")" "$dev"
else
    rc=0; e2fsck -fp "$dev" >/dev/null 2>&1 || rc=$?
    [ "$rc" -le 1 ] || die "disk image has filesystem errors (e2fsck exit $rc)"
    # Grow the filesystem to fill the image, in case the image was enlarged.
    resize2fs "$dev" >/dev/null 2>&1 || log "warning: could not resize the filesystem"
fi
# discard: space freed inside the sandbox is given back to the host file.
mount -o nosuid,nodev,discard "$dev" "$H"
losetup -d "$dev"                          # detaches by itself once unmounted
umount -l /state                           # the host folder is no longer reachable

# --- 2. Seed the home directory (never overwrites files that already exist) ---
as_user cp -rn /usr/local/share/sandbox/skel/. "$H"/ 2>/dev/null || true
as_user mkdir -p "$H/.ssh" "$STATE"
as_user chmod 700 "$H/.ssh" "$STATE"
as_user chmod 750 "$H"

# --- 3. SSH: key-only login for this one user ---
[ -n "${SANDBOX_PUBKEY:-}" ] || die "SANDBOX_PUBKEY is not set"
as_user env K="$SANDBOX_PUBKEY" F="$H/.ssh/authorized_keys" \
    sh -c 'umask 077; printf "%s\n" "$K" > "$F"'
[ -f "$STATE/ssh_host_ed25519_key" ] || \
    as_user ssh-keygen -q -t ed25519 -N '' -C "sandbox-$(hostname)" -f "$STATE/ssh_host_ed25519_key"

mkdir -p /run/sshd /run/sandbox
cat > /run/sandbox/sshd_config <<CONF
Port 2222
ListenAddress 0.0.0.0
HostKey $STATE/ssh_host_ed25519_key
PidFile none
AllowUsers $U
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
AuthorizedKeysFile .ssh/authorized_keys
AllowAgentForwarding no
X11Forwarding no
PrintMotd no
Subsystem sftp internal-sftp
CONF

# --- 4. LM Studio address and key, sourced by ~/.profile (rewritten on every start) ---
as_user env K="${LMSTUDIO_API_KEY:-}" URL="${SANDBOX_LLM_URL:-}" F="$STATE/env" bash -c '
    umask 077
    : > "$F"
    [ -z "$URL" ] || printf "export CCB_URL=%q\n" "$URL" >> "$F"
    [ -z "$K" ] || printf "export LMSTUDIO_API_KEY=%q\n" "$K" >> "$F"'

# --- 5. Network policy ---
#   llm  : only the LM Studio server is reachable
#   open : public internet + the LM Studio server; private/LAN ranges are blocked
ipt() { iptables -w "$@"; }
llm_ip=${SANDBOX_LLM%%:*}
llm_port=${SANDBOX_LLM##*:}
ipt -P INPUT DROP
ipt -P FORWARD DROP
ipt -P OUTPUT DROP
ipt -A INPUT  -i lo -j ACCEPT
ipt -A INPUT  -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
ipt -A INPUT  -p tcp --dport 2222 -j ACCEPT
ipt -A OUTPUT -o lo -j ACCEPT
ipt -A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
ipt -A OUTPUT -p tcp -d "$llm_ip" --dport "$llm_port" -j ACCEPT
case "${SANDBOX_NET:-llm}" in
open)
    for ns in $(awk '$1 == "nameserver" && $2 !~ /:/ { print $2 }' /etc/resolv.conf); do
        ipt -A OUTPUT -p udp -d "$ns" --dport 53 -j ACCEPT
        ipt -A OUTPUT -p tcp -d "$ns" --dport 53 -j ACCEPT
    done
    for net in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16 100.64.0.0/10; do
        ipt -A OUTPUT -d "$net" -j REJECT
    done
    ipt -A OUTPUT -j ACCEPT
    ;;
llm)
    ipt -A OUTPUT -j REJECT
    ;;
*)
    die "unknown network mode '${SANDBOX_NET}'"
    ;;
esac

# --- 6. Drop everything, for good, and serve SSH as the user ---
log "ready (network: ${SANDBOX_NET:-llm})"
exec setpriv --reuid "$U" --regid "$U" --init-groups \
    --inh-caps=-all --ambient-caps=-all --bounding-set=-all --no-new-privs \
    env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    /usr/sbin/sshd -D -e -f /run/sandbox/sshd_config
