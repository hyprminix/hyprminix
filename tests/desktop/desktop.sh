#!/bin/sh
# desktop.sh - Phase 9 gate, run as root in the booted desktop image
# (run-hyprland.sh prepare).  Modes:
#   session    Hyprland must already run after boot (rc.d/hyprland), as
#              desk (HARNESS:INPUT:shot2); rc.d stop ends it.  Then
#              start-hyprland (must run Hyprland as the user "desk"), the
#              harness presses SUPER+Return (HARNESS:INPUT:openterm) and
#              types "touch /tmp/deskok" into kitty (HARNESS:INPUT:typecmd),
#              SUPER+ALT+Return (openfoot) and "touch /tmp/footok" into
#              foot (typefoot); checks the files' owner, foot's UTF-8
#              locale, start-hyprland ctl/status/stop, and that a crashing
#              client of the session leaves no core file.  SUPER+Space
#              (menu) opens the menu, typing and Return choose a submenu
#              and a theme (menutheme): Hyprland, the bar, the wallpaper and
#              the files of the programs change.  A click on the bar's power
#              button (power: pointer to the top right corner) opens the
#              system menu, Escape (cancel) closes it and nothing else
#              happens.  SUPER+K (keys) shows the keys.  Settings: screen
#              size, keyboard layout, ALT instead of SUPER (altkey).
#              SUPER+SHIFT+B (openweb) opens the web
#              browser (cog) on the start page; a path typed into its
#              address field (typeweb) opens, Ctrl+L (ctrll) brings the
#              start page back with that address, Ctrl+[ (back) returns,
#              SUPER+W (closeweb) closes it.  Prints DESKTOP-SESSION-OK.
#   disable    start-hyprland disable (the gate boots this image again)
#   disabled   after such a boot: Hyprland must not run.  Prints
#              DESKTOP-DISABLED-OK.
S=/usr/pkg/bin/start-hyprland
fails=0
ok() { echo "DESKTOP: ok   $1"; }
bad() { echo "DESKTOP: FAIL $1"; fails=$((fails+1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
owner() { ps -axo user,command | grep "$1" | grep -v grep | awk '{print $1}' | head -1; }
waitfor() {	# <seconds> <condition>
	i=0
	while ! eval "$2" && [ $i -lt $1 ]; do sleep 1; i=$((i+1)); done
	eval "$2"
}

case "$1" in
disable)
	$S disable && grep '^hyprland=NO' /etc/rc.conf && sync &&
	    echo DESKTOP-DISABLE-OK
	exit ;;
disabled)
	sleep 10	# rc is done before the login prompt; be sure anyway
	check "not started at boot" "! $S status > /dev/null"
	check "no Hyprland process" '[ -z "$(owner /usr/pkg/bin/Hyprland)" ]'
	check "enable again" "$S enable > /dev/null && grep -q '^hyprland=YES' /etc/rc.conf"
	# At poweroff the display driver can stop before Hyprland does.
	# Hyprland has to end then, and not crash (test-desktop.sh looks for
	# PM's message about that).
	check "start" "$S start > /dev/null && waitfor 30 '$S status > /dev/null'"
	sleep 5
	check "display driver stopped" "minix-service down bochs"
	check "Hyprland ends without it" "waitfor 20 '! $S status > /dev/null'"
	echo "DESKTOP: fails=$fails"
	[ $fails = 0 ] && echo DESKTOP-DISABLED-OK
	exit ;;
session) ;;
*)	echo "usage: desktop.sh session|disable|disabled"; exit 1 ;;
esac

check "desktop user in group operator" 'id desk | grep -q "groups=.*0("'
check "desktop user can su to root" '[ "$(su -l desk -c "su root -c \"id -u\"" < /dev/null)" = 0 ]'
check "rc.d script installed, on by default" \
	'[ -x /etc/rc.d/hyprland ] && grep -q "^hyprland=YES" /etc/rc.conf'
check "Hyprland started at boot" "waitfor 60 '$S status > /dev/null'"
check "it runs as desk" '[ "$(owner /usr/pkg/bin/Hyprland)" = desk ]'
check "wayland socket" "waitfor 30 'ls /tmp/xdg-desk/wayland-1 > /dev/null 2>&1'"
sleep 5
check "monitor Virtual-1" "$S ctl monitors | grep -q Virtual-1"
check "first steps in a window" "waitfor 20 '$S ctl clients | grep -q \"title: Welcome\"'"
$S ctl dispatch closewindow hyprminix > /dev/null; sleep 2
echo; echo HARNESS:INPUT:shot2; sleep 4
check "rc.d stop" "/etc/rc.d/hyprland stop && ! $S status > /dev/null"
check "network up at boot (DHCP on em0)" \
	"waitfor 30 'ifconfig em0 2>/dev/null | grep -q \"inet 10\\.0\\.2\\.\"'"
check "git and curl for the desktop user" \
	'su -l desk -c "git --version && curl --version" > /dev/null'
$S; check "start-hyprland" "[ $? = 0 ]"
check "status" "$S status"
check "Hyprland runs as desk" '[ "$(owner /usr/pkg/bin/Hyprland)" = desk ]'
check "second start refused" "! $S > /dev/null"
sleep 5
check "ctl monitors" "$S ctl monitors | grep -q Virtual-1"
check "pointer acceleration off (1:1 with QEMU's pointer)" \
    "$S ctl getoption input:accel_profile | grep -q flat"
# The defaults, the settings and the user's file, which comes last.
for o in decoration:rounding=0 decoration:drop_shadow=0 decoration:blur=0 \
    animations:enabled=1 general:gaps_out=10; do
	check "option ${o%=*} = ${o#*=}" \
	    "$S ctl getoption ${o%=*} | grep -q 'int: ${o#*=}\$'"
done

echo; echo HARNESS:INPUT:openterm
check "SUPER+Return opens kitty" "waitfor 90 '$S ctl clients | grep -q \"class: kitty\"'"
check "kitty runs as desk" '[ "$(owner /usr/pkg/bin/kitty)" = desk ]'
sleep 10	# kitty's first frame and shell prompt
echo; echo HARNESS:INPUT:typecmd
check "typed command ran in kitty" "waitfor 30 '[ -f /tmp/deskok ]'"
check "as desk" '[ "$(ls -l /tmp/deskok | awk "{print \$3}")" = desk ]'
echo; echo HARNESS:INPUT:openfoot
check "SUPER+ALT+Return opens foot" "waitfor 60 '$S ctl clients | grep -q \"class: foot\"'"
check "foot runs as desk" '[ "$(owner /usr/pkg/bin/foot)" = desk ]'
sleep 5	# shell prompt
echo; echo HARNESS:INPUT:typefoot
check "typed command ran in foot" "waitfor 30 '[ -f /tmp/footok ]'"
check "foot found a UTF-8 locale" '! grep -q "not a UTF-8 locale" /tmp/foot-desk.log'
sleep 2
echo; echo HARNESS:INPUT:shot; sleep 4

# The menu (fuzzel, a layer surface called "launcher").
HM="su -l desk -c"
CUR=/home/desk/.config/hyprminix/current
menu() { $S ctl layers | grep -q "namespace: launcher"; }
bgpid() { ps -axo pid,command | awk '$2 == "/usr/pkg/bin/swaybg" { print $1 }'; }
check "theme at first: hyprminix" '[ "$($HM "hyprminix theme" < /dev/null)" = hyprminix ]'
BG=$(bgpid)
echo; echo HARNESS:INPUT:menu
check "SUPER+Space opens the menu" "waitfor 15 menu"
sleep 2
echo; echo HARNESS:INPUT:menutheme
check "theme chosen in the menu" "waitfor 20 'grep -q \"^theme tokyo-night\" /home/desk/.config/hyprminix/settings'"
check "the menu is gone" "waitfor 10 '! menu'"
check "a new wallpaper" "waitfor 10 '[ -n \"\$(bgpid)\" ] && [ \"\$(bgpid)\" != \"$BG\" ]'"
check "files for kitty, foot, fuzzel, the bar and vim" \
	'[ $(grep -li "1a1b26" $CUR/kitty.conf $CUR/foot.ini $CUR/fuzzel.ini $CUR/waybar.css $CUR/colors.vim | wc -l) = 5 ]'
check "the bar loaded it" "waitfor 10 '[ \$(grep -c \"Bar configured\" /tmp/waybar.log) -ge 2 ]'"
sleep 3
echo; echo HARNESS:INPUT:shottheme; sleep 4
echo; echo HARNESS:INPUT:power
check "power button opens the system menu" "waitfor 15 menu"
sleep 2
echo; echo HARNESS:INPUT:shotpower; sleep 4
echo; echo HARNESS:INPUT:cancel
check "Escape closes it" "waitfor 15 '! menu'"
check "the session goes on" "$S status > /dev/null"
echo; echo HARNESS:INPUT:keys
check "SUPER+K shows the keys" "waitfor 15 menu"
echo; echo HARNESS:INPUT:cancel
check "Escape closes them" "waitfor 15 '! menu'"
check "no fuzzel crashed" '! ls /home/desk/core.* > /dev/null 2>&1'

# Settings, as the menu makes them.
$HM "hyprminix set resolution 1280x800" < /dev/null
check "screen size 1280x800" "waitfor 10 '$S ctl monitors | grep -q 1280x800@'"
$HM "hyprminix set resolution auto" < /dev/null
check "and back" "waitfor 10 '$S ctl monitors | grep -q 1024x768@'"
$HM "hyprminix set keyboard de" < /dev/null
check "keyboard layout" "$S ctl getoption input:kb_layout | grep -q 'str: \"de\"'"
check "a wrong layout is refused" '! $HM "hyprminix set keyboard nosuch" < /dev/null 2> /dev/null'
$HM "hyprminix set keyboard us" < /dev/null
$HM "hyprminix set mod alt" < /dev/null
sleep 2
echo; echo HARNESS:INPUT:altkey
check "ALT instead of SUPER (ALT+3: workspace 3)" "waitfor 10 '$S ctl monitors | grep -q \"active workspace: 3 \"'"
$HM "hyprminix set mod super" < /dev/null
$S ctl dispatch workspace 1 > /dev/null
$HM "hyprminix theme hyprminix" < /dev/null
check "no errors in the configuration" '! grep -a "Config error" /tmp/hyprland-desk.out'

# The web browser (cog): its log tells which pages loaded.
W=/tmp/web-desk.log
loads() { grep -c "<$1> Loaded successfully" $W 2>/dev/null; }
START=file:///usr/pkg/share/minix-desktop/start.html
echo; echo HARNESS:INPUT:openweb
check "SUPER+SHIFT+B opens the web browser" "waitfor 90 '$S ctl clients | grep -q \"class: .*[Cc]og\"'"
check "cog runs as desk" '[ "$(owner /usr/pkg/bin/cog)" = desk ]'
check "start page loaded" "waitfor 90 '[ \"\$(loads $START)\" -ge 1 ]'"
sleep 5
echo; echo HARNESS:INPUT:typeweb
check "typed path opened (file:///etc/motd)" "waitfor 60 '[ \"\$(loads file:///etc/motd)\" -ge 1 ]'"
sleep 3
echo; echo HARNESS:INPUT:ctrll
check "Ctrl+L: start page with the address" \
    "waitfor 60 '[ \"\$(loads $START?u=file%3A%2F%2F%2Fetc%2Fmotd)\" -ge 1 ]'"
sleep 3
echo; echo HARNESS:INPUT:shotweb; sleep 4
echo; echo HARNESS:INPUT:back
check "Ctrl+[: back to file:///etc/motd" "waitfor 60 '[ \"\$(loads file:///etc/motd)\" -ge 2 ]'"
sleep 2
echo; echo HARNESS:INPUT:closeweb
check "SUPER+W closes it" "waitfor 30 '[ -z \"\$(owner /usr/pkg/bin/cog)\" ]'"

# A client that dies of SIGSEGV inside the session (ulimit -c 0 is
# inherited from start-hyprland): no core file anywhere it could land.
F=$(ps ax | grep '[/]usr/pkg/bin/foot' | awk '{print $1}' | head -1)
[ -n "$F" ] && kill -SEGV $F
sleep 3
check "crashed client left no core file" \
	'[ -z "$(ls /home/desk/core.* /tmp/core.* /core.* 2>/dev/null)" ]'
check "Hyprland survived it" "$S status > /dev/null"
check "stop" "$S stop && ! $S status > /dev/null"
check "no core files after stop" '[ -z "$(ls /home/desk/core.* 2>/dev/null)" ]'
echo "== kitty log"; grep -v '^$' /tmp/kitty-desk.log | head -20
echo "== foot log"; grep -v '^$' /tmp/foot-desk.log | head -20
echo "== web log"; grep -v '^$' $W | cut -c1-160 | head -20
echo "== Hyprland log (errors)"; grep -aE 'ERR|CRIT' /tmp/hyprland-desk.out | head -20
echo "DESKTOP: fails=$fails"
[ $fails = 0 ] && echo DESKTOP-SESSION-OK
