# Fallback when a login shell appears on tty1. The live image normally
# enters the desktop through greetd, which does not start an interactive shell.
if [[ $- == *i* && -z ${WAYLAND_DISPLAY:-} && $(tty) == /dev/tty1 && $UID != 0 ]]; then
    if [[ -x /usr/libexec/silen/wayland-session && -f /usr/share/silen/desktop ]]; then
        exec /usr/libexec/silen/wayland-session
    fi
fi
