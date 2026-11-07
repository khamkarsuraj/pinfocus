#!/usr/bin/env python3
"""Times a Pinfocus focus phase against the wall clock (#33, NFR Accuracy: drift under 1 s per hour).

Run it, then start the timer. It polls the chip's VoiceOver value (via System Events) twice a second,
records when the value first reads "remaining, Focus" and when it stops doing so (the phase ended), and
prints the elapsed wall time against the expected phase length.

    Tools/measure_timer_accuracy.py [expected_minutes]   (default 60)

Launch the app with `--args -timer.focusMinutes 60` for a one-hour phase without touching your settings.
"""
import subprocess
import sys
import time

SCRIPT = 'tell application "System Events" to tell process "Pinfocus" to get value of menu bar item 1 of menu bar 2'


def chip_value():
    try:
        return subprocess.run(["osascript", "-e", SCRIPT], capture_output=True, text=True, timeout=5).stdout.strip()
    except subprocess.TimeoutExpired:
        return ""


def main():
    expected = int(sys.argv[1]) * 60 if len(sys.argv) > 1 else 3600
    print("Waiting for the focus phase to start...", flush=True)
    while "Focus" not in chip_value():
        time.sleep(0.5)
    started = time.time()
    print(f"Started at {time.strftime('%H:%M:%S')}; expecting the phase to end in {expected} s.", flush=True)
    last = ""
    while True:
        value = chip_value()
        if "Focus" not in value:
            ended = time.time()
            break
        last = value
        time.sleep(0.5)
    elapsed = ended - started
    print(f"Ended at {time.strftime('%H:%M:%S')} (last reading: {last!r}, then {value!r}).")
    print(f"Elapsed {elapsed:.1f} s against {expected} s: drift {elapsed - expected:+.1f} s (poll interval 0.5 s).")


if __name__ == "__main__":
    main()
