#!/usr/bin/env python3
"""Manuelle Bestandsaufnahme und serielle Geräteerkennung für PINS/INDI.

Manuelle Bestandsaufnahme, serielle Erkennung und bestätigte udev-Zuordnung:
- inventarisiert Dienste, logische Gerätenamen und serielle Schnittstellen
- erkennt OnStep und MyFocuserPro2 nur auf ausdrückliche Zustimmung
- speichert udev-Regeln erst nach separater Bestätigung
- startet Astro-Dienste nur nach erfolgreicher Zuordnung und separater Zustimmung
- bricht die serielle Prüfung ab, wenn Astro-Dienste laufen oder Ports belegt sind
"""
from __future__ import annotations

import glob
import os
import shutil
import subprocess
import sys
import termios
import time
from pathlib import Path

SERVICES = (
    "phd2.service",
    "x11vnc-phd2.service",
    "term-vnc.service",
    "pins.service",
)
LOGICAL_DEVICES = {
    "/dev/mount": "Mount (OnStep)",
    "/dev/focusser": "Fokussierer (MyFocuserPro2)",
}
CH340_VID = "1a86"
CH340_PID = "7523"

# Bei jeder Weitergabe/Änderung Versionsnummer und Datum aktualisieren.
SCRIPT_VERSION = "0.2.3"
SCRIPT_BUILD_DATE = "2026-12-13"


def run(command: list[str]) -> str:
    try:
        result = subprocess.run(
            command, text=True, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, timeout=8, check=False
        )
        return result.stdout.strip()
    except (OSError, subprocess.TimeoutExpired) as exc:
        return f"nicht verfügbar: {exc}"


def service_state(service: str) -> str:
    if not shutil.which("systemctl"):
        return "systemctl nicht verfügbar"
    result = run(["systemctl", "is-active", service])
    return result or "unknown"


def port_owners(device: str) -> str:
    if shutil.which("fuser"):
        result = run(["fuser", "-v", device])
        return result or "kein Prozess gemeldet"
    if shutil.which("lsof"):
        result = run(["lsof", device])
        return result or "kein Prozess gemeldet"
    return "fuser/lsof nicht installiert; Belegung unbekannt"


def usb_identity(device: str) -> str:
    name = Path(device).name
    base = Path("/sys/class/tty") / name / "device"
    try:
        resolved = base.resolve(strict=True)
        for parent in (resolved, *resolved.parents):
            vendor = parent / "idVendor"
            product = parent / "idProduct"
            if vendor.exists() and product.exists():
                vid = vendor.read_text().strip().lower()
                pid = product.read_text().strip().lower()
                path = str(resolved)
                return f"VID:PID={vid}:{pid}, USB-Pfad={path}"
    except OSError:
        pass
    return "USB-Kennung/Pfad nicht ermittelbar"


def modemmanager_state() -> tuple[str, str]:
    """Liefert Laufzeit- und Autostartstatus, verändert den Dienst aber nicht."""
    if not shutil.which("systemctl"):
        return "systemctl nicht verfügbar", "unbekannt"
    return (
        service_state("ModemManager.service"),
        run(["systemctl", "is-enabled", "ModemManager.service"]) or "unknown",
    )


def inventory() -> tuple[list[str], list[str]]:
    print("\n=== Dienste ===")
    active = []
    for service in SERVICES:
        state = service_state(service)
        print(f"  {service:<24} {state}")
        if state == "active":
            active.append(service)

    mm_active, mm_enabled = modemmanager_state()
    print("\n=== ModemManager (nur Diagnose, keine Änderung) ===")
    print(f"  Laufzeitstatus: {mm_active}")
    print(f"  Autostart:      {mm_enabled}")
    if mm_active == "active":
        print("  HINWEIS: ModemManager läuft. Je nach Filterkonfiguration kann er")
        print("  serielle Geräte untersuchen. Vor der Erkennung gezielt prüfen;")
        print("  dieser Wartungslauf deaktiviert oder stoppt ihn nicht.")

    print("\n=== Logische Gerätenamen ===")
    for link, label in LOGICAL_DEVICES.items():
        path = Path(link)
        if path.is_symlink():
            print(f"  {link} -> {os.path.realpath(link)}  ({label})")
        elif path.exists():
            print(f"  {link} existiert, ist aber kein Symlink  ({label})")
        else:
            print(f"  {link} fehlt  ({label})")

    print("\n=== Serielle Schnittstellen ===")
    ports = sorted(glob.glob("/dev/ttyUSB*") + glob.glob("/dev/ttyACM*"))
    if not ports:
        print("  Keine ttyUSB-/ttyACM-Schnittstellen gefunden.")
    for port in ports:
        print(f"  {port}: {usb_identity(port)}")
        print(f"    Belegung: {port_owners(port)}")

    return active, ports


def read_response(ser, command: bytes) -> str:
    ser.reset_input_buffer()
    ser.write(command)
    ser.flush()
    return ser.read_until(b"#").decode("ascii", errors="replace").strip()


def probe(port: str, baud: int = 9600) -> tuple[str | None, str]:
    try:
        import serial
    except ImportError:
        raise RuntimeError(
            "pySerial fehlt. Installation: python3 -m pip install pyserial"
        )

    mount_link = Path("/dev/mount")

    def onstep_port(candidate: Path) -> bool:
        """Erkennt den CH340 unter dem integrierten Terminus-Hub."""
        sys_device = Path("/sys/class/tty") / candidate.name / "device"
        try:
            current = sys_device.resolve(strict=True)
            for parent in (current, *current.parents):
                vendor_file = parent / "idVendor"
                product_file = parent / "idProduct"
                if vendor_file.exists() and product_file.exists():
                    vendor = vendor_file.read_text().strip().lower()
                    product = product_file.read_text().strip().lower()
                    if vendor == "1a40" and product == "0101":
                        return True
        except OSError:
            pass
        return False

    def find_onstep_port() -> Path | None:
        """Sucht den OnStep-CH340 nach USB-Neuanmeldung erneut."""
        for candidate in sorted(Path("/dev").glob("ttyUSB*")):
            if onstep_port(candidate):
                return candidate
        return None

    # Der Hub-Pfad identifiziert den OnStep-Zweig auch ohne /dev/mount.
    if onstep_port(Path(port)):
        deadline = time.monotonic() + 30.0
        attempt = 0
        ser = None
        hupcl_state = "unbekannt"
        last_response = "keine Antwort"
        last_usb_target = None

        try:
            while time.monotonic() < deadline:
                if ser is None:
                    try:
                        candidate = find_onstep_port()
                        if candidate is None:
                            raise FileNotFoundError(
                                "OnStep-CH340 unter dem Terminus-Hub "
                                "momentan nicht vorhanden"
                            )

                        serial_device = str(candidate)
                        if mount_link.exists():
                            try:
                                if mount_link.resolve() == candidate.resolve():
                                    serial_device = "/dev/mount"
                            except OSError:
                                pass

                        current_target = str(Path(serial_device).resolve())
                        ser = serial.Serial(
                            serial_device,
                            baudrate=baud,
                            bytesize=8,
                            parity="N",
                            stopbits=1,
                            timeout=0.8,
                            write_timeout=1,
                            xonxoff=False,
                            rtscts=False,
                            dsrdtr=False,
                            exclusive=True
                        )
                        ser.dtr = False
                        ser.rts = False

                        flags = termios.tcgetattr(ser.fileno())[2]
                        hupcl_state = (
                            "gesetzt" if flags & termios.HUPCL else "gelöscht"
                        )

                        if last_usb_target is not None:
                            print(
                                "  USB-Verbindung wieder da: "
                                f"{serial_device} -> {current_target}"
                            )
                        else:
                            print(
                                "  Serielle Schnittstelle geöffnet: "
                                f"{serial_device} -> {current_target}"
                            )

                        last_usb_target = current_target

                        # Eigenes Zeitfenster für den OnStep-Start.
                        deadline = time.monotonic() + 30.0

                        for _ in range(3):
                            ser.write(b"\r\n")
                            ser.flush()
                            time.sleep(0.05)

                    except (serial.SerialException, OSError) as exc:
                        print(f"  Warte auf OnStep-USB-Verbindung: {exc}")
                        if ser is not None:
                            try:
                                ser.close()
                            except Exception:
                                pass
                            ser = None
                        time.sleep(0.5)
                        continue

                attempt += 1
                try:
                    answer = read_response(ser, b":GVP#")
                    last_response = answer or "keine Antwort"
                    print(f"  OnStep {attempt:02d}: {last_response!r}")

                    if "On-Step" in answer:
                        version = read_response(ser, b":GVN#")
                        return "Mount (OnStep)", (
                            f"{answer} Version: {version or 'keine Antwort'}; "
                            f"HUPCL {hupcl_state}"
                        )

                except (serial.SerialException, OSError) as exc:
                    print(
                        f"  USB/Seriell-Verbindung unterbrochen: {exc}"
                    )
                    try:
                        ser.close()
                    except Exception:
                        pass
                    ser = None

                    # Eigenes Zeitfenster für USB-Wiederverbindung.
                    deadline = time.monotonic() + 30.0

                remaining = deadline - time.monotonic()
                if remaining > 0:
                    time.sleep(min(1.5, remaining))

            return None, (
                "On-Step# innerhalb des Zeitfensters nicht erkannt; "
                f"letzte Antwort: {last_response}; HUPCL {hupcl_state}"
            )

        finally:
            if ser is not None and ser.is_open:
                ser.close()

    # Focuser: unveränderte MyFocuserPro2-Abfrage.
    ser = serial.Serial(
        port,
        baudrate=baud,
        bytesize=8,
        parity="N",
        stopbits=1,
        timeout=2,
        write_timeout=1,
        xonxoff=False,
        rtscts=False,
        dsrdtr=False,
        exclusive=True
    )

    try:
        ser.dtr = False
        ser.rts = False
        flags = termios.tcgetattr(ser.fileno())[2]
        hupcl_state = "gesetzt" if flags & termios.HUPCL else "gelöscht"

        for attempt in range(3):
            answer = read_response(ser, b":03#")
            if answer.startswith("F") and answer.endswith("#"):
                return "Fokussierer (MyFocuserPro2)", (
                    f"{answer}; HUPCL {hupcl_state}"
                )
            if attempt < 2:
                time.sleep(0.2)

        return None, (
            f"kein bekanntes Geräteprotokoll erkannt; HUPCL {hupcl_state}"
        )

    finally:
        if ser.is_open:
            ser.close()

def udev_properties(device: str) -> dict[str, str]:
    output = run(["udevadm", "info", "--query=property", f"--name={device}"])
    if output.startswith("nicht verfügbar:"):
        raise RuntimeError(output)
    properties = {}
    for line in output.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            properties[key] = value
    return properties


def rule_conflicts() -> list[str]:
    conflicts = []
    rules_dir = Path("/etc/udev/rules.d")
    if not rules_dir.exists():
        return conflicts
    for rule_file in rules_dir.glob("*.rules"):
        if rule_file.name == "99-astro-serial.rules":
            continue
        try:
            content = rule_file.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        if "SYMLINK" in content and (
            '"mount"' in content or '"focusser"' in content
        ):
            conflicts.append(str(rule_file))
    return conflicts


def atomic_write(path: Path, content: str) -> None:
    import tempfile

    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp_name = tempfile.mkstemp(
        prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(temp_name, 0o644)
        os.replace(temp_name, path)
    except Exception:
        try:
            os.unlink(temp_name)
        except OSError:
            pass
        raise


def run_checked(command: list[str]) -> None:
    result = subprocess.run(
        command, text=True, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, timeout=15, check=False
    )
    if result.returncode != 0:
        raise RuntimeError(
            f"{' '.join(command)} fehlgeschlagen: {result.stdout.strip()}"
        )


def trigger_devices(ports: list[str]) -> None:
    run_checked(["udevadm", "control", "--reload-rules"])
    for port in ports:
        tty_name = Path(port).name
        sys_path = str(Path(f"/sys/class/tty/{tty_name}").resolve())
        run_checked(["udevadm", "trigger", "--action=add", sys_path])
    run_checked(["udevadm", "settle"])


def verify_links(mapping: dict[str, str]) -> bool:
    ok = True
    print("\n=== Prüfung der logischen Gerätenamen ===")
    for link, port in mapping.items():
        path = Path(link)
        if path.is_symlink() and path.exists():
            actual = str(path.resolve())
            expected = str(Path(port).resolve())
            good = actual == expected
        else:
            actual = "fehlt oder ist kein gültiger Symlink"
            good = False
        print(f"  {link} -> {actual} {'[OK]' if good else '[FEHLER]'}")
        ok = ok and good
    return ok


def save_mapping(mapping: dict[str, str]) -> bool:
    rules_path = Path("/etc/udev/rules.d/99-astro-serial.rules")
    if not shutil.which("udevadm"):
        print("FEHLER: udevadm ist nicht verfügbar; nichts gespeichert.")
        return False

    for link, port in mapping.items():
        path = Path(link)
        if path.exists() and not path.is_symlink():
            print(f"FEHLER: {link} existiert und ist kein Symlink. Abbruch.")
            return False
        if path.is_symlink() and path.resolve() != Path(port).resolve():
            print(f"FEHLER: {link} zeigt bereits auf {path.resolve()},")
            print(f"       erwartet wäre {Path(port).resolve()}.")
            print("Bestehenden Symlink bitte erst bewusst prüfen; Abbruch.")
            return False

    if rules_path.is_symlink() or (
        rules_path.exists() and not rules_path.is_file()
    ):
        print(f"FEHLER: {rules_path} ist keine reguläre Datei. Abbruch.")
        return False

    conflicts = rule_conflicts()
    if conflicts:
        print("FEHLER: Andere udev-Regeln verwenden bereits mount/focusser:")
        for item in conflicts:
            print(f"  {item}")
        print("Bitte Konflikt zuerst prüfen. Nichts gespeichert.")
        return False

    paths: dict[str, str] = {}
    try:
        for port in mapping.values():
            props = udev_properties(port)
            id_path = props.get("ID_PATH")
            vendor = props.get("ID_VENDOR_ID", "").lower()
            product = props.get("ID_MODEL_ID", "").lower()
            if not id_path or vendor != CH340_VID or product != CH340_PID:
                raise RuntimeError(
                    f"{port}: erwartete udev-Identität fehlt "
                    f"(ID_PATH={id_path!r}, VID:PID={vendor}:{product})"
                )
            paths[port] = id_path
    except Exception as exc:
        print(f"FEHLER beim Lesen der udev-Geräteidentität: {exc}")
        print("Nichts gespeichert.")
        return False

    if len(set(paths.values())) != len(paths):
        print("FEHLER: Die ermittelten ID_PATH-Werte sind nicht eindeutig.")
        print("Nichts gespeichert.")
        return False

    mount_port = mapping["/dev/mount"]
    focuser_port = mapping["/dev/focusser"]
    rules = [
        '# Von astro-maintenance verwaltet; nicht manuell bearbeiten.',
        f'# Version {SCRIPT_VERSION}, Stand {SCRIPT_BUILD_DATE}',
        (
            'SUBSYSTEM=="tty", ENV{ID_VENDOR_ID}=="1a86", '
            f'ENV{{ID_MODEL_ID}}=="7523", ENV{{ID_PATH}}=="{paths[mount_port]}", '
            'SYMLINK+="mount"'
        ),
        (
            'SUBSYSTEM=="tty", ENV{ID_VENDOR_ID}=="1a86", '
            f'ENV{{ID_MODEL_ID}}=="7523", ENV{{ID_PATH}}=="{paths[focuser_port]}", '
            'SYMLINK+="focusser"'
        ),
        '',
    ]
    content = "\n".join(rules)

    print("\n=== Vorgesehene dauerhafte Zuordnung ===")
    print(f"  Mount (OnStep):       {mount_port} -> /dev/mount")
    print(f"  USB-Pfad:             {paths[mount_port]}")
    print(f"  Fokussierer:          {focuser_port} -> /dev/focusser")
    print(f"  USB-Pfad:             {paths[focuser_port]}")
    print(f"  udev-Datei:           {rules_path}")

    answer = input("\nDiese Zuordnung dauerhaft speichern? [j/N]: ").strip().lower()
    if answer not in ("j", "ja"):
        print("Nicht gespeichert. Systemzustand unverändert.")
        return False

    backup = None
    old_content = None
    existed = rules_path.exists()
    if existed:
        if not rules_path.is_file() or rules_path.is_symlink():
            print(f"FEHLER: {rules_path} ist keine reguläre Datei. Abbruch.")
            return False
        stamp = time.strftime("%Y%m%d-%H%M%S")
        backup = rules_path.with_name(f"{rules_path.name}.bak.{stamp}")
        if backup.exists():
            print(f"FEHLER: Backup existiert bereits: {backup}")
            return False
        try:
            old_content = rules_path.read_text(encoding="utf-8")
            shutil.copy2(rules_path, backup)
            print(f"Vorhandene Regel gesichert: {backup}")
        except OSError as exc:
            print(f"FEHLER beim Sichern der bisherigen Regel: {exc}")
            return False

    try:
        atomic_write(rules_path, content)
        trigger_devices(list(mapping.values()))
        if not verify_links(mapping):
            raise RuntimeError("Die erzeugten logischen Gerätenamen stimmen nicht.")
    except Exception as exc:
        print(f"\nFEHLER beim Anwenden der udev-Regeln: {exc}")
        try:
            if existed and old_content is not None:
                atomic_write(rules_path, old_content)
            elif rules_path.exists():
                rules_path.unlink()
            run_checked(["udevadm", "control", "--reload-rules"])
            for port in mapping.values():
                tty_name = Path(port).name
                subprocess.run(
                    ["udevadm", "trigger", "--action=add",
                     str(Path(f"/sys/class/tty/{tty_name}").resolve())],
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    timeout=15, check=False
                )
            run_checked(["udevadm", "settle"])
            print("Vorherige udev-Konfiguration wurde wiederhergestellt.")
        except Exception as rollback_exc:
            print(f"WARNUNG: Wiederherstellung bitte manuell prüfen: {rollback_exc}")
        return False

    print("\nudev-Regeln gespeichert und beide Gerätenamen erfolgreich geprüft.")
    if backup:
        print(f"Backup der vorherigen Regel: {backup}")
    return True


def start_services() -> None:
    print("\n=== Astro-Dienste starten ===")
    answer = input("Astro-Dienste jetzt starten? [j/N]: ").strip().lower()
    if answer not in ("j", "ja"):
        print("Dienste bleiben gestoppt.")
        return

    failures = []
    for service in SERVICES:
        try:
            run_checked(["systemctl", "start", service])
            state = service_state(service)
            print(f"  {service}: {state}")
            if state != "active":
                failures.append(service)
        except Exception as exc:
            print(f"  {service}: FEHLER — {exc}")
            failures.append(service)

    if failures:
        print("Nicht erfolgreich gestartet: " + ", ".join(failures))
    else:
        print("Alle vier Astro-Dienste sind active.")


def detect(ports: list[str]) -> None:
    print("\n=== Serielle Erkennung ===")
    print("Es werden nur die bekannten Abfragen gesendet: :GVP#, :GVN# und :03#.")
    print("Vor jeder Abfrage wird der serielle Eingabepuffer geleert.")
    answer = input("\nErkennung jetzt starten? [j/N]: ").strip().lower()
    if answer not in ("j", "ja"):
        print("Erkennung abgebrochen.")
        return

    try:
        import serial  # noqa: F401
    except ImportError:
        print("FEHLER: pySerial fehlt. Installation: python3 -m pip install pyserial")
        return

    results: dict[str, list[tuple[str, str]]] = {
        "Mount (OnStep)": [],
        "Fokussierer (MyFocuserPro2)": [],
    }
    for port in ports:
        print(f"\nPrüfe {port} ...")
        try:
            device, detail = probe(port)
            if device:
                results[device].append((port, detail))
                print(f"  ERKANNT: {device} — {detail}")
            else:
                print(f"  nicht erkannt: {detail}")
        except Exception as exc:
            print(f"  FEHLER: {exc}")

    print("\n=== Erkennungsergebnis ===")
    mapping: dict[str, str] = {}
    expected = (
        ("Mount (OnStep)", "/dev/mount"),
        ("Fokussierer (MyFocuserPro2)", "/dev/focusser"),
    )
    complete = True
    for device, logical_name in expected:
        matches = results[device]
        if len(matches) == 1:
            port, detail = matches[0]
            mapping[logical_name] = port
            print(f"  {device}: {port} ({detail})")
        elif len(matches) > 1:
            complete = False
            print(f"  {device}: MEHRDEUTIG — " +
                  ", ".join(port for port, _ in matches))
        else:
            complete = False
            print(f"  {device}: nicht gefunden")

    if not complete:
        print("\nKeine vollständige eindeutige Erkennung; nichts gespeichert.")
        return

    if save_mapping(mapping):
        start_services()



def main() -> int:
    if os.geteuid() != 0:
        print("Bitte mit sudo starten, damit Dienst- und Portstatus vollständig lesbar sind.")
        return 2
    nodtr = "/usr/local/lib/libmount_nodtr.so"
    if os.path.exists(nodtr) and nodtr not in os.environ.get("LD_PRELOAD", ""):
        env = os.environ.copy()
        env["LD_PRELOAD"] = f"{nodtr}:{env.get('LD_PRELOAD', '')}".rstrip(":")
        os.execve(sys.executable, [sys.executable, *sys.argv], env)

    print("PINS – Bestandsaufnahme und serielle Erkennung")
    print(f"Version: {SCRIPT_VERSION} | Stand: {SCRIPT_BUILD_DATE}")
    active, ports = inventory()

    if active:
        print("\nSICHERHEIT: Mindestens ein Astro-Dienst läuft.")
        print("Die serielle Erkennung wird deshalb nicht angeboten.")
        print("Es wurde nichts gestoppt oder verändert.")
        return 0

    occupied = []
    for port in ports:
        owners = port_owners(port)
        if owners != "kein Prozess gemeldet":
            occupied.append((port, owners))

    if occupied:
        print("\nSICHERHEIT: Mindestens ein serieller Port könnte belegt sein:")
        for port, owners in occupied:
            print(f"  {port}: {owners}")
        print("Keine serielle Erkennung gestartet. Bitte Belegung zuerst klären.")
        return 0

    if not ports:
        print("\nKeine seriellen Ports vorhanden; Erkennung nicht möglich.")
        return 0

    ch340_ports = [
        port for port in ports
        if f"VID:PID={CH340_VID}:{CH340_PID}" in usb_identity(port)
    ]
    skipped = [port for port in ports if port not in ch340_ports]
    if skipped:
        print("\nNicht geprüft (kein bekannter CH340-Adapter): " +
              ", ".join(skipped))
    if not ch340_ports:
        print("\nKein CH340-Adapter gefunden; serielle Erkennung nicht möglich.")
        return 0

    detect(ch340_ports)
    return 0


if __name__ == "__main__":
    sys.exit(main())
