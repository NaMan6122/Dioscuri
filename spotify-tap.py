#!/usr/bin/env python3
"""
Stream Spotify's audio to stdout as 48 kHz, 16-bit stereo PCM.

Uses pcmtap's Core Audio process tap so the official Spotify app can play
(including accounts that Spotify's 2026 DRM migration blocks from librespot).
The tap mutes Spotify's direct speaker output while it is being read; Snapcast
is then the only thing you hear, on both Macs.

Snapserver runs this as its "process" source. Logs go to stderr so they show
up in the Snapserver log.
"""

from __future__ import annotations

import signal
import sys
import time

import numpy as np
import soxr
from pcmtap import PermissionMissing, Tap, TapError

TARGET_RATE = 48000
TARGET_CHANNELS = 2
RETRY_SECONDS = 2.0

_stopping = False


def _stop(_signum, _frame):
    global _stopping
    _stopping = True
    raise KeyboardInterrupt


def _log(message: str) -> None:
    print(f"spotify-tap: {message}", file=sys.stderr, flush=True)


def _to_pcm16(chunk: bytes, rate: int, channels: int) -> bytes:
    samples = np.frombuffer(chunk, dtype=np.float32)
    if samples.size == 0:
        return b""

    if channels <= 0:
        channels = 1
    samples = samples.reshape(-1, channels)

    if channels == 1:
        samples = np.repeat(samples, TARGET_CHANNELS, axis=1)
    elif channels > TARGET_CHANNELS:
        samples = samples[:, :TARGET_CHANNELS]

    if rate != TARGET_RATE:
        samples = np.stack(
            [
                soxr.resample(samples[:, channel], rate, TARGET_RATE, quality="HQ")
                for channel in range(samples.shape[1])
            ],
            axis=1,
        )

    samples = np.clip(samples, -1.0, 1.0)
    return (samples * 32767.0).astype("<i2", copy=False).tobytes()


def main() -> int:
    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    out = sys.stdout.buffer
    while not _stopping:
        try:
            with Tap(app="Spotify", mute=True) as tap:
                fmt = tap.format
                _log(
                    f"capturing Spotify via Core Audio tap: "
                    f"{fmt.sample_rate} Hz, {fmt.channels} ch"
                )
                for chunk in tap:
                    if _stopping:
                        break
                    try:
                        out.write(_to_pcm16(chunk, fmt.sample_rate, fmt.channels))
                        out.flush()
                    except BrokenPipeError:
                        return 0
        except BrokenPipeError:
            return 0
        except KeyboardInterrupt:
            return 0
        except (PermissionMissing, TapError) as exc:
            if _stopping:
                return 0
            _log(f"tap unavailable: {exc}")
            time.sleep(RETRY_SECONDS)
        except Exception as exc:  # noqa: BLE001 - keep the Snapserver source alive
            if _stopping:
                return 0
            _log(f"capture error: {exc}")
            time.sleep(RETRY_SECONDS)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
