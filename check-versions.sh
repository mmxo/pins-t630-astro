#!/usr/bin/env bash
set -e

echo "=========================================================="
echo " Installierte Astro-Versionen ($(hostname))"
echo "=========================================================="

python3 - << 'PY'
import glob, json, os, re, subprocess

def get_dll_version(path):
    if not path or not os.path.exists(path):
        return "nicht gefunden"
    out = subprocess.check_output(["strings", path], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
    m = re.findall(r"\b\d+\.\d+\.\d+\.\d+\b", out)
    return m[0] if m else "installiert (Version unbekannt)"

base_list = glob.glob(os.path.expanduser("~/.local/share/NINA/Plugins/*/Touch-N-Stars"))
if base_list:
    base = base_list[0]
    wn = os.path.join(base, "app", "whats-new.json")
    web_ver = "unbekannt"
    if os.path.exists(wn):
        data = json.load(open(wn))
        if isinstance(data, list) and data:
            web_ver = data[0].get("version", "unbekannt")
        elif isinstance(data, dict):
            web_ver = data.get("version") or (data.get("releases", [{}])[0].get("version", "unbekannt"))
    dll_matches = glob.glob(os.path.join(base, "*Touch*Stars*.dll"))
    dll_path = dll_matches[0] if dll_matches else ""
    print(f"Touch-N-Stars WebApp : {web_ver}")
    print(f"N.I.N.A.-Plugin DLL  : {get_dll_version(dll_path)}")
else:
    print("Touch-N-Stars        : nicht gefunden")

for candidate in ["~/pins/NINA.dll", "~/pins/NINA.Core.dll"]:
    p = os.path.expanduser(candidate)
    if os.path.exists(p):
        print(f"PINS / N.I.N.A. Core : {get_dll_version(p)}")
        break
PY

PHD2_VER=$(dpkg-query -W -f='${Version}\n' phd2 2>/dev/null || which phd2 2>/dev/null || true)
[ -n "$PHD2_VER" ] && echo "PHD2 Guiding         : $PHD2_VER"

INDI_VER=$(dpkg-query -W -f='${Version}\n' indi-bin 2>/dev/null || true)
[ -n "$INDI_VER" ] && echo "INDI-Server          : $INDI_VER"

echo "=========================================================="
