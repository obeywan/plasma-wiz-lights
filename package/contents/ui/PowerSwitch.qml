import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: root

    property bool activeState: false
    property bool pending: false
    property bool canToggle: true
    property bool hasCursor: false
    property string tooltipText: ""

    signal toggledRequest()

    implicitWidth: sw.implicitWidth + 6
    implicitHeight: sw.implicitHeight + 6

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: "transparent"
        border.color: root.hasCursor ? Kirigami.Theme.highlightColor : "transparent"
        border.width: root.hasCursor ? 1.5 : 0
    }

    PlasmaComponents.Switch {
        id: sw
        anchors.centerIn: parent
        checked: root.activeState
        enabled: root.canToggle && !root.pending
        opacity: root.pending ? 0.6 : 1.0
        focusPolicy: Qt.NoFocus

        onToggled: {
            // Re-establish declarative binding so clicks do not permanently break state sync
            checked = Qt.binding(function() { return root.activeState })
            root.toggledRequest()
        }

        PlasmaComponents.ToolTip.visible: hovered && root.tooltipText !== ""
        PlasmaComponents.ToolTip.text: root.tooltipText
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    }
}
