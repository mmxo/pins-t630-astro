#!/usr/bin/env bash
set -e

read -rp "Hotspot-WLAN-Name [pins-T630]: " HOTSPOT_SSID </dev/tty || true
HOTSPOT_SSID="${HOTSPOT_SSID:-pins-T630}"

while true; do
  read -rsp "Hotspot-Passwort (mind. 8 Zeichen) [astro1234]: " HOTSPOT_PASS </dev/tty || true
  echo
  HOTSPOT_PASS="${HOTSPOT_PASS:-astro1234}"
  [ "${#HOTSPOT_PASS}" -ge 8 ] && break
  echo "Fehler: WLAN-Passwort muss mindestens 8 Zeichen lang sein."
done

echo "=== Netzwerk einrichten (Ethernet DHCP + Hotspot $HOTSPOT_SSID) ==="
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
  sudo nmcli radio wifi on || true
  sudo rfkill unblock wifi || true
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
    ipv6.method ignore \
    connection.autoconnect yes
  sudo nmcli con up pins-hotspot || true
fi

nmcli device status
echo "=== Fertig! Hotspot '$HOTSPOT_SSID' (10.42.0.1) und Ethernet sind aktiv. ==="
