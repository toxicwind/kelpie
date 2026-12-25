-- hyprland/general.lua
-- Core general + decoration + misc (maximal tuned values from top 2026 rices + your old conf)

hl.config({
    general = {
        gaps_in  = 2,                    -- your preference (tight but premium)
        gaps_out = 35, 40, 35, 40,

        border_size = 0,                 -- your style (or 1-2 for more classic)

        col = {
            active_border   = { colors = {"rgba(cba6f7ff)", "rgba(89b4faff)", "rgba(94e2d5ff)"}, angle = 10 },
            inactive_border = "rgba(45475aff)",
        },

        layout = "master",               -- you use master heavily

        resize_on_border     = true,
        extend_border_grab_area = 20,
        hover_icon_on_border = true,

        snap = {
            enabled     = true,
            window_gap  = 6,
            monitor_gap = 10,
        },
    },

    master = {
        mfact = 0.5,
        new_status = "master",
        new_on_top = true,
        orientation = "left",
        allow_small_split = true,
        smart_resizing = false,
        slave_count_for_center_master = 1,
    },

    misc = {
        disable_hyprland_logo = true,
        force_default_wallpaper = -1,
        vfr = true,                      -- variable refresh rate friendly
    },

    xwayland = {
        force_zero_scaling = true,
    },

    ecosystem = {
        enforce_permissions = false,     -- set true + permissions below if you want strict
    },
})

-- Optional strict permissions (uncomment when ready)
-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")

print("[general] maximal core config loaded")
