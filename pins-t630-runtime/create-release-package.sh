#!/usr/bin/env bash
set -eo pipefail

PKG_DIR="/tmp/pins-t630-release"
OUT_DIR="$HOME/releases"
mkdir -p "$OUT_DIR"

if [ "${1:-}" = "--fast" ]; then
  OUT_FILE="$OUT_DIR/pins-t630-astro-release-$(date +%Y%m%d).tar"
  TAR_OPT="-cf"
else
  OUT_FILE="$OUT_DIR/pins-t630-astro-release-$(date +%Y%m%d).tar.gz"
  TAR_OPT="-czf"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

rm -rf "$PKG_DIR"
mkdir -p "$PKG_DIR"/{bins/usr-local-bin,bins/usr-local-lib,bins/usr-local-share,configs,systemd,udev,scripts,test-fits,nina-cache}

echo "=== START: Erstelle Release-Paket ($OUT_FILE) ==="
echo "[1/4] Sammle PINS, N.I.N.A., .NET, PHD2, INDI, OpenCV & ASTAP ein ..."

cp -a "$HOME/pins" "$PKG_DIR/bins/pins"
cp -a "$HOME/.local/share/NINA" "$PKG_DIR/bins/NINA-data"
rm -rf "$PKG_DIR/bins/NINA-data/Logs/"* "$PKG_DIR/bins/NINA-data/TnsCache" "$PKG_DIR/bins/NINA-data/FramingAssistantCache" 2>/dev/null || true
sed -i 's#n=e?{path:e}:{}#n={path:e||"$HOME"}#' "$PKG_DIR/bins/NINA-data/Plugins/3.0.0/Touch-N-Stars/app/assets/apiService-"*.js 2>/dev/null || true

cp -a /usr/share/dotnet "$PKG_DIR/bins/dotnet"

cp -a /usr/local/bin/indiserver* /usr/local/bin/indi_* /usr/local/bin/indi-web-panel.py /usr/local/bin/phd2* "$PKG_DIR/bins/usr-local-bin/" 2>/dev/null || true
[ -f /usr/bin/indi_simulator_ccd ] && [ ! -e "$PKG_DIR/bins/usr-local-bin/indi_simulator_ccd" ] && cp -f /usr/bin/indi_simulator_ccd "$PKG_DIR/bins/usr-local-bin/"

cp -a /usr/local/lib/libindi*.so* /usr/local/lib/libmount_nodtr.so /usr/local/lib/libASICamera2.so* /usr/local/lib/libSVBCameraSDK.so* /usr/local/lib/libEAFFocuser.so* /usr/local/lib/libEFWFilter.so* /usr/local/lib/libNitecrawlerSDK.so* /usr/local/lib/libnovas_c.so* /usr/local/lib/liboasis*.so* /usr/local/lib/libopencv_*.so* "$PKG_DIR/bins/usr-local-lib/" 2>/dev/null || true
[ -d /usr/local/lib/phd2 ] && cp -a /usr/local/lib/phd2 "$PKG_DIR/bins/usr-local-lib/phd2"
[ -d /usr/local/lib/indi ] && cp -a /usr/local/lib/indi "$PKG_DIR/bins/usr-local-lib/indi"

for d in /usr/local/share/phd2 /usr/share/phd2; do [ -d "$d" ] && cp -a "$d" "$PKG_DIR/bins/usr-local-share/phd2" && break; done
for d in /usr/local/share/indi /usr/share/indi; do [ -d "$d" ] && cp -a "$d" "$PKG_DIR/bins/usr-local-share/indi" && break; done

[ -d /opt/astap ] && sudo cp -a /opt/astap "$PKG_DIR/bins/astap" && sudo chown -R "$USER:$USER" "$PKG_DIR/bins/astap"
[ -d /usr/share/astap ] && sudo cp -a /usr/share/astap "$PKG_DIR/bins/astap-share" && sudo chown -R "$USER:$USER" "$PKG_DIR/bins/astap-share"

cp -f "$HOME/test-fits/"*.fits "$PKG_DIR/test-fits/" 2>/dev/null || true

echo "[2/4] Sammle Skripte, Systemd-Dienste, udev-Regeln, Configs & Sternatlas-Caches ein ..."
for sc in restart-astro.sh shutdown-astro.sh update-tns-package.sh check-versions.sh verify-astro.sh fix-network-hp630.sh prepare-test-fits.sh create-udev-auto.py create-udev-manual.sh; do
  for c in "$SCRIPT_DIR/$sc" "$REPO_DIR/pins-t630-runtime/$sc" "$HOME/pins-t630-runtime/$sc"; do
    [ -f "$c" ] && install -m 755 "$c" "$PKG_DIR/scripts/$sc" && break
  done
done
for c in "$REPO_DIR/pins-t630-create/setup-pins-astro.sh" "$HOME/pins-t630-create/setup-pins-astro.sh"; do
  [ -f "$c" ] && install -m 755 "$c" "$PKG_DIR/scripts/setup-pins-astro.sh" && break
done
for c in "$REPO_DIR/pins-t630-install/cleanup_ubuntu4next_try.sh" "$HOME/pins-t630-install/cleanup_ubuntu4next_try.sh"; do
  [ -f "$c" ] && install -m 755 "$c" "$PKG_DIR/scripts/cleanup_ubuntu4next_try.sh" && break
done

for svc in phd2.service x11vnc-phd2.service term-vnc.service pins.service indi-panel.service; do
  [ -f "/etc/systemd/system/$svc" ] && cp -f "/etc/systemd/system/$svc" "$PKG_DIR/systemd/"
done

for r in /etc/udev/rules.d/90-ckusb.rules /etc/udev/rules.d/99-asi.rules /etc/udev/rules.d/90-svbonyusb.rules /etc/udev/rules.d/99-svbonycam.rules; do
  [ -f "$r" ] && cp -f "$r" "$PKG_DIR/udev/"
done

[ -f "$HOME/.PHDGuidingV2" ] && cp -f "$HOME/.PHDGuidingV2" "$PKG_DIR/configs/PHDGuidingV2.conf"
cp -f "$HOME/.indi/"*.xml "$PKG_DIR/configs/" 2>/dev/null || true
for cache_dir in TnsCache FramingAssistantCache; do
  [ -d "$HOME/.local/share/NINA/$cache_dir" ] && cp -a "$HOME/.local/share/NINA/$cache_dir" "$PKG_DIR/nina-cache/"
done

echo "[3/4] Erzeuge install-release.sh & RELEASE-MANIFEST.txt ..."
cat << 'EOF' > "$PKG_DIR/install-release.sh"
#!/usr/bin/env bash
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -d "$SCRIPT_DIR/bins" ]; then RELEASE_DIR="$SCRIPT_DIR"; else RELEASE_DIR="/tmp/pins-t630-release"; fi
TARGET_USER="${USER}"
TARGET_HOME="${HOME}"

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

while true; do
  read -rsp "Samba-Passwort fuer $TARGET_USER (mind. 4 Zeichen) [astro1234]: " SMB_PASS </dev/tty || true
  echo
  SMB_PASS="${SMB_PASS:-astro1234}"
  [ "${#SMB_PASS}" -ge 4 ] && break
  echo "Fehler: Samba-Passwort muss mindestens 4 Zeichen lang sein."
done

sudo timedatectl set-timezone Europe/Berlin || true
sudo mkdir -p /etc/needrestart/conf.d
echo '$nrconf{restart} = "l";' | sudo tee /etc/needrestart/conf.d/99-no-auto-restart.conf >/dev/null

sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
  network-manager dnsmasq-base wireless-tools iw rfkill \
  x11vnc xvfb xterm matchbox-window-manager samba python3 python3-pip \
  libwxgtk3.2-1t64 libcfitsio10t64 libnova-0.16-0t64 libgsl27 libfftw3-double3 \
  libusb-1.0-0 libftdi1-2 libjpeg-turbo8 libtiff6 libpng16-16t64 libwebp7 \
  libcurl4t64 libssl3t64 libraw23t64 libdc1394-25 libgphoto2-6t64 \
  libicu74 libfontconfig1 libfreetype6 libgdiplus libc6-dev \
  libavcodec60 libavformat60 libavutil58 libswscale7 libwebpdemux2 libopenexr-3-1-30 libev4t64 libtesseract5

rm -rf "$TARGET_HOME/pins"
cp -a "$RELEASE_DIR/bins/pins" "$TARGET_HOME/pins"
chmod +x "$TARGET_HOME/pins/NINA" 2>/dev/null || true

sudo rm -rf /usr/share/dotnet
sudo cp -a "$RELEASE_DIR/bins/dotnet" /usr/share/dotnet
sudo ln -sf /usr/share/dotnet/dotnet /usr/local/bin/dotnet

sudo cp -a "$RELEASE_DIR/bins/usr-local-bin/"* /usr/local/bin/
sudo chmod +x /usr/local/bin/indiserver* /usr/local/bin/indi_* /usr/local/bin/indi-web-panel.py /usr/local/bin/phd2* 2>/dev/null || true

sudo cp -a "$RELEASE_DIR/bins/usr-local-lib/"* /usr/local/lib/
echo "/usr/local/lib" | sudo tee /etc/ld.so.conf.d/00-local-indi.conf >/dev/null
[ -d /usr/local/lib/phd2 ] && echo "/usr/local/lib/phd2" | sudo tee -a /etc/ld.so.conf.d/00-local-indi.conf >/dev/null
sudo ldconfig

[ -d "$RELEASE_DIR/bins/usr-local-share/phd2" ] && sudo rm -rf /usr/local/share/phd2 && sudo cp -a "$RELEASE_DIR/bins/usr-local-share/phd2" /usr/local/share/phd2
[ -d "$RELEASE_DIR/bins/usr-local-share/indi" ] && sudo rm -rf /usr/local/share/indi && sudo cp -a "$RELEASE_DIR/bins/usr-local-share/indi" /usr/local/share/indi
[ -d "$RELEASE_DIR/bins/astap" ] && sudo rm -rf /opt/astap && sudo cp -a "$RELEASE_DIR/bins/astap" /opt/astap && sudo ln -sf /opt/astap/astap /usr/local/bin/astap && sudo ln -sf /opt/astap/astap_cli /usr/local/bin/astap_cli
[ -d "$RELEASE_DIR/bins/astap-share" ] && sudo rm -rf /usr/share/astap && sudo cp -a "$RELEASE_DIR/bins/astap-share" /usr/share/astap

mkdir -p "$TARGET_HOME/.local/share" "$TARGET_HOME/pins-t630-runtime/test-fits" "$TARGET_HOME/astro-images" "$TARGET_HOME/test-fits"
rm -rf "$TARGET_HOME/.local/share/NINA"
cp -a "$RELEASE_DIR/bins/NINA-data" "$TARGET_HOME/.local/share/NINA"
for cache_dir in TnsCache FramingAssistantCache; do [ -d "$RELEASE_DIR/nina-cache/$cache_dir" ] && cp -a "$RELEASE_DIR/nina-cache/$cache_dir" "$TARGET_HOME/.local/share/NINA/"; done
[ "$TARGET_HOME" != "/home/hase" ] && grep -rl "/home/hase" "$TARGET_HOME/.local/share/NINA" 2>/dev/null | xargs -r sed -i "s|/home/hase|$TARGET_HOME|g" || true

cp -a "$RELEASE_DIR/scripts/"* "$TARGET_HOME/pins-t630-runtime/"
chmod +x "$TARGET_HOME/pins-t630-runtime/"*.sh "$TARGET_HOME/pins-t630-runtime/"*.py 2>/dev/null || true
cp -f "$RELEASE_DIR/test-fits/"*.fits "$TARGET_HOME/test-fits/" 2>/dev/null || true
cp -f "$RELEASE_DIR/test-fits/"*.fits "$TARGET_HOME/pins-t630-runtime/test-fits/" 2>/dev/null || true
[ -f "$RELEASE_DIR/configs/PHDGuidingV2.conf" ] && cp -f "$RELEASE_DIR/configs/PHDGuidingV2.conf" "$TARGET_HOME/.PHDGuidingV2"
mkdir -p "$TARGET_HOME/.indi" && cp -f "$RELEASE_DIR/configs/"*.xml "$TARGET_HOME/.indi/" 2>/dev/null || true

sudo cp -f "$RELEASE_DIR/udev/"*.rules /etc/udev/rules.d/ 2>/dev/null || true
echo 'ACTION=="add", SUBSYSTEM=="usb", ATTR{power/control}="on"' | sudo tee /etc/udev/rules.d/99-usb-no-suspend.rules >/dev/null
sudo systemctl disable --now ModemManager.service 2>/dev/null || true
sudo systemctl mask ModemManager.service 2>/dev/null || true
sudo udevadm control --reload-rules && sudo udevadm trigger
sudo usermod -aG dialout,plugdev,video "$TARGET_USER"
grep -q "^GRUB_CMDLINE_LINUX_DEFAULT=" /etc/default/grub || echo 'GRUB_CMDLINE_LINUX_DEFAULT=""' | sudo tee -a /etc/default/grub >/dev/null
grep -q "usbcore.autosuspend=-1" /etc/default/grub || sudo sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT="|GRUB_CMDLINE_LINUX_DEFAULT="usbcore.autosuspend=-1 |' /etc/default/grub
grep -q "usbfs_memory_mb=" /etc/default/grub || sudo sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT="|GRUB_CMDLINE_LINUX_DEFAULT="usbcore.usbfs_memory_mb=128 |' /etc/default/grub
sudo update-grub 2>/dev/null || true

if ! grep -q "^\[astro-images\]" /etc/samba/smb.conf 2>/dev/null; then
  printf "\n[astro-images]\n   path = %s/astro-images\n   browseable = yes\n   read only = no\n   guest ok = yes\n   force user = %s\n\n[%s]\n   path = %s\n   browseable = yes\n   read only = no\n   valid users = %s\n   force user = %s\n" "$TARGET_HOME" "$TARGET_USER" "$TARGET_USER" "$TARGET_HOME" "$TARGET_USER" "$TARGET_USER" | sudo tee -a /etc/samba/smb.conf >/dev/null
fi
mkdir -p "$TARGET_HOME/.vnc" && x11vnc -storepasswd "$VNC_PASS" "$TARGET_HOME/.vnc/passwd" >/dev/null
printf "%s\n%s\n" "$SMB_PASS" "$SMB_PASS" | sudo smbpasswd -a -s "${TARGET_USER:-$USER}" 2>/dev/null || true
sudo systemctl enable --now smbd 2>/dev/null || true

echo "$TARGET_USER ALL=(ALL) NOPASSWD: /sbin/shutdown, /sbin/reboot, /sbin/poweroff, /usr/sbin/shutdown, /usr/sbin/reboot, /usr/sbin/poweroff, /bin/systemctl restart pins.service, /bin/systemctl stop pins.service, /bin/systemctl start pins.service, /usr/bin/systemctl restart pins.service, /usr/bin/systemctl stop pins.service, /usr/bin/systemctl start pins.service" | sudo tee /etc/sudoers.d/pins-power >/dev/null
sudo chmod 440 /etc/sudoers.d/pins-power

sudo systemctl disable --now systemd-networkd-wait-online.service 2>/dev/null || true
sudo systemctl mask systemd-networkd-wait-online.service 2>/dev/null || true
sudo systemctl enable --now NetworkManager && sudo systemctl restart NetworkManager && sleep 2
while sudo nmcli con delete wired-dhcp 2>/dev/null; do :; done
ETH_IF=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="ethernet"{print $1; exit}')
[ -n "$ETH_IF" ] && sudo nmcli device set "$ETH_IF" managed yes && sudo nmcli con add type ethernet ifname "$ETH_IF" con-name wired-dhcp autoconnect yes && sudo nmcli con up wired-dhcp || true
while sudo nmcli con delete pins-hotspot 2>/dev/null; do :; done
WIFI_IF=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"{print $1; exit}')
if [ -n "$WIFI_IF" ]; then
  sudo nmcli radio wifi on || true; sudo rfkill unblock wifi || true; sudo nmcli device set "$WIFI_IF" managed yes
  sudo nmcli con add type wifi ifname "$WIFI_IF" con-name pins-hotspot autoconnect yes ssid "$HOTSPOT_SSID" 802-11-wireless.mode ap 802-11-wireless.band bg 802-11-wireless.channel 6 802-11-wireless.powersave 2 wifi-sec.key-mgmt wpa-psk wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.group ccmp wifi-sec.psk "$HOTSPOT_PASS" ipv4.method shared ipv4.addresses 10.42.0.1/24 ipv6.method ignore
  sudo nmcli con up pins-hotspot || true
fi

for svc in "$RELEASE_DIR/systemd/"*.service; do
  [ -f "$svc" ] && sed "s|/home/hase|$TARGET_HOME|g; s|User=hase|User=$TARGET_USER|g; s|-passwd 1234|-passwd $VNC_PASS|g" "$svc" | sudo tee "/etc/systemd/system/$(basename "$svc")" >/dev/null
done
sudo systemctl daemon-reload
for svc in phd2.service x11vnc-phd2.service term-vnc.service pins.service indi-panel.service; do [ -f "/etc/systemd/system/$svc" ] && sudo systemctl enable --now "$svc" || true; done
echo "=== FERTIG: Offline-Installation abgeschlossen! Bitte 'sudo reboot' ausfuehren. ==="
EOF
chmod +x "$PKG_DIR/install-release.sh"


{
  echo "=== PINS / N.I.N.A. X86 RELEASE MANIFEST ==="
  echo "Erstellt am : $(date '+%Y-%m-%d %H:%M:%S %Z') | Host: $(hostname)"
  /usr/share/dotnet/dotnet --list-runtimes 2>/dev/null || true
  ls -lh --time-style=long-iso "$HOME/pins/NINA" /usr/local/bin/phd2.bin /usr/local/bin/indiserver.bin /opt/astap/astap_cli 2>/dev/null || true
} > "$PKG_DIR/RELEASE-MANIFEST.txt"
cp -f "$PKG_DIR/RELEASE-MANIFEST.txt" "$OUT_DIR/pins-t630-astro-release-$(date +%Y%m%d)-MANIFEST.txt"

echo "[4/4] Packe Archiv $OUT_FILE ..."
tar $TAR_OPT "$OUT_FILE" -C /tmp pins-t630-release
rm -rf "$PKG_DIR"
ls -lh "$OUT_FILE"
