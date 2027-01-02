#!/bin/sh
# test-desktop.sh - Phase 9 gate: the desktop image (run-hyprland.sh
# prepare: base image + /usr/pkg + desktop/ session files) boots and
#  1. Hyprland is up after boot (rc.d/hyprland, hyprland=YES from the
#     minix-desktop package) as "desk", rc.d stop ends it; then
#     `start-hyprland` runs Hyprland as the unprivileged user "desk",
#     SUPER+Return opens foot (UTF-8 locale), typed text runs in its shell,
#     a crashing client leaves no core file (needs RLIMIT_CORE in PM, OS
#     change 44), the menu (SUPER+Space) changes the theme, the settings
#     work, SUPER+SHIFT+B opens the web browser (cog): typed address,
#     Ctrl+L, back, close; status/ctl/stop work (tests/desktop/desktop.sh
#     session);
#  2. after `start-hyprland disable` the next boot comes up without it,
#     checked on a scratch copy of the image; Hyprland, started there, ends
#     without a crash when the display driver stops, as at poweroff.
# Screendumps: tests/last-desktop.ppm, tests/last-desktop-boot.ppm,
# tests/last-desktop-web.ppm (with -amd64 on amd64).
# IMAGE=<path> overrides the BASE image.  NOPREPARE=1 reuses
# build/desktop/minix-desktop.img (under build/amd64/ with ARCH=amd64).
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
# KARGS=<boot variables> boots with them (e.g. KARGS=no_apic=0), SMP=<n> with
# n virtual CPUs. BOOTDIR=<dir> selects alternate boot modules. SETUP=<cmd>
# runs after login on every boot; PRESESSION=<cmd> runs only before the main
# session checks (for example, to restart the desktop on replacement libraries).
# EXTRA_PAYLOAD=<dir> copies additional files into the guest test disk.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/paths.sh"
REPO=$MINIX_DIR
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-desktop"
		IMG="$HERE/build/desktop/minix-desktop.img"
		BOOTDIR=${BOOTDIR:-$OBJROOT/obj.docker.i386/destdir.i386/boot/minix/.temp}
		LOG="$HERE/tests/last-desktop-gate.log"
		SHOT="$HERE/tests/last-desktop.ppm"
		SHOT2="$HERE/tests/last-desktop-boot.ppm"
		SHOTW="$HERE/tests/last-desktop-web.ppm"
		SHOTP="$HERE/tests/last-desktop-power.ppm"
		SHOTT="$HERE/tests/last-desktop-theme.ppm"
		MEM=${MEM:-768}
		;;
	amd64)
		WORK="$HERE/build/amd64/test-desktop"
		IMG="$HERE/build/amd64/desktop/minix-desktop.img"
		BOOTDIR=${BOOTDIR:-$OBJROOT/obj.docker.amd64/destdir.amd64/boot/minix/.temp}
		LOG="$HERE/tests/last-desktop-gate-amd64.log"
		SHOT="$HERE/tests/last-desktop-amd64.ppm"
		SHOT2="$HERE/tests/last-desktop-boot-amd64.ppm"
		SHOTW="$HERE/tests/last-desktop-web-amd64.ppm"
		SHOTP="$HERE/tests/last-desktop-power-amd64.ppm"
		SHOTT="$HERE/tests/last-desktop-theme-amd64.ppm"
		MEM=${MEM:-1024}
		;;
	*) echo "test-desktop: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac

[ -n "${NOPREPARE:-}" ] && [ -f "$IMG" ] || ARCH="$ARCH" "$HERE/run-hyprland.sh" prepare
rm -rf "$WORK"; mkdir -p "$WORK/payload/scripts"
cp "$HERE/tests/desktop/"*.sh "$WORK/payload/scripts/"
[ -z "${EXTRA_PAYLOAD:-}" ] || cp -a "$EXTRA_PAYLOAD/." "$WORK/payload/"
rm -f "$SHOT" "$SHOT2" "$SHOTW" "$SHOTP" "$SHOTT" "$LOG"
TYPE="sendkey t; sendkey o; sendkey u; sendkey c; sendkey h; sendkey spc"
TYPE="$TYPE; sendkey slash; sendkey t; sendkey m; sendkey p; sendkey slash"
TYPE="$TYPE; sendkey d; sendkey e; sendkey s; sendkey k; sendkey o; sendkey k"
TYPE="$TYPE; sendkey ret"
TYPEF=$(echo "$TYPE" | sed 's/sendkey d; sendkey e; sendkey s; sendkey k/sendkey f; sendkey o; sendkey o; sendkey t/')
# The bar's Power button: pointer into the top right corner (flat
# acceleration: QEMU's movements map 1:1, the corner clamps), then 16
# pixels left and 14 down onto the button; click.
# In small steps with pauses: QEMU adds up moves that the guest has not read,
# and the way back out of the corner would be lost in them.
POWER=$(for i in 1 2 3 4 5 6; do printf 'mouse_move 300 -300; wait 100; '; done)
POWER="$POWER mouse_move -16 14; wait 300; mouse_button 1; wait 100; mouse_button 0"
WEB="sendkey slash; sendkey e; sendkey t; sendkey c; sendkey slash"
WEB="$WEB; sendkey m; sendkey o; sendkey t; sendkey d; sendkey ret"
# "appear", Return, "theme", Return, "tokyo", Return
MENU=
for k in a p p e a r ret . t h e m e ret . t o k y o ret; do
	MENU="$MENU${MENU:+; }$([ $k = . ] && echo wait 1500 || echo sendkey $k)"
done
rc=0
boot() {	# <log suffix> <image> <harness args...>
	l=$1 i=$2; shift 2
	"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" --image "$i" --bootdir "$BOOTDIR" \
		--payload "$WORK/payload" --net --timeout 900 --mem "$MEM" \
		--kargs "${KARGS:-}" --smp "${SMP:-1}" \
		--cmd "${SETUP:-true}" "$@" \
		--expect 'HARNESS:DONE:0' --log "$WORK/$l.log" > /dev/null || rc=1
	cat "$WORK/$l.log" >> "$LOG"
}
boot session "$IMG" \
	--input "openterm=sendkey meta_l-ret" --input "typecmd=$TYPE" \
	--input "shot=screendump $SHOT" --input "shot2=screendump $SHOT2" \
	--input "openfoot=sendkey meta_l-alt-ret" --input "typefoot=$TYPEF" \
	--input "power=$POWER" --input "shotpower=screendump $SHOTP" \
	--input "menu=sendkey meta_l-spc" --input "menutheme=$MENU" \
	--input "shottheme=screendump $SHOTT" \
	--input "cancel=sendkey esc" --input "keys=sendkey meta_l-k" \
	--input "altkey=sendkey alt-3" \
	--input "openweb=sendkey meta_l-shift-b" --input "typeweb=$WEB" \
	--input "ctrll=sendkey ctrl-l" --input "back=sendkey ctrl-bracket_left" \
	--input "closeweb=sendkey meta_l-w" --input "shotweb=screendump $SHOTW" \
	--cmd "${PRESESSION:-true}" \
	--cmd 'sh /mnt/scripts/desktop.sh session' --expect DESKTOP-SESSION-OK

cp --sparse=always "$IMG" "$WORK/disabled.img"
boot disable "$WORK/disabled.img" --persist \
	--cmd 'sh /mnt/scripts/desktop.sh disable' --expect DESKTOP-DISABLE-OK
boot disabled "$WORK/disabled.img" \
	--cmd 'sh /mnt/scripts/desktop.sh disabled' --expect DESKTOP-DISABLED-OK
if grep -a -q 'coredump signal.*/ Hyprland' "$WORK/disabled.log"; then
	echo "DESKTOP: FAIL Hyprland crashed when the display driver stopped" >> "$LOG"; rc=1
else echo "DESKTOP: ok   Hyprland did not crash" >> "$LOG"; fi
rm -f "$WORK/disabled.img"
grep -a '^DESKTOP' "$LOG" | tr -d '\r'
# share <file> <rrggbb>: per mille of the picture's pixels in that color.
share() {
	[ -f "$1" ] || { echo 0; return; }
	python3 - "$1" "$2" <<'PY'
import sys
# Not split(): the first pixels may look like white space.
magic, dims, maxval, px = open(sys.argv[1], 'rb').read().split(b'\n', 3)
w, h = map(int, dims.split())
c = bytes.fromhex(sys.argv[2])
n = sum(1 for i in range(0, w * h * 3, 3)
        if all(abs(px[i + k] - c[k]) < 5 for k in range(3)))
print(1000 * n // (w * h))
PY
}
drawn() {	# <what> <file> <rrggbb> <min> <max>
	s=$(share "$2" "$3")
	if [ "$s" -ge "$4" ] && [ "$s" -le "$5" ]; then echo "DESKTOP: ok   $1: $s per mille"
	else echo "DESKTOP: FAIL $1: $s per mille (want $4..$5)"; rc=1; fi
}
# The border of the active window and the terminals' background, before and
# after the theme was changed in the menu.
drawn "border, theme hyprminix" "$SHOT" 38c6e6 3 30
drawn "border, theme tokyo-night" "$SHOTT" 7aa2f7 3 30
drawn "terminals, theme tokyo-night" "$SHOTT" 1a1b26 500 980
# The web screendump (after Ctrl+L): the start page's background fills
# the browser's tile, a quarter of the screen (beside kitty and foot).
# A view that stopped drawing is white.
drawn "web start page" "$SHOTW" 1d2330 120 600
exit $rc
