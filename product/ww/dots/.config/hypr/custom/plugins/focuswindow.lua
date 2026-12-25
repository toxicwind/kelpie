-- Plugin: focuswindow dispatcher for Hyprland Lua dispatch (0.56+ native API)
-- Registers hl.dsp.window.focusaddr({address = "0x..."}) and hl.dsp.focusaddr
-- Implemented on top of the native hl.dsp.focus({ window = "address:0x..." })
-- window selector -- no shell-outs, no private APIs.
-- Usage: hyprctl dispatch 'hl.dsp.window.focusaddr({address="0x55bb..."})'

local function focusWindowByAddress(args)
    local addr = args and args.address
    if not addr or addr == "" then
        return { ok = false, err = "focusaddr: missing address" }
    end
    -- normalize: accept "0x..." or "address:0x..."
    local sel = addr:match("^address:") and addr or ("address:" .. addr)
    return hl.dispatch(hl.dsp.focus({ window = sel }))
end

hl.dsp.window.focusaddr = function(args)
    return focusWindowByAddress(args)
end

hl.dsp.focusaddr = function(args)
    return focusWindowByAddress(args)
end
