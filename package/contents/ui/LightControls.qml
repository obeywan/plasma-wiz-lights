import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../code/Model.js" as Model

ColumnLayout {
    id: ctrl

    property var controller: null
    property var service: null

    property string targetKey: ""
    property var targetIps: []
    property var targetMacs: []
    property bool targetReachable: false
    property bool targetOn: false
    property string targetMode: "temp"
    property real targetDimming: 100
    property real targetTemp: 2700
    property real targetHue: 35
    property real targetSat: 100
    property int targetSceneId: 0
    property var targetPresets: null
    property real indentMargin: 0

    Layout.leftMargin: indentMargin
    Layout.rightMargin: indentMargin > 0 ? Kirigami.Units.smallSpacing : 0
    opacity: !ctrl.targetReachable ? 0.52 : (ctrl.targetOn ? 1.0 : 0.78)
    spacing: Kirigami.Units.largeSpacing

    Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutQuad } }

    readonly property string effectiveMode: {
        if (!ctrl.controller) return ctrl.targetMode || "temp"
        var tweaked = ctrl.controller.uiGet(ctrl.targetKey, "lastTweakedMode", "")
        if (tweaked === "temp" || tweaked === "color" || tweaked === "scene") return tweaked
        return ctrl.targetMode || "temp"
    }

    readonly property var activePresets: ctrl.controller
        ? ctrl.controller.effectivePresetsFor(ctrl.targetKey, ctrl.targetPresets)
        : []

    readonly property int currentSceneId: {
        if (ctrl.controller) {
            var fromUi = ctrl.controller.uiGet(ctrl.targetKey, "activeSceneId", undefined)
            if (fromUi !== undefined) return Number(fromUi)
        }
        return Number(ctrl.targetSceneId) || 0
    }

    readonly property bool hasTweaked: ctrl.controller ? ctrl.controller.uiGet(ctrl.targetKey, "hasTweaked", false) : false
    readonly property bool savedFeedback: ctrl.controller ? ctrl.controller.uiGet(ctrl.targetKey, "savedFeedback", false) : false

    function markTargetsOn() {
        if (!ctrl.targetOn && ctrl.controller) {
            ctrl.controller.uiSetMany(ctrl.targetMacs, "power", true)
        }
    }

    function resetSavedFeedback(keepTweaked) {
        if (savedFeedbackTimer.running) savedFeedbackTimer.stop()
        if (ctrl.controller) {
            if (ctrl.savedFeedback) ctrl.controller.uiSet(ctrl.targetKey, "savedFeedback", false)
            if (!keepTweaked && ctrl.hasTweaked) ctrl.controller.uiSet(ctrl.targetKey, "hasTweaked", false)
        }
    }

    Timer {
        id: savedFeedbackTimer
        interval: 1000
        onTriggered: {
            if (ctrl.controller) {
                ctrl.controller.uiSet(ctrl.targetKey, "savedFeedback", false)
                ctrl.controller.uiSet(ctrl.targetKey, "hasTweaked", false)
            }
        }
    }

    function isPresetActive(preset) {
        if (!ctrl.targetOn || ctrl.currentSceneId > 0 || !preset || !ctrl.controller) return false
        var activeColor = ctrl.controller.uiGet(ctrl.targetKey, "activePresetColor", null)
        if (activeColor !== null) {
            var pCol = String(preset.color || preset.hex || "")
            return pCol.toUpperCase() === String(activeColor).toUpperCase()
        }
        if (preset.mode === "temp" && preset.temp) {
            if (ctrl.effectiveMode !== "temp") return false
            return Math.abs(Math.round(tempSlider.displayValue) - Number(preset.temp)) < 150
        }
        if (preset.mode === "color") {
            if (ctrl.effectiveMode !== "color") return false
            var pColor = String(preset.hex || preset.color || "").toUpperCase()
            var curRgb = Model.hsvToRgb(colorPlane.displayHue, colorPlane.displaySat, 1)
            var curHex = Model.rgbToHex(curRgb.r, curRgb.g, curRgb.b).toUpperCase()
            return pColor !== "" && pColor === curHex
        }
        return false
    }

    function applyPreset(preset) {
        if (!preset || !ctrl.targetReachable || !ctrl.controller) return
        ctrl.resetSavedFeedback(false)
        ctrl.controller.applyPresetForTarget(ctrl.targetKey, ctrl.targetIps, ctrl.targetMacs, preset)
    }

    function saveCurrentPreset() {
        if (!ctrl.controller || !ctrl.service) return
        var mode = ctrl.controller.uiGet(ctrl.targetKey, "lastTweakedMode", ctrl.effectiveMode || "temp")
        if (mode !== "color") mode = "temp"
        var kelvin = Math.round(tempSlider.displayValue)
        var rgb = Model.hsvToRgb(colorPlane.displayHue, colorPlane.displaySat, 1)
        var hex = Model.rgbToHex(rgb.r, rgb.g, rgb.b).toUpperCase()
        var dotColor = (mode === "temp") ? Model.kelvinToHex(kelvin) : hex

        var newPreset = { color: dotColor, mode: mode, hex: dotColor }
        if (mode === "temp") {
            newPreset.name = kelvin + "K"
            newPreset.temp = kelvin
        } else {
            newPreset.name = hex
            newPreset.hue = Math.round(colorPlane.displayHue)
            newPreset.sat = Math.round(colorPlane.displaySat * 100)
            newPreset.r = rgb.r
            newPreset.g = rgb.g
            newPreset.b = rgb.b
        }

        var current = Model.toList(ctrl.activePresets).slice()
        var prevColor = ctrl.controller.uiGet(ctrl.targetKey, "activePresetColor", null)
        var filtered = current.filter(function(p) {
            return !(p.mode === mode && (mode === "temp" ? p.temp === kelvin : p.color === dotColor))
        })
        ctrl.controller.uiSet(ctrl.targetKey, "presets", [newPreset].concat(filtered).slice(0, 12))
        ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", newPreset.color)
        ctrl.controller.uiSet(ctrl.targetKey, "activeSceneId", 0)

        ctrl.service.savePreset(ctrl.targetKey, newPreset, function(parsed, exitCode) {
            if (parsed && parsed.ok && parsed.presets !== null) {
                ctrl.controller.uiSet(ctrl.targetKey, "presets", Model.toList(parsed.presets))
            } else {
                ctrl.controller.uiSet(ctrl.targetKey, "presets", current)
                ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", prevColor)
                ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to save preset"))
            }
        })
    }

    function deletePreset(idx) {
        if (!ctrl.controller || !ctrl.service) return
        var current = Model.toList(ctrl.activePresets).slice()
        if (idx >= 0 && idx < current.length) {
            var deleted = current[idx]
            var prevPresets = current.slice()
            var prevColor = ctrl.controller.uiGet(ctrl.targetKey, "activePresetColor", null)
            current.splice(idx, 1)
            ctrl.controller.uiSet(ctrl.targetKey, "presets", current)
            if (deleted && prevColor === deleted.color) {
                ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", null)
            }
            ctrl.service.deletePreset(ctrl.targetKey, idx, function(parsed, exitCode) {
                if (parsed && parsed.ok && parsed.presets !== null) {
                    ctrl.controller.uiSet(ctrl.targetKey, "presets", Model.toList(parsed.presets))
                } else {
                    ctrl.controller.uiSet(ctrl.targetKey, "presets", prevPresets)
                    ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", prevColor)
                    ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to delete preset"))
                }
            })
        }
    }

    function applyScene(sceneId, sceneName) {
        if (!ctrl.targetReachable || !ctrl.controller || !ctrl.service) return
        ctrl.markTargetsOn()
        ctrl.resetSavedFeedback(false)
        ctrl.controller.uiSet(ctrl.targetKey, "activeSceneId", sceneId)
        ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", null)
        ctrl.controller.uiSet(ctrl.targetKey, "lastTweakedMode", "scene")
        ctrl.controller.uiSet(ctrl.targetKey, "hasTweaked", false)
        ctrl.service.batchSetScene(ctrl.targetIps, sceneId, function(parsed, exitCode) {
            ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to set %1 scene", sceneName))
        })
    }

    function sendRgb() {
        if (!ctrl.controller || !ctrl.service) return
        ctrl.markTargetsOn()
        var rgb = Model.hsvToRgb(colorPlane.displayHue, colorPlane.displaySat, 1)
        var hex = Model.rgbToHex(rgb.r, rgb.g, rgb.b).toUpperCase()
        ctrl.service.batchSetHex(ctrl.targetIps, hex, function(parsed, exitCode) {
            ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to set color"))
        }, "slider:" + ctrl.targetKey + ":color")
    }

    // Presets
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true

            PlasmaComponents.Label {
                textFormat: Text.PlainText
                text: i18n("Presets")
                color: Kirigami.Theme.disabledTextColor
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                font.family: Kirigami.Theme.smallFont.family
                font.bold: true
            }

            Item { Layout.fillWidth: true }

            PillButton {
                visible: ctrl.hasTweaked || opacity > 0.01
                opacity: ctrl.hasTweaked ? 1.0 : 0.0
                label: ctrl.savedFeedback ? i18n("Saved") : i18n("Save Preset")
                iconName: ctrl.savedFeedback ? "dialog-ok-apply" : "document-save"
                accent: true
                hasCursor: ctrl.controller
                    && ctrl.controller.cursorActive
                    && ctrl.controller.currentNav
                    && ctrl.controller.currentNav.kind === "ctrl-presets"
                    && ctrl.controller.currentNav.targetKey === ctrl.targetKey
                    && ctrl.controller.subIndex === ctrl.activePresets.length
                tooltip: ctrl.savedFeedback
                    ? i18n("Preset saved")
                    : i18n("Save current color or temperature as a quick preset dot")
                onChosen: {
                    if (ctrl.savedFeedback || !ctrl.controller) return
                    ctrl.controller.uiSet(ctrl.targetKey, "savedFeedback", true)
                    savedFeedbackTimer.restart()
                    ctrl.saveCurrentPreset()
                }
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing * 1.5

            Repeater {
                model: ctrl.activePresets

                delegate: ColorSwatch {
                    required property var modelData
                    required property int index
                    swatchColor: modelData.color || modelData.hex || "#FFFFFF"
                    muted: !ctrl.targetOn
                    selected: ctrl.targetOn && ctrl.isPresetActive(modelData)
                    hasCursor: ctrl.controller
                        && ctrl.controller.cursorActive
                        && ctrl.controller.currentNav
                        && ctrl.controller.currentNav.kind === "ctrl-presets"
                        && ctrl.controller.currentNav.targetKey === ctrl.targetKey
                        && ctrl.controller.subIndex === index
                    tooltip: Model.plainText(
                        (modelData.name ? (modelData.name + " · ") : "")
                        + (modelData.mode === "color" ? (modelData.hex || modelData.color) : (modelData.temp ? modelData.temp + "K" : i18n("Preset")))
                        + "\n" + i18n("(Click to apply · Right-click to remove)"))
                    onChosen: ctrl.applyPreset(modelData)
                    onRightChosen: ctrl.deletePreset(index)
                }
            }

            PlasmaComponents.Label {
                visible: ctrl.activePresets.length === 0 && !ctrl.hasTweaked
                textFormat: Text.PlainText
                text: i18n("No presets saved yet")
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
            }
        }
    }

    Kirigami.Separator { Layout.fillWidth: true }

    // Scenes
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            textFormat: Text.PlainText
            text: i18n("Scenes")
            color: Kirigami.Theme.disabledTextColor
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.family: Kirigami.Theme.smallFont.family
            font.bold: true
        }

        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: ctrl.controller ? ctrl.controller.sceneDefs : []

                delegate: PillButton {
                    required property var modelData
                    required property int index
                    label: modelData.name
                    selected: ctrl.targetOn && ctrl.currentSceneId === modelData.id
                    hasCursor: ctrl.controller
                        && ctrl.controller.cursorActive
                        && ctrl.controller.currentNav
                        && ctrl.controller.currentNav.kind === "ctrl-scenes"
                        && ctrl.controller.currentNav.targetKey === ctrl.targetKey
                        && ctrl.controller.subIndex === index
                    tooltip: modelData.tip
                    onChosen: ctrl.applyScene(modelData.id, modelData.name)
                }
            }
        }
    }

    Kirigami.Separator { Layout.fillWidth: true }

    // Sliders & Color Plane
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing * 1.5

        PlasmaComponents.Label {
            textFormat: Text.PlainText
            text: i18n("Controls")
            color: Kirigami.Theme.disabledTextColor
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.family: Kirigami.Theme.smallFont.family
            font.bold: true
        }

        // Brightness (10–100)
        CursorSurface {
            id: ctrlBrightSurface
            Layout.fillWidth: true
            implicitHeight: ctrlBrightRow.implicitHeight + Kirigami.Units.smallSpacing
            hasCursor: ctrl.controller
                && ctrl.controller.cursorActive
                && ctrl.controller.currentNav
                && ctrl.controller.currentNav.kind === "ctrl-bright"
                && ctrl.controller.currentNav.targetKey === ctrl.targetKey
            onHasCursorChanged: if (hasCursor && ctrl.controller) ctrl.controller.scrollItemIntoView(ctrlBrightSurface)

            RowLayout {
                id: ctrlBrightRow
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.smallSpacing
                anchors.rightMargin: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing * 1.5

                PlasmaComponents.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 4.5
                    textFormat: Text.PlainText
                    text: i18n("Brightness")
                    color: Kirigami.Theme.disabledTextColor
                    font: Kirigami.Theme.smallFont
                }

                PillSlider {
                    id: brightSlider
                    Layout.fillWidth: true
                    sliderType: "brightness"
                    minimum: 10
                    maximum: 100
                    value: ctrl.controller ? ctrl.controller.uiGet(ctrl.targetKey, "dimming", ctrl.targetDimming) : ctrl.targetDimming

                    onMoved: function(v) {
                        if (!ctrl.controller || !ctrl.service) return
                        ctrl.markTargetsOn()
                        ctrl.controller.uiSet(ctrl.targetKey, "dimming", Math.round(v))
                        ctrl.controller.uiSet(ctrl.targetKey, "activeSceneId", 0)
                        ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", null)
                        ctrl.service.hold(4000)
                        brightTimer.restart()
                    }
                    onReleased: function(v) {
                        if (!ctrl.controller || !ctrl.service) return
                        ctrl.markTargetsOn()
                        ctrl.controller.uiSet(ctrl.targetKey, "dimming", Math.round(v))
                        brightTimer.stop()
                        ctrl.service.hold(4000)
                        ctrl.service.batchSetBright(ctrl.targetIps, Math.round(v), function(parsed, exitCode) {
                            ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to set brightness"))
                        }, "slider:" + ctrl.targetKey + ":bright")
                    }

                    Timer {
                        id: brightTimer
                        interval: 200
                        onTriggered: if (ctrl.service && ctrl.controller) {
                            ctrl.service.batchSetBright(ctrl.targetIps, Math.round(brightSlider.displayValue), function(parsed, exitCode) {
                                ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to set brightness"))
                            }, "slider:" + ctrl.targetKey + ":bright")
                        }
                    }
                }

                PlasmaComponents.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                    textFormat: Text.PlainText
                    text: Math.round(brightSlider.displayValue) + "%"
                    color: Kirigami.Theme.textColor
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.family: Kirigami.Theme.smallFont.family
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        // Warm/Cool (2200–6500K)
        CursorSurface {
            id: ctrlTempSurface
            Layout.fillWidth: true
            implicitHeight: ctrlTempRow.implicitHeight + Kirigami.Units.smallSpacing
            hasCursor: ctrl.controller
                && ctrl.controller.cursorActive
                && ctrl.controller.currentNav
                && ctrl.controller.currentNav.kind === "ctrl-temp"
                && ctrl.controller.currentNav.targetKey === ctrl.targetKey
            onHasCursorChanged: if (hasCursor && ctrl.controller) ctrl.controller.scrollItemIntoView(ctrlTempSurface)

            RowLayout {
                id: ctrlTempRow
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.smallSpacing
                anchors.rightMargin: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing * 1.5
                opacity: ctrl.effectiveMode === "temp" ? 1.0 : 0.6
                Behavior on opacity { NumberAnimation { duration: 120 } }

                PlasmaComponents.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 4.5
                    textFormat: Text.PlainText
                    text: i18n("Warm/Cool")
                    color: ctrl.effectiveMode === "temp" ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.family: Kirigami.Theme.smallFont.family
                    font.bold: ctrl.effectiveMode === "temp"
                }

                PillSlider {
                    id: tempSlider
                    Layout.fillWidth: true
                    sliderType: "temp"
                    minimum: 2200
                    maximum: 6500
                    value: ctrl.controller ? ctrl.controller.uiGet(ctrl.targetKey, "temp", ctrl.targetTemp) : ctrl.targetTemp

                    onMoved: function(v) {
                        if (!ctrl.controller || !ctrl.service) return
                        ctrl.markTargetsOn()
                        ctrl.resetSavedFeedback(true)
                        ctrl.controller.uiSet(ctrl.targetKey, "temp", Math.round(v))
                        ctrl.controller.uiSet(ctrl.targetKey, "lastTweakedMode", "temp")
                        ctrl.controller.uiSet(ctrl.targetKey, "activeSceneId", 0)
                        ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", null)
                        ctrl.controller.uiSet(ctrl.targetKey, "hasTweaked", true)
                        ctrl.service.hold(4000)
                        tempTimer.restart()
                    }
                    onReleased: function(v) {
                        if (!ctrl.controller || !ctrl.service) return
                        ctrl.markTargetsOn()
                        ctrl.resetSavedFeedback(true)
                        ctrl.controller.uiSet(ctrl.targetKey, "temp", Math.round(v))
                        tempTimer.stop()
                        ctrl.service.hold(4000)
                        ctrl.service.batchSetTemp(ctrl.targetIps, Math.round(v / 50) * 50, function(parsed, exitCode) {
                            ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to set temperature"))
                        }, "slider:" + ctrl.targetKey + ":temp")
                    }

                    Timer {
                        id: tempTimer
                        interval: 200
                        onTriggered: if (ctrl.service && ctrl.controller) {
                            ctrl.service.batchSetTemp(ctrl.targetIps, Math.round(tempSlider.displayValue / 50) * 50, function(parsed, exitCode) {
                                ctrl.controller.reportFailure(parsed, exitCode, i18n("Failed to set temperature"))
                            }, "slider:" + ctrl.targetKey + ":temp")
                        }
                    }
                }

                PlasmaComponents.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                    textFormat: Text.PlainText
                    text: Math.round(tempSlider.displayValue) + "K"
                    color: Kirigami.Theme.textColor
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.family: Kirigami.Theme.smallFont.family
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        // Color
        CursorSurface {
            id: ctrlColorSurface
            Layout.fillWidth: true
            implicitHeight: ctrlColorRow.implicitHeight + Kirigami.Units.smallSpacing
            hasCursor: ctrl.controller
                && ctrl.controller.cursorActive
                && ctrl.controller.currentNav
                && ctrl.controller.currentNav.kind === "ctrl-color"
                && ctrl.controller.currentNav.targetKey === ctrl.targetKey
            onHasCursorChanged: if (hasCursor && ctrl.controller) ctrl.controller.scrollItemIntoView(ctrlColorSurface)

            RowLayout {
                id: ctrlColorRow
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.smallSpacing
                anchors.rightMargin: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing * 1.5
                opacity: ctrl.effectiveMode === "color" ? 1.0 : 0.6
                Behavior on opacity { NumberAnimation { duration: 120 } }

                PlasmaComponents.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 4.5
                    Layout.alignment: Qt.AlignVCenter
                    textFormat: Text.PlainText
                    text: i18n("Color")
                    color: ctrl.effectiveMode === "color" ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    font.family: Kirigami.Theme.smallFont.family
                    font.bold: ctrl.effectiveMode === "color"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    HueSatPlane {
                        id: colorPlane
                        Layout.fillWidth: true
                        hue: ctrl.controller ? ctrl.controller.uiGet(ctrl.targetKey, "hue", ctrl.targetHue) : ctrl.targetHue
                        sat: (ctrl.controller ? ctrl.controller.uiGet(ctrl.targetKey, "sat", ctrl.targetSat) : ctrl.targetSat) / 100

                        onMoved: function(h, s) {
                            if (!ctrl.controller || !ctrl.service) return
                            ctrl.markTargetsOn()
                            ctrl.resetSavedFeedback(true)
                            ctrl.controller.uiSet(ctrl.targetKey, "hue", Math.round(h))
                            ctrl.controller.uiSet(ctrl.targetKey, "sat", Math.round(s * 100))
                            ctrl.controller.uiSet(ctrl.targetKey, "lastTweakedMode", "color")
                            ctrl.controller.uiSet(ctrl.targetKey, "activeSceneId", 0)
                            ctrl.controller.uiSet(ctrl.targetKey, "activePresetColor", null)
                            ctrl.controller.uiSet(ctrl.targetKey, "hasTweaked", true)
                            ctrl.service.hold(2500)
                            colorTimer.restart()
                        }
                        onReleased: function(h, s) {
                            if (!ctrl.controller || !ctrl.service) return
                            ctrl.markTargetsOn()
                            ctrl.resetSavedFeedback(true)
                            ctrl.controller.uiSet(ctrl.targetKey, "hue", Math.round(h))
                            ctrl.controller.uiSet(ctrl.targetKey, "sat", Math.round(s * 100))
                            colorTimer.stop()
                            ctrl.service.hold(2500)
                            ctrl.sendRgb()
                        }

                        Timer {
                            id: colorTimer
                            interval: 200
                            onTriggered: ctrl.sendRgb()
                        }
                    }

                    PlasmaComponents.Label {
                        Layout.alignment: Qt.AlignRight
                        readonly property var rgbValue: Model.hsvToRgb(colorPlane.displayHue, colorPlane.displaySat, 1)
                        textFormat: Text.PlainText
                        text: Model.rgbToHex(rgbValue.r, rgbValue.g, rgbValue.b).toUpperCase()
                        color: ctrl.effectiveMode === "color" ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        font.family: Kirigami.Theme.smallFont.family
                        font.bold: true
                    }
                }
            }
        }
    }
}
