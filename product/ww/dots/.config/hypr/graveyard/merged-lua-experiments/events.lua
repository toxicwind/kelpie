-- hyprland/events.lua
-- Advanced event-driven logic (the real "max level" power that .conf can't do cleanly)

-- Example: auto special workspace behavior, notifications on important events, etc.
hl.on("hyprland.start", function()
    -- You can put extra one-time startup logic here (beyond exec-once)
    -- hl.exec_cmd("...")
end)

-- Example: react to workspace changes (great for sticky/pinned windows or bars)
hl.on("workspace.active", function(ws)
    -- Add your dynamic logic here if needed
end)

-- Useful for debugging / power user feedback
hl.on("window.open", function(win)
    -- You can add smart rules that are hard to express statically
end)

print("[events] dynamic event handlers loaded")
