#!/bin/sh
# start-hyprland - the HyprMinix Hyprland session (package minix-desktop:
# /usr/pkg/bin/start-hyprland).
#
#   start-hyprland            start Hyprland on /dev/drm0 in the background
#   start-hyprland stop       stop it
#   start-hyprland status     is it running?
#   start-hyprland ctl ARGS   hyprctl ARGS for the running instance
#   start-hyprland enable | disable    (root) start at boot: hyprland=YES/NO
#                             in /etc/rc.conf, see /etc/rc.d/hyprland
#
# Root hands over to the desktop user ($HYPRLAND_USER, default "desk", made
# by the minix-desktop package; member of group operator for /dev/drm0 and
# /dev/input/event*) when that user exists; HYPRLAND_USER=root keeps root.
# Logs: /tmp/hyprland-<user>.out, /tmp/dbus-<user>.log, /tmp/swaybg.log,
# /tmp/waybar.log ...
# Config: ~/.config/hypr/hyprland.conf, written at the first start; it loads
# the defaults and keys in /usr/pkg/share/minix-desktop/hypr and what
# hyprminix makes in ~/.config/hyprminix (settings, theme).
#
# Main keys (SUPER+K shows them all): SUPER+Space menu, SUPER+Return
# terminal, SUPER+SHIFT+B web browser, SUPER+W close window, SUPER+Escape
# power off, restart, log out.
SELF=/usr/pkg/bin/start-hyprland
DUSER=${HYPRLAND_USER:-desk}

case "${1:-start}" in
enable|disable)
	[ "$(id -u)" = 0 ] || { echo "start-hyprland $1: must be root"; exit 1; }
	v=NO; [ "$1" = enable ] && v=YES
	grep -v '^hyprland=' /etc/rc.conf > /etc/rc.conf.new
	echo "hyprland=$v" >> /etc/rc.conf.new
	mv /etc/rc.conf.new /etc/rc.conf
	echo "hyprland=$v in /etc/rc.conf"
	exit 0 ;;
start|stop|status|ctl) ;;
*)	sed -n '2,/^SELF=/p' $0 | sed '$d'; exit 1 ;;
esac

if [ "$(id -u)" = 0 ] && [ "$DUSER" != root ] && id "$DUSER" > /dev/null 2>&1
then
	cmd=$SELF
	for a in "$@"; do cmd="$cmd '$a'"; done
	exec su -l "$DUSER" -c "$cmd"
fi

unset LD_LIBRARY_PATH	# would beat the ports' RPATH (base libgcc_s stub)
ulimit -c 0		# no core files of a crashed compositor
ME=$(id -un)
export XDG_RUNTIME_DIR=/tmp/xdg-$ME HOME=${HOME:-/root}
# The desktop's shell, for programs that start one.
[ "${SHELL:-/bin/sh}" != /bin/sh ] || [ ! -x /usr/pkg/bin/bash ] || export SHELL=/usr/pkg/bin/bash
# lazygit and others start $EDITOR; MINIX's profiles say vi.
[ "${EDITOR:-vi}" != vi ] || [ ! -x /usr/pkg/bin/nvim ] || export EDITOR=nvim
export LANG=en_US.UTF-8	# foot and friends need a UTF-8 LC_CTYPE
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_DRM_NO_ATOMIC=1 \
	WLR_DRM_NO_MODIFIERS=1 WLR_DRM_DEVICES=/dev/drm0
# Our desktop entries (web browsers) come first; they also hide a few.
export XDG_DATA_DIRS=/usr/pkg/share/minix-desktop:/usr/pkg/share:/usr/share
LOG=/tmp/hyprland-$ME.out
CONF=$HOME/.config/hypr/hyprland.conf

running() { ps ax | grep '[/]usr/pkg/bin/Hyprland' | awk '{print $1}'; }

case "${1:-start}" in
stop)
	for p in $(running); do kill $p 2>/dev/null; done
	n=0
	while [ -n "$(running)" ] && [ $n -lt 15 ]; do sleep 1; n=$((n+1)); done
	[ -z "$(running)" ] || { echo "Hyprland still running"; exit 1; }
	exit 0 ;;
status)
	p=$(running)
	[ -n "$p" ] && { echo "Hyprland running (pid $p)"; exit 0; }
	echo "Hyprland not running"; exit 1 ;;
ctl)
	shift
	sig=$(ls -t /tmp/hypr 2>/dev/null | head -1)
	[ -n "$sig" ] || { echo "no Hyprland instance"; exit 1; }
	HYPRLAND_INSTANCE_SIGNATURE=$sig exec /usr/pkg/bin/hyprctl "$@" ;;
esac

[ -n "$(running)" ] && { echo "Hyprland already running (pid $(running))"; exit 1; }
for d in /dev/drm0 /dev/input/event0 /dev/input/event1; do
	[ -r $d ] && [ -w $d ] ||
	    { echo "$ME cannot open $d (not in group operator?)"; exit 1; }
done

rm -rf $XDG_RUNTIME_DIR; mkdir -m 700 $XDG_RUNTIME_DIR || exit 1

# The theme's files and the settings (hyprland.conf loads them).
/usr/pkg/bin/hyprminix prepare || exit 1
write_conf() {
	mkdir -p "$(dirname "$1")"
	cat > "$1" <<'CFG'
# Your Hyprland configuration.  Upgrades never change this file.

# What you chose in the menu (Super+Space, or `hyprminix set`).
source = ~/.config/hyprminix/settings.conf
# HyprMinix's defaults and keys.
source = /usr/pkg/share/minix-desktop/hypr/default.conf
# The theme's colors.
source = ~/.config/hyprminix/current/hypr.conf

# Your own settings: they win over those above.  A line "#: text" before a
# bind describes it in the list of keys (Super+K).  Comments only at the
# start of a line.  Examples:
#
#: Files in Neovim
#bind = $mod SHIFT, F, exec, foot nvim .
#
#decoration {
#    rounding = 8
#}
CFG
}
if [ ! -f "$CONF" ]; then
	write_conf "$CONF"
	echo "wrote $CONF"
elif ! grep -q 'minix-desktop/hypr/default[.]conf' "$CONF"; then
	# From before minix-desktop 2.0, when this file held everything.  As it
	# was written then: replace it.  Changed: it stays in use, without the
	# menu's keys and the themes, and the new one goes beside it.
	case "$(cksum < "$CONF" | awk '{ print $1, $2 }')" in
	"2202131130 3252")
		mv "$CONF" "$CONF.old"; write_conf "$CONF"
		echo "replaced $CONF (the old one: $CONF.old)" ;;
	*)	write_conf "$CONF.new"
		echo "$CONF is your own and stays as it is; for the menu, themes"
		echo "and new keys, move your changes to the end of $CONF.new" ;;
	esac
fi

flags=; [ "$(id -u)" = 0 ] && flags=--i-am-really-stupid
cd $HOME
# The session's message bus, for notifications; it ends with the session.
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
/usr/pkg/bin/dbus-daemon --session --nofork --nopidfile --nosyslog \
    --address=$DBUS_SESSION_BUS_ADDRESS > /tmp/dbus-$ME.log 2>&1 < /dev/null &
B=$!
(/usr/pkg/bin/Hyprland $flags -c $CONF; kill $B) > $LOG 2>&1 < /dev/null &
H=$!
i=0
while ! ls $XDG_RUNTIME_DIR 2>/dev/null | grep -q '^wayland-[0-9]*$' &&
    [ $i -lt 60 ] && kill -0 $H 2>/dev/null; do
	sleep 1; i=$((i+1))
done
if kill -0 $H 2>/dev/null; then
	echo "Hyprland running as $ME (log $LOG). SUPER+Space opens the menu."
	echo "hyprctl: start-hyprland ctl clients"
else
	echo "Hyprland exited; last log lines:"; tail -30 $LOG; exit 1
fi
