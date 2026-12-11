"""A bounded BlueZ SPP client. Requires distro dbus-python and PyGObject."""

import re
import socket
import time


SPP_UUID = "00001101-0000-1000-8000-00805f9b34fb"
DEVICE_IFACE = "org.bluez.Device1"
PROFILE_PATH = "/io/github/doji/SoundcoreQ20i"
MAC_PATTERN = re.compile(r"(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\Z")
MODEL_PATTERN = re.compile(r"\b(?:q20i|a3004)\b", re.IGNORECASE)


class DeviceError(Exception):
    pass


def select_device(objects, address=None, known_addresses=()):
    """Find an existing Q20i connection, including renamed registered headsets."""
    if address and not MAC_PATTERN.fullmatch(address):
        raise DeviceError("Invalid Bluetooth MAC address.")
    matches = []
    known_addresses = {str(a).upper() for a in known_addresses}
    for path, interfaces in objects.items():
        props = interfaces.get(DEVICE_IFACE, {})
        identity = " ".join(str(props.get(k, "")).replace("_", " ") for k in ("Name", "Alias"))
        model_matches = MODEL_PATTERN.search(identity) or str(props.get("Address", "")).upper() in known_addresses
        known_device = props.get("Connected", False) or props.get("Paired", False) or props.get("Bonded", False)
        if not model_matches or not known_device:
            continue
        if address and str(props.get("Address", "")).upper() != address.upper():
            continue
        matches.append((str(path), interfaces))
    connected = [m for m in matches if m[1][DEVICE_IFACE].get("Connected", False)]
    choices = connected or matches
    if len(choices) > 1:
        raise DeviceError("Multiple Q20i devices found. Set the headset MAC in plugin settings.")
    return choices[0] if choices else None


def connect_bus():
    try:
        import dbus
        from dbus.mainloop.glib import DBusGMainLoop
    except ImportError as exc:
        raise DeviceError("Install python-dbus and python-gobject to read the headset.") from exc
    DBusGMainLoop(set_as_default=True)
    return dbus.SystemBus()


def managed_objects(bus):
    import dbus

    return dbus.Interface(bus.get_object("org.bluez", "/"),
                          "org.freedesktop.DBus.ObjectManager").GetManagedObjects(timeout=3)


class ProfileTransport:
    """Let BlueZ discover the RFCOMM channel using SDP and pass its socket FD."""

    def __init__(self, bus, device_path, uuid=SPP_UUID):
        self.bus = bus
        self.device_path = device_path
        self.uuid = uuid
        self.sock = None
        self.registered = False
        self.profile = None
        self.failure = None
        self.loop = None

    def __enter__(self):
        import dbus
        import dbus.service
        from gi.repository import GLib

        transport = self

        class Profile(dbus.service.Object):
            @dbus.service.method("org.bluez.Profile1", in_signature="", out_signature="")
            def Release(self):
                transport.registered = False
                transport.fail("Bluetooth released the settings connection.")

            @dbus.service.method("org.bluez.Profile1", in_signature="oha{sv}", out_signature="")
            def NewConnection(self, device, fd, properties):
                incoming = socket.socket(fileno=fd.take())
                if str(device) != transport.device_path or transport.sock is not None:
                    incoming.close()
                    raise dbus.exceptions.DBusException(
                        "Unexpected settings connection", name="org.bluez.Error.Rejected")
                transport.sock = incoming
                transport.loop.quit()

            @dbus.service.method("org.bluez.Profile1", in_signature="o", out_signature="")
            def RequestDisconnection(self, device):
                if str(device) == transport.device_path:
                    if transport.sock is not None:
                        transport.sock.close()
                        transport.sock = None
                    transport.fail("Headset disconnected from the settings service.")

        self.loop = GLib.MainLoop()
        self.profile = Profile(self.bus, PROFILE_PATH)
        self.manager = dbus.Interface(self.bus.get_object("org.bluez", "/org/bluez"),
                                      "org.bluez.ProfileManager1")
        self.device = dbus.Interface(self.bus.get_object("org.bluez", self.device_path), DEVICE_IFACE)
        timer = None
        try:
            self.manager.RegisterProfile(PROFILE_PATH, self.uuid, {
                "Name": "Soundcore Q20i settings",
                "Role": "client",
                "RequireAuthentication": dbus.Boolean(True),
                "RequireAuthorization": dbus.Boolean(False),
                "AutoConnect": dbus.Boolean(False),
            }, timeout=3)
            self.registered = True
            timer = GLib.timeout_add(7000, lambda: self.fail("Settings connection timed out."))
            self.device.ConnectProfile(self.uuid, reply_handler=lambda: None,
                                       error_handler=lambda e: self.fail(str(e)), timeout=7)
            self.loop.run()
            if self.failure or self.sock is None:
                raise DeviceError(self.failure or "No settings socket received.")
            self.sock.settimeout(3)
            return self
        except BaseException:
            self.close()
            raise
        finally:
            if timer is not None and GLib.MainContext.default().find_source_by_id(timer):
                GLib.source_remove(timer)

    def fail(self, message):
        self.failure = message
        if self.loop is not None:
            self.loop.quit()
        return False

    def close(self):
        # Closing our FD ends only the settings stream; never disconnect audio.
        if self.sock is not None:
            self.sock.close()
            self.sock = None
        if self.registered:
            try:
                self.manager.UnregisterProfile(PROFILE_PATH, timeout=2)
            except Exception:
                pass
            self.registered = False
        if self.profile is not None:
            self.profile.remove_from_connection()
            self.profile = None

    def __exit__(self, *_):
        self.close()

    def exchange(self, request, command, decoder, timeout=3):
        from protocol import FrameDecoder

        frames = FrameDecoder()
        deadline = time.monotonic() + timeout
        self.sock.sendall(request)
        while time.monotonic() < deadline:
            self.sock.settimeout(max(0.01, deadline - time.monotonic()))
            chunk = self.sock.recv(4096)
            if not chunk:
                raise DeviceError("Headset closed the settings connection.")
            for incoming_command, body in frames.feed(chunk):
                if incoming_command == command:
                    return decoder(body)
        raise DeviceError("Headset did not return the requested setting.")
