-- custom/cuprite.lua — DP-2 cuprite surface: top = browser, bottom = grid.
-- DP-2 logical layout: 2560x1440 at (2560,0), transform=1 (visual portrait).
-- The cuprite VNC viewer is anchored TOP-LEFT of DP-2 (the "locked space"):
-- 1440w x 1700h, mouse-first (drag/click into it freely), never steals focus
-- (no_initial_focus), parked on ws2 so grid windows live below it.
-- REQUIRES: cuprite daemon up (CDP :25234) + Xvnc :99; execs.lua autostarts
-- the viewer once reachable.
--
-- Verified semantics (2026-11-02, live): `size` is ABSOLUTE; `move` is a
-- DELTA from the monitor origin (move={0,0} → window lands at 2560,0, NOT
-- 5120,0). Rules bind at WINDOW MAP TIME, so a viewer that started before
-- the rule exists keeps its old geometry — respawn to apply.

-- cuprite viewer: top-left-of-DP-2 browser surface (never steals focus).
-- noVNC (cuprite surface) — chromium --app on workspace 2 (clipboard via navigator.clipboard)

-- cuprite's own chromium lives on Xvnc :99 (never a Hyprland window); if it
-- ever surfaces, park it on special:cuprite, out of the workspaces.
hl.window_rule({ match = { class = "^(Chromium|chromium-browser)$" }, float = true, no_initial_focus = true, no_focus = true, workspace = "special:cuprite" })