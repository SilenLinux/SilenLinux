-- put former exec-once commands inside the func and former exec commands outside
hl.on("hyprland.start", function ()

    hl.exec_cmd("/usr/libexec/silen/hyprland-session --ready end4")
    hl.exec_cmd("test ! -x $HOME/.config/hypr/custom/scripts/__restore_video_wallpaper.sh || $HOME/.config/hypr/custom/scripts/__restore_video_wallpaper.sh")

    -- Core components (authentication, lock screen, notification daemon)
    hl.exec_cmd("command -v gnome-keyring-daemon >/dev/null 2>&1 && gnome-keyring-daemon --start --components=secrets || true")
    hl.exec_cmd("hypridle")

    -- Audio
    -- optional: EasyEffects is not packaged for Silen
    hl.exec_cmd("command -v easyeffects >/dev/null 2>&1 && easyeffects --hide-window --service-mode || true")

    -- Clipboard: history
    --hl.exec_cmd("wl-paste --watch cliphist store")
    hl.exec_cmd("wl-paste --type text --watch bash -c 'cliphist store && qs -c $qsConfig ipc call cliphistService update'")
    hl.exec_cmd("wl-paste --type image --watch bash -c 'cliphist store && qs -c $qsConfig ipc call cliphistService update'")

    -- Cursor
    hl.exec_cmd("hyprctl setcursor Bibata-Modern-Classic 24")
end)
