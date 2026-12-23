import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid

Item {
    id: root

    property var mainRoot: null
    property var service: null

    readonly property int onCount: mainRoot ? mainRoot.counts.on : 0
    readonly property bool showBadge: Plasmoid.configuration.showOnCountBadge && onCount > 0

    Layout.minimumWidth: Kirigami.Units.iconSizes.smallMedium
    Layout.minimumHeight: Kirigami.Units.iconSizes.smallMedium
    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
    Layout.preferredHeight: Kirigami.Units.iconSizes.medium

    Kirigami.Icon {
        id: bulbIcon
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height)
        height: width
        source: Qt.resolvedUrl("../icons/bulb.svg")
        isMask: true
        active: mouseArea.containsMouse
        color: root.onCount > 0 ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor

        Behavior on color {
            ColorAnimation { duration: Kirigami.Units.shortDuration }
        }
    }

    Rectangle {
        visible: root.showBadge
        anchors.right: bulbIcon.right
        anchors.bottom: bulbIcon.bottom
        anchors.rightMargin: -1
        anchors.bottomMargin: -1
        height: Math.max(12, Math.round(bulbIcon.height * 0.48))
        width: Math.max(height, badgeLabel.implicitWidth + 6)
        radius: height / 2
        color: Kirigami.Theme.highlightColor
        border.color: Kirigami.Theme.backgroundColor
        border.width: 1

        PlasmaComponents.Label {
            id: badgeLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.onCount > 99 ? "99+" : String(root.onCount)
            color: Kirigami.Theme.highlightedTextColor
            font.pixelSize: Math.max(8, Math.round(parent.height * 0.68))
            font.bold: true
            lineHeight: 1.0
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onClicked: function(mouse) {
            if (!root.mainRoot) return
            if (mouse.button === Qt.MiddleButton) {
                var action = String(Plasmoid.configuration.middleClickAction || "toggleAll")
                if (action === "toggleAll") {
                    root.mainRoot.toggleAll(root.mainRoot.counts.on === 0)
                } else if (action === "scan" && root.service) {
                    root.service.scan()
                }
            } else {
                root.mainRoot.expanded = !root.mainRoot.expanded
            }
        }
    }
}
