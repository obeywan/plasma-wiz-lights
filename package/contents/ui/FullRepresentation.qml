import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid
import "../code/Model.js" as Model

PlasmaExtras.Representation {
    id: panel

    property var mainRoot: null
    property var service: null

    readonly property var counts: mainRoot ? mainRoot.counts : ({ on: 0, total: 0 })
    readonly property var uiState: mainRoot ? mainRoot.uiState : ({})
    readonly property var roomTree: service
        ? Model.buildRoomTree(service.lights, service.rooms, service.groupPresets, panel.manageMode)
        : []
    readonly property var assignOptions: service ? Model.assignTargets(service.rooms) : []

    property bool manageMode: false
    property string expandedRoomId: ""
    property string expandedControlKey: ""
    property var expandedFixtureBulbs: ({})
    property string editingMac: ""
    property string editingRoomId: ""
    property string editingFixtureId: ""
    property string addingFixtureRoomId: ""
    property string movingMac: ""
    property bool addingMode: false
    property bool manageAddFocus: false

    property int phraseIndex: 0
    property int scanPhraseIndex: 0

    property bool cursorActive: false
    property int navIndex: 0
    property int headerIndex: 1
    property int subIndex: 0
    property bool actionFocused: false
    property bool wasReturnKey: false

    collapseMarginsHint: true
    Layout.minimumWidth: Kirigami.Units.gridUnit * 19
    Layout.minimumHeight: Kirigami.Units.gridUnit * 20
    Layout.preferredWidth: Plasmoid.configuration.popupWidth
    Layout.preferredHeight: Plasmoid.configuration.popupHeight
    implicitWidth: Layout.preferredWidth
    implicitHeight: Layout.preferredHeight

    readonly property int rowPad: Math.round(Kirigami.Units.smallSpacing * 1.5)
    readonly property int chevronWidth: Math.round(Kirigami.Units.smallSpacing * 2.5)
    readonly property int dotSize: Math.round(Kirigami.Units.smallSpacing * 2.5)
    readonly property int rowGap: Math.round(Kirigami.Units.smallSpacing * 1.5)
    readonly property int roomRailX: rowPad + chevronWidth + rowGap + Math.floor(dotSize / 2) - 1
    readonly property int roomContentIndent: rowPad + chevronWidth + rowGap + dotSize + rowGap - Kirigami.Units.smallSpacing

    readonly property int subRowPad: Kirigami.Units.smallSpacing
    readonly property int subRowGap: Math.round(Kirigami.Units.smallSpacing * 1.25)
    readonly property int subRailX: subRowPad + chevronWidth + subRowGap + Math.floor(dotSize / 2) - 1
    readonly property int fixtureContentIndent: subRowPad + chevronWidth + subRowGap + dotSize + subRowGap

    function rowTitleColor(reachable, isOn) {
        if (!reachable) return Kirigami.Theme.disabledTextColor
        if (isOn) return Kirigami.Theme.textColor
        return Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.78)
    }

    function guideRailColor(isOn) {
        return isOn
            ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.42)
            : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)
    }

    readonly property var quickModeDefs: [
        { key: "work", name: i18n("Work"), tip: i18n("Set lights to 4500K · 100%") },
        { key: "cozy", name: i18n("Cozy"), tip: i18n("Set lights to 2700K · 65%") },
        { key: "dim", name: i18n("Dim"), tip: i18n("Set lights to 2200K · 20%") },
        { key: "bedtime", name: i18n("Bedtime"), tip: i18n("Set lights to WiZ Bedtime scene") }
    ]

    readonly property var sceneDefs: [
        { id: 10, name: i18n("Bedtime"), tip: i18n("Bedtime (Scene 10) · 30-minute progressive routine, starting warm and gently dimming to night light") },
        { id: 1, name: i18n("Ocean"), tip: i18n("Ocean (Scene 1) · Calm aquatic cycle between deep blues and cyans") },
        { id: 2, name: i18n("Romance"), tip: i18n("Romance (Scene 2) · Soft purples, magenta, and gentle rose hues") },
        { id: 3, name: i18n("Sunset"), tip: i18n("Sunset (Scene 3) · Slow, relaxing cycle across deep reds, oranges, and warm amber") },
        { id: 4, name: i18n("Party"), tip: i18n("Party (Scene 4) · Dynamic energetic color-cycling bursts") },
        { id: 5, name: i18n("Fireplace"), tip: i18n("Fireplace (Scene 5) · Randomized flickering flame tones between amber, gold, and red") },
        { id: 6, name: i18n("Cozy"), tip: i18n("Cozy (Scene 6) · Soft, comforting warm ambience") },
        { id: 7, name: i18n("Forest"), tip: i18n("Forest (Scene 7) · Shifting tranquil greens and earthen tones") },
        { id: 29, name: i18n("Candlelight"), tip: i18n("Candlelight (Scene 29) · Warm, gentle flickering flame effect") },
        { id: 31, name: i18n("Pulse"), tip: i18n("Pulse (Scene 31) · Dynamic rhythmic breathing effect") },
        { id: 32, name: i18n("Steampunk"), tip: i18n("Steampunk (Scene 32) · Vintage brass, copper, and warm antique tungsten") },
        { id: 33, name: i18n("Diwali"), tip: i18n("Diwali (Scene 33) · Festive vibrant celebration colors") }
    ]

    readonly property var defaultPresets: [
        { name: "Warm White", color: "#FFA757", mode: "temp", temp: 2700, hex: "#FFA757" },
        { name: "Daylight", color: "#FFE4CE", mode: "temp", temp: 5000, hex: "#FFE4CE" },
        { name: "Cool White", color: "#BCD4FF", mode: "temp", temp: 6500, hex: "#BCD4FF" },
        { name: "Night Light", color: "#FF9227", mode: "temp", temp: 2200, hex: "#FF9227" }
    ]

    readonly property var navItems: {
        var items = [{ id: "header", kind: "header" }]
        var lightsLen = (service && service.lights) ? service.lights.length : 0
        if (!panel.manageMode && lightsLen > 0) {
            items.push({ id: "modes", kind: "modes" })
        }

        function pushControls(prefix, targetKey, metrics, presets) {
            var rows = ["ctrl-presets", "ctrl-scenes", "ctrl-bright", "ctrl-temp", "ctrl-color"]
            for (var c = 0; c < rows.length; c++) {
                items.push({
                    id: prefix + ":" + rows[c],
                    kind: rows[c],
                    targetKey: targetKey,
                    targetIps: metrics.reachableIps,
                    targetMacs: metrics.allMacs,
                    targetReachable: metrics.anyReachable,
                    targetOn: metrics.anyOn,
                    targetDimming: metrics.dimming,
                    targetTemp: metrics.temp,
                    targetHue: metrics.hue,
                    targetSat: metrics.sat,
                    targetPresets: presets
                })
            }
        }

        var tree = panel.roomTree
        for (var r = 0; r < tree.length; r++) {
            var room = tree[r]
            var rMetrics = Model.groupMetrics(room.allLights, panel.uiState)
            var rExpanded = (panel.expandedRoomId === String(room.id))
            var singleBulb = (room.isSingleBulb && room.standaloneLights.length === 1) ? room.standaloneLights[0] : null

            items.push({
                id: "room:" + room.id,
                kind: "room",
                roomId: String(room.id),
                roomName: room.name,
                isSingleBulb: room.isSingleBulb,
                singleBulb: singleBulb,
                metrics: rMetrics
            })

            if (!panel.manageMode && !rExpanded && rMetrics.anyOn && rMetrics.anyReachable) {
                items.push({
                    id: "inline-bright:" + room.key,
                    kind: "inline-bright",
                    targetKey: room.key,
                    targetIps: rMetrics.reachableIps,
                    targetMacs: rMetrics.allMacs,
                    targetDimming: rMetrics.dimming
                })
            }

            if (rExpanded) {
                if (singleBulb) {
                    pushControls("single:" + singleBulb.mac, String(singleBulb.mac), rMetrics, singleBulb.presets)
                } else {
                    items.push({
                        id: "all-room:" + room.key,
                        kind: "all-room",
                        controlKey: room.key
                    })
                    if (panel.expandedControlKey === room.key) {
                        pushControls(room.key, room.key, rMetrics, room.presets)
                    }

                    var fixtures = Model.toList(room.fixtures)
                    for (var f = 0; f < fixtures.length; f++) {
                        var fx = fixtures[f]
                        var fxMetrics = Model.groupMetrics(fx.lights, panel.uiState)
                        var fxExpanded = (panel.expandedControlKey === fx.key)
                        var fxHasSubBulb = Model.fixtureContainsControlKey(fx.macs, panel.expandedControlKey)
                        var fxOpen = fxExpanded || fxHasSubBulb
                        items.push({
                            id: "fixture:" + fx.id,
                            kind: "fixture",
                            roomId: String(room.id),
                            fixtureId: String(fx.id),
                            fixtureKey: fx.key,
                            fixtureName: fx.name,
                            isOpen: fxOpen,
                            metrics: fxMetrics
                        })
                        if (!panel.manageMode && !fxOpen && fxMetrics.anyOn && fxMetrics.anyReachable) {
                            items.push({
                                id: "inline-bright:" + fx.key,
                                kind: "inline-bright",
                                targetKey: fx.key,
                                targetIps: fxMetrics.reachableIps,
                                targetMacs: fxMetrics.allMacs,
                                targetDimming: fxMetrics.dimming
                            })
                        }
                        var showFxBulbs = panel.manageMode || panel.isFixtureBulbsOpen(fx.id) || fxHasSubBulb
                        if (fxExpanded && fxMetrics.total > 0) {
                            pushControls(fx.key, fx.key, fxMetrics, fx.presets)
                        } else if (!panel.manageMode && fxHasSubBulb && fxMetrics.total > 0) {
                            items.push({
                                id: "all-fixture:" + fx.key,
                                kind: "all-fixture",
                                fixtureId: String(fx.id),
                                controlKey: fx.key
                            })
                        }
                        if (fxOpen && !panel.manageMode && fx.lights.length > 0) {
                            items.push({
                                id: "indiv-toggle:" + fx.id,
                                kind: "indiv-toggle",
                                fixtureId: String(fx.id)
                            })
                        }
                        if ((fxOpen || panel.manageMode) && showFxBulbs) {
                            var fxLights = Model.toList(fx.lights)
                            for (var fb = 0; fb < fxLights.length; fb++) {
                                var sub = fxLights[fb]
                                var sMetrics = Model.groupMetrics([sub], panel.uiState)
                                var bCtrlKey = "bulb:" + sub.mac
                                items.push({
                                    id: "sub-bulb:" + sub.mac,
                                    kind: "bulb",
                                    mac: String(sub.mac),
                                    ip: String(sub.ip || ""),
                                    ctrlKey: bCtrlKey,
                                    parentKey: fx.key,
                                    bulb: sub,
                                    metrics: sMetrics
                                })
                                if (panel.expandedControlKey === bCtrlKey) {
                                    pushControls(bCtrlKey, String(sub.mac), sMetrics, sub.presets)
                                }
                            }
                        }
                    }

                    var solos = Model.toList(room.standaloneLights)
                    for (var s = 0; s < solos.length; s++) {
                        var solo = solos[s]
                        var soloMetrics = Model.groupMetrics([solo], panel.uiState)
                        var sCtrlKey = "bulb:" + solo.mac
                        items.push({
                            id: "solo:" + solo.mac,
                            kind: "bulb",
                            mac: String(solo.mac),
                            ip: String(solo.ip || ""),
                            ctrlKey: sCtrlKey,
                            parentKey: "",
                            bulb: solo,
                            metrics: soloMetrics
                        })
                        if (panel.expandedControlKey === sCtrlKey) {
                            pushControls(sCtrlKey, String(solo.mac), soloMetrics, solo.presets)
                        }
                    }
                }
            }
        }
        return items
    }

    readonly property var currentNav: {
        var list = navItems
        if (!list || list.length === 0) return null
        var idx = Math.max(0, Math.min(list.length - 1, navIndex))
        return list[idx]
    }

    onNavItemsChanged: {
        if (navItems.length > 0 && navIndex >= navItems.length) {
            navIndex = navItems.length - 1
        }
    }

    function isNavFocused(itemId) {
        return panel.cursorActive && panel.currentNav && panel.currentNav.id === itemId
    }

    function focusNavId(itemId) {
        var list = panel.navItems
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === itemId) {
                panel.navIndex = i
                return
            }
        }
    }

    readonly property var scanningPhrases: [
        i18n("Scanning network"),
        i18n("Discovering bulbs"),
        i18n("Searching for lumens")
    ]
    readonly property string currentScanPhrase: scanningPhrases[scanPhraseIndex % scanningPhrases.length]

    Timer {
        interval: 2800
        running: panel.mainRoot && panel.mainRoot.expanded && panel.service && panel.service.scanning
        repeat: true
        onTriggered: panel.scanPhraseIndex = (panel.scanPhraseIndex + 1) % panel.scanningPhrases.length
    }

    readonly property var activePhrases: [
        i18n("%1 of %2 on", panel.counts.on, panel.counts.total),
        i18n("Casting lumens"),
        i18n("Bending spectra"),
        i18n("Photons in flight"),
        i18n("Illuminating spaces"),
        i18n("Tuning kelvins"),
        i18n("Warming atmosphere"),
        i18n("Chasing shadows"),
        i18n("Painting with light")
    ]
    readonly property string heroPhraseText: activePhrases[phraseIndex % activePhrases.length]

    Timer {
        interval: 2800
        running: panel.mainRoot && panel.mainRoot.expanded && panel.counts.on > 0
        repeat: true
        onTriggered: phraseSwap.restart()
    }

    SequentialAnimation {
        id: phraseSwap
        PropertyAnimation {
            target: heroSubtitle
            property: "opacity"
            to: 0.0
            duration: 180
            easing.type: Easing.OutQuad
        }
        ScriptAction {
            script: panel.phraseIndex = (panel.phraseIndex + 1) % panel.activePhrases.length
        }
        PropertyAnimation {
            target: heroSubtitle
            property: "opacity"
            to: 0.85
            duration: 260
            easing.type: Easing.InQuad
        }
    }

    onCountsChanged: {
        if (counts.on === 0) {
            phraseSwap.stop()
            heroSubtitle.opacity = 0.85
        }
    }

    Connections {
        target: panel.service
        function onScanningChanged() {
            if (panel.service && panel.service.scanning) {
                panel.scanPhraseIndex = (panel.scanPhraseIndex + 1) % panel.scanningPhrases.length
            }
        }
    }

    Connections {
        target: panel.mainRoot
        function onExpandedChanged() {
            if (panel.mainRoot && panel.mainRoot.expanded) {
                panel.cursorActive = false
                panel.navIndex = (panel.roomTree.length > 0) ? (panel.manageMode ? 1 : 2) : 0
                panel.headerIndex = 2
                panel.subIndex = 0
                panel.actionFocused = false
                if (panel.service) {
                    if (panel.service.hasLiveStatus && panel.service.lights.length === 0 && !panel.service.scanning && !panel.service.busy) {
                        panel.service.scan()
                    } else {
                        panel.service.refresh()
                    }
                }
                Qt.callLater(function() { catcher.forceActiveFocus() })
            }
        }
        function onAllTurnedOff() {
            panel.expandedRoomId = ""
            panel.expandedControlKey = ""
            panel.clearEdits()
        }
    }

    function uiGet(key, propName, fallback) {
        return mainRoot ? mainRoot.uiGet(key, propName, fallback) : fallback
    }

    function uiSet(key, propName, value) {
        if (mainRoot) mainRoot.uiSet(key, propName, value)
    }

    function uiClearKey(key, propName) {
        if (mainRoot) mainRoot.uiClearKey(key, propName)
    }

    function uiSetMany(keys, propName, value) {
        if (mainRoot) mainRoot.uiSetMany(keys, propName, value)
    }

    function uiClearMany(keys, propName) {
        if (mainRoot) mainRoot.uiClearMany(keys, propName)
    }

    function fixtureMacsById(fixtureId) {
        var fid = String(fixtureId)
        var tree = panel.roomTree
        for (var r = 0; r < tree.length; r++) {
            var fixtures = Model.toList(tree[r].fixtures)
            for (var f = 0; f < fixtures.length; f++) {
                if (String(fixtures[f].id) === fid) return fixtures[f].macs
            }
        }
        return []
    }

    function isFixtureBulbsOpen(fixtureId) {
        return !!expandedFixtureBulbs[String(fixtureId)]
    }

    function toggleFixtureBulbsOpen(fixtureId) {
        var k = String(fixtureId)
        var hasSub = Model.fixtureContainsControlKey(panel.fixtureMacsById(k), panel.expandedControlKey)
        var currentlyOpen = !!expandedFixtureBulbs[k] || hasSub
        var next = Object.assign({}, expandedFixtureBulbs)
        next[k] = !currentlyOpen
        expandedFixtureBulbs = next
        if (currentlyOpen && hasSub) {
            panel.expandedControlKey = "fixture:" + k
        }
    }

    function effectivePresetsFor(targetKey, targetPresets) {
        var fromUi = panel.uiGet(targetKey, "presets", null)
        if (fromUi !== null && fromUi !== undefined) return Model.toList(fromUi)
        var fromTarget = Model.toList(targetPresets)
        if (fromTarget.length > 0) return fromTarget
        return panel.defaultPresets
    }

    function clearEdits() {
        editingMac = ""
        editingRoomId = ""
        editingFixtureId = ""
        addingFixtureRoomId = ""
        movingMac = ""
        addingMode = false
    }

    function reportFailure(parsed, exitCode, fallback) {
        if (!service) return
        if (exitCode !== 0 || (parsed && parsed.ok !== true)) {
            var msg = parsed && parsed.error ? String(parsed.error) : (fallback || i18n("Action failed"))
            if (msg && msg !== "undefined") {
                service.lastError = Model.plainText(msg)
            }
            service.refresh()
        }
    }

    function toggleSingleLight(light) {
        if (!light || !light.reachable || !service || service.busy) return
        var mac = String(light.mac)
        if (panel.uiGet(mac, "pending", false)) return
        var curPower = panel.uiGet(mac, "power", undefined)
        var turnOn = curPower !== undefined ? !curPower : !light.state
        panel.uiSet(mac, "power", turnOn)
        panel.uiSet(mac, "pending", true)
        service.setPower(String(light.ip), turnOn, function(parsed, exitCode) {
            panel.uiClearKey(mac, "pending")
            if (exitCode !== 0) {
                panel.uiSet(mac, "power", !turnOn)
            }
            service.refresh()
        })
    }

    function toggleGroup(macs, reachableIps, currentlyAnyOn) {
        var ips = Model.toList(reachableIps)
        var macList = Model.toList(macs)
        if (!service || service.busy || ips.length === 0) return
        var turnOn = !currentlyAnyOn
        panel.uiSetMany(macList, "power", turnOn)
        panel.uiSetMany(macList, "pending", true)
        service.batchSetPower(ips, turnOn, function(parsed, exitCode) {
            panel.uiClearMany(macList, "pending")
            if (exitCode !== 0 || (parsed && parsed.ok !== true)) {
                panel.uiSetMany(macList, "power", currentlyAnyOn)
            }
            service.refresh()
        })
    }

    function toggleAll(turnOn) {
        if (mainRoot) mainRoot.toggleAll(turnOn)
    }

    function applyQuickMode(modeKey) {
        if (!service) return
        var ips = Model.activeOrReachableIps(service.lights, panel.uiState)
        if (ips.length === 0) return
        service.applyQuickMode(modeKey, ips, function(parsed, exitCode) {
            panel.reportFailure(parsed, exitCode, i18n("Failed to apply %1 mode", modeKey))
            service.refresh()
        })
    }

    function applySavedMode(modeId, modeName) {
        if (!service) return
        service.applyMode(modeId, function(parsed, exitCode) {
            panel.reportFailure(parsed, exitCode, i18n("Failed to apply %1", modeName))
            service.refresh()
        })
    }

    function scrollItemIntoView(item) {
        if (!scroll || !item || !scroll.contentItem) return
        Qt.callLater(function() {
            if (!item || !scroll.contentItem) return
            var flick = scroll.contentItem
            if (flick.contentY === undefined || flick.contentHeight === undefined || !flick.contentItem) return
            var margin = Kirigami.Units.largeSpacing
            var point = item.mapToItem(flick.contentItem, 0, 0)
            var top = point.y
            var bottom = top + item.height
            var viewTop = flick.contentY
            var viewBottom = viewTop + flick.height
            var maxY = Math.max(0, flick.contentHeight - flick.height)
            if (top < viewTop + margin) {
                flick.contentY = Math.max(0, top - margin)
            } else if (bottom > viewBottom - margin) {
                flick.contentY = Math.min(maxY, bottom + margin - flick.height)
            }
        })
    }

    function applyPresetForTarget(targetKey, targetIps, targetMacs, preset) {
        var ips = Model.toList(targetIps)
        if (!preset || ips.length === 0 || !service) return
        panel.uiSetMany(targetMacs, "power", true)
        panel.uiSet(targetKey, "lastTweakedMode", preset.mode)
        panel.uiSet(targetKey, "activePresetColor", preset.color || preset.hex)
        panel.uiSet(targetKey, "activeSceneId", 0)
        panel.uiSet(targetKey, "hasTweaked", false)
        service.hold(3000)

        if (preset.mode === "temp" && preset.temp) {
            var k = Math.round(preset.temp / 50) * 50
            panel.uiSet(targetKey, "temp", k)
            service.batchSetTemp(ips, k, function(parsed, exitCode) {
                panel.reportFailure(parsed, exitCode, i18n("Failed to apply preset temp"))
            })
        } else if (preset.hex || preset.color) {
            var targetHex = String(preset.hex || preset.color)
            if (preset.hue !== undefined && preset.sat !== undefined) {
                panel.uiSet(targetKey, "hue", preset.hue)
                panel.uiSet(targetKey, "sat", preset.sat)
            } else {
                var rgb = Model.hexToRgb(targetHex)
                if (rgb) {
                    var hsv = Model.rgbToHsv(rgb.r, rgb.g, rgb.b)
                    panel.uiSet(targetKey, "hue", Math.round(hsv.h))
                    panel.uiSet(targetKey, "sat", Math.round(hsv.s * 100))
                }
            }
            service.batchSetHex(ips, targetHex, function(parsed, exitCode) {
                panel.reportFailure(parsed, exitCode, i18n("Failed to apply preset color"))
            })
        }
    }

    function moveCursorV(dy) {
        panel.cursorActive = true
        var list = navItems
        if (!list || list.length === 0) return
        var next = Math.max(0, Math.min(list.length - 1, navIndex + dy))
        if (next !== navIndex) {
            navIndex = next
            actionFocused = false
            subIndex = 0
        }
    }

    function moveCursorH(dx) {
        panel.cursorActive = true
        var item = currentNav
        if (!item) return

        if (item.kind === "header") {
            headerIndex = Math.max(0, Math.min(2, headerIndex + dx))
            return
        }
        if (item.kind === "modes") {
            var customModesLen = service ? Model.toList(service.modes).length : 0
            var totalModes = quickModeDefs.length + customModesLen + 1
            subIndex = Math.max(0, Math.min(totalModes - 1, subIndex + dx))
            return
        }
        if (item.kind === "room" || item.kind === "fixture" || item.kind === "bulb") {
            actionFocused = dx > 0
            return
        }
        if (item.kind === "ctrl-presets") {
            var pList = effectivePresetsFor(item.targetKey, item.targetPresets)
            var hasTweaked = panel.uiGet(item.targetKey, "hasTweaked", false)
            var maxP = Math.max(0, pList.length + (hasTweaked ? 1 : 0) - 1)
            subIndex = Math.max(0, Math.min(maxP, subIndex + dx))
            return
        }
        if (item.kind === "ctrl-scenes") {
            subIndex = Math.max(0, Math.min(sceneDefs.length - 1, subIndex + dx))
            return
        }
        if (!service) return
        if (item.kind === "inline-bright" || item.kind === "ctrl-bright") {
            var curDim = panel.uiGet(item.targetKey, "dimming", item.targetDimming || 100)
            var nextDim = Math.max(10, Math.min(100, Math.round(curDim) + dx * 5))
            panel.uiSet(item.targetKey, "dimming", nextDim)
            panel.uiSetMany(item.targetMacs, "power", true)
            panel.uiSet(item.targetKey, "activeSceneId", 0)
            panel.uiSet(item.targetKey, "activePresetColor", null)
            service.hold(4000)
            service.batchSetBright(item.targetIps, nextDim, null, "slider:" + item.targetKey + ":bright")
            return
        }
        if (item.kind === "ctrl-temp") {
            var curT = panel.uiGet(item.targetKey, "temp", item.targetTemp || 2700)
            var nextT = Math.max(2200, Math.min(6500, Math.round(curT / 100) * 100 + dx * 100))
            panel.uiSet(item.targetKey, "temp", nextT)
            panel.uiSet(item.targetKey, "lastTweakedMode", "temp")
            panel.uiSet(item.targetKey, "activeSceneId", 0)
            panel.uiSet(item.targetKey, "activePresetColor", null)
            panel.uiSet(item.targetKey, "hasTweaked", true)
            panel.uiSetMany(item.targetMacs, "power", true)
            service.hold(4000)
            service.batchSetTemp(item.targetIps, nextT, null, "slider:" + item.targetKey + ":temp")
            return
        }
        if (item.kind === "ctrl-color") {
            var curH = panel.uiGet(item.targetKey, "hue", item.targetHue || 35)
            var nextH = (Math.round(curH) + dx * 15 + 360) % 360
            panel.uiSet(item.targetKey, "hue", nextH)
            panel.uiSet(item.targetKey, "lastTweakedMode", "color")
            panel.uiSet(item.targetKey, "activeSceneId", 0)
            panel.uiSet(item.targetKey, "activePresetColor", null)
            panel.uiSet(item.targetKey, "hasTweaked", true)
            panel.uiSetMany(item.targetMacs, "power", true)
            service.hold(2500)
            service.batchSetHex(item.targetIps, Model.hueToHex(nextH), null, "slider:" + item.targetKey + ":color")
        }
    }

    function activateCursor() {
        var isEnter = wasReturnKey
        wasReturnKey = false
        var item = currentNav
        if (!item) return

        if (item.kind === "header") {
            if (headerIndex === 0) {
                panel.manageMode = !panel.manageMode
                if (!panel.manageMode) panel.clearEdits()
            } else if (headerIndex === 1 && service) {
                service.scan()
            } else {
                panel.toggleAll(panel.counts.on === 0)
            }
            return
        }
        if (item.kind === "modes") {
            var customList = service ? Model.toList(service.modes) : []
            if (subIndex < quickModeDefs.length) {
                panel.applyQuickMode(quickModeDefs[subIndex].key)
            } else if (subIndex < quickModeDefs.length + customList.length) {
                var cm = customList[subIndex - quickModeDefs.length]
                if (cm) panel.applySavedMode(cm.id, cm.name)
            } else {
                panel.addingMode = true
            }
            return
        }
        if (item.kind === "room") {
            if (actionFocused || !isEnter) {
                panel.toggleGroup(item.metrics.allMacs, item.metrics.reachableIps, item.metrics.anyOn)
            } else {
                panel.expandedRoomId = (panel.expandedRoomId === item.roomId ? "" : item.roomId)
                if (panel.expandedRoomId !== "" && service) service.hold(1500)
            }
            return
        }
        if (item.kind === "all-room") {
            panel.expandedControlKey = (panel.expandedControlKey === item.controlKey ? "" : item.controlKey)
            if (panel.expandedControlKey !== "" && service) service.hold(1500)
            return
        }
        if (item.kind === "fixture") {
            if (actionFocused || !isEnter) {
                panel.toggleGroup(item.metrics.allMacs, item.metrics.reachableIps, item.metrics.anyOn)
            } else {
                panel.expandedControlKey = (item.isOpen ? "" : item.fixtureKey)
                if (panel.expandedControlKey !== "" && service) service.hold(1500)
            }
            return
        }
        if (item.kind === "all-fixture") {
            panel.expandedControlKey = item.controlKey
            if (service) service.hold(1500)
            panel.focusNavId("fixture:" + item.fixtureId)
            return
        }
        if (item.kind === "indiv-toggle") {
            panel.toggleFixtureBulbsOpen(item.fixtureId)
            panel.focusNavId(item.id)
            return
        }
        if (item.kind === "bulb") {
            if (actionFocused || !isEnter) {
                panel.toggleSingleLight(item.bulb)
            } else {
                var collapseTarget = (panel.manageMode && item.parentKey !== "") ? "" : item.parentKey
                panel.expandedControlKey = (panel.expandedControlKey === item.ctrlKey ? collapseTarget : item.ctrlKey)
                if (service) service.hold(1500)
                panel.focusNavId(item.id)
            }
            return
        }
        if (item.kind === "ctrl-presets") {
            var pList = effectivePresetsFor(item.targetKey, item.targetPresets)
            if (subIndex >= 0 && subIndex < pList.length) {
                applyPresetForTarget(item.targetKey, item.targetIps, item.targetMacs, pList[subIndex])
            } else if (subIndex === pList.length && panel.uiGet(item.targetKey, "hasTweaked", false)) {
                savePresetForTarget(item)
            }
            return
        }
        if (item.kind === "ctrl-scenes" && service) {
            var sc = sceneDefs[subIndex % sceneDefs.length]
            if (sc && item.targetReachable) {
                panel.uiSetMany(item.targetMacs, "power", true)
                panel.uiSet(item.targetKey, "activeSceneId", sc.id)
                panel.uiSet(item.targetKey, "activePresetColor", null)
                panel.uiSet(item.targetKey, "lastTweakedMode", "scene")
                panel.uiSet(item.targetKey, "hasTweaked", false)
                service.batchSetScene(item.targetIps, sc.id, function(parsed, exitCode) {
                    panel.reportFailure(parsed, exitCode, i18n("Failed to set %1 scene", sc.name))
                })
            }
        }
    }

    function savePresetForTarget(item) {
        if (!service) return
        var mode = panel.uiGet(item.targetKey, "lastTweakedMode", "temp")
        if (mode !== "color") mode = "temp"
        var kelvin = Math.round(panel.uiGet(item.targetKey, "temp", item.targetTemp || 2700))
        var h = panel.uiGet(item.targetKey, "hue", item.targetHue || 35)
        var s = panel.uiGet(item.targetKey, "sat", item.targetSat || 100) / 100
        var rgb = Model.hsvToRgb(h, s, 1)
        var hex = Model.rgbToHex(rgb.r, rgb.g, rgb.b).toUpperCase()
        var dotColor = (mode === "temp") ? Model.kelvinToHex(kelvin) : hex
        var newPreset = { color: dotColor, mode: mode, hex: dotColor }
        if (mode === "temp") {
            newPreset.name = kelvin + "K"
            newPreset.temp = kelvin
        } else {
            newPreset.name = hex
            newPreset.hue = Math.round(h)
            newPreset.sat = Math.round(s * 100)
            newPreset.r = rgb.r
            newPreset.g = rgb.g
            newPreset.b = rgb.b
        }
        panel.uiSet(item.targetKey, "savedFeedback", true)
        panel.uiSet(item.targetKey, "hasTweaked", false)
        service.savePreset(item.targetKey, newPreset, function(parsed, exitCode) {
            if (parsed && parsed.ok && parsed.presets !== null) {
                panel.uiSet(item.targetKey, "presets", Model.toList(parsed.presets))
            } else {
                panel.reportFailure(parsed, exitCode, i18n("Failed to save preset"))
            }
        })
    }

    function toggleFocusedPower() {
        var item = currentNav
        if (!item) return
        if (item.kind === "header" || item.kind === "modes") {
            panel.toggleAll(panel.counts.on === 0)
        } else if (item.kind === "room" || item.kind === "fixture") {
            panel.toggleGroup(item.metrics.allMacs, item.metrics.reachableIps, item.metrics.anyOn)
        } else if (item.kind === "bulb") {
            panel.toggleSingleLight(item.bulb)
        }
    }

    function toggleFocusedExpand() {
        var item = currentNav
        if (!item) return
        if (item.kind === "room") {
            panel.expandedRoomId = (panel.expandedRoomId === item.roomId ? "" : item.roomId)
            if (panel.expandedRoomId !== "" && service) service.hold(1500)
        } else if (item.kind === "fixture") {
            panel.expandedControlKey = (item.isOpen ? "" : item.fixtureKey)
            if (panel.expandedControlKey !== "" && service) service.hold(1500)
        } else if (item.kind === "all-room") {
            panel.expandedControlKey = (panel.expandedControlKey === item.controlKey ? "" : item.controlKey)
        } else if (item.kind === "all-fixture") {
            panel.expandedControlKey = item.controlKey
            if (service) service.hold(1500)
            panel.focusNavId("fixture:" + item.fixtureId)
        } else if (item.kind === "indiv-toggle") {
            panel.toggleFixtureBulbsOpen(item.fixtureId)
            panel.focusNavId(item.id)
        } else if (item.kind === "bulb") {
            var collapseTarget = (panel.manageMode && item.parentKey !== "") ? "" : item.parentKey
            panel.expandedControlKey = (panel.expandedControlKey === item.ctrlKey ? collapseTarget : item.ctrlKey)
            if (service) service.hold(1500)
            panel.focusNavId(item.id)
        }
    }

    function startRenameFocused() {
        var item = currentNav
        if (!item) return
        if (item.kind === "bulb") {
            panel.editingMac = item.mac
        } else if (item.kind === "room") {
            if (item.isSingleBulb && item.singleBulb) {
                panel.expandedRoomId = item.roomId
                panel.editingMac = String(item.singleBulb.mac)
            } else if (item.roomId !== "unassigned") {
                panel.editingRoomId = item.roomId
            }
        } else if (item.kind === "fixture") {
            panel.editingFixtureId = item.fixtureId
        }
    }

    function blinkFocused() {
        var item = currentNav
        if (!item || !service) return
        if (item.kind === "bulb" && item.bulb && item.bulb.reachable) {
            service.blink(item.ip, function(parsed, exitCode) {
                panel.reportFailure(parsed, exitCode, i18n("Blink failed"))
            })
        } else if (item.kind === "room" && item.isSingleBulb && item.singleBulb && item.singleBulb.reachable) {
            service.blink(String(item.singleBulb.ip), function(parsed, exitCode) {
                panel.reportFailure(parsed, exitCode, i18n("Blink failed"))
            })
        }
    }

    function deleteFocusedSubItem() {
        var item = currentNav
        if (!item || !service) return
        if (item.kind === "modes") {
            var customList = Model.toList(service.modes)
            if (subIndex >= quickModeDefs.length && subIndex < quickModeDefs.length + customList.length) {
                var cm = customList[subIndex - quickModeDefs.length]
                if (cm) service.deleteMode(cm.id, function(parsed, exitCode) {
                    panel.reportFailure(parsed, exitCode, i18n("Failed to delete mode"))
                })
            }
        } else if (item.kind === "ctrl-presets") {
            var current = effectivePresetsFor(item.targetKey, item.targetPresets).slice()
            if (subIndex >= 0 && subIndex < current.length) {
                current.splice(subIndex, 1)
                panel.uiSet(item.targetKey, "presets", current)
                service.deletePreset(item.targetKey, subIndex, function(parsed, exitCode) {
                    if (parsed && parsed.ok && parsed.presets !== null) {
                        panel.uiSet(item.targetKey, "presets", Model.toList(parsed.presets))
                    } else {
                        panel.reportFailure(parsed, exitCode, i18n("Failed to delete preset"))
                    }
                })
                if (subIndex >= current.length) subIndex = Math.max(0, current.length - 1)
            }
        }
    }

    header: PlasmaExtras.PlasmoidHeading {
        position: PlasmaExtras.PlasmoidHeading.Header
        implicitHeight: headerRow.implicitHeight + topPadding + bottomPadding

        RowLayout {
            id: headerRow
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing * 1.5

            Kirigami.Icon {
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                Layout.alignment: Qt.AlignVCenter
                source: Qt.resolvedUrl("../icons/bulb.svg")
                isMask: true
                color: panel.counts.on > 0 ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor

                Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    text: i18n("WiZ Lights")
                    elide: Text.ElideRight
                }

                PlasmaComponents.Label {
                    id: heroSubtitle
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: panel.manageMode
                        ? i18n("Manage rooms, groups & bulbs")
                        : ((panel.service && panel.service.scanning)
                            ? panel.currentScanPhrase
                            : ((panel.service && !panel.service.hasLiveStatus && panel.service.busy)
                                ? i18n("Loading lights…")
                                : (panel.counts.total > 0
                                    ? (panel.counts.on > 0 ? panel.heroPhraseText : i18n("Lights out"))
                                    : i18n("No bulbs found"))))
                    font: Kirigami.Theme.smallFont
                    color: Kirigami.Theme.disabledTextColor
                    opacity: 0.85
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.ToolButton {
                    id: manageBtn
                    icon.name: "configure"
                    checkable: true
                    checked: panel.manageMode
                    focusPolicy: Qt.NoFocus
                    display: QQC2.AbstractButton.IconOnly
                    highlighted: panel.isNavFocused("header") && panel.headerIndex === 0
                    onClicked: {
                        panel.manageMode = !panel.manageMode
                        if (!panel.manageMode) panel.clearEdits()
                    }
                    onHoveredChanged: {
                        if (hovered) {
                            panel.cursorActive = true
                            panel.navIndex = 0
                            panel.headerIndex = 0
                        }
                    }

                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: panel.manageMode
                        ? i18n("Done managing (M)")
                        : i18n("Manage rooms, groups & bulbs (M)")
                    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                }

                PlasmaComponents.ToolButton {
                    id: scanBtn
                    icon.name: (panel.service && panel.service.scanning) ? "" : "view-refresh"
                    enabled: !(panel.service && panel.service.scanning)
                    focusPolicy: Qt.NoFocus
                    display: QQC2.AbstractButton.IconOnly
                    highlighted: panel.isNavFocused("header") && panel.headerIndex === 1
                    onClicked: if (panel.service) panel.service.scan()
                    onHoveredChanged: {
                        if (hovered) {
                            panel.cursorActive = true
                            panel.navIndex = 0
                            panel.headerIndex = 1
                        }
                    }

                    PlasmaComponents.BusyIndicator {
                        anchors.centerIn: parent
                        width: Kirigami.Units.iconSizes.small
                        height: width
                        running: !!(panel.service && panel.service.scanning)
                        visible: running
                    }

                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: (panel.service && panel.service.scanning)
                        ? panel.currentScanPhrase
                        : ((panel.service && panel.service.lastUpdated.getTime() > 0)
                            ? i18n("Scan network (R) · updated %1", Qt.formatDateTime(panel.service.lastUpdated, "hh:mm:ss"))
                            : i18n("Scan network for WiZ bulbs (R)"))
                    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                }

                PlasmaComponents.ToolButton {
                    icon.name: "window-pin"
                    checkable: true
                    checked: panel.mainRoot ? panel.mainRoot.pinned : false
                    visible: Plasmoid.formFactor !== PlasmaCore.Types.Planar
                    focusPolicy: Qt.NoFocus
                    display: QQC2.AbstractButton.IconOnly
                    onClicked: if (panel.mainRoot) panel.mainRoot.pinned = !panel.mainRoot.pinned

                    PlasmaComponents.ToolTip.visible: hovered
                    PlasmaComponents.ToolTip.text: (panel.mainRoot && panel.mainRoot.pinned)
                        ? i18n("Unpin popup")
                        : i18n("Keep popup open")
                    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                }

                PowerSwitch {
                    visible: panel.counts.total > 0
                    Layout.alignment: Qt.AlignVCenter
                    activeState: panel.counts.on > 0
                    pending: !!(panel.service && panel.service.busy)
                    hasCursor: panel.isNavFocused("header") && panel.headerIndex === 2
                    tooltipText: panel.counts.on > 0 ? i18n("Turn all lights off") : i18n("Turn all lights on")
                    onToggledRequest: panel.toggleAll(panel.counts.on === 0)
                }
            }
        }
    }

    FocusScope {
        id: catcher
        anchors.fill: parent
        focus: true

        readonly property bool blocked: panel.editingMac !== ""
            || panel.editingRoomId !== ""
            || panel.editingFixtureId !== ""
            || panel.addingFixtureRoomId !== ""
            || panel.addingMode
            || panel.manageAddFocus

        Keys.onPressed: function(event) {
            if (catcher.blocked) return

            if (event.key === Qt.Key_Escape) {
                if (panel.movingMac !== "") panel.movingMac = ""
                else if (panel.manageMode) {
                    panel.manageMode = false
                    panel.clearEdits()
                } else if (panel.mainRoot) {
                    panel.mainRoot.expanded = false
                }
                event.accepted = true
                return
            }

            if (event.key === Qt.Key_Up || event.text === "k") {
                if (!panel.cursorActive) panel.cursorActive = true
                else panel.moveCursorV(-1)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Down || event.text === "j" || event.key === Qt.Key_Tab) {
                if (!panel.cursorActive) panel.cursorActive = true
                else panel.moveCursorV(1)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Backtab) {
                if (!panel.cursorActive) panel.cursorActive = true
                else panel.moveCursorV(-1)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Left || event.text === "h") {
                if (!panel.cursorActive) panel.cursorActive = true
                else panel.moveCursorH(-1)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Right || event.text === "l") {
                if (!panel.cursorActive) panel.cursorActive = true
                else panel.moveCursorH(1)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                panel.wasReturnKey = true
                if (panel.cursorActive) panel.activateCursor()
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Space) {
                panel.wasReturnKey = false
                if (panel.cursorActive) panel.activateCursor()
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                if (panel.cursorActive) panel.deleteFocusedSubItem()
                event.accepted = true
                return
            }

            var t = event.text || ""
            if (t === "r" || t === "R") {
                if (panel.service) panel.service.scan()
                event.accepted = true
            } else if (t === "m" || t === "M") {
                panel.manageMode = !panel.manageMode
                if (!panel.manageMode) panel.clearEdits()
                event.accepted = true
            } else if (t === "t" || t === "T") {
                panel.toggleFocusedPower()
                event.accepted = true
            } else if (t === "e" || t === "E" || t === "o" || t === "O") {
                panel.toggleFocusedExpand()
                event.accepted = true
            } else if (t === "n" || t === "N") {
                panel.startRenameFocused()
                event.accepted = true
            } else if (t === "b" || t === "B") {
                panel.blinkFocused()
                event.accepted = true
            }
        }

        PlasmaComponents.ScrollView {
            id: scroll
            anchors.fill: parent
            clip: true
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            Column {
                id: body
                width: scroll.availableWidth
                padding: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing

                readonly property real innerWidth: Math.max(0, width - leftPadding - rightPadding)

                // House-Wide Quick Modes & Saved Snapshots
                ColumnLayout {
                    visible: !panel.manageMode && panel.service && panel.service.lights.length > 0
                    width: body.innerWidth
                    spacing: Kirigami.Units.smallSpacing * 1.5

                    Flow {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing * 1.25

                        Repeater {
                            model: panel.quickModeDefs
                            delegate: PillButton {
                                required property var modelData
                                required property int index
                                label: modelData.name
                                tooltip: modelData.tip
                                hasCursor: panel.isNavFocused("modes") && panel.subIndex === index
                                onChosen: panel.applyQuickMode(modelData.key)
                            }
                        }

                        Repeater {
                            model: panel.service ? panel.service.modes : []
                            delegate: PillButton {
                                required property var modelData
                                required property int index
                                label: Model.plainText(modelData.name)
                                tooltip: Model.plainText(i18n("Apply saved snapshot \"%1\" · Right-click to delete", modelData.name))
                                hasCursor: panel.isNavFocused("modes") && panel.subIndex === (panel.quickModeDefs.length + index)
                                onChosen: panel.applySavedMode(modelData.id, modelData.name)
                                onRightChosen: if (panel.service) {
                                    panel.service.deleteMode(modelData.id, function(parsed, exitCode) {
                                        panel.reportFailure(parsed, exitCode, i18n("Failed to delete mode"))
                                    })
                                }
                            }
                        }

                        PillButton {
                            label: panel.addingMode ? i18n("Cancel") : i18n("+ Save Mode")
                            tooltip: i18n("Snapshot all currently reachable bulbs into a 1-click house mode")
                            hasCursor: panel.isNavFocused("modes") && panel.subIndex === (panel.quickModeDefs.length + (panel.service ? Model.toList(panel.service.modes).length : 0))
                            onChosen: panel.addingMode = !panel.addingMode
                        }
                    }

                    RowLayout {
                        visible: panel.addingMode
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing * 1.25

                        PlasmaComponents.TextField {
                            id: saveModeField
                            Layout.fillWidth: true
                            placeholderText: i18n("Mode name (e.g. Movie Night)")
                            onVisibleChanged: if (visible) {
                                text = ""
                                forceActiveFocus()
                            }
                            onAccepted: commitMode()
                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Escape) {
                                    panel.addingMode = false
                                    catcher.forceActiveFocus()
                                    event.accepted = true
                                }
                            }
                            function commitMode() {
                                var name = text.trim()
                                panel.addingMode = false
                                catcher.forceActiveFocus()
                                if (name === "" || !panel.service) return
                                panel.service.saveMode(name, function(parsed, exitCode) {
                                    panel.reportFailure(parsed, exitCode, i18n("Failed to save mode"))
                                })
                            }
                        }

                        PillButton {
                            label: i18n("Save")
                            accent: true
                            onChosen: saveModeField.commitMode()
                        }
                    }
                }

                // Manage Mode Toolbar (Add Room / Add Bulb by IP)
                Rectangle {
                    visible: panel.manageMode
                    width: body.innerWidth
                    implicitHeight: manageBoxCol.implicitHeight + Kirigami.Units.largeSpacing * 1.5
                    radius: Kirigami.Units.smallSpacing * 1.5
                    color: Kirigami.Theme.alternateBackgroundColor
                    border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.16)
                    border.width: 1

                    ColumnLayout {
                        id: manageBoxCol
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing * 0.75
                        spacing: Kirigami.Units.smallSpacing * 1.5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing * 1.25

                            PlasmaComponents.TextField {
                                id: addRoomField
                                Layout.fillWidth: true
                                placeholderText: i18n("New room name (e.g. Studio)")
                                onActiveFocusChanged: panel.manageAddFocus = activeFocus || addIpField.activeFocus || addNameField.activeFocus
                                onAccepted: submitRoom()
                                Keys.onPressed: function(event) {
                                    if (event.key === Qt.Key_Escape) {
                                        text = ""
                                        catcher.forceActiveFocus()
                                        event.accepted = true
                                    }
                                }
                                function submitRoom() {
                                    var name = text.trim()
                                    if (name === "" || !panel.service) return
                                    text = ""
                                    catcher.forceActiveFocus()
                                    panel.service.addRoom(name, function(parsed, exitCode) {
                                        panel.reportFailure(parsed, exitCode, i18n("Failed to add room"))
                                    })
                                }
                            }

                            PillButton {
                                label: i18n("+ Room")
                                accent: true
                                onChosen: addRoomField.submitRoom()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing * 1.25

                            PlasmaComponents.TextField {
                                id: addIpField
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 8.5
                                placeholderText: i18n("Bulb IP (192.168.1.x)")
                                onActiveFocusChanged: panel.manageAddFocus = activeFocus || addRoomField.activeFocus || addNameField.activeFocus
                                onAccepted: submitBulb()
                                Keys.onPressed: function(event) {
                                    if (event.key === Qt.Key_Escape) {
                                        catcher.forceActiveFocus()
                                        event.accepted = true
                                    }
                                }
                                function submitBulb() {
                                    var ip = addIpField.text.trim()
                                    var bname = addNameField.text.trim()
                                    if (ip === "" || !panel.service) return
                                    addIpField.text = ""
                                    addNameField.text = ""
                                    catcher.forceActiveFocus()
                                    panel.service.addBulb(ip, bname, function(parsed, exitCode) {
                                        panel.reportFailure(parsed, exitCode, i18n("Failed to add bulb"))
                                    })
                                }
                            }

                            PlasmaComponents.TextField {
                                id: addNameField
                                Layout.fillWidth: true
                                placeholderText: i18n("Name (optional)")
                                onActiveFocusChanged: panel.manageAddFocus = activeFocus || addRoomField.activeFocus || addIpField.activeFocus
                                onAccepted: addIpField.submitBulb()
                                Keys.onPressed: function(event) {
                                    if (event.key === Qt.Key_Escape) {
                                        catcher.forceActiveFocus()
                                        event.accepted = true
                                    }
                                }
                            }

                            PillButton {
                                label: i18n("+ Bulb")
                                onChosen: addIpField.submitBulb()
                            }
                        }
                    }
                }

                // Inline error message
                PlasmaComponents.Label {
                    visible: panel.service && panel.service.lastError !== "" && panel.service.lastError !== "undefined"
                    width: body.innerWidth
                    textFormat: Text.PlainText
                    text: panel.service ? panel.service.lastError : ""
                    color: Kirigami.Theme.negativeTextColor
                    font: Kirigami.Theme.smallFont
                    wrapMode: Text.WordWrap
                }

                // Empty state placeholder
                PlasmaExtras.PlaceholderMessage {
                    visible: panel.service
                        && panel.service.hasLiveStatus
                        && !panel.service.scanning
                        && !panel.service.busy
                        && panel.service.lights.length === 0
                        && panel.service.lastError === ""
                    width: body.innerWidth
                    iconName: "hint"
                    text: i18n("No WiZ bulbs saved yet")
                    explanation: i18n("Make sure local communication is enabled in the WiZ app and UDP port 38899 is allowed, then scan your network.")
                    helpfulAction: Kirigami.Action {
                        icon.name: "view-refresh"
                        text: i18n("Scan Network")
                        onTriggered: if (panel.service) panel.service.scan()
                    }
                }

                Kirigami.Separator {
                    visible: panel.roomTree.length > 0
                    width: body.innerWidth
                }

                // Rooms / Fixtures / Bulbs Tree
                Repeater {
                    model: panel.roomTree

                    delegate: ColumnLayout {
                        id: roomDelegate
                        required property var modelData
                        required property int index
                        width: body.innerWidth
                        spacing: Kirigami.Units.smallSpacing * 1.5

                        readonly property string roomId: String(modelData.id)
                        readonly property bool expanded: panel.expandedRoomId === roomId
                        readonly property var metrics: Model.groupMetrics(modelData.allLights, panel.uiState)
                        readonly property var singleBulb: (modelData.isSingleBulb && modelData.standaloneLights.length === 1) ? modelData.standaloneLights[0] : null
                        readonly property string singleMac: singleBulb ? String(singleBulb.mac) : ""
                        readonly property bool editingSingle: singleMac !== "" && panel.editingMac === singleMac
                        readonly property bool editingRoom: panel.editingRoomId === roomId
                        readonly property bool addingFixture: panel.addingFixtureRoomId === roomId

                        // Room Header Row
                        CursorSurface {
                            id: roomHeaderSurface
                            Layout.fillWidth: true
                            implicitHeight: roomHeaderRow.implicitHeight + Kirigami.Units.smallSpacing * 1.5
                            hasCursor: panel.isNavFocused("room:" + roomDelegate.roomId) && !panel.actionFocused
                            normalColor: roomDelegate.expanded
                                ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                                : "transparent"
                            onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(roomHeaderSurface)

                            RowLayout {
                                id: roomHeaderRow
                                anchors.fill: parent
                                anchors.leftMargin: panel.rowPad
                                anchors.rightMargin: panel.rowPad
                                spacing: panel.rowGap

                                MouseArea {
                                    Layout.fillWidth: true
                                    implicitHeight: roomInnerRow.implicitHeight
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        panel.expandedRoomId = roomDelegate.expanded ? "" : roomDelegate.roomId
                                        if (panel.expandedRoomId !== "" && panel.service) panel.service.hold(1500)
                                    }

                                    RowLayout {
                                        id: roomInnerRow
                                        anchors.fill: parent
                                        spacing: panel.rowGap

                                        PlasmaComponents.Label {
                                            Layout.alignment: Qt.AlignVCenter
                                            Layout.preferredWidth: panel.chevronWidth
                                            horizontalAlignment: Text.AlignHCenter
                                            textFormat: Text.PlainText
                                            text: roomDelegate.expanded ? "▾" : "▸"
                                            color: Kirigami.Theme.disabledTextColor
                                        }

                                        ColorDot {
                                            Layout.alignment: Qt.AlignVCenter
                                            dotSize: panel.dotSize
                                            dotColor: roomDelegate.metrics.dotColor
                                            lit: roomDelegate.metrics.anyOn && roomDelegate.metrics.anyReachable
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: Kirigami.Units.smallSpacing

                                                Kirigami.Heading {
                                                    Layout.maximumWidth: roomInnerRow.width
                                                    level: 4
                                                    textFormat: Text.PlainText
                                                    text: roomDelegate.modelData.name
                                                    color: panel.rowTitleColor(roomDelegate.metrics.anyReachable, roomDelegate.metrics.anyOn)
                                                    font.bold: true
                                                    elide: Text.ElideRight

                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                }

                                                PlasmaComponents.ToolButton {
                                                    visible: roomDelegate.singleBulb !== null && (roomDelegate.expanded || panel.manageMode) && !!roomDelegate.singleBulb.reachable
                                                    icon.name: "draw-star"
                                                    text: "✦"
                                                    display: QQC2.AbstractButton.IconOnly
                                                    implicitWidth: Kirigami.Units.gridUnit * 1.3
                                                    implicitHeight: implicitWidth
                                                    focusPolicy: Qt.NoFocus
                                                    onClicked: if (panel.service) {
                                                        panel.service.blink(String(roomDelegate.singleBulb.ip), function(parsed, exitCode) {
                                                            panel.reportFailure(parsed, exitCode, i18n("Blink failed"))
                                                        })
                                                    }
                                                    PlasmaComponents.ToolTip.visible: hovered
                                                    PlasmaComponents.ToolTip.text: i18n("Blink bulb to identify (B)")
                                                    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                }

                                                PlasmaComponents.ToolButton {
                                                    visible: roomDelegate.expanded && roomDelegate.singleBulb !== null && !roomDelegate.editingSingle
                                                    icon.name: "edit-rename"
                                                    display: QQC2.AbstractButton.IconOnly
                                                    implicitWidth: Kirigami.Units.gridUnit * 1.3
                                                    implicitHeight: implicitWidth
                                                    focusPolicy: Qt.NoFocus
                                                    onClicked: panel.editingMac = roomDelegate.singleMac
                                                    PlasmaComponents.ToolTip.visible: hovered
                                                    PlasmaComponents.ToolTip.text: i18n("Rename bulb (N)")
                                                    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                }
                                            }

                                            PlasmaComponents.Label {
                                                Layout.fillWidth: true
                                                textFormat: Text.PlainText
                                                text: roomDelegate.singleBulb
                                                    ? Model.metaText(roomDelegate.singleBulb)
                                                    : Model.groupMetaText(roomDelegate.metrics, roomDelegate.modelData.fixtures.length)
                                                color: (roomDelegate.metrics.anyReachable || roomDelegate.metrics.total === 0)
                                                    ? Kirigami.Theme.disabledTextColor
                                                    : Kirigami.Theme.negativeTextColor
                                                font: Kirigami.Theme.smallFont
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                // Manage actions for rooms
                                RowLayout {
                                    visible: panel.manageMode && roomDelegate.roomId !== "unassigned"
                                    spacing: 1

                                    PlasmaComponents.ToolButton {
                                        icon.name: "arrow-up"
                                        display: QQC2.AbstractButton.IconOnly
                                        implicitWidth: Kirigami.Units.gridUnit * 1.35
                                        implicitHeight: implicitWidth
                                        focusPolicy: Qt.NoFocus
                                        onClicked: if (panel.service) {
                                            panel.service.moveRoom(roomDelegate.roomId, "up", function(parsed, exitCode) {
                                                panel.reportFailure(parsed, exitCode, i18n("Move room failed"))
                                            })
                                        }
                                        PlasmaComponents.ToolTip.visible: hovered
                                        PlasmaComponents.ToolTip.text: i18n("Move room up")
                                        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                    }

                                    PlasmaComponents.ToolButton {
                                        icon.name: "arrow-down"
                                        display: QQC2.AbstractButton.IconOnly
                                        implicitWidth: Kirigami.Units.gridUnit * 1.35
                                        implicitHeight: implicitWidth
                                        focusPolicy: Qt.NoFocus
                                        onClicked: if (panel.service) {
                                            panel.service.moveRoom(roomDelegate.roomId, "down", function(parsed, exitCode) {
                                                panel.reportFailure(parsed, exitCode, i18n("Move room down"))
                                            })
                                        }
                                        PlasmaComponents.ToolTip.visible: hovered
                                        PlasmaComponents.ToolTip.text: i18n("Move room down")
                                        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                    }

                                    PlasmaComponents.ToolButton {
                                        icon.name: "edit-rename"
                                        display: QQC2.AbstractButton.IconOnly
                                        implicitWidth: Kirigami.Units.gridUnit * 1.35
                                        implicitHeight: implicitWidth
                                        focusPolicy: Qt.NoFocus
                                        onClicked: panel.editingRoomId = roomDelegate.roomId
                                        PlasmaComponents.ToolTip.visible: hovered
                                        PlasmaComponents.ToolTip.text: i18n("Rename room")
                                        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                    }

                                    PlasmaComponents.ToolButton {
                                        icon.name: "list-add"
                                        display: QQC2.AbstractButton.IconOnly
                                        implicitWidth: Kirigami.Units.gridUnit * 1.35
                                        implicitHeight: implicitWidth
                                        focusPolicy: Qt.NoFocus
                                        onClicked: {
                                            panel.expandedRoomId = roomDelegate.roomId
                                            panel.addingFixtureRoomId = (panel.addingFixtureRoomId === roomDelegate.roomId ? "" : roomDelegate.roomId)
                                        }
                                        PlasmaComponents.ToolTip.visible: hovered
                                        PlasmaComponents.ToolTip.text: i18n("Add fixture group to room")
                                        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                    }

                                    PlasmaComponents.ToolButton {
                                        icon.name: "delete"
                                        display: QQC2.AbstractButton.IconOnly
                                        implicitWidth: Kirigami.Units.gridUnit * 1.35
                                        implicitHeight: implicitWidth
                                        focusPolicy: Qt.NoFocus
                                        onClicked: if (panel.service) {
                                            panel.service.deleteRoom(roomDelegate.roomId, function(parsed, exitCode) {
                                                panel.reportFailure(parsed, exitCode, i18n("Delete room failed"))
                                            })
                                        }
                                        PlasmaComponents.ToolTip.visible: hovered
                                        PlasmaComponents.ToolTip.text: i18n("Delete room (keeps bulbs as Unassigned)")
                                        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                    }
                                }

                                PowerSwitch {
                                    visible: !panel.manageMode && roomDelegate.metrics.total > 0
                                    Layout.alignment: Qt.AlignVCenter
                                    activeState: roomDelegate.metrics.anyOn
                                    pending: roomDelegate.metrics.pending
                                    canToggle: roomDelegate.metrics.anyReachable
                                    hasCursor: panel.isNavFocused("room:" + roomDelegate.roomId) && panel.actionFocused
                                    tooltipText: Model.plainText((roomDelegate.metrics.anyOn ? i18n("Turn off ") : i18n("Turn on ")) + roomDelegate.modelData.name)
                                    onToggledRequest: panel.toggleGroup(roomDelegate.metrics.allMacs, roomDelegate.metrics.reachableIps, roomDelegate.metrics.anyOn)
                                }
                            }
                        }

                        // Inline Brightness Slider on collapsed Room
                        CursorSurface {
                            id: roomInlineBrightSurface
                            visible: !panel.manageMode && !roomDelegate.expanded && roomDelegate.metrics.anyOn && roomDelegate.metrics.anyReachable
                            Layout.fillWidth: true
                            Layout.leftMargin: panel.roomContentIndent
                            Layout.rightMargin: Kirigami.Units.smallSpacing
                            implicitHeight: roomInlineRow.implicitHeight + Kirigami.Units.smallSpacing
                            hasCursor: panel.isNavFocused("inline-bright:" + roomDelegate.modelData.key)
                            onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(roomInlineBrightSurface)

                            RowLayout {
                                id: roomInlineRow
                                anchors.fill: parent
                                anchors.leftMargin: Kirigami.Units.smallSpacing
                                anchors.rightMargin: Kirigami.Units.smallSpacing
                                spacing: Kirigami.Units.smallSpacing * 1.5

                                PillSlider {
                                    id: roomInlineSlider
                                    Layout.fillWidth: true
                                    sliderType: "brightness"
                                    minimum: 10
                                    maximum: 100
                                    value: panel.uiGet(roomDelegate.modelData.key, "dimming", roomDelegate.metrics.dimming)

                                    onMoved: function(v) {
                                        panel.uiSet(roomDelegate.modelData.key, "dimming", Math.round(v))
                                        if (panel.service) panel.service.hold(4000)
                                        roomInlineTimer.restart()
                                    }
                                    onReleased: function(v) {
                                        panel.uiSet(roomDelegate.modelData.key, "dimming", Math.round(v))
                                        roomInlineTimer.stop()
                                        if (panel.service) {
                                            panel.service.hold(4000)
                                            panel.service.batchSetBright(roomDelegate.metrics.reachableIps, Math.round(v), function(parsed, exitCode) {
                                                panel.reportFailure(parsed, exitCode, i18n("Failed to set brightness"))
                                            }, "slider:" + roomDelegate.modelData.key + ":bright")
                                        }
                                    }

                                    Timer {
                                        id: roomInlineTimer
                                        interval: 200
                                        onTriggered: if (panel.service) {
                                            panel.service.batchSetBright(roomDelegate.metrics.reachableIps, Math.round(roomInlineSlider.displayValue), function(parsed, exitCode) {
                                                panel.reportFailure(parsed, exitCode, i18n("Failed to set brightness"))
                                            }, "slider:" + roomDelegate.modelData.key + ":bright")
                                        }
                                    }
                                }

                                PlasmaComponents.Label {
                                    Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                                    textFormat: Text.PlainText
                                    text: Math.round(roomInlineSlider.displayValue) + "%"
                                    color: Kirigami.Theme.disabledTextColor
                                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                    font.family: Kirigami.Theme.smallFont.family
                                    font.bold: true
                                    horizontalAlignment: Text.AlignRight
                                }
                            }
                        }

                        // Inline rename Room
                        PlasmaComponents.TextField {
                            Layout.fillWidth: true
                            Layout.leftMargin: panel.roomContentIndent
                            visible: roomDelegate.editingRoom
                            text: roomDelegate.modelData.name || ""
                            placeholderText: i18n("Room name")
                            onAccepted: commitRoom()
                            onVisibleChanged: if (visible) {
                                text = roomDelegate.modelData.name || ""
                                selectAll()
                                forceActiveFocus()
                            }
                            onActiveFocusChanged: if (!activeFocus && roomDelegate.editingRoom) commitRoom()
                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Escape) {
                                    panel.editingRoomId = ""
                                    catcher.forceActiveFocus()
                                    event.accepted = true
                                }
                            }
                            function commitRoom() {
                                if (panel.editingRoomId !== roomDelegate.roomId) return
                                var name = text.trim()
                                panel.editingRoomId = ""
                                catcher.forceActiveFocus()
                                if (name === "" || name === String(roomDelegate.modelData.name || "") || !panel.service) return
                                panel.service.renameRoom(roomDelegate.roomId, name, function(parsed, exitCode) {
                                    panel.reportFailure(parsed, exitCode, i18n("Rename room failed"))
                                })
                            }
                        }

                        // Inline Add Fixture to Room
                        RowLayout {
                            visible: roomDelegate.addingFixture
                            Layout.fillWidth: true
                            Layout.leftMargin: panel.roomContentIndent
                            spacing: Kirigami.Units.smallSpacing * 1.25

                            PlasmaComponents.TextField {
                                id: addFxField
                                Layout.fillWidth: true
                                placeholderText: i18n("New group name (e.g. Desk Lamp)")
                                onVisibleChanged: if (visible) {
                                    text = ""
                                    forceActiveFocus()
                                }
                                onAccepted: commitFx()
                                Keys.onPressed: function(event) {
                                    if (event.key === Qt.Key_Escape) {
                                        panel.addingFixtureRoomId = ""
                                        catcher.forceActiveFocus()
                                        event.accepted = true
                                    }
                                }
                                function commitFx() {
                                    if (panel.addingFixtureRoomId !== roomDelegate.roomId) return
                                    var name = text.trim()
                                    panel.addingFixtureRoomId = ""
                                    catcher.forceActiveFocus()
                                    if (name === "" || !panel.service) return
                                    panel.service.addFixture(roomDelegate.roomId, name, function(parsed, exitCode) {
                                        panel.reportFailure(parsed, exitCode, i18n("Add group failed"))
                                    })
                                }
                            }

                            PillButton {
                                label: i18n("Add")
                                accent: true
                                onChosen: addFxField.commitFx()
                            }
                        }

                        // Inline rename for single-bulb room
                        PlasmaComponents.TextField {
                            Layout.fillWidth: true
                            Layout.leftMargin: panel.roomContentIndent
                            visible: roomDelegate.editingSingle
                            text: roomDelegate.singleBulb ? (roomDelegate.singleBulb.name || "") : ""
                            placeholderText: i18n("Bulb name")
                            onAccepted: commitSingle()
                            onVisibleChanged: if (visible) {
                                text = roomDelegate.singleBulb ? (roomDelegate.singleBulb.name || "") : ""
                                selectAll()
                                forceActiveFocus()
                            }
                            onActiveFocusChanged: if (!activeFocus && roomDelegate.editingSingle) commitSingle()
                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Escape) {
                                    text = roomDelegate.singleBulb ? (roomDelegate.singleBulb.name || "") : ""
                                    panel.editingMac = ""
                                    catcher.forceActiveFocus()
                                    event.accepted = true
                                }
                            }
                            function commitSingle() {
                                if (panel.editingMac !== roomDelegate.singleMac) return
                                var name = text.trim()
                                panel.editingMac = ""
                                catcher.forceActiveFocus()
                                if (!roomDelegate.singleBulb || name === "" || name === String(roomDelegate.singleBulb.name || "") || !panel.service) return
                                panel.service.rename(roomDelegate.singleMac, name, function(parsed, exitCode) {
                                    panel.reportFailure(parsed, exitCode, i18n("Rename failed"))
                                })
                            }
                        }

                        // Single-bulb room directly shows controls
                        Item {
                            visible: roomDelegate.expanded && roomDelegate.singleBulb !== null
                            Layout.fillWidth: true
                            implicitHeight: singleCard.implicitHeight

                            Rectangle {
                                x: panel.roomRailX
                                y: 2
                                width: 2
                                height: Math.max(0, parent.height - 4)
                                radius: 1
                                color: panel.guideRailColor(roomDelegate.metrics.anyOn)
                            }

                            Rectangle {
                                id: singleCard
                                anchors.left: parent.left
                                anchors.leftMargin: panel.roomContentIndent + Kirigami.Units.smallSpacing
                                anchors.right: parent.right
                                implicitHeight: singleControls.implicitHeight + Kirigami.Units.smallSpacing * 4
                                radius: Kirigami.Units.smallSpacing * 1.5
                                color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.11)
                                border.width: 1

                                LightControls {
                                    id: singleControls
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Kirigami.Units.smallSpacing * 2
                                    controller: panel
                                    service: panel.service
                                    indentMargin: 0
                                    targetKey: roomDelegate.singleMac
                                    targetIps: roomDelegate.metrics.reachableIps
                                    targetMacs: roomDelegate.metrics.allMacs
                                    targetReachable: roomDelegate.metrics.anyReachable
                                    targetOn: roomDelegate.metrics.anyOn
                                    targetMode: roomDelegate.metrics.mode
                                    targetDimming: roomDelegate.metrics.dimming
                                    targetTemp: roomDelegate.metrics.temp
                                    targetHue: roomDelegate.metrics.hue
                                    targetSat: roomDelegate.metrics.sat
                                    targetSceneId: roomDelegate.metrics.sceneId
                                    targetPresets: roomDelegate.singleBulb ? roomDelegate.singleBulb.presets : null
                                }
                            }
                        }

                        // Multi-bulb room contents
                        Item {
                            visible: roomDelegate.expanded && roomDelegate.singleBulb === null
                            Layout.fillWidth: true
                            implicitHeight: roomBodyCol.implicitHeight

                            Rectangle {
                                x: panel.roomRailX
                                y: 2
                                width: 2
                                height: Math.max(0, parent.height - 4)
                                radius: 1
                                color: panel.guideRailColor(roomDelegate.metrics.anyOn)
                            }

                            ColumnLayout {
                                id: roomBodyCol
                                anchors.left: parent.left
                                anchors.leftMargin: panel.roomContentIndent
                                anchors.right: parent.right
                                spacing: Kirigami.Units.smallSpacing * 1.5

                            // 1. "All <Room Name>" expandable controls row
                            CursorSurface {
                                id: allRoomSurface
                                Layout.fillWidth: true
                                implicitHeight: allRoomRow.implicitHeight + Kirigami.Units.smallSpacing
                                hasCursor: panel.isNavFocused("all-room:" + roomDelegate.modelData.key)
                                normalColor: panel.expandedControlKey === roomDelegate.modelData.key
                                    ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                                    : "transparent"
                                onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(allRoomSurface)

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var rk = roomDelegate.modelData.key
                                        panel.expandedControlKey = (panel.expandedControlKey === rk ? "" : rk)
                                        if (panel.expandedControlKey !== "" && panel.service) panel.service.hold(1500)
                                    }

                                    RowLayout {
                                        id: allRoomRow
                                        anchors.fill: parent
                                        anchors.leftMargin: panel.subRowPad
                                        anchors.rightMargin: panel.subRowPad
                                        spacing: panel.subRowGap

                                        PlasmaComponents.Label {
                                            Layout.preferredWidth: panel.chevronWidth
                                            horizontalAlignment: Text.AlignHCenter
                                            textFormat: Text.PlainText
                                            text: panel.expandedControlKey === roomDelegate.modelData.key ? "▾" : "▸"
                                            color: Kirigami.Theme.disabledTextColor
                                            font: Kirigami.Theme.smallFont
                                        }

                                        PlasmaComponents.Label {
                                            Layout.fillWidth: true
                                            textFormat: Text.PlainText
                                            text: i18n("All %1 controls", roomDelegate.modelData.name)
                                            color: panel.expandedControlKey === roomDelegate.modelData.key
                                                ? Kirigami.Theme.textColor
                                                : Kirigami.Theme.disabledTextColor
                                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                            font.family: Kirigami.Theme.smallFont.family
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        PlasmaComponents.Label {
                                            textFormat: Text.PlainText
                                            text: i18n("%1 active", roomDelegate.metrics.reachableCount)
                                            color: Kirigami.Theme.disabledTextColor
                                            font: Kirigami.Theme.smallFont
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                visible: panel.expandedControlKey === roomDelegate.modelData.key
                                Layout.fillWidth: true
                                Layout.leftMargin: panel.subRowPad + panel.chevronWidth + panel.subRowGap
                                implicitHeight: allRoomControls.implicitHeight + Kirigami.Units.smallSpacing * 4
                                radius: Kirigami.Units.smallSpacing * 1.5
                                color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.045)
                                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.11)
                                border.width: 1

                                LightControls {
                                    id: allRoomControls
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Kirigami.Units.smallSpacing * 2
                                    controller: panel
                                    service: panel.service
                                    indentMargin: 0
                                    targetKey: roomDelegate.modelData.key
                                    targetIps: roomDelegate.metrics.reachableIps
                                    targetMacs: roomDelegate.metrics.allMacs
                                    targetReachable: roomDelegate.metrics.anyReachable
                                    targetOn: roomDelegate.metrics.anyOn
                                    targetMode: roomDelegate.metrics.mode
                                    targetDimming: roomDelegate.metrics.dimming
                                    targetTemp: roomDelegate.metrics.temp
                                    targetHue: roomDelegate.metrics.hue
                                    targetSat: roomDelegate.metrics.sat
                                    targetSceneId: roomDelegate.metrics.sceneId
                                    targetPresets: roomDelegate.modelData.presets
                                }
                            }

                            // 2. Fixture Groups in Room
                            Repeater {
                                model: roomDelegate.modelData.fixtures

                                delegate: ColumnLayout {
                                    id: fixtureDelegate
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    spacing: Kirigami.Units.smallSpacing * 1.25

                                    readonly property string fxKey: String(modelData.key)
                                    readonly property string fxId: String(modelData.id)
                                    readonly property bool fxExpanded: panel.expandedControlKey === fxKey
                                    readonly property bool hasExpandedSubBulb: Model.fixtureContainsControlKey(modelData.macs, panel.expandedControlKey)
                                    readonly property bool fxOpen: fxExpanded || hasExpandedSubBulb
                                    readonly property bool bulbsListOpen: panel.manageMode || panel.isFixtureBulbsOpen(fxId) || hasExpandedSubBulb
                                    readonly property bool editingFx: panel.editingFixtureId === fxId
                                    readonly property var fxMetrics: Model.groupMetrics(modelData.lights, panel.uiState)

                                    Kirigami.Separator { Layout.fillWidth: true; opacity: 0.4 }

                                    CursorSurface {
                                        id: fxHeaderSurface
                                        Layout.fillWidth: true
                                        implicitHeight: fxHeaderRow.implicitHeight + Kirigami.Units.smallSpacing
                                        hasCursor: panel.isNavFocused("fixture:" + fixtureDelegate.fxId) && !panel.actionFocused
                                        normalColor: fixtureDelegate.fxOpen
                                            ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                                            : "transparent"
                                        onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(fxHeaderSurface)

                                        RowLayout {
                                            id: fxHeaderRow
                                            anchors.fill: parent
                                            anchors.leftMargin: panel.subRowPad
                                            anchors.rightMargin: panel.subRowPad
                                            spacing: panel.subRowGap

                                            MouseArea {
                                                Layout.fillWidth: true
                                                implicitHeight: fxInnerRow.implicitHeight
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    panel.expandedControlKey = fixtureDelegate.fxOpen ? "" : fixtureDelegate.fxKey
                                                    if (panel.expandedControlKey !== "" && panel.service) panel.service.hold(1500)
                                                }

                                                RowLayout {
                                                    id: fxInnerRow
                                                    anchors.fill: parent
                                                    spacing: panel.subRowGap

                                                    PlasmaComponents.Label {
                                                        Layout.alignment: Qt.AlignVCenter
                                                        Layout.preferredWidth: panel.chevronWidth
                                                        horizontalAlignment: Text.AlignHCenter
                                                        textFormat: Text.PlainText
                                                        text: fixtureDelegate.fxOpen ? "▾" : "▸"
                                                        color: Kirigami.Theme.disabledTextColor
                                                        font: Kirigami.Theme.smallFont
                                                    }

                                                    ColorDot {
                                                        Layout.alignment: Qt.AlignVCenter
                                                        dotSize: panel.dotSize
                                                        dotColor: fixtureDelegate.fxMetrics.dotColor
                                                        lit: fixtureDelegate.fxMetrics.anyOn && fixtureDelegate.fxMetrics.anyReachable
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1

                                                        PlasmaComponents.Label {
                                                            Layout.fillWidth: true
                                                            textFormat: Text.PlainText
                                                            text: fixtureDelegate.modelData.name
                                                            color: panel.rowTitleColor(fixtureDelegate.fxMetrics.anyReachable, fixtureDelegate.fxMetrics.anyOn)
                                                            font.bold: true
                                                            elide: Text.ElideRight
                                                        }

                                                        PlasmaComponents.Label {
                                                            Layout.fillWidth: true
                                                            textFormat: Text.PlainText
                                                            text: i18n("%1 · %2 bulbs", Model.groupMetaText(fixtureDelegate.fxMetrics, 0), fixtureDelegate.fxMetrics.total)
                                                            color: (fixtureDelegate.fxMetrics.anyReachable || fixtureDelegate.fxMetrics.total === 0)
                                                                ? Kirigami.Theme.disabledTextColor
                                                                : Kirigami.Theme.negativeTextColor
                                                            font: Kirigami.Theme.smallFont
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }
                                            }

                                            RowLayout {
                                                visible: panel.manageMode
                                                spacing: 1

                                                PlasmaComponents.ToolButton {
                                                    icon.name: "edit-rename"
                                                    display: QQC2.AbstractButton.IconOnly
                                                    implicitWidth: Kirigami.Units.gridUnit * 1.25
                                                    implicitHeight: implicitWidth
                                                    focusPolicy: Qt.NoFocus
                                                    onClicked: panel.editingFixtureId = fixtureDelegate.fxId
                                                    PlasmaComponents.ToolTip.visible: hovered
                                                    PlasmaComponents.ToolTip.text: i18n("Rename group")
                                                    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                }

                                                PlasmaComponents.ToolButton {
                                                    icon.name: "delete"
                                                    display: QQC2.AbstractButton.IconOnly
                                                    implicitWidth: Kirigami.Units.gridUnit * 1.25
                                                    implicitHeight: implicitWidth
                                                    focusPolicy: Qt.NoFocus
                                                    onClicked: if (panel.service) {
                                                        panel.service.deleteFixture(roomDelegate.roomId, fixtureDelegate.fxId, function(parsed, exitCode) {
                                                            panel.reportFailure(parsed, exitCode, i18n("Delete group failed"))
                                                        })
                                                    }
                                                    PlasmaComponents.ToolTip.visible: hovered
                                                    PlasmaComponents.ToolTip.text: i18n("Delete group (moves bulbs to room)")
                                                    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                }
                                            }

                                            PowerSwitch {
                                                visible: !panel.manageMode && fixtureDelegate.fxMetrics.total > 0
                                                Layout.alignment: Qt.AlignVCenter
                                                activeState: fixtureDelegate.fxMetrics.anyOn
                                                pending: fixtureDelegate.fxMetrics.pending
                                                canToggle: fixtureDelegate.fxMetrics.anyReachable
                                                hasCursor: panel.isNavFocused("fixture:" + fixtureDelegate.fxId) && panel.actionFocused
                                                tooltipText: Model.plainText((fixtureDelegate.fxMetrics.anyOn ? i18n("Turn off ") : i18n("Turn on ")) + fixtureDelegate.modelData.name)
                                                onToggledRequest: panel.toggleGroup(fixtureDelegate.fxMetrics.allMacs, fixtureDelegate.fxMetrics.reachableIps, fixtureDelegate.fxMetrics.anyOn)
                                            }
                                        }
                                    }

                                    // Inline brightness slider on collapsed Fixture
                                    CursorSurface {
                                        id: fxInlineBrightSurface
                                        visible: !panel.manageMode && !fixtureDelegate.fxOpen && fixtureDelegate.fxMetrics.anyOn && fixtureDelegate.fxMetrics.anyReachable
                                        Layout.fillWidth: true
                                        Layout.leftMargin: panel.fixtureContentIndent - Kirigami.Units.smallSpacing
                                        Layout.rightMargin: Kirigami.Units.smallSpacing
                                        implicitHeight: fxInlineRow.implicitHeight + Kirigami.Units.smallSpacing
                                        hasCursor: panel.isNavFocused("inline-bright:" + fixtureDelegate.fxKey)
                                        onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(fxInlineBrightSurface)

                                        RowLayout {
                                            id: fxInlineRow
                                            anchors.fill: parent
                                            anchors.leftMargin: Kirigami.Units.smallSpacing
                                            anchors.rightMargin: Kirigami.Units.smallSpacing
                                            spacing: Kirigami.Units.smallSpacing * 1.5

                                            PillSlider {
                                                id: fxInlineSlider
                                                Layout.fillWidth: true
                                                sliderType: "brightness"
                                                minimum: 10
                                                maximum: 100
                                                value: panel.uiGet(fixtureDelegate.fxKey, "dimming", fixtureDelegate.fxMetrics.dimming)

                                                onMoved: function(v) {
                                                    panel.uiSet(fixtureDelegate.fxKey, "dimming", Math.round(v))
                                                    if (panel.service) panel.service.hold(4000)
                                                    fxInlineTimer.restart()
                                                }
                                                onReleased: function(v) {
                                                    panel.uiSet(fixtureDelegate.fxKey, "dimming", Math.round(v))
                                                    fxInlineTimer.stop()
                                                    if (panel.service) {
                                                        panel.service.hold(4000)
                                                        panel.service.batchSetBright(fixtureDelegate.fxMetrics.reachableIps, Math.round(v), function(parsed, exitCode) {
                                                            panel.reportFailure(parsed, exitCode, i18n("Failed to set brightness"))
                                                        }, "slider:" + fixtureDelegate.fxKey + ":bright")
                                                    }
                                                }

                                                Timer {
                                                    id: fxInlineTimer
                                                    interval: 200
                                                    onTriggered: if (panel.service) {
                                                        panel.service.batchSetBright(fixtureDelegate.fxMetrics.reachableIps, Math.round(fxInlineSlider.displayValue), function(parsed, exitCode) {
                                                            panel.reportFailure(parsed, exitCode, i18n("Failed to set brightness"))
                                                        }, "slider:" + fixtureDelegate.fxKey + ":bright")
                                                    }
                                                }
                                            }

                                            PlasmaComponents.Label {
                                                Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                                                textFormat: Text.PlainText
                                                text: Math.round(fxInlineSlider.displayValue) + "%"
                                                color: Kirigami.Theme.disabledTextColor
                                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                                font.family: Kirigami.Theme.smallFont.family
                                                font.bold: true
                                                horizontalAlignment: Text.AlignRight
                                            }
                                        }
                                    }

                                    // Inline rename Fixture
                                    PlasmaComponents.TextField {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: panel.fixtureContentIndent
                                        visible: fixtureDelegate.editingFx
                                        text: fixtureDelegate.modelData.name || ""
                                        placeholderText: i18n("Group name")
                                        onAccepted: commitFxRename()
                                        onVisibleChanged: if (visible) {
                                            text = fixtureDelegate.modelData.name || ""
                                            selectAll()
                                            forceActiveFocus()
                                        }
                                        onActiveFocusChanged: if (!activeFocus && fixtureDelegate.editingFx) commitFxRename()
                                        Keys.onPressed: function(event) {
                                            if (event.key === Qt.Key_Escape) {
                                                panel.editingFixtureId = ""
                                                catcher.forceActiveFocus()
                                                event.accepted = true
                                            }
                                        }
                                        function commitFxRename() {
                                            if (panel.editingFixtureId !== fixtureDelegate.fxId) return
                                            var name = text.trim()
                                            panel.editingFixtureId = ""
                                            catcher.forceActiveFocus()
                                            if (name === "" || name === String(fixtureDelegate.modelData.name || "") || !panel.service) return
                                            panel.service.renameFixture(roomDelegate.roomId, fixtureDelegate.fxId, name, function(parsed, exitCode) {
                                                panel.reportFailure(parsed, exitCode, i18n("Rename group failed"))
                                            })
                                        }
                                    }

                                    // Fixture controls + collapsible individual bulbs
                                    Item {
                                        visible: fixtureDelegate.fxOpen || panel.manageMode
                                        Layout.fillWidth: true
                                        implicitHeight: fxCard.implicitHeight

                                        Rectangle {
                                            x: panel.subRailX
                                            y: 2
                                            width: 2
                                            height: Math.max(0, parent.height - 4)
                                            radius: 1
                                            color: panel.guideRailColor(fixtureDelegate.fxMetrics.anyOn)
                                        }

                                        Rectangle {
                                            id: fxCard
                                            anchors.left: parent.left
                                            anchors.leftMargin: panel.fixtureContentIndent
                                            anchors.right: parent.right
                                            implicitHeight: fxCardCol.implicitHeight + Kirigami.Units.smallSpacing * 4
                                            radius: Kirigami.Units.smallSpacing * 1.5
                                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.045)
                                            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.11)
                                            border.width: 1

                                            ColumnLayout {
                                                id: fxCardCol
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: Kirigami.Units.smallSpacing * 2
                                                spacing: Kirigami.Units.smallSpacing * 1.5

                                        CursorSurface {
                                            id: allFxSurface
                                            visible: !panel.manageMode && fixtureDelegate.hasExpandedSubBulb && fixtureDelegate.fxMetrics.total > 0
                                            Layout.fillWidth: true
                                            implicitHeight: allFxRow.implicitHeight + Kirigami.Units.smallSpacing
                                            hasCursor: panel.isNavFocused("all-fixture:" + fixtureDelegate.fxKey)
                                            onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(allFxSurface)

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    panel.expandedControlKey = fixtureDelegate.fxKey
                                                    if (panel.service) panel.service.hold(1500)
                                                }

                                                RowLayout {
                                                    id: allFxRow
                                                    anchors.fill: parent
                                                    anchors.leftMargin: panel.subRowPad
                                                    anchors.rightMargin: panel.subRowPad
                                                    spacing: panel.subRowGap

                                                    PlasmaComponents.Label {
                                                        Layout.preferredWidth: panel.chevronWidth
                                                        horizontalAlignment: Text.AlignHCenter
                                                        textFormat: Text.PlainText
                                                        text: "▸"
                                                        color: Kirigami.Theme.disabledTextColor
                                                        font: Kirigami.Theme.smallFont
                                                    }

                                                    PlasmaComponents.Label {
                                                        Layout.fillWidth: true
                                                        textFormat: Text.PlainText
                                                        text: i18n("All %1 controls", fixtureDelegate.modelData.name)
                                                        color: Kirigami.Theme.disabledTextColor
                                                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                                        font.family: Kirigami.Theme.smallFont.family
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }

                                        Kirigami.Separator {
                                            visible: !panel.manageMode && fixtureDelegate.hasExpandedSubBulb && fixtureDelegate.fxMetrics.total > 0
                                            Layout.fillWidth: true
                                            opacity: 0.35
                                        }

                                        LightControls {
                                            visible: fixtureDelegate.fxExpanded && fixtureDelegate.fxMetrics.total > 0
                                            Layout.fillWidth: true
                                            controller: panel
                                            service: panel.service
                                            indentMargin: 0
                                            targetKey: fixtureDelegate.fxKey
                                            targetIps: fixtureDelegate.fxMetrics.reachableIps
                                            targetMacs: fixtureDelegate.fxMetrics.allMacs
                                            targetReachable: fixtureDelegate.fxMetrics.anyReachable
                                            targetOn: fixtureDelegate.fxMetrics.anyOn
                                            targetMode: fixtureDelegate.fxMetrics.mode
                                            targetDimming: fixtureDelegate.fxMetrics.dimming
                                            targetTemp: fixtureDelegate.fxMetrics.temp
                                            targetHue: fixtureDelegate.fxMetrics.hue
                                            targetSat: fixtureDelegate.fxMetrics.sat
                                            targetSceneId: fixtureDelegate.fxMetrics.sceneId
                                            targetPresets: fixtureDelegate.modelData.presets
                                        }

                                        CursorSurface {
                                            id: indivToggleSurface
                                            visible: !panel.manageMode && fixtureDelegate.modelData.lights.length > 0
                                            Layout.fillWidth: true
                                            implicitHeight: indivHeader.implicitHeight + Kirigami.Units.smallSpacing
                                            hasCursor: panel.isNavFocused("indiv-toggle:" + fixtureDelegate.fxId)
                                            onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(indivToggleSurface)

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: panel.toggleFixtureBulbsOpen(fixtureDelegate.fxId)

                                                RowLayout {
                                                    id: indivHeader
                                                    anchors.fill: parent
                                                    anchors.leftMargin: panel.subRowPad
                                                    spacing: panel.subRowGap

                                                    PlasmaComponents.Label {
                                                        Layout.preferredWidth: panel.chevronWidth
                                                        horizontalAlignment: Text.AlignHCenter
                                                        textFormat: Text.PlainText
                                                        text: fixtureDelegate.bulbsListOpen ? "▾" : "▸"
                                                        color: Kirigami.Theme.disabledTextColor
                                                        font: Kirigami.Theme.smallFont
                                                    }

                                                    PlasmaComponents.Label {
                                                        Layout.fillWidth: true
                                                        textFormat: Text.PlainText
                                                        text: i18n("Individual bulbs (%1)", fixtureDelegate.modelData.lights.length)
                                                        color: Kirigami.Theme.disabledTextColor
                                                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                                        font.family: Kirigami.Theme.smallFont.family
                                                        font.bold: true
                                                    }
                                                }
                                            }
                                        }

                                        Repeater {
                                            model: fixtureDelegate.bulbsListOpen ? fixtureDelegate.modelData.lights : []

                                            delegate: ColumnLayout {
                                                id: subBulbDelegate
                                                required property var modelData
                                                required property int index
                                                Layout.fillWidth: true
                                                Layout.leftMargin: panel.chevronWidth + panel.subRowGap
                                                spacing: Kirigami.Units.smallSpacing * 1.25

                                                readonly property string bMac: String(modelData.mac)
                                                readonly property string bCtrlKey: "bulb:" + bMac
                                                readonly property bool bExpanded: panel.expandedControlKey === bCtrlKey
                                                readonly property bool bEditing: panel.editingMac === bMac
                                                readonly property bool bMoving: panel.movingMac === bMac
                                                readonly property var bMetrics: Model.groupMetrics([modelData], panel.uiState)

                                                CursorSurface {
                                                    id: subBulbSurface
                                                    Layout.fillWidth: true
                                                    implicitHeight: subBulbRow.implicitHeight + Kirigami.Units.smallSpacing
                                                    hasCursor: panel.isNavFocused("sub-bulb:" + subBulbDelegate.bMac) && !panel.actionFocused
                                                    normalColor: subBulbDelegate.bExpanded
                                                        ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.045)
                                                        : "transparent"
                                                    onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(subBulbSurface)

                                                    RowLayout {
                                                        id: subBulbRow
                                                        anchors.fill: parent
                                                        anchors.leftMargin: panel.subRowPad
                                                        anchors.rightMargin: panel.subRowPad
                                                        spacing: panel.subRowGap

                                                        MouseArea {
                                                            Layout.fillWidth: true
                                                            implicitHeight: subBulbInner.implicitHeight
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                var expanding = !subBulbDelegate.bExpanded
                                                                panel.expandedControlKey = expanding
                                                                    ? subBulbDelegate.bCtrlKey
                                                                    : (panel.manageMode ? "" : fixtureDelegate.fxKey)
                                                                if (panel.service) panel.service.hold(1500)
                                                                if (expanding) panel.scrollItemIntoView(subBulbSurface)
                                                            }

                                                            RowLayout {
                                                                id: subBulbInner
                                                                anchors.fill: parent
                                                                spacing: panel.subRowGap

                                                                PlasmaComponents.Label {
                                                                    Layout.alignment: Qt.AlignVCenter
                                                                    Layout.preferredWidth: panel.chevronWidth
                                                                    horizontalAlignment: Text.AlignHCenter
                                                                    textFormat: Text.PlainText
                                                                    text: subBulbDelegate.bExpanded ? "▾" : "▸"
                                                                    color: Kirigami.Theme.disabledTextColor
                                                                    font: Kirigami.Theme.smallFont
                                                                }

                                                                ColorDot {
                                                                    Layout.alignment: Qt.AlignVCenter
                                                                    dotSize: Kirigami.Units.smallSpacing * 2
                                                                    dotColor: subBulbDelegate.bMetrics.dotColor
                                                                    lit: subBulbDelegate.bMetrics.anyOn && subBulbDelegate.bMetrics.anyReachable
                                                                }

                                                                ColumnLayout {
                                                                    Layout.fillWidth: true
                                                                    spacing: 1

                                                                    RowLayout {
                                                                        Layout.fillWidth: true
                                                                        spacing: Kirigami.Units.smallSpacing * 0.75

                                                                        PlasmaComponents.Label {
                                                                            Layout.maximumWidth: subBulbInner.width
                                                                            textFormat: Text.PlainText
                                                                            text: subBulbDelegate.modelData.name || i18n("WiZ Light")
                                                                            color: panel.rowTitleColor(subBulbDelegate.modelData.reachable, subBulbDelegate.bMetrics.anyOn)
                                                                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                                                            font.family: Kirigami.Theme.smallFont.family
                                                                            font.bold: true
                                                                            elide: Text.ElideRight
                                                                        }

                                                                        PlasmaComponents.ToolButton {
                                                                            visible: (subBulbDelegate.bExpanded || panel.manageMode) && !!subBulbDelegate.modelData.reachable
                                                                            icon.name: "draw-star"
                                                                            display: QQC2.AbstractButton.IconOnly
                                                                            implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                            implicitHeight: implicitWidth
                                                                            focusPolicy: Qt.NoFocus
                                                                            onClicked: if (panel.service) {
                                                                                panel.service.blink(String(subBulbDelegate.modelData.ip), function(parsed, exitCode) {
                                                                                    panel.reportFailure(parsed, exitCode, i18n("Blink failed"))
                                                                                })
                                                                            }
                                                                            PlasmaComponents.ToolTip.visible: hovered
                                                                            PlasmaComponents.ToolTip.text: i18n("Blink bulb to identify (B)")
                                                                            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                                        }

                                                                        PlasmaComponents.ToolButton {
                                                                            visible: (subBulbDelegate.bExpanded || panel.manageMode) && !subBulbDelegate.bEditing
                                                                            icon.name: "edit-rename"
                                                                            display: QQC2.AbstractButton.IconOnly
                                                                            implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                            implicitHeight: implicitWidth
                                                                            focusPolicy: Qt.NoFocus
                                                                            onClicked: panel.editingMac = subBulbDelegate.bMac
                                                                            PlasmaComponents.ToolTip.visible: hovered
                                                                            PlasmaComponents.ToolTip.text: i18n("Rename bulb (N)")
                                                                            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                                        }

                                                                        PlasmaComponents.ToolButton {
                                                                            visible: panel.manageMode
                                                                            icon.name: "transform-move"
                                                                            checkable: true
                                                                            checked: subBulbDelegate.bMoving
                                                                            display: QQC2.AbstractButton.IconOnly
                                                                            implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                            implicitHeight: implicitWidth
                                                                            focusPolicy: Qt.NoFocus
                                                                            onClicked: panel.movingMac = subBulbDelegate.bMoving ? "" : subBulbDelegate.bMac
                                                                            PlasmaComponents.ToolTip.visible: hovered
                                                                            PlasmaComponents.ToolTip.text: i18n("Move bulb to another room or group")
                                                                            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                                        }

                                                                        PlasmaComponents.ToolButton {
                                                                            visible: panel.manageMode
                                                                            icon.name: "delete"
                                                                            display: QQC2.AbstractButton.IconOnly
                                                                            implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                            implicitHeight: implicitWidth
                                                                            focusPolicy: Qt.NoFocus
                                                                            onClicked: if (panel.service) {
                                                                                panel.service.forget(subBulbDelegate.bMac, function(parsed, exitCode) {
                                                                                    panel.reportFailure(parsed, exitCode, i18n("Forget bulb failed"))
                                                                                    panel.service.refresh()
                                                                                })
                                                                            }
                                                                            PlasmaComponents.ToolTip.visible: hovered
                                                                            PlasmaComponents.ToolTip.text: i18n("Forget bulb")
                                                                            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                                        }
                                                                    }

                                                                    PlasmaComponents.Label {
                                                                        Layout.fillWidth: true
                                                                        textFormat: Text.PlainText
                                                                        text: Model.metaText(subBulbDelegate.modelData)
                                                                        color: subBulbDelegate.modelData.reachable
                                                                            ? Kirigami.Theme.disabledTextColor
                                                                            : Kirigami.Theme.negativeTextColor
                                                                        font: Kirigami.Theme.smallFont
                                                                        elide: Text.ElideRight
                                                                    }
                                                                }
                                                            }
                                                        }

                                                        PowerSwitch {
                                                            visible: !panel.manageMode
                                                            Layout.alignment: Qt.AlignVCenter
                                                            activeState: subBulbDelegate.bMetrics.anyOn
                                                            pending: subBulbDelegate.bMetrics.pending
                                                            canToggle: !!subBulbDelegate.modelData.reachable
                                                            hasCursor: panel.isNavFocused("sub-bulb:" + subBulbDelegate.bMac) && panel.actionFocused
                                                            tooltipText: Model.plainText((subBulbDelegate.bMetrics.anyOn ? i18n("Turn off ") : i18n("Turn on ")) + (subBulbDelegate.modelData.name || i18n("light")))
                                                            onToggledRequest: panel.toggleSingleLight(subBulbDelegate.modelData)
                                                        }
                                                    }
                                                }

                                                AssignBulbChips {
                                                    visible: subBulbDelegate.bMoving
                                                    Layout.fillWidth: true
                                                    Layout.leftMargin: panel.subRowPad + panel.chevronWidth + panel.subRowGap + Kirigami.Units.smallSpacing * 2 + panel.subRowGap
                                                    mac: subBulbDelegate.bMac
                                                    currentRoomId: roomDelegate.roomId
                                                    currentFixtureId: fixtureDelegate.fxId
                                                    assignOptions: panel.assignOptions
                                                    service: panel.service
                                                    controller: panel
                                                }

                                                PlasmaComponents.TextField {
                                                    Layout.fillWidth: true
                                                    Layout.leftMargin: panel.subRowPad + panel.chevronWidth + panel.subRowGap + Kirigami.Units.smallSpacing * 2 + panel.subRowGap
                                                    visible: subBulbDelegate.bEditing
                                                    text: subBulbDelegate.modelData.name || ""
                                                    placeholderText: i18n("Bulb name")
                                                    onAccepted: commitSubBulb()
                                                    onVisibleChanged: if (visible) {
                                                        text = subBulbDelegate.modelData.name || ""
                                                        selectAll()
                                                        forceActiveFocus()
                                                    }
                                                    onActiveFocusChanged: if (!activeFocus && subBulbDelegate.bEditing) commitSubBulb()
                                                    Keys.onPressed: function(event) {
                                                        if (event.key === Qt.Key_Escape) {
                                                            text = subBulbDelegate.modelData.name || ""
                                                            panel.editingMac = ""
                                                            catcher.forceActiveFocus()
                                                            event.accepted = true
                                                        }
                                                    }
                                                    function commitSubBulb() {
                                                        if (panel.editingMac !== subBulbDelegate.bMac) return
                                                        var name = text.trim()
                                                        panel.editingMac = ""
                                                        catcher.forceActiveFocus()
                                                        if (name === "" || name === String(subBulbDelegate.modelData.name || "") || !panel.service) return
                                                        panel.service.rename(subBulbDelegate.bMac, name, function(parsed, exitCode) {
                                                            panel.reportFailure(parsed, exitCode, i18n("Rename failed"))
                                                        })
                                                    }
                                                }

                                                Item {
                                                    visible: subBulbDelegate.bExpanded
                                                    Layout.fillWidth: true
                                                    implicitHeight: subBulbCard.implicitHeight

                                                    Rectangle {
                                                        x: panel.subRowPad + Math.floor(panel.chevronWidth / 2) - 1
                                                        y: 2
                                                        width: 2
                                                        height: Math.max(0, parent.height - 4)
                                                        radius: 1
                                                        color: panel.guideRailColor(subBulbDelegate.bMetrics.anyOn)
                                                    }

                                                    Rectangle {
                                                        id: subBulbCard
                                                        anchors.left: parent.left
                                                        anchors.leftMargin: panel.subRowPad + panel.chevronWidth + panel.subRowGap
                                                        anchors.right: parent.right
                                                        implicitHeight: subBulbControls.implicitHeight + Kirigami.Units.smallSpacing * 3
                                                        radius: Kirigami.Units.smallSpacing * 1.25
                                                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.035)
                                                        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                                                        border.width: 1

                                                        LightControls {
                                                            id: subBulbControls
                                                            anchors.left: parent.left
                                                            anchors.right: parent.right
                                                            anchors.top: parent.top
                                                            anchors.margins: Kirigami.Units.smallSpacing * 1.5
                                                            controller: panel
                                                            service: panel.service
                                                            indentMargin: 0
                                                            targetKey: subBulbDelegate.bMac
                                                            targetIps: subBulbDelegate.bMetrics.reachableIps
                                                            targetMacs: subBulbDelegate.bMetrics.allMacs
                                                            targetReachable: subBulbDelegate.bMetrics.anyReachable
                                                            targetOn: subBulbDelegate.bMetrics.anyOn
                                                            targetMode: subBulbDelegate.bMetrics.mode
                                                            targetDimming: subBulbDelegate.bMetrics.dimming
                                                            targetTemp: subBulbDelegate.bMetrics.temp
                                                            targetHue: subBulbDelegate.bMetrics.hue
                                                            targetSat: subBulbDelegate.bMetrics.sat
                                                            targetSceneId: subBulbDelegate.bMetrics.sceneId
                                                            targetPresets: subBulbDelegate.modelData.presets
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                            }
                                        }
                                    }
                                }
                            }

                            // 3. Standalone Bulbs in Room
                            Repeater {
                                model: roomDelegate.modelData.standaloneLights

                                delegate: ColumnLayout {
                                    id: standaloneDelegate
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    spacing: Kirigami.Units.smallSpacing * 1.25

                                    readonly property string sMac: String(modelData.mac)
                                    readonly property string sCtrlKey: "bulb:" + sMac
                                    readonly property bool sExpanded: panel.expandedControlKey === sCtrlKey
                                    readonly property bool sEditing: panel.editingMac === sMac
                                    readonly property bool sMoving: panel.movingMac === sMac
                                    readonly property var sMetrics: Model.groupMetrics([modelData], panel.uiState)

                                    Kirigami.Separator { Layout.fillWidth: true; opacity: 0.4 }

                                    CursorSurface {
                                        id: soloSurface
                                        Layout.fillWidth: true
                                        implicitHeight: soloRow.implicitHeight + Kirigami.Units.smallSpacing
                                        hasCursor: panel.isNavFocused("solo:" + standaloneDelegate.sMac) && !panel.actionFocused
                                        normalColor: standaloneDelegate.sExpanded
                                            ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.04)
                                            : "transparent"
                                        onHasCursorChanged: if (hasCursor) panel.scrollItemIntoView(soloSurface)

                                        RowLayout {
                                            id: soloRow
                                            anchors.fill: parent
                                            anchors.leftMargin: panel.subRowPad
                                            anchors.rightMargin: panel.subRowPad
                                            spacing: panel.subRowGap

                                            MouseArea {
                                                Layout.fillWidth: true
                                                implicitHeight: sInnerRow.implicitHeight
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    panel.expandedControlKey = standaloneDelegate.sExpanded ? "" : standaloneDelegate.sCtrlKey
                                                    if (panel.expandedControlKey !== "" && panel.service) panel.service.hold(1500)
                                                }

                                                RowLayout {
                                                    id: sInnerRow
                                                    anchors.fill: parent
                                                    spacing: panel.subRowGap

                                                    PlasmaComponents.Label {
                                                        Layout.alignment: Qt.AlignVCenter
                                                        Layout.preferredWidth: panel.chevronWidth
                                                        horizontalAlignment: Text.AlignHCenter
                                                        textFormat: Text.PlainText
                                                        text: standaloneDelegate.sExpanded ? "▾" : "▸"
                                                        color: Kirigami.Theme.disabledTextColor
                                                        font: Kirigami.Theme.smallFont
                                                    }

                                                    ColorDot {
                                                        Layout.alignment: Qt.AlignVCenter
                                                        dotSize: panel.dotSize
                                                        dotColor: standaloneDelegate.sMetrics.dotColor
                                                        lit: standaloneDelegate.sMetrics.anyOn && standaloneDelegate.sMetrics.anyReachable
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1

                                                        RowLayout {
                                                            Layout.fillWidth: true
                                                            spacing: Kirigami.Units.smallSpacing * 0.75

                                                            PlasmaComponents.Label {
                                                                Layout.maximumWidth: sInnerRow.width
                                                                textFormat: Text.PlainText
                                                                text: standaloneDelegate.modelData.name || i18n("WiZ Light")
                                                                color: panel.rowTitleColor(standaloneDelegate.modelData.reachable, standaloneDelegate.sMetrics.anyOn)
                                                                font.bold: true
                                                                elide: Text.ElideRight
                                                            }

                                                            PlasmaComponents.ToolButton {
                                                                visible: (standaloneDelegate.sExpanded || panel.manageMode) && !!standaloneDelegate.modelData.reachable
                                                                icon.name: "draw-star"
                                                                display: QQC2.AbstractButton.IconOnly
                                                                implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                implicitHeight: implicitWidth
                                                                focusPolicy: Qt.NoFocus
                                                                onClicked: if (panel.service) {
                                                                    panel.service.blink(String(standaloneDelegate.modelData.ip), function(parsed, exitCode) {
                                                                        panel.reportFailure(parsed, exitCode, i18n("Blink failed"))
                                                                    })
                                                                }
                                                                PlasmaComponents.ToolTip.visible: hovered
                                                                PlasmaComponents.ToolTip.text: i18n("Blink bulb to identify (B)")
                                                                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                            }

                                                            PlasmaComponents.ToolButton {
                                                                visible: (standaloneDelegate.sExpanded || panel.manageMode) && !standaloneDelegate.sEditing
                                                                icon.name: "edit-rename"
                                                                display: QQC2.AbstractButton.IconOnly
                                                                implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                implicitHeight: implicitWidth
                                                                focusPolicy: Qt.NoFocus
                                                                onClicked: panel.editingMac = standaloneDelegate.sMac
                                                                PlasmaComponents.ToolTip.visible: hovered
                                                                PlasmaComponents.ToolTip.text: i18n("Rename bulb (N)")
                                                                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                            }

                                                            PlasmaComponents.ToolButton {
                                                                visible: panel.manageMode || roomDelegate.roomId === "unassigned"
                                                                icon.name: "transform-move"
                                                                checkable: true
                                                                checked: standaloneDelegate.sMoving
                                                                display: QQC2.AbstractButton.IconOnly
                                                                implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                implicitHeight: implicitWidth
                                                                focusPolicy: Qt.NoFocus
                                                                onClicked: panel.movingMac = standaloneDelegate.sMoving ? "" : standaloneDelegate.sMac
                                                                PlasmaComponents.ToolTip.visible: hovered
                                                                PlasmaComponents.ToolTip.text: i18n("Assign bulb to a room or group")
                                                                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                            }

                                                            PlasmaComponents.ToolButton {
                                                                visible: panel.manageMode
                                                                icon.name: "delete"
                                                                display: QQC2.AbstractButton.IconOnly
                                                                implicitWidth: Kirigami.Units.gridUnit * 1.15
                                                                implicitHeight: implicitWidth
                                                                focusPolicy: Qt.NoFocus
                                                                onClicked: if (panel.service) {
                                                                    panel.service.forget(standaloneDelegate.sMac, function(parsed, exitCode) {
                                                                        panel.reportFailure(parsed, exitCode, i18n("Forget bulb failed"))
                                                                        panel.service.refresh()
                                                                    })
                                                                }
                                                                PlasmaComponents.ToolTip.visible: hovered
                                                                PlasmaComponents.ToolTip.text: i18n("Forget bulb")
                                                                PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
                                                            }
                                                        }

                                                        PlasmaComponents.Label {
                                                            Layout.fillWidth: true
                                                            textFormat: Text.PlainText
                                                            text: Model.metaText(standaloneDelegate.modelData)
                                                            color: standaloneDelegate.modelData.reachable
                                                                ? Kirigami.Theme.disabledTextColor
                                                                : Kirigami.Theme.negativeTextColor
                                                            font: Kirigami.Theme.smallFont
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }
                                            }

                                            PowerSwitch {
                                                visible: !panel.manageMode
                                                Layout.alignment: Qt.AlignVCenter
                                                activeState: standaloneDelegate.sMetrics.anyOn
                                                pending: standaloneDelegate.sMetrics.pending
                                                canToggle: !!standaloneDelegate.modelData.reachable
                                                hasCursor: panel.isNavFocused("solo:" + standaloneDelegate.sMac) && panel.actionFocused
                                                tooltipText: Model.plainText((standaloneDelegate.sMetrics.anyOn ? i18n("Turn off ") : i18n("Turn on ")) + (standaloneDelegate.modelData.name || i18n("light")))
                                                onToggledRequest: panel.toggleSingleLight(standaloneDelegate.modelData)
                                            }
                                        }
                                    }

                                    AssignBulbChips {
                                        visible: standaloneDelegate.sMoving
                                        Layout.fillWidth: true
                                        Layout.leftMargin: panel.fixtureContentIndent
                                        mac: standaloneDelegate.sMac
                                        currentRoomId: roomDelegate.roomId
                                        currentFixtureId: ""
                                        assignOptions: panel.assignOptions
                                        service: panel.service
                                        controller: panel
                                    }

                                    PlasmaComponents.TextField {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: panel.fixtureContentIndent
                                        visible: standaloneDelegate.sEditing
                                        text: standaloneDelegate.modelData.name || ""
                                        placeholderText: i18n("Bulb name")
                                        onAccepted: commitSolo()
                                        onVisibleChanged: if (visible) {
                                            text = standaloneDelegate.modelData.name || ""
                                            selectAll()
                                            forceActiveFocus()
                                        }
                                        onActiveFocusChanged: if (!activeFocus && standaloneDelegate.sEditing) commitSolo()
                                        Keys.onPressed: function(event) {
                                            if (event.key === Qt.Key_Escape) {
                                                text = standaloneDelegate.modelData.name || ""
                                                panel.editingMac = ""
                                                catcher.forceActiveFocus()
                                                event.accepted = true
                                            }
                                        }
                                        function commitSolo() {
                                            if (panel.editingMac !== standaloneDelegate.sMac) return
                                            var name = text.trim()
                                            panel.editingMac = ""
                                            catcher.forceActiveFocus()
                                            if (name === "" || name === String(standaloneDelegate.modelData.name || "") || !panel.service) return
                                            panel.service.rename(standaloneDelegate.sMac, name, function(parsed, exitCode) {
                                                panel.reportFailure(parsed, exitCode, i18n("Rename failed"))
                                            })
                                        }
                                    }

                                    Item {
                                        visible: standaloneDelegate.sExpanded
                                        Layout.fillWidth: true
                                        implicitHeight: soloCard.implicitHeight

                                        Rectangle {
                                            x: panel.subRailX
                                            y: 2
                                            width: 2
                                            height: Math.max(0, parent.height - 4)
                                            radius: 1
                                            color: panel.guideRailColor(standaloneDelegate.sMetrics.anyOn)
                                        }

                                        Rectangle {
                                            id: soloCard
                                            anchors.left: parent.left
                                            anchors.leftMargin: panel.fixtureContentIndent
                                            anchors.right: parent.right
                                            implicitHeight: soloControls.implicitHeight + Kirigami.Units.smallSpacing * 4
                                            radius: Kirigami.Units.smallSpacing * 1.5
                                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.045)
                                            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.11)
                                            border.width: 1

                                            LightControls {
                                                id: soloControls
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: Kirigami.Units.smallSpacing * 2
                                                controller: panel
                                                service: panel.service
                                                indentMargin: 0
                                                targetKey: standaloneDelegate.sMac
                                                targetIps: standaloneDelegate.sMetrics.reachableIps
                                                targetMacs: standaloneDelegate.sMetrics.allMacs
                                                targetReachable: standaloneDelegate.sMetrics.anyReachable
                                                targetOn: standaloneDelegate.sMetrics.anyOn
                                                targetMode: standaloneDelegate.sMetrics.mode
                                                targetDimming: standaloneDelegate.sMetrics.dimming
                                                targetTemp: standaloneDelegate.sMetrics.temp
                                                targetHue: standaloneDelegate.sMetrics.hue
                                                targetSat: standaloneDelegate.sMetrics.sat
                                                targetSceneId: standaloneDelegate.sMetrics.sceneId
                                                targetPresets: standaloneDelegate.modelData.presets
                                            }
                                        }
                                    }
                                }
                            }
                            }
                        }

                        Kirigami.Separator {
                            Layout.fillWidth: true
                            Layout.topMargin: Kirigami.Units.smallSpacing
                            visible: roomDelegate.index < panel.roomTree.length - 1
                        }
                    }
                }
            }
        }
    }
}
