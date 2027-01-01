"""QML syntax hygiene, metadata schema, and performance regression guards."""

from pathlib import Path
import json
import re
import unittest
import xml.etree.ElementTree as ET

REPO_ROOT = Path(__file__).resolve().parent.parent
PLASMOIDS_DIR = REPO_ROOT / "plasma" / "plasmoids"


def strip_qml_strings_and_comments(source: str) -> str:
    """Remove // comments, /* */ comments, string literals, and JS regex literals."""
    out: list[str] = []
    i = 0
    n = len(source)
    prev_sig = ""
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
        elif ch == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (source[i] == "*" and source[i + 1] == "/"):
                i += 1
            i += 2
        elif ch == "/" and prev_sig in ("", "(", "[", "{", ",", "=", ":", ";", "!", "&", "|", "?", "+", "-", "*", "%", "\n"):
            # JS regex literal
            i += 1
            in_class = False
            while i < n and source[i] != "\n":
                if source[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if source[i] == "[":
                    in_class = True
                elif source[i] == "]":
                    in_class = False
                elif source[i] == "/" and not in_class:
                    i += 1
                    while i < n and source[i].isalpha():
                        i += 1
                    break
                i += 1
            prev_sig = ")"
        elif ch in ('"', "'"):
            quote = ch
            i += 1
            while i < n and source[i] != quote:
                if source[i] == "\\" and i + 1 < n:
                    i += 2
                else:
                    i += 1
            i += 1
            prev_sig = ")"
        else:
            out.append(ch)
            if not ch.isspace():
                prev_sig = ch
            i += 1
    return "".join(out)


class TestQmlAndMetadata(unittest.TestCase):
    def test_all_metadata_json_files_match_directory_ids(self) -> None:
        meta_files = sorted(
            list((REPO_ROOT / "plasma").rglob("metadata.json"))
            + list((REPO_ROOT / "kwin").rglob("metadata.json"))
            + list((REPO_ROOT / "wallpapers").rglob("metadata.json"))
        )
        self.assertGreater(len(meta_files), 10)
        for mpath in meta_files:
            data = json.loads(mpath.read_text(encoding="utf-8"))
            self.assertIn("KPlugin", data, f"Missing KPlugin in {mpath}")
            plugin = data["KPlugin"]
            self.assertEqual(
                plugin.get("Id"),
                mpath.parent.name,
                f"KPlugin.Id does not match folder name in {mpath.relative_to(REPO_ROOT)}",
            )
            self.assertTrue(plugin.get("Name"), f"Empty KPlugin.Name in {mpath}")
            if mpath.is_relative_to(PLASMOIDS_DIR):
                self.assertEqual(data.get("KPackageStructure"), "Plasma/Applet")
                self.assertNotIn(
                    "Win11",
                    plugin["Name"],
                    f"Widget Name should stay concise without 'Win11' branding: {mpath}",
                )

    def test_all_kconfigxt_xml_files_are_valid(self) -> None:
        xml_files = sorted(PLASMOIDS_DIR.rglob("main.xml"))
        self.assertGreaterEqual(len(xml_files), 4)
        for xfile in xml_files:
            root = ET.parse(xfile).getroot()
            self.assertTrue(
                root.tag.endswith("kcfg"),
                f"Unexpected root tag {root.tag} in {xfile.relative_to(REPO_ROOT)}",
            )

    def test_all_qml_files_have_balanced_delimiters(self) -> None:
        qml_files = sorted(
            list((REPO_ROOT / "plasma").rglob("*.qml"))
            + list((REPO_ROOT / "kwin").rglob("*.qml"))
            + list((REPO_ROOT / "sddm").rglob("*.qml"))
        )
        self.assertGreater(len(qml_files), 20)
        pairs = {"}": "{", ")": "(", "]": "["}
        for qpath in qml_files:
            cleaned = strip_qml_strings_and_comments(qpath.read_text(encoding="utf-8"))
            stack: list[str] = []
            for ch in cleaned:
                if ch in "{([":
                    stack.append(ch)
                elif ch in "})]":
                    self.assertTrue(
                        stack and stack[-1] == pairs[ch],
                        f"Unbalanced '{ch}' in {qpath.relative_to(REPO_ROOT)}",
                    )
                    stack.pop()
            self.assertEqual(
                stack,
                [],
                f"Unclosed delimiters {stack} in {qpath.relative_to(REPO_ROOT)}",
            )

    def test_crash_and_visual_regression_guards(self) -> None:
        # Guard 1: Never eagerly bind model.actionList (SIGSEGV in Plasma::Applet::containment)
        start_qml = (PLASMOIDS_DIR / "com.win12.startmenu" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertIsNone(
            re.search(r"property\s+var\s+\w+\s*:\s*model\.actionList", start_qml),
            "Eager binding to model.actionList causes plasmashell SIGSEGV on startup",
        )
        self.assertNotIn("id: allAppsActions", start_qml)

        # Guard 2: Never call .destroy() on trayMenu items after clearMenuItems()
        systray_qml = (PLASMOIDS_DIR / "com.win12.systray" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertNotIn(".destroy()", strip_qml_strings_and_comments(systray_qml))

        # Guard 3: Never reference Breeze Dark's broken network-wired-symbolic symlink
        for qpath in sorted(PLASMOIDS_DIR.rglob("*.qml")):
            txt = qpath.read_text(encoding="utf-8")
            self.assertNotIn(
                '"network-wired-symbolic"',
                txt,
                f"Broken icon name 'network-wired-symbolic' in {qpath.relative_to(REPO_ROOT)}",
            )

        # Guard 4: No Kirigami.Theme.highlightColor leaks outside TextInput.selectionColor
        for qpath in sorted(PLASMOIDS_DIR.rglob("*.qml")):
            for lineno, line in enumerate(qpath.read_text(encoding="utf-8").splitlines(), 1):
                if "Kirigami.Theme.highlightColor" in line:
                    self.assertIn(
                        "selectionColor:",
                        line,
                        f"Unexpected highlightColor in {qpath.relative_to(REPO_ROOT)}:{lineno}: {line.strip()}",
                    )

    def test_efficiency_and_lazy_loading_invariants(self) -> None:
        # devicenotifier: event-driven hotplug, no continuous polling timer
        dev_qml = (PLASMOIDS_DIR / "com.win12.devicenotifier" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertIn('engine: "hotplug"', dev_qml)
        self.assertNotIn("repeat: true", dev_qml)

        # searchpill: lazy RunnerModel inside Loader
        pill_qml = (PLASMOIDS_DIR / "com.win12.searchpill" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertIn("Loader {", pill_qml)
        self.assertIn("active: root.expanded", pill_qml)

        # startmenu: lazy RootModel & RunnerModel
        start_qml = (PLASMOIDS_DIR / "com.win12.startmenu" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertIn("autoPopulate: false", start_qml)
        self.assertIn("id: runnerLoader", start_qml)

        # quicksettings: heavy models moved to QuickSettingsSubpage.qml and loaded lazily
        qs_main = (PLASMOIDS_DIR / "com.win12.quicksettings" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        qs_sub = (PLASMOIDS_DIR / "com.win12.quicksettings" / "contents" / "ui" / "QuickSettingsSubpage.qml").read_text(encoding="utf-8")
        for heavy_model in ("PlasmaNM.NetworkModel", "BluezQt.DevicesModel", "PlasmaVolume.SinkModel"):
            self.assertNotIn(heavy_model, qs_main, f"{heavy_model} should not live eagerly in quicksettings/main.qml")
            self.assertIn(heavy_model, qs_sub, f"{heavy_model} should live lazily in QuickSettingsSubpage.qml")
        self.assertNotIn("qdbus-qt6", qs_main, "quicksettings should use native DBus.SessionBus instead of qdbus-qt6")

        # notifications: LayerShell toast dialog lazily loaded
        notif_qml = (PLASMOIDS_DIR / "com.win12.notifications" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertIn("id: toastWindowLoader", notif_qml)

        # clock: dynamic aligned timer (no unconditional 1s repeating timer)
        clock_qml = (PLASMOIDS_DIR / "com.win12.clock" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertIn("function scheduleNextTick()", clock_qml)
        self.assertNotIn("repeat: true", clock_qml)

        # KWin decoration: drop shadow lazily loaded only when floating
        deco_qml = (REPO_ROOT / "kwin" / "decorations" / "kwin4_decoration_qml_win12dark" / "contents" / "ui" / "main.qml").read_text(encoding="utf-8")
        self.assertIn("active: !root.isSquared", deco_qml)

    def test_lockscreen_and_sddm_contracts(self) -> None:
        lock_dir = REPO_ROOT / "plasma" / "shells" / "org.kde.plasma.desktop" / "contents" / "lockscreen"
        for required in ("LockScreen.qml", "LockScreenUi.qml", "LockOsd.qml", "MediaControls.qml", "NoPasswordUnlock.qml", "PasswordSync.qml", "qmldir", "config.xml", "config.qml"):
            self.assertTrue((lock_dir / required).is_file(), f"Missing lockscreen file: {required}")

        lock_root = (lock_dir / "LockScreen.qml").read_text(encoding="utf-8")
        for sym in ("property bool viewVisible", "property string notification", "signal clearPassword", "signal notificationRepeated"):
            self.assertIn(sym, lock_root, f"Missing kscreenlocker contract symbol '{sym}' in LockScreen.qml")

        lock_ui = (lock_dir / "LockScreenUi.qml").read_text(encoding="utf-8")
        self.assertIn("id: blurLoader", lock_ui)
        self.assertNotIn("Qt5Compat.GraphicalEffects", lock_ui)
        self.assertNotIn("Kirigami.Theme.highlightColor", lock_ui)
        self.assertTrue(ET.parse(lock_dir / "config.xml").getroot().tag.endswith("kcfg"))

        sddm_dir = REPO_ROOT / "sddm" / "themes" / "win12-dark"
        meta = (sddm_dir / "metadata.desktop").read_text(encoding="utf-8")
        self.assertIn("MainScript=Main.qml", meta)
        self.assertIn("ConfigFile=theme.conf", meta)
        self.assertIn("QtVersion=6", meta)
        self.assertTrue((sddm_dir / "theme.conf").is_file())

        sddm_main = (sddm_dir / "Main.qml").read_text(encoding="utf-8")
        self.assertIn("function scheduleNextMinute()", sddm_main)
        self.assertIn("MultiEffect", sddm_main)
        self.assertNotIn("Kirigami.Theme.highlightColor", sddm_main)


if __name__ == "__main__":
    unittest.main()
