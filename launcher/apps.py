#!/usr/bin/env python3
import configparser
import glob
import hashlib
import json
import math
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.parse
import urllib.request

CACHE_DIR = os.path.expanduser("~/.cache/glyph-shell")
HISTORY_FILE = os.path.join(CACHE_DIR, "launcher_history.json")
QUICKLINKS_FILE = os.path.join(CACHE_DIR, "quicklinks.json")
FAVICON_DIR = os.path.join(CACHE_DIR, "favicons")
HALF_LIFE_DAYS = 7.0


def load_history():
    if not os.path.exists(HISTORY_FILE):
        return {}
    try:
        with open(HISTORY_FILE, "r", encoding="utf-8") as f:
            d = json.load(f)
            return d if isinstance(d, dict) else {}
    except Exception:
        return {}


def compute_frecency(entry, now_ts):
    if not isinstance(entry, dict):
        return 0.0
    base = float(entry.get("frecency", 0.0))
    last_used = float(entry.get("last_used", 0.0))
    if base <= 0.0 or last_used <= 0.0:
        return 0.0
    age_sec = max(0.0, now_ts - last_used)
    age_days = age_sec / 86400.0
    score = base * math.pow(0.5, age_days / HALF_LIFE_DAYS)
    # Short-term recency bump so newly launched items stay effortless to re-open
    if age_sec < 3600:
        score += 4.0
    elif age_sec < 86400:
        score += 2.0
    return round(score, 3)


def record_launch(item_id):
    if not item_id:
        return
    now_ts = time.time()
    hist = load_history()
    prev = hist.get(item_id, {})
    prev_base = float(prev.get("frecency", 0.0)) if isinstance(prev, dict) else 0.0
    prev_ts = float(prev.get("last_used", 0.0)) if isinstance(prev, dict) else 0.0
    prev_count = int(prev.get("count", 0)) if isinstance(prev, dict) else 0

    decayed = 0.0
    if prev_base > 0.0 and prev_ts > 0.0:
        age_days = max(0.0, now_ts - prev_ts) / 86400.0
        decayed = prev_base * math.pow(0.5, age_days / HALF_LIFE_DAYS)

    hist[item_id] = {
        "count": prev_count + 1,
        "last_used": now_ts,
        "frecency": round(decayed + 10.0, 3),
    }

    try:
        os.makedirs(os.path.dirname(HISTORY_FILE), exist_ok=True)
        tmp_path = HISTORY_FILE + ".tmp"
        with open(tmp_path, "w", encoding="utf-8") as f:
            json.dump(hist, f, indent=2)
        os.replace(tmp_path, HISTORY_FILE)
    except Exception:
        pass

ICON_DIRS = [
    os.path.expanduser("~/.local/share/icons/hicolor/256x256/apps"),
    os.path.expanduser("~/.local/share/icons/hicolor/128x128/apps"),
    os.path.expanduser("~/.local/share/icons/hicolor/scalable/apps"),
    os.path.expanduser("~/.local/share/icons/hicolor/64x64/apps"),
    os.path.expanduser("~/.local/share/icons/hicolor/48x48/apps"),
    os.path.expanduser("~/.local/share/icons"),
    "/usr/share/icons/hicolor/256x256/apps",
    "/usr/share/icons/hicolor/128x128/apps",
    "/usr/share/icons/hicolor/scalable/apps",
    "/usr/share/icons/hicolor/64x64/apps",
    "/usr/share/icons/hicolor/48x48/apps",
    "/usr/share/icons/Adwaita/scalable/apps",
    "/usr/share/icons/Adwaita/symbolic/apps",
    "/usr/share/pixmaps",
    "/var/lib/flatpak/exports/share/icons/hicolor/512x512/apps",
    "/var/lib/flatpak/exports/share/icons/hicolor/256x256/apps",
    "/var/lib/flatpak/exports/share/icons/hicolor/128x128/apps",
    "/var/lib/flatpak/exports/share/icons/hicolor/scalable/apps",
    "/var/lib/flatpak/exports/share/icons/hicolor/64x64/apps",
    "/var/lib/flatpak/exports/share/icons/hicolor/48x48/apps",
    os.path.expanduser("~/.local/share/flatpak/exports/share/icons/hicolor/512x512/apps"),
    os.path.expanduser("~/.local/share/flatpak/exports/share/icons/hicolor/256x256/apps"),
    os.path.expanduser("~/.local/share/flatpak/exports/share/icons/hicolor/128x128/apps"),
    os.path.expanduser("~/.local/share/flatpak/exports/share/icons/hicolor/scalable/apps"),
    os.path.expanduser("~/.local/share/flatpak/exports/share/icons/hicolor/64x64/apps"),
    os.path.expanduser("~/.local/share/flatpak/exports/share/icons/hicolor/48x48/apps"),
]

ICON_CACHE = {}


def resolve_icon(icon_name):
    if not icon_name:
        return ""
    if icon_name in ICON_CACHE:
        return ICON_CACHE[icon_name]
    if os.path.isabs(icon_name) and os.path.isfile(icon_name):
        ICON_CACHE[icon_name] = "file://" + icon_name
        return ICON_CACHE[icon_name]

    for d in ICON_DIRS:
        if not os.path.isdir(d):
            continue
        for ext in (".svg", ".png", ".xpm"):
            cand = os.path.join(d, icon_name + ext)
            if os.path.isfile(cand):
                ICON_CACHE[icon_name] = "file://" + cand
                return ICON_CACHE[icon_name]
    ICON_CACHE[icon_name] = ""
    return ""


def shorten_app_name(name):
    short = name.strip()
    replacements = {
        "Bluetooth Manager": "Bluetooth",
        "PulseAudio Volume Control": "Volume",
        "Network Connections": "Network",
        "Disk Usage Analyzer": "Disk Usage",
        "Document Viewer": "Doc Viewer",
        "Image Viewer": "Images",
        "System Monitor": "Monitor",
        "Text Editor": "Editor",
        "Extension Manager": "Extensions",
        "dbeaver-ce": "DBeaver",
    }
    if short in replacements:
        return replacements[short]
    if " - " in short:
        short = short.split(" - ")[0].strip()
    return short


PRIORITY_APPS = [
    "antigravity",
    "zen",
    "spotify",
    "kitty",
    "org.gnome.nautilus",
    "nautilus",
    "dbeaver",
    "blueman",
    "pavucontrol",
    "obsidian",
    "discord",
    "code",
]


def load_apps(history=None, now_ts=None):
    if history is None:
        history = load_history()
    if now_ts is None:
        now_ts = time.time()
    app_dirs = [
        os.path.expanduser("~/.local/share/applications"),
        "/var/lib/flatpak/exports/share/applications",
        "/usr/local/share/applications",
        "/usr/share/applications",
    ]
    seen_names = set()
    apps = []

    for d in app_dirs:
        if not os.path.isdir(d):
            continue
        for fn in sorted(os.listdir(d)):
            if not fn.endswith(".desktop"):
                continue
            path = os.path.join(d, fn)
            try:
                cp = configparser.ConfigParser(interpolation=None, strict=False)
                cp.read(path, encoding="utf-8")
                if "Desktop Entry" not in cp:
                    continue
                entry = cp["Desktop Entry"]
                if entry.get("NoDisplay", "false").lower() == "true":
                    continue
                if entry.get("Hidden", "false").lower() == "true":
                    continue
                if entry.get("Type", "Application") != "Application":
                    continue

                name = entry.get("Name", "").strip()
                exec_cmd = entry.get("Exec", "").strip()
                if not name or not exec_cmd:
                    continue

                clean_exec = re.sub(r"\s+(%[fFuUdDnNickvm]|@@u|@@)", "", exec_cmd).strip()
                key = name.lower()
                if key in seen_names:
                    continue
                seen_names.add(key)

                icon_raw = entry.get("Icon", "").strip()
                icon_url = resolve_icon(icon_raw)
                keywords = entry.get("Keywords", "") + " " + entry.get("Comment", "") + " " + fn[:-8]

                # Priority rank for initial order
                prio = 100
                low_all = (name + " " + fn).lower()
                for idx, p in enumerate(PRIORITY_APPS):
                    if p in low_all:
                        prio = idx
                        break

                item_id = f"app:{key}"
                frec = compute_frecency(history.get(item_id), now_ts)
                apps.append({
                    "id": item_id,
                    "type": "app",
                    "name": shorten_app_name(name),
                    "fullName": name,
                    "subtitle": "APP",
                    "icon": icon_url,
                    "exec": clean_exec,
                    "path": "",
                    "searchKey": f"{name} {shorten_app_name(name)} {keywords}".lower(),
                    "priority": prio,
                    "frecency": frec,
                })
            except Exception:
                continue

    apps.sort(key=lambda x: (-x["frecency"], x["priority"], x["name"].lower()))
    return apps


def load_project_folders(history=None, now_ts=None):
    if history is None:
        history = load_history()
    if now_ts is None:
        now_ts = time.time()
    home = os.path.expanduser("~")
    folder_Svg = "file://" + os.path.expanduser(
        "~/.config/quickshell/DesktopWidgetsApp/assets/folder-dot.svg"
    )

    pinned_paths = [
        (
            "DesktopWidgetsApp",
            os.path.expanduser("~/.config/quickshell/DesktopWidgetsApp"),
        ),
        ("hypr", os.path.expanduser("~/.config/hypr")),
    ]

    skip_dirs = {
        ".cache",
        ".local",
        ".config",
        ".nvm",
        ".npm",
        ".cargo",
        ".rustup",
        ".gemini",
        ".pki",
        ".ssh",
        ".mozilla",
        ".zen",
        ".vscode",
        ".gradle",
        ".m2",
        "Desktop",
        "Public",
        "Templates",
        "Videos",
        "Music",
        "Pictures",
    }

    seen_paths = set()
    folders = []

    def add_folder(display_name, full_path, prio=50):
        real = os.path.realpath(full_path)
        if not os.path.isdir(full_path) or real in seen_paths:
            return
        seen_paths.add(real)
        rel = full_path.replace(home, "~")
        item_id = f"folder:{real}"
        frec = compute_frecency(history.get(item_id), now_ts)
        folders.append({
            "id": item_id,
            "type": "folder",
            "name": display_name,
            "fullName": rel,
            "subtitle": "IDE · FOLDER",
            "icon": folder_Svg,
            "exec": "",
            "path": full_path,
            "searchKey": f"{display_name} {rel} folder project ide repo".lower(),
            "priority": prio,
            "frecency": frec,
        })

    for idx, (pname, ppath) in enumerate(pinned_paths):
        add_folder(pname, ppath, prio=idx)

    # Scan ~/Projects/* first if it exists
    proj_root = os.path.join(home, "Projects")
    if os.path.isdir(proj_root):
        for entry in sorted(os.listdir(proj_root)):
            if entry.startswith("."):
                continue
            p = os.path.join(proj_root, entry)
            if os.path.isdir(p):
                add_folder(entry, p, prio=10)
                # Also check 1 level deeper inside ~/Projects/<group>/<repo>
                for sub in sorted(os.listdir(p)):
                    if sub.startswith("."):
                        continue
                    sp = os.path.join(p, sub)
                    if os.path.isdir(sp) and os.path.isdir(os.path.join(sp, ".git")):
                        add_folder(sub, sp, prio=12)

    # Scan top-level directories in ~/
    for entry in sorted(os.listdir(home)):
        if entry.startswith(".") or entry in skip_dirs:
            continue
        p = os.path.join(home, entry)
        if os.path.isdir(p):
            is_git = os.path.isdir(os.path.join(p, ".git"))
            add_folder(entry, p, prio=15 if is_git else 30)

    folders.sort(key=lambda x: (-x["frecency"], x["priority"], x["name"].lower()))
    return folders


def _normalize_url(raw_url):
    u = (raw_url or "").strip()
    if not u:
        return ""
    if not re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*://", u):
        u = "https://" + u
    return u


def _load_raw_quicklinks():
    if not os.path.exists(QUICKLINKS_FILE):
        return []
    try:
        with open(QUICKLINKS_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, list) else []
    except Exception:
        return []


def _save_raw_quicklinks(items):
    os.makedirs(CACHE_DIR, exist_ok=True)
    tmp = QUICKLINKS_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(items, f, indent=2, ensure_ascii=False)
    os.replace(tmp, QUICKLINKS_FILE)


def _favicon_path_for(url):
    try:
        host = urllib.parse.urlparse(url).hostname or ""
    except Exception:
        host = ""
    if not host:
        return ""
    h = hashlib.md5(host.lower().encode("utf-8")).hexdigest()[:12]
    for ext in (".png", ".svg"):
        p = os.path.join(FAVICON_DIR, f"{h}{ext}")
        if os.path.isfile(p) and os.path.getsize(p) > 80:
            return p
    return os.path.join(FAVICON_DIR, f"{h}.png")


def _try_save_icon_bytes(raw, base_path_no_ext):
    if not raw or len(raw) < 64:
        return ""
    head = raw[:256].lstrip().lower()
    if head.startswith((b"<!doctype", b"<html", b"<?xml")) and b"<svg" not in raw[:512].lower():
        return ""
    if b"<svg" in raw[:512].lower():
        svg_path = base_path_no_ext + ".svg"
        with open(svg_path, "wb") as f:
            f.write(raw)
        return svg_path
    try:
        import io
        from PIL import Image
        with Image.open(io.BytesIO(raw)) as im:
            im = im.convert("RGBA")
            png_path = base_path_no_ext + ".png"
            im.save(png_path, "PNG")
            return png_path
    except Exception:
        return ""


def _fetch_favicon(url):
    try:
        parsed = urllib.parse.urlparse(url)
        host = parsed.hostname or ""
    except Exception:
        return ""
    if not host:
        return ""
    os.makedirs(FAVICON_DIR, exist_ok=True)
    h = hashlib.md5(host.lower().encode("utf-8")).hexdigest()[:12]
    base_no_ext = os.path.join(FAVICON_DIR, h)
    for ext in (".png", ".svg"):
        existing = base_no_ext + ext
        if os.path.isfile(existing) and os.path.getsize(existing) > 80:
            return existing

    candidates = []
    origin = f"{parsed.scheme or 'https'}://{parsed.netloc}"

    # 1. Inspect site HTML <link rel="*icon*"> directly (handles private/company domains)
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=3.0) as resp:
            html = resp.read(65536).decode("utf-8", errors="ignore")
        for tag in re.findall(r"<link[^>]+rel=[\"'][^\"']*icon[^\"']*[\"'][^>]*>", html, flags=re.IGNORECASE):
            m = re.search(r"href=[\"']([^\"']+)[\"']", tag, flags=re.IGNORECASE)
            if m:
                candidates.append(urllib.parse.urljoin(url, m.group(1).strip()))
    except Exception:
        pass

    # 2. Direct /favicon.ico fallback
    candidates.append(origin + "/favicon.ico")

    # 3. Google S2 high-res fallback for public sites
    if host not in ("localhost", "127.0.0.1"):
        candidates.append(f"https://www.google.com/s2/favicons?sz=128&domain={urllib.parse.quote(host)}")

    seen = set()
    for cand in candidates:
        if not cand or cand in seen:
            continue
        seen.add(cand)
        try:
            req = urllib.request.Request(cand, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=3.0) as resp:
                raw = resp.read(524288)
            saved = _try_save_icon_bytes(raw, base_no_ext)
            if saved:
                return saved
        except Exception:
            continue
    return ""


def load_quicklinks(history=None, now_ts=None):
    if history is None:
        history = load_history()
    if now_ts is None:
        now_ts = time.time()
    fallback_svg = "file://" + os.path.expanduser(
        "~/.config/quickshell/DesktopWidgetsApp/assets/link-dot.svg"
    )
    out = []
    for idx, entry in enumerate(_load_raw_quicklinks()):
        if not isinstance(entry, dict):
            continue
        name = (entry.get("name") or "").strip()
        url = _normalize_url(entry.get("url") or "")
        if not name or not url:
            continue
        lid = entry.get("id") or f"link:{hashlib.md5((name + url).encode('utf-8')).hexdigest()[:10]}"
        fav_path = _favicon_path_for(url)
        icon_url = ("file://" + fav_path) if (fav_path and os.path.isfile(fav_path) and os.path.getsize(fav_path) > 100) else fallback_svg
        host = (urllib.parse.urlparse(url).hostname or url).replace("www.", "")
        frec = compute_frecency(history.get(lid), now_ts)
        out.append({
            "id": lid,
            "type": "link",
            "name": name,
            "fullName": host,
            "subtitle": "QUICKLINK",
            "icon": icon_url,
            "exec": "",
            "path": "",
            "url": url,
            "searchKey": f"{name} {host} {url} link web browser brave bookmark quicklink".lower(),
            "priority": 20 + idx,
            "frecency": frec,
        })
    out.sort(key=lambda x: (-x["frecency"], x["priority"], x["name"].lower()))
    return out


def add_quicklink(name, raw_url):
    clean_name = (name or "").strip()
    url = _normalize_url(raw_url)
    if not clean_name or not url:
        return {"ok": False, "error": "Name and URL are required"}
    lid = f"link:{hashlib.md5((clean_name.lower() + '|' + url.lower()).encode('utf-8')).hexdigest()[:10]}"
    items = _load_raw_quicklinks()
    items = [it for it in items if not (isinstance(it, dict) and it.get("id") == lid)]
    items.append({"id": lid, "name": clean_name, "url": url})
    _save_raw_quicklinks(items)
    _fetch_favicon(url)
    return {"ok": True, "id": lid, "name": clean_name, "url": url}


def remove_quicklink(lid):
    if not lid:
        return {"ok": False}
    items = [it for it in _load_raw_quicklinks() if not (isinstance(it, dict) and it.get("id") == lid)]
    _save_raw_quicklinks(items)
    return {"ok": True, "id": lid}


def _find_brave_client():
    try:
        out = subprocess.check_output(["hyprctl", "clients", "-j"], stderr=subprocess.DEVNULL, timeout=2).decode("utf-8", errors="ignore")
        clients = json.loads(out)
        brave_clients = [c for c in clients if "brave" in (c.get("class") or "").lower()]
        if not brave_clients:
            return None
        # Prefer normal workspace windows over special/hidden ones
        normal = [c for c in brave_clients if (c.get("workspace") or {}).get("id", 0) > 0]
        return normal[0] if normal else brave_clients[0]
    except Exception:
        return None


def _focus_window(addr):
    if not addr:
        return
    res = subprocess.run(
        ["hyprctl", "dispatch", f"hl.dsp.focus({{ window = 'address:{addr}' }})"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        timeout=2,
    )
    if res.returncode != 0 or "ok" not in (res.stdout or "").lower():
        subprocess.run(
            ["hyprctl", "dispatch", "focuswindow", f"address:{addr}"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
        )


def open_quicklink(raw_url, item_id=""):
    url = _normalize_url(raw_url)
    if not url:
        return
    if item_id:
        record_launch(item_id)

    brave_bin = shutil.which("brave-browser") or shutil.which("brave") or "xdg-open"
    existing = _find_brave_client()
    if existing:
        # Open as a new tab in the running Brave instance and focus its window/workspace
        cmd = [brave_bin, "--new-tab", url] if "brave" in os.path.basename(brave_bin) else [brave_bin, url]
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        _focus_window(existing.get("address", ""))
    else:
        subprocess.Popen([brave_bin, url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "list":
        now_ts = time.time()
        hist = load_history()
        items = load_apps(hist, now_ts) + load_quicklinks(hist, now_ts) + load_project_folders(hist, now_ts)
        print(json.dumps(items))
    elif cmd == "open-folder" and len(sys.argv) > 2:
        folder_path = sys.argv[2]
        record_launch(f"folder:{os.path.realpath(folder_path)}")
        ide_bin = "/opt/antigravity/antigravity-ide"
        if not os.path.exists(ide_bin):
            ide_bin = "antigravity"
        subprocess.Popen(
            [ide_bin, folder_path],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    elif cmd == "open-link" and len(sys.argv) > 2:
        url_arg = sys.argv[2]
        lid_arg = sys.argv[3] if len(sys.argv) > 3 else ""
        open_quicklink(url_arg, lid_arg)
    elif cmd == "add-link" and len(sys.argv) > 3:
        print(json.dumps(add_quicklink(sys.argv[2], sys.argv[3])))
    elif cmd == "remove-link" and len(sys.argv) > 2:
        print(json.dumps(remove_quicklink(sys.argv[2])))
    elif cmd == "run-app" and len(sys.argv) > 2:
        exec_str = sys.argv[2]
        item_id = sys.argv[3] if len(sys.argv) > 3 else f"app:{exec_str.lower()}"
        record_launch(item_id)
        subprocess.Popen(
            ["bash", "-c", exec_str],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
