"""Unit tests for Python helpers (sni_helper, sync-colors) and shell/layout scripts."""

import importlib.util
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import types
import unittest

REPO_ROOT = Path(__file__).resolve().parent.parent


def load_module_from_path(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def load_sni_helper():
    """Import sni_helper.py with a minimal stub if python-dbus isn't installed."""
    inserted_stub = False
    if "dbus" not in sys.modules:
        try:
            import dbus  # noqa: F401
        except ImportError:
            fake_dbus = types.ModuleType("dbus")
            fake_dbus.Int32 = int
            fake_dbus.UInt32 = int
            fake_dbus.String = str
            sys.modules["dbus"] = fake_dbus
            inserted_stub = True
    try:
        return load_module_from_path(
            "sni_helper",
            REPO_ROOT / "plasma" / "plasmoids" / "com.win12.systray" / "contents" / "scripts" / "sni_helper.py",
        )
    finally:
        if inserted_stub:
            sys.modules.pop("dbus", None)


class FakeMenuIface:
    def __init__(self, sublayouts: dict[int, list]):
        self.sublayouts = sublayouts
        self.about_to_show_calls: list[int] = []

    def AboutToShow(self, cid, timeout=None):
        self.about_to_show_calls.append(int(cid))

    def GetLayout(self, cid, depth, props, timeout=None):
        return (1, (int(cid), {}, self.sublayouts.get(int(cid), [])))


class TestSniHelper(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.sni = load_sni_helper()

    def test_split_source_valid_and_invalid(self) -> None:
        self.assertEqual(
            self.sni.split_source(":1.42/StatusNotifierItem"),
            (":1.42", "/StatusNotifierItem"),
        )
        self.assertEqual(
            self.sni.split_source("org.kde.StatusNotifierItem-123/Menu/Sub"),
            ("org.kde.StatusNotifierItem-123", "/Menu/Sub"),
        )
        for bad in ("no-slash", "/leading-only", "trailing-only/"):
            with self.assertRaises(ValueError):
                self.sni.split_source(bad)

    def test_clean_label_mnemonics(self) -> None:
        self.assertEqual(self.sni.clean_label("_Open Window"), "Open Window")
        self.assertEqual(self.sni.clean_label("foo__bar _Baz"), "foo_bar Baz")
        self.assertEqual(self.sni.clean_label("  _Quit  "), "Quit")

    def test_flatten_children_filters_hidden_dedups_separators_and_expands_submenus(self) -> None:
        iface = FakeMenuIface(
            {
                20: [
                    (21, {"label": "_Online", "toggle-type": "radio", "toggle-state": 1}, []),
                    (22, {"label": "_Away", "toggle-type": "radio", "toggle-state": 0}, []),
                ]
            }
        )
        children = [
            (1, {"type": "separator"}, []),  # leading separator -> stripped
            (2, {"label": "_Hidden", "visible": False}, []),
            (3, {"label": "_Open", "icon-name": "window"}, []),
            (4, {"type": "separator"}, []),
            (5, {"type": "separator"}, []),  # duplicate separator -> collapsed
            (20, {"label": "_Status", "children-display": "submenu"}, []),
            (30, {"type": "separator"}, []),  # trailing separator -> stripped
        ]
        items = self.sni.flatten_children(iface, children)
        self.assertEqual(iface.about_to_show_calls, [20])
        self.assertEqual(
            [(it["type"], it.get("label"), it.get("checked")) for it in items],
            [
                ("item", "Open", False),
                ("separator", None, None),
                ("item", "Status › Online", True),
                ("item", "Status › Away", False),
            ],
        )


class TestSyncColors(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.sc = load_module_from_path("sync_colors", REPO_ROOT / "scripts" / "sync-colors.py")

    def test_parse_color_hex_csv_and_invalid(self) -> None:
        self.assertEqual(self.sc.parse_color("#4cc2ff"), (76, 194, 255))
        self.assertEqual(self.sc.parse_color("255, 128, 0"), (255, 128, 0))
        self.assertEqual(self.sc.parse_color("300,-10,42"), (255, 0, 42))
        self.assertIsNone(self.sc.parse_color(""))
        self.assertIsNone(self.sc.parse_color("#xyz"))
        self.assertIsNone(self.sc.parse_color("10,20"))

    def test_derive_palette_preserves_neutral_surfaces_and_contrast(self) -> None:
        pal = self.sc.derive_palette((76, 194, 255))
        self.assertEqual(pal["window_bg"], (32, 32, 32))
        self.assertEqual(pal["view_bg"], (25, 25, 25))
        self.assertEqual(pal["menu_bg"], (36, 36, 36))
        self.assertEqual(pal["fg_on_accent"], (12, 12, 12))

    def test_write_kde_colorscheme_and_kvantum_sync(self) -> None:
        pal = self.sc.derive_palette((84, 159, 206))
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            cs_path = tmp_path / "Win12Adaptive.colors"
            self.sc.write_kde_colorscheme(pal, cs_path)
            cs_text = cs_path.read_text(encoding="utf-8")
            self.assertIn("[Colors:Window]", cs_text)
            self.assertIn("BackgroundNormal=32,32,32", cs_text)
            self.assertIn("ColorScheme=Win12Adaptive", cs_text)

            kv_dir = tmp_path / "Kvantum" / "Win12Dark"
            kv_dir.mkdir(parents=True)
            kv_cfg = kv_dir / "Win12Dark.kvconfig"
            kv_cfg.write_text(
                (REPO_ROOT / "kvantum" / "Win12Dark" / "Win12Dark.kvconfig").read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            tpl_dir = tmp_path / "templates"
            tpl_dir.mkdir()
            (tpl_dir / "Win12Dark.svg").write_text(
                (REPO_ROOT / "kvantum" / "Win12Dark" / "Win12Dark.svg").read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            self.sc.patch_kvantum(pal, kv_dir, tmp_path)
            synced_cfg = kv_cfg.read_text(encoding="utf-8")
            self.assertIn("window.color=#202020", synced_cfg)
            self.assertIn("base.color=#191919", synced_cfg)
            self.assertIn("min_height=0", synced_cfg)
            self.assertTrue((kv_dir / "Win12Dark.svg").is_file())


class TestScriptsAndLayouts(unittest.TestCase):
    def test_shell_scripts_pass_bash_syntax_check(self) -> None:
        scripts = sorted((REPO_ROOT / "scripts").glob("*.sh"))
        self.assertGreaterEqual(len(scripts), 4)
        for sh in scripts:
            proc = subprocess.run(["bash", "-n", str(sh)], capture_output=True, text=True)
            self.assertEqual(proc.returncode, 0, f"bash -n failed for {sh.name}: {proc.stderr}")

    def test_install_and_uninstall_kwin_key_symmetry(self) -> None:
        install_txt = (REPO_ROOT / "scripts" / "install.sh").read_text(encoding="utf-8")
        uninstall_txt = (REPO_ROOT / "scripts" / "uninstall.sh").read_text(encoding="utf-8")
        for key in ("screenedgeEnabled", "BlurStrength", "NoiseStrength", "win12-island-morphEnabled", ".win12-lockscreen-overlay"):
            self.assertIn(key, install_txt, f"{key} missing from install.sh")
            self.assertIn(key, uninstall_txt, f"{key} missing from uninstall.sh")

        # KF6 KPackage rejects symlinks pointing outside the package root (breaks Logout.qml etc.)
        self.assertIn('cp -aL "$sys_shell" "$dst_shell"', install_txt)
        self.assertNotIn('ln -s "$sys_shell/', install_txt)

        login_sh = (REPO_ROOT / "scripts" / "install-login.sh").read_text(encoding="utf-8")
        for marker in ("install_plasmalogin", "uninstall_plasmalogin", "install_sddm", "uninstall_sddm"):
            self.assertIn(marker, login_sh, f"{marker} missing from install-login.sh")

    def test_layout_templates_reference_existing_plasmoids_and_use_array_launchers(self) -> None:
        in_repo = {p.name for p in (REPO_ROOT / "plasma" / "plasmoids").iterdir() if p.is_dir()}
        builtin_allowed = {"org.kde.plasma.panelspacer", "org.kde.plasma.icontasks"}
        for tmpl in sorted((REPO_ROOT / "plasma" / "layout-templates").glob("*/contents/layout.js")):
            txt = tmpl.read_text(encoding="utf-8")
            widgets = re.findall(r'panel\.addWidget\("([^"]+)"\)', txt)
            self.assertGreater(len(widgets), 5, f"Too few widgets in {tmpl}")
            for wid in widgets:
                self.assertIn(
                    wid,
                    in_repo | builtin_allowed,
                    f"Unknown widget '{wid}' in {tmpl.relative_to(REPO_ROOT)}",
                )
            self.assertNotIn(
                '.join(",")',
                txt,
                f"Never serialize icontasks launchers with join(',') in {tmpl.relative_to(REPO_ROOT)}",
            )


if __name__ == "__main__":
    unittest.main()
