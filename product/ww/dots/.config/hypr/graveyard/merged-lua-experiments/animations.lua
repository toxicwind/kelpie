-- hyprland/animations.lua
-- MAXIMAL FLUID ANIMATIONS — merged from official + end-4 + top community rices 2026
-- Goal: buttery, premium, "apple level" feel without sacrificing responsiveness.

-- High quality bezier curves (official + refined community favorites)
hl.curve("easeOutQuint",     { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
hl.curve("easeInOutCubic",   { type = "bezier", points = { {0.65, 0.05}, {0.36, 1} } })
hl.curve("linear",           { type = "bezier", points = { {0, 0}, {1, 1} } })
hl.curve("almostLinear",     { type = "bezier", points = { {0.5, 0.5}, {0.75, 1} } })
hl.curve("quick",            { type = "bezier", points = { {0.15, 0}, {0.1, 1} } })
hl.curve("smooth",           { type = "bezier", points = { {0.4, 0}, {0.2, 1} } })
hl.curve("snappy",           { type = "bezier", points = { {0.2, 0.8}, {0.1, 1} } })
hl.curve("gentle",           { type = "bezier", points = { {0.25, 0.1}, {0.25, 1} } })

-- Excellent springs (official + tuned)
hl.curve("easy",             { type = "spring", mass = 1, stiffness = 71.8, dampening = 15.83 })
hl.curve("snappySpring",     { type = "spring", mass = 1, stiffness = 120,  dampening = 18 })
hl.curve("softSpring",       { type = "spring", mass = 1.2, stiffness = 55, dampening = 14 })

-- ==================== GLOBAL / WORKSPACES ====================
hl.animation({ leaf = "global",        enabled = true, speed = 10,  bezier = "default" })
hl.animation({ leaf = "workspaces",    enabled = true, speed = 1.9, bezier = "almostLinear", style = "slide" })
hl.animation({ leaf = "workspacesIn",  enabled = true, speed = 1.2, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 1.9, bezier = "almostLinear", style = "fade" })

-- ==================== WINDOWS (the important fluid part) ====================
hl.animation({ leaf = "windows",       enabled = true, speed = 4.8, spring  = "easy",          style = "popin 88%" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 4.1, spring  = "easy",          style = "popin 87%" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 1.5, bezier = "linear",         style = "popin 87%" })

-- Border & angle (very premium feel)
hl.animation({ leaf = "border",        enabled = true, speed = 5.4, bezier = "easeOutQuint" })
hl.animation({ leaf = "borderangle",   enabled = true, speed = 8,   bezier = "linear" })

-- ==================== LAYERS (waybar, notifications, docks, etc.) ====================
hl.animation({ leaf = "layers",        enabled = true, speed = 3.8, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true, speed = 4.0, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 1.5, bezier = "linear",       style = "fade" })

hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.8, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.4, bezier = "almostLinear" })

-- ==================== FADE ====================
hl.animation({ leaf = "fade",          enabled = true, speed = 3.0, bezier = "quick" })
hl.animation({ leaf = "fadeIn",        enabled = true, speed = 1.7, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = 1.5, bezier = "almostLinear" })

-- Zoom / special effects
hl.animation({ leaf = "zoomFactor",    enabled = true, speed = 7,   bezier = "quick" })

-- Special workspace (very nice with springs)
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 5.5, spring = "softSpring" })

print("[animations] maximal fluid curves & springs loaded")
