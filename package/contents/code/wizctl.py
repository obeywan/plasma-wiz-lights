#!/usr/bin/env python3
import concurrent.futures as futures
import json
import os
import re
import socket
import sys
import tempfile
import time

PORT = 38899
STATE_DIR = os.path.join(
    os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")),
    "wiz-lights",
)
STATE_FILE = os.path.join(STATE_DIR, "lights.json")
PRESETS_FILE = os.path.join(STATE_DIR, "presets.json")
GROUPS_FILE = os.path.join(STATE_DIR, "groups.json")
MODES_FILE = os.path.join(STATE_DIR, "modes.json")

MAX_LIGHTS = 64
MAX_ROOMS = 32
MAX_FIXTURES_PER_ROOM = 32
MAX_MODES = 16
MAX_STATE_BYTES = 1 << 20
MAX_FIELD_LEN = 128
MAX_PRESET_MACS = 128
MAX_PRESETS_PER_BULB = 12


def normalize_mac(mac):
    if not isinstance(mac, str):
        return ""
    return mac.strip().lower().replace(":", "")[:MAX_FIELD_LEN]


def slugify_id(name, existing_ids):
    base = re.sub(r"[^a-z0-9]+", "_", str(name or "").strip().lower()).strip("_")
    if not base:
        base = "group"
    base = base[:48]
    candidate = base
    suffix = 2
    existing = set(existing_ids)
    while candidate in existing:
        candidate = f"{base}_{suffix}"
        suffix += 1
    return candidate


def atomic_write_json(path, payload, prefix):
    os.makedirs(STATE_DIR, mode=0o700, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=prefix, suffix=".tmp", dir=STATE_DIR)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(payload, fh, indent=2)
            fh.write("\n")
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def udp_call(ip, payload, timeout=1.0):
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.settimeout(timeout)
    try:
        sock.sendto(json.dumps(payload).encode(), (ip, PORT))
        data, _ = sock.recvfrom(4096)
        return json.loads(data.decode())
    finally:
        sock.close()


def pilot(ip, retries=1):
    for _ in range(retries + 1):
        try:
            resp = udp_call(ip, {"method": "getPilot", "params": {}}, timeout=0.6)
            return resp.get("result")
        except (OSError, ValueError):
            continue
    return None


def clean_entry(entry):
    if not isinstance(entry, dict):
        return None
    mac = normalize_mac(entry.get("mac"))
    ip = entry.get("ip")
    if not mac or not isinstance(ip, str) or not ip.strip():
        return None
    ip = ip.strip()[:MAX_FIELD_LEN]
    name = entry.get("name")
    name = name[:MAX_FIELD_LEN] if isinstance(name, str) else ""
    module = entry.get("moduleName")
    module = module[:MAX_FIELD_LEN] if isinstance(module, str) else ""
    return {"mac": mac, "ip": ip, "name": name, "moduleName": module}


def read_bounded_json(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    except OSError:
        return None
    try:
        with os.fdopen(fd, "rb") as fh:
            raw = fh.read(MAX_STATE_BYTES + 1)
    except OSError:
        return None
    if len(raw) > MAX_STATE_BYTES:
        return None
    try:
        return json.loads(raw.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        return None


def load_state():
    data = read_bounded_json(STATE_FILE)
    if not isinstance(data, dict) or not isinstance(data.get("lights"), list):
        return []
    entries = []
    for entry in data["lights"][:MAX_LIGHTS]:
        cleaned = clean_entry(entry)
        if cleaned:
            entries.append(cleaned)
    return entries


def save_state(lights):
    bounded = [clean_entry(entry) for entry in lights[:MAX_LIGHTS]]
    bounded = [entry for entry in bounded if entry]
    atomic_write_json(STATE_FILE, {"lights": bounded}, "lights.")


def load_groups():
    data = read_bounded_json(GROUPS_FILE)
    if not isinstance(data, dict) or not isinstance(data.get("rooms"), list):
        return []
    rooms = []
    for room in data["rooms"][:MAX_ROOMS]:
        if not isinstance(room, dict):
            continue
        room_id = room.get("id")
        room_name = room.get("name")
        if not isinstance(room_id, str) or not room_id.strip():
            continue
        if not isinstance(room_name, str) or not room_name.strip():
            room_name = room_id
        fixtures = []
        raw_fixtures = room.get("fixtures")
        if isinstance(raw_fixtures, list):
            for fx in raw_fixtures[:MAX_FIXTURES_PER_ROOM]:
                if not isinstance(fx, dict):
                    continue
                fx_id = fx.get("id")
                fx_name = fx.get("name")
                if not isinstance(fx_id, str) or not fx_id.strip():
                    continue
                if not isinstance(fx_name, str) or not fx_name.strip():
                    fx_name = fx_id
                fx_macs = []
                if isinstance(fx.get("macs"), list):
                    for m in fx["macs"][:MAX_LIGHTS]:
                        nm = normalize_mac(m)
                        if nm and nm not in fx_macs:
                            fx_macs.append(nm)
                fixtures.append({
                    "id": fx_id.strip()[:MAX_FIELD_LEN],
                    "name": fx_name.strip()[:MAX_FIELD_LEN],
                    "macs": fx_macs,
                })
        room_macs = []
        if isinstance(room.get("macs"), list):
            for m in room["macs"][:MAX_LIGHTS]:
                nm = normalize_mac(m)
                if nm and nm not in room_macs:
                    room_macs.append(nm)
        rooms.append({
            "id": room_id.strip()[:MAX_FIELD_LEN],
            "name": room_name.strip()[:MAX_FIELD_LEN],
            "fixtures": fixtures,
            "macs": room_macs,
        })
    return rooms


def save_groups(rooms):
    cleaned_rooms = []
    for room in rooms[:MAX_ROOMS]:
        if not isinstance(room, dict) or not room.get("id"):
            continue
        fixtures = []
        for fx in room.get("fixtures", [])[:MAX_FIXTURES_PER_ROOM]:
            if not isinstance(fx, dict) or not fx.get("id"):
                continue
            fixtures.append({
                "id": str(fx["id"]).strip()[:MAX_FIELD_LEN],
                "name": str(fx.get("name") or fx["id"]).strip()[:MAX_FIELD_LEN],
                "macs": [normalize_mac(m) for m in fx.get("macs", [])[:MAX_LIGHTS] if normalize_mac(m)],
            })
        cleaned_rooms.append({
            "id": str(room["id"]).strip()[:MAX_FIELD_LEN],
            "name": str(room.get("name") or room["id"]).strip()[:MAX_FIELD_LEN],
            "fixtures": fixtures,
            "macs": [normalize_mac(m) for m in room.get("macs", [])[:MAX_LIGHTS] if normalize_mac(m)],
        })
    atomic_write_json(GROUPS_FILE, {"rooms": cleaned_rooms}, "groups.")


def load_modes():
    data = read_bounded_json(MODES_FILE)
    if not isinstance(data, dict) or not isinstance(data.get("modes"), list):
        return []
    modes = []
    for mode in data["modes"][:MAX_MODES]:
        if not isinstance(mode, dict):
            continue
        mid = mode.get("id")
        mname = mode.get("name")
        bulbs = mode.get("bulbs")
        if not isinstance(mid, str) or not mid.strip() or not isinstance(mname, str) or not mname.strip():
            continue
        if not isinstance(bulbs, list):
            continue
        clean_bulbs = []
        for b in bulbs[:MAX_LIGHTS]:
            if not isinstance(b, dict):
                continue
            mac = normalize_mac(b.get("mac"))
            if not mac:
                continue
            item = {"mac": mac, "state": bool(b.get("state"))}
            if isinstance(b.get("dimming"), (int, float)):
                item["dimming"] = max(10, min(100, int(b["dimming"])))
            if isinstance(b.get("temp"), (int, float)):
                item["temp"] = max(2200, min(6500, int(b["temp"])))
            if isinstance(b.get("sceneId"), int) and b["sceneId"] > 0:
                item["sceneId"] = b["sceneId"]
            rgb = b.get("rgb")
            if isinstance(rgb, list) and len(rgb) == 3:
                try:
                    item["rgb"] = [max(0, min(255, int(v))) for v in rgb]
                except (ValueError, TypeError):
                    pass
            clean_bulbs.append(item)
        modes.append({
            "id": mid.strip()[:MAX_FIELD_LEN],
            "name": mname.strip()[:MAX_FIELD_LEN],
            "bulbs": clean_bulbs,
        })
    return modes


def save_modes(modes):
    atomic_write_json(MODES_FILE, {"modes": modes[:MAX_MODES]}, "modes.")


DEFAULT_PRESETS = [
    {
        "name": "Warm White",
        "color": "#FFA757",
        "mode": "temp",
        "temp": 2700,
        "hex": "#FFA757",
    },
    {
        "name": "Daylight",
        "color": "#FFE4CE",
        "mode": "temp",
        "temp": 5000,
        "hex": "#FFE4CE",
    },
    {
        "name": "Cool White",
        "color": "#BCD4FF",
        "mode": "temp",
        "temp": 6500,
        "hex": "#BCD4FF",
    },
    {
        "name": "Night Light",
        "color": "#FF9227",
        "mode": "temp",
        "temp": 2200,
        "hex": "#FF9227",
    },
]


def clean_preset(preset):
    if not isinstance(preset, dict):
        return None
    mode = preset.get("mode")
    if mode not in ("temp", "color", "scene"):
        if "temp" in preset:
            mode = "temp"
        elif "r" in preset or "hex" in preset or "color" in preset:
            mode = "color"
        elif "sceneId" in preset:
            mode = "scene"
        else:
            return None

    cleaned = {"mode": mode}
    name = preset.get("name")
    if isinstance(name, str):
        cleaned["name"] = name[:MAX_FIELD_LEN]

    color = preset.get("color")
    if isinstance(color, str) and len(color) <= 32:
        cleaned["color"] = color
    hex_val = preset.get("hex")
    if isinstance(hex_val, str) and len(hex_val) <= 32:
        cleaned["hex"] = hex_val
    if "color" not in cleaned and "hex" in cleaned:
        cleaned["color"] = cleaned["hex"]
    elif "hex" not in cleaned and "color" in cleaned:
        cleaned["hex"] = cleaned["color"]

    if mode == "temp":
        try:
            temp = int(preset.get("temp", 2700))
            cleaned["temp"] = max(2200, min(6500, temp))
        except (ValueError, TypeError):
            cleaned["temp"] = 2700
        if "color" not in cleaned:
            cleaned["color"] = "#FFA757"
            cleaned["hex"] = "#FFA757"
    elif mode == "color":
        for k in ("r", "g", "b"):
            if k in preset:
                try:
                    cleaned[k] = max(0, min(255, int(preset[k])))
                except (ValueError, TypeError):
                    pass
        for k in ("hue", "sat"):
            if k in preset:
                try:
                    cleaned[k] = int(preset[k])
                except (ValueError, TypeError):
                    pass
        if "color" not in cleaned:
            cleaned["color"] = "#FFFFFF"
            cleaned["hex"] = "#FFFFFF"
    elif mode == "scene":
        try:
            scene_id = int(preset.get("sceneId", 1))
            if 1 <= scene_id <= 36 or scene_id == 1000 or 256 <= scene_id <= 265:
                cleaned["sceneId"] = scene_id
            else:
                return None
        except (ValueError, TypeError):
            return None

    return cleaned


def load_presets():
    data = read_bounded_json(PRESETS_FILE)
    if not isinstance(data, dict):
        return {}
    cleaned = {}
    for mac, plist in list(data.items())[:MAX_PRESET_MACS]:
        if not isinstance(mac, str) or not mac:
            continue
        clean_mac = mac[:MAX_FIELD_LEN]
        if not isinstance(plist, list):
            continue
        cleaned_presets = []
        for p in plist[:MAX_PRESETS_PER_BULB]:
            cp = clean_preset(p)
            if cp is not None:
                cleaned_presets.append(cp)
        cleaned[clean_mac] = cleaned_presets
    return cleaned


def get_bulb_presets(all_presets, key):
    if not isinstance(all_presets, dict):
        return [dict(d) for d in DEFAULT_PRESETS]
    if key in all_presets:
        custom = all_presets.get(key)
        if isinstance(custom, list):
            return [
                clean_preset(p)
                for p in custom[:MAX_PRESETS_PER_BULB]
                if clean_preset(p) is not None
            ]
        return []
    return [dict(d) for d in DEFAULT_PRESETS]


def save_presets(presets):
    cleaned = {}
    if isinstance(presets, dict):
        for mac, plist in list(presets.items())[:MAX_PRESET_MACS]:
            if not isinstance(mac, str) or not isinstance(plist, list):
                continue
            cleaned[mac[:MAX_FIELD_LEN]] = [
                clean_preset(p)
                for p in plist[:MAX_PRESETS_PER_BULB]
                if clean_preset(p) is not None
            ]
    atomic_write_json(PRESETS_FILE, cleaned, "presets.")


def default_name(entry):
    module = str(entry.get("moduleName") or "").upper()
    mac = str(entry.get("mac") or "")
    suffix = mac[-4:].upper() if len(mac) >= 4 else ""
    base = "Color Light" if "RGB" in module else "WiZ Light"
    return (base + " " + suffix).strip()


def merge_discovered(saved, found):
    by_mac = {}
    for entry in saved[:MAX_LIGHTS]:
        by_mac[entry["mac"]] = dict(entry)
    for item in found[:MAX_LIGHTS]:
        mac = normalize_mac(item.get("mac"))
        if not mac:
            continue
        existing = by_mac.get(mac, {})
        by_mac[mac] = {
            "mac": mac,
            "ip": item["ip"],
            "name": existing.get("name") or default_name({"mac": mac, "moduleName": item.get("moduleName", "")}),
            "moduleName": item.get("moduleName") or existing.get("moduleName") or "",
        }
    return [by_mac[key] for key in sorted(by_mac)][:MAX_LIGHTS]


def local_ipv4():
    probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        probe.connect(("8.8.8.8", 80))
        return probe.getsockname()[0]
    except OSError:
        return None
    finally:
        probe.close()


def broadcast_targets():
    targets = ["255.255.255.255"]
    local = local_ipv4()
    if local and not local.startswith("127."):
        parts = local.split(".")
        if len(parts) == 4:
            directed = ".".join(parts[:3]) + ".255"
            if directed not in targets:
                targets.insert(0, directed)
    return targets


def discover(timeout=1.5, rounds=3):
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        sock.bind(("0.0.0.0", PORT))
    except OSError:
        sock.bind(("0.0.0.0", 0))
    found = {}
    payload = json.dumps({"method": "getSystemConfig", "params": {}}).encode()
    try:
        for _ in range(rounds):
            for target in broadcast_targets():
                try:
                    sock.sendto(payload, (target, PORT))
                except OSError:
                    pass
            deadline = time.time() + timeout
            while True:
                remaining = deadline - time.time()
                if remaining <= 0:
                    break
                sock.settimeout(remaining)
                try:
                    data, addr = sock.recvfrom(4096)
                except socket.timeout:
                    break
                except OSError:
                    continue
                try:
                    resp = json.loads(data.decode())
                except ValueError:
                    continue
                result = resp.get("result")
                if not isinstance(result, dict) or not result.get("mac"):
                    continue
                mac = normalize_mac(result["mac"])
                if mac and mac not in found and len(found) < MAX_LIGHTS:
                    found[mac] = {
                        "mac": mac,
                        "ip": addr[0],
                        "moduleName": result.get("moduleName", ""),
                    }
    finally:
        sock.close()
    return list(found.values())


def status_snapshot(entries):
    bounded = entries[:MAX_LIGHTS]
    presets = load_presets()

    def query(entry):
        result = pilot(entry["ip"])
        out = dict(entry)
        out["reachable"] = bool(result)
        out["presets"] = get_bulb_presets(presets, entry.get("mac", ""))
        if result:
            rgb = None
            if "r" in result and "g" in result and "b" in result:
                rgb = [result["r"], result["g"], result["b"]]
            out.update(
                {
                    "state": bool(result.get("state")),
                    "dimming": result.get("dimming"),
                    "temp": result.get("temp"),
                    "rgb": rgb,
                    "mode": "color" if rgb is not None else (
                        "temp" if result.get("temp") else None
                    ),
                    "rssi": result.get("rssi"),
                    "sceneId": result.get("sceneId"),
                }
            )
        else:
            out.update({"state": False})
        return out

    with futures.ThreadPoolExecutor(max_workers=32) as pool:
        return list(pool.map(query, bounded))


def build_group_presets(rooms, all_presets):
    group_presets = {}
    for room in rooms:
        r_key = "room:" + room["id"]
        group_presets[r_key] = get_bulb_presets(all_presets, r_key)
        for fx in room.get("fixtures", []):
            f_key = "fixture:" + fx["id"]
            group_presets[f_key] = get_bulb_presets(all_presets, f_key)
    group_presets["room:unassigned"] = get_bulb_presets(all_presets, "room:unassigned")
    return group_presets


def emit(payload):
    sys.stdout.write(json.dumps(payload) + "\n")


def send_color(ip, r, g, b):
    try:
        resp = udp_call(
            ip,
            {"method": "setPilot", "params": {"r": r, "g": g, "b": b}},
            timeout=1.5,
        )
        ok = isinstance(resp.get("result"), dict) and (
            resp["result"].get("success") is True
        )
        hex_value = "#{:02x}{:02x}{:02x}".format(r, g, b)
        emit({"ok": ok, "hex": hex_value} if ok else {"ok": False, "error": "bulb rejected command"})
        return 0 if ok else 1
    except (OSError, ValueError) as exc:
        emit({"ok": False, "error": str(exc)})
        return 1


def parse_hex_color(raw_hex):
    raw = raw_hex.lstrip("#")
    if len(raw) == 3:
        raw = "".join(ch * 2 for ch in raw)
    if len(raw) != 6 or any(ch not in "0123456789abcdefABCDEF" for ch in raw):
        return None
    return int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16)


def batch_send(ips, params, timeout=1.2):
    clean_ips = [ip.strip() for ip in ips[:MAX_LIGHTS] if isinstance(ip, str) and ip.strip()]
    if not clean_ips:
        emit({"ok": False, "error": "no target bulb IPs"})
        return 1

    def send_one(ip):
        try:
            resp = udp_call(
                ip,
                {"method": "setPilot", "params": params},
                timeout=timeout,
            )
            return isinstance(resp.get("result"), dict) and (
                resp["result"].get("success") is True
            )
        except (OSError, ValueError):
            return False

    with futures.ThreadPoolExecutor(max_workers=32) as pool:
        results = list(pool.map(send_one, clean_ips))

    succeeded = results.count(True)
    failed = results.count(False)
    total = len(clean_ips)

    if succeeded == 0:
        emit({
            "ok": False,
            "succeeded": 0,
            "failed": failed,
            "total": total,
            "error": f"0 of {total} bulbs responded",
        })
        return 1

    out = {"ok": True, "succeeded": succeeded, "total": total}
    if failed > 0:
        out["failed"] = failed
    emit(out)
    return 0


def remove_mac_from_groups(rooms, mac):
    for room in rooms:
        room["macs"] = [m for m in room.get("macs", []) if m != mac]
        for fx in room.get("fixtures", []):
            fx["macs"] = [m for m in fx.get("macs", []) if m != mac]


def blink_bulb(ip):
    orig = pilot(ip, retries=1)
    if not isinstance(orig, dict):
        return False, "bulb is offline or unreachable"
    was_on = bool(orig.get("state"))
    try:
        for _ in range(2):
            if was_on:
                udp_call(ip, {"method": "setPilot", "params": {"state": False}}, timeout=1.0)
                time.sleep(0.28)
                udp_call(ip, {"method": "setPilot", "params": {"state": True, "dimming": 100}}, timeout=1.0)
                time.sleep(0.28)
            else:
                udp_call(ip, {"method": "setPilot", "params": {"state": True, "dimming": 100}}, timeout=1.0)
                time.sleep(0.28)
                udp_call(ip, {"method": "setPilot", "params": {"state": False}}, timeout=1.0)
                time.sleep(0.28)

        if not was_on:
            udp_call(ip, {"method": "setPilot", "params": {"state": False}}, timeout=1.2)
        else:
            restore = {"state": True}
            scene_id = orig.get("sceneId")
            if isinstance(scene_id, int) and scene_id > 0:
                restore["sceneId"] = scene_id
            elif "r" in orig and "g" in orig and "b" in orig:
                restore["r"] = orig["r"]
                restore["g"] = orig["g"]
                restore["b"] = orig["b"]
            elif isinstance(orig.get("temp"), int) and orig["temp"] >= 2200:
                restore["temp"] = orig["temp"]
            if isinstance(orig.get("dimming"), int):
                restore["dimming"] = max(10, min(100, orig["dimming"]))
            udp_call(ip, {"method": "setPilot", "params": restore}, timeout=1.2)
        return True, None
    except (OSError, ValueError) as exc:
        return False, str(exc)


QUICK_MODES = {
    "work": {"state": True, "temp": 4500, "dimming": 100},
    "cozy": {"state": True, "temp": 2700, "dimming": 65},
    "dim": {"state": True, "temp": 2200, "dimming": 20},
    "bedtime": {"state": True, "sceneId": 10},
}


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"

    if cmd == "cached":
        entries = load_state()
        rooms = load_groups()
        presets = load_presets()
        modes = load_modes()
        cached_lights = []
        for entry in entries:
            out = dict(entry)
            out["reachable"] = False
            out["state"] = False
            out["loading"] = True
            out["presets"] = get_bulb_presets(presets, entry.get("mac", ""))
            cached_lights.append(out)
        emit({
            "ok": True,
            "cached": True,
            "lights": cached_lights,
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, presets),
            "modes": modes,
        })
        return 0

    if cmd == "status":
        entries = load_state()
        rooms = load_groups()
        presets = load_presets()
        modes = load_modes()
        emit({
            "ok": True,
            "lights": status_snapshot(entries),
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, presets),
            "modes": modes,
        })
        return 0

    if cmd == "discover":
        found = discover()
        merged = merge_discovered(load_state(), found)
        save_state(merged)
        snapshot = status_snapshot(merged)
        rooms = load_groups()
        presets = load_presets()
        modes = load_modes()
        emit(
            {
                "ok": True,
                "discovered": len(found),
                "total": len(merged),
                "lights": snapshot,
                "rooms": rooms,
                "groupPresets": build_group_presets(rooms, presets),
                "modes": modes,
            }
        )
        return 0

    if cmd == "add-bulb":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: add-bulb <ip> [name...]"})
            return 1
        ip = argv[2].strip()
        try:
            socket.inet_aton(ip)
        except OSError:
            emit({"ok": False, "error": "invalid IPv4 address"})
            return 1
        custom_name = " ".join(argv[3:]).strip()[:MAX_FIELD_LEN]
        try:
            resp = udp_call(ip, {"method": "getSystemConfig", "params": {}}, timeout=1.5)
        except (OSError, ValueError) as exc:
            emit({"ok": False, "error": f"could not reach WiZ bulb at {ip}: {exc}"})
            return 1
        result = resp.get("result")
        if not isinstance(result, dict) or not result.get("mac"):
            emit({"ok": False, "error": f"no valid WiZ response from {ip}"})
            return 1
        mac = normalize_mac(result["mac"])
        module = str(result.get("moduleName") or "")[:MAX_FIELD_LEN]
        entries = load_state()
        found = False
        for entry in entries:
            if entry["mac"] == mac:
                entry["ip"] = ip
                if custom_name:
                    entry["name"] = custom_name
                if module:
                    entry["moduleName"] = module
                found = True
                break
        if not found:
            entries.append({
                "mac": mac,
                "ip": ip,
                "name": custom_name or default_name({"mac": mac, "moduleName": module}),
                "moduleName": module,
            })
        save_state(entries)
        rooms = load_groups()
        presets = load_presets()
        emit({
            "ok": True,
            "mac": mac,
            "lights": status_snapshot(entries),
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, presets),
            "modes": load_modes(),
        })
        return 0

    if cmd == "blink":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: blink <ip>"})
            return 1
        ok, err = blink_bulb(argv[2].strip())
        emit({"ok": True} if ok else {"ok": False, "error": err or "blink failed"})
        return 0 if ok else 1

    if cmd == "add-room":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: add-room <name...>"})
            return 1
        name = " ".join(argv[2:]).strip()[:MAX_FIELD_LEN]
        if not name:
            emit({"ok": False, "error": "empty room name"})
            return 1
        rooms = load_groups()
        if len(rooms) >= MAX_ROOMS:
            emit({"ok": False, "error": "maximum rooms reached"})
            return 1
        rid = slugify_id(name, [r["id"] for r in rooms] + ["unassigned"])
        rooms.append({"id": rid, "name": name, "fixtures": [], "macs": []})
        save_groups(rooms)
        emit({
            "ok": True,
            "roomId": rid,
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, load_presets()),
        })
        return 0

    if cmd == "rename-room":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: rename-room <roomId> <name...>"})
            return 1
        rid = argv[2].strip()
        name = " ".join(argv[3:]).strip()[:MAX_FIELD_LEN]
        if not name:
            emit({"ok": False, "error": "empty room name"})
            return 1
        rooms = load_groups()
        matched = False
        for r in rooms:
            if r["id"] == rid:
                r["name"] = name
                matched = True
                break
        if not matched:
            emit({"ok": False, "error": "room not found"})
            return 1
        save_groups(rooms)
        emit({"ok": True, "rooms": rooms})
        return 0

    if cmd == "delete-room":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: delete-room <roomId>"})
            return 1
        rid = argv[2].strip()
        rooms = [r for r in load_groups() if r["id"] != rid]
        save_groups(rooms)
        emit({
            "ok": True,
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, load_presets()),
        })
        return 0

    if cmd == "move-room":
        if len(argv) < 4 or argv[3] not in ("up", "down"):
            emit({"ok": False, "error": "usage: move-room <roomId> <up|down>"})
            return 1
        rid = argv[2].strip()
        direction = argv[3]
        rooms = load_groups()
        idx = next((i for i, r in enumerate(rooms) if r["id"] == rid), -1)
        if idx < 0:
            emit({"ok": False, "error": "room not found"})
            return 1
        target = idx - 1 if direction == "up" else idx + 1
        if 0 <= target < len(rooms):
            rooms[idx], rooms[target] = rooms[target], rooms[idx]
            save_groups(rooms)
        emit({"ok": True, "rooms": rooms})
        return 0

    if cmd == "add-fixture":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: add-fixture <roomId> <name...>"})
            return 1
        rid = argv[2].strip()
        name = " ".join(argv[3:]).strip()[:MAX_FIELD_LEN]
        if not name:
            emit({"ok": False, "error": "empty group name"})
            return 1
        rooms = load_groups()
        all_fx_ids = [fx["id"] for r in rooms for fx in r.get("fixtures", [])]
        matched = None
        for r in rooms:
            if r["id"] == rid:
                matched = r
                break
        if matched is None:
            emit({"ok": False, "error": "room not found"})
            return 1
        if len(matched["fixtures"]) >= MAX_FIXTURES_PER_ROOM:
            emit({"ok": False, "error": "maximum groups in room reached"})
            return 1
        fid = slugify_id(name, all_fx_ids)
        matched["fixtures"].append({"id": fid, "name": name, "macs": []})
        save_groups(rooms)
        emit({
            "ok": True,
            "fixtureId": fid,
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, load_presets()),
        })
        return 0

    if cmd == "rename-fixture":
        if len(argv) < 5:
            emit({"ok": False, "error": "usage: rename-fixture <roomId> <fixtureId> <name...>"})
            return 1
        rid = argv[2].strip()
        fid = argv[3].strip()
        name = " ".join(argv[4:]).strip()[:MAX_FIELD_LEN]
        if not name:
            emit({"ok": False, "error": "empty group name"})
            return 1
        rooms = load_groups()
        matched = False
        for r in rooms:
            if r["id"] == rid:
                for fx in r.get("fixtures", []):
                    if fx["id"] == fid:
                        fx["name"] = name
                        matched = True
                        break
        if not matched:
            emit({"ok": False, "error": "group not found"})
            return 1
        save_groups(rooms)
        emit({"ok": True, "rooms": rooms})
        return 0

    if cmd == "delete-fixture":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: delete-fixture <roomId> <fixtureId>"})
            return 1
        rid = argv[2].strip()
        fid = argv[3].strip()
        rooms = load_groups()
        for r in rooms:
            if r["id"] == rid:
                kept = []
                for fx in r.get("fixtures", []):
                    if fx["id"] == fid:
                        for m in fx.get("macs", []):
                            if m not in r["macs"]:
                                r["macs"].append(m)
                    else:
                        kept.append(fx)
                r["fixtures"] = kept
                break
        save_groups(rooms)
        emit({
            "ok": True,
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, load_presets()),
        })
        return 0

    if cmd == "assign-bulb":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: assign-bulb <mac> <roomId> [fixtureId]"})
            return 1
        mac = normalize_mac(argv[2])
        rid = argv[3].strip()
        fid = argv[4].strip() if len(argv) > 4 else ""
        if not mac:
            emit({"ok": False, "error": "invalid mac"})
            return 1
        rooms = load_groups()
        remove_mac_from_groups(rooms, mac)
        if rid and rid != "unassigned":
            target_room = next((r for r in rooms if r["id"] == rid), None)
            if target_room is None:
                emit({"ok": False, "error": "room not found"})
                return 1
            if fid:
                target_fx = next((fx for fx in target_room.get("fixtures", []) if fx["id"] == fid), None)
                if target_fx is None:
                    emit({"ok": False, "error": "group not found"})
                    return 1
                target_fx["macs"].append(mac)
            else:
                target_room["macs"].append(mac)
        save_groups(rooms)
        emit({
            "ok": True,
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, load_presets()),
        })
        return 0

    if cmd == "apply-quick-mode":
        if len(argv) < 3 or argv[2] not in QUICK_MODES:
            emit({"ok": False, "error": "usage: apply-quick-mode <work|cozy|dim|bedtime> [ip1 ...]"})
            return 1
        mode_params = QUICK_MODES[argv[2]]
        ips = argv[3:] if len(argv) > 3 else [e["ip"] for e in load_state()]
        return batch_send(ips, mode_params)

    if cmd == "save-mode":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: save-mode <name...>"})
            return 1
        name = " ".join(argv[2:]).strip()[:MAX_FIELD_LEN]
        if not name:
            emit({"ok": False, "error": "empty mode name"})
            return 1
        snap = status_snapshot(load_state())
        captured = []
        for l in snap:
            if not l.get("reachable"):
                continue
            item = {"mac": l["mac"], "state": bool(l.get("state"))}
            if item["state"]:
                if isinstance(l.get("dimming"), int):
                    item["dimming"] = max(10, min(100, l["dimming"]))
                if isinstance(l.get("sceneId"), int) and l["sceneId"] > 0:
                    item["sceneId"] = l["sceneId"]
                elif isinstance(l.get("rgb"), list) and len(l["rgb"]) == 3:
                    item["rgb"] = l["rgb"]
                elif isinstance(l.get("temp"), int) and l["temp"] >= 2200:
                    item["temp"] = l["temp"]
            captured.append(item)
        if not captured:
            emit({"ok": False, "error": "no reachable bulbs to snapshot"})
            return 1
        modes = load_modes()
        existing_idx = next((i for i, m in enumerate(modes) if m["name"].lower() == name.lower()), -1)
        if existing_idx >= 0:
            modes[existing_idx]["bulbs"] = captured
            modes[existing_idx]["name"] = name
        else:
            mid = slugify_id(name, [m["id"] for m in modes])
            modes.append({"id": mid, "name": name, "bulbs": captured})
        save_modes(modes)
        emit({"ok": True, "modes": modes})
        return 0

    if cmd == "apply-mode":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: apply-mode <modeId>"})
            return 1
        mid = argv[2].strip()
        modes = load_modes()
        mode = next((m for m in modes if m["id"] == mid), None)
        if mode is None:
            emit({"ok": False, "error": "mode not found"})
            return 1
        by_mac = {e["mac"]: e["ip"] for e in load_state()}
        jobs = []
        for b in mode.get("bulbs", []):
            ip = by_mac.get(b["mac"])
            if not ip:
                continue
            if not b.get("state"):
                params = {"state": False}
            else:
                params = {"state": True}
                if isinstance(b.get("sceneId"), int) and b["sceneId"] > 0:
                    params["sceneId"] = b["sceneId"]
                elif isinstance(b.get("rgb"), list) and len(b["rgb"]) == 3:
                    params["r"], params["g"], params["b"] = b["rgb"]
                elif isinstance(b.get("temp"), int):
                    params["temp"] = b["temp"]
                if isinstance(b.get("dimming"), int):
                    params["dimming"] = max(10, min(100, b["dimming"]))
            jobs.append((ip, params))
        if not jobs:
            emit({"ok": False, "error": "no matching bulbs in mode"})
            return 1

        def run_one(item):
            ip, params = item
            try:
                resp = udp_call(ip, {"method": "setPilot", "params": params}, timeout=1.2)
                return isinstance(resp.get("result"), dict) and resp["result"].get("success") is True
            except (OSError, ValueError):
                return False

        with futures.ThreadPoolExecutor(max_workers=32) as pool:
            results = list(pool.map(run_one, jobs))
        succeeded = results.count(True)
        if succeeded == 0:
            emit({"ok": False, "error": f"0 of {len(jobs)} bulbs responded"})
            return 1
        emit({"ok": True, "succeeded": succeeded, "total": len(jobs)})
        return 0

    if cmd == "delete-mode":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: delete-mode <modeId>"})
            return 1
        mid = argv[2].strip()
        modes = [m for m in load_modes() if m["id"] != mid]
        save_modes(modes)
        emit({"ok": True, "modes": modes})
        return 0

    if cmd == "set":
        if len(argv) < 4 or argv[3] not in ("on", "off"):
            emit({"ok": False, "error": "usage: set <ip> <on|off>"})
            return 1
        want_on = argv[3] == "on"
        try:
            resp = udp_call(
                argv[2],
                {"method": "setPilot", "params": {"state": want_on}},
                timeout=1.5,
            )
            ok = isinstance(resp.get("result"), dict) and (
                resp["result"].get("success") is True
            )
            emit({"ok": ok, "state": want_on} if ok else {"ok": False, "error": "bulb rejected command"})
            return 0 if ok else 1
        except (OSError, ValueError) as exc:
            emit({"ok": False, "error": str(exc)})
            return 1

    if cmd == "set-all":
        if len(argv) < 3 or argv[2] not in ("on", "off"):
            emit({"ok": False, "error": "usage: set-all <on|off>"})
            return 1
        want_on = argv[2] == "on"
        entries = load_state()
        if not entries:
            emit({"ok": True, "state": want_on})
            return 0
        return batch_send([e["ip"] for e in entries], {"state": want_on})

    if cmd == "batch-set":
        if len(argv) < 4 or argv[2] not in ("on", "off"):
            emit({"ok": False, "error": "usage: batch-set <on|off> <ip1> [ip2 ...]"})
            return 1
        return batch_send(argv[3:], {"state": argv[2] == "on"})

    if cmd == "batch-bright":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: batch-bright <10-100> <ip1> [ip2 ...]"})
            return 1
        try:
            level = max(10, min(100, int(float(argv[2]))))
        except (ValueError, IndexError):
            emit({"ok": False, "error": "invalid brightness"})
            return 1
        return batch_send(argv[3:], {"dimming": level})

    if cmd == "batch-temp":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: batch-temp <2200-6500> <ip1> [ip2 ...]"})
            return 1
        try:
            kelvin = int(round(float(argv[2]) / 100.0)) * 100
            kelvin = max(2200, min(6500, kelvin))
        except (ValueError, IndexError):
            emit({"ok": False, "error": "invalid temperature"})
            return 1
        return batch_send(argv[3:], {"temp": kelvin})

    if cmd == "batch-color":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: batch-color <#rrggbb> <ip1> [ip2 ...]"})
            return 1
        rgb = parse_hex_color(argv[2])
        if rgb is None:
            emit({"ok": False, "error": "invalid hex color"})
            return 1
        r, g, b = rgb
        return batch_send(argv[3:], {"r": r, "g": g, "b": b})

    if cmd == "batch-scene":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: batch-scene <sceneId> <ip1> [ip2 ...]"})
            return 1
        try:
            scene_id = int(argv[2])
        except (ValueError, TypeError):
            emit({"ok": False, "error": "invalid sceneId"})
            return 1
        if not (1 <= scene_id <= 36 or scene_id == 1000 or 256 <= scene_id <= 265):
            emit({"ok": False, "error": f"invalid sceneId: {scene_id} not supported"})
            return 1
        return batch_send(argv[3:], {"sceneId": scene_id})

    if cmd == "scene":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: scene <ip> <sceneId>"})
            return 1
        try:
            scene_id = int(argv[3])
        except (ValueError, TypeError):
            emit({"ok": False, "error": "invalid sceneId"})
            return 1
        if not (1 <= scene_id <= 36 or scene_id == 1000 or 256 <= scene_id <= 265):
            emit({"ok": False, "error": f"invalid sceneId: {scene_id} not supported"})
            return 1
        try:
            resp = udp_call(
                argv[2],
                {"method": "setPilot", "params": {"sceneId": scene_id}},
                timeout=1.5,
            )
            ok = isinstance(resp.get("result"), dict) and (
                resp["result"].get("success") is True
            )
            emit({"ok": ok, "sceneId": scene_id} if ok else {"ok": False, "error": "bulb rejected command"})
            return 0 if ok else 1
        except (OSError, ValueError) as exc:
            emit({"ok": False, "error": str(exc)})
            return 1

    if cmd == "bright":
        if len(argv) < 4 or argv[2] in ("-h", "--help"):
            emit({"ok": False, "error": "usage: bright <ip> <10-100>"})
            return 1
        try:
            level = max(10, min(100, int(float(argv[3]))))
        except (ValueError, IndexError):
            emit({"ok": False, "error": "invalid brightness"})
            return 1
        try:
            resp = udp_call(
                argv[2],
                {"method": "setPilot", "params": {"dimming": level}},
                timeout=1.5,
            )
            ok = isinstance(resp.get("result"), dict) and (
                resp["result"].get("success") is True
            )
            emit({"ok": ok, "dimming": level} if ok else {"ok": False, "error": "bulb rejected command"})
            return 0 if ok else 1
        except (OSError, ValueError) as exc:
            emit({"ok": False, "error": str(exc)})
            return 1

    if cmd == "temp":
        if len(argv) < 4 or argv[2] in ("-h", "--help"):
            emit({"ok": False, "error": "usage: temp <ip> <2200-6500>"})
            return 1
        try:
            kelvin = int(round(float(argv[3]) / 100.0)) * 100
            kelvin = max(2200, min(6500, kelvin))
        except (ValueError, IndexError):
            emit({"ok": False, "error": "invalid temperature"})
            return 1
        try:
            resp = udp_call(
                argv[2],
                {"method": "setPilot", "params": {"temp": kelvin}},
                timeout=1.5,
            )
            ok = isinstance(resp.get("result"), dict) and (
                resp["result"].get("success") is True
            )
            emit({"ok": ok, "temp": kelvin} if ok else {"ok": False, "error": "bulb rejected command"})
            return 0 if ok else 1
        except (OSError, ValueError) as exc:
            emit({"ok": False, "error": str(exc)})
            return 1

    if cmd == "rgb":
        if len(argv) < 6:
            emit({"ok": False, "error": "usage: rgb <ip> <r> <g> <b>"})
            return 1
        try:
            r, g, b = (max(0, min(255, int(float(v)))) for v in argv[3:6])
        except ValueError:
            emit({"ok": False, "error": "invalid rgb values"})
            return 1
        return send_color(argv[2], r, g, b)

    if cmd == "color":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: color <ip> <#rrggbb>"})
            return 1
        rgb = parse_hex_color(argv[3])
        if rgb is None:
            emit({"ok": False, "error": "invalid hex color"})
            return 1
        r, g, b = rgb
        return send_color(argv[2], r, g, b)

    if cmd == "rename":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: rename <mac> <name...>"})
            return 1
        mac = normalize_mac(argv[2])
        name = " ".join(argv[3:]).strip()[:MAX_FIELD_LEN]
        if not name:
            emit({"ok": False, "error": "empty name"})
            return 1
        entries = load_state()
        for entry in entries:
            if entry.get("mac") == mac:
                entry["name"] = name
        save_state(entries)
        emit({"ok": True, "mac": mac, "name": name})
        return 0

    if cmd == "forget":
        if len(argv) < 3:
            emit({"ok": False, "error": "usage: forget <mac>"})
            return 1
        mac = normalize_mac(argv[2])
        remaining = [e for e in load_state() if e.get("mac") != mac]
        save_state(remaining)
        rooms = load_groups()
        remove_mac_from_groups(rooms, mac)
        save_groups(rooms)
        emit({
            "ok": True,
            "rooms": rooms,
            "groupPresets": build_group_presets(rooms, load_presets()),
        })
        return 0

    if cmd == "save-preset":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: save-preset <key> <json>"})
            return 1
        mac = argv[2][:MAX_FIELD_LEN]
        try:
            raw_preset = json.loads(argv[3])
        except (ValueError, TypeError):
            emit({"ok": False, "error": "invalid json"})
            return 1
        new_preset = clean_preset(raw_preset)
        if not new_preset:
            emit({"ok": False, "error": "invalid preset object"})
            return 1
        all_presets = load_presets()
        cur = get_bulb_presets(all_presets, mac)
        cur = [
            p for p in cur
            if not (
                p.get("color") == new_preset.get("color")
                and p.get("mode") == new_preset.get("mode")
                and p.get("temp") == new_preset.get("temp")
            )
        ]
        cur = [new_preset] + cur
        all_presets[mac] = cur[:MAX_PRESETS_PER_BULB]
        save_presets(all_presets)
        emit({"ok": True, "presets": all_presets[mac]})
        return 0

    if cmd == "delete-preset":
        if len(argv) < 4:
            emit({"ok": False, "error": "usage: delete-preset <key> <index>"})
            return 1
        mac = argv[2][:MAX_FIELD_LEN]
        try:
            idx = int(argv[3])
        except (ValueError, TypeError):
            emit({"ok": False, "error": "invalid index"})
            return 1
        all_presets = load_presets()
        if mac not in all_presets:
            all_presets[mac] = [dict(d) for d in DEFAULT_PRESETS]
        cur = all_presets[mac]
        if isinstance(cur, list) and 0 <= idx < len(cur):
            cur.pop(idx)
            all_presets[mac] = cur
            save_presets(all_presets)
        emit({"ok": True, "presets": all_presets.get(mac, [])})
        return 0

    emit({"ok": False, "error": "unknown command: " + cmd})
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
