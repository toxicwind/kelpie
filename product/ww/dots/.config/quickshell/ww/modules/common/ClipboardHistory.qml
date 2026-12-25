pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland


import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Loader {
    id: rootLoader
    active: rootLoader.showPopup

    property bool showPopup: false
    property string searchQuery: ""
    property int currentIndex: 0

    function toggle() {
        rootLoader.showPopup = !rootLoader.showPopup
    }

    function hide() {
        rootLoader.showPopup = false
    }

    sourceComponent: FloatingWindow {
        id: root
        visible: rootLoader.showPopup
        title: "Clipboard History"
        implicitWidth: 480
        implicitHeight: 600
        color: Appearance.colors.colLayer0

        onVisibleChanged: {
            if (rootLoader.showPopup) {
                Cliphist.refresh()
                searchField.text = ""
                searchField.forceActiveFocus()
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "📋"
                font.pixelSize: 20
                color: Appearance.colors.colPrimary
            }

            Text {
                text: "Clipboard History"
                font.pixelSize: 16
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
                Layout.fillWidth: true
            }

            // Entry count badge
            Rectangle {
                width: countText.implicitWidth + 12
                height: 20
                radius: 10
                color: Appearance.colors.colLayer2

                Text {
                    id: countText
                    anchors.centerIn: parent
                    text: entryList.count.toString()
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer2
                }
            }

            Button {
                text: "Clear All"
                onClicked: Cliphist.wipe()
                background: Rectangle {
                    color: Appearance.colors.colLayer1
                    radius: 6
                }
                contentItem: Text {
                    text: "Clear All"
                    color: Appearance.colors.colOnLayer0
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        // Search field
        Rectangle {
            Layout.fillWidth: true
            height: 36
            radius: 8
            color: Appearance.colors.colLayer1
            border.color: Appearance.colors.colOutlineVariant

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    text: "🔍"
                    font.pixelSize: 18
                    color: Appearance.colors.colOnLayer1
                }

                TextField {
                    id: searchField
                    Layout.fillWidth: true
                    placeholderText: "Search clipboard..."
                    font.pixelSize: 14
                    color: Appearance.colors.colOnLayer1
                    background: null
                    onTextChanged: {
                        rootLoader.searchQuery = text
                        rootLoader.currentIndex = 0
                        entryList.currentIndex = 0
                    }
                    Keys.onEscapePressed: rootLoader.hide()
                    Keys.onDownPressed: {
                        if (entryList.count > 0) {
                            rootLoader.currentIndex = Math.min(rootLoader.currentIndex + 1, entryList.count - 1)
                            entryList.currentIndex = rootLoader.currentIndex
                            entryList.positionViewAtIndex(rootLoader.currentIndex, ListView.Contain)
                        }
                    }
                    Keys.onUpPressed: {
                        if (entryList.count > 0) {
                            rootLoader.currentIndex = Math.max(rootLoader.currentIndex - 1, 0)
                            entryList.currentIndex = rootLoader.currentIndex
                            entryList.positionViewAtIndex(rootLoader.currentIndex, ListView.Contain)
                        }
                    }
                    Keys.onReturnPressed: {
                        if (entryList.count > 0 && rootLoader.currentIndex < entryList.count) {
                            const entry = entryList.model[rootLoader.currentIndex]
                            Cliphist.copy(entry)
                            rootLoader.hide()
                        }
                    }
                }
            }
        }

        // Entry list
        ListView {
            id: entryList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: Cliphist.fuzzyQuery(rootLoader.searchQuery)

            delegate: Rectangle {
                id: entryDelegate
                required property var modelData
                required property int index

                width: entryList.width
                height: 56
                radius: 8
                color: index === rootLoader.currentIndex ? Appearance.colors.colLayer2 : (entryMouseArea.containsMouse ? Appearance.colors.colLayer1 : Appearance.colors.colLayer0)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 8

                    // Image preview or icon
                    Loader {
                        active: Cliphist.entryIsImage(entryDelegate.modelData)
                        sourceComponent: CliphistImage {
                            entry: entryDelegate.modelData
                            maxWidth: 40
                            maxHeight: 40
                        }
                    }

                    Text {
                        visible: !Cliphist.entryIsImage(entryDelegate.modelData)
                        text: {
                            const entry = entryDelegate.modelData
                            if (entry.includes("http")) return "🔗"
                            if (entry.includes("sudo") || entry.includes("git")) return "⌨"
                            return "📋"
                        }
                        font.pixelSize: 20
                        color: Appearance.colors.colOnLayer1
                    }

                    Text {
                        Layout.fillWidth: true
                        text: StringUtils.cleanCliphistEntry(entryDelegate.modelData)
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                        font.pixelSize: 13
                        color: Appearance.colors.colOnLayer0
                    }

                    // Action buttons
                    RowLayout {
                        spacing: 4

                        ToolButton {
                            icon.name: "content_copy"
                            onClicked: Cliphist.copy(entryDelegate.modelData)
                            ToolTip.text: "Copy"
                            ToolTip.visible: hovered
                        }

                        ToolButton {
                            icon.name: "delete"
                            onClicked: Cliphist.deleteEntry(entryDelegate.modelData)
                            ToolTip.text: "Delete"
                            ToolTip.visible: hovered
                        }
                    }
                }

                MouseArea {
                    id: entryMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Cliphist.copy(entryDelegate.modelData)
                }
            }

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }
        }

        // Empty state
        Text {
            visible: entryList.count === 0
            text: "No clipboard history yet"
            font.pixelSize: 14
            color: Appearance.colors.colOnLayer0
            Layout.alignment: Qt.AlignHCenter
        }
    }

    // Auto-refresh timer for live clipboard updates
    Timer {
        id: refreshTimer
        interval: 2000
        repeat: true
        running: rootLoader.showPopup
        onTriggered: Cliphist.refresh()
    }
}

}
