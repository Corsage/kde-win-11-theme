# Windows 11 Frosted Dark Theme for KDE Plasma 6

A clean, neutral frosted-dark Windows 11-inspired theme and taskbar widget suite for **KDE Plasma 6 (Wayland)** and **Bazzite**.

![Desktop & Start Menu](screenshots/desktop-startmenu.png)

## Preview

| Quick Settings | Date & Time Calendar |
| :---: | :---: |
| ![Quick Settings](screenshots/quicksettings.png) | ![Date & Time Calendar](screenshots/calendar.png) |

| System Tray Overflow | Notifications & Do Not Disturb |
| :---: | :---: |
| ![System Tray Overflow](screenshots/systray.png) | ![Notifications](screenshots/notifications.png) |

---

## What's Included

- **Neutral Frosted Theme (`Win12-Adaptive` & `Win12-Adaptive-Glass`):**
  - Calm dark surfaces (`#202020` chrome, `#191919` views, `#242424` popups) with neutral translucent frosted outlines and active states across sliders, switches, tabs, buttons, inputs, tiles, and calendar.
  - Live toggle between **Classic Frosted Dark** and **Clear Frosted Glass** in Start Menu settings.
  - Compact Kvantum context menus (`Win12Dark`), pure-QML Aurorae window decorations, and optional Dolphin & GTK3/GTK4 styling.
- **Start Menu (`com.win12.startmenu`):**
  - Centered frosted flyout (`Meta` key + instant search focus), drag-and-drop pinned grid, and right-click **Pin/Unpin from Start** & **Pin/Unpin from Taskbar**.
  - Optional taskbar search widget (`com.win12.searchpill`).
- **Modular Right-Side Taskbar Suite** (pure QML, `18px` icons):
  - **System Tray (`com.win12.systray`):** Left `^` overflow chevron, compact icon-grid popup, live DBusMenu actions, right-click **Pin to taskbar / Hide in overflow**, and compact hover tooltips.
  - **Quick Settings (`com.win12.quicksettings`):** Unified Network + Volume (+ laptop Battery) pill opening a 2×3 tile grid (Wi-Fi, Bluetooth, Airplane mode, Power mode, Night Light, Do Not Disturb), Brightness & Volume sliders, and audio/network/display subpages.
  - **Date & Time (`com.win12.clock`):** Stacked taskbar clock/date with a compact `320×356` calendar flyout (Days/Months/Years drill-out, wheel month-scrolling, Today jump).
  - **Notifications (`com.win12.notifications`):** Separate bell icon, instant 1-click Do Not Disturb switch, and bottom-right frosted toast popups.
  - **Disks & Devices (`com.win12.devicenotifier`):** Removable drive mount, open, and safe eject flyout.
  - **Keyboard Layout (`com.win12.keyboardlayout`):** Compact layout indicator and switcher.
- **Lock Screen & Login Screen (`kscreenlocker`, `plasmalogin` & SDDM):**
  - User-space **Win11 Frosted Dark Lock Screen** (two-stage clock curtain → blurred wallpaper sign-in with circular avatar, pure frosted-glass password input, frosted media pill, and bottom-right utility/power menu — installed automatically, reversible via `uninstall.sh`).
  - Optional system login screen sync (`scripts/install-login.sh`) auto-detecting **Plasma Login Manager** (Plasma 6.6+/6.8, e.g. Bazzite/Fedora) and **SDDM** (standalone Qt6 theme under `sddm/themes/win12-dark/`).
- **Two Taskbar Layouts:** Full-width centered taskbar (default) or floating single-island taskbar (`--minimal`).

---

## Requirements

- **KDE Plasma 6.2+ (Wayland)** — tested on **Bazzite** (Plasma 6.8), works across Fedora KDE, Arch/CachyOS/EndeavourOS, Kubuntu/Debian/KDE neon, openSUSE, and NixOS.
- **Kvantum** (`kvantum` / `kvantum-qt6` / `qt6-style-kvantum`), **Aurorae** (`aurorae` / `aurorae6` / `kwin-style-aurorae`), and **Python 3** (stdlib only). The installer never installs system packages and falls back gracefully if optional pieces are missing.

---

## Install & Uninstall

Run as your normal user (never with `sudo`) inside your Plasma session:

```bash
chmod +x scripts/install.sh scripts/uninstall.sh scripts/sync-colors.py

# Install & apply (full-width taskbar)
./scripts/install.sh --apply

# Or use the minimal floating taskbar
./scripts/install.sh --apply --minimal
```

**Options:** `--accent "#RRGGBB"` (custom accent color) · `--no-gtk` (skip GTK3/4 CSS) · `--no-dolphin` (skip Dolphin tweaks) · `--no-lockscreen` (keep stock lock screen)

**Optional: apply to the system Login Screen (`plasmalogin` or `SDDM`, requires `sudo`):**
```bash
sudo ./scripts/install-login.sh              # auto-detects plasmalogin vs SDDM
sudo ./scripts/install-login.sh --uninstall  # revert to stock login screen
```

**Re-sync accent color after changing it in System Settings:**
```bash
python3 scripts/sync-colors.py --apply
```

**Reload Plasma shell on immutable distros (Bazzite/Aurora):**
```bash
systemctl --user restart plasma-plasmashell.service
```

**Uninstall (restores your previous theme and panel layout snapshot):**
```bash
./scripts/uninstall.sh            # full restore
./scripts/uninstall.sh --keep-layout  # keep current panels
```

---

## Performance & Footprint

Designed to stay light and responsive while keeping all hover, slide, and scale animations intact (measured on Bazzite / Plasma 6.8 Wayland at `3840×2160` @ `1.5×`):

| Metric | Result | How |
| :--- | :--- | :--- |
| **Shell startup** | **~125 ms** (`plasma-plasmashell.service`) | Heavy models (`RootModel`, `RunnerModel`, Network/Bluetooth/Audio subpage lists, notification toasts) load lazily on demand instead of at login. |
| **Idle RAM (`plasmashell` RSS)** | **~380 MB** fresh (~450–480 MB warm) | ~25% lower idle footprint by unloading subpage models, KRunner, and LayerShell toast surfaces when closed. |
| **Background polling** | **0 polling forks/min** | Event-driven `hotplug` USB watcher, native in-process `DBus.SessionBus` calls (no `qdbus` forks), and minute-aligned clock ticks while collapsed. |
| **Window shadow VRAM** | **0 FBOs** when maximized/tiled | Aurorae QML `MultiEffect` drop shadow loads only for floating windows. |

---

## Development & Tests

Zero external dependencies (Python 3 stdlib `unittest` only). Run the full verification suite from the repo root in ~0.25 s:

```bash
python3 -m unittest discover -s tests -v
```

What the 22 tests cover:
- **Themes & SVGs** ([`tests/test_assets_and_themes.py`](tests/test_assets_and_themes.py)): XML/viewBox validity, Plasma 6 9-slice element IDs (`tasks`, `busywidget`, `bar_meter_*`, `glowbar`), no Breeze-blue `ColorScheme-Highlight` regressions, and `Win12-Adaptive` ↔ `Win12-Adaptive-Glass` parity.
- **QML & Metadata** ([`tests/test_qml_and_metadata.py`](tests/test_qml_and_metadata.py)): `metadata.json` / KConfigXT `main.xml` schemas, QML delimiter balance, crash/visual regression guards, and lazy-loading/efficiency invariants.
- **Helpers & Scripts** ([`tests/test_helpers_and_scripts.py`](tests/test_helpers_and_scripts.py)): unit tests for `sni_helper.py` and `sync-colors.py`, `bash -n` checks, `install.sh`/`uninstall.sh` key symmetry, and layout template validation.

---

## Credits & License

Customized fork of [Crayolable/petl-plasma6](https://github.com/Crayolable/petl-plasma6), developed with AI assistance.  
Licensed under the [GNU General Public License v3.0 or later](LICENSE) (`GPL-3.0-or-later`).
