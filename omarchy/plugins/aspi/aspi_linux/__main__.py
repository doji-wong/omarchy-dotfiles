"""CLI entrypoint for launching the Aspi Linux daemon."""

from __future__ import annotations

import argparse
import os
import signal
import sys
import time

from .branding import APP_NAME
from .server import AspiRuntime


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Aspi Arch Linux / Omarchy desktop & coding-agent bridge daemon")
    parser.add_argument("--host", default=os.environ.get("ASPI_HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("ASPI_PORT", "0")))
    args = parser.parse_args(argv)

    runtime = AspiRuntime(host=args.host, port=args.port)
    runtime.agent.ensure_user_files()
    base_url = runtime.start(write_manifest=True)
    print(f"{APP_NAME} running at {base_url}", flush=True)
    print(f"Control panel: {base_url}/control", flush=True)
    print(f"Runtime manifest: {runtime.manifest_path}", flush=True)

    stop_flag = {"stop": False}

    def _handle_signal(_sig: int, _frame) -> None:
        stop_flag["stop"] = True

    signal.signal(signal.SIGINT, _handle_signal)
    signal.signal(signal.SIGTERM, _handle_signal)

    try:
        while not stop_flag["stop"]:
            time.sleep(0.25)
    finally:
        runtime.stop()
    return 0


if __name__ == "__main__":
    sys.exit(main())
