#!/usr/bin/env bash
set -e

echo "=========================================================="
echo " Installierte Astro-Versionen ($(hostname))"
echo "=========================================================="

python3 - << 'PY'
import glob, json, os, re

def get_pe_version(path):
    if not path or not os.path.exists(path):
        return "nicht gefunden"
    data = open(path, "rb").read()
    # 1. Aus dem Win32 VS_VERSION_INFO Block (UTF-16LE) lesen
    text_u16 = data.decode("utf-16-le", errors="ignore")
    for key in ("ProductVersion", "FileVersion"):
        m = re.search(key + r"\x00+([0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?)", text_u16)
        if m and not m.group(1).startswith("10.0.0."):
            return m.group(1)
    # 2. Fallback: .deps.json im selben Ordner pruefen
    deps = os.path.splitext(path)[0] + ".deps.json"
    if os.path.exists(deps):
        name = os.path.splitext(os.path.basename(path))[0]
        raw = open(deps, errors="ignore").read()
        m = re.search(re.escape(name) + r'/([0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?)', raw)
        if m:
            return m.group(1)
    return "installiert (Version unbekannt)"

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

    dll_candidates = [
        p for p in glob.glob(os.path.join(base, "*.dll"))
        if "touch" in os.path.basename(p).lower() and "star" in os.path.basename(p).lower()
    ]
    dll_path = dll_candidates[0] if dll_candidates else ""
    print(f"Touch-N-Stars WebApp : {web_ver}")
    print(f"N.I.N.A.-Plugin DLL  : {get_pe_version(dll_path)}")
else:
    print("Touch-N-Stars        : nicht gefunden")

for candidate in ["~/pins/PINS.dll", "~/pins/NINA.dll", "~/pins/NINA.Core.dll"]:
    p = os.path.expanduser(candidate)
    if os.path.exists(p):
        print(f"PINS / N.I.N.A. Core : {get_pe_version(p)}")
        break
PY

PHD2_VER=$(dpkg-query -W -f='${Version}\n' phd2 2>/dev/null || which phd2 2>/dev/null || true)
[ -n "$PHD2_VER" ] && echo "PHD2 Guiding         : $PHD2_VER"

INDI_VER=$(dpkg-query -W -f='${Version}\n' indi-bin 2>/dev/null || true)
[ -n "$INDI_VER" ] && echo "INDI-Server          : $INDI_VER"

echo "=========================================================="
