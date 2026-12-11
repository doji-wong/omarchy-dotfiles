#!/usr/bin/env python3
"""Q20i status JSON and explicit noise-mode changes for the desktop plugin."""

import argparse
from contextlib import contextmanager
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

from bluez import (DEVICE_IFACE, DeviceError, ProfileTransport, SPP_UUID,
                   connect_bus, managed_objects, select_device)
from protocol import BATTERY_COMMAND, decode_battery, packet
from native import query_native


MODES = {"normal": "Normal", "transparency": "Transparency", "noise-canceling": "NoiseCanceling"}
SETTING_IDS = ("ambientSoundMode", "isCharging", "batteryLevel", "firmwareVersion")
VENDOR_UUID = re.compile(r"0cf12d31-fac3-4553-bd80-d6832e7[0-9a-f]{5}\Z", re.IGNORECASE)
COMPATIBILITY_COMMIT = "58ac96bcda0f485ff2d509cef281c815ab8a2715"


def empty_status():
    return {"schema_version": 1, "status": "error", "connected": None,
            "name": "Soundcore Q20i", "address": None, "battery_percentage": None,
            "battery_source": None, "battery_approximate": False,
            "battery_level": None, "battery_max_level": None, "is_charging": None,
            "noise_mode": None, "noise_modes": [],
            "firmware_version": None, "settings_available": False,
            "cli_available": False, "compatibility_available": False,
            "compatibility_needed": False, "control_unavailable": False,
            "native_control": False, "service_uuid": None, "message": "",
            "updated_at": int(time.time())}


def cli_binary():
    patched = Path.home() / ".local/bin/openscq30-q20i"
    metadata = patched.with_suffix(".json")
    try:
        record = json.loads(metadata.read_text())
        if (isinstance(record, dict) and patched.is_file() and os.access(patched, os.X_OK)
                and record.get("commit") == COMPATIBILITY_COMMIT
                and record.get("sha256") == hashlib.sha256(patched.read_bytes()).hexdigest()):
            return str(patched)
    except (OSError, ValueError):
        pass
    for name in ("openscq30", "openscq30-cli"):
        found = shutil.which(name)
        if found:
            return found
    local = Path.home() / ".local/bin/openscq30-cli"
    return str(local) if local.is_file() and os.access(local, os.X_OK) else None


def run_cli(binary, args, expect_json=True):
    env = os.environ.copy()
    # Keep application model registration separate from the user's OpenSCQ30 DB.
    state_dir = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "soundcore-q20i"
    state_dir.mkdir(parents=True, exist_ok=True)
    env["OPENSCQ30_DATABASE_PATH"] = str(state_dir / "openscq30.sqlite")
    env.pop("OPENSCQ30_RFCOMM_CHANNEL", None)
    if Path(binary).name == "openscq30-q20i":
        env["OPENSCQ30_RFCOMM_CHANNEL"] = "6"
    try:
        result = subprocess.run([binary, *args], capture_output=True, text=True,
                                timeout=12, env=env, check=False)
    except subprocess.TimeoutExpired as exc:
        raise DeviceError("OpenSCQ30 timed out; the headset may be in use by another app.") from exc
    if result.returncode:
        # Ignore partial JSON on errors: an earlier successful get is not a
        # complete or necessarily current snapshot of all requested settings.
        raise DeviceError((result.stderr.strip() or "OpenSCQ30 could not read the headset.")[:700])
    if not expect_json or not result.stdout.strip():
        return None
    try:
        return json.loads(result.stdout)
    except json.JSONDecodeError as exc:
        raise DeviceError("OpenSCQ30 returned an unsupported output format.") from exc


def cli_values(rows):
    if not isinstance(rows, list):
        raise DeviceError("OpenSCQ30 returned an unsupported settings response.")
    values = {}
    for row in rows:
        if not isinstance(row, dict) or not isinstance(row.get("value"), dict):
            raise DeviceError("OpenSCQ30 returned an unsupported setting value.")
        values[row.get("settingId")] = row["value"].get("value")
    return values


def apply_values(status, schema, values):
    mode_schema = schema.get("ambientSoundMode", {}).get("setting") or {}
    options = mode_schema.get("options", [])
    status["noise_modes"] = [m for m in MODES.values() if m in options]
    mode = values.get("ambientSoundMode")
    status["noise_mode"] = mode if mode in status["noise_modes"] else None
    firmware = values.get("firmwareVersion")
    status["firmware_version"] = firmware if isinstance(firmware, str) else None
    charging = values.get("isCharging")
    status["is_charging"] = charging if isinstance(charging, bool) else None
    battery = values.get("batteryLevel")
    fraction = re.fullmatch(r"\s*([0-5])\s*/\s*5\s*", battery) if isinstance(battery, str) else None
    if fraction:
        status["battery_level"] = int(fraction[1])
        status["battery_max_level"] = 5
        if status["battery_percentage"] is None:
            status.update(battery_percentage=int(fraction[1]) * 20,
                          battery_source="openscq30-five-level", battery_approximate=True)
    status["settings_available"] = bool(values)


def registered_addresses(binary):
    """Only reuse real A3004 identities already in this plugin's model registry."""
    if not binary:
        return []
    try:
        devices = run_cli(binary, ["paired-devices", "list", "--json"])
        return [d["macAddress"] for d in devices if isinstance(d, dict)
                and d.get("model") == "SoundcoreA3004" and d.get("isDemo") is False]
    except (DeviceError, OSError, TypeError, KeyError):
        return []


def query_cli(binary, address, status, mode=None):
    paired = run_cli(binary, ["paired-devices", "list", "--json"])
    if not isinstance(paired, list):
        raise DeviceError("OpenSCQ30 returned an unsupported device listing.")
    registered = next((d for d in paired if str(d.get("macAddress", "")).upper() == address.upper()), None)
    if registered is None:
        run_cli(binary, ["paired-devices", "add", "--mac-address", address,
                         "--model", "SoundcoreA3004"], expect_json=False)
    elif registered.get("model") != "SoundcoreA3004" or registered.get("isDemo", False):
        raise DeviceError("OpenSCQ30's plugin database has a conflicting device registration.")
    base = ["device", "--mac-address", address]
    schema = run_cli(binary, base + ["list-settings", "--json", "--no-categories"])
    if not isinstance(schema, dict) or not all(isinstance(v, dict) for v in schema.values()):
        raise DeviceError("OpenSCQ30 returned an unsupported capability schema.")
    args = base + ["setting", "--json"]
    if mode is not None:
        options = (schema.get("ambientSoundMode", {}).get("setting") or {}).get("options", [])
        if mode not in options:
            raise DeviceError("This headset did not advertise the requested noise mode.")
        args += ["--set", "ambientSoundMode=" + mode]
    readable = [key for key in SETTING_IDS if key in schema]
    if not readable:
        raise DeviceError("OpenSCQ30 did not advertise Q20i settings.")
    for key in readable:
        args += ["--get", key]
    values = cli_values(run_cli(binary, args))
    if not set(readable).issubset(values):
        raise DeviceError("OpenSCQ30 returned an incomplete settings snapshot.")
    apply_values(status, schema, values)
    if mode is not None and status["noise_mode"] != mode:
        raise DeviceError("Noise-mode change was not confirmed by the settings helper.")


def service_uuid(uuids):
    advertised = [str(u).lower() for u in uuids]
    vendor = sorted(set(u for u in advertised if VENDOR_UUID.fullmatch(u)))
    if len(vendor) == 1:
        return vendor[0]
    if SPP_UUID in advertised:
        return SPP_UUID
    raise DeviceError("No unambiguous Soundcore serial service was advertised.")


@contextmanager
def query_lock():
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "soundcore-q20i"
    cache.mkdir(parents=True, exist_ok=True)
    with (cache / "query.lock").open("a") as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise DeviceError("Another headset query is in progress; retry shortly.") from exc
        try:
            yield
        finally:
            fcntl.flock(handle, fcntl.LOCK_UN)


def discovery_diagnostics(objects):
    devices = []
    for interfaces in objects.values():
        props = interfaces.get(DEVICE_IFACE, {})
        name = str(props.get("Name", ""))
        alias = str(props.get("Alias", ""))
        if props and (props.get("Connected") or re.search(r"soundcore|q20i|a3004", name + " " + alias, re.I)):
            devices.append({"name": name, "alias": alias, "address": str(props.get("Address", "")),
                            "paired": bool(props.get("Paired", False)), "bonded": bool(props.get("Bonded", False)),
                            "connected": bool(props.get("Connected", False))})
    return devices


def status_query(address=None, mode=None, diagnostics=False, battery_only=False, via_cli=False):
    status = empty_status()
    binary = cli_binary()
    status["cli_available"] = binary is not None
    status["compatibility_available"] = binary is not None and Path(binary).name == "openscq30-q20i"
    status["native_control"] = not via_cli
    try:
        bus = connect_bus()
        objects = managed_objects(bus)
        if diagnostics:
            status["diagnostics"] = discovery_diagnostics(objects)
        selected = select_device(objects, address)
        if selected is None or not selected[1][DEVICE_IFACE].get("Connected", False):
            selected = select_device(objects, address, known_addresses=registered_addresses(binary))
        if selected is None:
            status.update(status="not-found", connected=None,
                          message="Q20i detection is unavailable. This does not mean Bluetooth audio is disconnected.")
            return status
        path, interfaces = selected
        props = interfaces[DEVICE_IFACE]
        status.update(address=str(props["Address"]), connected=bool(props.get("Connected", False)))
        if not status["connected"]:
            status.update(status="disconnected", message="Connect your Q20i in Bluetooth settings.")
            return status
        battery = interfaces.get("org.bluez.Battery1", {}).get("Percentage")
        if battery is not None and 0 <= int(battery) <= 100:
            status.update(battery_percentage=int(battery), battery_source="bluez")
        if battery_only:
            status.update(status="partial", control_unavailable=True,
                          message="Bluetooth audio is connected. Noise controls are paused; power the Q20i off/on, reconnect, then Refresh.")
            return status
        with query_lock():
            if not via_cli:
                query_native(status["address"], status, mode)
                status.update(status="ready", message="")
            elif binary:
                query_cli(binary, status["address"], status, mode)
                status.update(status="ready", message="")
            elif mode is not None:
                raise DeviceError("Install OpenSCQ30 to change noise modes.")
            else:
                status.update(status="partial", message="Install OpenSCQ30 to show noise mode and firmware.")
                if status["battery_percentage"] is None:
                    uuid = service_uuid(props.get("UUIDs", []))
                    with ProfileTransport(bus, path, uuid) as transport:
                        reading = transport.exchange(packet(BATTERY_COMMAND), BATTERY_COMMAND, decode_battery)
                    status.update(battery_percentage=reading["percentage_estimate"],
                                  battery_source="soundcore-five-level", battery_approximate=True,
                                  battery_level=reading["level"], battery_max_level=5,
                                  service_uuid=uuid)
    except Exception as exc:
        status["status"] = "partial" if status["connected"] else "error"
        status["message"] = str(exc)[:900] or type(exc).__name__
        status["control_unavailable"] = status["connected"] is True
        if status["native_control"] and status["connected"]:
            status["error_detail"] = status["message"]
            status["message"] = "Bluetooth audio is connected, but the Q20i control channel did not respond. Turn the headphones off/on, reconnect, then Refresh."
        if status["connected"] and ("ack received timed out" in status["message"]
                                    or "br-connection-create-socket" in status["message"]):
            status["error_detail"] = status["message"]
            status["compatibility_needed"] = not status["compatibility_available"]
            status["message"] = ("Bluetooth audio is connected. Install the Q20i control fix to enable noise controls."
                                 if status["compatibility_needed"] else
                                 "Bluetooth audio is connected, but the noise-control connection did not respond.")
        if "AccessDenied" in status["message"] or "Operation not permitted" in status["message"]:
            status["error_detail"] = status["message"]
            status["message"] = "Bluetooth access is unavailable. Run the plugin in your desktop session."
    return status


def main():
    def interrupted(signum, frame):
        # Raising lets subprocess.run kill and reap its owned CLI child.
        raise TimeoutError("Headset query timed out. Refresh to try again.")

    signal.signal(signal.SIGTERM, interrupted)
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    status_parser = commands.add_parser("status", help="Read headset settings as JSON")
    status_parser.add_argument("--mac", help="Select one paired Q20i by Bluetooth MAC")
    status_parser.add_argument("--diagnostics", action="store_true", help="Include detection flags for Soundcore and connected devices")
    status_parser.add_argument("--battery-only", action="store_true", help="Refresh Bluetooth battery while a control compatibility fix is pending")
    status_parser.add_argument("--via-cli", action="store_true", help="Diagnose through the optional OpenSCQ30 helper instead of native Q20i control")
    mode_parser = commands.add_parser("mode", help="Change and confirm noise-control mode")
    mode_parser.add_argument("mode", choices=MODES)
    mode_parser.add_argument("--mac", help="Select one paired Q20i by Bluetooth MAC")
    mode_parser.add_argument("--via-cli", action="store_true", help="Use the optional OpenSCQ30 helper")
    args = parser.parse_args()
    result = status_query(args.mac, MODES[args.mode] if args.command == "mode" else None,
                          diagnostics=args.command == "status" and args.diagnostics,
                          battery_only=args.command == "status" and args.battery_only,
                          via_cli=args.via_cli)
    print(json.dumps(result, allow_nan=False))
    if args.command == "mode":
        return 0 if result["status"] == "ready" else 1
    return 1 if result["status"] == "error" else 0


if __name__ == "__main__":
    sys.exit(main())
