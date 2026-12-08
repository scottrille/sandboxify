# Image for ./sandbox containers. Build with: ./sandboxify build
FROM ubuntu:24.04

ARG USERNAME=dev
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        openssh-server ca-certificates curl jq git less nano procps iptables \
        python3 python3-venv python-is-python3 bash-completion \
    && rm -rf /var/lib/apt/lists/*

# Binary inspection: binutils (objdump, readelf, strings, nm), hex tools
# (xxd, hexdump, hexedit), and Wine for running Windows programs. wine32
# needs the i386 architecture and is what runs 32-bit .exe files.
RUN dpkg --add-architecture i386 \
    && apt-get update && apt-get install -y --no-install-recommends \
        binutils xxd bsdextrautils hexedit \
        wine wine64 wine32:i386 \
    && rm -rf /var/lib/apt/lists/*

# One unprivileged user, uid 1000. '*' = no password, but not "locked"
# (sshd refuses logins to locked accounts).
RUN (userdel -r ubuntu 2>/dev/null || true) \
    && useradd -m -u 1000 -s /bin/bash "$USERNAME" \
    && usermod -p '*' "$USERNAME" \
    && echo "$USERNAME" > /etc/sandbox-user
LABEL sandbox.user=$USERNAME

# Claude Code lives in the image (read-only at runtime), not in the size-limited
# home. Changing CLAUDE_REFRESH re-runs this layer and picks up the current release.
ARG CLAUDE_REFRESH=0
RUN mkdir /tmp/cc && curl -fsSL https://claude.ai/install.sh | HOME=/tmp/cc bash \
    && install -m 0755 "$(readlink -f /tmp/cc/.local/bin/claude)" /usr/local/bin/claude \
    && rm -rf /tmp/cc \
    && claude --version

# The image is read-only at runtime, so Claude Code cannot update itself there.
RUN echo 'export DISABLE_AUTOUPDATER=1' > /etc/profile.d/sandbox.sh

COPY skel/ /usr/local/share/sandbox/skel/
COPY entrypoint.sh /usr/local/sbin/sandbox-entrypoint
RUN chmod 0755 /usr/local/sbin/sandbox-entrypoint

EXPOSE 2222
ENTRYPOINT ["/usr/local/sbin/sandbox-entrypoint"]
