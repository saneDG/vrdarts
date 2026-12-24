#!/bin/sh
# Runs tests/test_openxr.gd in a simulated headset. Needs monado-service, libopenxr1-monado, xvfb and
# a Vulkan driver (mesa-vulkan-drivers is enough). Tries again if the headset itself doesn't start.
set -eu
cd "$(dirname "$0")/.."
export XR_RUNTIME_JSON=/usr/share/openxr/1/openxr_monado.json

for try in 1 2 3; do
	XDG_RUNTIME_DIR="$(mktemp -d)"
	export XDG_RUNTIME_DIR
	log="$XDG_RUNTIME_DIR/monado.log"
	# The service ends when its input does, so it is given a quiet one.
	mkfifo "$XDG_RUNTIME_DIR/input"
	SIMULATED_ENABLE=1 SIMULATED_LEFT=simple SIMULATED_RIGHT=simple XRT_COMPOSITOR_NULL=1 \
		timeout 200 monado-service <>"$XDG_RUNTIME_DIR/input" >"$log" 2>&1 &
	service=$!
	for second in $(seq 30); do
		[ -S "$XDG_RUNTIME_DIR/monado_comp_ipc" ] && break
		sleep 1
	done
	sleep 3
	code=0
	timeout 180 xvfb-run -a "${GODOT:-godot}" --xr-mode on --audio-driver Dummy --path . \
		-s tests/test_openxr.gd || code=$?
	kill "$service" 2>/dev/null || true
	wait "$service" 2>/dev/null || true
	# 3 means the game never got a headset, which says nothing about the game.
	[ "$code" -eq 3 ] || exit "$code"
	echo "No simulated headset on try $try:"
	tail -n 15 "$log"
done
exit 1
