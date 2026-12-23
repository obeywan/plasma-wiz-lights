# WiZ Lights for KDE Plasma 6

Native **KDE Plasma 6** widget (Plasmoid) for local-network [WiZ](https://www.wizconnected.com) smart bulbs (including Philips WiZ RGBW / Tunable bulbs) — with **rooms, fixture groups, in-widget management, house modes, presets, 12 dynamic scenes, and full keyboard navigation**. No cloud account or Home Assistant required.

Ported from [obeywan/omarchy-wiz-lights](https://github.com/obeywan/omarchy-wiz-lights) with native Plasma 6 / Kirigami styling that adapts automatically to your Plasma color scheme (Light/Dark) and accent color.

## Features

- **Native KDE Plasma 6 integration:**
  - Adapts to your Plasma theme, light/dark mode, fonts, and system accent color via `Kirigami.Theme`
  - Works in **Panels** (horizontal & vertical), **System Tray** (`Hardware` category), and on the **Desktop**
  - Optional active bulb count badge on the panel icon, configurable middle-click action (`Toggle all lights` / `Scan network` / `Do nothing`), popup pin button, and right-click context actions
  - Configurable polling interval, scan timeout, and popup size via right-click **Configure WiZ Lights…**
- **Local UDP discovery & control** over LAN (WiZ port `38899`) using Python 3 stdlib only
- **Rooms & multi-bulb fixture groups:**
  - Group bulbs into rooms and sub-fixtures (e.g. *Living Room → Ceiling*, *Floor Lamp*)
  - Parallel group toggles, brightness, color temperature, RGB color, presets, and scenes
  - Expand any fixture group to control or rename individual bulbs
- **In-widget Manage mode (`⚙` or `M`):**
  - Create, rename, reorder (`↑`/`↓`), and delete rooms
  - Create, rename, and delete fixture groups inside a room
  - Move/assign any bulb (including newly scanned *Unassigned* bulbs) across rooms and fixture groups
  - Add bulbs manually by IP or forget removed bulbs
- **House-wide Quick Modes & Saved Snapshots:**
  - 1-click **Work** (`4500K · 100%`), **Cozy** (`2700K · 65%`), **Dim** (`2200K · 20%`), and **Bedtime** (Scene 10)
  - **`+ Save Mode`** snapshots all reachable bulbs (on/off, brightness, temp/color/scene) for 1-click recall (right-click or `Delete` to remove)
- **Inline status dots & collapsed brightness sliders:**
  - Live color/temperature dots on every room, fixture group, and bulb row
  - Inline brightness slider (`10–100%`) directly on collapsed active rooms and fixture groups
- **Identify / Blink (`✦` or `B`):** flashes a bulb twice and restores its exact prior state
- **Full bulb/group customization:**
  - Custom saved preset dots (right-click or `Delete` to remove)
  - 12 built-in WiZ dynamic scenes (*Bedtime*, *Ocean*, *Romance*, *Sunset*, *Party*, *Fireplace*, *Cozy*, *Forest*, *Candlelight*, *Pulse*, *Steampunk*, *Diwali*)
  - 2D Hue & Saturation color plane with live HEX readout
  - Warm/cool white slider (`2200K–6500K`) and brightness slider (`10–100%`)
- **Full keyboard navigation** across rooms, fixtures, bulbs, modes, presets, scenes, and sliders
- **Shared state with Omarchy:** uses `~/.local/state/wiz-lights/` identically to `omarchy-wiz-lights`

## Requirements

- **KDE Plasma 6** (Qt 6 / KF6, including `plasma5support` for the `executable` data engine — included by default on Plasma 6 desktops)
- **`python3`** (standard library only — no external Python packages)
- **`kpackagetool6`** (for installing/upgrading from CLI; part of `kpackage` / `kpackagetool6`)
- **Local communication** enabled in the WiZ mobile app (*Settings → Security → Allow local communication*)
- **Firewall users** must allow inbound UDP replies from your LAN subnet on port `38899` (adjust `192.168.1.0/24` to match your LAN):

  **UFW:**
  ```sh
  sudo ufw allow in proto udp from 192.168.1.0/24 to any port 38899
  ```

  **firewalld:**
  ```sh
  sudo firewall-cmd --permanent --add-port=38899/udp
  sudo firewall-cmd --reload
  ```

## Installation

### From source (recommended)

```sh
git clone https://github.com/obeywan/plasma-wiz-lights.git
cd plasma-wiz-lights
./install.sh install
```

To upgrade later after `git pull`, re-run `./install.sh install` (it automatically detects an existing install and runs `kpackagetool6 -u`).

### Manual install with `kpackagetool6`

```sh
kpackagetool6 -t Plasma/Applet -i ./package
```

### Build a `.plasmoid` package

```sh
./install.sh pack
# Creates plasma-wiz-lights-v1.0.0.plasmoid
kpackagetool6 -t Plasma/Applet -i plasma-wiz-lights-v1.0.0.plasmoid
```

### Adding to Plasma

1. Right-click your **Panel** or **Desktop** → **Enter Edit Mode** → **Add Widgets…**
2. Search for **WiZ Lights** and drag it onto your panel or desktop.
3. Alternatively, open **System Tray Settings → Entries** and enable **WiZ Lights**.

### Global Keyboard Shortcut

Right-click the widget icon → **Configure WiZ Lights…** → **Keyboard Shortcuts** to bind any global shortcut (e.g. `Meta+Shift+L`) to open/toggle the popup.

### Testing standalone

```sh
./install.sh test
# Runs: plasmoidviewer -a ./package
```

## Widget Configuration

Right-click the widget → **Configure WiZ Lights… → General**:

| Setting | Default | Description |
|---|---|---|
| Status poll interval | `15` s | Background bulb polling cadence (`5–600` s) |
| Network scan timeout | `8` s | Guard timeout for UDP broadcast discovery (`4–30` s) |
| Show active bulb count badge | `true` | Shows an accent pill badge on the panel icon when lights are on |
| Panel icon size | `Automatic` | Matches native panel icons automatically (~20 px), or set a custom size (`12–48` px) |
| Middle-click panel icon | `Toggle all lights` | Action on middle-clicking the panel icon (`Toggle all lights`, `Scan network for bulbs`, `Do nothing`) |
| Popup width / height | `460 × 640` px | Preferred popup dimensions (`340–720` × `400–960` px) |

## Keyboard Shortcuts (Inside Popup)

| Key | Action |
|---|---|
| `Up` / `Down` or `k` / `j` / `Tab` / `Shift+Tab` | Move between header, house modes, rooms, inline sliders, groups, bulbs, and controls |
| `Left` / `Right` or `h` / `l` | Switch header/mode/preset/scene pills, toggle row vs switch, or adjust brightness / temp / hue |
| `Enter` / `Space` | Expand/collapse focused item (`Enter`), toggle switch (`Space`), or apply focused mode/preset/scene |
| `T` | Toggle power on focused room, fixture group, bulb, or all lights |
| `E` / `O` | Expand or collapse focused room, fixture group, or bulb |
| `B` | Blink/identify focused bulb |
| `N` | Rename focused room, fixture group, or bulb |
| `M` | Toggle Manage mode |
| `R` | Re-scan local network for WiZ bulbs |
| `Delete` / `Backspace` | Remove focused preset dot or custom house mode |
| `Esc` | Close active editor / Manage mode / popup |

## Removal

```sh
./install.sh remove
# or: kpackagetool6 -t Plasma/Applet -r io.github.obeywan.wiz-lights
```

Saved state is stored separately under `~/.local/state/wiz-lights/` (and is shared with `omarchy-wiz-lights`):

| Path | Contents |
|---|---|
| `~/.local/state/wiz-lights/lights.json` | Saved bulbs (MACs, last-known IPs, names) |
| `~/.local/state/wiz-lights/groups.json` | Rooms and fixture group assignments |
| `~/.local/state/wiz-lights/presets.json` | Saved color/temperature presets per room, group, or bulb |
| `~/.local/state/wiz-lights/modes.json` | Saved house snapshot modes |

To delete all saved state as well:

```sh
rm -rf ~/.local/state/wiz-lights
```

## CLI (`wizctl.py`)

The bundled backend CLI works standalone too:

```sh
python3 package/contents/code/wizctl.py cached
python3 package/contents/code/wizctl.py discover
python3 package/contents/code/wizctl.py status
python3 package/contents/code/wizctl.py add-bulb <ip> [name...]
python3 package/contents/code/wizctl.py blink <ip>
python3 package/contents/code/wizctl.py set <ip> <on|off>
python3 package/contents/code/wizctl.py set-all <on|off>
python3 package/contents/code/wizctl.py batch-set <on|off> <ip1> [ip2...]
python3 package/contents/code/wizctl.py batch-bright <10-100> <ip1> [ip2...]
python3 package/contents/code/wizctl.py batch-temp <2200-6500> <ip1> [ip2...]
python3 package/contents/code/wizctl.py batch-color <#rrggbb> <ip1> [ip2...]
python3 package/contents/code/wizctl.py batch-scene <sceneId> <ip1> [ip2...]
python3 package/contents/code/wizctl.py add-room <name...>
python3 package/contents/code/wizctl.py add-fixture <roomId> <name...>
python3 package/contents/code/wizctl.py assign-bulb <mac> <roomId> [fixtureId]
python3 package/contents/code/wizctl.py save-mode <name...>
python3 package/contents/code/wizctl.py apply-mode <modeId>
```

## Development & Tests

```sh
python3 -m unittest discover -s tests -v
node --test tests/test_model.mjs
```

## Credits & License

Ported from [obeywan/omarchy-wiz-lights](https://github.com/obeywan/omarchy-wiz-lights), which forked [kshatriya-abhay/omarchy-wiz-lights-plugin](https://github.com/kshatriya-abhay/omarchy-wiz-lights-plugin).

The underlying WiZ Local UDP protocol reference and color helpers originated from [kek353/philipswizlightcontroller](https://github.com/kek353/philipswizlightcontroller).

Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE).
