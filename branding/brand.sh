#!/bin/sh
# brand.sh - HyprMinix's changes to the MINIX hd image: the name where
# users see it.  minix's x86_hdimage.sh runs it as DISTRO_HOOK (see
# build-os.sh) in the image's root directory, RELEASE_VERSION set; the
# image's file lists follow what it changes.  The kernel and the boot
# loader keep saying MINIX, as a Linux distribution's kernel says Linux.
set -eu
cd "${1:-.}"
REL=${RELEASE_VERSION:?}
MAJOR=${REL%%.*}

# The name, for programs and for update_bootcfg's boot menu entries.
cat > etc/os-release <<OS
NAME="HyprMinix"
PRETTY_NAME="HyprMinix $REL"
ID=hyprminix
ID_LIKE=minix
VERSION_ID=$REL
HOME_URL="https://github.com/hyprminix/hyprminix"
OS

# Boot menu: a banner line (it replaces the boot loader's own) and the
# entries' names, in the menu and in the default update_bootcfg uses.
for f in boot.cfg etc/boot.cfg.default; do
	[ -f "$f" ] || continue
	{
		echo "banner=--- Welcome to HyprMinix $MAJOR. This is the boot monitor. ---"
		sed '/^banner=/d; /^menu=/s/MINIX \([0-9]\)/HyprMinix \1/' "$f"
	} > "$f.new"
	mv "$f.new" "$f"
done

# Login banner (getty): HyprMinix/<machine> (<host>) (<tty>).
sed 's|im=\\r\\n%s/%m (|im=\\r\\nHyprMinix/%m (|' etc/gettytab > etc/gettytab.new
grep -q 'HyprMinix/%m' etc/gettytab.new || { echo "brand.sh: gettytab banner not found" >&2; exit 1; }
mv etc/gettytab.new etc/gettytab

# Ask for a root password at the first boot (etc/rc.d/minixrootpw).
[ -f etc/rc.d/minixrootpw ] || { echo "brand.sh: no etc/rc.d/minixrootpw" >&2; exit 1; }
echo 'minixrootpw=YES' >> etc/rc.conf

# Message of the day.
{
	echo "Welcome to HyprMinix $MAJOR, based on MINIX 3."
	echo
	cat etc/motd
} > etc/motd.new
mv etc/motd.new etc/motd
