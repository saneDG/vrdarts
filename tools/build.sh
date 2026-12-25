#!/bin/sh
# Tests, exports and packages the game. Needs Godot 4.7.2 with its export templates, and tar.
# Usage: tools/build.sh [version]     (set GODOT to use a specific binary)
set -eu
cd "$(dirname "$0")/.."
version="${1:-$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)}"
case "$version" in
	*[!0-9.]* | "" | .* | *.) echo "The version must look like 1.2.0, not '$version'" >&2; exit 1 ;;
esac
engine() {
	"${GODOT:-godot}" --headless --xr-mode off --path . "$@"
}

# The version goes into the exported game. The source file is put back afterwards.
cp project.godot /tmp/project.godot.$$
trap 'cp /tmp/project.godot.$$ project.godot; rm -f /tmp/project.godot.$$' EXIT
sed -i "s/^config\/version=.*/config\/version=\"$version\"/" project.godot

rm -rf build
mkdir -p build/steam-frame build/windows build/dist
engine --import
engine -s tests/test_rules.gd
engine -s tests/test_aimer.gd
engine --fixed-fps 60 -s tests/play_through.gd
engine --fixed-fps 90 -s tests/test_hands.gd
engine --fixed-fps 36 -s tests/test_hands.gd -- 36
engine -s tests/test_updater.gd
engine --export-release "Steam Frame"
engine --export-release "Windows"
cp steamframe/launch.sh steamframe/install.py vrpreferences.json build/steam-frame/
chmod 755 build/steam-frame/launch.sh build/steam-frame/install.py build/steam-frame/frame-darts.arm64
tar -C build --transform 's/^steam-frame/frame-darts/' --owner=0 --group=0 \
	-czf build/dist/frame-darts-steam-frame.tar.gz steam-frame
(cd build/windows && zip -qr ../dist/frame-darts-windows.zip .)
python3 tools/make_update.py "$version"
ls -l build/release
