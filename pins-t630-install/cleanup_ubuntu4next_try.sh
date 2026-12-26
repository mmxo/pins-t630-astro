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
sudo pkill -9 -f "(^|[ /])(NINA|indiserver(\\.bin)?|indi_[A-Za-z0-9_]+|phd2(\\.bin)?|x11vnc|Xvfb|indi-web-panel)(\$| )" 2>/dev/null || true

# 3. Systemweite Astro-Dateien, .NET, INDI, OpenCV, PHD2 & udev-Regeln entfernen
sudo rm -rf /opt/astap /usr/share/astap /usr/share/phd2 /usr/local/share/phd2 /usr/local/share/indi
sudo rm -rf /usr/share/dotnet
sudo rm -rf /usr/local/include/libindi /usr/local/include/libxisf* /usr/local/include/opencv4
sudo rm -f /usr/local/include/libxisf.h
sudo rm -f /usr/local/bin/dotnet /usr/local/bin/indiserver* /usr/local/bin/indi_* /usr/local/bin/indi-web-panel.py /usr/local/bin/astap /usr/local/bin/astap_cli /usr/local/bin/phd2 /usr/local/bin/phd2.bin /usr/local/bin/opencv_* /usr/local/bin/setup_vars_opencv4.sh /usr/local/bin/shelyak_usis
sudo rm -rf /usr/local/lib/phd2 /usr/local/lib/indi /usr/local/lib/cmake/opencv4
sudo rm -f /usr/local/lib/libindi* /usr/local/lib/libmount_nodtr.so /usr/local/lib/libSVB* /usr/local/lib/libASICamera* /usr/local/lib/libEAFFocuser* /usr/local/lib/libEFWFilter* /usr/local/lib/libNitecrawler* /usr/local/lib/liboasis* /usr/local/lib/libQHY* /usr/local/lib/libXISF* /usr/local/lib/libnova* /usr/local/lib/libsofa* /usr/local/lib/libopencv_*
sudo rm -f /etc/ld.so.conf.d/00-local-indi.conf
sudo rm -f /etc/udev/rules.d/99-astro* /etc/udev/rules.d/90-ckusb* /etc/udev/rules.d/90-svbony* /etc/udev/rules.d/99-svbony* /etc/udev/rules.d/99-asi* /etc/udev/rules.d/99-usb-no-suspend.rules
sudo rm -f /etc/profile.d/pins-runtime.sh /etc/sudoers.d/pins-power /etc/needrestart/conf.d/99-no-auto-restart.conf

# 4. Hotspot-Profil entfernen (LAN bleibt unberuehrt)
HOTSPOT_CON=$(nmcli -t -f NAME,TYPE con show 2>/dev/null | awk -F: '$2=="802-11-wireless" {print $1}' | grep -iE "pins|astro" || true)
for con in $HOTSPOT_CON; do
  sudo nmcli con delete "$con" 2>/dev/null || true
done

# 5. Astro-APT-Pakete entfernen
sudo apt-mark unhold pins indi-bin 'libindi*' libxisf-dev libxisf0 2>/dev/null || true
sudo apt-get purge -y pins indi-bin 'libindi*' libxisf-dev libxisf0 x11vnc xvfb xterm matchbox-window-manager samba 2>/dev/null || true
sudo apt-get autoremove -y 2>/dev/null || true

sudo ldconfig
sudo udevadm control --reload-rules && sudo udevadm trigger

# 6. User-Verzeichnisse leeren, aber Repo, Symlinks, Releases & SSH behalten
rm -rf "$HOME/pins-t630-create/src"
rm -rf "$HOME/.config/pins" "$HOME/.local/share/NINA" "$HOME/.indi" "$HOME/.PHDGuidingV2" "$HOME/.dotnet"
rm -f /tmp/indi-smoketest
cd "$HOME"
for item in "$HOME"/* "$HOME"/.[!.]*; do
  [ -e "$item" ] || [ -L "$item" ] || continue
  base="$(basename "$item")"
  case "$base" in
    pins-t630-create|pins-t630-runtime|pins-t630-install|pins-t630-astro|releases|.ssh|.config|.local|.bashrc|.profile|.bash_logout|.sudo_as_admin_successful)
      continue
      ;;
    *)
      rm -rf "$item"
      ;;
  esac
done

cp -f /etc/skel/.bashrc /etc/skel/.profile /etc/skel/.bash_logout "$HOME" 2>/dev/null || true
stty sane 2>/dev/null || true

echo "=== Bereinigung abgeschlossen. Inhalt von $HOME: ==="
ls -la "$HOME"
