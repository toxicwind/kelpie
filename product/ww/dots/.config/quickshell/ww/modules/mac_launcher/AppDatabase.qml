import QtQuick

QtObject {
    property var apps: [
    {
        "name": "About Xfce",
        "exec": "xfce4-about",
        "icon": "org.xfce.about",
        "category": "Utility",
        "color": "#bd93f9"
    },
    {
        "name": "Advanced Network Configuration",
        "exec": "nm-connection-editor",
        "icon": "preferences-system-network",
        "category": "GNOME",
        "color": "#ff7eb6"
    },
    {
        "name": "Alacritty",
        "exec": "alacritty",
        "icon": "Alacritty",
        "category": "System",
        "color": "#8be9fd"
    },
    {
        "name": "Antigravity",
        "exec": "/usr/local/bin/antigravity",
        "icon": "antigravity",
        "category": "Development",
        "color": "#00d4ff"
    },
    {
        "name": "Antigravity",
        "exec": "/home/toxic/Applications/antigravity/antigravity",
        "icon": "antigravity",
        "category": "Development",
        "color": "#8be9fd"
    },
    {
        "name": "Antigravity IDE",
        "exec": "/usr/local/bin/antigravity-ide",
        "icon": "antigravity-ide",
        "category": "Development",
        "color": "#06ffa5"
    },
    {
        "name": "Antigravity IDE (Fixed)",
        "exec": "env AG_IDE_USER_DATA_DIR=/home/toxic/.antigravity-ide SHELL=/usr/bin/bash /opt/antigravity-ide/Antigravity-IDE/antigravity-ide --enable-proposed-api ms-python.python --enable-proposed-api ms-python.vscode-python-envs --enable-proposed-api github.copilot-chat --enable-proposed-api ms-toolsai.jupyter",
        "icon": "/opt/antigravity-ide/Antigravity-IDE/resources/app/resources/linux/code.png",
        "category": "Development",
        "color": "#ff7eb6"
    },
    {
        "name": "Avahi SSH Server Browser",
        "exec": "/usr/bin/bssh",
        "icon": "network-wired",
        "category": "GNOME",
        "color": "#00d4ff"
    },
    {
        "name": "Avahi VNC Server Browser",
        "exec": "/usr/bin/bvnc",
        "icon": "network-wired",
        "category": "GNOME",
        "color": "#06ffa5"
    },
    {
        "name": "Avahi Zeroconf Browser",
        "exec": "/usr/bin/avahi-discover",
        "icon": "network-wired",
        "category": "GNOME",
        "color": "#ff7eb6"
    },
    {
        "name": "BambuStudio",
        "exec": "/usr/bin/bambu-studio",
        "icon": "BambuStudio",
        "category": "Utility",
        "color": "#ff7eb6"
    },
    {
        "name": "Bitwarden",
        "exec": "bitwarden-desktop",
        "icon": "bitwarden",
        "category": "Utility",
        "color": "#ff5555"
    },
    {
        "name": "Bluetooth Adapters",
        "exec": "blueman-adapters",
        "icon": "blueman-device",
        "category": "X-XFCE",
        "color": "#ff5555"
    },
    {
        "name": "Bluetooth Manager",
        "exec": "blueman-manager",
        "icon": "blueman",
        "category": "GTK",
        "color": "#f1fa8c"
    },
    {
        "name": "btop++",
        "exec": "btop",
        "icon": "btop",
        "category": "System",
        "color": "#bd93f9"
    },
    {
        "name": "Btrfs Assistant",
        "exec": "btrfs-assistant-launcher",
        "icon": "btrfs-assistant",
        "category": "System",
        "color": "#ff5555"
    },
    {
        "name": "Bulk Rename",
        "exec": "thunar --bulk-rename",
        "icon": "org.xfce.thunar",
        "category": "Utility",
        "color": "#00d4ff"
    },
    {
        "name": "CachyOS Hello",
        "exec": "/usr/bin/cachyos-hello",
        "icon": "org.cachyos.hello",
        "category": "GNOME",
        "color": "#ffb86c"
    },
    {
        "name": "CachyOS Kernel Manager",
        "exec": "cachyos-kernel-manager",
        "icon": "org.cachyos.KernelManager",
        "category": "Qt",
        "color": "#ffb86c"
    },
    {
        "name": "CachyOS Package Installer",
        "exec": "/usr/bin/cachyos-pi",
        "icon": "cachyos-pi",
        "category": "System",
        "color": "#ffb86c"
    },
    {
        "name": "Chromium",
        "exec": "/usr/bin/chromium",
        "icon": "chromium",
        "category": "Network",
        "color": "#f1fa8c"
    },
    {
        "name": "CloudStream",
        "exec": "waydroid app launch com.lagradost.cloudstream3",
        "icon": "/home/toxic/.local/share/waydroid/data/icons/com.lagradost.cloudstream3.png",
        "category": "X-WayDroid-App",
        "color": "#ff5555"
    },
    {
        "name": "CMake",
        "exec": "cmake-gui",
        "icon": "CMakeSetup",
        "category": "Development",
        "color": "#ff5555"
    },
    {
        "name": "Discord",
        "exec": "/usr/bin/discord",
        "icon": "discord",
        "category": "Network",
        "color": "#8be9fd"
    },
    {
        "name": "Dolphin",
        "exec": "dolphin",
        "icon": "org.kde.dolphin",
        "category": "Qt",
        "color": "#ffb86c"
    },
    {
        "name": "Easy Effects",
        "exec": "easyeffects",
        "icon": "com.github.wwmm.easyeffects",
        "category": "AudioVideo",
        "color": "#ff5555"
    },
    {
        "name": "Electron 37",
        "exec": "electron37",
        "icon": "electron37",
        "category": "Development",
        "color": "#bd93f9"
    },
    {
        "name": "File Roller",
        "exec": "file-roller",
        "icon": "org.gnome.FileRoller",
        "category": "GTK",
        "color": "#f1fa8c"
    },
    {
        "name": "Files",
        "exec": "nautilus --new-window",
        "icon": "org.gnome.Nautilus",
        "category": "GNOME",
        "color": "#06ffa5"
    },
    {
        "name": "Firefox",
        "exec": "/usr/lib/firefox/firefox",
        "icon": "firefox",
        "category": "GNOME",
        "color": "#bd93f9"
    },
    {
        "name": "Firefox",
        "exec": "env MOZ_DISABLE_RDD_SANDBOX=1 /usr/lib/firefox/firefox",
        "icon": "firefox",
        "category": "GNOME",
        "color": "#00d4ff"
    },
    {
        "name": "FontForge",
        "exec": "fontforge",
        "icon": "org.fontforge.FontForge",
        "category": "Graphics",
        "color": "#bd93f9"
    },
    {
        "name": "Foot",
        "exec": "wezterm start",
        "icon": "foot",
        "category": "System",
        "color": "#06ffa5"
    },
    {
        "name": "Foot Client",
        "exec": "footclient",
        "icon": "foot",
        "category": "System",
        "color": "#f1fa8c"
    },
    {
        "name": "Foot Server",
        "exec": "foot --server",
        "icon": "foot",
        "category": "System",
        "color": "#ff5555"
    },
    {
        "name": "Ghostty",
        "exec": "/usr/bin/ghostty --gtk-single-instance=true",
        "icon": "com.mitchellh.ghostty",
        "category": "System",
        "color": "#8be9fd"
    },
    {
        "name": "Goverlay",
        "exec": "goverlay",
        "icon": "io.github.benjamimgois.goverlay",
        "category": "Game",
        "color": "#ff5555"
    },
    {
        "name": "Gromit-MPX",
        "exec": "gromit-mpx",
        "icon": "net.christianbeier.Gromit-MPX",
        "category": "Graphics",
        "color": "#bd93f9"
    },
    {
        "name": "GTK Settings",
        "exec": "nwg-look",
        "icon": "nwg-look",
        "category": "GTK",
        "color": "#8be9fd"
    },
    {
        "name": "Hardware Locality lstopo",
        "exec": "lstopo",
        "icon": "hwloc",
        "category": "System",
        "color": "#ff7eb6"
    },
    {
        "name": "Haruna",
        "exec": "haruna",
        "icon": "haruna",
        "category": "Qt",
        "color": "#8be9fd"
    },
    {
        "name": "Heroic Games Launcher",
        "exec": "heroic",
        "icon": "com.heroicgameslauncher.hgl",
        "category": "Game",
        "color": "#bd93f9"
    },
    {
        "name": "himalaya",
        "exec": "himalaya",
        "icon": "application-x-executable",
        "category": "Application",
        "color": "#8be9fd"
    },
    {
        "name": "HP Device Manager",
        "exec": "hp-toolbox",
        "icon": "/usr/share/hplip/data/images/128x128/hp_logo.png",
        "category": "Application",
        "color": "#8be9fd"
    },
    {
        "name": "HP Scan",
        "exec": "/usr/bin/hp-uiscan",
        "icon": "/usr/share/icons/Humanity/devices/48/printer.svg",
        "category": "Graphics",
        "color": "#f1fa8c"
    },
    {
        "name": "Htop",
        "exec": "htop",
        "icon": "htop",
        "category": "System",
        "color": "#ff5555"
    },
    {
        "name": "HyprMod",
        "exec": "hyprmod",
        "icon": "io.github.bluemancz.hyprmod",
        "category": "Settings",
        "color": "#f1fa8c"
    },
    {
        "name": "Icon Browser",
        "exec": "yad-icon-browser",
        "icon": "yad",
        "category": "GTK",
        "color": "#bd93f9"
    },
    {
        "name": "ikhal",
        "exec": "ikhal",
        "icon": "x-office-calendar",
        "category": "Office",
        "color": "#f1fa8c"
    },
    {
        "name": "JADX GUI",
        "exec": "jadx-gui",
        "icon": "jadx",
        "category": "Development",
        "color": "#00d4ff"
    },
    {
        "name": "KDE System Settings",
        "exec": "systemsettings",
        "icon": "preferences-system",
        "category": "Qt",
        "color": "#ff7eb6"
    },
    {
        "name": "kitty",
        "exec": "kitty",
        "icon": "kitty",
        "category": "System",
        "color": "#ff7eb6"
    },
    {
        "name": "Konsole",
        "exec": "konsole",
        "icon": "utilities-terminal",
        "category": "Qt",
        "color": "#bd93f9"
    },
    {
        "name": "Kvantum Manager",
        "exec": "kvantummanager",
        "icon": "kvantum",
        "category": "Qt",
        "color": "#00d4ff"
    },
    {
        "name": "lf",
        "exec": "lf",
        "icon": "utilities-terminal",
        "category": "ConsoleOnly",
        "color": "#00d4ff"
    },
    {
        "name": "Limine-snapper-restore",
        "exec": "limine-snapper-restore",
        "icon": "LimineSnapperSync",
        "category": "Utility",
        "color": "#00d4ff"
    },
    {
        "name": "Links",
        "exec": "xlinks -g",
        "icon": "links-48x48.xpm",
        "category": "Network",
        "color": "#8be9fd"
    },
    {
        "name": "Lutris",
        "exec": "lutris",
        "icon": "net.lutris.Lutris",
        "category": "Game",
        "color": "#ff7eb6"
    },
    {
        "name": "Manage Printing",
        "exec": "xdg-open http://localhost:631/",
        "icon": "cups",
        "category": "System",
        "color": "#f1fa8c"
    },
    {
        "name": "Meld",
        "exec": "meld",
        "icon": "org.gnome.Meld",
        "category": "GTK",
        "color": "#ff7eb6"
    },
    {
        "name": "Micro",
        "exec": "micro",
        "icon": "micro",
        "category": "Utility",
        "color": "#f1fa8c"
    },
    {
        "name": "mpv Media Player",
        "exec": "mpv --player-operation-mode=pseudo-gui --",
        "icon": "mpv",
        "category": "AudioVideo",
        "color": "#f1fa8c"
    },
    {
        "name": "Neovim",
        "exec": "nvim",
        "icon": "nvim",
        "category": "Utility",
        "color": "#f1fa8c"
    },
    {
        "name": "Notmuch (emacs interface)",
        "exec": "notmuch-emacs-mua --hello",
        "icon": "emblem-mail",
        "category": "Network",
        "color": "#ffb86c"
    },
    {
        "name": "NVIDIA Nsight Compute",
        "exec": "/usr/bin/ncu-ui",
        "icon": "/usr/lib/nsight-compute/host/linux-desktop-glibc_2_11_3-x64/ncu-ui.png",
        "category": "Development",
        "color": "#ffb86c"
    },
    {
        "name": "NVIDIA Nsight Systems",
        "exec": "/usr/bin/nsys-ui",
        "icon": "/usr/lib/nsight-systems/host-linux-x64/nsys-ui.png",
        "category": "Development",
        "color": "#bd93f9"
    },
    {
        "name": "NVIDIA X Server Settings",
        "exec": "/usr/bin/nvidia-settings",
        "icon": "nvidia-settings",
        "category": "Settings",
        "color": "#ff5555"
    },
    {
        "name": "nvtop",
        "exec": "nvtop",
        "icon": "nvtop",
        "category": "System",
        "color": "#ff5555"
    },
    {
        "name": "Octopi",
        "exec": "/usr/bin/octopi",
        "icon": "octopi",
        "category": "System",
        "color": "#06ffa5"
    },
    {
        "name": "Octopi CacheCleaner",
        "exec": "/usr/bin/octopi-cachecleaner",
        "icon": "octopi",
        "category": "GNOME",
        "color": "#8be9fd"
    },
    {
        "name": "Octopi Notifier",
        "exec": "/usr/bin/octopi-notifier",
        "icon": "octopi",
        "category": "GNOME",
        "color": "#ff7eb6"
    },
    {
        "name": "Octopi Repository Editor",
        "exec": "/usr/bin/octopi-repoeditor",
        "icon": "octopi",
        "category": "GNOME",
        "color": "#00d4ff"
    },
    {
        "name": "OpenJDK Java 17 Console",
        "exec": "/usr/lib/jvm/java-17-openjdk/bin/jconsole",
        "icon": "java17-openjdk",
        "category": "Application",
        "color": "#00d4ff"
    },
    {
        "name": "OpenJDK Java 17 Shell",
        "exec": "/usr/lib/jvm/java-17-openjdk/bin/jshell",
        "icon": "java17-openjdk",
        "category": "Application",
        "color": "#06ffa5"
    },
    {
        "name": "OpenJDK Java 26 Console",
        "exec": "/usr/lib/jvm/java-26-openjdk/bin/jconsole",
        "icon": "java26-openjdk",
        "category": "Application",
        "color": "#8be9fd"
    },
    {
        "name": "OpenJDK Java 26 Shell",
        "exec": "/usr/lib/jvm/java-26-openjdk/bin/jshell",
        "icon": "java26-openjdk",
        "category": "Application",
        "color": "#ff7eb6"
    },
    {
        "name": "Print Settings",
        "exec": "system-config-printer",
        "icon": "printer",
        "category": "System",
        "color": "#00d4ff"
    },
    {
        "name": "Protontricks",
        "exec": "protontricks --no-term --gui",
        "icon": "wine",
        "category": "Utility",
        "color": "#ffb86c"
    },
    {
        "name": "PulseAudio Volume Control",
        "exec": "pavucontrol-qt",
        "icon": "multimedia-volume-control",
        "category": "Qt",
        "color": "#ffb86c"
    },
    {
        "name": "Qt Assistant",
        "exec": "assistant6",
        "icon": "assistant",
        "category": "Qt",
        "color": "#06ffa5"
    },
    {
        "name": "Qt D-Bus Viewer",
        "exec": "qdbusviewer6",
        "icon": "qdbusviewer",
        "category": "Qt",
        "color": "#ff5555"
    },
    {
        "name": "Qt Linguist",
        "exec": "linguist6",
        "icon": "linguist",
        "category": "Qt",
        "color": "#bd93f9"
    },
    {
        "name": "Qt V4L2 test Utility",
        "exec": "qv4l2",
        "icon": "qv4l2",
        "category": "AudioVideo",
        "color": "#f1fa8c"
    },
    {
        "name": "Qt V4L2 video capture utility",
        "exec": "qvidcap",
        "icon": "qvidcap",
        "category": "AudioVideo",
        "color": "#8be9fd"
    },
    {
        "name": "Qt Widgets Designer",
        "exec": "designer6",
        "icon": "designer",
        "category": "Qt",
        "color": "#ffb86c"
    },
    {
        "name": "Qt5 Settings",
        "exec": "qt5ct",
        "icon": "preferences-desktop-theme",
        "category": "Settings",
        "color": "#bd93f9"
    },
    {
        "name": "Qt6 Settings",
        "exec": "qt6ct",
        "icon": "preferences-desktop-theme",
        "category": "Settings",
        "color": "#ff7eb6"
    },
    {
        "name": "Rofi",
        "exec": "rofi -show",
        "icon": "rofi",
        "category": "System",
        "color": "#ffb86c"
    },
    {
        "name": "Rofi Theme Selector",
        "exec": "rofi-theme-selector",
        "icon": "rofi",
        "category": "System",
        "color": "#06ffa5"
    },
    {
        "name": "SchedExt GUI Manager",
        "exec": "scx-manager",
        "icon": "org.cachyos.scx-manager",
        "category": "Qt",
        "color": "#06ffa5"
    },
    {
        "name": "Shelly",
        "exec": "/usr/bin/shelly-ui",
        "icon": "shelly",
        "category": "System",
        "color": "#8be9fd"
    },
    {
        "name": "Show Me The Key",
        "exec": "/usr/bin/showmethekey-gtk",
        "icon": "one.alynx.showmethekey",
        "category": "Utility",
        "color": "#00d4ff"
    },
    {
        "name": "SongRec",
        "exec": "songrec gui",
        "icon": "re.fossplant.songrec",
        "category": "GTK",
        "color": "#ff7eb6"
    },
    {
        "name": "Spotify",
        "exec": "spotify --uri=",
        "icon": "spotify-client",
        "category": "Audio",
        "color": "#00d4ff"
    },
    {
        "name": "Spotify (adblock)",
        "exec": "env LD_PRELOAD=/usr/lib/spotify-adblock.so spotify --uri=",
        "icon": "spotify-client",
        "category": "Audio",
        "color": "#bd93f9"
    },
    {
        "name": "Spotify (Launcher)",
        "exec": "spotify-launcher",
        "icon": "spotify-launcher",
        "category": "Audio",
        "color": "#f1fa8c"
    },
    {
        "name": "Steam",
        "exec": "/usr/bin/steam",
        "icon": "steam",
        "category": "Network",
        "color": "#00d4ff"
    },
    {
        "name": "System Settings",
        "exec": "systemsettings",
        "icon": "preferences-system",
        "category": "Qt",
        "color": "#00d4ff"
    },
    {
        "name": "Telegram",
        "exec": "Telegram --",
        "icon": "org.telegram.desktop",
        "category": "Chat",
        "color": "#06ffa5"
    },
    {
        "name": "Thunar File Manager",
        "exec": "thunar",
        "icon": "org.xfce.thunar",
        "category": "System",
        "color": "#ffb86c"
    },
    {
        "name": "Thunar Preferences",
        "exec": "thunar-settings",
        "icon": "org.xfce.thunar",
        "category": "XFCE",
        "color": "#06ffa5"
    },
    {
        "name": "Upscayl",
        "exec": "upscayl",
        "icon": "org.upscayl.Upscayl",
        "category": "Graphics",
        "color": "#f1fa8c"
    },
    {
        "name": "uuctl",
        "exec": "uuctl",
        "icon": "applications-system",
        "category": "Utility",
        "color": "#ffb86c"
    },
    {
        "name": "Vim",
        "exec": "vim",
        "icon": "gvim",
        "category": "Utility",
        "color": "#06ffa5"
    },
    {
        "name": "Visual Studio Code - Insiders",
        "exec": "code-insiders",
        "icon": "vscode-insiders",
        "category": "TextEditor",
        "color": "#ff5555"
    },
    {
        "name": "Volume Control",
        "exec": "pavucontrol",
        "icon": "org.pulseaudio.pavucontrol",
        "category": "AudioVideo",
        "color": "#ff7eb6"
    },
    {
        "name": "Waydroid",
        "exec": "waydroid",
        "icon": "waydroid",
        "category": "X-WayDroid-App",
        "color": "#ff7eb6"
    },
    {
        "name": "WezTerm",
        "exec": "wezterm start --cwd .",
        "icon": "org.wezfurlong.wezterm",
        "category": "System",
        "color": "#ffb86c"
    },
    {
        "name": "Winetricks",
        "exec": "winetricks --gui",
        "icon": "winetricks",
        "category": "Utility",
        "color": "#bd93f9"
    },
    {
        "name": "X2Go Client",
        "exec": "x2goclient",
        "icon": "x2goclient",
        "category": "Qt",
        "color": "#06ffa5"
    },
    {
        "name": "XDvi",
        "exec": "xdvi",
        "icon": "application-x-executable",
        "category": "Graphics",
        "color": "#8be9fd"
    },
    {
        "name": "xgps",
        "exec": "xgps",
        "icon": "/usr/share/gpsd/icons/gpsd-logo.png",
        "category": "Application",
        "color": "#06ffa5"
    },
    {
        "name": "xgpsspeed",
        "exec": "xgpsspeed",
        "icon": "/usr/share/gpsd/icons/gpsd-logo.png",
        "category": "Application",
        "color": "#ffb86c"
    },
    {
        "name": "YAD settings",
        "exec": "yad-settings",
        "icon": "yad",
        "category": "GTK",
        "color": "#ff5555"
    }
]
}
