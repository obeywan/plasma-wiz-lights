import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: root

    property color dotColor: "#FFA757"
    property bool lit: false
    property real dotSize: Math.round(Kirigami.Units.smallSpacing * 2.5)

    implicitWidth: dotSize
    implicitHeight: dotSize
    width: dotSize
    height: dotSize
    radius: width / 2
    color: root.lit
        ? root.dotColor
        : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.16)
    border.color: root.lit
        ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.35)
        : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.28)
    border.width: 1

    Behavior on color {
        ColorAnimation { duration: Kirigami.Units.shortDuration }
    }
}
