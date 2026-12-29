# System-Inventar: Software-Module, Ports & Skripte (HP t630 Astro-Setup)

**Stand:** 29. Dezember 2026 | **Zielsystem:** HP t630 (AMD GX-420GI, 8 GB RAM, Ubuntu 24.04 LTS x64)

> **Architektur-Hinweis (`pinsdaemon` auf x86_64):**  
> Der vom Raspberry-Pi-Image bekannte **`pinsdaemon`** (Port `8000`) ist in dieser x86_64-Implementierung **bewusst nicht enthalten**, da er fest auf `arm64`-APT-Pakete, `vcgencmd` und wechselndes Client/AP-WLAN ausgelegt ist. Seine Aufgaben werden auf x86 sauber durch `systemd`, `indi-web-panel.py` (`:8624`) und die Skripte in `~/pins-t630-runtime/` abgedeckt.

---

## 1. Software-Module & Versionen

| Modul / Komponente | Version | Pfad | Funktion |
| :--- | :--- | :--- | :--- |
| **.NET Runtime** | **8.0 / 9.0** | `/usr/share/dotnet` | Laufzeitbasis für PINS / N.I.N.A. |
| **PINS (N.I.N.A. Linux)** | **3.3.x** (`x64`) | `~/pins/NINA` | Sequenzer, Kamera-, Mount- & Fokus-Steuerung |
| **Touch 'N' Stars** | **6.7.3** | `.../NINA/Plugins/3.0.0/` | Mobile Web-GUI für Smartphone & Tablet |
| **INDI Core & 3rd-Party** | **2.1.9** (Source) | `/usr/local/bin/indi*` | Geräte-Server (`OnStep`, `MyFocuserPro2`) |
| **SVBONY & ZWO SDKs** | **x64 Native** | `/usr/local/lib/libSVB*`<br>`/usr/local/lib/libASI*` | Direkte USB-Anbindung der Kameras |
| **`libmount_nodtr.so`** | **Custom C-Lib** | `/usr/local/lib/` | Verhindert ESP32-Reset bei `/dev/mount` |
| **PHD2 Guiding** | **2.6.13dev** | `/usr/local/bin/phd2.bin` | Autoguiding-Daemon (`Xvfb :99`) |
| **OpenCV & SharpExtern** | **4.11.0** (Source) | `/usr/local/lib/libopencv_*` | Bildverarbeitung & Sternerkennung |
| **ASTAP CLI & Kataloge** | **D50 / D05 / H18** | `/opt/astap/astap_cli` | Offline-Plate-Solving & Zentrierung |
| **`indi-web-panel.py`** | **Custom Python** | `/usr/local/bin/` | Connect/Disconnect & Status der INDI-Geräte |
| **Xvfb & x11vnc** | **Ubuntu 24.04** | `/usr/bin/x11vnc` | Virtuelle X11-Displays (`:99` & `:98`) |
| **Samba & NetworkMgr** | **4.19 / 1.46** | `/etc/samba/smb.conf` | Shares (`astro-images`, `hase`) & Hotspot |

---

## 2. Netzwerk-Ports & Funktionen

Erreichbar über **WLAN-Hotspot (`10.42.0.1`)** und **Wartungs-LAN (`enp1s0`)**.

| Port | Protokoll | Dienst (`systemd`) | Funktion & Zugriff |
| :--- | :--- | :--- | :--- |
| **22** | TCP (SSH) | `ssh.service` | Fernwartung, Terminal & SCP/RSYNC |
| **67/68** | UDP (DHCP) | `NetworkManager` | IP-Vergabe (`10.42.0.x`) für Hotspot-Clients |
| **139/445** | TCP (SMB) | `smbd.service` | Netzlaufwerke `\astro-images` & `\hase` |
| **1888** | TCP (HTTP) | `pins.service` | Interne N.I.N.A. API (`127.0.0.1` für TNS) |
| **5000** | TCP (HTTP) | `pins.service` | **Touch 'N' Stars Web-UI** (`http://10.42.0.1:5000`) |
| **5353** | UDP (mDNS) | `avahi-daemon` | Lokale Namensauflösung (`pins-t630.local`) |
| **5901** | TCP (VNC) | `x11vnc-phd2` | **PHD2 Live-GUI** auf Display `:99` (PW: `1234`) |
| **5902** | TCP (VNC) | `term-vnc` | **Terminal (`xterm`)** auf Display `:98` (PW: `1234`) |
| **7624** | TCP (INDI) | `pins.service` | **INDI-Server** (`indiserver.bin`) |
| **8624** | TCP (HTTP) | `indi-panel` | **INDI Live-Control** (`http://10.42.0.1:8624`) |

---

## 3. Hardware-Gerätepfade (`udev` & USB-Topologie)

| Pfad / Port | Zielgerät | USB-Controller | Besonderheit |
| :--- | :--- | :--- | :--- |
| **`/dev/mount`** | Terrans OnStep (`CH340`) | `ehci-pci` (`1-1.1.4`) | `9600 Baud`, `libmount_nodtr.so`, `ModemManager` aus |
| **`/dev/focusser`** | MyFocuserPro2 (`CH340`) | `xhci_hcd` (`2-3.1`) | `9600 Baud`, `99-usb-no-suspend.rules` aktiv |
| **USB 3.0 (`3-3.2`)** | SVBONY SV605CC | `xhci_hcd` (SV241 Hub) | Obere blaue Buchse, `quirks=2109:0817:bk` |
| **USB 2.0 (`2-3.4`)** | ZWO ASI120MM Mini | `xhci_hcd` (SV241 Hub) | Native Anbindung in PHD2 (`libASICamera2.so`) |

---

## 4. Runtime-, Setup- & Maintenance-Skripte

| Skript | Ordner | Funktion & Einsatz |
| :--- | :--- | :--- |
| **`verify-astro.sh`** | `runtime/` | **Systemcheck:** Prüft Dienste, `ldd`-Libs, Hotspot, Zeitzone & USB-Geräte. |
| **`restart-astro.sh`** | `runtime/` | Startet alle 5 Astro-Dienste & `indiserver` in Boot-Reihenfolge neu. |
| **`shutdown-astro.sh`** | `runtime/` | Stoppt N.I.N.A., PHD2 & INDI sauber und fährt den PC herunter. |
| **`create-udev-auto.py`** | `runtime/` | Ordnet `/dev/mount` & `/dev/focusser` interaktiv per `KERNELS` zu. |
| **`create-udev-manual.sh`** | `runtime/` | Manuelles Fallback-Skript für die `udev`-Port-Regeln. |
| **`fix-network-hp630.sh`** | `runtime/` | Bindet `NetworkManager` nach SSD-Umzug auf `enp1s0` & `wlp2s0`. |
| **`update-tns-package.sh`** | `runtime/` | Aktualisiert das Touch 'N' Stars Plugin ohne kompletten Neu-Build. |
| **`check-versions.sh`** | `runtime/` | Zeigt Versionen & Zeitstempel von .NET, PINS, INDI, PHD2 & ASTAP. |
| **`prepare-test-fits.sh`** | `runtime/` | Richtet Offline-Test-FITS für Trockentests im Zimmer ein. |
| **`create-release-package.sh`** | `runtime/` | Baut das Komplett-Archiv (`tar.gz`) inkl. `install-release.sh`. |
| **`setup-pins-astro.sh`** | `create/` | **From-Scratch-Build:** Kompiliert OpenCV, INDI, PHD2 & PINS aus Source. |
| **`cleanup_ubuntu4next_try.sh`** | `install/` | Bereinigt Testsysteme für einen neuen Installationsdurchlauf. |
