-- -----------------------------------------------------
-- General window decoration
-- name: "Default"
-- -----------------------------------------------------

hl.config({
    misc = {
        focus_on_activate = true,
    },
    decoration = {
        rounding = 10,
        active_opacity = 1.00,
        inactive_opacity = 0.75,
        fullscreen_opacity = 1.0,
        dim_inactive = true,
        dim_strength = 0.00,
        rounding_power = 2,

        shadow = {
            enabled = true,
            range = 32,
            render_power = 2,
            color = "rgba(00000050)",
        },

        blur = {
            enabled   = true,
            size      = 1,
            passes    = 1,
            new_optimizations = on,
            ignore_opacity = true,
            xray = false,
            vibrancy  = 0.25,
            brightness = 1.0,
        },
    },
})

hl.layer_rule({
    name = "quickshell-desktop-widgets",
    match = { namespace = "quickshell:desktop-widgets" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-notifications",
    match = { namespace = "quickshell:notifications" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-sidebar",
    match = { namespace = "quickshell:sidebar" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-launcher",
    match = { namespace = "quickshell:launcher" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-wallpaper",
    match = { namespace = "quickshell:wallpaper" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-clipboard",
    match = { namespace = "quickshell:clipboard" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-emoji",
    match = { namespace = "quickshell:emoji" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-keybinds",
    match = { namespace = "quickshell:keybinds" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-overview",
    match = { namespace = "quickshell:overview" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-settings",
    match = { namespace = "quickshell:settings" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.layer_rule({
    name = "quickshell-power",
    match = { namespace = "quickshell:power" },
    blur = true,
    ignore_alpha = 0.1,
})
