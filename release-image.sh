#!/bin/sh
# release-image.sh [--publish] - the HyprMinix desktop image for download.
#
# Makes the desktop image afresh (run-hyprland.sh prepare: the OS image
# plus `mpkg install minix-desktop git curl vim`, nothing else booted on
# it), then writes to build/<arch>/release/:
#   hyprminix-<release>-<arch>.img.xz   (xz; raw disk image when unpacked)
#   hyprminix-<release>-<arch>.img.xz.sha256
#   system-<arch>, system-<arch>.sig, system-<release>-<arch>-*
#       what "mpkg system upgrade" fetches (minix-ports/pkg/mksystem.py);
#       system/released/<release>.gz is for the next release: commit it
# <release> is the OS release (OS_RELEASE in the minix tree).
#
# --publish uploads all to the GitHub release v<release> of
# hyprminix/hyprminix (created when missing, tagged at this repository's
# commit, whose submodules pin the minix and minix-ports commits the image
# was built from).  It refuses when any of the three is not pushed, has
# uncommitted changes, or the submodule pins are not the trees built
# from: the tag must name code people can get.  Publishing is
# outward-facing: only when asked to.
#
# Env: ARCH (default amd64), REPO (default hyprminix/hyprminix).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/paths.sh"
OS=$MINIX_DIR
ARCH=${ARCH:-amd64}
REPO=${REPO:-hyprminix/hyprminix}
REL=$(sed -n 's/^#define OS_RELEASE "\([^"]*\)".*/\1/p' "$OS/minix/include/minix/config.h")
[ -n "$REL" ] || { echo "release-image: no OS_RELEASE" >&2; exit 1; }
NAME=hyprminix-$REL-$ARCH.img
OUT=$HERE/build/$ARCH/release
IMG=$HERE/build/$ARCH/desktop/minix-desktop.img

publish=
[ "${1:-}" = --publish ] && publish=1

pushed() {	# <git dir>: is HEAD on its origin?
	git -C "$1" fetch -q origin &&
	    [ -n "$(git -C "$1" branch -r --contains HEAD 2> /dev/null)" ]
}
pin() {	# <submodule path>: the commit this repository pins
	git -C "$HERE" ls-tree HEAD "$1" | awk '$2 == "commit" { print $3 }'
}
if [ -n "$publish" ]; then
	for d in "$OS" "$PORTS_DIR" "$HERE"; do
		pushed "$d" || { echo "release-image: push $d first ($(git -C "$d" log --oneline -1))" >&2; exit 1; }
		[ -z "$(git -C "$d" status --porcelain --untracked-files=no)" ] ||
		    { echo "release-image: $d has uncommitted changes" >&2; exit 1; }
	done
	for m in minix:"$OS" minix-ports:"$PORTS_DIR"; do
		[ "$(pin "${m%%:*}")" = "$(git -C "${m#*:}" rev-parse HEAD)" ] || {
			echo "release-image: the ${m%%:*} submodule pins $(pin "${m%%:*}"), built from $(git -C "${m#*:}" rev-parse HEAD)" >&2
			exit 1
		}
	done
fi

echo "== $NAME: preparing the desktop image afresh"
rm -f "$IMG"
ARCH=$ARCH "$HERE/run-hyprland.sh" prepare
mkdir -p "$OUT"
echo "== compressing"
xz -T0 -6 -c "$IMG" > "$OUT/$NAME.xz.tmp"
mv "$OUT/$NAME.xz.tmp" "$OUT/$NAME.xz"
(cd "$OUT" && sha256sum "$NAME.xz" > "$NAME.xz.sha256")
ls -l "$OUT/$NAME.xz"
cat "$OUT/$NAME.xz.sha256"

echo "== files for \"mpkg system upgrade\""
rm -f "$OUT"/system-*
"$PORTS_DIR/pkg/mksystem.py" --version "$REL" --out "$OUT" \
    --sets "$OBJROOT/obj.docker.$ARCH/releasedir/$ARCH/binary/sets" \
    --hook "$HERE/branding/brand.sh" --released "$HERE/system/released" --record

[ -n "$publish" ] || exit 0
TAG=v$REL
SHA=$(git -C "$HERE" rev-parse HEAD)
PSHA=$(git -C "$PORTS_DIR" rev-parse --short HEAD)
if ! gh release view "$TAG" -R "$REPO" > /dev/null 2>&1; then
	# (the latest one only when all is there: mpkg looks at that)
	gh release create "$TAG" -R "$REPO" --latest=false --target "$SHA" --title "HyprMinix $REL ($ARCH)" \
	    --notes "HyprMinix $REL: MINIX 3 with a Hyprland desktop, as a QEMU disk image ($ARCH).

Download \`$NAME.xz\`, unpack it with \`xz -d\` and boot it; see the Quick start in the README.

On HyprMinix 4.0.14 or later: \`mpkg upgrade\`, then \`mpkg system upgrade\`, and restart; no new image is needed.

Built from hyprminix $(git -C "$HERE" rev-parse --short HEAD) (minix $(git -C "$OS" rev-parse --short HEAD), minix-ports $PSHA).  More software: \`mpkg install <name>\` (packages: https://github.com/hyprminix/minix-ports/releases/tag/packages-minix-$REL-$ARCH)."
fi
gh release upload "$TAG" -R "$REPO" --clobber "$OUT/$NAME.xz" "$OUT/$NAME.xz.sha256" \
    "$OUT/system-$REL-$ARCH"-*
gh release upload "$TAG" -R "$REPO" --clobber "$OUT/system-$ARCH.sig" "$OUT/system-$ARCH"
gh release edit "$TAG" -R "$REPO" --latest
echo "== published: https://github.com/$REPO/releases/download/$TAG/$NAME.xz"
