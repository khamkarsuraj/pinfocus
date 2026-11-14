#!/usr/bin/env python3
"""Times a Pinfocus focus phase against the wall clock (#33, NFR Accuracy: drift under 1 s per hour).

Run it, then start the timer. It polls the chip's VoiceOver value (via System Events) until the value
first reads "remaining, Focus", leaves the app alone for the bulk of the phase (an accessibility read is
answered on the app's main thread, so polling would show up as the app's CPU in a parallel
`measure_performance.sh` run), then polls four times a second through the last minute to catch the
moment the value stops saying Focus. It prints the elapsed wall time against the expected phase length.

    Tools/measure_timer_accuracy.py [expected_minutes] [pid]   (default 60; pid picks one of several copies)

Launch the app with `--args -timer.focusMinutes 60` for a one-hour phase without touching your settings.
"""
import subprocess
import sys
import time

FINE_POLL = 0.25
FINE_WINDOW = 60  # seconds before the expected end to start polling at FINE_POLL
COARSE_POLL = 30  # a pause or quit mid-phase is still noticed within this


def chip_value(pid):
    process = f"(first process whose unix id is {pid})" if pid else 'process "Pinfocus"'
    script = f'tell application "System Events" to tell {process} to get value of menu bar item 1 of menu bar 2'
    try:
        return subprocess.run(["osascript", "-e", script], capture_output=True, text=True, timeout=5).stdout.strip()
    except subprocess.TimeoutExpired:
        return ""


def main():
    expected = int(sys.argv[1]) * 60 if len(sys.argv) > 1 else 3600
    pid = int(sys.argv[2]) if len(sys.argv) > 2 else None
    print("Waiting for the focus phase to start...", flush=True)
    while "Focus" not in chip_value(pid):
        time.sleep(0.5)
    started = time.time()
    print(f"Started at {time.strftime('%H:%M:%S')}; expecting the phase to end in {expected} s.", flush=True)
    last = ""
    while True:
        remaining = expected - (time.time() - started)
        time.sleep(FINE_POLL if remaining < FINE_WINDOW else min(COARSE_POLL, max(FINE_POLL, remaining - FINE_WINDOW)))
        value = chip_value(pid)
        if "Focus" not in value:
            ended = time.time()
            break
        last = value
    elapsed = ended - started
    print(f"Ended at {time.strftime('%H:%M:%S')} (last reading: {last!r}, then {value!r}).")
    print(f"Elapsed {elapsed:.1f} s against {expected} s: drift {elapsed - expected:+.1f} s (poll interval {FINE_POLL} s).")


if __name__ == "__main__":
    main()
