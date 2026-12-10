-- -----------------------------------------------------
-- Layer Rules for Quickshell Desktop Widgets & Notifications
-- -----------------------------------------------------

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

-- -----------------------------------------------------
-- Browser Screen Sharing Indicator Bar (Brave / Chrome)
-- Prevents stealing focus & blurring the main browser window
-- -----------------------------------------------------
hl.window_rule({
    name = "browser-sharing-indicator",
    match = { title = ".*is sharing (your screen|a window|a tab).*" },
    float = true,
    no_initial_focus = true,
    move = "50%-w/2 100%-h-24",
    opacity = "1.0 override 0.90 override",
})

-- -----------------------------------------------------
-- Spotify Miniplayer & Picture-in-Picture (PiP)
-- Keep 100% opaque & sharp even when unfocused (like Windows)
-- -----------------------------------------------------
hl.window_rule({
    name = "pip-and-miniplayer-opaque",
    match = { title = [[^.*([Pp]icture[-\s]?[Ii]n[-\s]?[Pp]icture|[Mm]iniplayer).*$]] },
    float = true,
    pin = true,
    no_follow_mouse = true,
    no_initial_focus = true,
    focus_on_activate = false,
    opacity = "1.0 override 1.0 override",
})

-- Spotify CEF Miniplayer reports class "chromium-browser" with "<Song> • <Artist>" title
hl.window_rule({
    name = "spotify-miniplayer-opaque",
    match = { class = "^chromium-browser$" },
    float = true,
    pin = true,
    no_follow_mouse = true,
    no_initial_focus = true,
    focus_on_activate = false,
    opacity = "1.0 override 1.0 override",
})

-- Keep Spotify main window rendering frame callbacks on other workspaces so Miniplayer video stays 60fps
hl.window_rule({
    name = "spotify-keep-rendering",
    match = { class = "^spotify$" },
    render_unfocused = true,
})
