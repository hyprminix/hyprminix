#!/bin/sh
# power-menu - the Power button of the bar (package minix-desktop:
# /usr/pkg/bin/power-menu).  Opens a small floating terminal (foot,
# app-id power-menu; the session's window rules float and center it) that
# asks what to do: power off, restart, end the session, or cancel.  The
# question doubles as a confirmation, so a stray click does nothing.
#
# Power off and restart use shutdown(8), which members of group operator,
# like the desktop user, may run without a password.
# Ending the session leaves Hyprland (the text console comes back).
if [ "${1:-}" != --in-window ]; then
	unset LD_LIBRARY_PATH	# would beat the ports' RPATH
	exec /usr/pkg/bin/foot --app-id=power-menu --window-size-chars=46x10 \
	    /usr/pkg/bin/power-menu --in-window > /dev/null 2>&1
fi

key() {	# one key press, no Return needed
	old=$(stty -g)
	stty -icanon -echo min 1 time 0
	k=$(dd bs=1 count=1 2> /dev/null)
	stty "$old"
	printf '%s' "$k"
}
down() {	# <shutdown option>
	/sbin/shutdown "$1" now > /dev/null 2>&1 && sleep 30 && exit 0
	echo
	echo "  Not allowed (not in group operator?)."
	sleep 4
	exit 1
}

clear
printf '\033[?25l'	# no cursor: nothing is typed here
cat <<'EOF'

   HyprMinix

     p   Power off
     r   Restart
     e   End the session (text console)

     any other key   Cancel
EOF
case "$(key)" in
p|P)	echo; echo "   Powering off ..."; down -p ;;
r|R)	echo; echo "   Restarting ..."; down -r ;;
e|E)	exec /usr/pkg/bin/hyprctl dispatch exit > /dev/null ;;
esac
exit 0
