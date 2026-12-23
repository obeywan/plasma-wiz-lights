import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import "../code/Model.js" as Model

PlasmoidItem {
    id: root

    property bool pinned: false
    property var uiState: ({})

    readonly property var counts: Model.countOn(wizService.lights, root.uiState)

    signal allTurnedOff()

    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 22
    activationTogglesExpanded: true
    hideOnWindowDeactivate: !root.pinned

    toolTipMainText: i18n("WiZ Lights")
    toolTipSubText: {
        if (wizService.scanning) return i18n("Scanning network for bulbs…")
        if (!wizService.hasLiveStatus && wizService.busy) return i18n("Loading lights…")
        if (root.counts.total === 0) return i18n("No bulbs saved yet")
        if (root.counts.on === 0) return i18n("All lights off (%1 bulbs)", root.counts.total)
        return i18n("%1 of %2 lights on", root.counts.on, root.counts.total)
    }

    Plasmoid.title: i18n("WiZ Lights")
    Plasmoid.icon: "hint"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.counts.on > 0 ? i18n("Turn All Lights Off") : i18n("Turn All Lights On")
            icon.name: root.counts.on > 0 ? "system-shutdown" : "hint"
            enabled: root.counts.total > 0 && !wizService.busy
            onTriggered: root.toggleAll(root.counts.on === 0)
        },
        PlasmaCore.Action {
            text: i18n("Scan Network for Bulbs")
            icon.name: "view-refresh"
            enabled: !wizService.scanning
            onTriggered: wizService.scan()
        }
    ]

    compactRepresentation: CompactRepresentation {
        mainRoot: root
        service: wizService
    }

    fullRepresentation: FullRepresentation {
        mainRoot: root
        service: wizService
    }

    Service {
        id: wizService
        pollIntervalSec: Plasmoid.configuration.pollIntervalSec
        scanTimeoutSec: Plasmoid.configuration.scanTimeoutSec
    }

    Connections {
        target: wizService
        function onLightsChanged() {
            var next = Object.assign({}, root.uiState)
            var changed = false
            for (var i = 0; i < wizService.lights.length; i++) {
                var l = wizService.lights[i]
                if (!l) continue
                var k = String(l.mac)
                if (next[k] && (next[k].power !== undefined || next[k].pending !== undefined)) {
                    var entry = Object.assign({}, next[k])
                    delete entry.power
                    delete entry.pending
                    next[k] = entry
                    changed = true
                }
            }
            if (changed) root.uiState = next
        }
    }

    function uiGet(key, propName, fallback) {
        var entry = uiState[String(key)]
        var value = entry ? entry[propName] : undefined
        return value === undefined || value === null ? fallback : value
    }

    function uiSet(key, propName, value) {
        var entry = Object.assign({}, uiState[String(key)] || {})
        entry[propName] = value
        var next = Object.assign({}, uiState)
        next[String(key)] = entry
        uiState = next
    }

    function uiClearKey(key, propName) {
        var entry = Object.assign({}, uiState[String(key)] || {})
        delete entry[propName]
        var next = Object.assign({}, uiState)
        next[String(key)] = entry
        uiState = next
    }

    function uiSetMany(keys, propName, value) {
        var list = Model.toList(keys)
        if (list.length === 0) return
        var next = Object.assign({}, uiState)
        for (var i = 0; i < list.length; i++) {
            var k = String(list[i])
            var entry = Object.assign({}, next[k] || {})
            entry[propName] = value
            next[k] = entry
        }
        uiState = next
    }

    function uiClearMany(keys, propName) {
        var list = Model.toList(keys)
        if (list.length === 0) return
        var next = Object.assign({}, uiState)
        for (var i = 0; i < list.length; i++) {
            var k = String(list[i])
            if (next[k]) {
                var entry = Object.assign({}, next[k])
                delete entry[propName]
                next[k] = entry
            }
        }
        uiState = next
    }

    function toggleAll(turnOn) {
        if (wizService.busy || wizService.lights.length === 0) return
        if (!turnOn) {
            root.allTurnedOff()
        }
        var reachableMacs = []
        for (var i = 0; i < wizService.lights.length; i++) {
            var l = wizService.lights[i]
            if (l && l.reachable) reachableMacs.push(String(l.mac))
        }
        root.uiSetMany(reachableMacs, "power", turnOn)
        root.uiSetMany(reachableMacs, "pending", true)
        wizService.setAllPower(turnOn, function() {
            root.uiClearMany(reachableMacs, "pending")
            wizService.refresh()
        })
    }
}
