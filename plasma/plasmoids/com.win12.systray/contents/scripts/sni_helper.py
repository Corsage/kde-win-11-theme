#!/usr/bin/env python3
"""Lightweight DBus helper for com.win12.systray.

Handles StatusNotifierItem activation and com.canonical.dbusmenu inspection/events
using the system's pre-installed python3 + dbus bindings (no compilation required).
"""

import json
import sys
import time
import dbus

DBUS_TIMEOUT = 2.0
PROPS_WANTED = [
    "label",
    "enabled",
    "visible",
    "type",
    "icon-name",
    "toggle-type",
    "toggle-state",
    "children-display",
]


def split_source(source: str):
    if "/" not in source:
        raise ValueError(f"Invalid SNI source: {source}")
    service, rest = source.split("/", 1)
    if not service or not rest:
        raise ValueError(f"Invalid SNI source: {source}")
    return service, "/" + rest


def clean_label(raw: str) -> str:
    # Convert DBusMenu underscore mnemonics (_Open -> Open, __ -> _)
    out = []
    i = 0
    n = len(raw)
    while i < n:
        if raw[i] == "_":
            if i + 1 < n and raw[i + 1] == "_":
                out.append("_")
                i += 2
            else:
                i += 1
        else:
            out.append(raw[i])
            i += 1
    return "".join(out).strip()


def flatten_children(menu_iface, children, prefix="", depth=0):
    result = []
    for child in children:
        cid = int(child[0])
        cprops = child[1]
        ckids = list(child[2])

        if "visible" in cprops and not bool(cprops["visible"]):
            continue

        item_type = str(cprops.get("type", "standard"))
        if item_type == "separator":
            result.append({"type": "separator"})
            continue

        label = clean_label(str(cprops.get("label", "")))
        enabled = bool(cprops.get("enabled", True))
        icon_name = str(cprops.get("icon-name", ""))
        toggle_type = str(cprops.get("toggle-type", ""))
        toggle_state = int(cprops.get("toggle-state", -1))
        is_submenu = (
            len(ckids) > 0 or str(cprops.get("children-display", "")) == "submenu"
        )

        if is_submenu and depth < 2:
            if not ckids:
                try:
                    menu_iface.AboutToShow(dbus.Int32(cid), timeout=DBUS_TIMEOUT)
                except Exception:
                    pass
                try:
                    _, sub_layout = menu_iface.GetLayout(
                        dbus.Int32(cid),
                        dbus.Int32(2),
                        PROPS_WANTED,
                        timeout=DBUS_TIMEOUT,
                    )
                    ckids = list(sub_layout[2])
                except Exception:
                    ckids = []

            sub_prefix = f"{prefix}{label} › " if label else prefix
            sub_items = flatten_children(
                menu_iface, ckids, prefix=sub_prefix, depth=depth + 1
            )
            if sub_items:
                result.extend(sub_items)
            elif label:
                result.append(
                    {
                        "type": "item",
                        "id": cid,
                        "label": f"{prefix}{label}",
                        "enabled": enabled,
                        "icon": icon_name,
                        "checkable": toggle_type in ("checkmark", "radio"),
                        "checked": toggle_state == 1,
                    }
                )
            continue

        if not label:
            continue

        result.append(
            {
                "type": "item",
                "id": cid,
                "label": f"{prefix}{label}",
                "enabled": enabled,
                "icon": icon_name,
                "checkable": toggle_type in ("checkmark", "radio"),
                "checked": toggle_state == 1,
            }
        )

    # Clean leading, trailing, and duplicate separators
    cleaned = []
    for item in result:
        if item["type"] == "separator":
            if not cleaned or cleaned[-1]["type"] == "separator":
                continue
        cleaned.append(item)
    while cleaned and cleaned[-1]["type"] == "separator":
        cleaned.pop()
    return cleaned


def cmd_menu(source: str):
    bus = dbus.SessionBus()
    service, path = split_source(source)
    obj = bus.get_object(service, path)
    props_iface = dbus.Interface(obj, "org.freedesktop.DBus.Properties")
    try:
        menu_path = str(
            props_iface.Get(
                "org.kde.StatusNotifierItem", "Menu", timeout=DBUS_TIMEOUT
            )
        )
    except Exception:
        menu_path = ""

    if not menu_path or menu_path == "/":
        print(
            json.dumps(
                {"ok": True, "service": service, "menuPath": "", "items": []}
            )
        )
        return

    menu_obj = bus.get_object(service, menu_path)
    menu_iface = dbus.Interface(menu_obj, "com.canonical.dbusmenu")
    try:
        menu_iface.AboutToShow(dbus.Int32(0), timeout=DBUS_TIMEOUT)
    except Exception:
        pass

    _, layout = menu_iface.GetLayout(
        dbus.Int32(0), dbus.Int32(3), PROPS_WANTED, timeout=DBUS_TIMEOUT
    )
    items = flatten_children(menu_iface, list(layout[2]))
    print(
        json.dumps(
            {
                "ok": True,
                "service": service,
                "menuPath": menu_path,
                "items": items,
            }
        )
    )


def cmd_event(service: str, menu_path: str, item_id: str):
    bus = dbus.SessionBus()
    menu_obj = bus.get_object(service, menu_path)
    menu_iface = dbus.Interface(menu_obj, "com.canonical.dbusmenu")
    menu_iface.Event(
        dbus.Int32(int(item_id)),
        dbus.String("clicked"),
        dbus.String(""),
        dbus.UInt32(int(time.time())),
        timeout=DBUS_TIMEOUT,
    )
    print(json.dumps({"ok": True}))


def cmd_activate(source: str, x: str, y: str, secondary: bool = False):
    bus = dbus.SessionBus()
    service, path = split_source(source)
    obj = bus.get_object(service, path)
    iface = dbus.Interface(obj, "org.kde.StatusNotifierItem")
    if secondary:
        iface.SecondaryActivate(
            dbus.Int32(int(x)), dbus.Int32(int(y)), timeout=DBUS_TIMEOUT
        )
    else:
        iface.Activate(
            dbus.Int32(int(x)), dbus.Int32(int(y)), timeout=DBUS_TIMEOUT
        )
    print(json.dumps({"ok": True}))


def cmd_scroll(source: str, delta: str, orientation: str):
    bus = dbus.SessionBus()
    service, path = split_source(source)
    obj = bus.get_object(service, path)
    iface = dbus.Interface(obj, "org.kde.StatusNotifierItem")
    iface.Scroll(
        dbus.Int32(int(delta)), dbus.String(orientation), timeout=DBUS_TIMEOUT
    )
    print(json.dumps({"ok": True}))


def main():
    if len(sys.argv) < 2:
        print(json.dumps({"ok": False, "error": "missing command"}))
        return 1
    cmd = sys.argv[1]
    try:
        if cmd == "menu" and len(sys.argv) >= 3:
            cmd_menu(sys.argv[2])
        elif cmd == "event" and len(sys.argv) >= 5:
            cmd_event(sys.argv[2], sys.argv[3], sys.argv[4])
        elif cmd == "activate" and len(sys.argv) >= 5:
            cmd_activate(sys.argv[2], sys.argv[3], sys.argv[4], secondary=False)
        elif cmd == "secondary" and len(sys.argv) >= 5:
            cmd_activate(sys.argv[2], sys.argv[3], sys.argv[4], secondary=True)
        elif cmd == "scroll" and len(sys.argv) >= 5:
            cmd_scroll(sys.argv[2], sys.argv[3], sys.argv[4])
        else:
            print(json.dumps({"ok": False, "error": f"invalid args for {cmd}"}))
            return 1
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
