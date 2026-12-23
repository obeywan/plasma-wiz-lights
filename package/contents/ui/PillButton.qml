import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Rectangle {
    id: root

    property string label: ""
    property string tooltip: ""
    property bool accent: false
    property bool selected: false
    property bool hasCursor: false
    property string iconName: ""
    property string iconText: ""

    signal chosen()
    signal rightChosen()
    signal hovered(bool isHovered)

    readonly property color contentColor: root.accent
        ? Kirigami.Theme.highlightedTextColor
        : (root.selected ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor)

    implicitHeight: Math.max(Kirigami.Units.gridUnit * 1.35, pillRow.implicitHeight + Kirigami.Units.smallSpacing * 1.5)
    implicitWidth: pillRow.implicitWidth + Kirigami.Units.largeSpacing * 1.25
    radius: height / 2
    scale: pillMouse.pressed ? 0.95 : 1.0

    color: {
        if (root.accent) {
            if (pillMouse.pressed) return Qt.darker(Kirigami.Theme.highlightColor, 1.2)
            if (pillMouse.containsMouse || root.hasCursor) return Qt.darker(Kirigami.Theme.highlightColor, 1.08)
            return Kirigami.Theme.highlightColor
        }
        if (root.selected || pillMouse.pressed) {
            return Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.22)
        }
        if (pillMouse.containsMouse || root.hasCursor) {
            return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)
        }
        return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
    }

    border.color: {
        if (root.accent) {
            return root.hasCursor ? Kirigami.Theme.textColor : "transparent"
        }
        if (root.hasCursor) {
            return root.selected ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
        }
        if (root.selected) {
            return Kirigami.Theme.highlightColor
        }
        if (pillMouse.containsMouse) {
            return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.42)
        }
        return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.2)
    }
    border.width: (root.accent && !root.hasCursor) ? 0 : ((root.selected || root.hasCursor) ? 1.5 : 1)

    Behavior on scale { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }
    Behavior on color { ColorAnimation { duration: 80 } }

    Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            visible: root.iconName !== ""
            source: root.iconName
            isMask: true
            color: root.contentColor
            width: Kirigami.Units.iconSizes.small
            height: Kirigami.Units.iconSizes.small
            anchors.verticalCenter: parent.verticalCenter
        }

        PlasmaComponents.Label {
            visible: root.iconName === "" && root.iconText !== ""
            textFormat: Text.PlainText
            text: root.iconText
            color: root.contentColor
            font: Kirigami.Theme.smallFont
            anchors.verticalCenter: parent.verticalCenter
        }

        PlasmaComponents.Label {
            textFormat: Text.PlainText
            text: root.label
            color: root.contentColor
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.family: Kirigami.Theme.smallFont.family
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: pillMouse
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
