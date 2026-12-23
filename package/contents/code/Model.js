.pragma library

function parse(text) {
  try {
    var parsed = JSON.parse(String(text || ""))
    if (!parsed || typeof parsed !== "object") {
      return { ok: false, error: "Could not parse wizctl output" }
    }
    if (parsed.ok !== true) {
      return { ok: false, error: parsed.error ? String(parsed.error) : "Operation failed" }
    }
    return {
      ok: true,
      lights: Array.isArray(parsed.lights) ? parsed.lights : null,
      rooms: Array.isArray(parsed.rooms) ? parsed.rooms : null,
      groupPresets: (parsed.groupPresets && typeof parsed.groupPresets === "object") ? parsed.groupPresets : null,
      modes: Array.isArray(parsed.modes) ? parsed.modes : null,
      presets: Array.isArray(parsed.presets) ? parsed.presets : null,
      discovered: Array.isArray(parsed.discovered) ? parsed.discovered : null,
      raw: parsed
    }
  } catch (error) {
    return { ok: false, error: "Could not parse wizctl output" }
  }
}

function shellQuote(arg) {
  var s = String(arg === undefined || arg === null ? "" : arg).replace(/\0/g, "")
  return "'" + s.replace(/'/g, "'\\''") + "'"
}

function plainText(text) {
  return String(text || "").replace(/[<>]/g, "")
}

function toList(value) {
  if (!value || typeof value === "string") return []
  if (Array.isArray(value)) return value
  var len = Number(value.length)
  if (!isFinite(len) || len <= 0) return []
  var out = []
  for (var i = 0; i < len; i++) {
    out.push(value[i])
  }
  return out
}

function countOn(lights, uiState) {
  var list = toList(lights)
  var total = list.length
  var on = 0
  for (var i = 0; i < total; i++) {
    var l = list[i]
    if (l && l.reachable) {
      var mac = String(l.mac || "")
      var override = (uiState && uiState[mac] && uiState[mac].power !== undefined) ? uiState[mac].power : l.state
      if (override) on++
    }
  }
  return { on: on, total: total }
}

function rssiText(dbm) {
  if (dbm === null || dbm === undefined || dbm === "") return ""
  var value = Number(dbm)
  if (!isFinite(value) || value === 0) return ""
  return Math.round(value) + " dBm"
}

function metaText(light) {
  if (!light) return ""
  if (light.loading) return "Checking… · " + String(light.ip || "")
  if (!light.reachable) return "offline · " + String(light.ip || "")
  var parts = []
  if (light.moduleName) parts.push(String(light.moduleName))
  if (light.ip) parts.push(String(light.ip))
  var rssi = rssiText(light.rssi)
  if (rssi !== "") parts.push(rssi)
  return parts.join(" · ")
}

function hsvToRgb(h, s, v) {
  var hue = ((Number(h) || 0) % 360 + 360) % 360
  var sat = Math.max(0, Math.min(1, Number(s) || 0))
  var val = Math.max(0, Math.min(1, Number(v) || 0))
  var c = val * sat
  var x = c * (1 - Math.abs((hue / 60) % 2 - 1))
  var m = val - c
  var rp = 0, gp = 0, bp = 0
  if (hue < 60) { rp = c; gp = x } else if (hue < 120) { rp = x; gp = c }
  else if (hue < 180) { gp = c; bp = x } else if (hue < 240) { gp = x; bp = c }
  else if (hue < 300) { rp = x; bp = c } else { rp = c; bp = x }
  return {
    r: Math.round((rp + m) * 255),
    g: Math.round((gp + m) * 255),
    b: Math.round((bp + m) * 255)
  }
}

function rgbToHsv(r, g, b) {
  var rn = (Number(r) || 0) / 255
  var gn = (Number(g) || 0) / 255
  var bn = (Number(b) || 0) / 255
  var max = Math.max(rn, gn, bn)
  var min = Math.min(rn, gn, bn)
  var d = max - min
  var h = 0
  if (d > 0) {
    if (max === rn) h = 60 * (((gn - bn) / d) % 6)
    else if (max === gn) h = 60 * ((bn - rn) / d + 2)
    else h = 60 * ((rn - gn) / d + 4)
  }
  if (h < 0) h += 360
  return { h: h, s: max === 0 ? 0 : d / max, v: max }
}

function rgbToHex(r, g, b) {
  function byte(v) {
    var n = Math.max(0, Math.min(255, Math.round(Number(v) || 0)))
    var hex = n.toString(16)
    return hex.length < 2 ? "0" + hex : hex
  }
  return ("#" + byte(r) + byte(g) + byte(b)).toUpperCase()
}

function hueToHex(h) {
  var rgb = hsvToRgb(h, 1, 1)
  return rgbToHex(rgb.r, rgb.g, rgb.b).toUpperCase()
}

function kelvinToHex(k) {
  var temp = (Number(k) || 2700) / 100
  var r, g, b
  if (temp <= 66) r = 255
  else {
    r = temp - 60
    r = 329.698727446 * Math.pow(r, -0.1332047592)
    r = Math.max(0, Math.min(255, r))
  }
  if (temp <= 66) {
    g = temp
    g = 99.4708025861 * Math.log(g) - 161.1195681661
    g = Math.max(0, Math.min(255, g))
  } else {
    g = temp - 60
    g = 288.1221695283 * Math.pow(g, -0.0755148492)
    g = Math.max(0, Math.min(255, g))
  }
  if (temp >= 66) b = 255
  else if (temp <= 19) b = 0
  else {
    b = temp - 10
    b = 138.5177312231 * Math.log(b) - 305.0447927307
    b = Math.max(0, Math.min(255, b))
  }
  return rgbToHex(r, g, b).toUpperCase()
}

function hexToRgb(hex) {
  if (!hex || typeof hex !== "string") return null
  var clean = hex.replace(/^#/, "")
  if (clean.length === 3) {
    clean = clean.split("").map(function(c) { return c + c }).join("")
  }
  if (clean.length !== 6) return null
  var num = parseInt(clean, 16)
  if (isNaN(num)) return null
  return {
    r: (num >> 16) & 255,
    g: (num >> 8) & 255,
    b: num & 255
  }
}

function mutedColor(hex) {
  var rgb = hexToRgb(String(hex || ""))
  if (!rgb) return "#8C8C8C"
  var lum = 0.299 * rgb.r + 0.587 * rgb.g + 0.114 * rgb.b
  var gray = Math.max(70, Math.min(190, Math.round(lum * 0.92)))
  var r = Math.round(rgb.r * 0.12 + gray * 0.88)
  var g = Math.round(rgb.g * 0.12 + gray * 0.88)
  var b = Math.round(rgb.b * 0.12 + gray * 0.88)
  return rgbToHex(r, g, b)
}

function buildRoomTree(lights, roomsConfig, groupPresets, includeEmpty) {
  var list = toList(lights)
  var rooms = toList(roomsConfig)
  var gp = (groupPresets && typeof groupPresets === "object") ? groupPresets : {}

  var byMac = {}
  for (var i = 0; i < list.length; i++) {
    var l = list[i]
    if (l && l.mac) byMac[String(l.mac)] = l
  }

  var assigned = {}
  var result = []

  for (var r = 0; r < rooms.length; r++) {
    var room = rooms[r]
    if (!room || !room.id) continue
    var rId = String(room.id)
    var rKey = "room:" + rId
    var allLights = []
    var allMacs = []
    var fixturesOut = []

    var rawFixtures = toList(room.fixtures)
    for (var f = 0; f < rawFixtures.length; f++) {
      var fx = rawFixtures[f]
      if (!fx || !fx.id) continue
      var fxId = String(fx.id)
      var fxKey = "fixture:" + fxId
      var fxLights = []
      var fxMacs = []
      var rawFxMacs = toList(fx.macs)
      for (var fm = 0; fm < rawFxMacs.length; fm++) {
        var mac = String(rawFxMacs[fm])
        var bulb = byMac[mac]
        if (bulb) {
          fxLights.push(bulb)
          fxMacs.push(mac)
          allLights.push(bulb)
          allMacs.push(mac)
          assigned[mac] = true
        }
      }
      if (fxLights.length > 0 || includeEmpty) {
        var fxPresets = toList(gp[fxKey])
        fixturesOut.push({
          id: fxId,
          key: fxKey,
          roomId: rId,
          name: String(fx.name || fxId),
          lights: fxLights,
          macs: fxMacs,
          presets: fxPresets.length > 0 ? fxPresets : null
        })
      }
    }

    var standaloneOut = []
    var rawRoomMacs = toList(room.macs)
    for (var rm = 0; rm < rawRoomMacs.length; rm++) {
      var rmac = String(rawRoomMacs[rm])
      var sbulb = byMac[rmac]
      if (sbulb) {
        standaloneOut.push(sbulb)
        allLights.push(sbulb)
        allMacs.push(rmac)
        assigned[rmac] = true
      }
    }

    if (allLights.length > 0 || includeEmpty) {
      var rPresets = toList(gp[rKey])
      result.push({
        id: rId,
        key: rKey,
        name: String(room.name || rId),
        allLights: allLights,
        allMacs: allMacs,
        fixtures: fixturesOut,
        standaloneLights: standaloneOut,
        presets: rPresets.length > 0 ? rPresets : null,
        isSingleBulb: (!includeEmpty && fixturesOut.length === 0 && standaloneOut.length === 1)
      })
    }
  }

  var unassignedLights = []
  var unassignedMacs = []
  for (var u = 0; u < list.length; u++) {
    var ul = list[u]
    if (ul && ul.mac && !assigned[String(ul.mac)]) {
      unassignedLights.push(ul)
      unassignedMacs.push(String(ul.mac))
    }
  }
  if (unassignedLights.length > 0) {
    var uPresets = toList(gp["room:unassigned"])
    result.push({
      id: "unassigned",
      key: "room:unassigned",
      name: "Unassigned",
      allLights: unassignedLights,
      allMacs: unassignedMacs,
      fixtures: [],
      standaloneLights: unassignedLights,
      presets: uPresets.length > 0 ? uPresets : null,
      isSingleBulb: (!includeEmpty && unassignedLights.length === 1)
    })
  }

  return result
}

function groupMetrics(lights, uiState) {
  var list = toList(lights)
  var total = list.length
  var reachableCount = 0
  var loadingCount = 0
  var onCount = 0
  var pendingCount = 0
  var reachableIps = []
  var allMacs = []
  var sample = null
  var firstReachable = null

  for (var i = 0; i < total; i++) {
    var l = list[i]
    if (!l) continue
    if (l.loading) loadingCount++
    var mac = String(l.mac || "")
    if (mac) allMacs.push(mac)
    var ui = (uiState && mac && uiState[mac]) ? uiState[mac] : null
    if (ui && ui.pending) pendingCount++
    if (l.reachable) {
      reachableCount++
      if (l.ip) reachableIps.push(String(l.ip))
      if (!firstReachable) firstReachable = l
      var isOn = (ui && ui.power !== undefined) ? !!ui.power : !!l.state
      if (isOn) {
        onCount++
        if (!sample) sample = l
      }
    }
  }

  var ref = sample || firstReachable
  var dimming = 100
  var temp = 2700
  var hue = 35
  var sat = 100
  var mode = "temp"
  var sceneId = 0
  var dotColor = "#FFA757"

  if (ref) {
    var d = Number(ref.dimming)
    if (isFinite(d) && d > 0) dimming = Math.max(10, Math.min(100, d))
    var t = Number(ref.temp)
    if (isFinite(t) && t >= 2200) temp = Math.max(2200, Math.min(6500, t))
    var rgbList = toList(ref.rgb)
    if (rgbList.length >= 3) {
      var hsv = rgbToHsv(rgbList[0], rgbList[1], rgbList[2])
      hue = Math.round(hsv.h)
      sat = Math.round(hsv.s * 100)
      dotColor = rgbToHex(rgbList[0], rgbList[1], rgbList[2])
    } else {
      dotColor = kelvinToHex(temp)
    }
    if (String(ref.mode || "") === "color") mode = "color"
    else if (ref.temp) mode = "temp"
    if (ref.sceneId) sceneId = Number(ref.sceneId) || 0
  }

  return {
    total: total,
    reachableCount: reachableCount,
    loadingCount: loadingCount,
    offlineCount: Math.max(0, total - reachableCount),
    onCount: onCount,
    anyOn: onCount > 0,
    anyReachable: reachableCount > 0,
    pending: pendingCount > 0,
    reachableIps: reachableIps,
    allMacs: allMacs,
    dimming: dimming,
    temp: temp,
    hue: hue,
    sat: sat,
    mode: mode,
    sceneId: sceneId,
    dotColor: dotColor
  }
}

function groupMetaText(metrics, fixtureCount) {
  if (!metrics || metrics.total === 0) return "No bulbs"
  if (metrics.loadingCount > 0 && metrics.reachableCount === 0) {
    return "Checking…"
  }
  if (metrics.reachableCount === 0) {
    return metrics.total === 1 ? "Offline" : ("All " + metrics.total + " offline")
  }
  var parts = []
  if (metrics.onCount === 0) {
    parts.push("All off")
  } else if (metrics.onCount === metrics.reachableCount && metrics.offlineCount === 0) {
    parts.push(metrics.total === 1 ? "On" : ("All on (" + metrics.total + ")"))
  } else {
    parts.push(metrics.onCount + "/" + metrics.total + " on")
  }
  if (fixtureCount && fixtureCount > 0) {
    parts.push(fixtureCount + (fixtureCount === 1 ? " group" : " groups"))
  }
  if (metrics.offlineCount > 0) {
    parts.push(metrics.offlineCount + " offline")
  }
  return parts.join(" · ")
}

function activeOrReachableIps(lights, uiState) {
  var list = toList(lights)
  var onIps = []
  var reachIps = []
  for (var i = 0; i < list.length; i++) {
    var l = list[i]
    if (!l || !l.reachable || !l.ip) continue
    var ip = String(l.ip)
    reachIps.push(ip)
    var mac = String(l.mac || "")
    var ui = (uiState && mac && uiState[mac]) ? uiState[mac] : null
    var isOn = (ui && ui.power !== undefined) ? !!ui.power : !!l.state
    if (isOn) onIps.push(ip)
  }
  return onIps.length > 0 ? onIps : reachIps
}

function assignTargets(roomsConfig) {
  var rooms = toList(roomsConfig)
  var out = []
  for (var r = 0; r < rooms.length; r++) {
    var room = rooms[r]
    if (!room || !room.id) continue
    var rId = String(room.id)
    var rName = String(room.name || rId)
    out.push({ label: rName, roomId: rId, fixtureId: "" })
    var fixtures = toList(room.fixtures)
    for (var f = 0; f < fixtures.length; f++) {
      var fx = fixtures[f]
      if (!fx || !fx.id) continue
      out.push({
        label: rName + " › " + String(fx.name || fx.id),
        roomId: rId,
        fixtureId: String(fx.id)
      })
    }
  }
  out.push({ label: "Unassigned", roomId: "unassigned", fixtureId: "" })
  return out
}

function fixtureContainsControlKey(macs, controlKey) {
  if (!controlKey || typeof controlKey !== "string" || controlKey.indexOf("bulb:") !== 0) {
    return false
  }
  var targetMac = controlKey.slice(5)
  if (!targetMac) return false
  var list = toList(macs)
  for (var i = 0; i < list.length; i++) {
    if (String(list[i]) === targetMac) return true
  }
  return false
}

var exportsObject = {
  parse: parse,
  shellQuote: shellQuote,
  plainText: plainText,
  toList: toList,
  countOn: countOn,
  rssiText: rssiText,
  metaText: metaText,
  hsvToRgb: hsvToRgb,
  rgbToHsv: rgbToHsv,
  rgbToHex: rgbToHex,
  hexToRgb: hexToRgb,
  mutedColor: mutedColor,
  hueToHex: hueToHex,
  kelvinToHex: kelvinToHex,
  buildRoomTree: buildRoomTree,
  groupMetrics: groupMetrics,
  groupMetaText: groupMetaText,
  activeOrReachableIps: activeOrReachableIps,
  assignTargets: assignTargets,
  fixtureContainsControlKey: fixtureContainsControlKey
}

if (typeof module !== "undefined" && module.exports) module.exports = exportsObject
