-- kernel-profiles.lua
-- Hyprland settings module for limine kernel profile management

local Hyprland = require 'hyprland'
local wlr = require 'wlr'

local CONFIG = {
<<<<<<< HEAD
  kernelProfilesDir = '/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/profiles',
  globalConf = '/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/global.conf',
  renderScript = '/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/render.sh',
=======
  kernelProfilesDir = '/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/profiles',
  globalConf = '/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/global.conf',
  renderScript = '/home/toxic/pens/kelpie/products/ww/system-tuning/limine/kernel-profiles/render.sh',
>>>>>>> origin/main
  defaultHotkey = 'SUPER+k',
  hotkeyAction = 'cycle',
}

local module = {
  _name = 'kernel-profiles',
  _version = '1.0.0',
  _active = false,
  _current_profile = '',
}

-- Get all available profiles
function module.get_profiles()
  local profiles = {}
  local output = os.execute('ls -1 "' .. CONFIG.kernelProfilesDir .. '"/*.profile 2>/dev/null | xargs -n1 basename | sed "s/\.profile$//"')
  for line in output:gmatch('[^\n]+') do
    if line and line ~= '' then
      profiles[#profiles + 1] = line
    end
  end
  table.sort(profiles)
  return profiles
end

-- Get currently active profile
function module.get_active_profile()
  local output = os.execute('grep -oP "DEFAULT_ENTRY\s*=\s*"\K[^"]+" "' .. CONFIG.globalConf .. '" 2>/dev/null')
  return output:gsub('\n', '') or 'unknown'
end

-- Switch to a specific profile
function module.switch_profile(profile_name)
  if not profile_name or profile_name == '' then
    print('[kernel-profiles] Usage: switch_profile <profile_name>')
    return false
  end
  
  local profile_path = CONFIG.kernelProfilesDir .. '/' .. profile_name .. '.profile'
  if not os.execute('test -f "' .. profile_path .. '"') then
    print('[kernel-profiles] Profile "' .. profile_name .. '" not found')
    return false
  end
  
  os.execute('sed -i "s|^DEFAULT_ENTRY=.*|DEFAULT_ENTRY=\"' .. profile_name .. '\"|" "' .. CONFIG.globalConf .. '"')
  os.execute('bash "' .. CONFIG.renderScript .. '" --profile "' .. profile_name .. '"')
  
  module._current_profile = profile_name
  print('[kernel-profiles] Switched to profile: ' .. profile_name)
  Hyprland.exec('echo "Kernel profile changed to ' .. profile_name .. '"')
  
  return true
end

-- Cycle through profiles
function module.cycle_profiles()
  local profiles = module.get_profiles()
  local current_index = 0
  
  for i, profile in ipairs(profiles) do
    if profile == module._current_profile then
      current_index = i
      break
    end
  end
  
  local next_index = (current_index + 1) % #profiles
  local next_profile = profiles[next_index]
  module.switch_profile(next_profile)
end

-- Monitor profile status
function module.monitor_profile()
  local current_profile = module.get_active_profile()
  print('[kernel-profiles] Current: ' .. current_profile)
  Hyprland.exec('echo "Kernel: ' .. current_profile .. '"')
end

-- Edit a profile
function module.edit_profile(profile_name)
  if not profile_name or profile_name == '' then
    print('[kernel-profiles] Usage: edit_profile <profile_name>')
    return false
  end
  
  local profile_path = CONFIG.kernelProfilesDir .. '/' .. profile_name .. '.profile'
  Hyprland.exec('nano ' .. profile_path)
end

-- Create profile selector widget
function module.create_widget()
  local widget = Hyprland.widget {
    name = 'kernel-profiles',
    description = 'Limine Kernel Profile Manager',
    behaviors = {
      'profile-selector',
      'profile-editor',
      'profile-switcher',
    },
    hotkey = CONFIG.defaultHotkey,
    hotkey_action = CONFIG.hotkey_action,
  }
  
  module._active = true
  return widget
end

-- Load module
Hyprland.load_module(module)

-- Register hotkey
Hyprland.hotkey(CONFIG.defaultHotkey, function()
  if CONFIG.hotkey_action == 'cycle' then
    module.cycle_profiles()
  elseif CONFIG.hotkey_action == 'select' then
    Hyprland.exec('hyprctl dispatch exec -- "' .. CONFIG.kernelProfilesDir .. '/ui/kernel-profiles-cli.sh"')
  end
end)

-- Register widget
module.create_widget()

print('[kernel-profiles] Module loaded successfully')
