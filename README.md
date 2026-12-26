# HP t630 – PINS / N.I.N.A. & PHD2 Astro-Setup (Ubuntu x64)

## Hardware & USB-Port-Zuordnung (`udev`)
- **Hauptkamera:** SVBONY SV605CC (USB 3.0, nativer Treiber in PINS)
- **Guiding-Kamera:** ZWO ASI120MM Mini (USB 2.0, via PHD2)
- **Montierung:** Terrans OnStep (9600 Baud, INDI `LX200 OnStep`) -> `/dev/mount` (Port `2-3.4`)
- **Focuser:** Gemini Focuser (nativer Treiber) -> `/dev/focusser` (Port `2-2.1`)

## Netzwerk & Zugriff
- **Dauer-Hotspot (WLAN `wlp2s0`):** SSID `pins-T630` (2,4 GHz, Kanal 6, Powersave aus)
- **Touch 'N' Stars Web-Oberflaeche:** `http://10.42.0.1:5000`
- **PHD2 Live-VNC:** `10.42.0.1:5901` (Passwort: `1234`)
- **Wartung / Updates:** LAN-Kabel an `enp1s0` anstecken (laeuft parallel zum Hotspot)

## Wiederherstellung auf einem frisch installierten Ubuntu 24.04

1. Bei der Ubuntu-Installation den Benutzer als **`hase`** anlegen und das **LAN-Kabel** einstecken.
2. Im Terminal ausführen (bei `git clone` GitHub-Username `mmxo` und Personal Access Token eingeben):

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/mmxo/pins-t630-astro.git ~/pins-t630-astro
ln -sfn ~/pins-t630-astro/pins-t630-create ~/pins-t630-create
ln -sfn ~/pins-t630-astro/pins-t630-runtime ~/pins-t630-runtime
ln -sfn ~/pins-t630-astro/pins-t630-install ~/pins-t630-install
~/pins-t630-create/setup-pins-astro.sh
sudo reboot
```

3. Optional für Trockentests im Zimmer die Test-FITS-Umgebung ins Home-Verzeichnis übernehmen:

```bash
cp -r ~/pins-t630-runtime/test-fits ~/ && cp ~/pins-t630-runtime/prepare-test-fits.sh ~/
```

4. Nach dem Neustart das LAN-Kabel abziehen:
   - **WLAN-Hotspot:** `pins-T630`
   - **Touch 'N' Stars Web-UI:** `http://10.42.0.1:5000`
   - **PHD2 VNC (AnyPane):** `10.42.0.1:5901` (Passwort: `1234`)

## Nach SSD-Umzug auf den HP t630
- Einmalig ausfuehren: `~/pins-t630-runtime/fix-network-hp630.sh`

## Schnelle Wiederherstellung per Release-Paket (.tar.gz)

1. Frisches **Ubuntu Server 24.04** mit Benutzer **hase** installieren und **LAN-Kabel** einstecken.
2. Release-Paket `pins-t630-astro-release-YYYYMMDD.tar.gz` nach `~` kopieren, entpacken und ausführen:

```bash
tar -xzf ~/pins-t630-astro-release-*.tar.gz -C /tmp
/tmp/pins-t630-release/install-release.sh
sudo reboot
```

3. Nach dem Neustart die Astro-USB-Geräte anstecken und einmalig die seriellen Ports zuordnen:

```bash
sudo python3 ~/pins-t630-runtime/create-udev-auto.py
```
