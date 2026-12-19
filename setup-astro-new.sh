#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CREATE_DIR="$HOME/pins-t630-create"
RUNTIME_DIR="$HOME/pins-t630-runtime"
INSTALL_DIR="$HOME/pins-t630-install"
mkdir -p "$CREATE_DIR/src" "$RUNTIME_DIR/logs" "$RUNTIME_DIR/test-fits" "$INSTALL_DIR"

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

echo "=== 1. snapd & ModemManager dauerhaft deaktivieren ==="
sudo systemctl stop snapd.service snapd.socket snapd.seeded.service 2>/dev/null || true
sudo apt-get purge -y snapd indi-bin 2>/dev/null || true
sudo rm -rf /snap /var/snap /var/lib/snapd /var/cache/snapd /usr/lib/snapd "$HOME/snap"
printf 'Package: snapd\nPin: release a=*\nPin-Priority: -10\n' | sudo tee /etc/apt/preferences.d/nosnap.pref >/dev/null
sudo systemctl disable --now ModemManager.service 2>/dev/null || true
sudo systemctl mask ModemManager.service 2>/dev/null || true

echo "=== 2. System-Pakete, INDI-2.1.9-Build-Deps, VNC & Samba ==="
sudo apt-get update
sudo apt-get install -y git curl wget unzip build-essential gcc python3 python3-serial \
  cmake ninja-build software-properties-common libtesseract-dev libleptonica-dev samba \
  xvfb x11vnc matchbox-window-manager netcat-openbsd xterm \
  libcfitsio-dev libnova-dev libusb-1.0-0-dev libopencv-dev \
  zlib1g-dev libjpeg-dev libgsl-dev libcurl4-gnutls-dev libfftw3-dev \
  libftdi1-dev libgps-dev libraw-dev libdc1394-dev libgphoto2-dev \
  libboost-dev libboost-regex-dev libev-dev

if ! dotnet --list-sdks 2>/dev/null | grep -q "10.0.400"; then
  P=$(printf 'http%s' 's:')
  H=$(printf '//raw.githubusercontent%s' '.com')
  curl -fsSL "${P}${H}/dotnet/install-scripts/main/src/dotnet-install.sh" -o /tmp/dotnet-install.sh
  sudo bash /tmp/dotnet-install.sh --version 10.0.400 --install-dir /usr/share/dotnet
  sudo ln -sf /usr/share/dotnet/dotnet /usr/bin/dotnet
  rm -f /tmp/dotnet-install.sh
fi

echo "=== 3. PINS-Basis-Installation ==="
if [ ! -f "$HOME/pins/NINA.dll" ]; then
  P=$(printf 'http%s' 's:')
  H=$(printf '//github%s' '.com')
  [ ! -d "$CREATE_DIR/src/pins-src" ] && git clone "${P}${H}/nitr57/pins.git" "$CREATE_DIR/src/pins-src"
  export PATH="$HOME/.dotnet:$PATH"
  chmod +x "$CREATE_DIR/src/pins-src/build-and-install-pins-x64.sh"
  (cd "$CREATE_DIR/src/pins-src" && ./build-and-install-pins-x64.sh || sudo apt-get install -f -y)
fi

echo "=== 4. Rechte & GRUB USB-Parameter ==="
sudo usermod -aG dialout "$USER"
grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub || echo 'GRUB_CMDLINE_LINUX_DEFAULT=""' | sudo tee -a /etc/default/grub >/dev/null
grep -q 'usbcore.autosuspend=-1' /etc/default/grub || sudo sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT="|GRUB_CMDLINE_LINUX_DEFAULT="usbcore.autosuspend=-1 |' /etc/default/grub
grep -q 'usbfs_memory_mb=' /etc/default/grub || sudo sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT="|GRUB_CMDLINE_LINUX_DEFAULT="usbcore.usbfs_memory_mb=128 |' /etc/default/grub
sudo update-grub
