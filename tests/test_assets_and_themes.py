"""Asset integrity, SVG schema, neutral-palette, and theme-parity tests."""

from pathlib import Path
import json
import unittest
import xml.etree.ElementTree as ET

REPO_ROOT = Path(__file__).resolve().parent.parent
DESKTOP_THEMES = REPO_ROOT / "plasma" / "desktoptheme"
ADAPTIVE_WIDGETS = DESKTOP_THEMES / "Win12-Adaptive" / "widgets"
GLASS_WIDGETS = DESKTOP_THEMES / "Win12-Adaptive-Glass" / "widgets"

NINE_SLICE_PARTS = (
    "topleft",
    "top",
    "topright",
    "left",
    "center",
    "right",
    "bottomleft",
    "bottom",
    "bottomright",
)


def svg_ids(path: Path) -> set[str]:
    root = ET.parse(path).getroot()
    return {el.attrib["id"] for el in root.iter() if "id" in el.attrib}


class TestSvgAndThemeIntegrity(unittest.TestCase):
    def test_all_svgs_are_valid_xml_with_dimensions(self) -> None:
        svg_dirs = [
            REPO_ROOT / "plasma" / "desktoptheme",
            REPO_ROOT / "icons",
            REPO_ROOT / "kvantum",
        ]
        checked = 0
        for base in svg_dirs:
            for svg_path in sorted(base.rglob("*.svg")):
                checked += 1
                try:
                    root = ET.parse(svg_path).getroot()
                except ET.ParseError as exc:
                    self.fail(f"Invalid XML in {svg_path.relative_to(REPO_ROOT)}: {exc}")
                self.assertTrue(
                    root.tag.endswith("svg"),
                    f"Root tag is not <svg> in {svg_path.relative_to(REPO_ROOT)}",
                )
                has_size = (
                    "viewBox" in root.attrib
                    or ("width" in root.attrib and "height" in root.attrib)
                )
                self.assertTrue(
                    has_size,
                    f"Missing viewBox or width/height in {svg_path.relative_to(REPO_ROOT)}",
                )
        self.assertGreater(checked, 20, "Expected to validate >20 SVGs")

    def test_adaptive_and_glass_widget_parity(self) -> None:
        adaptive_set = {p.name for p in ADAPTIVE_WIDGETS.glob("*.svg")}
        glass_set = {p.name for p in GLASS_WIDGETS.glob("*.svg")}
        self.assertEqual(
            adaptive_set,
            glass_set,
            f"Widget SVG mismatch between Win12-Adaptive and Win12-Adaptive-Glass: "
            f"only in Adaptive={adaptive_set - glass_set}, only in Glass={glass_set - adaptive_set}",
        )
        for theme in ("Win12-Adaptive", "Win12-Adaptive-Glass"):
            tdir = DESKTOP_THEMES / theme
            self.assertTrue((tdir / "plasmarc").is_file(), f"Missing {theme}/plasmarc")
            meta = json.loads((tdir / "metadata.json").read_text(encoding="utf-8"))
            self.assertEqual(meta["KPlugin"]["Id"], theme)

    def test_no_breeze_blue_highlight_in_neutral_widget_svgs(self) -> None:
        for wdir in (ADAPTIVE_WIDGETS, GLASS_WIDGETS):
            for svg_path in sorted(wdir.glob("*.svg")):
                root = ET.parse(svg_path).getroot()
                for el in root.iter():
                    if el.tag.endswith("style"):
                        continue
                    cls = el.attrib.get("class", "")
                    self.assertNotIn(
                        "ColorScheme-Highlight",
                        cls,
                        f"Element uses ColorScheme-Highlight in {svg_path.relative_to(REPO_ROOT)}",
                    )
                    for attr in ("fill", "stroke", "stop-color", "style"):
                        val = el.attrib.get(attr, "").lower()
                        self.assertNotIn(
                            "#3daee9",
                            val,
                            f"Element uses Breeze blue #3daee9 in {svg_path.relative_to(REPO_ROOT)}",
                        )

    def test_tasks_svg_has_all_plasma6_icontasks_prefixes(self) -> None:
        required_prefixes = (
            "south-normal",
            "south-normal-hover",
            "south-focus",
            "south-focus-hover",
            "south-minimized",
            "south-minimized-hover",
            "south-launcher-hover",
            "south-hover",
            "south-attention",
            "south-attention-hover",
            "south-progress",
        )
        for wdir in (ADAPTIVE_WIDGETS, GLASS_WIDGETS):
            ids = svg_ids(wdir / "tasks.svg")
            for prefix in required_prefixes:
                for part in NINE_SLICE_PARTS:
                    eid = f"{prefix}-{part}"
                    self.assertIn(eid, ids, f"Missing {eid} in {wdir / 'tasks.svg'}")

    def test_busywidget_svg_is_slim_arc_without_full_circle(self) -> None:
        required = {"busywidget", "22-22-busywidget", "16-16-busywidget", "stopped"}
        for wdir in (ADAPTIVE_WIDGETS, GLASS_WIDGETS):
            path = wdir / "busywidget.svg"
            root = ET.parse(path).getroot()
            ids = {el.attrib["id"] for el in root.iter() if "id" in el.attrib}
            self.assertTrue(
                required.issubset(ids),
                f"Missing busywidget elements {required - ids} in {path}",
            )
            circles = [el for el in root.iter() if el.tag.endswith("circle")]
            self.assertEqual(
                circles,
                [],
                f"{path} should render only a slim arc without circular track rings",
            )

    def test_lineedit_and_button_overlay_margins_are_zero(self) -> None:
        # PlasmaComponents3 expands lineedit hover/focus/focusframe and button hover/focus/toolbutton-focus
        # outward by -margins.*, so non-zero hints create double overlapping frames.
        checks = {
            "lineedit.svg": ("hover", "focus", "focusframe"),
            "button.svg": ("hover", "focus", "toolbutton-focus"),
        }
        for wdir in (ADAPTIVE_WIDGETS, GLASS_WIDGETS):
            for fname, prefixes in checks.items():
                root = ET.parse(wdir / fname).getroot()
                by_id = {el.attrib["id"]: el for el in root.iter() if "id" in el.attrib}
                for pref in prefixes:
                    for side, attr in (("top", "height"), ("bottom", "height"), ("left", "width"), ("right", "width")):
                        rid = f"{pref}-hint-{side}-margin"
                        self.assertIn(rid, by_id, f"Missing {rid} in {wdir / fname}")
                        val = float(by_id[rid].attrib[attr])
                        self.assertLessEqual(
                            val,
                            0.1,
                            f"{rid} {attr}={val} in {wdir / fname} will cause overlapping frames",
                        )

    def test_bar_meters_and_glowbar_have_required_elements(self) -> None:
        for wdir in (ADAPTIVE_WIDGETS, GLASS_WIDGETS):
            for name in ("bar_meter_horizontal.svg", "bar_meter_vertical.svg"):
                ids = svg_ids(wdir / name)
                self.assertIn("hint-bar-size", ids)
                for state in ("bar-inactive", "bar-active"):
                    for part in NINE_SLICE_PARTS:
                        self.assertIn(f"{state}-{part}", ids, f"Missing {state}-{part} in {name}")

            glow_ids = svg_ids(wdir / "glowbar.svg")
            for part in ("hint-glow-radius", "hint-tile-center", *NINE_SLICE_PARTS):
                self.assertIn(part, glow_ids, f"Missing {part} in glowbar.svg")


if __name__ == "__main__":
    unittest.main()
