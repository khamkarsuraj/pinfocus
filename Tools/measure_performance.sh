#!/bin/bash
# Measures the NFR numbers for a built Pinfocus.app (#33): bundle and zipped size, chip-visible
# time after launch, and average CPU and peak resident memory while the timer runs.
#
#   Tools/measure_performance.sh path/to/Pinfocus.app [minutes]   (default 10)
#
# The script launches the app, waits for the chip's VoiceOver value to leave "Idle" (start the timer
# from the pin or the popover), then samples the process every 10 s. Average CPU is CPU time consumed
# divided by wall time, so it is not sensitive to sampling. Quit the app yourself afterwards.
#
# Nothing else should query the chip while it samples: accessibility reads are answered on the app's main
# thread and show up as its CPU. `Tools/measure_timer_accuracy.py` only polls at the start and the end of
# the phase for that reason, so the two can share one run.
set -euo pipefail

app=${1:?usage: measure_performance.sh Pinfocus.app [minutes]}
minutes=${2:-10}
seconds=$((minutes * 60))

scratch=$(mktemp -d)
ditto -c -k --keepParent "$app" "$scratch/app.zip"
bundle_kb=$(du -sk "$app" | cut -f1)
zip_kb=$(du -k "$scratch/app.zip" | cut -f1)
rm -rf "$scratch"

# Another copy (say, a Debug build under Xcode) may stay running: every reading below is per process, and
# the chip is read from the launched process by pid. The menu bar then shows two chips, so start the timer
# on the right one (the Release pin is the one that appeared last).
before=$(pgrep -x Pinfocus || true)
if [[ -n "$before" ]]; then
  echo "Note: Pinfocus is already running (pid $before); measuring the new copy only." >&2
fi

launched_at=$(date +"%Y-%m-%d %H:%M:%S")  # local time, which is what `log show --start` expects
# Extra arguments (for example `-pins.size regular`) are read by UserDefaults' argument domain and never persisted.
open -n "$app" ${PINFOCUS_ARGS:+--args $PINFOCUS_ARGS}
sleep 4
pid=$(comm -13 <(echo "$before" | sort) <(pgrep -x Pinfocus | sort) | head -1)
[[ -n "$pid" ]] || { echo "Pinfocus did not launch." >&2; exit 1; }
chip_ms=$(/usr/bin/log show --predicate "subsystem == \"app.pinfocus.mac\" AND category == \"MenuBar\" AND processID == $pid" --info \
  --start "$launched_at" 2>/dev/null | grep -o 'Chip shown [0-9]* ms' | head -1 | grep -o '[0-9]*' || true)
echo "Launched pid $pid."

chip_value() {
  osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid) to get value of menu bar item 1 of menu bar 2" 2>/dev/null || true
}

echo "Waiting for the timer to start (chip: $(chip_value))..."
until [[ -n "$(chip_value)" && "$(chip_value)" != *Idle* ]]; do sleep 2; done
echo "Timer running; sampling for $minutes min."

cputime_s() { ps -o cputime= -p "$pid" | awk -F'[:.]' '{ print $1 * 60 + $2 }'; }
start_cpu=$(cputime_s)
start_wall=$(date +%s)
peak_rss_kb=0
elapsed=0
while (( elapsed < seconds )); do
  sleep 10
  rss=$(ps -o rss= -p "$pid" | tr -d ' ')
  (( rss > peak_rss_kb )) && peak_rss_kb=$rss
  elapsed=$(( $(date +%s) - start_wall ))
done
end_cpu=$(cputime_s)
end_wall=$(date +%s)
wall=$(( end_wall - start_wall ))
avg_cpu=$(awk -v c=$((end_cpu - start_cpu)) -v w="$wall" 'BEGIN { printf "%.2f", 100 * c / w }')
end_rss_kb=$(ps -o rss= -p "$pid" | tr -d ' ')
# Physical footprint is what Activity Monitor's Memory column shows; RSS also counts shared framework pages.
footprint=$(vmmap --summary "$pid" 2>/dev/null | awk '/^Physical footprint:/ { print $3 }')
displays=$(system_profiler SPDisplaysDataType 2>/dev/null | grep -c "Resolution:" || echo "?")

cat <<TABLE

| Measure | Value |
| --- | --- |
| Machine | $(sysctl -n machdep.cpu.brand_string), macOS $(sw_vers -productVersion) |
| Displays (pins) | $displays |
| Bundle size | $(awk -v k="$bundle_kb" 'BEGIN { printf "%.1f MB", k / 1024 }') (zipped $(awk -v k="$zip_kb" 'BEGIN { printf "%.1f MB", k / 1024 }')) |
| Chip visible after launch | ${chip_ms:-n/a} ms |
| Average CPU over $wall s, timer running | $avg_cpu % |
| Physical footprint at end | ${footprint:-n/a} |
| Resident set size, end / peak | $(( end_rss_kb / 1024 )) MB / $(( peak_rss_kb / 1024 )) MB |
TABLE
