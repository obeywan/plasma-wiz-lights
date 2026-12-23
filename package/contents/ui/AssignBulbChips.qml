import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../code/Model.js" as Model

ColumnLayout {
    id: root

    property string mac: ""
    property string currentRoomId: ""
    property string currentFixtureId: ""
    property var assignOptions: []
    property var service: null
    property var controller: null

    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents.Label {
        textFormat: Text.PlainText
        text: i18n("Move bulb to:")
        color: Kirigami.Theme.disabledTextColor
        font: Kirigami.Theme.smallFont
    }

    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Repeater {
            model: root.assignOptions

            delegate: PillButton {
                required property var modelData
                label: Model.plainText(modelData.label)
                selected: String(modelData.roomId) === root.currentRoomId && String(modelData.fixtureId || "") === root.currentFixtureId
                onChosen: {
                    if (root.controller) root.controller.movingMac = ""
                    if (root.service) {
                        root.service.assignBulb(root.mac, String(modelData.roomId), String(modelData.fixtureId || ""), function(parsed, exitCode) {
                            if (root.controller) root.controller.reportFailure(parsed, exitCode, i18n("Failed to move bulb"))
                        })
                    }
                }
            }
        }
    }
}
