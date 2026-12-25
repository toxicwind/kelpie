import qs.modules.common
import qs.modules.common.widgets
import QtQuick

RippleButton {
    id: button

    required default property Item content
    property bool extraActiveCondition: false
    property string toolTipText: ""

    implicitHeight: Math.max(content.implicitHeight, 26, content.implicitHeight)
    implicitWidth: implicitHeight
    contentItem: content

    StyledToolTip {
        extraVisibleCondition: button.toolTipText.length > 0
        text: button.toolTipText
    }
}
