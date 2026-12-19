#!/usr/bin/env bash

set -e

echo "=== Fahre laufende Astro-Services sauber herunter ==="

# 1. Systemd-Services in umgekehrter Startreihenfolge stoppen
for svc in pins.service term-vnc.service x11vnc-phd2.service phd2.service; do
    if systemctl cat "$svc" >/dev/null 2>&1; then
        if systemctl is-active --quiet "$svc"; then
            echo "Stoppe $svc ..."
            sudo systemctl stop "$svc"
        else
            echo "$svc ist bereits gestoppt."
        fi
    fi
done

# 2. Eventuell direkt gestartete Prozesse sauber beenden
for proc in phd2.bin phd2 indiserver; do
    if pgrep -x "$proc" >/dev/null 2>&1; then
        echo "Beende Prozess $proc ..."
        pkill -TERM -x "$proc" || true
    fi
done

# 3. Verbleibenden PINS-Prozess beenden
if pgrep -f "[P]INS" >/dev/null 2>&1; then
    echo "Beende verbleibenden PINS-Prozess ..."
    pkill -TERM -f "[P]INS" || true
fi

sleep 2

# 4. Prüfen, ob noch Astro-Prozesse laufen
REMAINING=$(pgrep -af "PINS|phd2|indiserver" || true)

if [ -n "$REMAINING" ]; then
    echo "WARNUNG - folgende Prozesse laufen noch:"
    echo "$REMAINING"
    exit 1
fi

# 5. Prüfen, ob noch Astro-Services aktiv sind
ACTIVE_SERVICES=""

for svc in pins.service term-vnc.service x11vnc-phd2.service phd2.service; do
    if systemctl is-active --quiet "$svc"; then
        ACTIVE_SERVICES="${ACTIVE_SERVICES} $svc"
    fi
done

if [ -n "$ACTIVE_SERVICES" ]; then
    echo "WARNUNG - folgende Astro-Services laufen noch:"
    echo "$ACTIVE_SERVICES"
    exit 1
fi

echo "=== Alle Astro-Services sind sauber beendet. Build kann starten! ==="
echo "Zum spaeteren Neustart: sudo systemctl start phd2.service"
echo "Danach: x11vnc-phd2.service, term-vnc.service und pins.service"
