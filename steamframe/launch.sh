#!/bin/sh
# Starts Frame Darts on the Steam Frame with the headset's own OpenXR runtime.
set -eu
cd "$(dirname "$0")"
logs="${XDG_STATE_HOME:-$HOME/.local/state}/frame-darts"
mkdir -p "$logs"
runtime=/opt/steamvr/steamxr_linuxarm64.json
if [ -z "${XR_RUNTIME_JSON:-}" ] && [ -e "$runtime" ]; then
	export XR_RUNTIME_JSON="$runtime"
fi
exec ./frame-darts.arm64 --xr-mode on --log-file "$logs/godot.log" "$@"
