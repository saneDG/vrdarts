#!/bin/sh
# Tests, exports and packages every build. Needs Godot 4.7.2 with its export templates.
# Usage: tools/build.sh [version]     (set GODOT to use a specific binary)
set -eu
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
version="${1:-dev}"
rm -rf build
mkdir -p build/steam-frame build/windows build/linux build/dist
"$godot" --headless --xr-mode off --path . --import
"$godot" --headless --xr-mode off --path . -s tests/test_rules.gd
"$godot" --headless --xr-mode off --path . --fixed-fps 60 -s tests/play_through.gd
"$godot" --headless --xr-mode off --path . --fixed-fps 90 -s tests/test_hands.gd
"$godot" --headless --xr-mode off --path . --export-release "Steam Frame"
"$godot" --headless --xr-mode off --path . --export-release "Windows"
"$godot" --headless --xr-mode off --path . --export-release "Linux PC"
cp steamframe/launch.sh steamframe/install.py vrpreferences.json build/steam-frame/
chmod 755 build/steam-frame/launch.sh build/steam-frame/install.py build/steam-frame/frame-darts.arm64
tar -C build --transform 's/^steam-frame/frame-darts/' --owner=0 --group=0 \
	-czf "build/dist/frame-darts-$version-steam-frame.tar.gz" steam-frame
(cd build/windows && zip -qr "../dist/frame-darts-$version-windows.zip" .)
tar -C build --transform 's/^linux/frame-darts/' --owner=0 --group=0 \
	-czf "build/dist/frame-darts-$version-linux-pc.tar.gz" linux
ls -l build/dist
