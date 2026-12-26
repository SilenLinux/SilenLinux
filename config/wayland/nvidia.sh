# Login shells pick up the NVIDIA Wayland variables before a session starts.
if [ -r /usr/libexec/silen/graphics-env ]; then
    . /usr/libexec/silen/graphics-env
fi
