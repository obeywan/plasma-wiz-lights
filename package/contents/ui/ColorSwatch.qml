import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../code/Model.js" as Model

Item {
    id: root

    property string swatchColor: "#FFFFFF"
    property bool muted: false
    property string tooltip: ""
    property bool selected: false
    property bool hasCursor: false

    signal chosen()
    signal rightChosen()
    signal hovered(bool isHovered)

    implicitWidth: Kirigami.Units.gridUnit * 1.15
    implicitHeight: width

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: width / 2
        color: "transparent"
        border.color: root.hasCursor
            ? (root.selected ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor)
            : Kirigami.Theme.highlightColor
        border.width: 2
        visible: root.selected || root.hasCursor
        opacity: (root.selected || root.hasCursor) ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 100 } }
    }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.muted ? Model.mutedColor(root.swatchColor) : root.swatchColor
        opacity: root.muted ? 0.65 : 1.0
        border.color: (root.selected || root.hasCursor)
            ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.55)
            : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.28)
        border.width: 1
        scale: (swatchMouse.containsMouse || root.hasCursor) ? 1.14 : 1.0

        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    MouseArea {
        id: swatchMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: root.hovered(containsMouse)
        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) root.rightChosen()
            else root.chosen()
        }

        PlasmaComponents.ToolTip.visible: containsMouse && root.tooltip !== ""
        PlasmaComponents.ToolTip.text: root.tooltip
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    }
}
