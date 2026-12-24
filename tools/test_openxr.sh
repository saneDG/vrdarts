#!/bin/sh
# Runs tests/test_openxr.gd in a simulated headset. Needs monado-service, libopenxr1-monado, xvfb and
# a Vulkan driver (mesa-vulkan-drivers is enough).
set -eu
cd "$(dirname "$0")/.."
XDG_RUNTIME_DIR="$(mktemp -d)"
export XDG_RUNTIME_DIR XR_RUNTIME_JSON=/usr/share/openxr/1/openxr_monado.json
sleep 100 | SIMULATED_ENABLE=1 SIMULATED_LEFT=simple SIMULATED_RIGHT=simple XRT_COMPOSITOR_NULL=1 \
	timeout 100 monado-service >"$XDG_RUNTIME_DIR/monado.log" 2>&1 &
trap 'pkill -f "^monado-service" || true' EXIT
sleep 4
timeout 90 xvfb-run -a "${GODOT:-godot}" --xr-mode on --audio-driver Dummy --path . -s tests/test_openxr.gd
