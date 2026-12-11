"""Source-established Soundcore framing and the Q20i five-level battery reply.

References and evidence limits are recorded in ../evidence/FINDINGS.md.
"""

import struct
import re


OUTBOUND = bytes.fromhex("08 ee 00 00 00")
INBOUND = bytes.fromhex("09 ff 00 00 01")
BATTERY_COMMAND = (0x01, 0x03)
STATE_COMMAND = (0x01, 0x01)
SET_MODES_COMMAND = (0x06, 0x81)
AMBIENT_MODES = {0: "NoiseCanceling", 1: "Transparency", 2: "Normal"}


def packet(command, body=b""):
    frame = OUTBOUND + bytes(command) + struct.pack("<H", 10 + len(body)) + body
    return frame + bytes([sum(frame) & 0xFF])


class FrameDecoder:
    """Incremental framing: do not mistake RFCOMM reads for packet boundaries."""

    def __init__(self):
        self.buffer = bytearray()

    def feed(self, chunk):
        self.buffer.extend(chunk)
        frames = []
        while self.buffer:
            start = self.buffer.find(INBOUND)
            if start < 0:
                self.buffer[:] = self.buffer[-(len(INBOUND) - 1):]
                break
            del self.buffer[:start]
            if len(self.buffer) < 9:
                break
            size = int.from_bytes(self.buffer[7:9], "little")
            if not 10 <= size <= 4096:
                del self.buffer[0]
                continue
            if len(self.buffer) < size:
                break
            frame = self.buffer[:size]
            if (sum(frame[:-1]) & 0xFF) != frame[-1]:
                del self.buffer[0]
                continue
            frames.append((tuple(frame[5:7]), bytes(frame[9:-1])))
            del self.buffer[:size]
        return frames


def decode_battery(body):
    if len(body) != 1 or body[0] > 5:
        raise ValueError("Unexpected Q20i battery reply; expected a level from 0 to 5.")
    return {"level": body[0], "max_level": 5, "percentage_estimate": body[0] * 20}


def decode_state(body):
    # A3004StateUpdatePacket: 2 battery + 5 firmware + 16 serial +
    # 12 opaque EQ + 4 mode bytes. Upstream permits extension bytes after 39.
    if (len(body) < 39 or not re.fullmatch(rb"[0-9]{2}\.[0-9]{2}", body[2:7])
            or not re.fullmatch(rb"[A-Za-z0-9]{16}", body[7:23])
            or body[35] not in AMBIENT_MODES):
        raise ValueError("The headset returned an unrecognized Q20i state layout.")
    return {"battery_level": body[0] if body[0] <= 5 else None,
            "is_charging": body[1] == 1, "firmware_version": body[2:7].decode("ascii"),
            "noise_mode": AMBIENT_MODES[body[35]], "raw_modes": bytes(body[35:39])}


def mode_body(raw_modes, desired):
    if len(raw_modes) != 4 or desired not in AMBIENT_MODES.values():
        raise ValueError("Invalid Q20i noise-mode change.")
    ambient = next(key for key, name in AMBIENT_MODES.items() if name == desired)
    # Preserve the real device's auxiliary bytes, including unknown enum values.
    return bytes([ambient]) + raw_modes[1:]
