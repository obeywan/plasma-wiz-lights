import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: page

    property alias cfg_pollIntervalSec: pollSpin.value
    property alias cfg_scanTimeoutSec: scanSpin.value
    property alias cfg_showOnCountBadge: badgeCheck.checked
    property int cfg_panelIconSize: 0
    property string cfg_middleClickAction: "toggleAll"
    property alias cfg_popupWidth: widthSpin.value
    property alias cfg_popupHeight: heightSpin.value

    readonly property var middleClickOptions: [
        { value: "toggleAll", text: i18n("Toggle all lights") },
        { value: "scan", text: i18n("Scan network for bulbs") },
        { value: "none", text: i18n("Do nothing") }
    ]

    function syncMiddleClickCombo() {
        var target = String(page.cfg_middleClickAction || "toggleAll")
        for (var i = 0; i < middleClickOptions.length; i++) {
            if (middleClickOptions[i].value === target) {
                middleClickCombo.currentIndex = i
                return
            }
        }
        middleClickCombo.currentIndex = 0
    }

    function syncIconSizeControls() {
        autoIconSizeCheck.checked = (page.cfg_panelIconSize <= 0)
        if (page.cfg_panelIconSize > 0) {
            iconSizeSpin.value = page.cfg_panelIconSize
        }
    }

    onCfg_middleClickActionChanged: syncMiddleClickCombo()
    onCfg_panelIconSizeChanged: syncIconSizeControls()
    Component.onCompleted: {
        syncMiddleClickCombo()
        syncIconSizeControls()
    }

    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: i18n("Status poll interval:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.SpinBox {
                id: pollSpin
                from: 5
                to: 600
                stepSize: 5
                editable: true
            }

            QQC2.Label {
                text: i18n("seconds")
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Network scan timeout:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.SpinBox {
                id: scanSpin
                from: 4
                to: 30
                stepSize: 1
                editable: true
            }

            QQC2.Label {
                text: i18n("seconds")
            }
        }

        QQC2.CheckBox {
            id: badgeCheck
            Kirigami.FormData.label: i18n("Panel icon:")
            text: i18n("Show active bulb count on panel icon")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Panel icon size:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.CheckBox {
                id: autoIconSizeCheck
                text: i18n("Automatic")
                onToggled: page.cfg_panelIconSize = checked ? 0 : iconSizeSpin.value
            }

            QQC2.SpinBox {
                id: iconSizeSpin
                from: 12
                to: 48
                stepSize: 2
                value: 20
                editable: true
                enabled: !autoIconSizeCheck.checked
                onValueModified: if (!autoIconSizeCheck.checked) page.cfg_panelIconSize = value
            }

            QQC2.Label {
                text: i18n("px")
                enabled: !autoIconSizeCheck.checked
            }
        }

        QQC2.ComboBox {
            id: middleClickCombo
            Kirigami.FormData.label: i18n("Middle-click panel icon:")
            model: page.middleClickOptions
            textRole: "text"
            valueRole: "value"
            onActivated: function(index) {
                if (index >= 0 && index < page.middleClickOptions.length) {
                    page.cfg_middleClickAction = page.middleClickOptions[index].value
                }
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Popup width:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.SpinBox {
                id: widthSpin
                from: 340
                to: 720
                stepSize: 20
                editable: true
            }

            QQC2.Label {
                text: i18n("px")
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Popup height:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.SpinBox {
                id: heightSpin
                from: 400
                to: 960
                stepSize: 20
                editable: true
            }

            QQC2.Label {
                text: i18n("px")
            }
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Storage & Management")
        }

        QQC2.Label {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.WordWrap
            text: i18n("Bulbs, rooms, fixture groups, presets, and house modes are stored in ~/.local/state/wiz-lights/ (shared with omarchy-wiz-lights) and can be edited directly using the widget's Manage (⚙) mode.")
            font: Kirigami.Theme.smallFont
            opacity: 0.8
        }
    }
}
