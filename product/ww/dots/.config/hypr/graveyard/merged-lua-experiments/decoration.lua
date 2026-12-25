-- hyprland/decoration.lua
hl.config({
    decoration = {
        rounding = 9,
        rounding_power = 4.0,
        active_opacity = 1.0,
        inactive_opacity = 0.92,
        blur = { enabled = true, size = 3, passes = 3, vibrancy = 0.2, ignore_opacity = true },
        shadow = {
            enabled = true, range = 60, render_power = 5,
            color = "rgba(2a343932)", color_inactive = "rgba(00000022)",
        },
    },
})
print("[decoration] decoration loaded")
