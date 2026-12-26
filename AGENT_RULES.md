# Engineering & KI-Arbeitsregeln (pins-t630-astro)

## 1. Architektur-Prinzipien
- **Keine Wrapper-Skripte oder Background-Watchdogs**, wenn ein Defaultwert direkt im Quellcode (z. B. C++/C#) gesetzt und kompiliert werden kann.
- **Kein Snap (`snapd`)**: Ubuntu-Systeme bleiben komplett snap-frei (`nosnap.pref`).
- **Idempotenz**: Jedes Setup-Skript muss beliebig oft wiederholbar sein (`set -e`, `mkdir -p`, Guards vor `mv`/`append`), ohne bestehende Zustände zu zerstören.
- **Keine hardcodierten Benutzerpfade**: Immer `\(HOME` und `\)USER` statt `/home/hase` verwenden.
- **Hardware-Unabhängigkeit**: Netzwerkschnittstellen und USB-Geräte dynamisch oder über stabile `KERNELS`-udev-Regeln erkennen, nicht über flüchtige Interface-Namen.
- **CMake/Ninja Rebuilds**: Bei gezielten C++-Treiber-Patches vorher die jeweilige `.cpp.o`-Objektdatei löschen und benötigte Build-Symlinks (`libXISF.so*`) nur für die Dauer des Link-Schritts bereitstellen.

## 2. Umgang mit Änderungen, Output & Debugging
- **Gebündelte Diagnose**: Bei Fehlern immer EINEN zusammenhängenden Diagnosebefehl (Service-Status + Logs + Config + Prozesse) anfordern statt scheibchenweiser Einzelabfragen.
- **URLs ausschließlich in Code-Blöcken (` ``` `) ausgeben**, niemals als Link im normalen Fließtext (verhindert Link-Chip-Kürzungen durch die Web-Oberfläche).
- **Kompakte Code-Blöcke unter 35 Zeilen (bei groesseren Dateien gezielte Python-Patches verwenden)**: Längere Skripte in Teil-Blöcke unter 35 Zeilen (bei groesseren Dateien gezielte Python-Patches verwenden) aufteilen und Download-URLs in `HOST` + `PATH` trennen.
- **Regelmäßige Konsolidierung**: Nach 3–4 Hotfixes das gesamte Skript gegenlesen, tote Workarounds entfernen und Änderungen in `ARCHITECTURE_AND_FIXES.md` dokumentieren.
- **Niemals `https://` als zusammenhängenden String schreiben** (auch nicht in Code-Blöcken): Immer `PROTO="https:"` und `"${PROTO}//domain/pfad"` verwenden, damit Web-UI und Browser keinerlei URL-Filter auslösen können.

## 3. Verzeichnisstruktur & Lebenszyklus-Trennung (Verbindliche Regel)
- **Sauberes `$HOME` (`/home/hase`)**: Im Benutzer-Hauptverzeichnis dürfen **keine** losen Skripte (`.sh`/`.py`), Quellcode-Checkouts, Logfiles oder `.tar.gz`-Release-Archive liegen. Direkt unter `$HOME` liegen ausschließlich die Laufzeit-Binaries (`$HOME/pins`), die aufgenommenen Bilder (`$HOME/astro-images`) sowie die drei definierten Lebenszyklus-Ordner:
  1. **`$HOME/pins-t630-create/`** *(Repo: `pins-t630-create/`)*: Alles für den kompletten Compile & Build aus Quellcode (`setup-pins-astro.sh`, `src/pins-src`, `src/tns-build-src`, `configs/`, `patches/`, `systemd/`, `udev/`).
  2. **`$HOME/pins-t630-install/`** *(Repo: `pins-t630-install/`)*: Staging-Ordner für Release-Archive (`pins-t630-astro-release-*.tar.gz`, `install-release.sh`, `cleanup_ubuntu4next_try.sh`, `RELEASE-MANIFEST.txt`).
  3. **`$HOME/pins-t630-runtime/`** *(Repo: `pins-t630-runtime/`)*: Single Source of Truth für den täglichen Betrieb (`restart-astro.sh`, `shutdown-astro.sh`, `create-udev-auto.py`, `update-tns-package.sh`, `create-release-package.sh`, `check-versions.sh`, `fix-network-hp630.sh`, `prepare-test-fits.sh`, `test-fits/`, `logs/`).
- **Pfad-Einbindung**: `$HOME/pins-t630-runtime` wird per `/etc/profile.d/pins-runtime.sh` in `$PATH` aufgenommen, sodass alle Betriebsskripte aus jedem Verzeichnis heraus direkt aufrufbar sind.
- **Upstream-Nähe**: Offizielle Upstream-Quellen (`Touch-N-Stars`, `INDI 2.1.9`) werden bevorzugt; auf den Raspberry-Pi-spezifischen `pinsdaemon` (Port `8000`) wird verzichtet und `ModemManager.service` wird dauerhaft deaktiviert/maskiert.

## 4. Rechner-Rollen, Release-Workflow & Hardware-Besonderheiten (Stand 26.12.2026)
- **Entwicklungs- & Master-Build-Host (`pins-ryzen`, `192.168.25.20`)**: Volle Mehrkern-Leistung fuer Quellcode-Builds, Tests, GitHub-Pushes (`gh`) und Release-Pakete (`$HOME/releases/` via `create-release-package.sh`).
- **Zielsystem (`pins-t630`, HP t630)**: Produktives Astro-System (`wlp2s0` Hotspot `pins-T630` `10.42.0.1`, `enp1s0` LAN `192.168.25.234`, `Europe/Berlin`). Nach SSD-Umzug einmalig `fix-network-hp630.sh` und `sudo python3 ~/pins-t630-runtime/create-udev-auto.py` ausfuehren.
- **Meridian-Flip (INDI LX200 OnStep)**: In OnStep `Limit past Meridian E/W = 12°` & `Preferred Pier Side = East`; in Touch 'N' Stars `Pierseite verwenden` (`Use Side of Pier`) = Aus (draussen mit `Neu zentrieren = Ein`).
