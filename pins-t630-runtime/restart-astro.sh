#!/bin/bash
set -e

echo "=== 1. Astro-Dienste sauber herunterfahren ==="

sudo systemctl stop indi-panel.service 2>/dev/null || true
sudo systemctl stop pins.service
sudo systemctl stop term-vnc.service
sudo systemctl stop x11vnc-phd2.service
sudo systemctl stop phd2.service

pkill -TERM -f "indiserver|indi_" 2>/dev/null || true
sleep 2

echo "=== 2. Astro-Dienste in Boot-Reihenfolge neu starten ==="

sudo systemctl start phd2.service
sudo systemctl start x11vnc-phd2.service
sleep 2
sudo systemctl start term-vnc.service
sudo systemctl start pins.service
sudo systemctl start indi-panel.service

echo "=== Status ==="

systemctl is-active \
    phd2.service \
    x11vnc-phd2.service \
    term-vnc.service \
    pins.service \
    indi-panel.service

echo "Fertig! Touch 'N' Stars ist unter http://$(hostname -I | awk '{print $1}'):5000 erreichbar."
