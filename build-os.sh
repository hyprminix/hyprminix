#!/bin/sh
# build-os.sh - the HyprMinix base image: MINIX (minix/) built for amd64,
# with mpkg preinstalled and the distribution's branding (branding/
# brand.sh as the image's DISTRO_HOOK), in build/<arch>/hyprminix-base.img.
# run-hyprland.sh installs the desktop on top of it.
#
#   ./build-os.sh          build the OS (build.sh: tools, then a release)
#                          and make the image
#   ./build-os.sh image    only make the image from the existing build
#
# Runs minix's build in its container (docker/dev.sh).  mpkg's package
# comes from minix-ports (build/<arch>/packages/All); without it the image
# has no mpkg.  Env: ARCH (default amd64), JOBS (default: all CPUs).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/paths.sh"
ARCH=${ARCH:-amd64}
JOBS=${JOBS:-$(nproc)}
OUT=$HERE/build/$ARCH
mkdir -p "$OUT"
only=0; [ "${1:-}" = image ] && only=1
cd "$MINIX_DIR"
set -- ARCH=$ARCH OBJ=../obj.docker.$ARCH JOBS=$JOBS CREATE_IMAGE_ONLY=$only \
    DISTRO_HOOK="$HERE/branding/brand.sh" IMG="$OUT/hyprminix-base.img" \
    USR_SIZE=${USR_SIZE:-$((2560 * 1048576))}	# the desktop fills 1.5 GB of it
# A tooldir already built: use it (build.sh -T).  Its name has the host's
# uname -r, so build.sh would otherwise build all tools again after a
# host kernel update.
T=$(ls -td "$OBJROOT/obj.docker.$ARCH"/tooldir.*/bin/nbmake-$ARCH 2> /dev/null | head -1)
if [ -n "$T" ]; then
	T=${T%/bin/*}
	set -- "$@" CROSS_TOOLS="$T/bin" BUILDVARS="-T $T ${BUILDVARS:-}"
fi
docker/dev.sh env "$@" ./releasetools/x86_hdimage.sh
ls -l "$OUT/hyprminix-base.img"
