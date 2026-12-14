#!/bin/bash

set -euo pipefail

RULE_FILE="/etc/udev/rules.d/99-astro-hardware.rules"

echo
echo "============================================"
echo "   ASTRO USB / UDEV INSTALLATION"
echo "============================================"
echo
echo "Dieses Skript richtet Mount und Focuser ein."
echo "Beide Geräte müssen CH340 USB-Adapter sein."
echo

read -rp "Weiter mit ENTER ..."

# CH340-Geräte erkennen und USB-Portpfad ermitteln
find_ch340() {
    local found=()

    for dev in /dev/ttyUSB*; do
        [[ -e "$dev" ]] || continue

        local vendor product
        vendor=$(udevadm info -q property -n "$dev" |
            sed -n 's/^ID_VENDOR_ID=//p')
        product=$(udevadm info -q property -n "$dev" |
            sed -n 's/^ID_MODEL_ID=//p')

        if [[ "$vendor" == "1a86" && "$product" == "7523" ]]; then
            found+=("$dev")
        fi
    done

    if [[ ${#found[@]} -eq 1 ]]; then
        local dev="${found[0]}"
        local port

        port=$(udevadm info -a -n "$dev" |
            grep -m1 -E 'KERNELS=="[0-9]+-[0-9]+(\.[0-9]+)*"' |
            sed -E 's/.*KERNELS=="([^"]+)".*/\1/')

        [[ -n "$port" ]] || return 1

        echo "$port"
    else
        return 1
    fi
}

wait_for_count() {
    local wanted="$1"
    local count=0

    for ((i=1; i<=60; i++)); do
        count=0

        for dev in /dev/ttyUSB*; do
            [[ -e "$dev" ]] || continue

            local vendor product
            vendor=$(udevadm info -q property -n "$dev" |
                sed -n 's/^ID_VENDOR_ID=//p')
            product=$(udevadm info -q property -n "$dev" |
                sed -n 's/^ID_MODEL_ID=//p')

            if [[ "$vendor" == "1a86" && "$product" == "7523" ]]; then
                ((count+=1))
            fi
        done

        [[ "$count" -eq "$wanted" ]] && return 0
        sleep 1
    done

    return 1
}

echo
echo "SCHRITT 1: MOUNT ERMITTELN"
echo "--------------------------------------------"
echo "Bitte den USB-Stecker des FOCUSSER abziehen."
read -rp "Wenn fertig, ENTER drücken ..."

sudo udevadm settle

if ! wait_for_count 1; then
    echo "FEHLER: Es wurde nicht genau ein CH340 erkannt."
    exit 1
fi

MOUNT_PORT=$(find_ch340) || {
    echo "FEHLER: Mount-Port konnte nicht ermittelt werden."
    exit 1
}

echo "Mount erkannt: USB-Port $MOUNT_PORT"

echo
echo "SCHRITT 2: FOCUSSER WIEDER ANSCHLIESSEN"
echo "--------------------------------------------"
echo "Bitte den Focuser wieder einstecken."
echo "Die USB-Erkennung kann einige Sekunden dauern."
read -rp "Wenn eingesteckt, ENTER drücken ..."

sudo udevadm settle

if ! wait_for_count 2; then
    echo "FEHLER: Es wurden nicht beide CH340 erkannt."
    exit 1
fi

echo "Beide CH340-Adapter erkannt."

echo
echo "SCHRITT 3: FOCUSSER ERMITTELN"
echo "--------------------------------------------"
echo "Bitte jetzt den USB-Stecker des MOUNT abziehen."
read -rp "Wenn fertig, ENTER drücken ..."

sudo udevadm settle

if ! wait_for_count 1; then
    echo "FEHLER: Es wurde nicht genau ein CH340 erkannt."
    exit 1
fi

FOCUSSER_PORT=$(find_ch340) || {
    echo "FEHLER: Focuser-Port konnte nicht ermittelt werden."
    exit 1
}

echo "Focuser erkannt: USB-Port $FOCUSSER_PORT"

if [[ "$MOUNT_PORT" == "$FOCUSSER_PORT" ]]; then
    echo "FEHLER: Beide Geräte haben denselben Portpfad."
    exit 1
fi

echo
echo "SCHRITT 4: MOUNT WIEDER ANSCHLIESSEN"
echo "--------------------------------------------"
echo "Bitte den Mount wieder einstecken."
read -rp "Wenn eingesteckt, ENTER drücken ..."

sudo udevadm settle

if ! wait_for_count 2; then
    echo "FEHLER: Es wurden nicht beide CH340 erkannt."
    exit 1
fi

echo
echo "SCHRITT 5: ZUORDNUNG KONTROLLIEREN"
echo "--------------------------------------------"
echo "Mount:    $MOUNT_PORT"
echo "Focuser:  $FOCUSSER_PORT"
echo

read -rp "Stimmt die Zuordnung? Regeln jetzt installieren (j/N): " answer

if [[ ! "$answer" =~ ^[JjYy]$ ]]; then
    echo "Abgebrochen. Es wurden keine Regeln geändert."
    exit 0
fi

echo
echo "SCHRITT 6: UDEV-REGELN INSTALLIEREN"
echo "--------------------------------------------"

if sudo test -f "$RULE_FILE"; then
    BACKUP="${RULE_FILE}.bak.$(date +%Y%m%d-%H%M%S)"
    sudo cp -a "$RULE_FILE" "$BACKUP"
    echo "Sicherung: $BACKUP"
fi

sudo tee "$RULE_FILE" >/dev/null <<RULES
SUBSYSTEM=="tty", KERNELS=="$MOUNT_PORT", SYMLINK+="mount", MODE="0666"
SUBSYSTEM=="tty", KERNELS=="$FOCUSSER_PORT", SYMLINK+="focusser", MODE="0666"
RULES

sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=tty
sudo udevadm settle

echo
echo "SCHRITT 7: ERGEBNIS"
echo "--------------------------------------------"

ls -l /dev/mount /dev/focusser

echo
stat -c '%A %U:%G %n' /dev/ttyUSB* 2>/dev/null || true

echo
echo "============================================"
echo "   UDEV-INSTALLATION ABGESCHLOSSEN"
echo "============================================"
echo
echo "Mount:    $MOUNT_PORT"
echo "Focuser:  $FOCUSSER_PORT"
echo
echo "Ein Neustart zur Persistenzprüfung wird empfohlen."
