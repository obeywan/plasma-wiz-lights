import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const modelPath = path.resolve(__dirname, "..", "package", "contents", "code", "Model.js");
const rawSource = fs.readFileSync(modelPath, "utf8").replace(/^\s*\.pragma\s+library\s*\n/, "");

const sandbox = { module: { exports: {} }, exports: {} };
vm.runInNewContext(rawSource, sandbox, { filename: modelPath });
const Model = sandbox.module.exports;
const plain = (v) => JSON.parse(JSON.stringify(v));

test("parse returns presets and handles errors cleanly", () => {
  const ok = Model.parse(JSON.stringify({
    ok: true,
    lights: [{ mac: "a1", ip: "192.168.1.2" }],
    rooms: [{ id: "desk", name: "Desk" }],
    groupPresets: { "room:desk": [] },
    modes: [{ id: "m1", name: "Night" }],
    presets: [{ mode: "temp", temp: 2700, color: "#FFA757" }],
    discovered: []
  }));
  assert.equal(ok.ok, true);
  assert.equal(ok.lights.length, 1);
  assert.equal(ok.presets.length, 1);
  assert.equal(ok.presets[0].temp, 2700);

  const fail = Model.parse(JSON.stringify({ ok: false, error: "boom" }));
  assert.equal(fail.ok, false);
  assert.equal(fail.error, "boom");

  const bad = Model.parse("{not json");
  assert.equal(bad.ok, false);
});

test("shellQuote escapes spaces, single quotes, metacharacters, JSON, and NUL bytes", () => {
  assert.equal(Model.shellQuote("simple"), "'simple'");
  assert.equal(Model.shellQuote("Living Room"), "'Living Room'");
  assert.equal(Model.shellQuote("it's lit"), "'it'\\''s lit'");
  assert.equal(Model.shellQuote("$(whoami) `id` \"$HOME\""), "'$(whoami) `id` \"$HOME\"'");
  assert.equal(Model.shellQuote('{"mode":"temp","temp":2700}'), "'{\"mode\":\"temp\",\"temp\":2700}'");
  assert.equal(Model.shellQuote("a\0b"), "'ab'");
});

test("color conversion helpers and mutedColor", () => {
  const rgb = Model.hsvToRgb(120, 1, 1);
  assert.deepEqual(plain(rgb), { r: 0, g: 255, b: 0 });
  assert.equal(Model.rgbToHex(0, 255, 0), "#00FF00");
  assert.deepEqual(plain(Model.hexToRgb("#0f0")), { r: 0, g: 255, b: 0 });
  const hsv = Model.rgbToHsv(0, 255, 0);
  assert.equal(Math.round(hsv.h), 120);
  assert.equal(Math.round(hsv.s), 1);

  assert.equal(Model.hueToHex(0), "#FF0000");
  assert.match(Model.kelvinToHex(2700), /^#[0-9A-F]{6}$/);
  assert.match(Model.kelvinToHex(6500), /^#[0-9A-F]{6}$/);

  const muted = Model.hexToRgb(Model.mutedColor("#FF0000"));
  assert.ok(muted.r >= muted.g && muted.g === muted.b);
  assert.ok(muted.r - muted.g < 40, "muted color should be heavily desaturated");
  assert.equal(Model.mutedColor("invalid"), "#8C8C8C");
});

test("buildRoomTree handles rooms, fixtures, single-bulb collapse, Manage mode, and Unassigned", () => {
  const lights = [
    { mac: "m1", ip: "10.0.0.1", name: "Ceiling 1", reachable: true, state: true, dimming: 80, temp: 3000 },
    { mac: "m2", ip: "10.0.0.2", name: "Ceiling 2", reachable: true, state: false, dimming: 60, temp: 2700 },
    { mac: "m3", ip: "10.0.0.3", name: "Solo Lamp", reachable: false, state: false },
    { mac: "m4", ip: "10.0.0.4", name: "Stray", reachable: true, state: true, rgb: [0, 128, 255], mode: "color" }
  ];
  const rooms = [
    { id: "living", name: "Living Room", fixtures: [{ id: "ceiling", name: "Ceiling", macs: ["m1", "m2"] }], macs: [] },
    { id: "desk", name: "Desk", fixtures: [], macs: ["m3"] },
    { id: "empty", name: "Empty Room", fixtures: [{ id: "efx", name: "Empty Fx", macs: [] }], macs: [] }
  ];

  const tree = Model.buildRoomTree(lights, rooms, { "room:living": [{ mode: "temp", temp: 2700 }] }, false);
  assert.equal(tree.length, 3);
  assert.equal(tree[0].id, "living");
  assert.equal(tree[0].isSingleBulb, false);
  assert.equal(tree[0].fixtures[0].lights.length, 2);
  assert.equal(tree[1].id, "desk");
  assert.equal(tree[1].isSingleBulb, true);
  assert.equal(tree[2].id, "unassigned");
  assert.equal(tree[2].isSingleBulb, true);

  const manageTree = Model.buildRoomTree(lights, rooms, {}, true);
  assert.equal(manageTree.length, 4);
  assert.equal(manageTree[2].id, "empty");
  assert.equal(manageTree[2].fixtures.length, 1);
  assert.equal(manageTree[1].isSingleBulb, false);
});

test("countOn, groupMetrics, groupMetaText, metaText, activeOrReachableIps, assignTargets", () => {
  const lights = [
    { mac: "m1", ip: "10.0.0.1", reachable: true, state: true, dimming: 75, temp: 4000, moduleName: "ESP", rssi: -50 },
    { mac: "m2", ip: "10.0.0.2", reachable: true, state: false, dimming: 40, temp: 2700 },
    { mac: "m3", ip: "10.0.0.3", reachable: false, state: false }
  ];
  assert.deepEqual(plain(Model.countOn(lights, {})), { on: 1, total: 3 });
  assert.deepEqual(plain(Model.countOn(lights, { m2: { power: true } })), { on: 2, total: 3 });

  const metrics = Model.groupMetrics(lights, { m1: { pending: true } });
  assert.equal(metrics.total, 3);
  assert.equal(metrics.reachableCount, 2);
  assert.equal(metrics.offlineCount, 1);
  assert.equal(metrics.onCount, 1);
  assert.equal(metrics.pending, true);
  assert.deepEqual(plain(metrics.reachableIps), ["10.0.0.1", "10.0.0.2"]);
  assert.equal(Model.groupMetaText(metrics, 1), "1/3 on · 1 group · 1 offline");
  assert.equal(Model.groupMetaText(Model.groupMetrics([{ mac: "x", reachable: false }], {}), 0), "Offline");

  assert.equal(Model.metaText(lights[0]), "ESP · 10.0.0.1 · -50 dBm");
  assert.equal(Model.metaText(lights[2]), "offline · 10.0.0.3");
  assert.equal(Model.metaText({ loading: true, ip: "10.0.0.9" }), "Checking… · 10.0.0.9");

  assert.deepEqual(plain(Model.activeOrReachableIps(lights, {})), ["10.0.0.1"]);
  assert.deepEqual(plain(Model.activeOrReachableIps(lights, { m1: { power: false } })), ["10.0.0.1", "10.0.0.2"]);

  const targets = Model.assignTargets([{ id: "r1", name: "Room 1", fixtures: [{ id: "f1", name: "Lamp" }] }]);
  assert.deepEqual(plain(targets), [
    { label: "Room 1", roomId: "r1", fixtureId: "" },
    { label: "Room 1 › Lamp", roomId: "r1", fixtureId: "f1" },
    { label: "Unassigned", roomId: "unassigned", fixtureId: "" }
  ]);
});

test("fixtureContainsControlKey matches sub-bulb control keys", () => {
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], "bulb:m1"), true);
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], "bulb:m3"), false);
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], "fixture:ceiling"), false);
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], "room:living"), false);
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], "bulb:"), false);
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], ""), false);
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], null), false);
  assert.equal(Model.fixtureContainsControlKey(["m1", "m2"], undefined), false);
  assert.equal(Model.fixtureContainsControlKey([], "bulb:m1"), false);
  assert.equal(Model.fixtureContainsControlKey(null, "bulb:m1"), false);
});
