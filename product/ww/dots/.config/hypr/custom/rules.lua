-- custom/rules.lua - Hyprland window rules
-- These override / extend the main rules.lua

-- Floating rules

hl.window_rule({ match = { title = "^(Open File)(.*)$" },                 float = true, center = true })
hl.window_rule({ match = { title = "^(Save File)(.*)$" },                 float = true, center = true })
hl.window_rule({ match = { title = "^(Select a File)(.*)$" },             float = true, center = true })
hl.window_rule({ match = { title = "^(File Upload)(.*)$" },               float = true, center = true })
hl.window_rule({ match = { title = "^(Choose wallpaper)(.*)$" },          float = true, center = true })
hl.window_rule({ match = { title = "^(Open Folder)(.*)$" },               float = true, center = true })
hl.window_rule({ match = { title = "^(.*)(wants to save)$" },             float = true, center = true })

-- No blur for xwayland context menus

-- Disable blur for every window
hl.window_rule({ match = { class = ".*" },                                no_blur = true })

-- AGENT-OWNED FLOATY DESKTOP
-- Stoplight: small, floating, unobtrusive, always visible so a need is obvious.
-- NOTE: `rounding`, `no_gaps`, and `no_border` are all rejected by `hl.window_rule`
-- (verified: `hyprland --verify-config` reports unknown field). `no_border` is only
-- valid on `hl.workspace_rule`. Width/gap suppression is configured globally, not
-- per-window.
-- Agent's controllable headed browser: float just this browser, distinct corner.
hl.window_rule({ match = { class = "^chromium-browser$", title = "^(Wip|Agent).*" }, float = true, size = { 1024, 720 }, no_initial_focus = true, no_focus = true })
