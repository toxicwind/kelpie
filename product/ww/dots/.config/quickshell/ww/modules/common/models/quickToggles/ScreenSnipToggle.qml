import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.utils

QuickToggleModel {
    name: Translation.tr("Screen snip")
    hasStatusText: false
    toggled: false
    icon: "screenshot_region"

    mainAction: () => {
        GlobalStates.sidebarRightOpen = false;
        delayedActionTimer.start();
    }
    Timer {
        id: delayedActionTimer
        interval: 300
        repeat: false
        onTriggered: {
            // Socket-free primary path. The script owns the recursive
            // multifallback (direct -> ipc -> hyprshot -> self-heal -> recurse),
            // so we never spawn a second quickshell from here.
            Quickshell.execDetached([
                "bash", Quickshell.shellPath("scripts/screenshot-region.sh"), "auto"
            ]);
        }
    }

    tooltipText: Translation.tr("Screen snip")
}
