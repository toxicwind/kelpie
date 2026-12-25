import "modules/mac_launcher"
//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Remove two slashes below and adjust the value to change the UI scale
////@ pragma Env QT_SCALE_FACTOR=1

import "modules/common"
import "services"
import "panelFamilies"

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    id: root

    // Stuff for every panel family
    ReloadPopup {}

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Hyprsunset.load()
        FirstRunExperience.load()
        ConflictKiller.load()
        Cliphist.refresh()
        Wallpapers.load()
        Updates.load()
        root.pruneStaleQsSockets()
    }

    // Self-heal: remove quickshell IPC socket dirs left behind by a crashed
    // instance so the next `ipc call` connects to the live instance instead of
    // spawning a duplicate bar. Runs at every launch (incl. crash-restart).
    function pruneStaleQsSockets() {
        Quickshell.execDetached([
            "bash", Quickshell.shellPath("scripts/prune-stale-sockets.sh")
        ])
    }


    // Panel families
    property list<string> families: ["ii", "waffle"]
    function cyclePanelFamily() {
        const currentIndex = families.indexOf(Config.options.panelFamily)
        const nextIndex = (currentIndex + 1) % families.length
        Config.options.panelFamily = families[nextIndex]
    }

    component PanelFamilyLoader: LazyLoader {
        required property string identifier
        property bool extraCondition: true
        active: Config.ready && Config.options.panelFamily === identifier && extraCondition
    }
    
    PanelFamilyLoader {
        identifier: "ii"
        component: IllogicalImpulseFamily {}
    }

    PanelFamilyLoader {
        identifier: "waffle"
        component: WaffleFamily {}
    }


    // Shortcuts
    IpcHandler {
        target: "panelFamily"

        function cycle(): void {
            root.cyclePanelFamily()
        }
    }

    GlobalShortcut {
        name: "panelFamilyCycle"
        description: "Cycles panel family"

        onPressed: root.cyclePanelFamily()
    }
    // Clipboard history popup
    ClipboardHistory { id: clipboardHistory }

    IpcHandler {
        target: "clipboardHistory"

        function toggle(): void {
            clipboardHistory.toggle()
        }

        function show(): void {
            clipboardHistory.showPopup = true
        }

        function hide(): void {
            clipboardHistory.showPopup = false
        }
    }

    MacLauncher { id: macLauncher }
}

