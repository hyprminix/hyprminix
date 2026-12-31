#!/bin/sh
# tools.sh - the lock screen, screenshots, clipboard history and
# notifications of the desktop image; run as root in the guest by
# test-desktop-tools.sh, which presses the keys at the HARNESS:INPUT marks.
#   lock    prints TOOLS-LOCK-OK
#   idle    prints TOOLS-IDLE-OK (locks by itself after a minute)
#   tools   prints TOOLS-TOOLS-OK
S=/usr/pkg/bin/start-hyprland
P=/usr/pkg/bin
fails=0
ok() { echo "TOOLS: ok   $1"; }
bad() { echo "TOOLS: FAIL $1"; fails=$((fails+1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
waitfor() {	# <seconds> <condition>
	i=0
	while ! eval "$2" && [ $i -lt $1 ]; do sleep 1; i=$((i+1)); done
	eval "$2"
}
input() { echo; echo "HARNESS:INPUT:$1"; }
desk() {	# <command>: as desk, in the session
	su -l desk -c "export XDG_RUNTIME_DIR=/tmp/xdg-desk WAYLAND_DISPLAY=wayland-1 DBUS_SESSION_BUS_ADDRESS=unix:path=/tmp/xdg-desk/bus PATH=\$PATH:$P; $1" < /dev/null
}
pids() { ps -axo pid,command | awk -v p="$P/$1" '$2 == p { print $1 }'; }
runs() { [ -n "$(pids $1)" ]; }
clients() { $S ctl clients | grep -c "class: $1"; }
# swaylock's log is empty; its picture is there when its surface has the
# keyboard, a moment after it started.
locked() { waitfor 15 'runs swaylock' && sleep 2; }

check "the session runs" "waitfor 60 '$S status > /dev/null' && waitfor 40 'runs waybar'"
check "message bus, notifications, clipboard, idle daemon" \
	"waitfor 20 'runs dbus-daemon && runs fnott && runs wl-paste && runs swayidle'"
sleep 3

case "$1" in
lock)
	CP=/usr/pkg/libexec/checkpw
	usermod -p "$(pwhash geheim)" root
	check "only checkpw is set-user-ID" \
	    '[ "$(find /usr/pkg/bin /usr/pkg/sbin /usr/pkg/libexec -type f -perm -4000)" = $CP ]'
	check "desk has no password: root's is asked for" '[ "$(desk "$CP -w")" = root ]'
	check "root's password is right" 'desk "printf geheim | $CP"'
	check "another one is not" '! desk "printf falsch | $CP"'
	check "none is not" '! desk "$CP < /dev/null"'
	check "nor one with more behind it" '! desk "printf geheimer | $CP" && ! desk "printf \"geheim\\n\" | $CP"'
	check "nor a very long one" '! desk "head -c 5000 /dev/zero | tr \"\\0\" a | $CP"'
	check "nor one with a NUL in it" '! desk "printf \"geheim\\0x\" | $CP"'
	# A guess takes two seconds, also for somebody who kills the program.
	cat > /tmp/guess.sh <<'EOT'
a=$(date +%s)
for w in a b c; do printf $w | /usr/pkg/libexec/checkpw & done
sleep 1
for s in KILL STOP ALRM TERM; do
	kill -$s $(ps -axo pid,command | awk '/libexec.checkp[w]/ { print $1 }') 2> /dev/null && echo SIGNALLED
done
wait
[ $(($(date +%s) - a)) -ge 5 ] && echo SLOW
EOT
	check "guesses are slow, one at a time, not to be stopped" '[ "$(desk "sh /tmp/guess.sh")" = SLOW ]'
	check "they are in the log" 'grep -q "checkpw.*wrong password for the locked screen of desk" /var/log/messages'
	check "the environment does not load code into it" \
	    '[ "$(desk "LD_PRELOAD=/tmp/no.so LD_LIBRARY_PATH=/tmp $CP -w" 2>&1)" = root ]'
	usermod -p "$(pwhash eigenes)" desk
	check "desk's own password, once there is one" \
	    '[ "$(desk "$CP -w")" = desk ] && desk "printf eigenes | $CP" && ! desk "printf geheim | $CP"'
	usermod -p '*************' desk; usermod -p '*************' root
	check "no password at all: not locked" '! desk "hyprminix lock" && ! runs swaylock'
	usermod -p "$(pwhash geheim)" root

	$S ctl dispatch exec $P/foot > /dev/null; sleep 4
	input lock
	check "SUPER+CTRL+L locks" "locked"
	input shotlock; sleep 3
	input wrong
	sleep 4
	check "a wrong password does not unlock" 'runs swaylock'
	input term; input menu; sleep 4
	check "no shortcut works" '[ $(clients kitty) = 0 ] && ! $S ctl layers | grep -q "namespace: launcher"'
	$S ctl dispatch exec $P/foot > /dev/null; sleep 3
	$S ctl dispatch exec "$P/hyprminix menu" > /dev/null; sleep 3
	input cancel; sleep 1	# the lock screen got the space of SUPER+Space
	input right
	check "right password, with a window and a menu opened behind" "waitfor 10 '! runs swaylock'"
	check "the menu has the keyboard back" '$S ctl layers | grep -q "namespace: launcher"'
	input cancel; sleep 1
	input touch
	check "then the window" "waitfor 10 '[ -f /tmp/after ]'"
	check "nothing typed went there" '[ -z "$(ls /tmp/geheim* /tmp/falsch* 2> /dev/null)" ]'

	input lock
	check "locked again" "locked"
	kill -9 $(pids swaylock)
	check "a killed lock program comes back" "waitfor 10 'runs swaylock'"
	kill -9 $(ps -axo pid,command | awk '/hyprminix loc[k]/ { print $1 }') $(pids swaylock)
	sleep 2
	$S ctl dispatch exec $P/foot > /dev/null; sleep 3
	check "none left" '! runs swaylock'
	input shotdead; sleep 3
	input term; input menu; input touch2; sleep 4
	check "still locked: no shortcut, no typing" \
	    '[ $(clients kitty) = 0 ] && ! $S ctl layers | grep -q "namespace: launcher" && [ ! -f /tmp/dead ]'
	$S ctl dispatch exec "$P/hyprminix lock" > /dev/null
	check "a new one takes over" "locked"
	check "and only one" 'desk swaylock 2> /dev/null; [ $? = 2 ]'
	input right
	check "which unlocks" "waitfor 10 '! runs swaylock'"
	input touch3
	check "the window has the keyboard" "waitfor 10 '[ -f /tmp/open ]'" ;;
idle)
	desk "hyprminix set lock 1"
	check "idle daemon started again: one minute" \
	    "waitfor 5 'ps -axo command | grep -q \"^$P/swayidle timeout 60 \"'"
	sleep 40
	input shift; sleep 40
	check "a key starts the minute again" '! runs swaylock'
	check "locks after a minute" "waitfor 30 'runs swaylock'"
	sleep 2; input empty	# root has no password in this image
	check "no password, only Return" "waitfor 10 '! runs swaylock'"
	desk "hyprminix set lock never"; sleep 1
	check "never: no idle daemon" '! runs swayidle'
	check "nonsense is refused" '! desk "hyprminix set lock 0" 2> /dev/null && ! desk "hyprminix set lock x" 2> /dev/null' ;;
tools)
	PIC=/home/desk/Pictures
	last() { ls -t $PIC/*.png 2> /dev/null | head -1; }
	count() { ls $PIC/*.png 2> /dev/null | wc -l; }
	size() { od -An -tu1 -j16 -N8 "$1" | awk '{ print $3 * 256 + $4 "x" $7 * 256 + $8 }'; }
	# The size of the PNG in the clipboard, which is the file.
	same() { desk "wl-paste --type image/png" | cmp -s - "$(last)"; }

	input screen
	check "CTRL+Print: a picture of the screen" "waitfor 10 '[ \$(count) = 1 ]' && sleep 1 && [ \"\$(size \$(last))\" = 1024x768 ]"
	check "it is in the clipboard" "waitfor 5 same"
	$S ctl dispatch exec $P/foot > /dev/null; sleep 4
	W=$($S ctl activewindow | awk '$1 == "size:" { sub(/,/, "x", $2); print $2 }')
	input window
	check "SHIFT+Print: the window ($W)" "waitfor 10 '[ \$(count) = 2 ]' && sleep 1 && [ \"\$(size \$(last))\" = $W ]"
	input region
	check "Print: slurp" "waitfor 10 'runs slurp'"
	sleep 1; input cancel
	check "Escape: none" "waitfor 5 '! runs slurp' && sleep 1 && [ \$(count) = 2 ]"
	input region; waitfor 10 'runs slurp'; sleep 1; input click
	check "a click: the window" "waitfor 10 '[ \$(count) = 3 ]' && sleep 1 && [ \"\$(size \$(last))\" = $W ]"
	input region2; waitfor 10 'runs slurp'; sleep 1; input drag
	check "SUPER+SHIFT+S, drag: 200x100" "waitfor 10 '[ \$(count) = 4 ]' && sleep 1 && size \$(last) | grep -qE '^(199|200|201)x(99|100|101)\$'"
	input shotnote; sleep 3

	H=/tmp/xdg-desk/clipboard
	for w in eins zwei drei zwei; do desk "wl-copy $w"; sleep 1; done
	check "history: each text once" '[ $(ls $H | grep -c "^[0-9]") = 3 ]'
	check "for desk only" '[ "$(ls -ld $H | cut -c1-10)" = drwx------ ]'
	desk "wl-copy '   '"; sleep 1
	check "not blanks" '[ $(ls $H | grep -c "^[0-9]") = 3 ]'
	desk "printf secret | CLIPBOARD_STATE=sensitive hyprminix clipboard store"
	check "not what a password manager marks" '! grep -q secret $H/*'
	input history
	check "SUPER+CTRL+V: the history" "waitfor 10 '$S ctl layers | grep -q \"namespace: launcher\"'"
	sleep 2; input shothist; sleep 3; input eins
	check "a chosen text is in the clipboard" "waitfor 5 '[ \"\$(desk \"wl-paste -n\")\" = eins ]'"
	desk "head -c 2000000 /dev/zero | tr '\\0' a | hyprminix clipboard store"
	check "nor half of a very big text" '[ $(ls $H | grep -c "^[0-9]") = 3 ]'
	i=0; while [ $i -lt 55 ]; do desk "echo t$i | hyprminix clipboard store"; i=$((i+1)); done
	check "50 texts at most" '[ $(ls $H | grep -c "^[0-9]") = 50 ]'
	desk "hyprminix clipboard clear"
	check "forgotten" '[ $(ls $H | grep -c "^[0-9]") = 0 ]'

	notes() { desk "fnottctl list" | grep -c "^[0-9]"; }
	desk "fnottctl dismiss all"; sleep 1
	desk "fyi -u critical Wichtig Bleibt"; desk "fyi Kurz Geht"
	check "two notifications" '[ $(notes) = 2 ]'
	sleep 6
	check "one goes by itself, the critical one stays" '[ $(notes) = 1 ]'
	input dismiss
	check "SUPER+comma dismisses it" "waitfor 5 '[ \$(notes) = 0 ]'"
	F=$(pids fnott)
	desk "hyprminix theme gruvbox"; sleep 3
	check "themed: started again" 'runs fnott && [ "$(pids fnott)" != "$F" ]'
	desk "fyi -u critical Neu Farben"; sleep 1
	input shottheme; sleep 3
	input dismissall
	check "SUPER+SHIFT+comma" "waitfor 5 '[ \$(notes) = 0 ]'"
	desk "hyprminix toggle notifications"
	check "off" 'desk "fnottctl status" | grep -q "^paused"'
	desk "hyprminix toggle notifications"
	check "on again" '! desk "fnottctl status" | grep -q "^paused"'
	desk "fnottctl dismiss all"; sleep 1
	# foot says nothing while its window has the keyboard.
	echo 'sleep 3; printf "\033]777;notify;Fertig;Aus dem Terminal\033\\"; sleep 9' > /tmp/osc.sh
	$S ctl dispatch exec "$P/foot sh /tmp/osc.sh" > /dev/null; sleep 1
	$S ctl dispatch workspace 2 > /dev/null
	check "from a program in a terminal" "waitfor 10 '[ \$(notes) -ge 1 ]'"
	check "the session ends with its bus" "$S stop && waitfor 10 '! runs dbus-daemon'"
	check "and with the clipboard programs" "waitfor 5 '! runs wl-paste && ! runs swayidle && ! runs fnott'"
	$S > /dev/null; sleep 3
	check "no old texts in a new session" '[ -z "$(ls $H 2> /dev/null)" ]' ;;
esac
check "no core files" '[ -z "$(ls /home/desk/core.* 2>/dev/null)" ]'
echo "TOOLS: fails=$fails"
[ $fails = 0 ] && echo "TOOLS-$(echo $1 | tr a-z A-Z)-OK"
