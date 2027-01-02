#!/bin/sh
# tools.sh - the lock screen, screenshots, clipboard history and
# notifications of the desktop image; run as root in the guest by
# test-desktop-tools.sh, which presses the keys at the HARNESS:INPUT marks.
#   lock    prints TOOLS-LOCK-OK
#   idle    prints TOOLS-IDLE-OK (locks by itself after a minute)
#   tools   prints TOOLS-TOOLS-OK
#   term    prints TOOLS-TERM-OK (first steps, shell, btop, Neovim)
#   files   prints TOOLS-FILES-OK (file manager, pictures, emoji, color,
#           screensaver)
#   soft    prints TOOLS-SOFT-OK (software menu with the repository on the
#           test disk, updates in the bar, web apps)
#   sound   prints TOOLS-SOUND-OK (volume and mute keys, the bar, outputs)
#   media   prints TOOLS-MEDIA-OK (the player: a file from the file manager,
#           media keys; films in the browser; test-desktop-tools.sh looks at pictures and sound)
#   pdf     prints TOOLS-PDF-OK (the PDF viewer; an emoji in a web page)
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
welcome() { ps -axo command | grep -q "^$P/foot .*--title=Welcome"; }
check "the first steps at the first start" 'waitfor 20 welcome'
sleep 3
if [ $1 != term ]; then
	$S ctl dispatch closewindow hyprminix > /dev/null
	check "their window closes" "waitfor 10 '! welcome'"
fi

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
	check "idle daemon: screensaver and lock screen" \
	    "waitfor 5 'ps -axwwo command | grep -q \"^$P/swayidle timeout 120 .*screensaver idle timeout 60 \"'"
	desk "hyprminix set screensaver never"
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
	check "with its text" '[ $(wc -c < "$(last)") -gt 1000 ]'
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

	check "no sound card: it says so" 'desk "hyprminix volume" 2>&1 | grep -q "no sound card"'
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
	check "no first steps at the second start" '! welcome'
	check "no old texts in a new session" '[ -z "$(ls $H 2> /dev/null)" ]' ;;
term)
	C=/usr/pkg/libexec/checkpw
	usermod -p "$(pwhash geheim)" root
	input shotwelcome; sleep 3
	input three; sleep 3; input right; sleep 3; input own; sleep 3; input own
	check "first steps, 3: desk's own password" \
	    "waitfor 15 '[ \"\$(desk \"$C -w\")\" = desk ]' && desk 'printf Eigenes1 | $C'"
	sleep 1; input empty; sleep 2; input empty
	check "Return closes them" "waitfor 10 '! welcome'"

	echo 'echo $SHELL $EDITOR $BAT_THEME > /tmp/shell' > /tmp/a
	echo 'pwd > /tmp/z' > /tmp/b; echo 'cd /usr/pkg/share/fzf' > /tmp/c
	sleep 2; input foot	# the Return key has to be up again
	check "a terminal runs bash" "waitfor 20 '[ \$(clients foot) = 1 ] && [ -n \"\$(pids bash)\" ]'"
	sleep 4; input shell
	check "with the desktop's set-up" "waitfor 20 '[ -f /tmp/shell ]' && grep -q '^/usr/pkg/bin/bash nvim ansi\$' /tmp/shell"
	sleep 1; input ctrlr; sleep 3; input findshell; sleep 3
	rm -f /tmp/shell; input empty
	check "Ctrl+R finds a command again" "waitfor 20 '[ -f /tmp/shell ]'"
	sleep 1; input zoxide
	check "cd with a part of the name" "waitfor 30 'grep -q ^/usr/pkg/share/fzf\$ /tmp/z 2> /dev/null'"
	sleep 1; input ctrlt; sleep 3; input findkeys; sleep 3; input toz
	check "Ctrl+T finds a file" "waitfor 20 'grep -q key-bindings.bash /tmp/z'"
	sleep 1; input lt; sleep 5; input shotshell; sleep 3
	check "no complaint in the shell" 'desk "bash -ic true" 2>&1 | grep -v "job control\|process group" | grep -c . | grep -q "^0$"'
	$S ctl dispatch closewindow foot > /dev/null; sleep 1

	desk "git init -q /home/desk/r && cd r && git config user.email a@b && git config user.name n && cp /usr/pkg/share/minix-desktop/nvim/init.lua x.lua && git add . && git commit -qm x && echo y >> x.lua"
	check "prompt: branch and state" 'desk "cd r && STARSHIP_CONFIG=/usr/pkg/share/minix-desktop/shell/starship.toml starship prompt" | grep -q "master.*●"'
	check "eza, bat, rg, fd, fzf" 'desk "cd r && eza --long --git . | grep -q x.lua && bat --color=always x.lua | grep -q mapleader && rg -q mapleader . && fd | fzf -f xlua | grep -q x.lua"'
	check "Neovim starts without a complaint" '[ -z "$(desk "cd r && nvim --headless x.lua +\"sleep 4\" +\"mess\" +qa" 2>&1)" ]'
	check "its plugins, the theme and the git state are there" \
	    'desk "cd r && nvim --headless x.lua +\"sleep 4\" +\"lua print(MiniPick ~= nil, vim.g.colors_name, vim.b.minidiff_summary.add, vim.b.minigit_summary.head_name)\" +qa" 2>&1 | grep -q "true hyprminix 1 master"'
	input editor
	check "SUPER+SHIFT+N opens it" "waitfor 15 'ps -axo command | grep -q \"^$P/nvim\"'"
	sleep 4; input shotnvim; sleep 3; input ctrlz; sleep 3
	check "Ctrl+Z does not end it" 'ps -axo command | grep -q "^$P/nvim"'
	input newfile; sleep 2; input write
	check "a new file is written" "waitfor 10 'grep -q hallo /tmp/nv 2> /dev/null'"
	input quit
	check "and it ends" "waitfor 10 '! ps -axo command | grep -q \"^$P/nvim\"'"

	input activity
	check "SUPER+SHIFT+T opens btop" "waitfor 15 'runs btop'"
	sleep 6; desk "hyprminix theme gruvbox"; input ctrlz; sleep 4
	check "it survives a new theme and Ctrl+Z" 'runs btop'
	input shotbtop; sleep 3; input q
	check "q ends it" "waitfor 10 '! runs btop'"
	echo 'echo $EDITOR > /tmp/editor' > /tmp/e.sh
	$S ctl dispatch exec "sh /tmp/e.sh" > /dev/null
	check "Neovim is the editor of the session" "waitfor 10 'grep -q ^nvim\$ /tmp/editor 2> /dev/null'"
	input git
	check "SUPER+SHIFT+G opens lazygit" "waitfor 15 'runs lazygit'"
	sleep 3; input ctrlz; sleep 3
	check "Ctrl+Z does not end it either" 'runs lazygit'
	kill $(pids lazygit)

	N=/home/desk/.config/nvim
	rm $N/init.lua; desk "echo source /home/desk/.config/hyprminix/current/colors.vim > $N/init.vim; hyprminix prepare"
	check "upgrade: the old init.vim is replaced" '[ ! -e $N/init.vim ] && grep -q minix-desktop/nvim $N/init.lua'
	rm $N/init.lua; desk "echo set number > $N/init.vim; hyprminix prepare"
	check "your own stays" '[ ! -e $N/init.lua ] && grep -q "set number" $N/init.vim' ;;
files)
	D=/usr/pkg/share/minix-desktop
	desk "mkdir -p Pictures proj/sub && cp $D/themes/nord/1.png Pictures/a.png && cp $D/themes/gruvbox/1.png Pictures/b.png && echo hallo > proj/eins.txt && echo zwei > proj/zwei.txt"
	input files
	check "SUPER+SHIFT+F: the file manager" "waitfor 20 'runs yazi'"
	sleep 3; input proj; sleep 3; input shotfiles; sleep 3
	input copyfile
	check "copies a file" "waitfor 15 'cmp -s /home/desk/proj/eins.txt /home/desk/proj/sub/eins.txt'"
	desk "touch proj/sub/neu"; sleep 3; input shotnew; sleep 3
	input trash
	check "puts it into the trash" "waitfor 15 '[ ! -e /home/desk/proj/sub/eins.txt ]' && [ -f /home/desk/.local/share/Trash/files/eins.txt ]"
	input q
	check "q ends it" "waitfor 10 '! runs yazi'"
	$S ctl dispatch exec "$P/hyprminix open files /home/desk/Pictures/a.png" > /dev/null
	check "on a picture" "waitfor 15 'runs yazi'"
	sleep 6; input shotprev; sleep 3; input empty
	check "Return opens it in the image viewer" "waitfor 15 '[ \$(clients swayimg) = 1 ]'"
	sleep 3; input shotview; sleep 3; input empty; sleep 3; input shotgallery; sleep 3; input q
	check "q ends that" "waitfor 10 '! runs swayimg'"
	input q; waitfor 10 '! runs yazi'
	# The settings that releases up to 4.0.15 wrote did not know the player.
	Y=/home/desk/.config/yazi/yazi.toml; cp $Y /tmp/new.toml
	grep -v "audio,video" /tmp/new.toml > $Y; desk "hyprminix prepare"
	check "its settings of an older release are replaced" 'cmp $Y /tmp/new.toml'
	(grep -v "audio,video" /tmp/new.toml; echo "# mine") > $Y; cp $Y /tmp/mine.toml; desk "hyprminix prepare"
	check "but not those that the user changed" 'cmp $Y /tmp/mine.toml'; cp /tmp/new.toml $Y
	check "no program for a file: says so" '! desk "head -c 999 /dev/urandom > x.bin; hyprminix open file x.bin"'
	desk "fnottctl dismiss all"

	input emoji
	check "SUPER+CTRL+E: emoji" "waitfor 15 '$S ctl layers | grep -q \"namespace: launcher\"'"
	sleep 2; input rocket; sleep 2; input shotemoji; sleep 3; input empty
	check "the rocket is in the clipboard" "waitfor 10 '[ \"\$(desk \"wl-paste -n\")\" = 🚀 ]'"
	$S ctl dispatch exec $P/foot > /dev/null; sleep 4	# one color around the point
	C=$(desk 'grim -g "500,400 1x1" -t ppm - | tail -c 3 | od -An -tx1' | tr -d ' ')
	check "which is not black" '[ "$C" != 000000 ]'
	input color; waitfor 10 'runs slurp'; sleep 1; input click
	check "SUPER+Print: the color of a point, #$C" "waitfor 10 '[ \"\$(desk \"wl-paste -n\")\" = \"#$C\" ]'"
	$S ctl dispatch closewindow foot > /dev/null

	saver() { ps -axo command | grep -q '^/usr/pkg/libexec/hyprminix-saver'; }
	$S ctl dispatch exec "$P/hyprminix screensaver" > /dev/null
	check "screensaver" "waitfor 10 saver"
	sleep 6; input shotsaver; sleep 4
	check "it fills the screen" '$S ctl activewindow | grep -q "fullscreen: 1"'
	check "and goes on" saver
	input shift; sleep 2; input q
	check "a key ends it" "waitfor 5 '! saver'"
	$S ctl dispatch exec "$P/hyprminix screensaver" > /dev/null; waitfor 10 saver; sleep 3; input nudge
	check "the mouse too" "waitfor 5 '! saver'"
	desk "hyprminix set screensaver 1; hyprminix set lock 2"
	check "by itself after a minute" "waitfor 75 saver"
	check "the lock screen ends it" "waitfor 75 'runs swaylock' && waitfor 5 '! saver'" ;;
soft)
	# A repository with two packages that are not installed and a newer one
	# of a package that is.
	R=/mnt/repo; echo "repo = $R" > /usr/pkg/etc/mpkg.conf
	usermod -p "$(pwhash geheim)" root
	NEW=$(cat /mnt/new) UP=$(cat /mnt/up)	# names
	check "the bar finds the update" 'desk "hyprminix toggle updates; sleep 3; hyprminix toggle updates; sleep 3; hyprminix bar updates" | grep -q "󰚰 1.*$UP"'
	sleep 4; input shotbar; sleep 3
	input software; sleep 5; input shotsoft; sleep 3
	input findnew; sleep 2; input shotfound; sleep 3
	input secondnew; sleep 2; input empty; sleep 3; input right
	sleep 5; input yes
	check "the menu installs $NEW" "waitfor 30 'pkg_info -qe ${NEW% *} && pkg_info -qe ${NEW#* }'"
	sleep 2; input empty; sleep 1
	check "Return closes the window" "waitfor 10 '[ \$(clients hyprminix-software) = 0 ]'"
	$S ctl dispatch exec "$P/hyprminix run software upgrade" > /dev/null
	sleep 6; input right; sleep 5; input shotup; sleep 3; input yes
	check "installs the update of $UP" "waitfor 40 '[ \"\$(pkg_info -e $UP)\" = $UP-\$(cat /mnt/upv) ]'"
	sleep 2; input empty; sleep 4
	check "no more sign in the bar" '[ "$(desk "hyprminix bar updates")" = "{\"text\":\"\"}" ]'
	# A new release of the system.
	mkdir -p /usr/pkg/etc/mpkg/keys; cp /mnt/test.pub /usr/pkg/etc/mpkg/keys/
	echo "system = /mnt/sys" >> /usr/pkg/etc/mpkg.conf
	check "the bar finds a new release" 'desk "hyprminix bar updates" | grep -q "󰚰 1.*HyprMinix 99.0"'
	$S ctl dispatch exec "$P/hyprminix run software upgrade" > /dev/null
	sleep 6; input shotsys; sleep 3
	check "a click shows it" '[ $(clients hyprminix-software) = 1 ]'
	$S ctl dispatch closewindow hyprminix-software > /dev/null
	mkdir -p /usr/pkg/var/db/mpkg/system; echo switched > /usr/pkg/var/db/mpkg/system/state
	check "after it, the bar asks for a restart" 'desk "hyprminix bar updates" | grep -q "click to restart"'
	check "and so does the window" 'desk "echo n | hyprminix software upgrade" | grep -q "Restart the computer now"'
	rm -rf /usr/pkg/var/db/mpkg/system /usr/pkg/etc/mpkg/keys/test.pub; echo "repo = $R" > /usr/pkg/etc/mpkg.conf
	$S ctl dispatch exec "$P/hyprminix run software remove" > /dev/null
	sleep 5; input tabs; sleep 1; input shotremove; sleep 3; input empty; sleep 3; input right; sleep 5; input yes
	check "removes $NEW" "waitfor 30 '! pkg_info -qe ${NEW% *} && ! pkg_info -qe ${NEW#* }'"
	check "and nothing of the desktop" 'pkg_info -qe minix-desktop && pkg_info -qe mpkg'
	sleep 2; input yes; sleep 2; input empty; sleep 1; input empty
	$S ctl dispatch closewindow hyprminix-software > /dev/null
	check "a bad name does not reach root" '! desk "hyprminix software nonsense" 2> /dev/null'

	A=/home/desk/.local/share/applications/hyprminix-web-mein-wiki
	/usr/libexec/httpd -b -I 8080 -s /mnt/www > /dev/null 2>&1
	desk "hyprminix webapp add 'Mein Wiki' http://localhost:8080/w/"
	check "web app: in the launcher" "grep -q '^Name=Mein Wiki' $A.desktop"
	check "with the picture of the site" "cmp -s $A.png /mnt/www/w/icon.png"
	check "addresses that are none are refused" \
	    '! desk "hyprminix webapp add X javascript://x" 2> /dev/null && ! desk "hyprminix webapp add X \"a b\"" 2> /dev/null'
	echo 'output = "/tmp/hacked"' > /tmp/evil; chmod 644 /tmp/evil
	desk "hyprminix webapp add Boese http://localhost:8080/b/" > /dev/null
	check "a page cannot give curl options" '[ ! -e /tmp/hacked ] && [ ! -e ${A%mein-wiki}boese.png ] && [ -f ${A%mein-wiki}boese.desktop ]'
	desk "hyprminix webapp remove Boese" > /dev/null
	input programs; sleep 4; input wiki; sleep 2; input shotlaunch; sleep 3; input empty
	check "it opens in its own window" "waitfor 40 '[ \$(clients org.hyprminix.web.app-mein-wiki) = 1 ]'"
	sleep 8; input shotapp; sleep 3
	$S ctl dispatch workspace 3 > /dev/null; sleep 1
	desk "hyprminix webapp open mein-wiki"; sleep 2
	check "a second time: goes to that window" \
	    '[ $(clients org.hyprminix.web) = 1 ] && $S ctl activewindow | grep -q "class: org.hyprminix.web.app-mein-wiki"'
	$S ctl dispatch closewindow org.hyprminix.web.app-mein-wiki > /dev/null; sleep 3
	check "logins are kept" 'grep -q wikilogin /home/desk/.local/share/cog/cookies.sqlite'
	desk "hyprminix webapp remove 'Mein Wiki'"
	check "removed" '[ ! -e $A.desktop ] && [ ! -e $A.png ]' ;;
media)
	# A clip that changes all the time, with a tone; a second one, sound only.
	FF="$P/ffmpeg -v error -y -f lavfi"
	desk "mkdir Videos; cd Videos; $FF -i testsrc2=s=640x360:r=25:d=40 -f lavfi -i sine=f=440:r=48000:d=40 -c:v mjpeg -q:v 5 -pix_fmt yuvj420p -c:a flac a.mkv; $FF -i sine=f=440:r=48000:d=20 b.flac"
	check "FFmpeg makes two files" '[ -s /home/desk/Videos/a.mkv ] && [ -s /home/desk/Videos/b.flac ]'
	check "what file(1) says" '[ "$(cd /home/desk/Videos; file -b --mime-type a.mkv b.flac | tr "\n" " ")" = "video/x-matroska audio/flac " ]'
	# See ports/ffmpeg.sh in minix-ports.
	check "FFmpeg has no formats of a patent pool" '! $P/ffmpeg -v error -codecs | grep -E "^ (D.|.E)" | grep -E " (h26[1-6]|hevc|vvc|vp9|av1|mpeg[0-9]*(video)?|vc1|wmv[1-3]|aac(_latm)?|e?ac3|dts|truehd|mlp|opus|wma.*) "'
	desk "hyprminix volume 100" > /dev/null
	input files; waitfor 20 'runs yazi'; sleep 3; input videos; sleep 5; input shotprev; sleep 2; input empty
	check "the file manager opens it in the player" "waitfor 20 '[ \$(clients mpv) = 1 ]'"
	sleep 5; input shotp1; sleep 1; input shotp2; sleep 2
	input play; sleep 2; input shotp3; sleep 2; input shotp4; sleep 2
	check "the Play key: still there" 'runs mpv'
	# With another window in front.
	$S ctl dispatch exec $P/foot > /dev/null; sleep 4
	input play; sleep 3
	input stop
	check "the Stop key ends it" "waitfor 10 '! runs mpv'"
	$S ctl dispatch exec "$P/hyprminix open file /home/desk/Videos/b.flac" > /dev/null
	check "sound has a window too" "waitfor 15 '[ \$(clients mpv) = 1 ]'"
	sleep 4; input stop
	check "and ends with the key" "waitfor 10 '! runs mpv'"
	# The browser: a click on a button of a page starts two films and a tone.
	for w in $($S ctl clients | awk '/class: foot/ { print "foot" }'); do $S ctl dispatch closewindow $w > /dev/null; done
	cp /mnt/page.html /mnt/clip.* /home/desk/Videos; chown -R desk /home/desk/Videos
	title() { $S ctl clients | grep -q "title: $1"; }
	$S ctl dispatch exec "$P/web file:///home/desk/Videos/page.html" > /dev/null
	check "a page with films" "waitfor 20 'title start'"
	sleep 3; input clickfilm
	check "a click on its button plays one" "waitfor 10 'title \"plays clip.webm\"'"
	sleep 1; input shotweb
	check "no patents; VP8, Theora and a tone of its own" "waitfor 30 'title \"end ok ok ok ok\"' || { \$S ctl clients | grep title; false; }"
	sleep 1; $S ctl dispatch closewindow org.hyprminix.web > /dev/null
	check "no errors" '[ ! -s /tmp/mpv-desk.log ] || { cat /tmp/mpv-desk.log; false; }' ;;
sound)
	vol() { mixer vol | awk '{ print $2 $3 }'; }
	is() { waitfor 8 "[ \"\$(vol)\" = $1 ]"; }
	# What the bar gets: a second script like the one that it runs.
	(desk "echo \$\$ > /tmp/bar.pid; exec hyprminix bar volume" > /tmp/bar.txt 2>&1 &)
	bar() { waitfor $1 "tail -1 /tmp/bar.txt | grep -q '$2'"; }
	note() { desk "fnottctl list" | grep -c "$1"; }
	check "the desktop user may use the mixer" 'desk "mixer vol 80" && desk "hyprminix volume" | grep -q "^volume 80 %"'
	check "a sign in the bar" "waitfor 5 '[ \$(ps -axo command | grep -c \"^/bin/sh /usr/pkg/bin/hyprminix bar volum[e]\") -ge 1 ]'"
	input down
	check "the volume down key" "is 75:75"
	check "a notification with the volume" "waitfor 3 '[ \$(note \"Volume 75\") = 1 ]'"
	input shotvol; sleep 3
	input up; is 80:80; input up
	check "volume up, twice" "is 85:85"
	check "one notification at a time" '[ $(desk "fnottctl list" | grep -c "Volume") -le 1 ]'
	sleep 3; check "it goes away" '[ $(note Volume) = 0 ]'
	input mute
	check "the mute key" "is 85:85muted"
	check "the bar shows it at once" "bar 3 'Volume off, on analog line out.*class.:.off'"
	sleep 2; input shotmute; sleep 2
	input down; check "down: stays silent" "is 80:80muted"
	input up; check "up: sound again" "is 85:85"
	input held
	check "a key held down" "waitfor 15 '[ \$(vol | cut -d: -f1) -lt 60 ]'"
	sleep 2; check "ends with it" '[ "$(vol)" = "$(sleep 2; vol)" ]'
	desk "hyprminix volume 50"; input superup
	check "SUPER+CTRL+Up" "is 55:55"
	input superdown; check "SUPER+CTRL+Down" "is 50:50"
	input superm; check "SUPER+CTRL+M" "is 50:50muted"
	input superm; is 50:50
	desk "hyprminix volume mic"
	check "the microphone off" 'mixer rec | grep -q muted'
	desk "hyprminix volume mic"
	check "and on" '! mixer rec | grep -q muted'
	check "not 101, not words, not options" '! desk "hyprminix volume 101" && ! desk "hyprminix volume laut" && ! desk "hyprminix volume out nix" && ! desk "hyprminix volume out -x" && [ "$(vol)" = 50:50 ]'
	mixer vol 20 > /dev/null
	check "changed elsewhere: in the bar after a while" "bar 13 ' 20%.*class.:.on'"
	kill $(cat /tmp/bar.pid)
	desk "hyprminix volume 50"; sleep 2
	$S ctl dispatch exec "$P/hyprminix menu sound" > /dev/null; sleep 3
	input shotsound; sleep 2; input mute2
	check "the menu: Mute" "is 50:50muted"
	usermod -p "$(pwhash geheim)" root
	input locknow; locked; input up
	check "the keys work when the screen is locked" "is 55:55"
	input unlock; waitfor 10 '! runs swaylock'
	# The bar starts again (kill -USR2): one script, not two.
	OLD=$(ps -axo pid,command | awk '$3 == "/usr/pkg/bin/hyprminix" && $5 == "volume" { print $1 }')
	for n in 1 2 3; do kill -USR2 $(pids waybar); sleep 3; done
	NEW=$(ps -axo pid,command | awk '$3 == "/usr/pkg/bin/hyprminix" && $5 == "volume" { print $1 }')
	check "the bar was made new, three times" '[ -n "$NEW" ] && [ "$NEW" != "$OLD" ] && [ $(grep -c "Bar configured" /tmp/waybar.log) = 4 ]'
	check "one sign after that" '[ $(ps -axo ppid,command | awk "\$2 == \"/bin/sh\" && \$3 ~ /hyprminix/ && \$5 == \"volume\" { n[\$1] } END { for (i in n) k++; print k + 0 }") -le 2 ] && runs waybar'
	input up; check "which works" "is 60:60"
	cat /tmp/waybar.log | tail -3
	$S stop > /dev/null; sleep 12
	check "no script stays behind" '! ps -axo command | grep -q "hyprminix bar volum[e]"' ;;
pdf)
	# The color of a point, as in "ff0000"; of the whole screen, 1024x768.
	px() { desk "grim -g '$1,$2 1x1' -t ppm - | tail -c 3 | od -An -tx1" | tr -d ' \n'; }
	F='/home/desk/Größe #1 50%.pdf'
	cp /mnt/drei.pdf "$F"; cp /mnt/*.pdf /mnt/emoji.html /home/desk; chown desk /home/desk/*.*
	(desk "hyprminix open file 'Größe #1 50%.pdf'" > /dev/null 2>&1 &)
	check "a PDF file has a window of its own" "waitfor 30 '[ \$(clients org.hyprminix.pdf) = 1 ]'"
	check "its first page is there" "waitfor 20 '[ \$(px 500 600) = ff0000 ]'"
	check "the logins of the browser are not" \
	    '[ -z "$(ps -axwwo command | grep "app-id=org.hyprminix.pdf" | grep cookie-jar)" ]'
	input shotpdf; sleep 3
	input n
	check "n: the next page, without a click" "waitfor 10 '[ \$(px 500 600) = 00ff00 ]'"
	input end
	check "End: the last one" "waitfor 10 '[ \$(px 500 600) = 0000ff ]'"
	input first
	check "Home: the first one" "waitfor 10 '[ \$(px 500 600) = ff0000 ]'"
	check "as wide as the window" '[ $(px 60 600) = ff0000 ]'
	check "the window has the name of the file" '$S ctl clients | grep -q "title: Größe #1 50%.pdf"'
	D="/home/desk/Downloads/Größe #1 50%"
	input save
	check "Ctrl+S saves it under its name" "waitfor 10 'cmp -s /mnt/drei.pdf \"$D.pdf\"'"
	echo mine > "$D.pdf"; input save
	check "once more: under a new one" "waitfor 10 'cmp -s /mnt/drei.pdf \"$D-1.pdf\"'"
	check "and the old file stays" '[ "$(cat "$D.pdf")" = mine ]'
	input smaller
	check "Ctrl+minus: smaller" "waitfor 10 '[ \$(px 60 600) != ff0000 ]' && [ \$(px 500 400) = ff0000 ]"
	input search
	check "Ctrl+F finds a word on the last page" "waitfor 15 '[ \$(px 500 400) = 0000ff ]'"
	sleep 1; input shotfind; sleep 3
	(desk "hyprminix open file kaputt.pdf" > /dev/null 2>&1 &)
	check "a second file, damaged: a second window" "waitfor 30 '[ \$(clients org.hyprminix.pdf) = 2 ]'"
	sleep 5
	check "both are still there" '[ $(clients org.hyprminix.pdf) = 2 ]'
	$S ctl dispatch closewindow org.hyprminix.pdf > /dev/null; sleep 2
	$S ctl dispatch closewindow org.hyprminix.pdf > /dev/null
	check "closed" "waitfor 10 '[ \$(clients org.hyprminix.pdf) = 0 ]'"
	$S ctl dispatch exec "$P/hyprminix open files /home/desk/drei.pdf" > /dev/null
	waitfor 15 'runs yazi'; sleep 4; input empty
	check "Return in the file manager opens one" "waitfor 30 '[ \$(clients org.hyprminix.pdf) = 1 ]'"
	$S ctl dispatch closewindow org.hyprminix.pdf > /dev/null; sleep 2; input q; sleep 1
	(desk "hyprminix open browser /home/desk/emoji.html" > /dev/null 2>&1 &)
	yellow() { case $(px 512 330) in f[0-9a-f][b-f][0-9a-f][0-7][0-9a-f]) ;; *) false ;; esac; }
	check "an emoji in a web page has colors" "waitfor 30 yellow"
	check "a title of 18 kB does not end the browser" '$S ctl clients | grep -q "title: Smile öööö"'
	input shotsmile; sleep 3 ;;
esac
check "no core files" '[ -z "$(ls /home/desk/core.* 2>/dev/null)" ]'
echo "TOOLS: fails=$fails"
[ $fails = 0 ] && echo "TOOLS-$(echo $1 | tr a-z A-Z)-OK"
