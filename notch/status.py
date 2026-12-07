#!/usr/bin/env python3
import glob
import json
import os
import subprocess

data = {
    "battery_pct": 100,
    "battery_status": "Full",
    "wifi_ssid": "OFFLINE",
    "wifi_connected": False,
}

# 1. Battery & AC online state from sysfs
try:
    ac_online = False
    for ac_path in glob.glob("/sys/class/power_supply/A*/online"):
        try:
            with open(ac_path, "r") as f:
                if f.read().strip() == "1":
                    ac_online = True
                    break
        except Exception:
            pass

    bats = sorted(glob.glob("/sys/class/power_supply/BAT*"))
    if bats:
        bat = bats[0]
        with open(os.path.join(bat, "capacity"), "r") as f:
            data["battery_pct"] = int(f.read().strip())
        with open(os.path.join(bat, "status"), "r") as f:
            raw_status = f.read().strip()
        if ac_online and raw_status != "Full":
            data["battery_status"] = "Charging"
        else:
            data["battery_status"] = raw_status
except Exception:
    pass

# 2. Active WiFi SSID (fast, zero scan delay)
try:
    out = subprocess.check_output(
        ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show", "--active"],
        stderr=subprocess.DEVNULL,
        timeout=1.0,
    ).decode("utf-8", errors="ignore")
    for line in out.splitlines():
        if ":802-11-wireless" in line:
            ssid = line.split(":802-11-wireless", 1)[0].strip()
            if ssid:
                data["wifi_ssid"] = ssid.upper()
                data["wifi_connected"] = True
                break
except Exception:
    pass

print(json.dumps(data))
