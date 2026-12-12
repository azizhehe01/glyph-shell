#!/usr/bin/env python3
"""
glyph-shell System Update Checker (Fedora DNF + Flatpak)
Lightweight 24-hour cached checker for Notch & Sidebar badges and Glyph Settings.
"""
import json
import os
import shutil
import subprocess
import sys
import time

CACHE_DIR = os.path.expanduser("~/.cache/glyph-shell")
CACHE_FILE = os.path.join(CACHE_DIR, "updates_cache.json")
CACHE_TTL_SEC = 86400  # 24 hours


def _check_dnf():
    pkgs = []
    dnf_bin = shutil.which("dnf") or shutil.which("dnf5")
    if not dnf_bin:
        return pkgs
    try:
        proc = subprocess.run(
            [dnf_bin, "check-upgrade", "--quiet", "--refresh=0"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=25,
        )
        # If --refresh=0 isn't supported, retry plain check-upgrade
        if proc.returncode not in (0, 100):
            proc = subprocess.run(
                [dnf_bin, "check-upgrade", "--quiet"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=35,
            )
        if proc.returncode == 100 and proc.stdout:
            for line in proc.stdout.splitlines():
                s = line.strip()
                if not s:
                    continue
                low = s.lower()
                if low.startswith(("obsoleting", "security:", "updating", "last metadata")):
                    break
                parts = s.split()
                if len(parts) >= 2 and not parts[0].startswith("-"):
                    name = parts[0].rsplit(".", 1)[0]
                    ver = parts[1]
                    pkgs.append({"name": name, "version": ver, "source": "dnf"})
    except Exception:
        pass
    return pkgs


def _check_flatpak():
    pkgs = []
    fp_bin = shutil.which("flatpak")
    if not fp_bin:
        return pkgs
    try:
        proc = subprocess.run(
            [fp_bin, "remote-ls", "--updates", "--columns=application,name,version"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=25,
        )
        if proc.returncode == 0 and proc.stdout:
            for line in proc.stdout.splitlines():
                s = line.strip()
                if not s:
                    continue
                parts = s.split("\t")
                app_id = parts[0].strip() if len(parts) > 0 else ""
                name = parts[1].strip() if len(parts) > 1 and parts[1].strip() else app_id
                ver = parts[2].strip() if len(parts) > 2 else ""
                if app_id:
                    pkgs.append({"name": name, "version": ver, "source": "flatpak", "id": app_id})
    except Exception:
        pass
    return pkgs


def load_cache():
    if not os.path.exists(CACHE_FILE):
        return None
    try:
        with open(CACHE_FILE, "r", encoding="utf-8") as f:
            d = json.load(f)
            return d if isinstance(d, dict) else None
    except Exception:
        return None


def save_cache(data):
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        tmp = CACHE_FILE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
        os.replace(tmp, CACHE_FILE)
    except Exception:
        pass


def get_updates(force_refresh=False):
    now = time.time()
    cached = load_cache()
    if not force_refresh and cached:
        ts = float(cached.get("timestamp", 0))
        if (now - ts) < CACHE_TTL_SEC:
            return cached

    dnf_pkgs = _check_dnf()
    fp_pkgs = _check_flatpak()
    all_pkgs = dnf_pkgs + fp_pkgs
    data = {
        "total": len(all_pkgs),
        "dnf_count": len(dnf_pkgs),
        "flatpak_count": len(fp_pkgs),
        "timestamp": now,
        "updated_at": time.strftime("%H:%M"),
        "packages": all_pkgs,
    }
    save_cache(data)
    return data


def launch_upgrade():
    script_path = os.path.abspath(__file__)
    shell_cmd = (
        "echo '=== DNF SYSTEM UPGRADE ==='; "
        "sudo dnf upgrade; "
        "echo ''; echo '=== FLATPAK UPDATE ==='; "
        "flatpak update; "
        f"python3 '{script_path}' refresh >/dev/null 2>&1; "
        "qs -p ~/.config/quickshell/DesktopWidgetsApp ipc call updates reload >/dev/null 2>&1 || true; "
        "echo ''; read -p 'Selesai! Tekan Enter untuk menutup...'"
    )
    term = shutil.which("kitty")
    if term:
        subprocess.Popen(
            [term, "--title", "System Update", "bash", "-c", shell_cmd],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "refresh":
        print(json.dumps(get_updates(force_refresh=True)))
    elif cmd == "upgrade":
        launch_upgrade()
        print(json.dumps({"launched": True}))
    else:
        print(json.dumps(get_updates(force_refresh=False)))
