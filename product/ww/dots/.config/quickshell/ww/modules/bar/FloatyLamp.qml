// FloatyLamp.qml — agent-controls floaty STOPLIGHT widget in the ii bar.
// Reads the keeper-floaty service (:4747 /state) and renders a compact
// colored lamp: red (waiting, agent needs you) / yellow (busy) / green (idle).
// Mirrors the ActiveWindow bar-widget style (qs.modules.common + Appearance).
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

Item {
    id: root
    required property string lampState
    property int shownWidthThreshold: 1280
    implicitWidth: col.implicitWidth

    function lampColor(state) {
        if (state === "waiting") return "#ff5555"
        if (state === "busy")    return "#fae900"
        if (state === "idle")    return "#50fa7b"
        return "#666666"
    }

    ColumnLayout {
        id: col
        anchors.verticalCenter: parent.verticalCenter
        spacing: -4
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 5
            Rectangle {
                width: 10; height: 10; radius: 5
                color: root.lampColor(root.lampState)
            }
            StyledText {
                text: root.lampState === "waiting" ? "? agent needs you" :
                      root.lampState === "busy" ? "agent working" : "agent ok"
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }
}