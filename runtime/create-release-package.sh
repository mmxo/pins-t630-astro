#!/usr/bin/env bash
set -eo pipefail

PKG_DIR="/tmp/pins-t630-release"
if [ "${1:-}" = "--fast" ]; then OUT_FILE="$HOME/pins-t630-astro-release-$(date +%Y%m%d).tar"; TAR_OPT="-cf"; else OUT_FILE="$HOME/pins-t630-astro-release-$(date +%Y%m%d).tar.gz"; TAR_OPT="-czf"; fi

rm -rf "$PKG_DIR"
mkdir -p "$PKG_DIR"/{bins/usr-local-lib,configs,systemd,udev,scripts,test-fits,nina-cache}
echo "=== START: Erstelle Release-Paket ($OUT_FILE) ==="
echo "[1/4] Sammle PINS, N.I.N.A., .NET, PHD2, INDI-Libs & ASTAP ein ..."

cp -a "$HOME/pins" "$PKG_DIR/bins/pins"
cp -a "$HOME/.local/share/NINA" "$PKG_DIR/bins/NINA-data"
rm -rf "$PKG_DIR/bins/NINA-data/Logs/"* "$PKG_DIR/bins/NINA-data/TnsCache" "$PKG_DIR/bins/NINA-data/FramingAssistantCache" 2>/dev/null || true
sed -i 's#n=e?{path:e}:{}#n={path:e||"$HOME"}#' "$PKG_DIR/bins/NINA-data/Plugins/3.0.0/Touch-N-Stars/app/assets/apiService-"*.js 2>/dev/null || true
cp -a /usr/share/dotnet "$PKG_DIR/bins/dotnet"
cp -f /usr/bin/indi_simulator_ccd /usr/local/bin/indi-web-panel.py "$PKG_DIR/bins/"
PHD2_BIN=$(command -v phd2); cp -f "$PHD2_BIN" "$PKG_DIR/bins/phd2"
[ -f /usr/bin/phd2.bin ] && cp -f /usr/bin/phd2.bin "$PKG_DIR/bins/phd2.bin"
for d in /usr/share/phd2 /usr/local/share/phd2; do [ -d "$d" ] && cp -a "$d" "$PKG_DIR/bins/phd2-share" && break; done
cp -a /usr/local/lib/*.so* "$PKG_DIR/bins/usr-local-lib/" 2>/dev/null || true
cp -a /usr/lib/x86_64-linux-gnu/libindi*.so.2* "$PKG_DIR/bins/usr-local-lib/" 2>/dev/null || true
[ -d /opt/astap ] && sudo cp -a /opt/astap "$PKG_DIR/bins/astap" && sudo chown -R "$USER:$USER" "$PKG_DIR/bins/astap"
[ -d /usr/share/astap ] && sudo cp -a /usr/share/astap "$PKG_DIR/bins/astap-share" && sudo chown -R "$USER:$USER" "$PKG_DIR/bins/astap-share"
cp -f "$HOME/test-fits/"*.fits "$PKG_DIR/test-fits/" 2>/dev/null || true
echo "[2/4] Sammle Skripte, Systemd-Dienste, udev-Regeln, Configs & Sternatlas-Caches ein ..."
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for sc in setup-pins-astro.sh create-release-package.sh restart-astro.sh shutdown-astro.sh update-tns-package.sh check-versions.sh fix-network-hp630.sh prepare-test-fits.sh install-astro-udev.sh; do
  for c in "$SCRIPT_DIR/$sc" "$HOME/$sc" "$HOME/pins-t630-astro/$sc" "$HOME/pins-t630-release/scripts/$sc"; do [ -f "$c" ] && install -m 755 "$c" "$PKG_DIR/scripts/$sc" && break; done
done
for svc in phd2.service x11vnc-phd2.service term-vnc.service pins.service indi-panel.service; do [ -f "/etc/systemd/system/$svc" ] && cp -f "/etc/systemd/system/$svc" "$PKG_DIR/systemd/"; done
for r in /etc/udev/rules.d/99-astro-hardware.rules /lib/udev/rules.d/90-svbonyusb.rules /lib/udev/rules.d/99-svbonycam.rules /lib/udev/rules.d/99-asi.rules; do [ -f "$r" ] && cp -f "$r" "$PKG_DIR/udev/"; done
[ -f "$HOME/.PHDGuidingV2" ] && cp -f "$HOME/.PHDGuidingV2" "$PKG_DIR/configs/PHDGuidingV2.conf"
cp -f "$HOME/.indi/"*.xml "$PKG_DIR/configs/" 2>/dev/null || true
for cache_dir in TnsCache FramingAssistantCache; do [ -d "$HOME/.local/share/NINA/$cache_dir" ] && cp -a "$HOME/.local/share/NINA/$cache_dir" "$PKG_DIR/nina-cache/"; done
for sc in "$PKG_DIR/scripts/"*.sh; do [ -f "$sc" ] && cp -f "$sc" "$PKG_DIR/$(basename "$sc")"; done
for inst in "$HOME/backup-20261215/install-release-neo.sh" "$HOME/install-release-neo.sh" "$HOME/pins-t630-release/install-release.sh" "$SCRIPT_DIR/install-release.sh"; do
  [ -f "$inst" ] && install -m 755 "$inst" "$PKG_DIR/install-release.sh" && break
done
[ -f "$PKG_DIR/install-release.sh" ] || { echo "FEHLER: install-release.sh Vorlage nicht gefunden!"; exit 1; }
sed -i "/GRUB_CMDLINE_LINUX_DEFAULT=/d" "$PKG_DIR/install-release.sh"
sed -i '/usermod -aG dialout/a grep -q "^GRUB_CMDLINE_LINUX_DEFAULT=" /etc/default/grub || echo "GRUB_CMDLINE_LINUX_DEFAULT=\"\"" | sudo tee -a /etc/default/grub >/dev/null\ngrep -q "usbcore.autosuspend=-1" /etc/default/grub || sudo sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=\"|GRUB_CMDLINE_LINUX_DEFAULT=\"usbcore.autosuspend=-1 |" /etc/default/grub\ngrep -q "usbfs_memory_mb=" /etc/default/grub || sudo sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=\"|GRUB_CMDLINE_LINUX_DEFAULT=\"usbcore.usbfs_memory_mb=128 |" /etc/default/grub' "$PKG_DIR/install-release.sh"
echo "[3/4] Erzeuge RELEASE-MANIFEST.txt mit allen Versionen und Zeitstempeln ..."
{
  echo "=== PINS / N.I.N.A. X86 RELEASE MANIFEST ==="
  echo "Erstellt am   : $(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo "Build-Host    : $(hostname) ($(uname -m), Kernel $(uname -r))"
  echo "Ubuntu-Basis  : $(. /etc/os-release && echo "$PRETTY_NAME")"
  echo ""
  echo "--- .NET Runtimes ---"
  /usr/share/dotnet/dotnet --list-runtimes 2>/dev/null || true
  echo ""
  echo "--- Kernkomponenten & Zeitstempel ---"
  ls -lh --time-style=long-iso "$HOME/pins/NINA" /usr/bin/phd2.bin /usr/bin/indiserver.bin /usr/local/bin/indi-web-panel.py /opt/astap/astap_cli 2>/dev/null || true
  echo ""
  echo "--- INDI Paket & Lokale Bibliotheken (/usr/local/lib) ---"
  dpkg-query -W -f='APT indi-bin: ${Version}\n' indi-bin 2>/dev/null || true
  ls -lh --time-style=long-iso /usr/local/lib/libmount_nodtr.so /usr/local/lib/libindi*.so* /usr/local/lib/libASICamera2.so* /usr/local/lib/libSVBCameraSDK.so* 2>/dev/null || true
  echo ""
  echo "--- N.I.N.A. Plugins (3.0.0) ---"
  ls -ld --time-style=long-iso "$HOME/.local/share/NINA/Plugins/3.0.0/"* 2>/dev/null || true
  echo ""
  echo "--- ASTAP Datenbanken & Offline-Karten-Caches ---"
  ls -lh --time-style=long-iso /opt/astap/*.290 /opt/astap/*.1476 /usr/share/astap/data/* 2>/dev/null || true
  du -sh "$PKG_DIR/nina-cache/"* 2>/dev/null || true
  echo ""
  echo "--- Enthaltene udev-Regeln, Dienste & Hilfsskripte ---"
  ls -1 "$PKG_DIR/udev/" "$PKG_DIR/systemd/" "$PKG_DIR/scripts/" 2>/dev/null || true
} > "$PKG_DIR/RELEASE-MANIFEST.txt"
cp -f "$PKG_DIR/RELEASE-MANIFEST.txt" "$HOME/pins-t630-astro-release-$(date +%Y%m%d)-MANIFEST.txt"
echo "[4/4] Packe Archiv $OUT_FILE (bei .tar.gz dauert das ca. 1-2 Minuten, bitte warten) ..."
tar $TAR_OPT "$OUT_FILE" -C /tmp pins-t630-release
rm -rf "$PKG_DIR"
echo "=== FERTIG: Release-Paket erfolgreich erstellt ==="
ls -lh "$OUT_FILE" "$HOME/pins-t630-astro-release-$(date +%Y%m%d)-MANIFEST.txt"
