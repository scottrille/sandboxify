# description: virtual screen for graphical programs (Xvfb), with screenshots and xdotool; see "vdisplay help"
apt-get install -y --no-install-recommends xvfb xauth xdotool imagemagick

# Login shells (and what they start) use the virtual screen.
# The Wine setting stops Wine asking to download Mono and Gecko in a window.
cat > /etc/profile.d/display.sh <<'EOF'
export DISPLAY=:99
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-mscoree,mshtml=}"
EOF

cat > /usr/local/bin/vdisplay <<'EOF'
#!/bin/bash
# vdisplay - a virtual screen for programs that need a display.
export DISPLAY=${DISPLAY:-:99}
SHOT=/tmp/screen.png

usage() {
    cat <<USAGE
vdisplay - a virtual screen (no monitor) for graphical programs

  vdisplay start [WxH]       start the screen (default 1024x768); safe to repeat
  vdisplay run <command...>  start the screen if needed and run a program on it
                             in the background; its output goes to /tmp/vdisplay-run.log
  vdisplay shot [file.png]   save a picture of the screen (default $SHOT)
  vdisplay status            say whether the screen is running
  vdisplay stop              stop the screen and every program on it

Look at the screen by opening the PNG that "vdisplay shot" writes.
Control programs with xdotool, for example:
  xdotool mousemove 200 150 click 1      click at x=200 y=150
  xdotool type 'hello'                   type text
  xdotool key Return                     press a key (Escape, Tab, alt+f, F10, ...)
  xdotool search --name 'Title'          find windows by title
Take a new shot after each action to see the result.
USAGE
}

running() { xdotool getdisplaygeometry >/dev/null 2>&1; }

start() {
    running && return 0
    mkdir -p -m 1777 /tmp/.X11-unix
    setsid Xvfb "$DISPLAY" -screen 0 "${1:-1024x768}x24" -nolisten tcp \
        >/tmp/vdisplay.log 2>&1 </dev/null &
    for _ in $(seq 1 50); do
        running && return 0
        sleep 0.1
    done
    echo "vdisplay: the screen did not start; see /tmp/vdisplay.log" >&2
    return 1
}

case "${1:-help}" in
start)
    start "${2:-}" && echo "screen $DISPLAY is running ($(xdotool getdisplaygeometry | tr ' ' x))"
    ;;
run)
    shift
    [ $# -gt 0 ] || { echo "usage: vdisplay run <command...>" >&2; exit 1; }
    start || exit 1
    setsid "$@" >/tmp/vdisplay-run.log 2>&1 </dev/null &
    echo "started in the background (pid $!); output in /tmp/vdisplay-run.log"
    echo "wait a few seconds, then: vdisplay shot"
    ;;
shot)
    running || { echo "vdisplay: the screen is not running (vdisplay start)" >&2; exit 1; }
    import -window root "${2:-$SHOT}" && echo "${2:-$SHOT}"
    ;;
status)
    if running; then echo "screen $DISPLAY is running ($(xdotool getdisplaygeometry | tr ' ' x))"
    else echo "screen $DISPLAY is not running"; exit 1; fi
    ;;
stop)
    pkill -u "$(id -u)" -x Xvfb && echo "screen stopped" || echo "screen was not running"
    ;;
help | -h | --help) usage ;;
*) usage >&2; exit 1 ;;
esac
EOF
chmod 0755 /usr/local/bin/vdisplay
