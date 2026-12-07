#!/usr/bin/env bash
set -e

echo "=== Fahre laufende Astro-Services sauber herunter ==="

# 1. Systemd-Services stoppen (falls vorhanden und aktiv)
for svc in pins.service phd2.service indiserver.service indi.service; do
  if systemctl list-unit-files "$svc" >/dev/null 2>&1; then
    if systemctl is-active --quiet "$svc"; then
      echo "Stoppe $svc ..."
      sudo systemctl stop "$svc"
    else
      echo "$svc ist bereits gestoppt."
    fi
  fi
done

# 2. Eventuell direkt gestartete Prozesse (PHD2, INDI, PINS/dotnet) sauber beenden
for proc in phd2.bin phd2 indiserver; do
  if pgrep -x "$proc" >/dev/null 2>&1; then
    echo "Beende Prozess $proc ..."
    pkill -TERM -x "$proc" || true
  fi
done

# Pruefen, ob noch ein PINS-dotnet-Prozess Dateien sperrt
if pgrep -f "PINS" >/dev/null 2>&1; then
  echo "Beende verbleibenden PINS-Prozess ..."
  pkill -TERM -f "PINS" || true
fi

sleep 2

# 3. Nachpruefen, ob wirklich alles frei ist
REMAINING=$(pgrep -af "PINS|phd2|indiserver" || true)
if [ -n "$REMAINING" ]; then
  echo "WARNUNG – folgende Prozesse laufen noch:"
  echo "$REMAINING"
  exit 1
fi

echo "=== Alle Astro-Services sind sauber beendet. Build kann starten! ==="
echo "Zum spaeteren Neustart: sudo systemctl start pins.service"
