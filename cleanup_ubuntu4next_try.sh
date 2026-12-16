#!/usr/bin/env bash
set -u

echo "=== Starte Voll-Bereinigung fuer naechsten Installationstest ==="

# 1. Astro-Systemd-Dienste stoppen und entfernen
for svc in pins phd2 x11vnc-phd2 term-vnc indi-panel onstep-pty; do
  sudo systemctl stop "${svc}.service" 2>/dev/null || true
  sudo systemctl disable "${svc}.service" 2>/dev/null || true
  sudo rm -f "/etc/systemd/system/${svc}.service"
  sudo rm -rf "/etc/systemd/system/${svc}.service.d"
done
sudo systemctl daemon-reload

# 2. Laufende Restprozesse beenden
sudo pkill -9 -f "NINA|indiserver|indi_|phd2|x11vnc|Xvfb|indi-web-panel" 2>/dev/null || true

# 3. Systemweite Astro-Dateien, Bibliotheken und udev-Regeln entfernen
sudo rm -rf /opt/astap /usr/share/astap /usr/share/phd2
sudo rm -f /usr/local/bin/indi-web-panel.py /usr/local/bin/astap_cli /usr/local/bin/phd2 /usr/local/bin/onstep-pty-bridge.py
sudo rm -f /usr/local/lib/libindi* /usr/local/lib/libSVB* /usr/local/lib/libASICamera* /usr/local/lib/libQHY* /usr/local/lib/libXISF* /usr/local/lib/libnova* /usr/local/lib/libsofa*
sudo rm -f /etc/udev/rules.d/99-astro* /etc/udev/rules.d/90-ckusb* /lib/udev/rules.d/90-svbony* /lib/udev/rules.d/99-svbony*
sudo rm -f /etc/apt/preferences.d/*astro* /etc/apt/preferences.d/*pins* /etc/apt/preferences.d/*indi*

# 4. indiserver-Wrapper zuruecksetzen
if [ -f /usr/bin/indiserver.bin ]; then
  sudo rm -f /usr/bin/indiserver
  sudo mv -f /usr/bin/indiserver.bin /usr/bin/indiserver
fi

# 5. Hotspot-Profil entfernen (LAN bleibt unberuehrt)
HOTSPOT_CON=$(nmcli -t -f NAME,TYPE con show 2>/dev/null | awk -F: '$2=="802-11-wireless" {print $1}' | grep -iE "pins|astro" || true)
for con in $HOTSPOT_CON; do
  sudo nmcli con delete "$con" 2>/dev/null || true
done

# 6. Astro-APT-Pakete entfernen
sudo apt-mark unhold indi-bin libindi* 2>/dev/null || true
sudo apt-get purge -y indi-bin 'libindi*' x11vnc xvfb xterm fluxbox openbox samba 2>/dev/null || true
sudo apt-get autoremove -y 2>/dev/null || true

sudo ldconfig
sudo udevadm control --reload-rules && sudo udevadm trigger

# 7. Komplettes /home/hase aufraeumen (inkl. aller .sonstwas Dateien/Ordner)
cd "$HOME"
for item in "$HOME"/* "$HOME"/.[!.]* "$HOME"/..?*; do
  [ -e "$item" ] || [ -L "$item" ] || continue
  base="$(basename "$item")"
  case "$base" in
    cleanup_*.sh|pins-t630-astro-release*.tar.gz|install-release-neo.sh|backup-20261215|install-astro-udev.sh|build-install-release-neo.sh|indi219-svb-fix.tar.gz|nina-phd2-fix.tar.gz|nina_phd2_fix.tar.gz|build-install-release-neo.sh|indi219-svb-fix.tar.gz|build-install-release-neo.sh|indi219-svb-fix.tar.gz|.ssh|.bashrc|.profile|.bash_logout|.sudo_as_admin_successful)
      continue
      ;;
    *)
      rm -rf "$item"
      ;;
  esac
done

cp -f /etc/skel/.bashrc /etc/skel/.profile /etc/skel/.bash_logout "$HOME" 2>/dev/null || true
stty sane 2>/dev/null || true

echo "=== Bereinigung abgeschlossen. Inhalt von $HOME (inkl. versteckter Dateien): ==="
ls -la "$HOME"
