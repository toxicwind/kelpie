local wezterm = require 'wezterm'

wezterm.on("exec-before", function(_, pane, cmd)
  pane:write("\033]133;B\007")
  pane:write("\033]133;C\007")
  return cmd
end)

wezterm.on("window-created", function(window)
  local pane = window:active_pane()
  if pane then
    pane:write("\033]133;A\007")
  end
end)
local keys = {
  { key = "a", mods = "LEADER|CTRL", action = wezterm.action.SendKey { key = "a", mods = "CTRL" }, desc = "Send Ctrl+A" },
  { key = "h", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Left"), desc = "Focus left" },
  { key = "j", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Down"), desc = "Focus down" },
  { key = "k", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Up"), desc = "Focus up" },
  { key = "l", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Right"), desc = "Focus right" },
  { key = "v", mods = "LEADER", action = wezterm.action.SplitVertical { domain = "CurrentPaneDomain" }, desc = "Split v" },
  { key = "s", mods = "LEADER", action = wezterm.action.SplitHorizontal { domain = "CurrentPaneDomain" }, desc = "Split h" },
  { key = "t", mods = "CTRL|SHIFT", action = wezterm.action.SpawnTab "CurrentPaneDomain", desc = "Spawn tab" },
  { key = "w", mods = "CTRL|SHIFT", action = wezterm.action.CloseCurrentTab { confirm = true }, desc = "Close tab" },
  { key = "Tab", mods = "CTRL", action = wezterm.action.ActivateTabRelative(1), desc = "Activate next tab" },
  { key = "Tab", mods = "CTRL|SHIFT", action = wezterm.action.ActivateTabRelative(-1), desc = "Activate previous tab" },
  { key = "[", mods = "LEADER", action = wezterm.action.ActivateTabRelative(-1), desc = "Activate previous tab" },
  { key = "]", mods = "LEADER", action = wezterm.action.ActivateTabRelative(1), desc = "Activate next tab" },
  { key = "1", mods = "LEADER", action = wezterm.action.ActivateTab(0), desc = "Activate tab 1" },
  { key = "2", mods = "LEADER", action = wezterm.action.ActivateTab(1), desc = "Activate tab 2" },
  { key = "3", mods = "LEADER", action = wezterm.action.ActivateTab(2), desc = "Activate tab 3" },
  { key = "4", mods = "LEADER", action = wezterm.action.ActivateTab(3), desc = "Activate tab 4" },
  { key = "5", mods = "LEADER", action = wezterm.action.ActivateTab(4), desc = "Activate tab 5" },
  { key = "6", mods = "LEADER", action = wezterm.action.ActivateTab(5), desc = "Activate tab 6" },
  { key = "7", mods = "LEADER", action = wezterm.action.ActivateTab(6), desc = "Activate tab 7" },
  { key = "8", mods = "LEADER", action = wezterm.action.ActivateTab(7), desc = "Activate tab 8" },
  { key = "9", mods = "LEADER", action = wezterm.action.ActivateTab(8), desc = "Activate tab 9" },
  { key = "1", mods = "ALT", action = wezterm.action.ActivateTab(0), desc = "Activate tab 1" },
  { key = "2", mods = "ALT", action = wezterm.action.ActivateTab(1), desc = "Activate tab 2" },
  { key = "3", mods = "ALT", action = wezterm.action.ActivateTab(2), desc = "Activate tab 3" },
  { key = "4", mods = "ALT", action = wezterm.action.ActivateTab(3), desc = "Activate tab 4" },
  { key = "5", mods = "ALT", action = wezterm.action.ActivateTab(4), desc = "Activate tab 5" },
  { key = "6", mods = "ALT", action = wezterm.action.ActivateTab(5), desc = "Activate tab 6" },
  { key = "7", mods = "ALT", action = wezterm.action.ActivateTab(6), desc = "Activate tab 7" },
  { key = "8", mods = "ALT", action = wezterm.action.ActivateTab(7), desc = "Activate tab 8" },
  { key = "9", mods = "ALT", action = wezterm.action.ActivateTab(8), desc = "Activate tab 9" },
  { key = "o", mods = "LEADER", action = wezterm.action.ShowTabNavigator, desc = "Show tab navigator" },
  { key = "w", mods = "LEADER", action = wezterm.action.ShowLauncherArgs { flags = "FUZZY|WORKSPACES|TABS" }, desc = "Show launcher args" },
  { key = "p", mods = "LEADER", action = wezterm.action.ActivateWindowRelative(-1), desc = "Activate previous window" },
  { key = "n", mods = "LEADER", action = wezterm.action.ActivateWindowRelative(1), desc = "Activate next window" },
  { key = "r", mods = "LEADER", action = wezterm.action.ReloadConfiguration, desc = "Reload" },
}

return {
  leader = { key = "a", mods = "CTRL", timeout_milliseconds = 1000 },
  keys = keys,
  color_scheme = "Catppuccin Mocha",
  font = wezterm.font_with_fallback({
    { family = "JetBrains Mono", weight = "Medium" },
    { family = "Fira Code", weight = "Medium" },
    "Symbols Nerd Font",
  }),
  font_size = 14.0,
  line_height = 1.2,
  window_background_opacity = 1.0,
  text_background_opacity = 1.0,
  window_decorations = "RESIZE",
  colors = {
    foreground = "#cdd6f4",
    background = "#1e1e2e",
    cursor_bg = "#f5e0dc",
    cursor_fg = "#1e1e2e",
    ansi = { "#45475a", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#bac2de" },
    brights = { "#585b70", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#a6adc8" },
  },
  front_end = "OpenGL",
  enable_wayland = true,
  enable_tab_bar = true,
  use_fancy_tab_bar = false,
  tab_bar_at_bottom = false,
  hide_tab_bar_if_only_one_tab = false,
  default_cursor_style = "BlinkingBlock",
  cursor_blink_rate = 500,
  term = "xterm-256color",
  set_environment_variables = {
    TERM = "xterm-256color",
    COLORTERM = "truecolor",
    RALPH_TERMINAL_BG = "dark",
    FORCE_COLOR = "1",
  },
}
