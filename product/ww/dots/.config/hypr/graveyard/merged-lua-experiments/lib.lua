-- hyprland/lib.lua
-- Shared helpers used by the maximal config (end-4 / ML4W style)

local M = {}

M.HOME = os.getenv("HOME")
M.config_dir = M.HOME .. "/.config/hypr"

function M.file_exists(path)
    local f = io.open(path, "r")
    if f then f:close(); return true end
    return false
end

function M.is_file_exists(path)  -- alias for compatibility
    return M.file_exists(path)
end

-- Nice notification helper (uses hyprctl)
function M.notify(text, timeout)
    timeout = timeout or 2500
    os.execute(string.format("hyprctl notify 1 %d 0 '%s'", timeout, text:gsub("'", "'\\''")))
end

return M
