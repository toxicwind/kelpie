-- ==============================================================================
-- pens-scripts-hypr // ww — Working Wuff: Master Hyprland Entry Point
-- ==============================================================================

-- Core libraries and services
require("hyprland.lib")
require("hyprland.services")

-- Environment variables
require("hyprland.env")
if is_file_exists(HOME .. "/.config/hypr/custom/env.lua") then
    require("custom.env")
end

-- Core desktop layout, appearance, animations, and input
require("hyprland.execs")
require("hyprland.general")
require("hyprland.rules")
require("hyprland.colors")

-- Master unified keybindings
require("hyprland.keybinds")

-- Plugin subsystem
require("hyprland.plugins")

-- Custom overrides (if present)
if is_file_exists(HOME .. "/.config/hypr/custom/execs.lua") then
    require("custom.execs")
end
if is_file_exists(HOME .. "/.config/hypr/custom/general.lua") then
    require("custom.general")
end
if is_file_exists(HOME .. "/.config/hypr/custom/rules.lua") then
    require("custom.rules")
end
if is_file_exists(HOME .. "/.config/hypr/custom/keybinds.lua") then
    require("custom.keybinds")
end

-- Multi-monitor & Workspace support
if is_file_exists(HOME .. "/.config/hypr/workspaces.lua") then
    require("workspaces")
end
if is_file_exists(HOME .. "/.config/hypr/monitors.lua") then
    require("monitors")
end

-- QuickShell overrides
require("hyprland.shellOverrides.main")
