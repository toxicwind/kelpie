#!/usr/bin/env bun
import { existsSync, readdirSync, readFileSync, writeFileSync } from "fs";
import { join } from "path";

const HOME = process.env.HOME || "/home/toxic";
const CONFIG_PATH = join(HOME, ".config", "quickshell", "config.json");

function scanDesktopApps() {
  const dirs = [
    "/usr/share/applications",
    join(HOME, ".local/share/applications"),
    "/var/lib/flatpak/exports/share/applications",
    join(HOME, ".local/share/flatpak/exports/share/applications"),
  ];
  const apps = [];
  const seen = new Set();
  const colors = ["#ff7eb6","#00d4ff","#06ffa5","#ffb86c","#bd93f9","#ff5555","#f1fa8c","#8be9fd"];

  for (const dir of dirs) {
    if (!existsSync(dir)) continue;
    for (const file of readdirSync(dir).filter(f => f.endsWith(".desktop"))) {
      try {
        const content = readFileSync(join(dir, file), "utf-8");
        const name = content.match(/^Name=(.+)$/m)?.[1]?.trim();
        const exec = content.match(/^Exec=(.+)$/m)?.[1]?.replace(/%[fFuU]/g, "").trim();
        const icon = content.match(/^Icon=(.+)$/m)?.[1]?.trim() || "application-x-executable";
        const cat = content.match(/^Categories=(.+)$/m)?.[1]?.split(";")[0] || "Other";
        const noDisplay = content.match(/^NoDisplay=true$/m);
        const hidden = content.match(/^Hidden=true$/m);
        if (!name || !exec || noDisplay || hidden) continue;
        const key = name + "|" + exec;
        if (seen.has(key)) continue;
        seen.add(key);
        apps.push({
          name, exec, icon, color: colors[apps.length % colors.length],
          category: cat, desktopId: file.replace(".desktop", "")
        });
      } catch {}
    }
  }
  return apps.sort((a,b) => a.name.localeCompare(b.name));
}

function main() {
  const apps = scanDesktopApps();
  let config = {};
  if (existsSync(CONFIG_PATH)) {
    try { config = JSON.parse(readFileSync(CONFIG_PATH, "utf-8")); } catch {}
  }
  config.macLauncher = { ...(config.macLauncher || {}), apps };
  writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2));
  console.log("[REFRESH] Scanned", apps.length, "applications");
}
main();
