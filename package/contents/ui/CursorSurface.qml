import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: root

    property bool hasCursor: false
    property color normalColor: "transparent"

    radius: Kirigami.Units.smallSpacing
    color: root.hasCursor
        ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.14)
        : root.normalColor
    border.color: root.hasCursor ? Kirigami.Theme.highlightColor : "transparent"
    border.width: root.hasCursor ? 1.5 : 0

    Behavior on color {
        ColorAnimation { duration: 90 }
    }
}
