"""Wayland screenshot capture via grim + Pillow normalization for Aspi."""

from __future__ import annotations

import base64
import shutil
import subprocess
import time
from pathlib import Path
from typing import Any

from PIL import Image

from ..branding import screenshots_dir


class ScreenshotService:
    """Captures window or full-monitor PNGs via `grim` with exact coordinate contracts."""

    def __init__(self, out_dir: Path | None = None, runner=None) -> None:
        self._out_dir = out_dir or screenshots_dir()
        self._runner = runner or self._default_runner

    @staticmethod
    def _default_runner(args: list[str], timeout: float = 5.0) -> subprocess.CompletedProcess:
        return subprocess.run(args, capture_output=True, text=True, timeout=timeout, check=False)

    def capture_window(
        self,
        window: dict[str, Any],
        state_token: str,
        image_mode: str = "path",
        max_dimension: int = 1600,
    ) -> dict[str, Any]:
        mode = (image_mode or "path").lower()
        if mode == "omit":
            return {
                "status": "omitted",
                "image": None,
                "rawRetinaCapture": None,
                "coordinateContract": None,
                "captureError": None,
            }

        if not shutil.which("grim"):
            return {
                "status": "tool_missing",
                "image": None,
                "rawRetinaCapture": None,
                "coordinateContract": None,
                "captureError": "grim is not installed (run: omarchy pkg add grim).",
            }

        frame = window.get("frameAppKit") or {}
        x = int(round(float(frame.get("x", 0))))
        y = int(round(float(frame.get("y", 0))))
        w = int(round(float(frame.get("width", 0))))
        h = int(round(float(frame.get("height", 0))))
        if w <= 1 or h <= 1:
            return {
                "status": "failed",
                "image": None,
                "rawRetinaCapture": None,
                "coordinateContract": None,
                "captureError": f"Invalid window geometry ({w}x{h}).",
            }

        return self._capture_region(x, y, w, h, state_token, mode, max_dimension, "grim_window_region")

    def capture_output(
        self,
        output: dict[str, Any],
        state_token: str,
        image_mode: str = "path",
        max_dimension: int = 1600,
    ) -> dict[str, Any]:
        """Capture a whole monitor (Hyprland `monitors -j` entry) in global logical coordinates."""
        if not shutil.which("grim"):
            return {"status": "tool_missing", "image": None, "rawRetinaCapture": None, "coordinateContract": None,
                    "captureError": "grim is not installed (run: omarchy pkg add grim)."}
        scale = float(output.get("scale") or 1.0) or 1.0
        x = int(output.get("x") or 0)
        y = int(output.get("y") or 0)
        w = int(round(float(output.get("width") or 0) / scale))
        h = int(round(float(output.get("height") or 0) / scale))
        return self._capture_region(x, y, w, h, state_token, (image_mode or "path").lower(), max_dimension, "grim_monitor")

    def _capture_region(
        self,
        x: int,
        y: int,
        w: int,
        h: int,
        state_token: str,
        mode: str,
        max_dimension: int,
        capture_kind: str,
    ) -> dict[str, Any]:
        self._out_dir.mkdir(parents=True, exist_ok=True)
        self._prune_old_screenshots()
        stamp = int(time.time() * 1000)
        safe_token = "".join(ch for ch in state_token if ch.isalnum() or ch in "-_")[:24] or "shot"
        raw_path = self._out_dir / f"aspi-{safe_token}-{stamp}.jpg"

        geometry = f"{x},{y} {w}x{h}"
        # Downscale inside grim (no PIL re-encode) and emit JPEG: ~15ms instead of ~230ms for a PNG,
        # and a ~4x smaller payload when the image is attached to the model.
        args = ["grim", "-t", "jpeg", "-q", "82", "-g", geometry]
        # Always pin the scale so HiDPI outputs don't produce 2x images: image pixels == logical pixels
        # unless the window is larger than max_dimension.
        longest = max(w, h)
        args.extend(["-s", f"{min(1.0, max_dimension / float(longest)):.4f}"])
        args.append(str(raw_path))
        res = self._runner(args)
        if res.returncode != 0 or not raw_path.exists():
            return {
                "status": "failed",
                "image": None,
                "rawRetinaCapture": None,
                "coordinateContract": None,
                "captureError": f"grim capture failed for region '{geometry}': {res.stderr.strip()}",
            }

        try:
            with Image.open(raw_path) as img:  # header read only; cheap
                pixel_w, pixel_h = img.size
        except Exception as exc:
            return {
                "status": "failed",
                "image": None,
                "rawRetinaCapture": None,
                "coordinateContract": None,
                "captureError": f"Failed to inspect captured image: {exc}",
            }

        image_b64: str | None = None
        if mode == "base64":
            image_b64 = base64.b64encode(raw_path.read_bytes()).decode("ascii")

        scale_x = float(w) / float(pixel_w) if pixel_w else 1.0
        scale_y = float(h) / float(pixel_h) if pixel_h else 1.0

        image_dto = {
            "imagePath": str(raw_path),
            "imageBase64": image_b64,
            "mimeType": "image/jpeg",
            "pixelWidth": pixel_w,
            "pixelHeight": pixel_h,
            "coordinateOrigin": "top_left",
            "coordinateSpace": "window_image_pixels",
            "captureKind": capture_kind,
        }
        coord_contract = {
            "windowLogicalFrame": {"x": x, "y": y, "width": w, "height": h},
            "imagePixelSize": {"width": pixel_w, "height": pixel_h},
            "scaleToWindowLogical": {"x": round(scale_x, 6), "y": round(scale_y, 6)},
            "origin": "top_left",
        }
        return {
            "status": "captured",
            "image": image_dto,
            "rawRetinaCapture": None,
            "coordinateContract": coord_contract,
            "captureError": None,
        }

    def _prune_old_screenshots(self, keep: int = 40) -> None:
        try:
            files = sorted(self._out_dir.glob("aspi-*.*"), key=lambda p: p.stat().st_mtime, reverse=True)
            for old in files[keep:]:
                old.unlink(missing_ok=True)
        except Exception:
            pass
