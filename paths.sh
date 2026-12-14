# paths.sh - sourced by this repository's scripts (HERE set): where the OS
# tree, the ports and their build output are.  hyprminix pins them as
# submodules (minix/, minix-ports/: git clone --recursive); checkouts side
# by side (../minix, ../minix-ports) work as well.  Sets MINIX_DIR,
# PORTS_DIR and OBJROOT (the directory holding obj.docker.<arch>; minix's
# docker/dev.sh mounts it).  Either way the two trees are siblings, as the
# minix-ports scripts expect (../minix).
for MINIX_DIR in "$HERE/minix" "$HERE/../minix"; do
	[ -f "$MINIX_DIR/build.sh" ] && break
done
for PORTS_DIR in "$HERE/minix-ports" "$HERE/../minix-ports"; do
	[ -f "$PORTS_DIR/build-port.sh" ] && break
done
if [ ! -f "$MINIX_DIR/build.sh" ] || [ ! -f "$PORTS_DIR/build-port.sh" ]; then
	echo "hyprminix: no minix/ and minix-ports/ (git submodule update --init)" >&2
	exit 1
fi
MINIX_DIR=$(cd "$MINIX_DIR" && pwd)
PORTS_DIR=$(cd "$PORTS_DIR" && pwd)
OBJROOT=$(cd "$MINIX_DIR/.." && pwd)
