import QtQuick
import org.kde.plasma.plasma5support as Plasma5Support
import "../code/Model.js" as Model

Item {
    id: root

    property int pollIntervalSec: 15
    property int scanTimeoutSec: 8

    property var lights: []
    property var rooms: []
    property var groupPresets: ({})
    property var modes: []
    property bool busy: false
    property bool scanning: false
    property bool hasLiveStatus: false
    property string lastError: ""
    property date lastUpdated: new Date(0)

    readonly property string scriptPath: decodeURIComponent(
        String(Qt.resolvedUrl("../code/wizctl.py")).replace(/^file:\/\//, "").replace(/\?.*$/, ""))
    readonly property int pollSec: clampInt(pollIntervalSec, 15, 5, 600)
    readonly property int scanSec: clampInt(scanTimeoutSec, 8, 4, 30)

    property var queue: []
    property var currentJob: null
    property string currentSource: ""
    property int jobSeq: 0
    property real holdUntil: 0

    Component.onCompleted: {
        run(["cached"], null)
        refresh()
    }

    function clampInt(value, fallback, minimum, maximum) {
        var parsed = parseInt(String(value), 10)
        if (!isFinite(parsed)) parsed = fallback
        return Math.max(minimum, Math.min(maximum, parsed))
    }

    function hold(milliseconds) {
        holdUntil = Date.now() + milliseconds
    }

    function run(args, onDone, coalesceKey) {
        if (coalesceKey) {
            for (var i = queue.length - 1; i >= 0; i--) {
                if (queue[i].coalesceKey === coalesceKey) {
                    queue[i] = { args: args, onDone: onDone, coalesceKey: coalesceKey }
                    pump()
                    return
                }
            }
        }
        queue.push({ args: args, onDone: onDone, coalesceKey: coalesceKey || "" })
        pump()
    }

    function refresh() {
        if (queue.length > 1) return
        run(["status"], null)
    }

    function scan() {
        if (scanning) return
        scanning = true
        run(["discover"], function() {
            scanGuard.stop()
            root.scanning = false
        })
        scanGuard.restart()
    }

    function setPower(ip, turnOn, onDone) {
        run(["set", ip, turnOn ? "on" : "off"], onDone)
    }

    function setAllPower(turnOn, onDone) {
        run(["set-all", turnOn ? "on" : "off"], onDone)
    }

    function setScene(ip, sceneId, onDone) {
        hold(2000)
        run(["scene", ip, String(sceneId)], onDone)
    }

    function setBright(ip, percent, onDone, coalesceKey) {
        hold(2000)
        var lvl = Math.max(10, Math.min(100, Math.round(percent)))
        run(["bright", ip, String(lvl)], onDone, coalesceKey)
    }

    function setTemp(ip, kelvin, onDone, coalesceKey) {
        hold(2000)
        run(["temp", ip, String(Math.round(kelvin))], onDone, coalesceKey)
    }

    function setHex(ip, hex, onDone, coalesceKey) {
        hold(2000)
        run(["color", ip, String(hex)], onDone, coalesceKey)
    }

    function toIpStrings(ips) {
        var list = Model.toList(ips)
        var out = []
        for (var i = 0; i < list.length; i++) {
            var s = String(list[i] || "").trim()
            if (s !== "") out.push(s)
        }
        return out
    }

    function batchSetPower(ips, turnOn, onDone) {
        var list = toIpStrings(ips)
        if (list.length === 0) return
        if (list.length === 1) {
            setPower(list[0], turnOn, onDone)
            return
        }
        run(["batch-set", turnOn ? "on" : "off"].concat(list), onDone)
    }

    function batchSetBright(ips, percent, onDone, coalesceKey) {
        var list = toIpStrings(ips)
        if (list.length === 0) return
        var lvl = Math.max(10, Math.min(100, Math.round(percent)))
        if (list.length === 1) {
            setBright(list[0], lvl, onDone, coalesceKey)
            return
        }
        hold(2000)
        run(["batch-bright", String(lvl)].concat(list), onDone, coalesceKey)
    }

    function batchSetTemp(ips, kelvin, onDone, coalesceKey) {
        var list = toIpStrings(ips)
        if (list.length === 0) return
        var k = Math.round(kelvin)
        if (list.length === 1) {
            setTemp(list[0], k, onDone, coalesceKey)
            return
        }
        hold(2000)
        run(["batch-temp", String(k)].concat(list), onDone, coalesceKey)
    }

    function batchSetHex(ips, hex, onDone, coalesceKey) {
        var list = toIpStrings(ips)
        if (list.length === 0) return
        if (list.length === 1) {
            setHex(list[0], String(hex), onDone, coalesceKey)
            return
        }
        hold(2000)
        run(["batch-color", String(hex)].concat(list), onDone, coalesceKey)
    }

    function batchSetScene(ips, sceneId, onDone) {
        var list = toIpStrings(ips)
        if (list.length === 0) return
        if (list.length === 1) {
            setScene(list[0], sceneId, onDone)
            return
        }
        hold(2000)
        run(["batch-scene", String(sceneId)].concat(list), onDone)
    }

    function rename(mac, name, onDone) {
        run(["rename", mac, name], onDone)
    }

    function forget(mac, onDone) {
        run(["forget", mac], onDone)
    }

    function addBulb(ip, name, onDone) {
        var args = ["add-bulb", String(ip)]
        if (name && String(name).trim() !== "") args.push(String(name).trim())
        run(args, onDone)
    }

    function blink(ip, onDone) {
        hold(3000)
        run(["blink", String(ip)], onDone)
    }

    function addRoom(name, onDone) {
        run(["add-room", String(name)], onDone)
    }

    function renameRoom(roomId, name, onDone) {
        run(["rename-room", String(roomId), String(name)], onDone)
    }

    function deleteRoom(roomId, onDone) {
        run(["delete-room", String(roomId)], onDone)
    }

    function moveRoom(roomId, direction, onDone) {
        run(["move-room", String(roomId), String(direction)], onDone)
    }

    function addFixture(roomId, name, onDone) {
        run(["add-fixture", String(roomId), String(name)], onDone)
    }

    function renameFixture(roomId, fixtureId, name, onDone) {
        run(["rename-fixture", String(roomId), String(fixtureId), String(name)], onDone)
    }

    function deleteFixture(roomId, fixtureId, onDone) {
        run(["delete-fixture", String(roomId), String(fixtureId)], onDone)
    }

    function assignBulb(mac, roomId, fixtureId, onDone) {
        var args = ["assign-bulb", String(mac), String(roomId)]
        if (fixtureId && String(fixtureId).trim() !== "") args.push(String(fixtureId))
        run(args, onDone)
    }

    function applyQuickMode(modeKey, ips, onDone) {
        hold(2500)
        var list = toIpStrings(ips)
        run(["apply-quick-mode", String(modeKey)].concat(list), onDone)
    }

    function saveMode(name, onDone) {
        run(["save-mode", String(name)], onDone)
    }

    function applyMode(modeId, onDone) {
        hold(2500)
        run(["apply-mode", String(modeId)], onDone)
    }

    function deleteMode(modeId, onDone) {
        run(["delete-mode", String(modeId)], onDone)
    }

    function savePreset(key, presetObj, onDone) {
        run(["save-preset", String(key), JSON.stringify(presetObj)], onDone)
    }

    function deletePreset(key, index, onDone) {
        run(["delete-preset", String(key), String(index)], onDone)
    }

    function pump() {
        if (busy || queue.length === 0) return
        var job = queue.shift()
        currentJob = job
        busy = true
        jobSeq += 1

        var parts = ["python3", Model.shellQuote(scriptPath)]
        var args = Model.toList(job.args)
        for (var i = 0; i < args.length; i++) {
            parts.push(Model.shellQuote(args[i]))
        }
        var cmd = parts.join(" ") + " #wiz" + jobSeq
        currentSource = cmd
        jobWatchdog.restart()
        execSource.connectSource(cmd)
    }

    function finishJob(rawOut, rawErr, exitCode) {
        jobWatchdog.stop()
        if (!busy && !currentJob) return

        var job = root.currentJob
        root.currentJob = null
        root.currentSource = ""
        root.busy = false

        var parsed = Model.parse(rawOut)
        if (parsed.ok) {
            if (Array.isArray(parsed.lights)) {
                root.lights = parsed.lights
                if (!(parsed.raw && parsed.raw.cached === true)) {
                    root.hasLiveStatus = true
                    root.lastUpdated = new Date()
                }
            }
            if (Array.isArray(parsed.rooms)) {
                root.rooms = parsed.rooms
            }
            if (parsed.groupPresets && typeof parsed.groupPresets === "object") {
                root.groupPresets = parsed.groupPresets
            }
            if (Array.isArray(parsed.modes)) {
                root.modes = parsed.modes
            }
            if (job && job.args && job.args[0] === "rename" && parsed.raw && parsed.raw.mac && parsed.raw.name) {
                var targetMac = String(parsed.raw.mac)
                var newName = String(parsed.raw.name)
                var updated = []
                var changed = false
                for (var li = 0; li < root.lights.length; li++) {
                    var entry = root.lights[li]
                    if (entry && String(entry.mac) === targetMac) {
                        var copy = Object.assign({}, entry)
                        copy.name = newName
                        updated.push(copy)
                        changed = true
                    } else {
                        updated.push(entry)
                    }
                }
                if (changed) root.lights = updated
            }
            if (!root.scanning || (parsed.lights && parsed.lights.length > 0)) {
                root.lastError = ""
            }
        } else {
            var detail = String(rawErr || "").replace(/\s+/g, " ").trim()
            var errMsg = detail ? detail.slice(0, 160) : (parsed && parsed.error ? String(parsed.error) : "")
            if (errMsg && errMsg !== "undefined") {
                root.lastError = errMsg
                console.warn("wiz-lights:", errMsg)
            }
        }

        if (job && job.onDone) job.onDone(parsed, exitCode)
        Qt.callLater(root.pump)
    }

    Timer {
        interval: root.pollSec * 1000
        repeat: true
        running: true
        triggeredOnStart: false
        onTriggered: {
            if (!root.scanning && root.queue.length === 0 && Date.now() >= root.holdUntil) {
                root.refresh()
            }
        }
    }

    Timer {
        id: scanGuard
        interval: root.scanSec * 1000
        onTriggered: root.scanning = false
    }

    Timer {
        id: jobWatchdog
        interval: 20000
        onTriggered: {
            if (root.busy) {
                if (root.currentSource !== "") {
                    execSource.disconnectSource(root.currentSource)
                }
                root.finishJob("", "Command timed out", 124)
            }
        }
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            if (sourceName !== root.currentSource) return

            var stdout = (data && data["stdout"] !== undefined && data["stdout"] !== null) ? String(data["stdout"]) : ""
            var stderr = (data && data["stderr"] !== undefined && data["stderr"] !== null) ? String(data["stderr"]) : ""
            var exitCode = (data && data["exit code"] !== undefined && data["exit code"] !== null) ? Number(data["exit code"]) : 0
            root.finishJob(stdout, stderr, exitCode)
        }
    }
}
