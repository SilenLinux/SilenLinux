hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
hl.config({
    misc = { disable_hyprland_logo = true, force_default_wallpaper = 0 },
    animations = { enabled = false },
    decoration = { rounding = 0 },
    input = { kb_layout = "us" },
})
hl.on("hyprland.start", function ()
    hl.exec_cmd("qs -c silen-greeter")
end)
