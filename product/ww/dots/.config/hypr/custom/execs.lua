

-- cuprite surface: open noVNC in chromium app window (clipboard via navigator.clipboard).
-- vncviewer dropped 2026-11-03: FLTK event loop under XWayland never sees
-- Wayland→X11 ownership changes, so ClientCutText never fires and paste into
-- keeper is silently empty. noVNC uses the browser's native navigator.clipboard
-- which works directly on the Wayland clipboard.
hl.on("hyprland.start", function ()
  hl.exec_cmd("bash -c 'for i in $(seq 1 40); do curl -sf http://127.0.0.1:25234/json/version >/dev/null 2>&1 && break; sleep 1; done; if curl -sf http://127.0.0.1:25234/json/version >/dev/null 2>&1; then chromium --app=http://127.0.0.1:6080/vnc.html?autoconnect=true&resize=scale&quality=9&compression=1&reconnect=true&reconnect_delay=2000 & fi'")
end)
