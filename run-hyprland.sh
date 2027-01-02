#!/bin/sh
# run-hyprland.sh - make the HyprMinix desktop image and boot it.
#
#  1. Prepare (automatic when stale): copy the HyprMinix base image
#     (build/amd64/hyprminix-base.img from build-os.sh: MINIX with the
#     distribution's branding, and mpkg) to build/amd64/desktop/
#     minix-desktop.img and install the desktop there from packages:
#     `mpkg install $DESKTOP_PKGS` (default minix-desktop git curl vim)
#     from a repository on the payload disk (their closure out of
#     minix-ports' build/amd64/packages/All, with the signed index), then
#     DHCP on em0 (desktop/install.sh), using the headless harness with
#     --persist.  The minix-desktop package (packages/minix-desktop.sh,
#     files from desktop/) is remade first, with minix-ports' tools, when
#     desktop/ or packages/ is newer.  Redone whenever the base image or
#     the package index is newer than the desktop image.
#  2. Boot it: serial console (root login, no password) in this terminal,
#     screen on VNC 127.0.0.1:5901 (a viewer is started if one is found).
#     Hyprland starts at boot (rc.d/hyprland, as "desk"); SUPER+Return
#     in the VNC window opens kitty, SUPER+Space the menu (the button at
#     the left of the bar, where ALT can replace SUPER).  In the guest:
#     `start-hyprland stop` / `start-hyprland` (again);
#     `start-hyprland disable` (with PERSIST=1) keeps it off at boot.
#     Leave with `poweroff` (or SUPER+Escape), or Ctrl-A x.
#
# Env: ARCH=i386|amd64  IMAGE=<base image>  VNC=<display, default 1>
#      DESKTOP_PKGS=<packages of the desktop image, see 1.>
#      MEM=<MB, default 768 on i386, 1024 on amd64: the web browser>
#      PERSIST=1 (keep guest changes; default snapshot - crashed
#      compositors' core dumps otherwise fill the root fs)
#      NOVIEWER=1 (do not start a VNC viewer)
#      NONET=1 (no NIC; default: e1000 on QEMU user-mode networking, the
#      guest configures it by DHCP at boot - curl and git https work)
#      KARGS=<boot variables> boots with them (e.g. KARGS=no_apic=1),
#      SMP=<n> with n virtual CPUs (default 4 on amd64, at most the host's;
#      1 on i386), BOOTDIR=<dir> with other boot modules
#      (all three as test-desktop.sh; they do not affect step 1)
#      SOUND=<QEMU audiodev driver> (default: the first of pipewire, pa,
#      alsa that this QEMU has; else none), MIC=1 also gives the guest the
#      microphone
# Args: prepare (only step 1, forced).  Gate: test-desktop.sh.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/paths.sh"
REPO=$MINIX_DIR
ARCH=${ARCH:-amd64}
RUNBOOTDIR=${BOOTDIR:-}
case "$ARCH" in
	i386)
		BASE=${IMAGE:-$HERE/build/i386/hyprminix-base.img}
		WORK=$HERE/build/desktop
		BOOTDIR=$OBJROOT/obj.docker.i386/destdir.i386/boot/minix/.temp
		[ -d "$BOOTDIR" ] || BOOTDIR=$OBJROOT/obj.i386/destdir.i386/boot/minix/.temp
		MEM=${MEM:-768}
		QEMU=qemu-system-i386
		;;
	amd64)
		BASE=${IMAGE:-$HERE/build/amd64/hyprminix-base.img}
		WORK=$HERE/build/amd64/desktop
		BOOTDIR=$OBJROOT/obj.docker.amd64/destdir.amd64/boot/minix/.temp
		[ -d "$BOOTDIR" ] || BOOTDIR=$OBJROOT/obj.amd64/destdir.amd64/boot/minix/.temp
		MEM=${MEM:-1024}
		QEMU=qemu-system-x86_64
		;;
	*) echo "run-hyprland: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
IMG=$WORK/minix-desktop.img
RUNBOOTDIR=${RUNBOOTDIR:-$BOOTDIR}
VNC=${VNC:-1}

PKGS=$PORTS_DIR/build/$ARCH/packages/All
# What the desktop image comes with (more: mpkg install, in the guest).
DESKTOP_PKGS=${DESKTOP_PKGS:-minix-desktop git curl vim}

# The minix-desktop package is made from desktop/: remake it when older.
desktop_package() {
	p=$(ls "$PKGS"/minix-desktop-[0-9]*.tgz 2> /dev/null | tail -1)
	[ -n "$p" ] && [ -z "$(find "$HERE/desktop" "$HERE/packages" -newer "$p" \
	    ! -name install.sh | head -1)" ] &&
	    return 0
	echo "== making the minix-desktop package"
	ARCH="$ARCH" "$PORTS_DIR/build-port.sh" minix-desktop > "$WORK/minix-desktop.log" 2>&1 &&
	    "$PORTS_DIR/pkg/mkpkgs.py" minix-desktop > /dev/null &&
	    "$PORTS_DIR/pkg/signrepo.sh" "$PKGS" > /dev/null ||
	    { echo "making minix-desktop failed, see $WORK/minix-desktop.log"; exit 1; }
}

stale() {
	[ ! -f "$IMG" ] && return 0
	[ "$BASE" -nt "$IMG" ] && return 0
	[ "$PKGS/pkg_summary.gz" -nt "$IMG" ]
}

prepare() {
	echo "== preparing $IMG"
	mkdir -p "$WORK"
	rm -rf "$WORK/payload" "$IMG.tmp"
	mkdir -p "$WORK/payload/repo" "$WORK/payload/scripts"
	# The desktop's packages (pkg/mkpkgs.py), installed with mpkg.
	for f in $(python3 "$PORTS_DIR/pkg/closure.py" "$PKGS/pkg_summary.gz" $DESKTOP_PKGS); do
		cp "$PKGS/$f" "$WORK/payload/repo/"
	done
	cp "$PKGS/pkg_summary.gz" "$PKGS/pkg_summary.gz.sig" "$WORK/payload/repo/"
	cp "$HERE/desktop/install.sh" "$WORK/payload/scripts/"
	cp --sparse=always "$BASE" "$IMG.tmp"
	"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" --image "$IMG.tmp" --bootdir "$BOOTDIR" \
		--kargs imageprep=1 \
		--persist --payload "$WORK/payload" --timeout 900 --mem "$MEM" \
		--cmd "sh /mnt/scripts/install.sh $DESKTOP_PKGS" \
		--cmd 'df' \
		--expect 'HARNESS:DONE:0' \
		--log "$WORK/prepare.log" > /dev/null ||
		{ echo "prepare failed, see $WORK/prepare.log"; exit 1; }
	mv "$IMG.tmp" "$IMG"
	rm -rf "$WORK/payload"
	echo "== prepared"
}

mkdir -p "$WORK"
desktop_package
if [ "${1:-}" = prepare ]; then prepare; exit 0; fi
stale && prepare

if [ -z "${NOVIEWER:-}" ]; then
	for v in gvncviewer vncviewer remmina; do
		command -v $v > /dev/null || continue
		case $v in
		remmina) arg=vnc://127.0.0.1:$((5900 + VNC)) ;;
		*) arg=127.0.0.1:$VNC ;;
		esac
		(sleep 2; exec $v $arg > /dev/null 2>&1) &
		break
	done
fi

cat <<EOF
== MINIX on VNC 127.0.0.1:$((5900 + VNC)) (display :$VNC); console below.
   Hyprland starts at boot.  Serial console: root, no password.
   Quit: poweroff, or Ctrl-A x
EOF
snap=,snapshot=on; [ -n "${PERSIST:-}" ] && snap=
mods=$(cd "$RUNBOOTDIR" && ls mod* | sort | tr '\n' ',' | sed 's/,$//')
cd "$RUNBOOTDIR"
net="-netdev user,id=net0 -device e1000,netdev=net0"
[ -n "${NONET:-}" ] && net=
accel=tcg; [ -r /dev/kvm ] && [ -w /dev/kvm ] && accel=kvm
# With the APIC (the default on amd64), MINIX uses the 8253 for calibration
# only; without its lost ticks re-injected, KVM on AMD can leave the APIC to
# the hardware.  Not with no_apic=1: the 8253 is the clock then.
pit=
case "$ARCH $accel ${KARGS:-} " in
*" no_apic=1 "*) ;;
"amd64 kvm "*) pit="-global kvm-pit.lost_tick_policy=discard" ;;
esac
if [ -z "${SOUND:-}" ]; then
	SOUND=none
	for s in alsa pa pipewire; do
		"$QEMU" -audiodev help 2> /dev/null | grep -qx $s && SOUND=$s
	done
fi
card=hda-output; [ -n "${MIC:-}" ] && card=hda-duplex
if [ -z "${SMP:-}" ]; then
	SMP=1
	[ "$ARCH" = amd64 ] && SMP=$(nproc) && [ "$SMP" -gt 4 ] && SMP=4
fi
# QEMU's default CPU lacks what protects the kernel (SMEP, SMAP): use all the
# features there are.
exec "$QEMU" -machine pc -accel $accel -cpu "${CPU:-max}" $pit \
	-m "$MEM" -smp "$SMP" -vga std \
	-display none -vnc 127.0.0.1:$VNC -no-reboot \
	-serial mon:stdio \
	-kernel kernel -initrd "$mods" \
	-append "rootdevname=c0d0p0 console=tty00 rootpw=skip${KARGS:+ $KARGS}" \
	$net \
	-audiodev "$SOUND,id=snd0" -device intel-hda -device $card,audiodev=snd0 \
	-drive "file=$IMG,format=raw,if=ide,index=0,media=disk$snap"
