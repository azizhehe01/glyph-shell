#!/usr/bin/env python3
"""
glyph-shell Hyprland Settings Backend
Live previews via `hyprctl keyword` and safely persists changes to
DesktopWidgetsApp/hypr/decorations.lua & animations.lua (validated with luac -p).
"""
import json
import os
import re
import shutil
import subprocess
import sys

SHELL_DIR = os.path.expanduser("~/.config/quickshell/DesktopWidgetsApp")
DECOR_FILE = os.path.join(SHELL_DIR, "hypr", "decorations.lua")
ANIM_FILE = os.path.join(SHELL_DIR, "hypr", "animations.lua")
GAMEMODE_STATE = os.path.expanduser("~/.cache/glyph-shell/gamemode-enabled")
GAMEMODE_SCRIPT = os.path.expanduser("~/.config/hypr/scripts/gamemode.sh")
SHELL_PREFS_FILE = os.path.expanduser("~/.cache/glyph-shell/shell_settings.json")

SHELL_DEFAULTS = {
    "notch_auto_hide": "any_window",
    "volume_timeout_ms": 1000,
    "brightness_timeout_ms": 1000,
}
VALID_AUTO_HIDE = {"any_window", "not_antigravity", "antigravity", "never"}

DEFAULTS = {
    "inactive_opacity": 0.30,
    "active_opacity": 1.00,
    "rounding": 10,
    "dim_inactive": True,
    "dim_strength": 0.18,
    "blur_enabled": True,
    "blur_size": 10,
    "blur_passes": 3,
    "animations_enabled": True,
}

HYPR_KEYWORDS = {
    "inactive_opacity": "decoration:inactive_opacity",
    "active_opacity": "decoration:active_opacity",
    "rounding": "decoration:rounding",
    "dim_inactive": "decoration:dim_inactive",
    "dim_strength": "decoration:dim_strength",
    "blur_enabled": "decoration:blur:enabled",
    "blur_size": "decoration:blur:size",
    "blur_passes": "decoration:blur:passes",
    "animations_enabled": "animations:enabled",
}


def _read_text(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read()
    except Exception:
        return ""


def _extract_float(text, pattern, default):
    m = re.search(pattern, text)
    if m:
        try:
            return float(m.group(1))
        except Exception:
            pass
    return default


def _extract_int(text, pattern, default):
    m = re.search(pattern, text)
    if m:
        try:
            return int(float(m.group(1)))
        except Exception:
            pass
    return default


def _extract_bool(text, pattern, default):
    m = re.search(pattern, text)
    if m:
        return m.group(1).lower() == "true"
    return default


def _load_shell_prefs():
    prefs = dict(SHELL_DEFAULTS)
    if os.path.exists(SHELL_PREFS_FILE):
        try:
            with open(SHELL_PREFS_FILE, "r", encoding="utf-8") as f:
                raw = json.load(f)
            if isinstance(raw, dict):
                ah = str(raw.get("notch_auto_hide", prefs["notch_auto_hide"]))
                if ah in VALID_AUTO_HIDE:
                    prefs["notch_auto_hide"] = ah
                if "volume_timeout_ms" in raw:
                    prefs["volume_timeout_ms"] = max(600, min(3000, int(raw["volume_timeout_ms"])))
                if "brightness_timeout_ms" in raw:
                    prefs["brightness_timeout_ms"] = max(600, min(3000, int(raw["brightness_timeout_ms"])))
        except Exception:
            pass
    return prefs


def _save_shell_prefs(prefs):
    try:
        os.makedirs(os.path.dirname(SHELL_PREFS_FILE), exist_ok=True)
        tmp = SHELL_PREFS_FILE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(prefs, f, indent=2)
        os.replace(tmp, SHELL_PREFS_FILE)
    except Exception:
        pass


def get_settings():
    decor = _read_text(DECOR_FILE)
    anim = _read_text(ANIM_FILE)

    blur_block = ""
    bm = re.search(r"blur\s*=\s*\{([^}]*)\}", decor, flags=re.DOTALL)
    if bm:
        blur_block = bm.group(1)

    sh = _load_shell_prefs()
    return {
        "inactive_opacity": round(_extract_float(decor, r"inactive_opacity\s*=\s*([0-9.]+)", DEFAULTS["inactive_opacity"]), 2),
        "active_opacity": round(_extract_float(decor, r"active_opacity\s*=\s*([0-9.]+)", DEFAULTS["active_opacity"]), 2),
        "rounding": _extract_int(decor, r"\brounding\s*=\s*(\d+)", DEFAULTS["rounding"]),
        "dim_inactive": _extract_bool(decor, r"dim_inactive\s*=\s*(true|false)", DEFAULTS["dim_inactive"]),
        "dim_strength": round(_extract_float(decor, r"dim_strength\s*=\s*([0-9.]+)", DEFAULTS["dim_strength"]), 2),
        "blur_enabled": _extract_bool(blur_block, r"enabled\s*=\s*(true|false)", DEFAULTS["blur_enabled"]),
        "blur_size": _extract_int(blur_block, r"size\s*=\s*(\d+)", DEFAULTS["blur_size"]),
        "blur_passes": _extract_int(blur_block, r"passes\s*=\s*(\d+)", DEFAULTS["blur_passes"]),
        "animations_enabled": _extract_bool(anim, r"animations\s*=\s*\{\s*enabled\s*=\s*(true|false)", DEFAULTS["animations_enabled"]),
        "gamemode": os.path.exists(GAMEMODE_STATE),
        "notch_auto_hide": sh["notch_auto_hide"],
        "volume_timeout_ms": sh["volume_timeout_ms"],
        "brightness_timeout_ms": sh["brightness_timeout_ms"],
    }


def _coerce_value(key, raw_val):
    if key in ("dim_inactive", "blur_enabled", "animations_enabled"):
        b = str(raw_val).strip().lower() in ("1", "true", "yes", "on")
        return b, ("true" if b else "false"), ("true" if b else "false")
    if key in ("rounding", "blur_size", "blur_passes"):
        iv = int(round(float(raw_val)))
        if key == "rounding":
            iv = max(0, min(24, iv))
        elif key == "blur_size":
            iv = max(1, min(20, iv))
        elif key == "blur_passes":
            iv = max(1, min(5, iv))
        return iv, str(iv), str(iv)
    fv = float(raw_val)
    if key == "inactive_opacity":
        fv = max(0.20, min(1.00, fv))
    elif key == "active_opacity":
        fv = max(0.50, min(1.00, fv))
    elif key == "dim_strength":
        fv = max(0.00, min(0.50, fv))
    s = f"{fv:.2f}"
    return fv, s, s


def apply_hypr_keyword(key, hypr_val):
    kw = HYPR_KEYWORDS.get(key)
    if not kw or not shutil.which("hyprctl"):
        return
    try:
        subprocess.run(
            ["hyprctl", "keyword", kw, hypr_val],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
        )
    except Exception:
        pass


def _safe_write_lua(path, new_text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(new_text)
    luac = shutil.which("luac")
    if luac:
        chk = subprocess.run([luac, "-p", tmp], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if chk.returncode != 0:
            os.remove(tmp)
            return False
    os.replace(tmp, path)
    return True


def persist_setting(key, lua_val):
    if key == "animations_enabled":
        txt = _read_text(ANIM_FILE)
        new_txt, n = re.subn(
            r"(animations\s*=\s*\{\s*enabled\s*=\s*)(true|false)",
            rf"\g<1>{lua_val}",
            txt,
            count=1,
        )
        if n > 0:
            _safe_write_lua(ANIM_FILE, new_txt)
        return

    txt = _read_text(DECOR_FILE)
    if key in ("blur_enabled", "blur_size", "blur_passes"):
        sub_key = key.split("_", 1)[1]  # enabled / size / passes

        def _repl_blur(match):
            block = match.group(0)
            return re.sub(
                rf"(\b{sub_key}\s*=\s*)([^\s,}}]+)",
                rf"\g<1>{lua_val}",
                block,
                count=1,
            )

        new_txt, n = re.subn(r"blur\s*=\s*\{[^}]*\}", _repl_blur, txt, count=1, flags=re.DOTALL)
        if n > 0:
            _safe_write_lua(DECOR_FILE, new_txt)
        return

    new_txt, n = re.subn(
        rf"(\b{key}\s*=\s*)([^\s,}}]+)",
        rf"\g<1>{lua_val}",
        txt,
        count=1,
    )
    if n > 0:
        _safe_write_lua(DECOR_FILE, new_txt)


def reset_defaults():
    for k, v in DEFAULTS.items():
        _, hypr_val, lua_val = _coerce_value(k, v)
        persist_setting(k, lua_val)
        apply_hypr_keyword(k, hypr_val)
    if os.path.exists(GAMEMODE_STATE):
        try:
            os.remove(GAMEMODE_STATE)
        except Exception:
            pass
    if shutil.which("hyprctl"):
        subprocess.run(["hyprctl", "reload"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)
    return get_settings()


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "get"
    if cmd == "get":
        print(json.dumps(get_settings()))
    elif cmd == "preview" and len(sys.argv) >= 4:
        k, raw_v = sys.argv[2], sys.argv[3]
        if k in HYPR_KEYWORDS:
            _, hypr_v, _ = _coerce_value(k, raw_v)
            apply_hypr_keyword(k, hypr_v)
        print(json.dumps({"ok": True}))
    elif cmd == "set" and len(sys.argv) >= 4:
        k, raw_v = sys.argv[2], sys.argv[3]
        if k in HYPR_KEYWORDS:
            _, hypr_v, lua_v = _coerce_value(k, raw_v)
            apply_hypr_keyword(k, hypr_v)
            persist_setting(k, lua_v)
        print(json.dumps(get_settings()))
    elif cmd == "set-shell" and len(sys.argv) >= 4:
        k, raw_v = sys.argv[2], sys.argv[3]
        prefs = _load_shell_prefs()
        if k == "notch_auto_hide" and raw_v in VALID_AUTO_HIDE:
            prefs["notch_auto_hide"] = raw_v
        elif k in ("volume_timeout_ms", "brightness_timeout_ms"):
            try:
                prefs[k] = max(600, min(3000, int(round(float(raw_v)))))
            except Exception:
                pass
        _save_shell_prefs(prefs)
        print(json.dumps(get_settings()))
    elif cmd == "gamemode":
        if os.path.exists(GAMEMODE_SCRIPT):
            subprocess.run([GAMEMODE_SCRIPT], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=4)
        print(json.dumps(get_settings()))
    elif cmd == "reset":
        print(json.dumps(reset_defaults()))
    else:
        print(json.dumps(get_settings()))
