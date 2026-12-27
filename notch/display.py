#!/usr/bin/env python3
import glob
import json
import os
import subprocess
import sys


def get_monitors():
    int_mon = "eDP-1"
    ext_mon = "HDMI-A-1"

    # 1. Check drm status in sysfs
    drm_connected = []
    for p in glob.glob("/sys/class/drm/card*-*"):
        status_file = os.path.join(p, "status")
        if os.path.exists(status_file):
            try:
                with open(status_file, "r") as f:
                    if f.read().strip() == "connected":
                        name = os.path.basename(p)
                        port = name.split("-", 1)[1] if "-" in name else name
                        drm_connected.append(port)
            except Exception:
                pass

    # 2. Query Hyprland monitors
    try:
        raw = subprocess.check_output(
            ["hyprctl", "monitors", "all", "-j"],
            stderr=subprocess.DEVNULL,
            timeout=1,
        )
        monitors = json.loads(raw.decode("utf-8"))
        for m in monitors:
            m_name = m.get("name", "")
            if m_name.startswith("eDP"):
                int_mon = m_name
            elif not m_name.startswith("eDP"):
                ext_mon = m_name
    except Exception:
        pass

    for p in drm_connected:
        if p.startswith("eDP"):
            int_mon = p
        else:
            ext_mon = p

    return int_mon, ext_mon


def _get_monitors_json():
    try:
        raw = subprocess.check_output(
            ["hyprctl", "monitors", "all", "-j"],
            stderr=subprocess.DEVNULL,
            timeout=1,
        )
        return json.loads(raw.decode("utf-8"))
    except Exception:
        return []


def get_current_mode():
    int_mon, ext_mon = get_monitors()
    monitors = _get_monitors_json()
    int_obj = next((m for m in monitors if m.get("name") == int_mon), None)
    ext_obj = next((m for m in monitors if m.get("name") == ext_mon), None)

    int_active = bool(int_obj and not int_obj.get("disabled", False))
    ext_active = bool(ext_obj and not ext_obj.get("disabled", False))

    mirror_val = str(ext_obj.get("mirrorOf", "none")) if ext_obj else "none"
    int_id = str(int_obj.get("id", "")) if int_obj else ""
    if ext_obj and mirror_val not in ("", "none") and (mirror_val == int_mon or (int_id and mirror_val == int_id)):
        return "duplicate"
    if not int_active and ext_active:
        return "second"
    if int_active and ext_active:
        return "extend"
    if int_active and not ext_active:
        return "laptop"
    return "laptop"


def _pick_mirror_mode(int_obj, ext_obj):
    if not int_obj or not ext_obj:
        return "preferred"
    w = int_obj.get("width")
    h = int_obj.get("height")
    if not w or not h:
        return "preferred"
    prefix = f"{w}x{h}@"
    modes = ext_obj.get("availableModes") or []
    matches = [m for m in modes if isinstance(m, str) and m.startswith(prefix)]
    if not matches:
        return "preferred"
    for m in matches:
        if "@60.00" in m or "@59.94" in m:
            return f"{w}x{h}@60"
    return f"{w}x{h}"


def _run_hypr_lua(lua_code):
    try:
        res = subprocess.run(
            ["hyprctl", "eval", lua_code],
            capture_output=True,
            text=True,
            timeout=2,
        )
        return res.returncode == 0 and "ok" in (res.stdout or "").lower()
    except Exception:
        return False


def apply_mode(mode):
    int_mon, ext_mon = get_monitors()
    monitors = _get_monitors_json()
    int_obj = next((m for m in monitors if m.get("name") == int_mon), None)
    ext_obj = next((m for m in monitors if m.get("name") == ext_mon), None)
    lua_code = ""
    fallback_cmds = []
    msg = ""

    if mode == "laptop":
        lua_code = (
            f'hl.monitor({{ output = "{ext_mon}", disabled = true }}) '
            f'hl.monitor({{ output = "{int_mon}", mode = "preferred", position = "auto", scale = 1 }})'
        )
        fallback_cmds = [
            ["hyprctl", "keyword", "monitor", f"{ext_mon},disable"],
            ["hyprctl", "keyword", "monitor", f"{int_mon},preferred,auto,1"],
        ]
        msg = f"PC Screen Only ({int_mon})"
    elif mode == "duplicate":
        ext_mode = _pick_mirror_mode(int_obj, ext_obj)
        lua_code = (
            f'hl.monitor({{ output = "{int_mon}", mode = "preferred", position = "0x0", scale = 1 }}) '
            f'hl.monitor({{ output = "{ext_mon}", mode = "{ext_mode}", position = "auto", scale = 1, mirror = "{int_mon}" }})'
        )
        fallback_cmds = [
            ["hyprctl", "keyword", "monitor", f"{int_mon},preferred,auto,1"],
            ["hyprctl", "keyword", "monitor", f"{ext_mon},{ext_mode},auto,1,mirror,{int_mon}"],
        ]
        msg = f"Duplicate Display ({int_mon} = {ext_mon})"
    elif mode == "extend":
        lua_code = (
            f'hl.monitor({{ output = "{int_mon}", mode = "preferred", position = "0x0", scale = 1 }}) '
            f'hl.monitor({{ output = "{ext_mon}", mode = "preferred", position = "auto-right", scale = 1 }})'
        )
        fallback_cmds = [
            ["hyprctl", "keyword", "monitor", f"{int_mon},preferred,0x0,1"],
            ["hyprctl", "keyword", "monitor", f"{ext_mon},preferred,auto-right,1"],
        ]
        msg = f"Extend Display ({int_mon} + {ext_mon})"
    elif mode == "second":
        lua_code = (
            f'hl.monitor({{ output = "{ext_mon}", mode = "preferred", position = "auto", scale = 1 }}) '
            f'hl.monitor({{ output = "{int_mon}", disabled = true }})'
        )
        fallback_cmds = [
            ["hyprctl", "keyword", "monitor", f"{ext_mon},preferred,auto,1"],
            ["hyprctl", "keyword", "monitor", f"{int_mon},disable"],
        ]
        msg = f"Second Screen Only ({ext_mon})"
    else:
        return

    if not _run_hypr_lua(lua_code):
        for c in fallback_cmds:
            try:
                subprocess.run(
                    c,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=2,
                )
            except Exception:
                pass

    # Quick desktop notification for feedback
    try:
        subprocess.run(
            [
                "notify-send",
                "-a",
                "Display Manager",
                "-u",
                "low",
                "-i",
                "video-display",
                "PROJECT DISPLAY",
                msg,
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
        )
    except Exception:
        pass


if __name__ == "__main__":
    if len(sys.argv) > 1:
        arg = sys.argv[1].lower().strip()
        if arg == "get":
            print(get_current_mode())
        elif arg in ("laptop", "duplicate", "extend", "second"):
            apply_mode(arg)
            print("OK")
    else:
        print(get_current_mode())
