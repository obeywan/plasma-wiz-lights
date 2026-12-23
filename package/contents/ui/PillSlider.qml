import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: root

    property real minimum: 0
    property real maximum: 100
    property real value: 50
    property string sliderType: "brightness"

    property bool dragging: false
    property real dragValue: 50
    readonly property real displayValue: dragging ? dragValue : value
    readonly property real range: Math.max(0.0001, maximum - minimum)
    readonly property real fraction: Math.max(0, Math.min(1, (displayValue - minimum) / range))

    signal moved(real val)
    signal released(real val)

    implicitHeight: Kirigami.Units.gridUnit * 1.25
    implicitWidth: Kirigami.Units.gridUnit * 8

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: height / 2
        clip: true

        color: root.sliderType === "brightness"
            ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.2)
            : "transparent"

        Rectangle {
            visible: root.sliderType === "brightness"
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: parent.radius
            color: Kirigami.Theme.highlightColor
            width: Math.max(0, track.width * root.fraction)
        }

        gradient: root.sliderType === "temp"
            ? tempGradient
            : (root.sliderType === "color" ? colorGradient : null)

        Gradient {
            id: tempGradient
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#FFA550" }
            GradientStop { position: 0.5; color: "#FFFFFF" }
            GradientStop { position: 1.0; color: "#BCD4FF" }
        }

        Gradient {
            id: colorGradient
            orientation: Gradient.Horizontal
            GradientStop { position: 0.00; color: "#FF0000" }
            GradientStop { position: 0.17; color: "#FFFF00" }
            GradientStop { position: 0.33; color: "#00FF00" }
            GradientStop { position: 0.50; color: "#00FFFF" }
            GradientStop { position: 0.67; color: "#0000FF" }
            GradientStop { position: 0.83; color: "#FF00FF" }
            GradientStop { position: 1.00; color: "#FF0000" }
        }
    }

    Rectangle {
        id: knob
        width: 15
        height: width
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(root.width - width, (root.width - width) * root.fraction))
        color: "#FFFFFF"
        border.color: (area.containsMouse || area.pressed)
            ? Kirigami.Theme.highlightColor
            : Qt.rgba(0, 0, 0, 0.35)
        border.width: (area.containsMouse || area.pressed) ? 2 : 1
        scale: (area.containsMouse || area.pressed) ? 1.15 : 1.0

        Behavior on scale { NumberAnimation { duration: 80 } }
        Behavior on x {
            enabled: !root.dragging
            NumberAnimation { duration: 40 }
        }
    }

    function valueFromX(x) {
        var f = Math.max(0, Math.min(1, x / Math.max(1, root.width)))
        return root.minimum + f * (root.maximum - root.minimum)
    }

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true

        onPressed: function(mouse) {
            var p = area.mapToItem(root, mouse.x, mouse.y).x
            var v = root.valueFromX(p)
            root.dragValue = v
            root.dragging = true
            root.moved(v)
        }
        onPositionChanged: function(mouse) {
            if (!pressed) return
            var p = area.mapToItem(root, mouse.x, mouse.y).x
            var v = root.valueFromX(p)
            root.dragValue = v
            root.moved(v)
        }
        onReleased: function(mouse) {
            var p = area.mapToItem(root, mouse.x, mouse.y).x
            var v = root.valueFromX(p)
            root.dragValue = v
            root.dragging = false
            root.released(v)
        }
        onCanceled: {
            root.dragging = false
        }
    }
}
