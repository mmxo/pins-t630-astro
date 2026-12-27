#!/usr/bin/env bash
set -u

ERR=0
ok()   { printf "  [OK]     %s\n" "$1"; }
fail() { printf "  [FEHLER] %s\n" "$1"; ERR=1; }

echo "=== PINS / N.I.N.A. & PHD2 System-Check ($(hostname)) ==="

# 1. Systemd-Dienste
for svc in pins.service phd2.service x11vnc-phd2.service term-vnc.service indi-panel.service; do
  if systemctl is-active --quiet "$svc"; then
    ok "Dienst $svc aktiv"
  else
    fail "Dienst $svc NICHT aktiv ($(systemctl is-active "$svc" 2>/dev/null))"
  fi
done

# 2. Shared Libraries (PHD2, INDI, OpenCV, NoDTR)
MISSING=$(ldd /usr/local/bin/phd2.bin /usr/local/bin/indiserver.bin /usr/local/lib/libopencv_*.so /usr/local/lib/libmount_nodtr.so "$HOME/pins/runtimes/linux-x64/native/libOpenCvSharpExtern.so" 2>/dev/null | awk '/not found/{print $1}' | sort -u)
if [ -z "$MISSING" ]; then
  ok "Alle Shared Libraries vollstaendig aufgeloest"
else
  fail "Fehlende Libraries: $(echo "$MISSING" | tr '\n' ' ')"
fi

# 3. Netzwerk, Hotspot & Zeitzone
if nmcli -t -f NAME,STATE con show --active 2>/dev/null | grep -q "^pins-hotspot:activated"; then
  ok "WLAN-Hotspot pins-T630 aktiv (10.42.0.1)"
else
  fail "WLAN-Hotspot pins-T630 nicht aktiv"
fi

TZ_NOW=$(timedatectl show -p Timezone --value 2>/dev/null || echo "unbekannt")
[ "$TZ_NOW" = "Europe/Berlin" ] && ok "Zeitzone Europe/Berlin" || fail "Zeitzone ist $TZ_NOW (erwartet: Europe/Berlin)"


if systemctl is-active --quiet ModemManager.service 2>/dev/null; then fail "ModemManager.service aktiv (stoert ttyUSB!)"; else ok "ModemManager.service inaktiv/maskiert"; fi

# 4. Astro-Hardware (Informativ, kein Abbruch im Simulator-Betrieb)
echo "--- Hardware-Status (Informativ) ---"
for dev in /dev/mount /dev/focusser; do
  [ -e "$dev" ] && printf "  [HW-OK]  %s -> %s\n" "$dev" "$(readlink -f "$dev")" \
                || printf "  [INFO]   %s nicht verbunden\n" "$dev"
done
lsusb | grep -qi "04b4:\|f266:\|1915:" && printf "  [HW-OK]  SVBONY Kamera am USB erkannt\n" || true
lsusb | grep -qi "03c3:" && printf "  [HW-OK]  ZWO ASI Kamera am USB erkannt\n" || true

echo "===================================================="
[ "$ERR" -eq 0 ] && echo "ERGEBNIS: GRUEN (System bereit)" || echo "ERGEBNIS: ROT (Bitte Fehler oben pruefen)"
exit "$ERR"
