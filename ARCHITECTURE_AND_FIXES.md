# Architektur-Entscheidungen & Gelöste Probleme (pins-t630-astro)

Diese Datei dokumentiert den geprüften, archivierten Endstand (`v1.0-stable`) und alle technischen Root-Cause-Fixes.

## 1. Geprüfter Endstand & Verbindliche Fixes
- **Kein Snap (`snapd`):** Entfernt und via `/etc/apt/preferences.d/nosnap.pref` dauerhaft gesperrt.
- **INDI FIFO Treiberstart (`NINA.INDI/INDIClient.cs`):** Gepatcht auf `/usr/bin/{driverName}`, damit N.I.N.A. Treiber über `/tmp/indiFIFO` zuverlässig startet.
- **`libXISF`-Trennung:** `libXISF*` liegt isoliert in `\(HOME/pins/` und wird nur gezielt per `LD_PRELOAD` im `/usr/bin/indiserver`-Wrapper geladen. Beim Neukompilieren von `indi_simulator_ccd` wird `libXISF.so*` nur kurzzeitig für den Ninja-Linker nach `/usr/local/lib/` verlinkt und sofort wieder entfernt.
- **`OpenCvSharpExtern`:** Wird passend zur installierten NuGet-Version (`opencvsharp4`) lokal kompiliert und nach `\)HOME/pins/` kopiert.
- **`CCD Simulator` (`ccd_simulator.cpp`) – Kaltstart- & Multi-FITS-fester C++-Patch:**
  - Defaults in `initProperties()` auf `\$HOME/test-fits`, `Use Dir. = Enabled (ISS_ON)`, `3008x3008` und `3.76 um` gepatcht.
  - `watchDirectory()` in `updateProperties()` beim Connect sowie in `StartExposure()` (`watchDirectory()` + `m_AllFiles.clear()` + `std::sort`) aktiviert, sodass `\$HOME/test-fits/` bei jeder Aufnahme live eingelesen und alphabetisch durchrotiert wird.
  - Fallback `pixel_size = 3.76; status = 0;` in `loadNextImage()`, falls `PIXSIZE1` im FITS-Header fehlt.
  - Vor `cmake --build` wird `ccd_simulator.cpp.o` gelöscht, damit Ninja Änderungen garantiert neu übersetzt.
  - **Hinweis bei SMB-Transfers vom Mac:** macOS Finder legt beim Kopieren versteckte AppleDouble-Dateien (`._*.fits`) an, die `cfitsio` beim Einlesen mit `tried to move past end of file` abbrechen lassen – bei Bedarf einfach per `rm -f ~/test-fits/._*` löschen.
  - **Wichtig:** Keinen Wrapper um `indi_simulator_ccd` bauen (führt sonst zu `DRIVER_INFO`-Timeout).
- **PHD2 Headless & VNC:** Xvfb `:99` mit `matchbox-window-manager -use_titlebar no` + `x11vnc` auf Port `5901` (`1234`); Touch 'N' Stars `GuidingPage-*.js` auf unbeschnittene 4:3-Darstellung gepatcht.
- **Bild-Speicherpfad (`ImageFilePath`):** Absoluter Pfad `\$HOME/astro-images` im `.profile` (verhindert `System.UriFormatException` in `ImageSaveController`).
- **Offline-Kataloge & Netzwerk:** Northern Sky Map (`1.4 GB`) in `~/.local/share/NINA/FramingAssistantCache`, ASTAP + D50 unter `/opt/astap/`, Samba-Share `[astro]` (mit interaktiver `smbpasswd`-Passwortabfrage am Ende des Setups) (`smb://10.42.0.1/astro`) und 2.4-GHz-Hotspot `pins-T630` (`astro1234`, `wifi-sec.psk` explizit per `nmcli modify` gesetzt).

- **`.NET 10.0.400 SDK`:** Muss exakt Version `10.0.400` sein (über `dotnet/install-scripts` nach `/usr/share/dotnet`), da ältere `10.0.1xx`-Ubuntu-Pakete die Roslyn-Source-Generatoren in `nitr57/pins` nicht ausführen (`CS9248`).

- **Hotspot (`pins-T630`, `10.42.0.1/24`):** Installiert `dnsmasq-base`, setzt `unmanaged-devices=none` in `/etc/NetworkManager/conf.d/99-manage-all.conf (dynamisches Ethernet DHCP + Duplikat-Bereinigung fuer pins-hotspot)` (damit Ubuntu Server `wlp2s0` nach jedem Reboot verwaltet) und aktiviert `pins-hotspot` direkt per `nmcli con up`.

- **CCD Simulator Binary (`/usr/bin/indi_simulator_ccd`):** Das kompilierte, gepatchte `indi_simulator_ccd` (`3008x3008`, `3.76 um`, `~/test-fits`, `Use Dir.`) wird per `dpkg-divert` geschuetzt und auch nach Schritt 9 nach `/usr/bin/indi_simulator_ccd` installiert, damit N.I.N.A. nicht das unveraenderte `indi-bin`-Paketbinary laedt.

- **Touch 'N' Stars FITS-Dateibrowser (`~/.config/user-dirs.dirs`):** Setzt `XDG_DOCUMENTS_DIR="$HOME"`, damit .NET (`SpecialFolder.MyDocuments`) auf Ubuntu Server nicht `""` zurueckgibt und `FilesystemController.Browse()` ohne `Parameter 'path'`-Fehler startet.

- **Astro-Session-Schutz (`99-no-auto-restart.conf` - **Touch 'N' Stars VNC-Defaultport (`5901`):** Ersetzt in `vnc-remote-*.js` den Standardport `6080` durch `5901` (PHD2 `x11vnc`), damit bei Tab-Wechseln immer `5901` vorbelegt bleibt.

- **Terminal-VNC (`term-vnc.service`, Port `5902`):** Startet eine kopflose `Xvfb :2` + `xterm`-Shell per `x11vnc` auf Port `5902` (Passwort `1234`), direkt ueber den Touch 'N' Stars VNC-Tab nutzbar.

## 2. Skripte deaktivierte `apt-daily`-Timer):** Verhindert, dass Ubuntu morgens um ~06:41 Uhr ueber `unattended-upgrades`/`needrestart` laufende Astro-Dienste (`pins`, `phd2`, VNC) mitten in einer Session neu startet.

- **Touch 'N' Stars VNC-Defaultport (`5901`):** Ersetzt in `vnc-remote-*.js` den Standardport `6080` durch `5901` (PHD2 `x11vnc`), damit bei Tab-Wechseln immer `5901` vorbelegt bleibt.

- **Terminal-VNC (`term-vnc.service`, Port `5902`):** Startet eine kopflose `Xvfb :2` + `xterm`-Shell per `x11vnc` auf Port `5902` (Passwort `1234`), direkt ueber den Touch 'N' Stars VNC-Tab nutzbar.

## 2. Skripte & Dokumentation im Repository
- `setup-pins-astro.sh`: Vollautomatisches, idempotentes Setup (Schritte 1–12).
- `restart-astro.sh`: Sauberer Neustart aller Astro-Dienste in Boot-Reihenfolge ohne Reboot.
- `prepare-test-fits.sh`: Bereitet Test-FITS in `\$HOME/test-fits/` für den Simulator auf.
- `AGENT_RULES.md` & `.github/copilot-instructions.md`: Verbindliche Architektur- und Output-Regeln.
- `PROMPT_TEMPLATE.md`: URL-freie Start-Preamble für neue KI-Threads.
- `create-release-package.sh`: Erstellt ein portables Release-Archiv (`.tar.gz`) inkl. `RELEASE-MANIFEST.txt` aus dem laufenden System.
- `update-tns-package.sh`: Baut Touch 'N' Stars WebApp + C#-Plugin aus den offiziellen Upstream-Repos inkl. Build-/Install-Logs (`~/update-tns-build-*.log`) und x64-Patches.
- `create-udev-manual.sh`: Erkennt Montierung (`/dev/mount`) und Focusser (`/dev/focusser`) interaktiv am jeweiligen Zielrechner (h97 / HP t630) und schreibt `99-astro-hardware.rules`.
- `cleanup_ubuntu4next_try.sh`: Bereinigt Test-Installationen für einen sauberen Neuversuch unter Erhalt gesicherter Release-Archive und Hilfsskripte.
- `fix-network-hp630.sh` / `check-versions.sh` / `shutdown-astro.sh`: Netzwerk-Reparatur nach SSD-Umzug auf den HP t630, Versionsprüfung und sauberes Herunterfahren.

## 3. Update-Stand 16.12.2026: Touch 'N' Stars `6.7.3-stable`, Release-Paketierung & GRUB-Fix

- **Architektur-Leitlinie (Upstream-Nähe ohne `pinsdaemon`):**
  - WebApp (`Touch-N-Stars`) und C#-Plugin (`N.I.N.A-Plugin-for-Touch-N-Stars`) werden direkt aus den offiziellen Upstream-Repositories gebaut.
  - Auf den Raspberry-Pi-spezifischen Hintergrunddienst `pinsdaemon` (Port `8000`) wird bewusst verzichtet, um Konflikte mit Ubuntu 24.04 (`NetworkManager`, `systemd`, `udev`) auszuschließen.

- **Touch 'N' Stars `6.7.3-stable` & automatisierte Build-Patches (`update-tns-package.sh`):**
  - **Motivation:** Behebt die Überdeckung der Objektsuche im Sternatlas durch den Schalter *„Visible Tonight“*.
  - **Port-`5000`-Routing (`src/services/apiPinsService.js`, `src/services/api/core.js`):** Leitet Plugin-Endpunkte (`/api/indi/*`, `/api/indi/serialports`, `/api/targetpic`) fest auf Port `5000` statt auf `settingsStore.connection.port` (`1888` / `ninaAPI`, was zu `HTTP 404` führte).
  - **INDI-Dropdown-Absicherung (`getINDIDeviceList` in `src/services/apiPinsService.js`):** Wandelt `HTTP 404` / `Response: null` ungenutzter Gerätekategorien (`dome`, `safetymonitor`, `camera` ohne XML-Treiber) in `{ Success: true, Response: [] }` um, damit `Promise.all` in `selectIndi.vue` nicht abbricht und alle installierten Treiber (`LX200 OnStep`, `Gemini / MyFocuserPro2`) auswählbar bleiben.
  - **Manuelle Montierungssteuerung (`src/services/websocketMountControl.js`, `src/components/mount/moveAxis.vue`):** Nutzt den regulären `ninaAPI`-WebSocket (`/v2/mount`, Port `1888`) statt des PINS-Daemon-Sockets (`/ws/mount-control`, Port `8000`).
  - **FITS-Plate-Solve-Dateibrowser (`dist/assets/apiService-*.js`):** Erhält den Fallback `n={path:e||"/home/hase"}` bei leerem `path`-Parameter.
  - **Protokollierung & Direkt-Install:** Schreibt `~/update-tns-build-*.log`, `~/install-tns-update-*.log` sowie `TNS-UPDATE-MANIFEST.txt` in den Plugin-Ordner und bietet nach dem Packen optional die direkte lokale Installation an.
  - **Browser-Cache-Hinweis:** Nach einem WebUI-Update muss im Browser ggf. der PWA-Service-Worker-/Site-Cache geleert werden (`Strg + Umschalt + R` bzw. Inkognito-Fenster), damit nicht das alte JS-Bundle geladen wird.

- **Release-Builder & GRUB-Fix (`create-release-package.sh` / `install-release.sh`):**
  - **GRUB-Parameter (`/etc/default/grub`):** Ersetzt `GRUB_CMDLINE_LINUX_DEFAULT` zeilenbasiert mit `usbcore.autosuspend=-1 usbcore.usbfs_memory_mb=128` und vermeidet Backquote-/Quote-Syntaxfehler (`Exit=2`) bei leerem `GRUB_CMDLINE_LINUX_DEFAULT=""` auf frischen Ubuntu-Server-24.04-Installationen.
  - **Portabler Paketbau:** Sucht `install-release.sh` und `create-udev-manual.sh` über mehrere Fallback-Pfade (`~/pins-t630-astro/`, `~/pins-t630-release/`, `~/backup-20261215/`, `$HOME`), sodass das Paket auf jeder SSD/Zielmaschine gebaut werden kann.

- **N.I.N.A.-Profil & Bedienung:**
  - **PHD2-Kamera (`*.profile`):** `<PHD2Camera>` auf `ZWO ASI120MM Mini` gesetzt (vermeidet die kosmetische `Failed to set camera`-Warnung beim Verbinden von PHD2).
  - **Framing-Assistent:** Ohne lokalen Karten-Cache (`FramingAssistantCache`) den Schalter *„Use PINS cache“* deaktivieren, damit Himmelsbilder online geladen werden; mit kopiertem Offline-Cache funktioniert es auch im reinen Hotspot-Betrieb ohne Internet.

## 4. Saubere 3-Ordner-Lebenszyklus-Struktur (`create/`, `install/`, `runtime/`)
- **`$HOME/pins-t630-create/` (`create/`):** Build-Umgebung (`setup-pins-astro.sh`, Quell-Checkouts unter `src/`, `configs/`, `patches/`, `systemd/`, `udev/`).
- **`$HOME/pins-t630-install/` (`install/`):** Release-Staging (`pins-t630-astro-release-*.tar.gz`, `install-release.sh`, `cleanup_ubuntu4next_try.sh`, `RELEASE-MANIFEST.txt`).
- **`$HOME/pins-t630-runtime/` (`runtime/`):** Alle Betriebsskripte (`restart-astro.sh`, `shutdown-astro.sh`, `create-udev-auto.py`, `update-tns-package.sh`, `create-release-package.sh`, `check-versions.sh`, `fix-network-hp630.sh`, `prepare-test-fits.sh`), `test-fits/` sowie `logs/` – per `/etc/profile.d/pins-runtime.sh` systemweit im `$PATH`.

## XISF-Steuerung (2026-12)
- `setup-pins-astro.sh` setzt nun `INDI_ENABLE_XISF=false` und `LIBXISF_AUTO_UPGRADE_IF_OLD=false`, damit `build-and-install-pins-x64.sh` (`ensure_modern_libxisf_if_enabled`) `libXISF` nicht ungeplant nach `/usr/local/lib` installiert.
