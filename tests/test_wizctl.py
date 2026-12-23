import importlib.util
import io
import json
import os
import socket
import tempfile
import threading
import unittest
from contextlib import redirect_stdout
from unittest import mock

WIZCTL_PATH = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "package", "contents", "code", "wizctl.py")
)


def load_wizctl():
    spec = importlib.util.spec_from_file_location("wizctl_test_mod", WIZCTL_PATH)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class MockWizBulb:
    def __init__(self, mac, module_name="ESP25_SHRGB_01", state=False, dimming=80, temp=2700, rgb=None, scene_id=0):
        self.mac = mac
        self.module_name = module_name
        self.state = state
        self.dimming = dimming
        self.temp = temp
        self.rgb = rgb
        self.scene_id = scene_id
        self.rssi = -45
        self.history = []
        self._stop = threading.Event()
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("127.0.0.1", 0))
        self.sock.settimeout(0.1)
        self.port = self.sock.getsockname()[1]
        self._thread = threading.Thread(target=self._serve, daemon=True)

    def start(self):
        self._thread.start()
        return self

    def close(self):
        self._stop.set()
        self._thread.join(timeout=1.0)
        self.sock.close()

    def _serve(self):
        while not self._stop.is_set():
            try:
                data, addr = self.sock.recvfrom(4096)
            except socket.timeout:
                continue
            except OSError:
                break
            req = json.loads(data.decode("utf-8"))
            method = req.get("method")
            params = req.get("params") or {}
            self.history.append((method, params))
            if method == "getSystemConfig":
                resp = {"result": {"mac": self.mac, "moduleName": self.module_name}}
            elif method == "getPilot":
                result = {"state": self.state, "dimming": self.dimming, "rssi": self.rssi}
                if self.scene_id:
                    result["sceneId"] = self.scene_id
                elif self.rgb is not None:
                    result["r"], result["g"], result["b"] = self.rgb
                else:
                    result["temp"] = self.temp
                resp = {"result": result}
            elif method == "setPilot":
                if "state" in params:
                    self.state = bool(params["state"])
                if "dimming" in params:
                    self.dimming = int(params["dimming"])
                if "sceneId" in params:
                    self.scene_id = int(params["sceneId"])
                    self.rgb = None
                elif "r" in params and "g" in params and "b" in params:
                    self.rgb = [int(params["r"]), int(params["g"]), int(params["b"])]
                    self.scene_id = 0
                elif "temp" in params:
                    self.temp = int(params["temp"])
                    self.rgb = None
                    self.scene_id = 0
                resp = {"result": {"success": True}}
            else:
                resp = {"error": {"code": -32601, "message": "Method not found"}}
            self.sock.sendto(json.dumps(resp).encode("utf-8"), addr)


class TestWizCtl(unittest.TestCase):
    def setUp(self):
        self.tmpdir = tempfile.TemporaryDirectory()
        self.state_dir = os.path.join(self.tmpdir.name, "wiz-lights")
        self.env_patch = mock.patch.dict(os.environ, {"XDG_STATE_HOME": self.tmpdir.name})
        self.env_patch.start()
        self.wiz = load_wizctl()
        self.bulb1 = MockWizBulb("aa:bb:cc:dd:ee:01", state=True, dimming=70, temp=3000).start()
        self.bulb2 = MockWizBulb("aa:bb:cc:dd:ee:02", state=False, dimming=50, rgb=[255, 100, 0]).start()
        self.orig_udp_call = self.wiz.udp_call

    def tearDown(self):
        self.bulb1.close()
        self.bulb2.close()
        self.env_patch.stop()
        self.tmpdir.cleanup()

    def run_cmd(self, *args, ip_ports=None):
        ports = ip_ports or {}
        real_udp_call = self.orig_udp_call

        def routed_udp(ip, payload, timeout=1.0):
            port = ports.get(ip)
            if port is None:
                raise OSError("unreachable")
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            sock.settimeout(timeout)
            try:
                sock.sendto(json.dumps(payload).encode(), ("127.0.0.1", port))
                data, _ = sock.recvfrom(4096)
                return json.loads(data.decode())
            finally:
                sock.close()

        buf = io.StringIO()
        with mock.patch.object(self.wiz, "udp_call", side_effect=routed_udp), redirect_stdout(buf):
            code = self.wiz.main(["wizctl.py", *args])
        out = json.loads(buf.getvalue().strip())
        return code, out

    def _seed_two_bulbs(self):
        ports = {"10.0.0.1": self.bulb1.port, "10.0.0.2": self.bulb2.port}
        code, res = self.run_cmd("add-bulb", "10.0.0.1", "Desk", "Lamp", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertTrue(res["ok"])
        code, res = self.run_cmd("add-bulb", "10.0.0.2", "Floor", "Lamp", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertTrue(res["ok"])
        return ports

    def test_cached_and_status(self):
        code, res = self.run_cmd("cached")
        self.assertEqual(code, 0)
        self.assertTrue(res["cached"])
        self.assertEqual(res["lights"], [])

        ports = self._seed_two_bulbs()
        code, res = self.run_cmd("cached", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(len(res["lights"]), 2)
        self.assertTrue(all(l["loading"] for l in res["lights"]))

        code, res = self.run_cmd("status", ip_ports=ports)
        self.assertEqual(code, 0)
        by_mac = {l["mac"]: l for l in res["lights"]}
        self.assertTrue(by_mac["aabbccddee01"]["reachable"])
        self.assertTrue(by_mac["aabbccddee01"]["state"])
        self.assertEqual(by_mac["aabbccddee01"]["temp"], 3000)
        self.assertEqual(by_mac["aabbccddee02"]["rgb"], [255, 100, 0])
        self.assertFalse(by_mac["aabbccddee02"]["state"])

    def test_rename_returns_mac_and_name_and_forget_cleans_groups(self):
        ports = self._seed_two_bulbs()
        code, room_res = self.run_cmd("add-room", "Living Room", ip_ports=ports)
        rid = room_res["roomId"]
        self.run_cmd("assign-bulb", "aa:bb:cc:dd:ee:01", rid, ip_ports=ports)

        code, ren_res = self.run_cmd("rename", "AA:BB:CC:DD:EE:01", "Reading", "Light", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(ren_res, {"ok": True, "mac": "aabbccddee01", "name": "Reading Light"})

        code, status_res = self.run_cmd("status", ip_ports=ports)
        self.assertEqual(status_res["lights"][0]["name"], "Reading Light")

        code, fg_res = self.run_cmd("forget", "aabbccddee01", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(fg_res["rooms"][0]["macs"], [])

    def test_power_controls_and_batch_commands(self):
        ports = self._seed_two_bulbs()

        code, res = self.run_cmd("set", "10.0.0.1", "off", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertFalse(self.bulb1.state)

        code, res = self.run_cmd("set-all", "on", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertTrue(self.bulb1.state and self.bulb2.state)

        code, res = self.run_cmd("batch-set", "off", "10.0.0.1", "10.0.0.2", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(res["succeeded"], 2)
        self.assertFalse(self.bulb1.state or self.bulb2.state)

        code, res = self.run_cmd("batch-bright", "55", "10.0.0.1", "10.0.0.2", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.dimming, 55)
        self.assertEqual(self.bulb2.dimming, 55)

        code, res = self.run_cmd("batch-temp", "4240", "10.0.0.1", "10.0.0.2", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.temp, 4200)
        self.assertEqual(self.bulb2.temp, 4200)

        code, res = self.run_cmd("batch-color", "#0af", "10.0.0.1", "10.0.0.2", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.rgb, [0, 170, 255])
        self.assertEqual(self.bulb2.rgb, [0, 170, 255])

        code, res = self.run_cmd("batch-scene", "10", "10.0.0.1", "10.0.0.2", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.scene_id, 10)
        self.assertEqual(self.bulb2.scene_id, 10)

        code, res = self.run_cmd("bright", "10.0.0.1", "5", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.dimming, 10)

        code, res = self.run_cmd("temp", "10.0.0.1", "9000", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.temp, 6500)

        code, res = self.run_cmd("rgb", "10.0.0.1", "10", "20", "30", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.rgb, [10, 20, 30])

        code, res = self.run_cmd("color", "10.0.0.1", "#112233", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(res["hex"], "#112233")
        self.assertEqual(self.bulb1.rgb, [17, 34, 51])

        code, res = self.run_cmd("scene", "10.0.0.1", "29", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(self.bulb1.scene_id, 29)

    def test_blink_restores_prior_state(self):
        ports = self._seed_two_bulbs()
        self.bulb1.state = True
        self.bulb1.dimming = 42
        self.bulb1.rgb = [12, 34, 56]
        self.bulb1.scene_id = 0

        with mock.patch.object(self.wiz.time, "sleep"):
            code, res = self.run_cmd("blink", "10.0.0.1", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertTrue(res["ok"])
        self.assertTrue(self.bulb1.state)
        self.assertEqual(self.bulb1.dimming, 42)
        self.assertEqual(self.bulb1.rgb, [12, 34, 56])

        self.bulb2.state = False
        with mock.patch.object(self.wiz.time, "sleep"):
            code, res = self.run_cmd("blink", "10.0.0.2", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertFalse(self.bulb2.state)

    def test_rooms_fixtures_and_assignment(self):
        ports = self._seed_two_bulbs()
        code, r1 = self.run_cmd("add-room", "Office", ip_ports=ports)
        code, r2 = self.run_cmd("add-room", "Bedroom", ip_ports=ports)
        self.assertEqual([r["id"] for r in r2["rooms"]], ["office", "bedroom"])

        code, mv = self.run_cmd("move-room", "bedroom", "up", ip_ports=ports)
        self.assertEqual([r["id"] for r in mv["rooms"]], ["bedroom", "office"])

        code, rn = self.run_cmd("rename-room", "office", "Studio", ip_ports=ports)
        self.assertEqual(next(r for r in rn["rooms"] if r["id"] == "office")["name"], "Studio")

        code, fx = self.run_cmd("add-fixture", "office", "Ceiling", ip_ports=ports)
        fid = fx["fixtureId"]
        code, fxr = self.run_cmd("rename-fixture", "office", fid, "Overhead", ip_ports=ports)
        self.assertEqual(fxr["rooms"][1]["fixtures"][0]["name"], "Overhead")

        code, asg = self.run_cmd("assign-bulb", "aabbccddee01", "office", fid, ip_ports=ports)
        self.assertEqual(asg["rooms"][1]["fixtures"][0]["macs"], ["aabbccddee01"])

        code, dfx = self.run_cmd("delete-fixture", "office", fid, ip_ports=ports)
        self.assertEqual(dfx["rooms"][1]["fixtures"], [])
        self.assertEqual(dfx["rooms"][1]["macs"], ["aabbccddee01"])

        code, drm = self.run_cmd("delete-room", "office", ip_ports=ports)
        self.assertEqual([r["id"] for r in drm["rooms"]], ["bedroom"])

    def test_presets_and_modes(self):
        ports = self._seed_two_bulbs()
        preset = json.dumps({"mode": "color", "name": "#FF00AA", "color": "#FF00AA", "hex": "#FF00AA", "r": 255, "g": 0, "b": 170})
        code, sp = self.run_cmd("save-preset", "room:office", preset, ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(sp["presets"][0]["hex"], "#FF00AA")

        code, dp = self.run_cmd("delete-preset", "room:office", "0", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertFalse(any(p.get("hex") == "#FF00AA" for p in dp["presets"]))

        code, qm = self.run_cmd("apply-quick-mode", "work", "10.0.0.1", ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual((self.bulb1.state, self.bulb1.temp, self.bulb1.dimming), (True, 4500, 100))

        code, sm = self.run_cmd("save-mode", "Focus Time", ip_ports=ports)
        self.assertEqual(code, 0)
        mid = sm["modes"][0]["id"]

        self.bulb1.state = False
        self.bulb1.dimming = 15
        self.bulb2.state = True
        code, am = self.run_cmd("apply-mode", mid, ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertTrue(self.bulb1.state)
        self.assertEqual(self.bulb1.dimming, 100)
        self.assertFalse(self.bulb2.state)

        code, dm = self.run_cmd("delete-mode", mid, ip_ports=ports)
        self.assertEqual(code, 0)
        self.assertEqual(dm["modes"], [])

    def test_error_handling(self):
        code, res = self.run_cmd("unknown-cmd")
        self.assertEqual(code, 1)
        self.assertFalse(res["ok"])

        code, res = self.run_cmd("add-bulb", "not-an-ip")
        self.assertEqual(code, 1)
        self.assertIn("IPv4", res["error"])

        code, res = self.run_cmd("batch-color", "zzzzzz", "10.0.0.1")
        self.assertEqual(code, 1)
        self.assertIn("hex", res["error"])

        code, res = self.run_cmd("scene", "10.0.0.1", "999")
        self.assertEqual(code, 1)
        self.assertIn("sceneId", res["error"])

        code, res = self.run_cmd("blink", "10.0.0.99", ip_ports={})
        self.assertEqual(code, 1)
        self.assertIn("offline", res["error"])


if __name__ == "__main__":
    unittest.main()
