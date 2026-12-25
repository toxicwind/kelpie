-- Monitor configuration
-- This file is loaded by hyprland.lua (nwg-displays support block)
-- Do NOT use monitors.conf — this is a Lua config, only monitors.lua works
--
-- ══ MONITOR NAMING DOCTRINE (2026-11-03, architect) — UNIVERSAL ═════════
-- Physical names (DP-1/DP-2/Xvnc) churn with cables, GPUs, and VMs. Every
-- surface in the pens is named by ROLE. THE THREE NAMES:
--
--   1. leftHorizontalMonitor — the landscape working screen (physical).
--      Today: DP-1, 2560x1440. Agent sessions, bars, the normal grid.
--
--   2. rightVerticalMonitor  — the portrait agent-lane surface (physical).
--      Today: DP-2, 2560x1440 rotated 90° → 1440x2560. Top = agentMonitor
--      feed, bottom = the grid.
--
--   3. agentMonitor          — the agent's OWN desktop (virtual). Today:
--      Xvnc :99, 1440x2560 portrait, openbox+tint2, cuprite chromium
--      (CDP :25234), VNC :5900. Viewed inside rightVerticalMonitor.
--
-- THE ROLE NAMES ARE THE CONTRACT. When hardware changes (new GPU, cable
-- swap, monitor swap), only the "Today:" mapping below changes — every
-- window rule, workspace rule, anchor, script, and doc keeps using roles.
-- scripts resolve roles via: pens/kelpie/products/ww/bin/monitor-role.sh
--
-- Today's mapping (the ONLY hardware-specific lines):
--   leftHorizontalMonitor = DP-1
--   rightVerticalMonitor  = DP-2 (transform 1)
--   agentMonitor          = :99 (Xvnc)

hl.monitor({
    output = "DP-1",  -- leftHorizontalMonitor
    mode = "2560x1440@59.95",
    position = "0x0",
    scale = 1
})

hl.monitor({
    output = "DP-2",  -- rightVerticalMonitor (portrait)
    mode = "2560x1440@59.95",
    position = "2560x0",
    scale = 1,
    transform = 1  -- 90° clockwise = portrait/vertical
})
