-- Focus a window by its address (e.g. "0x55bb9c494f40")
-- Adds hl.dsp.window.focusbyaddress({address = "0x..."}) dispatcher
-- We use hl.exec to call wlrctl or swaymsg which CAN focus by address

function focusWindowByAddress(addr)
  -- Use hyprctl through hl.exec bypassing Lua dispatch
  hl.exec("wlrctl window focus " .. addr)
end
