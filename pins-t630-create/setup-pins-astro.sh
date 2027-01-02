#!/bin/bash
set -e
sudo timedatectl set-timezone Europe/Berlin || true

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CREATE_DIR="$HOME/pins-t630-create"
RUNTIME_DIR="$HOME/pins-t630-runtime"
INSTALL_DIR="$HOME/pins-t630-install"
mkdir -p "$CREATE_DIR/src" "$RUNTIME_DIR/logs" "$RUNTIME_DIR/test-fits" "$INSTALL_DIR"

if [ ! -d "$CREATE_DIR/systemd" ] || [ ! -f "$RUNTIME_DIR/update-tns-package.sh" ]; then
  command -v git >/dev/null 2>&1 || (sudo apt-get update && sudo apt-get install -y git)
  GH=$(printf "%s://%s.%s/%s" "https" "github" "com" "mmxo/pins-t630-astro.git")
  rm -rf /tmp/pins-repo-boot
  git clone --depth 1 "$GH" /tmp/pins-repo-boot
  cp -rn /tmp/pins-repo-boot/pins-t630-create/. "$CREATE_DIR/" 2>/dev/null || true
  cp -rf /tmp/pins-repo-boot/pins-t630-runtime/. "$RUNTIME_DIR/"
  cp -rf /tmp/pins-repo-boot/pins-t630-install/. "$INSTALL_DIR/"
  chmod +x "$CREATE_DIR/"*.sh "$RUNTIME_DIR/"*.sh "$RUNTIME_DIR/"*.py "$INSTALL_DIR/"*.sh 2>/dev/null || true
  rm -rf /tmp/pins-repo-boot
fi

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
  read -rsp "VNC-Passwort (1-8 Zeichen) [1234]: " VNC_PASS </dev/tty || true
  echo
  VNC_PASS="${VNC_PASS:-1234}"
  [ "${#VNC_PASS}" -ge 1 ] && [ "${#VNC_PASS}" -le 8 ] && break
  echo "Fehler: VNC-Passwort darf maximal 8 Zeichen lang sein."
done

while true; do
  read -rsp "Samba-Passwort fuer $USER (mind. 4 Zeichen) [astro1234]: " SMB_PASS </dev/tty || true
  echo
  SMB_PASS="${SMB_PASS:-astro1234}"
  [ "${#SMB_PASS}" -ge 4 ] && break
  echo "Fehler: Samba-Passwort muss mindestens 4 Zeichen lang sein."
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
  libboost-dev libboost-regex-dev libev-dev \
  libwxgtk3.2-dev libwxgtk-webview3.2-dev gettext pkg-config libudev-dev libv4l-dev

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
export INDI_ENABLE_XISF=false
export LIBXISF_AUTO_UPGRADE_IF_OLD=false
  chmod +x "$CREATE_DIR/src/pins-src/build-and-install-pins-x64.sh"
  (cd "$CREATE_DIR/src/pins-src" && INDI_ENABLE_XISF=false LIBXISF_AUTO_UPGRADE_IF_OLD=false ./build-and-install-pins-x64.sh || sudo apt-get install -f -y)
fi

echo "=== 4. Rechte & GRUB USB-Parameter ==="
sudo usermod -aG dialout "$USER"
grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub || echo 'GRUB_CMDLINE_LINUX_DEFAULT=""' | sudo tee -a /etc/default/grub >/dev/null
grep -q 'usbcore.autosuspend=-1' /etc/default/grub || sudo sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT="|GRUB_CMDLINE_LINUX_DEFAULT="usbcore.autosuspend=-1 |' /etc/default/grub
grep -q 'usbfs_memory_mb=' /etc/default/grub || sudo sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT="|GRUB_CMDLINE_LINUX_DEFAULT="usbcore.usbfs_memory_mb=128 |' /etc/default/grub
sudo update-grub
echo "=== 5. Hardware udev-Regeln & serielle Erkennung ==="
sudo rm -f /etc/udev/rules.d/99-astro-devices.rules /etc/udev/rules.d/99-astro-hardware.rules
for r in 90-svbonyusb.rules 99-svbonycam.rules 99-asi.rules; do
  [ -f "$SCRIPT_DIR/udev/$r" ] && sudo cp -f "$SCRIPT_DIR/udev/$r" "/etc/udev/rules.d/$r"
done
[ -f "$SCRIPT_DIR/sdk/svbony/90-ckusb.rules" ] && sudo cp -f "$SCRIPT_DIR/sdk/svbony/90-ckusb.rules" /etc/udev/rules.d/
if [ -f "$SCRIPT_DIR/sdk/svbony/libSVBCameraSDK.so" ]; then
  mkdir -p "$HOME/pins/External/linux-x64"
  sudo install -m 755 "$SCRIPT_DIR/sdk/svbony/libSVBCameraSDK.so" /usr/local/lib/libSVBCameraSDK.so
  install -m 755 "$SCRIPT_DIR/sdk/svbony/libSVBCameraSDK.so" "$HOME/pins/libSVBCameraSDK.so"
  mkdir -p "$HOME/pins/External/linux-x64"
  install -m 755 "$SCRIPT_DIR/sdk/svbony/libSVBCameraSDK.so" "$HOME/pins/External/linux-x64/libSVBCameraSDK.so"
fi
echo 'ACTION=="add", SUBSYSTEM=="usb", ATTR{power/control}="on"' | sudo tee /etc/udev/rules.d/99-usb-no-suspend.rules >/dev/null
sudo udevadm control --reload-rules && sudo udevadm trigger

echo "=== 6. NINA.INDI-FIFO-Patch, OpenCvSharpExtern & libmount_nodtr.so ==="
cd "$CREATE_DIR/src/pins-src"
python3 -c '
p = "NINA.INDI/INDIClient.cs"
s = open(p).read()
o = "if (!WriteFifoCommand($\"start {driverName}\", TimeSpan.FromSeconds(5))) {"
n = "var execPath = driverName.StartsWith(\"/\") ? driverName : $\"/usr/local/bin/{driverName}\";\n                if (!WriteFifoCommand($\"start {execPath}\", TimeSpan.FromSeconds(5))) {"
if o in s and n not in s:
    open(p, "w").write(s.replace(o, n, 1))
'
SDK_VER=$(dotnet --list-sdks | awk '/^10\./ {print $1; exit}')
[ -n "$SDK_VER" ] && sed -i "s/\"10\.0\.[0-9]*\"/\"$SDK_VER\"/" global.json
dotnet restore NINA/NINA.csproj -r linux-x64
dotnet build System.Windows.Compat/System.Windows.Compat.csproj -c Release -r linux-x64 --no-restore
dotnet build NINA/NINA.csproj -c Release -r linux-x64 --no-restore
dotnet publish NINA/NINA.csproj -c Release -r linux-x64 --no-build -o "$HOME/pins"
find "$HOME/.nuget/packages" "$CREATE_DIR/src/pins-src" -path "*/linux-x64/native/*.so" -exec cp -af {} "$HOME/pins/" \;
dotnet build NINA.INDI/NINA.INDI.csproj -c Release -o "$HOME/pins/"
[ -d "$HOME/.local/share/NINA/Plugins" ] && find "$HOME/.local/share/NINA/Plugins" -name "NINA.INDI.dll" -exec cp -f "$HOME/pins/NINA.INDI.dll" {} \;

mkdir -p "$HOME/pins/External/linux-x64"
if [ ! -f /usr/local/lib/libOpenCvSharpExtern.so ]; then
  OCS_VER=$(find "$HOME/.nuget/packages/opencvsharp4" -maxdepth 1 -mindepth 1 -printf "%f\n" 2>/dev/null | sort -V | tail -n 1)
  rm -rf /tmp/opencvsharp-src /tmp/build-ocs
  P=$(printf 'http%s' 's:'); H=$(printf '//github%s' '.com')
  git clone --depth 1 --branch "${OCS_VER}" "${P}${H}/shimat/opencvsharp.git" /tmp/opencvsharp-src || { rm -rf /tmp/opencvsharp-src && git clone --depth 1 "${P}${H}/shimat/opencvsharp.git" /tmp/opencvsharp-src; }
  rm -f /tmp/opencvsharp-src/src/OpenCvSharpExtern/xfeatures2d*.cpp /tmp/opencvsharp-src/src/OpenCvSharpExtern/aruco*.cpp
  sed -i '/opencv2\/xfeatures2d/d' /tmp/opencvsharp-src/src/OpenCvSharpExtern/include_opencv.h
  cmake -S /tmp/opencvsharp-src/src -B /tmp/build-ocs -G Ninja -DCMAKE_BUILD_TYPE=Release
  cmake --build /tmp/build-ocs -j"$(nproc)"
  sudo install -m 755 /tmp/build-ocs/OpenCvSharpExtern/libOpenCvSharpExtern.so /usr/local/lib/libOpenCvSharpExtern.so
  sudo ldconfig
  rm -rf /tmp/opencvsharp-src /tmp/build-ocs
fi
install -m 755 /usr/local/lib/libOpenCvSharpExtern.so "$HOME/pins/External/linux-x64/libOpenCvSharpExtern.so"
ln -sf "$HOME/pins/External/linux-x64/libOpenCvSharpExtern.so" "$HOME/pins/libOpenCvSharpExtern.so"
ln -sf "$HOME/pins/External/linux-x64/libOpenCvSharpExtern.so" "$HOME/pins/OpenCvSharpExtern.so"
find "$HOME/pins/External/linux-x64" -type f -name "*.so*" -exec ln -sf {} "$HOME/pins/" \;

cat << 'NODTR' > /tmp/mount_nodtr.c
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdarg.h>
#include <sys/ioctl.h>
int ioctl(int fd, unsigned long req, ...) {
    static int (*real_ioctl)(int, unsigned long, ...) = 0;
    if (!real_ioctl) real_ioctl = dlsym(RTLD_NEXT, "ioctl");
    va_list ap; va_start(ap, req); void *arg = va_arg(ap, void *); va_end(ap);
    if ((req == TIOCMBIS || req == TIOCMBIC || req == TIOCMSET) && arg) {
        int bits = *(int *)arg;
        if (bits & TIOCM_DTR) {
            bits &= ~TIOCM_DTR;
            if (req != TIOCMSET && bits == 0) return 0;
            return real_ioctl(fd, req, &bits);
        }
    }
    return real_ioctl(fd, req, arg);
}
NODTR
gcc -shared -fPIC -O2 /tmp/mount_nodtr.c -o /tmp/libmount_nodtr.so -ldl
sudo install -m 755 /tmp/libmount_nodtr.so /usr/local/lib/libmount_nodtr.so
rm -f /tmp/mount_nodtr.c /tmp/libmount_nodtr.so
P=$(printf 'http%s' 's:'); H=$(printf '//github%s' '.com')
[ ! -d "$CREATE_DIR/src/pins.external/.git" ] && git clone --depth 1 "${P}${H}/nitr57/pins.external.git" "$CREATE_DIR/src/pins.external"
find "$CREATE_DIR/src/pins.external/linux-x64" -type f -name "*.so*" -exec cp -af {} "$HOME/pins/" \;
find "$CREATE_DIR/src/pins.external/linux-x64" -type f -name "*.so*" -exec sudo cp -af {} /usr/local/lib/ \;
sudo ln -sf "$(ls /usr/local/lib/libSVBCameraSDK.so.* 2>/dev/null | head -n 1)" /usr/local/lib/libSVBCameraSDK.so 2>/dev/null || true
sudo ldconfig

echo "=== 7. Einheitlicher INDI 2.1.9 Core Build & CCD Simulator C++-Patches ==="
INDI_SRC="$CREATE_DIR/src/pins-src/artifacts/src/indi"
P=$(printf "http%s" "s:"); H=$(printf "//github%s" ".com")
[ ! -d "$INDI_SRC/.git" ] && git clone --depth 1 --branch v2.1.9 "${P}${H}/indilib/indi.git" "$INDI_SRC"
if [ -d "$INDI_SRC/.git" ]; then
  git -C "$INDI_SRC" fetch --all --tags --prune
  git -C "$INDI_SRC" checkout -f v2.1.9
  [ -f "$SCRIPT_DIR/patches/patch-ccd-simulator.py" ] && python3 "$SCRIPT_DIR/patches/patch-ccd-simulator.py"
  for pkg in libxisf-dev libxisf0; do
    if dpkg -s "$pkg" >/dev/null 2>&1; then
      sudo apt-get purge -y "$pkg"
    fi
  done
  rm -rf "$INDI_SRC/build"
  cmake -S "$INDI_SRC" -B "$INDI_SRC/build" -G Ninja -DCMAKE_INSTALL_PREFIX=/usr/local -DCMAKE_BUILD_TYPE=Release -DINDI_BUILD_XISF=OFF -DCMAKE_DISABLE_FIND_PACKAGE_LibXISF=TRUE
  cmake --build "$INDI_SRC/build" -j"$(nproc)"
  sudo cmake --install "$INDI_SRC/build"
  # --- Ensure /usr/local/lib INDI priority and clean orphan libs ---
  for f in /usr/lib/x86_64-linux-gnu/libindidriver.so* /usr/lib/x86_64-linux-gnu/libindiAlignmentDriver.so* /usr/lib/x86_64-linux-gnu/libindiclient.so* /usr/lib/x86_64-linux-gnu/libindidriver.a; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    if ! dpkg -S "$f" >/dev/null 2>&1; then
      sudo rm -f "$f"
    fi
  done
  echo "/usr/local/lib" | sudo tee /etc/ld.so.conf.d/00-local-indi.conf >/dev/null
  sudo ldconfig
  PHD2_SRC="$CREATE_DIR/src/phd2-src"
  [ ! -d "$PHD2_SRC/.git" ] && git clone --depth 1 "${P}${H}/OpenPHDGuiding/phd2.git" "$PHD2_SRC"
  if [ ! -x /usr/local/bin/phd2 ]; then
    rm -rf "$PHD2_SRC/build"
    PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:${PKG_CONFIG_PATH:-}" cmake -S "$PHD2_SRC" -B "$PHD2_SRC/build" -G Ninja -DCMAKE_INSTALL_PREFIX=/usr/local -DCMAKE_BUILD_TYPE=Release -DUSE_SYSTEM_LIBINDI=ON
    cmake --build "$PHD2_SRC/build" -j"$(nproc)"
    sudo cmake --install "$PHD2_SRC/build"
    sudo ln -sf /usr/local/bin/phd2 /usr/bin/phd2
  fi
  printf '/usr/local/lib\n/usr/local/lib/phd2\n' | sudo tee /etc/ld.so.conf.d/00-local-indi.conf >/dev/null
  sudo ldconfig
  [ -f /usr/bin/indi_simulator_ccd ] && sudo cp -f /usr/local/bin/indi_simulator_ccd /usr/bin/indi_simulator_ccd
  sudo ln -sf /usr/local/bin/indi_lx200generic /usr/local/bin/indi_lx200_OnStep
  ASI_X64=$(find "$CREATE_DIR/src/pins.external/linux-x64" "$HOME/pins" -name "libASICamera2.so*" 2>/dev/null | head -n 1)
  [ -n "$ASI_X64" ] && sudo cp -f "$ASI_X64" /usr/local/lib/libASICamera2.so
  if [ -f "$SCRIPT_DIR/sdk/svbony/libSVBCameraSDK.so" ]; then
    sudo rm -f /usr/local/lib/libSVBCameraSDK.so*
    sudo install -m 755 "$SCRIPT_DIR/sdk/svbony/libSVBCameraSDK.so" /usr/local/lib/libSVBCameraSDK.so
  fi
  sudo ldconfig
fi

echo "=== 8. indiserver DTR-Wrapper, Runtime-Ordner & Web-Panel ==="
if [ -f /usr/local/bin/indiserver ] && [ ! -f /usr/local/bin/indiserver.bin ]; then
  sudo mv -f /usr/local/bin/indiserver /usr/local/bin/indiserver.bin
fi
cat << 'WRAP' | sudo tee /usr/local/bin/indiserver > /dev/null
#!/bin/bash
export LD_PRELOAD=/usr/local/lib/libmount_nodtr.so
exec /usr/local/bin/indiserver.bin "$@"
WRAP
sudo chmod +x /usr/local/bin/indiserver

sudo mkdir -p /usr/local/share/indi
sudo tee /usr/local/share/indi/indi_myfocuserpro2.xml > /dev/null << 'XML'
<?xml version="1.0" encoding="UTF-8"?>
<driversList><devGroup group="Focusers"><device label="MyFocuserPro2" mdpd="true"><driver name="MyFocuserPro2">indi_myfocuserpro2_focus</driver><version>2.1.9</version></device></devGroup></driversList>
XML

RUNTIME_SRC="$SCRIPT_DIR/../pins-t630-runtime"
[ ! -d "$RUNTIME_SRC" ] && RUNTIME_SRC="$SCRIPT_DIR/../runtime"
[ ! -d "$RUNTIME_SRC" ] && RUNTIME_SRC="$SCRIPT_DIR"
if [ "$(realpath -m "$RUNTIME_SRC")" != "$(realpath -m "$RUNTIME_DIR")" ]; then
  cp -f "$RUNTIME_SRC/"*.sh "$RUNTIME_SRC/"*.py "$RUNTIME_DIR/" 2>/dev/null || true
  cp -rf "$RUNTIME_SRC/test-fits/"*.fits "$RUNTIME_DIR/test-fits/" 2>/dev/null || true
fi
chmod +x "$RUNTIME_DIR/"*.sh "$RUNTIME_DIR/"*.py 2>/dev/null || true
[ -x "$RUNTIME_DIR/prepare-test-fits.sh" ] && "$RUNTIME_DIR/prepare-test-fits.sh" || true
if [ "$(realpath -m "$SCRIPT_DIR/../pins-t630-install")" != "$(realpath -m "$INSTALL_DIR")" ]; then
  [ -f "$SCRIPT_DIR/../pins-t630-install/install-release.sh" ] && install -m 755 "$SCRIPT_DIR/../pins-t630-install/install-release.sh" "$INSTALL_DIR/install-release.sh"
  [ -f "$SCRIPT_DIR/../pins-t630-install/cleanup_ubuntu4next_try.sh" ] && install -m 755 "$SCRIPT_DIR/../pins-t630-install/cleanup_ubuntu4next_try.sh" "$INSTALL_DIR/cleanup_ubuntu4next_try.sh"
fi
printf 'export PATH="$HOME/pins-t630-runtime:$PATH"\n' | sudo tee /etc/profile.d/pins-runtime.sh >/dev/null

mkdir -p "$HOME/.indi" "$HOME/.config" "$HOME/Documents"
[ -f "$SCRIPT_DIR/configs/PHDGuidingV2.conf" ] && cp -f "$SCRIPT_DIR/configs/PHDGuidingV2.conf" "$HOME/.PHDGuidingV2"
cp -f "$SCRIPT_DIR/configs/indi/"*.xml "$HOME/.indi/" 2>/dev/null || true
sudo install -m 755 "$SCRIPT_DIR/configs/indi-web-panel.py" /usr/local/bin/indi-web-panel.py
sudo sed "s/^User=.*/User=$USER/" "$SCRIPT_DIR/systemd/indi-panel.service" | sudo tee /etc/systemd/system/indi-panel.service > /dev/null
printf 'XDG_DOCUMENTS_DIR="$HOME"\n' > "$HOME/.config/user-dirs.dirs"

echo "=== 9. Systemd-Dienste (PHD2 Headless, VNC & PINS) ==="
sudo systemctl disable --now sysupdate-api.service 2>/dev/null || true
sudo apt-mark hold pins 2>/dev/null || true

sudo tee /etc/systemd/system/phd2.service > /dev/null << SVC
[Unit]
Description=PHD2 Guiding Daemon (Headless)
Before=pins.service
After=network.target

[Service]
Type=simple
User=$USER
ExecStartPre=-/bin/rm -f /tmp/*phd2* /tmp/*PHD2* $HOME/phd2.* $HOME/.PHDGuidingV2-instance* /tmp/xvfb-phd2.auth
ExecStart=/usr/bin/xvfb-run -n 99 -f /tmp/xvfb-phd2.auth -s "-screen 0 1280x800x24" /bin/sh -c 'matchbox-window-manager -use_titlebar no & exec /usr/local/bin/phd2'
Restart=always
RestartSec=3
ExecStop=-/bin/sh -c 'pkill -TERM -x phd2.bin 2>/dev/null; sleep 2'
TimeoutStopSec=10

[Install]
WantedBy=multi-user.target
SVC

sudo tee /etc/systemd/system/x11vnc-phd2.service > /dev/null << VNC
[Unit]
Description=x11vnc for PHD2 Xvfb Display
After=phd2.service
Requires=phd2.service

[Service]
Type=simple
User=$USER
ExecStartPre=/bin/sh -c 'for i in \$(seq 1 15); do [ -f /tmp/xvfb-phd2.auth ] && exit 0; sleep 1; done; exit 1'
ExecStart=/usr/bin/x11vnc -display :99 -auth /tmp/xvfb-phd2.auth -rfbport 5901 -passwd ${VNC_PASS:-1234} -noxdamage -shared -forever
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
VNC

echo "$USER ALL=(ALL) NOPASSWD: /sbin/shutdown, /sbin/reboot, /sbin/poweroff, /usr/bin/systemctl poweroff, /usr/bin/systemctl reboot" | sudo tee /etc/sudoers.d/pins-power > /dev/null
sudo chmod 0440 /etc/sudoers.d/pins-power
sudo mkdir -p /usr/share/phd2
[ ! -s /usr/share/phd2/PHD2GuideHelp.zip ] && python3 -c 'import zipfile; z=zipfile.ZipFile("/tmp/PHD2GuideHelp.zip","w"); z.writestr("PHD2GuideHelp.hhp","[OPTIONS]\nTitle=PHD2 Help\n"); z.close()' && sudo mv -f /tmp/PHD2GuideHelp.zip /usr/share/phd2/PHD2GuideHelp.zip
sudo sed -e "s/^User=.*/User=$USER/" -e "/^User=/a WorkingDirectory=$HOME/pins-t630-runtime" -e "s|-passwd [^ ]*|-passwd ${VNC_PASS:-1234}|g" "$SCRIPT_DIR/systemd/term-vnc.service" | sudo tee /etc/systemd/system/term-vnc.service > /dev/null
cat << PINS | sudo tee /etc/systemd/system/pins.service > /dev/null
[Unit]
Description=PINS / N.I.N.A. Core Service
After=network.target phd2.service
Wants=phd2.service

[Service]
Type=simple
User=$USER
WorkingDirectory=$HOME/pins
Environment=DOTNET_ROOT=/usr/share/dotnet
Environment=LD_LIBRARY_PATH=$HOME/pins:/usr/local/lib
ExecStart=$HOME/pins/NINA
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
PINS

sudo systemctl daemon-reload
sudo systemctl enable --now indi-panel.service phd2.service x11vnc-phd2.service term-vnc.service pins.service

echo "=== 10. Touch 'N' Stars (Linux-x64 Plugin + 6.7.3-stable WebApp) & Advanced API bauen ==="
PLUGINS_DIR="$HOME/.local/share/NINA/Plugins/3.0.0"
TNS_DIR="$PLUGINS_DIR/Touch-N-Stars"
API_DIR="$PLUGINS_DIR/Advanced API"
NINA_PLUG_SRC="$CREATE_DIR/src/pins-src/NINA.Plugins"
TNS_SRC="$CREATE_DIR/src/tns-build-src"
rm -rf "$CREATE_DIR/src/pins-src/artifacts/src/N.I.N.A-Plugin-for-Touch-N-Stars" "$CREATE_DIR/src/pins-src/artifacts/src/ninaAPI"
mkdir -p "$TNS_DIR/app" "$API_DIR" "$NINA_PLUG_SRC" "$TNS_SRC"

if ! command -v node >/dev/null 2>&1 || [ "$(node -v | tr -d 'v' | cut -d. -f1)" -lt 20 ]; then
  P=$(printf 'http%s' 's:'); H=$(printf '//deb.nodesource%s' '.com')
  curl -fsSL "${P}${H}/setup_20.x" | sudo -E bash - && sudo apt-get install -y nodejs
fi

P=$(printf 'http%s' 's:'); H=$(printf '//github%s' '.com')
[ ! -d "$NINA_PLUG_SRC/Touch-N-Stars/.git" ] && git clone --branch develop --single-branch "${P}${H}/nitr57/N.I.N.A-Plugin-for-Touch-N-Stars.git" "$NINA_PLUG_SRC/Touch-N-Stars"
REAL_SRC="$(realpath "$CREATE_DIR/src/pins-src")"
dotnet build "$REAL_SRC/NINA/NINA.csproj" -c Release -m:1 -p:ProduceReferenceAssembly=false
dotnet build "$REAL_SRC/NINA.Plugins/Touch-N-Stars/Touch-N-Stars/Touch-N-Stars.csproj" -c Release -m:1 -p:ProduceReferenceAssembly=false -o "$TNS_DIR/"

[ ! -d "$NINA_PLUG_SRC/ninaAPI/.git" ] && git clone "${P}${H}/nitr57/ninaAPI.git" "$NINA_PLUG_SRC/ninaAPI"
dotnet build "$REAL_SRC/NINA.Plugins/ninaAPI/ninaAPI/ninaAPI.csproj" -c Release -m:1 -p:ProduceReferenceAssembly=false

[ ! -d "$TNS_SRC/Touch-N-Stars/.git" ] && git clone "${P}${H}/Touch-N-Stars/Touch-N-Stars.git" "$TNS_SRC/Touch-N-Stars"
cd "$TNS_SRC/Touch-N-Stars"
git fetch --tags && git checkout -f 6.7.3-stable
python3 - << 'PATCH'
pv = "src/plugins/vnc-remote/views/vnc-remote.vue"
tv = open(pv).read().replace("'6080'", "'5901'"); open(pv, "w").write(tv)
pg = "src/components/guider/PHD2/Phd2GuiderLayout.vue"
tg = open(pg).read().replace("bottom: '0', // Go all the way to bottom", "bottom: statusBarStore.activePanel ? 'calc(var(--above-statusbar) + 21rem)' : 'var(--above-statusbar)',")
if "useStatusBarStore" not in tg:
    tg = tg.replace("import { useSettingsStore } from '@/store/settingsStore';", "import { useSettingsStore } from '@/store/settingsStore';\nimport { useStatusBarStore } from '@/store/statusBarStore';\nconst statusBarStore = useStatusBarStore();")
open(pg, "w").write(tg)
for f in ["src/services/apiPinsService.js", "src/services/api/core.js", "src/services/websocketMountControl.js"]:
    t = open(f).read().replace("settingsStore.connection.port", "5000")
    open(f, "w").write(t)
for f in ["src/services/websocketMountControl.js", "src/components/mount/moveAxis.vue"]:
    t = open(f).read().replace("store.isPINS", "false").replace("!false", "!store.isPINS")
    open(f, "w").write(t)
p1 = "src/services/apiPinsService.js"
t1 = open(p1).read().replace("const data = await res.json();", "if (!res.ok) return { Success: true, Response: [] };\n      const data = await res.json();")
open(p1, "w").write(t1)
p2 = "src/components/equipment/SettingsSerialConnection.vue"
t2 = open(p2).read().replace("if (!port || port === MANUAL_PORT || ports.length === 0) {", "if (!port || port === MANUAL_PORT) {").replace('@change="setDevicePort"', '@change="setDevicePort"\n          @keyup.enter="setDevicePort"')
open(p2, "w").write(t2)
p3 = "src/services/api/filesystem.js"
t3 = open(p3).read().replace("      return [];\n    } catch (error) {", "      return [{Port:'/dev/mount',Description:'Mount (udev)'},{Port:'/dev/focusser',Description:'Focuser (udev)'},{Port:'/dev/ttyUSB0',Description:'USB Serial 0'},{Port:'/dev/ttyUSB1',Description:'USB Serial 1'}];\n    } catch (error) {")
open(p3, "w").write(t3)
PATCH
NIP_PATCH="$SCRIPT_DIR/patches/number-input-picker-commit-on-blur.patch"
if [ -f "$NIP_PATCH" ] && git apply --check "$NIP_PATCH" 2>/dev/null; then
  git apply "$NIP_PATCH"
fi
npm ci && npm run build:app
sed -i 's#n=e?{path:e}:{}#n={path:e||"/home/hase"}#' dist/assets/apiService-*.js
rm -rf "$TNS_DIR/app/"* && cp -a dist/. "$TNS_DIR/app/"

find "$PLUGINS_DIR" -name "NINA.INDI.dll" -exec cp -f "$HOME/pins/NINA.INDI.dll" {} \;
rm -rf "$PLUGINS_DIR/Touch N Stars"
sudo systemctl restart pins.service

mkdir -p "$HOME/astro-images"
for i in $(seq 1 15); do
  ls "$HOME/.local/share/NINA/Profiles"/*.profile >/dev/null 2>&1 && break
  sleep 1
done
for prof in "$HOME/.local/share/NINA/Profiles"/*.profile; do
  if [ -f "$prof" ]; then
    sed -i "s|<FilePath>.*</FilePath>|<FilePath>$HOME/astro-images</FilePath>|g" "$prof"
    sed -i "s|<PHD2Camera>.*</PHD2Camera>|<PHD2Camera>ZWO ASI120MM Mini</PHD2Camera>|g" "$prof"
  fi
done

mkdir -p "$HOME/.local/share/NINA/FramingAssistantCache"
if [ "$(du -sm "$HOME/.local/share/NINA/FramingAssistantCache" | cut -f1)" -lt 500 ]; then
  PROTO="https:"
  DL_HOST="${PROTO}//nighttime-imaging.eu"
  DL_PATH="/download/"
  SKY_URL=$(curl -fsSL "${DL_HOST}${DL_PATH}" | grep -oiE "${PROTO}//[^\"]+Northern[^\"]+\.zip" | grep -vi 'starless' | head -n 1)
  curl -fL --retry 5 --retry-delay 3 --progress-bar "$SKY_URL" -o /tmp/nina-northern-sky.zip
  unzip -oq /tmp/nina-northern-sky.zip -d "$HOME/.local/share/NINA/FramingAssistantCache/"
  mv -f "$HOME/.local/share/NINA/FramingAssistantCache"/FramingAssistantCache_*/* "$HOME/.local/share/NINA/FramingAssistantCache/" 2>/dev/null || true
  rmdir "$HOME/.local/share/NINA/FramingAssistantCache"/FramingAssistantCache_* 2>/dev/null || true
  rm -f /tmp/nina-northern-sky.zip
fi

if [ ! -f /opt/astap/astap ] || [ -z "$(ls /opt/astap/*.1476 2>/dev/null)" ]; then
  PROTO="https:"
  ASTAP_HOST="${PROTO}//sourceforge.net"
  ASTAP_PATH="/projects/astap-program/files"
  curl -fL --retry 5 --retry-delay 3 --progress-bar "${ASTAP_HOST}${ASTAP_PATH}/linux_installer/astap_amd64.deb/download" -o /tmp/astap_amd64.deb
  curl -fL --retry 5 --retry-delay 3 --progress-bar "${ASTAP_HOST}${ASTAP_PATH}/star_databases/d50_star_database.deb/download" -o /tmp/d50_star_database.deb
  sudo dpkg -i /tmp/astap_amd64.deb /tmp/d50_star_database.deb || sudo apt-get install -f -y
  rm -f /tmp/astap_amd64.deb /tmp/d50_star_database.deb
  sudo ln -sf /opt/astap/astap_cli /usr/local/bin/astap_cli
fi

echo "=== 11. Samba-Freigabe ([astro]) & APT-Auto-Restart-Schutz ==="
if ! grep -q "^\[astro\]" /etc/samba/smb.conf 2>/dev/null; then
  cat << SMB | sudo tee -a /etc/samba/smb.conf > /dev/null

[astro]
   path = $HOME
   browseable = yes
   read only = no
   valid users = $USER
   create mask = 0644
   directory mask = 0755
SMB
fi
sudo systemctl enable --now smbd
printf "%s\n%s\n" "$SMB_PASS" "$SMB_PASS" | sudo smbpasswd -s -a "$USER" && sudo smbpasswd -e "$USER"
sudo systemctl restart smbd

sudo systemctl disable --now apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service 2>/dev/null || true
sudo mkdir -p /etc/needrestart/conf.d
printf '$nrconf{restart} = "l";\n' | sudo tee /etc/needrestart/conf.d/99-no-auto-restart.conf > /dev/null

echo "=== 12. Netzwerk (Ethernet DHCP + Dauer-Hotspot $HOTSPOT_SSID, 10.42.0.1/24) ==="
sudo apt-get install -y network-manager dnsmasq-base
sudo rm -f /etc/NetworkManager/conf.d/10-globally-managed-devices.conf
printf '[keyfile]\nunmanaged-devices=none\n' | sudo tee /etc/NetworkManager/conf.d/99-manage-all.conf > /dev/null
sudo systemctl disable --now systemd-networkd-wait-online.service 2>/dev/null || true
sudo systemctl mask systemd-networkd-wait-online.service 2>/dev/null || true
sudo systemctl enable --now NetworkManager
sudo systemctl restart NetworkManager
sleep 2

while sudo nmcli con delete wired-dhcp 2>/dev/null; do :; done
ETH_IF=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="ethernet"{print $1; exit}')
if [ -n "$ETH_IF" ]; then
  sudo nmcli device set "$ETH_IF" managed yes
  sudo nmcli con add type ethernet ifname "$ETH_IF" con-name wired-dhcp autoconnect yes
  sudo nmcli con up wired-dhcp || true
fi

while sudo nmcli con delete pins-hotspot 2>/dev/null; do :; done
WIFI_IF=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"{print $1; exit}')
if [ -n "$WIFI_IF" ]; then
  sudo nmcli device set "$WIFI_IF" managed yes
  sudo nmcli con add type wifi ifname "$WIFI_IF" con-name pins-hotspot autoconnect yes ssid "$HOTSPOT_SSID"
  sudo nmcli con modify pins-hotspot \
    802-11-wireless.mode ap \
    802-11-wireless.band bg \
    802-11-wireless.channel 6 \
    802-11-wireless.powersave 2 \
    wifi-sec.key-mgmt wpa-psk wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.group ccmp \
    wifi-sec.psk "$HOTSPOT_PASS" \
    ipv4.method shared \
    ipv4.addresses 10.42.0.1/24 \
    connection.autoconnect yes
  sudo nmcli con up pins-hotspot || true
fi

read -rp "Serielle USB-Ports (/dev/mount & /dev/focusser) jetzt mit create-udev-auto.py zuordnen? [j/N]: " UDEV_NOW </dev/tty || true
if [[ "${UDEV_NOW:-N}" =~ ^[jJ]$ ]] && [ -f "$RUNTIME_DIR/create-udev-auto.py" ]; then
  "$RUNTIME_DIR/shutdown-astro.sh" 2>/dev/null || sudo systemctl stop pins.service phd2.service x11vnc-phd2.service term-vnc.service
  sudo python3 "$RUNTIME_DIR/create-udev-auto.py"
fi

echo "=== Setup abgeschlossen! Bitte einmal 'sudo reboot' ausfuehren. ==="

