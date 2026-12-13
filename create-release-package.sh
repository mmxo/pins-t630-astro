#!/usr/bin/env bash
set -e

PKG_DIR="/tmp/pins-t630-release"
if [ "$1" = "--fast" ]; then OUT_FILE="$HOME/pins-t630-astro-release-$(date +%Y%m%d).tar"; TAR_OPT="-cf"; else OUT_FILE="$HOME/pins-t630-astro-release-$(date +%Y%m%d).tar.gz"; TAR_OPT="-czf"; fi

rm -rf "$PKG_DIR"
mkdir -p "$PKG_DIR/bins" "$PKG_DIR/configs" "$PKG_DIR/systemd" "$PKG_DIR/udev" "$PKG_DIR/test-fits"

# 1. Kompilierte Binaries, .NET 10 Runtime, PHD2, OpenCV (/usr/local/lib) & ASTAP sichern
cp -a "$HOME/pins" "$PKG_DIR/bins/pins"
cp -a "$HOME/.local/share/NINA" "$PKG_DIR/bins/NINA-data"
rm -rf "$PKG_DIR/bins/NINA-data/Logs/"* 2>/dev/null || true
find "$PKG_DIR/bins/NINA-data/TnsCache" -mindepth 1 ! -name "settings.json" -exec rm -rf {} + 2>/dev/null || true
cp -a /usr/share/dotnet "$PKG_DIR/bins/dotnet"
cp -f /usr/bin/indi_simulator_ccd "$PKG_DIR/bins/"
cp -f /usr/local/bin/indi-web-panel.py "$PKG_DIR/bins/"
PHD2_BIN=$(command -v phd2)
cp -f "$PHD2_BIN" "$PKG_DIR/bins/phd2"
[ -f /usr/bin/phd2.bin ] && cp -f /usr/bin/phd2.bin "$PKG_DIR/bins/phd2.bin"
for d in /usr/share/phd2 /usr/local/share/phd2; do [ -d "$d" ] && cp -a "$d" "$PKG_DIR/bins/phd2-share" && break; done
mkdir -p "$PKG_DIR/bins/usr-local-lib"
cp -a /usr/local/lib/*.so* "$PKG_DIR/bins/usr-local-lib/" 2>/dev/null || true
cp -a /usr/lib/x86_64-linux-gnu/libindi*.so.2* "$PKG_DIR/bins/usr-local-lib/" 2>/dev/null || true
for b in /usr/bin/phd2.bin /usr/bin/phd2 /usr/bin/indi_simulator_ccd; do
  [ -f "$b" ] && ldd "$b" 2>/dev/null | awk "/=> \// {print \$3}" | grep -E "^(/usr/local/|/opt/|/home/)|lib(ASI|toup|ogma|SVB|PlayerOne|indi)" | xargs -r -I{} cp -aL {} "$PKG_DIR/bins/usr-local-lib/" 2>/dev/null || true
done
if [ -d /opt/astap ]; then
  sudo cp -a /opt/astap "$PKG_DIR/bins/astap"
  sudo chown -R "$USER:$USER" "$PKG_DIR/bins/astap"
fi
if [ -d /usr/share/astap ]; then
  sudo cp -a /usr/share/astap "$PKG_DIR/bins/astap-share"
  sudo chown -R "$USER:$USER" "$PKG_DIR/bins/astap-share"
fi
cp -f "$HOME/test-fits/"*.fits "$PKG_DIR/test-fits/" 2>/dev/null || true
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE}")" && pwd)"

read -rp "Hotspot-WLAN-Name [pins-T630]: " HOTSPOT_SSID </dev/tty || true
HOTSPOT_SSID="${HOTSPOT_SSID:-pins-T630}"

while true; do
  read -rsp "Hotspot-Passwort (mind. 8 Zeichen) [astro1234]: " HOTSPOT_PASS </dev/tty || true
  echo
  HOTSPOT_PASS="${HOTSPOT_PASS:-astro1234}"
  [ "${#HOTSPOT_PASS}" -ge 8 ] && break
  echo "Fehler: WLAN-Passwort muss mindestens 8 Zeichen lang sein."
done

while true; do
  read -rsp "VNC-Passwort (1-8 Zeichen): " VNC_PASS </dev/tty || true
  echo
  VNC_PASS="${VNC_PASS:-1234}"
  [ "${#VNC_PASS}" -ge 1 ] && [ "${#VNC_PASS}" -le 8 ] && break
  echo "Fehler: VNC-Passwort darf maximal 8 Zeichen lang sein."
done
mkdir -p "$PKG_DIR/scripts"
for sc in restart-astro.sh prepare-test-fits.sh fix-network-hp630.sh; do
  [ -f "$SCRIPT_DIR/$sc" ] && cp -f "$SCRIPT_DIR/$sc" "$PKG_DIR/scripts/"
done

# 2. System-Konfigurationen & Systemd-Services einsammeln
for svc in phd2.service x11vnc-phd2.service term-vnc.service pins.service indi-panel.service; do
  [ -f "/etc/systemd/system/$svc" ] && cp -f "/etc/systemd/system/$svc" "$PKG_DIR/systemd/"
done
[ -f /etc/udev/rules.d/99-astro-hardware.rules ] && cp -f /etc/udev/rules.d/99-astro-hardware.rules "$PKG_DIR/udev/"
[ -f "$HOME/.PHDGuidingV2" ] && cp -f "$HOME/.PHDGuidingV2" "$PKG_DIR/configs/PHDGuidingV2.conf"
cp -f "$HOME/.indi/"*.xml "$PKG_DIR/configs/" 2>/dev/null || true

# 3. 1-Klick-Binär-Installer (nur Standard-Ubuntu-Pakete, null PPAs, null Kompilieren)
cat << 'INST' > "$PKG_DIR/install-release.sh"
#!/usr/bin/env bash
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE}")" && pwd)"

echo "=== 0. snapd restlos entfernen & per APT-Pinning sperren ==="
sudo systemctl stop snapd.service snapd.socket snapd.seeded.service 2>/dev/null || true
sudo apt-get purge -y snapd 2>/dev/null || true
sudo rm -rf /snap /var/snap /var/lib/snapd /var/cache/snapd /usr/lib/snapd "$HOME/snap"
printf 'Package: snapd\nPin: release a=*\nPin-Priority: -10\n' | sudo tee /etc/apt/preferences.d/nosnap.pref > /dev/null

echo "=== 1. Standard-Laufzeitpakete installieren (Ubuntu 24.04) ==="
sudo apt-get update
sudo apt-get install -y indi-bin samba xvfb x11vnc xterm matchbox-window-manager netcat-openbsd \
  libcfitsio-dev libnova-dev libusb-1.0-0-dev libopencv-dev libwxgtk3.2-dev libtesseract-dev libleptonica-dev \
  network-manager dnsmasq-base

sudo usermod -aG dialout "$USER"
grep -q "usbcore.autosuspend=-1" /etc/default/grub || {
  sudo sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="/GRUB_CMDLINE_LINUX_DEFAULT="usbcore.autosuspend=-1 /' /etc/default/grub
  sudo update-grub
}

echo "=== 2. Vorkompilierte Binaries, .NET 10, PHD2 & ASTAP einspielen ==="
rm -rf "$HOME/pins" "$HOME/.local/share/NINA"
mkdir -p "$HOME/.local/share" "$HOME/.indi" "$HOME/astro-images" "$HOME/test-fits" "$HOME/.config"
cp -a "$DIR/bins/pins" "$HOME/pins"
cp -a "$DIR/bins/NINA-data" "$HOME/.local/share/NINA"
cp -f "$DIR/test-fits/"*.fits "$HOME/test-fits/" 2>/dev/null || true
mkdir -p "$HOME/pins-t630-astro"
for sc in restart-astro.sh prepare-test-fits.sh fix-network-hp630.sh; do
  if [ -f "$DIR/scripts/$sc" ]; then
    install -m 755 "$DIR/scripts/$sc" "$HOME/$sc"
    install -m 755 "$DIR/scripts/$sc" "$HOME/pins-t630-astro/$sc"
  fi
done

sudo rm -rf /usr/share/dotnet && sudo cp -a "$DIR/bins/dotnet" /usr/share/dotnet
sudo ln -sf /usr/share/dotnet/dotnet /usr/bin/dotnet

sudo install -m 755 "$DIR/bins/phd2" /usr/bin/phd2
[ -f "$DIR/bins/phd2.bin" ] && sudo install -m 755 "$DIR/bins/phd2.bin" /usr/bin/phd2.bin
sudo ln -sf /usr/bin/phd2 /usr/local/bin/phd2
[ -d "$DIR/bins/phd2-share" ] && sudo rm -rf /usr/share/phd2 /usr/local/share/phd2 && sudo cp -a "$DIR/bins/phd2-share" /usr/share/phd2 && sudo ln -sfn /usr/share/phd2 /usr/local/share/phd2
sudo mkdir -p /usr/share/phd2
[ ! -s /usr/share/phd2/PHD2GuideHelp.zip ] && python3 -c 'import zipfile; z=zipfile.ZipFile("/tmp/PHD2GuideHelp.zip","w"); z.writestr("PHD2GuideHelp.hhp","[OPTIONS]\nTitle=PHD2 Help\n"); z.close()' && sudo mv -f /tmp/PHD2GuideHelp.zip /usr/share/phd2/PHD2GuideHelp.zip

sudo cp -a "$DIR/bins/usr-local-lib/"*.so* /usr/local/lib/ 2>/dev/null || true
sudo cp -an "$HOME/pins/External/linux-x64/"*.so* /usr/local/lib/ 2>/dev/null || true
sudo ldconfig

sudo dpkg-divert --local --rename --add /usr/bin/indi_simulator_ccd 2>/dev/null || true
sudo install -m 755 "$DIR/bins/indi_simulator_ccd" /usr/bin/indi_simulator_ccd
sudo install -m 755 "$DIR/bins/indi-web-panel.py" /usr/local/bin/indi-web-panel.py

if [ -d "$DIR/bins/astap" ]; then
  sudo rm -rf /opt/astap && sudo cp -a "$DIR/bins/astap" /opt/astap
  sudo ln -sf /opt/astap/astap_cli /usr/local/bin/astap_cli
fi
[ -d "$DIR/bins/astap-share" ] && sudo rm -rf /usr/share/astap && sudo cp -a "$DIR/bins/astap-share" /usr/share/astap

[ ! -f /usr/bin/indiserver.bin ] && sudo mv -f /usr/bin/indiserver /usr/bin/indiserver.bin
XISF_SO=$(find "$HOME/pins" -name "libXISF.so.*" | head -n 1)
printf '#!/usr/bin/env bash\nexport LD_PRELOAD=%s\nexec /usr/bin/indiserver.bin "$@"\n' "$XISF_SO" | sudo tee /usr/bin/indiserver > /dev/null
sudo chmod +x /usr/bin/indiserver

sudo tee /usr/share/indi/indi_myfocuserpro2.xml > /dev/null << 'XML'
<?xml version="1.0" encoding="UTF-8"?>
<driversList><devGroup group="Focusers"><device label="MyFocuserPro2" mdpd="true"><driver name="MyFocuserPro2">indi_myfocuserpro2_focus</driver><version>1.0</version></device></devGroup></driversList>
XML

echo "=== 3. Configs, Systemd-Dienste & Update-Schutz einrichten ==="
[ -f "$DIR/udev/99-astro-hardware.rules" ] && sudo cp -f "$DIR/udev/99-astro-hardware.rules" /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger --subsystem-match=tty

[ -f "$DIR/configs/PHDGuidingV2.conf" ] && cp -f "$DIR/configs/PHDGuidingV2.conf" "$HOME/.PHDGuidingV2"
cp -f "$DIR/configs/"*.xml "$HOME/.indi/" 2>/dev/null || true
sed -i "s|/home/[^/\"<]*|$HOME|g" "$HOME/.indi/"*.xml 2>/dev/null || true
for prof in "$HOME/.local/share/NINA/Profiles"/*.profile; do
  [ -f "$prof" ] && sed -i "s|<ImageFilePath>.*</ImageFilePath>|<ImageFilePath>$HOME/astro-images</ImageFilePath>|g" "$prof"
done
printf 'XDG_PICTURES_DIR="%s/astro-images"\n' "$HOME" > "$HOME/.config/user-dirs.dirs"

for svc in "$DIR/systemd/"*.service; do
  [ -f "$svc" ] && sudo sed -e "s|^User=.*|User=$USER|" -e "s|-passwd [^ ]*|-passwd ${VNC_PASS:-1234}|g" "$svc" | sudo tee "/etc/systemd/system/$(basename "$svc")" > /dev/null
done

echo "$USER ALL=(ALL) NOPASSWD: /sbin/shutdown, /sbin/reboot, /sbin/poweroff, /usr/bin/systemctl poweroff, /usr/bin/systemctl reboot" | sudo tee /etc/sudoers.d/pins-power > /dev/null
sudo chmod 0440 /etc/sudoers.d/pins-power

sudo systemctl disable --now apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service 2>/dev/null || true
sudo mkdir -p /etc/needrestart/conf.d
printf '$nrconf{restart} = "l";\n' | sudo tee /etc/needrestart/conf.d/99-no-auto-restart.conf > /dev/null

sudo systemctl daemon-reload
sudo systemctl enable --now phd2.service x11vnc-phd2.service term-vnc.service pins.service indi-panel.service
sudo apt-mark hold indi-bin

echo "=== 4. Samba ([astro]) & Netzwerk (Ethernet DHCP + Hotspot pins-T630) ==="
grep -q '^\[astro\]' /etc/samba/smb.conf || sudo tee -a /etc/samba/smb.conf > /dev/null << SMB
[astro]
   path = $HOME
   browseable = yes
   read only = no
   force user = $USER
SMB
sudo systemctl enable --now smbd
echo "Bitte Samba-Passwort fuer $USER vergeben:"
sudo smbpasswd -a "$USER" </dev/tty || true

sudo rm -f /etc/NetworkManager/conf.d/10-globally-managed-devices.conf
printf '[keyfile]\nunmanaged-devices=none\n' | sudo tee /etc/NetworkManager/conf.d/99-manage-all.conf > /dev/null
sudo systemctl enable --now NetworkManager
sudo systemctl restart NetworkManager
sleep 2

ETH_IF=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="ethernet"{print $1; exit}')
if [ -n "$ETH_IF" ]; then
  while sudo nmcli con delete wired-dhcp 2>/dev/null; do :; done
  sudo nmcli device set "$ETH_IF" managed yes
  sudo nmcli con add type ethernet ifname "$ETH_IF" con-name wired-dhcp autoconnect yes
  sudo nmcli con up wired-dhcp || true
fi

WIFI_IF=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"{print $1; exit}')
if [ -n "$WIFI_IF" ]; then
  while sudo nmcli con delete pins-hotspot 2>/dev/null; do :; done
  sudo nmcli device set "$WIFI_IF" managed yes
  sudo nmcli con add type wifi ifname "$WIFI_IF" con-name pins-hotspot autoconnect yes ssid "${HOTSPOT_SSID:-pins-T630}"
  sudo nmcli con modify pins-hotspot \
    802-11-wireless.mode ap 802-11-wireless.band bg 802-11-wireless.channel 6 802-11-wireless.powersave 2 \
    wifi-sec.key-mgmt wpa-psk wifi-sec.psk "${HOTSPOT_PASS:-astro1234}" \
    ipv4.method shared ipv4.addresses 10.42.0.1/24 connection.autoconnect yes
  sudo nmcli con up pins-hotspot || true
fi

echo "=== Offline-/Binär-Installation abgeschlossen! Bitte einmal 'sudo reboot' ausfuehren. ==="

mkdir -p "$HOME/pins-t630-astro"
for scr in setup-pins-astro.sh create-release-package.sh restart-astro.sh shutdown-astro.sh update-tns-package.sh check-versions.sh fix-network-hp630.sh prepare-test-fits.sh; do
  if [ -f "$DIR/$scr" ]; then
    cp -f "$DIR/$scr" "$HOME/pins-t630-astro/$scr"
    chmod +x "$HOME/pins-t630-astro/$scr"
    if [ "$scr" != "setup-pins-astro.sh" ] && [ "$scr" != "create-release-package.sh" ]; then
      cp -f "$DIR/$scr" "$HOME/$scr"
      chmod +x "$HOME/$scr"
    fi
  fi
done

# === Offline-Sternatlas & Framing-Cache wiederherstellen ===
for cache_dir in TnsCache FramingAssistantCache; do
  if [ -d "$DIR/nina-cache/$cache_dir" ]; then
    echo "Installiere Offline-Atlas-Cache: $cache_dir ..."
    mkdir -p "$HOME/.local/share/NINA"
    cp -rn "$DIR/nina-cache/$cache_dir" "$HOME/.local/share/NINA/"
  fi
done


INST
chmod +x "$PKG_DIR/install-release.sh"

tar $TAR_OPT "$OUT_FILE" -C /tmp pins-t630-release
rm -rf "$PKG_DIR"
ls -lh "$OUT_FILE"

# === Alle aktuellen Repo-Skripte in das Release-Paket aufnehmen ===
REL_REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for scr in setup-pins-astro.sh create-release-package.sh restart-astro.sh shutdown-astro.sh update-tns-package.sh check-versions.sh fix-network-hp630.sh prepare-test-fits.sh; do
  if [ -f "$REL_REPO_DIR/$scr" ]; then
    cp -f "$REL_REPO_DIR/$scr" "$STAGE_DIR/" 2>/dev/null || true
  fi
done

# === Offline-Sternatlas & Framing-Cache (falls vorhanden) in das Release-Paket aufnehmen ===
for cache_dir in TnsCache FramingAssistantCache; do
  if [ -d "$HOME/.local/share/NINA/$cache_dir" ]; then
    echo "Nehme $cache_dir in Release-Paket auf..."
    mkdir -p "$STAGE_DIR/nina-cache"
    cp -a "$HOME/.local/share/NINA/$cache_dir" "$STAGE_DIR/nina-cache/"
  fi
done
