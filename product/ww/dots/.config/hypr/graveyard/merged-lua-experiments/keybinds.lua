-- hyprland/keybinds.lua
-- Your heavy custom keybinds are still best kept in the main hyprland.conf (or move complex ones here).
-- This is a placeholder for maximal dynamic binds using hl.bind + functions.
print("[keybinds] keybinds module loaded (add complex ones here)")

-- Added by surgical fix
hl.bind("SUPER + code:36", hl.dsp.exec_cmd("wezterm"))
