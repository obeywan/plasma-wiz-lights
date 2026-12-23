import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

Item {
    id: root

    property var mainRoot: null
    property var service: null

    readonly property int onCount: mainRoot ? mainRoot.counts.on : 0
    readonly property bool showBadge: Plasmoid.configuration.showOnCountBadge && onCount > 0
    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
        || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property int configuredIconSize: Math.max(0, Plasmoid.configuration.panelIconSize || 0)
    readonly property int basePanelIconSize: configuredIconSize > 0
        ? configuredIconSize
        : (Kirigami.Units.iconSizes.smallMedium - 2)
    readonly property int availDim: Math.max(0, Math.min(root.width, root.height))
    readonly property int iconSize: {
        if (availDim <= 0) return basePanelIconSize
        if (!inPanel) return Math.max(Kirigami.Units.iconSizes.small, Math.round(availDim * 0.72))
        if (configuredIconSize > 0) return Math.max(12, Math.min(configuredIconSize, availDim - 2))
        return Math.max(14, Math.min(Kirigami.Units.iconSizes.smallMedium - 2, Math.round(availDim * 0.78)))
    }

    Layout.minimumWidth: Kirigami.Units.iconSizes.small
    Layout.minimumHeight: Kirigami.Units.iconSizes.small
    Layout.preferredWidth: inPanel
        ? Math.max(Kirigami.Units.iconSizes.smallMedium, basePanelIconSize + Kirigami.Units.smallSpacing * 2)
        : Kirigami.Units.iconSizes.medium
    Layout.preferredHeight: inPanel
        ? Math.max(Kirigami.Units.iconSizes.smallMedium, basePanelIconSize + Kirigami.Units.smallSpacing * 2)
        : Kirigami.Units.iconSizes.medium

    Kirigami.Icon {
        id: bulbIcon
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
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
        anchors.rightMargin: -2
        anchors.bottomMargin: -2
        height: Math.max(11, Math.round(bulbIcon.height * 0.52))
        width: Math.max(height, badgeLabel.implicitWidth + 5)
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
