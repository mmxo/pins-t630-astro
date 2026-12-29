# System-Inventar: Software-Module, Ports & Skripte (HP t630 Astro-Setup)

**Stand:** 29. Dezember 2026  
**Zielplattform:** HP t630 Thin Client (AMD GX-420GI, 8 GB RAM, x86_64)  
**Betriebssystem:** Ubuntu Server 24.04 LTS (64-Bit, ohne `snapd`, Zeitzone `Europe/Berlin`)  

> **Architektur-Hinweis (`pinsdaemon` auf x86_64):**  
> Der vom Raspberry-Pi-Image bekannte **`pinsdaemon`** (Port `8000`) ist in dieser x86_64-Implementierung **bewusst nicht enthalten**. Da `pinsdaemon` fest auf `arm64`-APT-Repositories, `vcgencmd` (Pi-Hardware-Telemetry), `/etc/rpi/swap.conf.d` und ein wechselndes Client/AP-WLAN-Management ausgelegt ist, würden seine Mechanismen hier mit dem aus Quellcode kompilierten Stack (`PINS`, `INDI 2.1.9`, `PHD2`) sowie dem parallelen Dauer-Hotspot (`pins-T630` + LAN) kollidieren. Seine Aufgaben werden auf x86 sauber und wartungsfrei durch `systemd`, `indi-web-panel.py` (`:8624`) und die Skripte in `~/pins-t630-runtime/` abgedeckt.

---

## 1. Software-Module & Versionen

| Kategorie | Modul / Komponente | Version / Stand | Installationspfad / Herkunft | Funktion im Setup |
| :--- | :--- | :--- | :--- | :--- |
| **Laufzeitumgebung** | .NET Runtime (`Microsoft.NETCore.App`) | **8.0 / 9.0** (`x64`) | `/usr/share/dotnet` | Laufzeitbasis für PINS / N.I.N.A. |
| **Aufnahmesoftware** | PINS (N.I.N.A. Linux x64 Port) | **3.3.x** (Linux x64 Build) | `~/pins/NINA` | Sequenzer, Kamera-, Montierungs- & Fokusser-Steuerung |
| **Web-Oberfläche** | Touch 'N' Stars (N.I.N.A. Web-Plugin) | **6.7.3** | `~/.local/share/NINA/Plugins/3.0.0/Touch-N-Stars` | Mobile Web-GUI für Steuerung via Smartphone/Tablet |
| **Treiber-Server** | INDI Library & Core-Treiber | **2.1.9** (Quellcode-Build) | `/usr/local/bin/indiserver.bin` | Geräte-Server (`LX200 OnStep`, `MyFocuserPro2`, Simulatoren) |
| **3rd-Party INDI** | INDI 3rd-Party Treiberpaket | **2.1.9** (Quellcode-Build) | `/usr/local/bin/indi_*` | Zusätzliche Montierungs-, Fokusser- & Zubehör-Treiber |
| **Kamera-SDKs** | SVBONY & ZWO ASI Native SDKs | **SVBONY / ASI SDK x64** | `/usr/local/lib/libSVBCameraSDK.so`, `libASICamera2.so` | Direkte USB-3.0/2.0-Anbindung der Haupt- & Guiding-Kamera |
| **Serial-Workaround** | `libmount_nodtr.so` (`LD_PRELOAD`) | **Custom C-Library** | `/usr/local/lib/libmount_nodtr.so` | Verhindert ESP32-Reset der OnStep-Montierung beim Öffnen von `/dev/mount` |
| **Autoguiding** | PHD2 Guiding | **2.6.13dev** (Quellcode-Build) | `/usr/local/bin/phd2.bin` | Autoguiding-Daemon im Headless-Betrieb (`Xvfb :99`) |
| **Computer Vision** | OpenCV & OpenCvSharpExtern | **4.11.0** (Quellcode-Build) | `/usr/local/lib/libopencv_*.so.4.11.0` | Bildverarbeitung & Sternerkennung für PINS / N.I.N.A. |
| **Plate-Solving** | ASTAP CLI & Sternkataloge | **ASTAP CLI** (`D50` / `D05` / `H18`) | `/opt/astap/astap_cli`, `/usr/share/astap` | Schnelles Offline-Plate-Solving & Zentrierung nach Slew/Flip |
| **INDI Live-Control** | `indi-web-panel.py` | **Custom Python HTTP-Server** | `/usr/local/bin/indi-web-panel.py` | Schnelles Connect/Disconnect & Port-Status der INDI-Geräte |
| **Display & VNC** | Xvfb, Matchbox WM & x11vnc | **Ubuntu 24.04 Pakete** | `/usr/bin/xvfb-run`, `/usr/bin/x11vnc` | Virtuelle X11-Displays für PHD2 (`:99`) und Terminal (`:98`) |
| **Dateifreigabe** | Samba (`smbd`) | **4.19.x** (Ubuntu 24.04) | `/etc/samba/smb.conf` | Netzwerkfreigaben `astro-images` (Gast) und `hase` (Home) |
| **Netzwerk** | NetworkManager & `dnsmasq-base` | **1.46.x** (Ubuntu 24.04) | `/etc/NetworkManager/` | Dauer-Hotspot (`pins-T630`) parallel zu Ethernet-DHCP |

---

## 2. Verwendete Netzwerk-Ports & Funktionen

Alle Dienste sind sowohl über den **WLAN-Hotspot (`10.42.0.1`)** als auch über das **Wartungs-LAN (`enp1s0`, z. B. `192.168.25.234`)** erreichbar.

| Port | Protokoll | Dienst (`systemd`) | Bindung | Funktion & Zugriff |
| :--- | :--- | :--- | :--- | :--- |
| **22** | TCP (SSH) | `ssh.service` | `0.0.0.0:22` | Fernwartung, Terminal-Zugriff & SCP/RSYNC-Dateitransfer |
| **67 / 68** | UDP (DHCP) | `NetworkManager` / `dnsmasq` | `wlp2s0` (`10.42.0.1`) | Automatische IP-Vergabe (`10.42.0.x`) für WLAN-Hotspot-Clients |
| **139 / 445** | TCP (SMB) | `smbd.service` | `0.0.0.0` | Windows/macOS-Dateifreigabe (`\\10.42.0.1\astro-images` & `\hase`) |
| **1888** | TCP (HTTP/WS) | `pins.service` | `127.0.0.1:1888` | Interne N.I.N.A. Advanced API (Backend für Touch 'N' Stars) |
| **5000** | TCP (HTTP) | `pins.service` | `0.0.0.0:5000` | **Touch 'N' Stars Web-UI** (`http://10.42.0.1:5000`) |
| **5353** | UDP (mDNS) | `avahi-daemon.service` | `0.0.0.0:5353` | Lokale Namensauflösung (`pins-t630.local`) & Service-Discovery |
| **5901** | TCP (VNC) | `x11vnc-phd2.service` | `0.0.0.0:5901` | **PHD2 Live-GUI** auf Display `:99` (Passwort: `1234`) |
| **5902** | TCP (VNC) | `term-vnc.service` | `0.0.0.0:5902` | **Headless-Terminal (`xterm`)** auf Display `:98` (Passwort: `1234`) |
| **7624** | TCP (INDI) | `pins.service` (`indiserver.bin`) | `0.0.0.0:7624` | **INDI-Protokoll-Server** (Kommunikation zwischen PINS, PHD2 & Treibern) |
| **8624** | TCP (HTTP) | `indi-panel.service` | `0.0.0.0:8624` | **INDI Live-Control Web-Panel** (`http://10.42.0.1:8624`) |

---

## 3. Lokale Hardware-Gerätepfade (`udev` & USB-Topologie)

| Pfad / Schnittstelle | Zielgerät | USB-Controller / Buchse | Parameter / Besonderheit |
| :--- | :--- | :--- | :--- |
| **`/dev/mount`** | Terrans OnStep Montierung (`CH340`) | `ehci-pci` (USB 2.0 Hub, `1-1.1.4`) | `9600 Baud`, `LD_PRELOAD=libmount_nodtr.so`, `ModemManager` maskiert |
| **`/dev/focusser`** | MyFocuserPro2 / Gemini (`CH340`) | `xhci_hcd` (SV241 Hub, `2-3.1`) | `9600 Baud`, `99-usb-no-suspend.rules` aktiv |
| **USB 3.0 (`3-3.2`)** | SVBONY SV605CC Hauptkamera | `xhci_hcd` (SV241 Hub an oberer blauer Buchse) | `usbcore.quirks=2109:0817:bk`, `usbfs_memory_mb=128` |
| **USB 2.0 (`2-3.4`)** | ZWO ASI120MM Mini Guiding-Kamera | `xhci_hcd` (SV241 Hub, `2-3.4`) | Native Anbindung in PHD2 (`libASICamera2.so`) |

---

## 4. Runtime-, Setup- & Maintenance-Skripte

Alle Betriebsskripte liegen unter **`~/pins-t630-runtime/`** (im `$PATH` eingebunden), Build-Skripte unter **`~/pins-t630-create/`** und Bereinigungs-/Installationsskripte unter **`~/pins-t630-install/`**.

| Skript | Verzeichnis | Funktion & Einsatzzeitpunkt |
| :--- | :--- | :--- |
| **`verify-astro.sh`** | `pins-t630-runtime/` | **2-Sekunden-Systemcheck:** Prüft alle 5 `systemd`-Dienste, `ldd`-Bibliotheken, Hotspot `pins-T630`, Zeitzone, maskierten `ModemManager` sowie angeschlossene USB-Hardware (`/dev/mount`, `/dev/focusser`, Kameras). |
| **`restart-astro.sh`** | `pins-t630-runtime/` | Fährt alle 5 Astro-Dienste (`indi-panel`, `pins`, `term-vnc`, `x11vnc-phd2`, `phd2`) sowie `indiserver` sauber herunter und startet sie in exakter Boot-Reihenfolge neu. |
| **`shutdown-astro.sh`** | `pins-t630-runtime/` | Stoppt N.I.N.A., PHD2 und INDI kontrolliert und fährt den Rechner sicher herunter. |
| **`create-udev-auto.py`** | `pins-t630-runtime/` | Interaktives Erkennungsskript zum Zuordnen der seriellen CH340-Ports (`/dev/mount`, `/dev/focusser`) anhand stabiler USB-Port-Pfade (`KERNELS`). |
| **`create-udev-manual.sh`** | `pins-t630-runtime/` | Manuelles Fallback-Skript zum Setzen der `udev`-Regeln ohne Python-Dialog. |
| **`fix-network-hp630.sh`** | `pins-t630-runtime/` | Bindet `NetworkManager` nach einem SSD-Umzug (z. B. von `pins-ryzen` oder `H97` auf den `HP t630`) einmalig neu auf die Ziel-NICs (`enp1s0` & `wlp2s0`). |
| **`update-tns-package.sh`** | `pins-t630-runtime/` | Aktualisiert das **Touch 'N' Stars** Web-Frontend/Plugin gezielt auf eine neuere Version, ohne den restlichen Stack neu zu kompilieren. |
| **`check-versions.sh`** | `pins-t630-runtime/` | Liest installierte Versionen und Zeitstempel von .NET, PINS, INDI, PHD2, OpenCV und ASTAP aus. |
| **`prepare-test-fits.sh`** | `pins-t630-runtime/` | Bereitet die Offline-Test-FITS-Bilder (`~/test-fits/`) für Trockentests (Plate-Solving, Guiding, Meridian-Flip) im Zimmer vor. |
| **`create-release-package.sh`** | `pins-t630-runtime/` | Paketiert den kompletten Master-Build auf `pins-ryzen` inkl. eingebettetem `install-release.sh` und `RELEASE-MANIFEST.txt` nach `~/releases/pins-t630-astro-release-YYYYMMDD.tar.gz`. |
| **`setup-pins-astro.sh`** | `pins-t630-create/` | Vollautomatischer **From-Scratch-Installer**: Kompiliert OpenCV 4.11, INDI 2.1.9 (inkl. 3rd-Party & `libmount_nodtr.so`), PHD2, PINS & Touch 'N' Stars aus dem Quellcode und richtet System, Samba, Hotspot & Dienste ein. |
| **`cleanup_ubuntu4next_try.sh`** | `pins-t630-install/` | Bereinigt ein Testsystem vollständig von Diensten, Binaries, Libraries und Configs, behält aber das Git-Repo, SSH-Keys und `~/releases/` für den nächsten Installationstest. |
