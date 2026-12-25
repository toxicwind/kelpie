import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets

// KernelProfiles — live limine kernel-profile indicator for the bar.
// Polls ui/kernel-profiles-monitor.sh and shows the booted profile slug.
//   exact           → normal color
//   DRIFT_EXPLAINED → amber: known-removed tokens, resolves on next reboot
//   DRIFT           → red: unexplained divergence, investigate
// Click re-polls immediately. Profile switching lives on SUPER+K (cycles)
// and the kernel-profiles-cli.sh CLI — this widget is display-only.
Item {
    id: root
    property bool vertical: false
    property string profile: "…"
    property string bootState: "exact"
    property bool configDirty: false
    property int pollInterval: 30000

    readonly property bool drift: root.bootState === "DRIFT"
    readonly property bool driftExplained: root.bootState === "DRIFT_EXPLAINED"

    implicitWidth: label.implicitWidth + 8
    implicitHeight: Appearance.sizes.barHeight
    visible: width > 0 && height > 0

    Process {
        id: monitorProc
        command: ["bash", monitorScriptPath()]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=")
                    if (i < 0) continue
                    const k = line.slice(0, i), v = line.slice(i + 1)
                    if (k === "booted_profile") root.profile = v
                    else if (k === "boot_state") root.bootState = v
                    else if (k === "config_drift") root.configDirty = (v !== "clean")
                }
            }
        }
    }

    function monitorScriptPath(): string {
        const override = Quickshell.env("KERNEL_PROFILES_ROOT")
        if (override && override.length > 0) return override + "/ui/kernel-profiles-monitor.sh"
        return "/home/toxic/pens/ranch/shell/ii/system-tuning/limine/kernel-profiles/ui/kernel-profiles-monitor.sh"
    }

    Timer {
        interval: root.pollInterval
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { if (!monitorProc.running) monitorProc.running = true }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        onClicked: { if (!monitorProc.running) monitorProc.running = true }
    }

    StyledText {
        id: label
        anchors.centerIn: parent
        text: (root.drift ? "⚠ " : root.driftExplained ? "◐ " : "") + root.profile
        font.pixelSize: Appearance.font.pixelSize.small
        color: root.drift
            ? Appearance.colors.colError
            : (root.configDirty || root.driftExplained)
                ? Appearance.m3colors.m3tertiary
                : Appearance.colors.colOnSurfaceVariant
    }

    StyledToolTip {
        extraVisibleCondition: mouseArea.containsMouse
        text: root.drift
            ? "Kernel profile DRIFT: running kernel differs from profile '" + root.profile + "' — investigate"
            : root.driftExplained
                ? "Booted '" + root.profile + "' with known-removed parameters — resolves on next reboot"
                : "Booted kernel profile: " + root.profile
    }
}
