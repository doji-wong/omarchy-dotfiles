"""Minimal A3004 channel-6 controller, grounded in the pinned upstream parser."""

import socket
import time

from bluez import DeviceError
from protocol import FrameDecoder, SET_MODES_COMMAND, STATE_COMMAND, decode_state, mode_body, packet


class RawTransport:
    def __init__(self, address):
        self.address = address
        self.sock = None
        self.frames = FrameDecoder()
        self.seen = []

    def __enter__(self):
        self.sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM)
        try:
            self.sock.settimeout(3)
            self.sock.connect((self.address, 6))
            return self
        except BaseException:
            self.sock.close()
            self.sock = None
            raise

    def __exit__(self, *_):
        if self.sock is not None:
            self.sock.close()

    def request(self, command, body=b"", decoder=lambda value: value, attempts=1):
        for attempt in range(attempts):
            self.sock.sendall(packet(command, body))
            # Match the source controller's bounded read retry schedule. Writes
            # use one attempt; their effect must be confirmed by a fresh state.
            deadline = time.monotonic() + (0.5 * (attempt + 1) if attempts > 1 else 3)
            while time.monotonic() < deadline:
                self.sock.settimeout(max(0.01, deadline - time.monotonic()))
                try:
                    chunk = self.sock.recv(4096)
                except TimeoutError:
                    break
                if not chunk:
                    raise DeviceError("The headset closed its Q20i control channel.")
                for incoming, payload in self.frames.feed(chunk):
                    self.seen.append((incoming, len(payload)))
                    if incoming == command:
                        return decoder(payload)
        raise DeviceError("The Q20i control channel connected but did not return the requested packet.")


def query_native(address, status, mode=None):
    with RawTransport(address) as transport:
        state = transport.request(STATE_COMMAND, decoder=decode_state, attempts=3)
        if mode is not None:
            transport.request(SET_MODES_COMMAND, mode_body(state["raw_modes"], mode))
            state = transport.request(STATE_COMMAND, decoder=decode_state, attempts=3)
            if state["noise_mode"] != mode:
                raise DeviceError("The headset did not confirm the requested noise mode.")
    status.update(noise_mode=state["noise_mode"], noise_modes=["Normal", "Transparency", "NoiseCanceling"],
                  firmware_version=state["firmware_version"], is_charging=state["is_charging"],
                  settings_available=True, native_control=True, control_unavailable=False,
                  control_transport="rfcomm-channel-6")
    level = state["battery_level"]
    if level is not None:
        status.update(battery_level=level, battery_max_level=5)
        if status["battery_percentage"] is None:
            status.update(battery_percentage=level * 20, battery_approximate=True,
                          battery_source="soundcore-five-level")
