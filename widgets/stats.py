#!/usr/bin/env python3
import configparser
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import time
import urllib.parse
import urllib.request
from PIL import Image

cache_file = "/tmp/glyph_desktop_widgets_cache.json"
lyrics_cache_file = "/tmp/glyph_desktop_lyrics_cache_v2.json"
now = time.time()
data = {}

# 0. Universal Wallpaper Detection (glyph-shell, awww, swww, waypaper, hyprpaper)
def detect_active_wallpaper():
    for wp_cache in (
        os.path.expanduser("~/.cache/glyph-shell/current_wallpaper"),
    ):
        if os.path.exists(wp_cache):
            try:
                with open(wp_cache, "r") as f:
                    p = f.read().strip()
                    if p and os.path.exists(p):
                        return p
            except Exception:
                pass

    for daemon_cmd in ("awww", "swww"):
        if shutil.which(daemon_cmd):
            try:
                out = subprocess.check_output(
                    [daemon_cmd, "query"], stderr=subprocess.DEVNULL, timeout=1
                ).decode("utf-8", errors="ignore")
                m = re.search(r"image:\s*(.+)$", out, flags=re.MULTILINE)
                if m:
                    p = m.group(1).strip()
                    if p and os.path.exists(p):
                        return p
            except Exception:
                pass

    waypaper_cfg = os.path.expanduser("~/.config/waypaper/config.ini")
    if os.path.exists(waypaper_cfg):
        try:
            cp = configparser.ConfigParser()
            cp.read(waypaper_cfg)
            if "Settings" in cp and "wallpaper" in cp["Settings"]:
                p = os.path.expanduser(cp["Settings"]["wallpaper"].strip())
                if p and os.path.exists(p):
                    return p
        except Exception:
            pass

    return ""

cache_dir = os.path.expanduser("~/.cache/glyph-shell")
blurred_wp = os.path.join(cache_dir, "blurred_wallpaper.png")
raw_wp = detect_active_wallpaper()

custom_blurred_wp = ""
if raw_wp:
    src_sig = f"{raw_wp}:{int(os.path.getmtime(raw_wp))}:v5"
    wp_hash = hashlib.md5(src_sig.encode("utf-8")).hexdigest()[:10]
    custom_blurred_wp = f"/tmp/glyph_widget_frost_{wp_hash}.jpg"

    if not os.path.exists(custom_blurred_wp):
        try:
            for old_f in glob.glob("/tmp/glyph_widget_frost_*.jpg"):
                try:
                    os.remove(old_f)
                except Exception:
                    pass

            subprocess.run(
                [
                    "magick",
                    raw_wp,
                    "-resize", "1920x1080^",
                    "-gravity", "center",
                    "-extent", "1920x1080",
                    "-blur", "0x16",
                    custom_blurred_wp,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=4,
            )
        except Exception:
            pass

if custom_blurred_wp and os.path.exists(custom_blurred_wp):
    data["wallpaper"] = custom_blurred_wp
elif os.path.exists(blurred_wp):
    data["wallpaper"] = blurred_wp
else:
    data["wallpaper"] = raw_wp


def compute_widget_luminances(wp_path):
    """Computes cached per-widget relative luminance (0..1) behind Clock, Weather, and System Monitor."""
    lum_cache_file = "/tmp/glyph_widget_lum_cache_v2.json"
    ascii_state_file = os.path.join(cache_dir, "ascii_state.json")

    src_key = ""
    hex_override = None
    sample_img = wp_path

    # Respect live ASCII wallpaper mode if enabled
    if os.path.exists(ascii_state_file):
        try:
            with open(ascii_state_file, "r") as f:
                astate = json.load(f)
            if astate.get("enabled"):
                preset = astate.get("preset", "")
                bg_hex = str(astate.get("bg_color", "#07080A")).strip()
                if preset == "jolenta-orb":
                    jolenta_path = os.path.expanduser(
                        "~/.config/quickshell/DesktopWidgetsApp/wallpaper/jolenta_16x9.png"
                    )
                    if os.path.isfile(jolenta_path):
                        sample_img = jolenta_path
                        src_key = f"ascii:jolenta:{int(os.path.getmtime(jolenta_path))}"
                if not src_key:
                    hex_override = bg_hex
                    src_key = f"ascii:hex:{bg_hex}"
        except Exception:
            pass

    if not src_key and sample_img and os.path.isfile(sample_img):
        try:
            src_key = f"img:{sample_img}:{int(os.path.getmtime(sample_img))}"
        except Exception:
            src_key = f"img:{sample_img}"

    # Fast cache hit (0 image I/O on repeated polls)
    if src_key and os.path.exists(lum_cache_file):
        try:
            with open(lum_cache_file, "r") as f:
                cached = json.load(f)
            if cached.get("key") == src_key and isinstance(cached.get("lums"), dict):
                return cached["lums"]
        except Exception:
            pass

    # Normalized boxes (x0, y0, x1, y1) matching each card's exact position on 1920x1080
    regions = {
        "clock": (0.017, 0.067, 0.140, 0.218),
        "weather": (0.146, 0.067, 0.244, 0.218),
        "sysmon": (0.110, 0.630, 0.244, 0.900),
    }
    lums = {"clock": 0.15, "weather": 0.15, "sysmon": 0.15}

    try:
        if hex_override and re.match(r"^#[0-9A-Fa-f]{6}$", hex_override):
            r = int(hex_override[1:3], 16)
            g = int(hex_override[3:5], 16)
            b = int(hex_override[5:7], 16)
            v = round((0.299 * r + 0.587 * g + 0.114 * b) / 255.0, 4)
            lums = {"clock": v, "weather": v, "sysmon": v}
        elif sample_img and os.path.isfile(sample_img):
            with Image.open(sample_img) as im:
                im_rgb = im.convert("RGB")
                w, h = im_rgb.size
                for name, (fx0, fy0, fx1, fy1) in regions.items():
                    x0 = int(w * fx0)
                    x1 = max(x0 + 1, int(w * fx1))
                    y0 = int(h * fy0)
                    y1 = max(y0 + 1, int(h * fy1))
                    crop = im_rgb.crop((x0, y0, x1, y1)).resize((1, 1), Image.Resampling.BILINEAR)
                    r, g, b = crop.getpixel((0, 0))
                    lums[name] = round((0.299 * r + 0.587 * g + 0.114 * b) / 255.0, 4)
    except Exception:
        pass

    if src_key:
        try:
            with open(lum_cache_file, "w") as f:
                json.dump({"key": src_key, "lums": lums}, f)
        except Exception:
            pass
    return lums


widget_lums = compute_widget_luminances(data.get("wallpaper", ""))
data["clock_lum"] = round(widget_lums["clock"], 3)
data["clock_light"] = widget_lums["clock"] > 0.56
data["weather_lum"] = round(widget_lums["weather"], 3)
data["weather_light"] = widget_lums["weather"] > 0.56
data["sysmon_lum"] = round(widget_lums["sysmon"], 3)
data["sysmon_light"] = widget_lums["sysmon"] > 0.56

# 1. Disk usage
try:
    root = shutil.disk_usage('/')
    data["root_used"] = f"{root.used / (1024**3):.1f} GB"
    data["root_total"] = f"{root.total / (1024**3):.1f} GB"
    data["root_pct"] = round((root.used / root.total) * 100)
except Exception:
    data["root_used"] = "114.7 GB"
    data["root_total"] = "712.8 GB"
    data["root_pct"] = 16

try:
    home = shutil.disk_usage(os.path.expanduser('~'))
    data["home_used"] = f"{home.used / (1024**3):.1f} GB"
    data["home_total"] = f"{home.total / (1024**3):.1f} GB"
    data["home_pct"] = round((home.used / home.total) * 100)
except Exception:
    data["home_used"] = "114.7 GB"
    data["home_total"] = "712.8 GB"
    data["home_pct"] = 16

# 1b. CPU usage (/proc/stat delta, zero-sleep) & CPU package temperature
data["cpu_pct"] = 0
data["cpu_temp"] = "--°C"
try:
    cpu_state_file = "/tmp/glyph_cpu_prev.json"
    with open("/proc/stat", "r") as f:
        parts = f.readline().split()
    if parts and parts[0] == "cpu":
        vals = [int(x) for x in parts[1:]]
        idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
        total = sum(vals)
        prev_total, prev_idle = 0, 0
        if os.path.exists(cpu_state_file):
            try:
                with open(cpu_state_file, "r") as pf:
                    pd = json.load(pf)
                    prev_total = int(pd.get("total", 0))
                    prev_idle = int(pd.get("idle", 0))
            except Exception:
                pass
        with open(cpu_state_file, "w") as pf:
            json.dump({"total": total, "idle": idle}, pf)
        dt = total - prev_total
        di = idle - prev_idle
        if prev_total > 0 and dt > 0:
            data["cpu_pct"] = max(0, min(100, round(100.0 * (dt - di) / dt)))
except Exception:
    pass

try:
    temp_val = None
    for hw in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
        name_p = os.path.join(hw, "name")
        t_p = os.path.join(hw, "temp1_input")
        if os.path.exists(name_p) and os.path.exists(t_p):
            with open(name_p, "r") as f:
                nm = f.read().strip().lower()
            if nm in ("coretemp", "k10temp", "zenpower"):
                with open(t_p, "r") as f:
                    temp_val = int(f.read().strip())
                break
    if temp_val is None:
        for tz in sorted(glob.glob("/sys/class/thermal/thermal_zone*")):
            tp_p = os.path.join(tz, "type")
            tv_p = os.path.join(tz, "temp")
            if os.path.exists(tp_p) and os.path.exists(tv_p):
                with open(tp_p, "r") as f:
                    tt = f.read().strip().lower()
                if "pkg_temp" in tt or "cpu" in tt:
                    with open(tv_p, "r") as f:
                        temp_val = int(f.read().strip())
                    break
    if temp_val is not None and temp_val > 0:
        data["cpu_temp"] = f"{round(temp_val / 1000.0)}°C"
except Exception:
    pass

# 1c. RAM / Memory usage (/proc/meminfo)
data["ram_pct"] = 35
data["ram_used"] = "5.6G"
try:
    mem_total = 0
    mem_avail = 0
    with open("/proc/meminfo", "r") as f:
        for line in f:
            if line.startswith("MemTotal:"):
                mem_total = int(line.split()[1])
            elif line.startswith("MemAvailable:"):
                mem_avail = int(line.split()[1])
    if mem_total > 0:
        used_kb = max(0, mem_total - mem_avail)
        data["ram_pct"] = round((used_kb / mem_total) * 100)
        data["ram_used"] = f"{used_kb / (1024**2):.1f}G"
except Exception:
    pass

# 2. Battery
data["battery_pct"] = 100
data["battery_status"] = "Full"
try:
    if os.path.exists('/sys/class/power_supply'):
        bats = [b for b in os.listdir('/sys/class/power_supply') if b.startswith('BAT')]
        if bats:
            bat_name = bats[0]
            with open(f'/sys/class/power_supply/{bat_name}/capacity', 'r') as f:
                data["battery_pct"] = int(f.read().strip())
            with open(f'/sys/class/power_supply/{bat_name}/status', 'r') as f:
                data["battery_status"] = f.read().strip()
except Exception:
    pass

# 3. Trash size
trash_dir = os.path.expanduser('~/.local/share/Trash')
trash_bytes = 0
if os.path.exists(trash_dir):
    try:
        for dirpath, dirnames, filenames in os.walk(trash_dir):
            for f in filenames:
                fp = os.path.join(dirpath, f)
                if not os.path.islink(fp):
                    trash_bytes += os.path.getsize(fp)
    except Exception:
        pass

if trash_bytes > 1024**3:
    data["trash_size"] = f"{trash_bytes / (1024**3):.1f} GB"
else:
    data["trash_size"] = f"{int(trash_bytes / (1024**2))} MB"

# 4. Weather (cached for 15 minutes)
cached_weather = {}
if os.path.exists(cache_file):
    try:
        with open(cache_file, 'r') as f:
            cached_weather = json.load(f)
    except Exception:
        pass

if "weather_time" in cached_weather and (now - cached_weather["weather_time"] < 900):
    data["weather_temp"] = cached_weather.get("weather_temp", "28°C")
    data["weather_condition"] = cached_weather.get("weather_condition", "🌦️")
else:
    try:
        req = urllib.request.Request("https://wttr.in/?format=%c+%t", headers={"User-Agent": "curl/7.68.0"})
        with urllib.request.urlopen(req, timeout=3) as resp:
            raw = resp.read().decode('utf-8').strip()
            parts = raw.split()
            if len(parts) >= 2:
                cond = parts[0]
                temp = parts[-1].replace("+", "")
                data["weather_temp"] = temp
                data["weather_condition"] = cond
            else:
                data["weather_temp"] = "28°C"
                data["weather_condition"] = "🌦️"
        with open(cache_file, 'w') as f:
            json.dump({
                "weather_time": now,
                "weather_temp": data["weather_temp"],
                "weather_condition": data["weather_condition"]
            }, f)
    except Exception:
        data["weather_temp"] = cached_weather.get("weather_temp", "28°C")
        data["weather_condition"] = cached_weather.get("weather_condition", "🌦️")


# 4b. Poster auto-reload timestamp (tracks file changes)
poster_file = os.path.expanduser("~/.config/quickshell/DesktopWidgetsApp/assets/poster.jpg")
if os.path.exists(poster_file):
    data["poster_mtime"] = int(os.path.getmtime(poster_file))
else:
    data["poster_mtime"] = 0

# 5. Media Player Info, Bottom Color Extraction, and Live Lyrics
data["lyrics"] = []
data["album_color"] = "#2c2628"
data["track_position"] = 0.0
data["track_duration"] = 0.0
data["track_progress"] = 0.0
data["position_str"] = "0:00"
data["duration_str"] = "--:--"

def clean_query(s):
    s = re.sub(r"\s*-\s*Topic$", "", s, flags=re.IGNORECASE)
    s = re.sub(r"\(.*?(Official|Visualizer|Lyric|Audio|Video|MV).*?\)", "", s, flags=re.IGNORECASE)
    s = re.sub(r"\[.*?(Official|Visualizer|Lyric|Audio|Video|MV).*?\]", "", s, flags=re.IGNORECASE)
    return s.strip()

def fmt_time(sec):
    s = max(0, int(sec))
    return f"{s // 60}:{s % 60:02d}"

def extract_bottom_color(img_path):
    try:
        if not img_path:
            return "#2c2628"
        if img_path.startswith("file://"):
            img_path = urllib.parse.unquote(img_path[7:])
        if not os.path.exists(img_path):
            return "#2c2628"
        with Image.open(img_path) as im:
            im = im.convert("RGB")
            w, h = im.size
            # Sample bottom 25% of the cover image
            crop = im.crop((0, int(h * 0.75), w, h))
            small = crop.resize((1, 1), Image.Resampling.LANCZOS)
            r, g, b = small.getpixel((0, 0))
            return f"#{r:02x}{g:02x}{b:02x}"
    except Exception:
        return "#2c2628"

def fetch_lrclib(q_str):
    url = f"https://lrclib.net/api/search?q={urllib.parse.quote(q_str)}"
    req = urllib.request.Request(url, headers={"User-Agent": "QuickshellDesktopWidgets/1.0"})
    synced_lines = []
    plain_lines = []
    with urllib.request.urlopen(req, timeout=3.0) as resp:
        results = json.loads(resp.read().decode("utf-8"))
        if isinstance(results, list) and len(results) > 0:
            best = results[0]
            for item in results:
                if item.get("syncedLyrics"):
                    best = item
                    break
            raw_synced = best.get("syncedLyrics") or ""
            raw_plain = best.get("plainLyrics") or ""
            if raw_synced:
                for line in raw_synced.splitlines():
                    m = re.match(r"^\[(\d+):(\d+(?:\.\d+)?)\](.*)$", line.strip())
                    if m:
                        ts = int(m.group(1)) * 60 + float(m.group(2))
                        txt = m.group(3).strip()
                        if txt:
                            synced_lines.append({"t": ts, "text": txt})
            elif raw_plain:
                plain_lines = [ln.strip() for ln in raw_plain.splitlines() if ln.strip()]
    return synced_lines, plain_lines

fallback_art = os.path.expanduser("~/.config/quickshell/DesktopWidgetsApp/assets/album.png")
if not os.path.exists(fallback_art):
    fallback_art = os.path.expanduser("~/.config/quickshell/DesktopWidgetsApp/assets/album.jpg")

try:
    players_raw = subprocess.check_output(
        ["playerctl", "-l"], stderr=subprocess.DEVNULL, timeout=1
    ).decode("utf-8").splitlines()
    players = [p.strip() for p in players_raw if p.strip()]

    chosen_player = None
    # 1. Always prefer Spotify while Spotify is open (even if paused)
    for p in players:
        if "spotify" in p.lower():
            chosen_player = p
            break
    # 2. Otherwise, prefer any currently Playing player
    if not chosen_player:
        for p in players:
            try:
                st = subprocess.check_output(
                    ["playerctl", "-p", p, "status"], stderr=subprocess.DEVNULL, timeout=1
                ).decode("utf-8").strip()
                if st == "Playing":
                    chosen_player = p
                    break
            except Exception:
                pass
    # 3. Otherwise, prefer any player with a track title
    if not chosen_player:
        for p in players:
            try:
                t = subprocess.check_output(
                    ["playerctl", "-p", p, "metadata", "xesam:title"], stderr=subprocess.DEVNULL, timeout=1
                ).decode("utf-8").strip()
                if t:
                    chosen_player = p
                    break
            except Exception:
                pass
    if not chosen_player and players:
        chosen_player = players[0]

    active_art = fallback_art
    if chosen_player:
        try:
            art_url = subprocess.check_output(
                ["playerctl", "-p", chosen_player, "metadata", "mpris:artUrl"],
                stderr=subprocess.DEVNULL, timeout=1
            ).decode("utf-8").strip()
            if art_url.startswith("file://"):
                local_p = urllib.parse.unquote(art_url[7:])
                if os.path.exists(local_p):
                    active_art = local_p
            elif art_url.startswith("http://") or art_url.startswith("https://"):
                url_hash = hashlib.md5(art_url.encode("utf-8")).hexdigest()[:10]
                web_art = f"/tmp/glyph_web_art_{url_hash}.jpg"
                if not os.path.exists(web_art):
                    try:
                        req = urllib.request.Request(art_url, headers={"User-Agent": "Mozilla/5.0"})
                        with urllib.request.urlopen(req, timeout=3.0) as resp:
                            with open(web_art, "wb") as f_out:
                                f_out.write(resp.read())
                    except Exception:
                        pass
                if os.path.exists(web_art):
                    active_art = web_art
        except Exception:
            pass

        title = subprocess.check_output(
            ["playerctl", "-p", chosen_player, "metadata", "xesam:title"],
            stderr=subprocess.DEVNULL, timeout=1
        ).decode("utf-8").strip()
        artist = subprocess.check_output(
            ["playerctl", "-p", chosen_player, "metadata", "xesam:artist"],
            stderr=subprocess.DEVNULL, timeout=1
        ).decode("utf-8").strip()

        # Position & Duration
        position = 0.0
        try:
            pos_raw = subprocess.check_output(
                ["playerctl", "-p", chosen_player, "position"],
                stderr=subprocess.DEVNULL, timeout=1
            ).decode("utf-8").strip()
            position = float(pos_raw) if pos_raw else 0.0
        except Exception:
            position = 0.0

        length_sec = 0.0
        try:
            len_raw = subprocess.check_output(
                ["playerctl", "-p", chosen_player, "metadata", "mpris:length"],
                stderr=subprocess.DEVNULL, timeout=1
            ).decode("utf-8").strip()
            if len_raw:
                length_sec = float(len_raw) / 1000000.0
        except Exception:
            length_sec = 0.0

        data["track_position"] = position
        data["track_duration"] = length_sec
        data["track_progress"] = min(1.0, max(0.0, position / length_sec)) if length_sec > 0 else 0.0
        data["position_str"] = fmt_time(position)
        if length_sec > 0:
            rem = max(0.0, length_sec - position)
            data["duration_str"] = f"-{fmt_time(rem)}"
        else:
            data["duration_str"] = "--:--"

        if title:
            clean_t = clean_query(title)
            clean_a = clean_query(artist)
            track_key = f"{clean_t} - {clean_a}".strip()

            lyrics_cache = {}
            if os.path.exists(lyrics_cache_file):
                try:
                    with open(lyrics_cache_file, "r") as f:
                        lyrics_cache = json.load(f)
                except Exception:
                    lyrics_cache = {}

            if lyrics_cache.get("track_key") != track_key:
                synced_lines = []
                plain_lines = []
                try:
                    synced_lines, plain_lines = fetch_lrclib(f"{clean_t} {clean_a}".strip())
                    if not synced_lines and not plain_lines and clean_t:
                        synced_lines, plain_lines = fetch_lrclib(clean_t)
                except Exception:
                    pass

                if synced_lines or plain_lines:
                    lyrics_cache = {
                        "track_key": track_key,
                        "synced": synced_lines,
                        "plain": plain_lines
                    }
                    try:
                        with open(lyrics_cache_file, "w") as f:
                            json.dump(lyrics_cache, f)
                    except Exception:
                        pass
                else:
                    lyrics_cache = {"track_key": track_key, "synced": [], "plain": []}

            synced = lyrics_cache.get("synced") or []
            plain = lyrics_cache.get("plain") or []

            if len(synced) > 0:
                active_idx = 0
                for i, item in enumerate(synced):
                    if item["t"] <= position + 0.35:
                        active_idx = i
                    else:
                        break
                window = synced[active_idx:active_idx + 2]
                for idx_w, item in enumerate(window):
                    data["lyrics"].append({
                        "text": item["text"],
                        "active": (idx_w == 0)
                    })
            elif len(plain) > 0:
                step = max(0, min(len(plain) - 2, int(position // 6)))
                window = plain[step:step + 2]
                for idx_w, txt in enumerate(window):
                    data["lyrics"].append({
                        "text": txt,
                        "active": (idx_w == 0)
                    })

    data["album_color"] = extract_bottom_color(active_art)
    data["album_art"] = ("file://" + active_art) if (active_art and os.path.exists(active_art)) else ""
except Exception:
    data["album_color"] = extract_bottom_color(fallback_art)
    data["album_art"] = ("file://" + fallback_art) if (fallback_art and os.path.exists(fallback_art)) else ""

print(json.dumps(data))
