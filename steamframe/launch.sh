#!/bin/sh
# Starts Frame Darts on the Steam Frame with the headset's own OpenXR runtime. Also restarts it after
# an update, and goes back to the previous version if a new one doesn't start.
set -u
cd "$(dirname "$0")" || exit 1
logs="${XDG_STATE_HOME:-$HOME/.local/state}/frame-darts"
mkdir -p "$logs"
runtime=/opt/steamvr/steamxr_linuxarm64.json
if [ -z "${XR_RUNTIME_JSON:-}" ] && [ -e "$runtime" ]; then
	export XR_RUNTIME_JSON="$runtime"
fi
export FRAME_DARTS_LAUNCHER=1

# Steam stops this script when you close the game, so pass that on.
stopped=0
./frame-darts.arm64 --xr-mode on --log-file "$logs/godot.log" "$@" &
game=$!
trap 'stopped=1; kill -TERM "$game" 2>/dev/null' TERM INT HUP
wait "$game"
code=$?
if [ "$stopped" -eq 1 ]; then
	wait "$game" 2>/dev/null
	exit 0
fi

if [ "$code" -eq 42 ]; then
	exec ./launch.sh "$@"
fi
# The game deletes *.old once it has run for a few seconds. If they are still here after a crash,
# the update is at fault.
if [ "$code" -ne 0 ] && ls ./*.old >/dev/null 2>&1; then
	echo "The new version stopped with code $code. Going back to the previous one." >>"$logs/update.log"
	for old in ./*.old; do
		mv -f "$old" "${old%.old}"
	done
	exec ./launch.sh "$@"
fi
exit "$code"
