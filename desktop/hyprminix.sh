#!/bin/sh
# hyprminix - the desktop's menu, themes and settings (package
# minix-desktop: /usr/pkg/bin/hyprminix).  Run it as the desktop user;
# `hyprminix help` lists the commands.
#
# Files, in ~/.config/hyprminix (H):
#   settings            what was chosen, "name value" lines (see defaults)
#   settings.conf       the same for Hyprland, made from it
#   current/            the theme's configuration files, made from its
#                       colors and the templates; current/wallpaper
#   themes/, templates/ your own, used before those in share/minix-desktop:
#                       a theme is a directory with a file "colors" and
#                       pictures 1.png, 2.png ...
#   waybar.json, waybar.css   your own bar, instead of the package's
PKG=/usr/pkg
D=$PKG/share/minix-desktop
SELF=$PKG/bin/hyprminix
H=${XDG_CONFIG_HOME:-$HOME/.config}/hyprminix
C=$H/current
PATH=$PATH:$PKG/bin:/sbin:/usr/sbin
unset LD_LIBRARY_PATH	# would beat the ports' RPATH

usage() {
	cat <<'EOT'
hyprminix - the HyprMinix desktop
  menu [apps|screenshot|appearance|theme|setup|sound|software|learn|system]
                              the menu (Super+Space), or a part of it
  keys                        the keys (Super+K); Return runs the chosen one
  theme                       the theme in use
  theme list | next | NAME    all themes, change it
  background [next|NUMBER]    the theme's wallpapers
  set                         the settings
  set keyboard LAYOUT         keyboard layout: us, gb, de, fr ...
  set mod super|alt           the key for the desktop's shortcuts
  set resolution WxH|auto     screen size, such as 1280x800
  set lock MINUTES|never      lock the screen when nobody uses the computer
  set screensaver MINUTES|never
                              the screensaver, before that
  toggle animations|gaps|notifications|lock|updates
                              on or off (updates: look for them twice a day)
  volume [up|down|mute|0-100] how loud the sound is
  volume mic                  the microphone, on or off
  volume out [next|NAME]      where the sound goes: analog, hdmi1, auto ...
  bar [toggle]                show or hide the bar
  lock                        lock the screen
  screenshot [region|window|screen]
                              a picture of it: into the clipboard and into
                              ~/Pictures (region: draw one, or click a window)
  color                       copy the color of a point on the screen
  emoji                       find an emoji and copy it
  clipboard [clear]           what was copied before, to copy it again
  notifications [dismiss|dismiss-all]
  screensaver                 now; a key or the mouse ends it
  open terminal|foot|browser|netsurf|editor|activity|git|files|pictures
  open file FILE              with the program for it
  software install|remove|upgrade|list
                              choose packages from a list (in a terminal)
  webapp add [NAME ADDRESS]   a website as a program with its own window
  webapp remove [NAME]
  show about|network|settings|tools
                              a small window with information
  welcome                     the first steps
  close-all                   close all windows
EOT
}

die() { echo "hyprminix: $*" >&2; exit 1; }

# --- settings --------------------------------------------------------------

defaults() {
	cat <<'EOT'
theme hyprminix
background 1
keyboard us
mod super
resolution auto
animations on
gaps on
notifications on
lock 5
screensaver 2
updates on
EOT
}
get() {	# <name>
	{ cat "$H/settings" 2> /dev/null; defaults; } |
	    awk -v n="$1" '$1 == n { print $2; exit }'
}
put() {	# <name> <value>
	mkdir -p "$H" || exit 1
	{ [ ! -f "$H/settings" ] || awk -v n="$1" '$1 != n' "$H/settings"
	  echo "$1 $2"; } > "$H/settings.new" && mv "$H/settings.new" "$H/settings"
}

# Keyboard layouts without Latin letters.
NONLATIN=" af am ara bd bg bt by dz et ge gr il in iq ir kg kh kz la lk mk mm mn mv np pk rs ru sy th tj ua "

# Hyprland reads this before its defaults: the variables of keys.conf.
write_settings() {
	mod=SUPER var=ALT cycle=ALT
	[ "$(get mod)" = alt ] && mod=ALT var="CTRL SHIFT" cycle=SUPER
	mode=$(get resolution); [ "$mode" = auto ] && mode=preferred
	anim=0; [ "$(get animations)" = on ] && anim=1
	in=0 out=0; [ "$(get gaps)" = on ] && in=5 out=10
	layout=$(get keyboard) variant=
	case $layout in *:*) variant=${layout#*:} layout=${layout%%:*} ;; esac
	# The shortcuts need Latin letters: "us" as well, both Shift keys switch.
	options=
	case $NONLATIN in
	*" $layout "*) layout="us,$layout" variant=",$variant" options=grp:shifts_toggle ;;
	esac
	mkdir -p "$H" || exit 1
	cat > "$H/settings.conf.new" <<EOT
# Made by hyprminix from "settings" (hyprminix set, or the menu).
\$mod = $mod
\$var = $var
\$cycle = $cycle
monitor=,$mode,auto,1
input {
    kb_layout = $layout
    kb_variant = $variant
    kb_options = $options
}
animations {
    enabled = $anim
}
general {
    gaps_in = $in
    gaps_out = $out
}
EOT
	mv "$H/settings.conf.new" "$H/settings.conf"
}

# --- the running session ---------------------------------------------------

ctl() {
	if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
		$PKG/bin/hyprctl "$@"
	else
		$PKG/bin/start-hyprland ctl "$@"
	fi
}
running() { ps -axo pid,command | awk -v p="$PKG/bin/$1" '$2 == p { print $1 }'; }
session() { [ -n "$(running Hyprland)" ]; }
own() { if [ -f "$H/$1" ]; then echo "$H/$1"; else echo "$2"; fi; }

# From the session: a child of Hyprland, wherever this was called.
start_bar() {
	ctl dispatch exec "$PKG/bin/waybar -c $(own waybar.json $D/waybar.json) -s $(own waybar.css $C/waybar.css) > /tmp/waybar.log 2>&1" > /dev/null
}
start_wallpaper() {
	old=$(running swaybg)
	ctl dispatch exec "$PKG/bin/swaybg -i $C/wallpaper -m fill > /tmp/swaybg.log 2>&1" > /dev/null
	# The new one first: no flash of an empty background.
	[ -z "$old" ] || { sleep 1; kill $old 2> /dev/null; }
}

# Locks the screen when nobody touched keyboard and mouse for a while.
start_idle() {
	for p in $(running swayidle); do kill $p; done
	m=$(get lock) v=$(get screensaver) a=
	[ "$v" = never ] || a="timeout $((v * 60)) '$SELF screensaver idle'"
	[ "$m" = never ] || a="$a timeout $((m * 60)) '$SELF lock'"
	[ -z "$a" ] || ctl dispatch exec "$PKG/bin/swayidle $a > /tmp/swayidle-$(id -un).log 2>&1" > /dev/null
}
start_notifications() {
	for p in $(running fnott); do kill $p; done
	n=0	# the new one needs the old one's name on the bus
	while [ -n "$(running fnott)" ] && [ $n -lt 20 ]; do sleep 0.1; n=$((n + 1)); done
	ctl dispatch exec "$PKG/bin/fnott -s -l never > /tmp/fnott-$(id -un).log 2>&1" > /dev/null
	[ "$(get notifications)" = on ] || ctl dispatch exec "sh -c 'sleep 1; $PKG/bin/fnottctl pause'" > /dev/null
}
# Remembers what is copied, until the session ends.
start_clipboard() {
	[ -n "$(running wl-paste)" ] ||
	    ctl dispatch exec "$PKG/bin/wl-paste --type text --watch $SELF clipboard store > /tmp/wl-paste-$(id -un).log 2>&1" > /dev/null
}
notify() {	# <title> [text] [options]
	t=$1 b=${2:-}; shift; [ $# = 0 ] || shift
	$PKG/bin/fyi -a HyprMinix "$@" -- "$t" "$b" > /dev/null 2>&1 &
}

# --- themes ----------------------------------------------------------------

theme_dir() {
	for d in "$H/themes/$1" "$D/themes/$1"; do
		[ -f "$d/colors" ] && { echo "$d"; return; }
	done
	return 1
}
themes() {
	for d in "$D"/themes/* "$H"/themes/*; do
		[ -f "$d/colors" ] && echo "${d##*/}"
	done | sort -u
}
title() { echo "$1" | awk -F- '{ for (i = 1; i <= NF; i++) printf "%s%s", toupper(substr($i, 1, 1)) substr($i, 2), (i < NF ? " " : "\n") }'; }

# The theme's files, each written beside the old one and renamed: Hyprland
# reads current/hypr.conf again as soon as it changes.
make_theme() {
	t=$(theme_dir "$1") || die "no theme $1 (hyprminix theme list)"
	mkdir -p "$C" || exit 1
	set --
	for f in "$D"/templates/* "$H"/templates/*; do
		[ -f "$f" ] && set -- "$@" "$f"
	done
	awk -v out="$C" '
	FNR == NR {
		if ($1 != "" && $1 !~ /^#/) {
			v[$1] = $2; s = $2; sub(/^#/, "", s); v[$1 "_strip"] = s
		}
		next
	}
	FNR == 1 {
		if (o != "") close(o)
		n = split(FILENAME, p, "/"); o = out "/" p[n] ".new"
		printf "" > o
	}
	{
		while (match($0, /[{][{][a-z_]+[}][}]/)) {
			k = substr($0, RSTART + 2, RLENGTH - 4)
			$0 = substr($0, 1, RSTART - 1) v[k] substr($0, RSTART + RLENGTH)
		}
		print > o
	}' "$t/colors" "$@" || exit 1
	for f; do mv "$C/${f##*/}.new" "$C/${f##*/}"; done
	link_wallpaper "$t"
}
wallpapers() {	# <theme dir>: their number
	n=0
	while [ -f "$1/$((n + 1)).png" ]; do n=$((n + 1)); done
	echo $n
}
link_wallpaper() {	# <theme dir>
	b=$(get background)
	[ -f "$1/$b.png" ] || { b=1; put background 1; }
	rm -f "$C/wallpaper"; ln -s "$1/$b.png" "$C/wallpaper"
}
# Open programs: Hyprland by itself, the bar, kitty and Neovim by a signal,
# foot (and what else draws on a terminal of this user) by escape sequences.
apply_theme() {
	session || return 0
	ctl reload > /dev/null
	start_wallpaper
	for p in $(running waybar); do kill -USR2 $p; done
	start_notifications
	for p in $(running kitty); do kill -USR1 $p; done
	for p in $(running btop); do kill -USR2 $p; done
	# Vim looks itself: see templates/colors.vim.
	for p in $(ps -axo user,pid,command | awk -v u="$(id -un)" '
	    $1 == u && $3 ~ /(^|\/)nvim$/ { print $2 }'); do
		kill -USR1 $p
	done
	seq=$(awk '{ printf "\033]%s\033\\", $0 }' "$C/osc")
	for t in $(ps -axo user,tty,command | awk -v u="$(id -un)" '
	    $1 == u && $2 != "?" && $2 !~ /^(console|tty0|ttyc)/ { print $2 }' | sort -u); do
		for f in /dev/$t /dev/pts/$t; do
			[ -c $f ] && [ -w $f ] && printf '%s' "$seq" > $f
		done
	done 2> /dev/null
}
set_theme() {
	theme_dir "$1" > /dev/null || die "no theme $1 (hyprminix theme list)"
	[ "$(get theme)" = "$1" ] || put background 1
	put theme "$1"
	make_theme "$1"
	apply_theme
}
after() {	# <word> <words...>: the one after it, the first after the last
	x=$1; shift; first=$1
	while [ $# -gt 0 ]; do
		[ "$1" = "$x" ] && { echo "${2:-$first}"; return; }
		shift
	done
	echo "$first"
}

# --- menus -----------------------------------------------------------------

# pick <prompt> [fuzzel options]: lines "icon|text|command" on stdin; prints
# the chosen command.
pick() {
	pr=$1; shift
	$PKG/bin/fuzzel --config "$C/fuzzel.ini" --dmenu --only-match \
	    --nth-delimiter='|' --with-nth='{1}  {2}' --match-nth=2 \
	    --accept-nth=3 --prompt "$pr" "$@" 2> /tmp/fuzzel-$(id -un).log
}
mark() { [ "$1" = "$2" ] && echo "  ✓"; }

items() {
	case $1 in
	root) cat <<'EOT'
󰀻|Programs|menu apps
󰄄|Screenshot|menu screenshot
󰅍|Clipboard|clipboard
󰞅|Emoji|emoji
󰏘|Appearance|menu appearance
󰒓|Setup|menu setup
󰏗|Software|menu software
󰧑|Learn|menu learn
󰐥|System|menu system
EOT
		;;
	screenshot) cat <<EOT
󰩭|Region or window|$SELF screenshot region
󰖲|This window|$SELF screenshot window
󰍹|Whole screen|$SELF screenshot screen
󰈊|Color of a point|color
EOT
		;;
	appearance) cat <<EOT
󰸌|Theme|menu theme
󰸉|Next wallpaper|$SELF background next
󰍜|Bar on or off|$SELF bar toggle
󰕴|Gaps between windows: $(get gaps)|$SELF toggle gaps
󰗘|Animations: $(get animations)|$SELF toggle animations
EOT
		;;
	theme)	now=$(get theme)
		for t in $(themes); do
			echo "󰸌|$(title $t)$(mark $t $now)|$SELF theme $t"
		done ;;
	setup)
		other="Alt instead of Super"; new=alt
		[ "$(get mod)" = alt ] && other="Super instead of Alt" new=super
		cat <<EOT
󰌌|Keyboard layout: $(get keyboard)|menu keyboard
󰘳|Use $other for shortcuts|$SELF set mod $new
󰍹|Screen size: $(get resolution)|menu resolution
󰌾|Lock when idle: $(minutes $(get lock))|menu lock
󱄄|Screensaver: $(minutes $(get screensaver))|menu screensaver
󰂚|Notifications: $(get notifications)|$SELF toggle notifications
EOT
		[ -z "$(level vol)" ] || echo "󰕾|Sound: $(loud)|menu sound"
		cat <<EOT
󰈀|Network|$SELF show network
󰏫|Hyprland settings|$SELF edit $HOME/.config/hypr/hyprland.conf
EOT
		;;
	sound)	[ -n "$(level vol)" ] || { echo "󰝟|This computer has no sound card that MINIX knows|:"; return; }
		if muted vol; then echo "󰕾|Sound on|$SELF volume mute"
		else echo "󰝟|Mute|$SELF volume mute"; fi
		[ -z "$(level rec)" ] || { s=on; muted rec && s=off; echo "󰍬|Microphone: $s|$SELF volume mic"; }
		for v in 100 75 50 25; do echo "󰕾|Volume $v %$(mark $v $(level vol))|$SELF volume $v"; done
		outputs | while read c name text; do
			[ "$c" = '*' ] && c="  ✓" || c=
			case $name in
			auto) text="Automatic output" ;;
			*) text="$(echo $name | tr a-z A-Z | sed 's/^ANALOG/Analog/'): $text" ;;
			esac
			echo "󰓃|$text$c|$SELF volume out $name"
		done ;;
	lock|screensaver)
		now=$(get $1) i=󰌾; [ $1 = lock ] || i=󱄄
		for m in 1 2 5 10 15 30 60 never; do
			echo "$i|$(minutes $m)$(mark $m $now)|$SELF set $1 $m"
		done ;;
	keyboard) now=$(get keyboard)
		awk -v now="$now" -v self="$SELF" -v non="$NONLATIN" '
		/^!/ { on = ($2 == "layout"); next }
		on && NF > 1 && $1 != "custom" {
			l = $1; $1 = ""; sub(/^ /, "")
			if (index(non, " " l " ")) $0 = $0 ", both Shift keys switch"
			line = "󰌌|" $0 " (" l ")" (l == now ? "  ✓" : "") "|" self " set keyboard " l
			if (l == now) print line; else rest[n++] = line
		}
		END { for (i = 0; i < n; i++) print rest[i] }' \
		    $PKG/share/X11/xkb/rules/evdev.lst ;;
	resolution) now=$(get resolution)
		for r in auto 1024x768 1280x720 1280x800 1366x768 1440x900 \
		    1600x900 1680x1050 1920x1080 1920x1200; do
			echo "󰍹|$r$(mark $r $now)|$SELF set resolution $r"
		done ;;
	software)
		n=$(cat "$READY" 2> /dev/null | wc -l | tr -d ' ')
		[ "$n" = 0 ] && n= || n=": $n ready"
		cat <<EOT
󰏗|Install|$SELF run software install
󰚰|Update everything$n|$SELF run software upgrade
󰆴|Remove|$SELF run software remove
󰉹|What is installed|$SELF run software list
󰀻|Add a web app|$SELF run webapp add
󰆴|Remove a web app|webapp remove
󰑐|Look for updates: $(get updates)|$SELF toggle updates
EOT
		;;
	learn) cat <<EOT
󰋗|First steps|$SELF welcome
󰌌|Keys|$SELF keys
󰆍|Tools in the terminal|$SELF show tools
󰷈|Neovim|$SELF open editor +Tutor
󰖟|HyprMinix|$SELF open browser https://github.com/hyprminix/hyprminix
󰖟|MINIX 3|$SELF open browser https://wiki.minix3.org
󰋽|About this system|$SELF show about
EOT
		;;
	system) cat <<EOT
󰌾|Lock|$SELF lock
󱄄|Screensaver|screensaver
󰍃|Log out (text console)|ctl dispatch exit
󰜉|Restart|down -r
󰐥|Power off|down -p
EOT
		;;
	*) die "no menu $1" ;;
	esac
}
minutes() {
	case $1 in never) echo never ;; 1) echo "1 minute" ;; *) echo "$1 minutes" ;; esac
}
prompt() {
	case $1 in
	root) echo "" ;;
	lock) echo "Lock when idle  " ;;
	*) echo "$(title $1)  " ;;
	esac
}
# Escape in a menu goes back to the one it was opened from.  Returns 1 when
# left that way, 0 when something was run.
menu() {
	[ "$1" = apps ] && exec $PKG/bin/fuzzel --config "$C/fuzzel.ini" --prompt "Programs  "
	while :; do
		c=$(items $1 | pick "$(prompt $1)")
		case $c in
		"")	return 1 ;;
		"menu "*) (menu ${c#menu }) && return 0 ;;
		*)	eval "$c"; return 0 ;;
		esac
	done
}
down() {	# <shutdown option>; members of group operator may
	/sbin/shutdown "$1" now > /dev/null 2>&1 ||
	    run "echo 'You may not do this (not in group operator).'"
}

# --- lock screen, screenshots, clipboard, notifications --------------------

# The session stays locked when the lock program ends in any other way than
# with the right password: then it is started again.
lock() {
	[ -z "$(running swaylock)" ] || return 0
	log=/tmp/swaylock-$(id -un).log
	who=$($PKG/libexec/checkpw -w) || {
		notify "The screen cannot be locked" "No password could unlock it again." -u critical
		return 1
	}
	case $who in
	root) hint="Password of root (the administrator)" ;;
	*) hint="Password of $who" ;;
	esac
	n=0
	end_screensaver
	while :; do
		$PKG/bin/swaylock -C "$C/swaylock" -i "$C/wallpaper" --hint "$hint" > $log 2>&1
		case $? in
		0) return 0 ;;			# unlocked
		2) return 0 ;;			# locked already, or no compositor
		esac
		n=$((n + 1)); [ $n -lt 100 ] || return 1
		sleep 1
	done
}

# The windows one can see, as "x,y WIDTHxHEIGHT", for a click in slurp.
window_boxes() {
	ws=$(ctl monitors | awk '$1 == "active" && $2 == "workspace:" { print $3 }')
	ctl clients | awk -v ws="$(echo $ws)" '
	BEGIN { n = split(ws, w); for (i = 1; i <= n; i++) on[w[i]] = 1 }
	$1 == "at:" { at = $2 } $1 == "size:" { size = $2; sub(/,/, "x", size) }
	$1 == "workspace:" && ($2 in on) { print at, size }'
}
screenshot() {
	d=$HOME/Pictures; f=$d/screenshot-$(date +%Y-%m-%d_%H-%M-%S).png
	mkdir -p "$d" || exit 1
	a=$(awk '/active_border *=/ { split($0, x, /[()]/); print substr(x[2], 1, 6); exit }' "$C/hypr.conf")
	case $1 in
	region)	g=$(window_boxes | $PKG/bin/slurp -b 00000060 -c "${a:-ffffff}ff" -s 00000000 -w 2) || exit 0
		sleep 0.2; set -- -g "$g" ;;
	window)	g=$(ctl activewindow | awk '$1 == "at:" { at = $2 }
		    $1 == "size:" { sub(/,/, "x", $2); print at, $2 }')
		[ -n "$g" ] || { notify "No screenshot" "There is no window here."; exit 1; }
		sleep 0.5; set -- -g "$g" ;;
	screen)	sleep 0.5; set -- ;;	# the menu fades out first
	*)	die "screenshot region|window|screen" ;;
	esac
	if $PKG/bin/grim "$@" "$f"; then
		$PKG/bin/wl-copy --type image/png < "$f"
		notify "Screenshot" "In the clipboard and in Pictures/${f##*/}" -i "$f"
	else
		notify "No screenshot" "It could not be saved." -u critical; exit 1
	fi
}

# The color of the point one clicks.
color() {
	p=$($PKG/bin/slurp -p -b 00000000) || exit 0
	c=$($PKG/bin/grim -g "$p" -t ppm - | tail -c 3 | od -An -tx1 | tr -d ' \n')
	case $c in ??????) ;; *) notify "No color" "It could not be read." -u critical; exit 1 ;; esac
	printf '#%s' "$c" | $PKG/bin/wl-copy
	notify "#$c" "The color is in the clipboard."
}

# emoji.txt: "emoji|name|more words to find it with".
emoji() {
	e=$(sed '/^#/d' "$D/emoji.txt" | pick "Emoji  " --width 50 --match-mode=exact \
	    --match-nth='{2} {3}' --accept-nth=1)
	[ -n "$e" ] || return 1
	printf '%s' "$e" | $PKG/bin/wl-copy
	notify "$e  Copied" "Ctrl+V puts it into a text, Ctrl+Shift+V in a terminal."
}

# idle: when nobody uses the computer; not over the lock screen or a program
# that fills the screen.
SAVER=$PKG/libexec/hyprminix-saver
saver_pids() { ps -axo pid,command | awk -v p="$SAVER" '$2 == p { print $1 }'; }
end_screensaver() { for p in $(saver_pids); do kill $p; done; }
screensaver() {
	[ -z "$(saver_pids)" ] || return 0
	if [ "${1:-}" = idle ]; then
		[ -z "$(running swaylock)" ] || return 0
		[ "$(ctl activewindow | awk '$1 == "fullscreen:" { print $2 }')" != 1 ] || return 0
	fi
	t=$(own logo.txt $D/logo.txt)
	exec $PKG/bin/foot --app-id=hyprminix-screensaver --title=Screensaver \
	    --fullscreen "$SAVER" "$t" > /tmp/saver-$(id -un).log 2>&1
}

# Copied texts are files in the session's own directory, the newest has the
# highest number.  Nothing of it is left after the session.
KEEP=50
clipboard() {
	b=${XDG_RUNTIME_DIR:?no session}/clipboard
	case ${1:-} in
	store)	# from wl-paste --watch: the text on stdin
		umask 077; mkdir -p "$b"
		# Password managers mark what nobody should keep.
		case ${CLIPBOARD_STATE:-data} in data) ;; *) return ;; esac
		n=$b/new; head -c 1048577 > "$n"
		[ "$(wc -c < "$n")" -le 1048576 ] || { : > "$n"; return; }	# not half of it
		[ "$(tr -d ' \t\n' < "$n" | head -c 1 | wc -c)" -gt 0 ] || return
		for f in $(clips); do
			cmp -s "$b/$f" "$n" && rm -f "${b:?}/${f:?}"
		done
		l=$(clips | head -1); mv "$n" "$b/$((${l:-0} + 1))"
		for f in $(clips | sed "1,${KEEP}d"); do rm -f "${b:?}/${f:?}"; done ;;
	clear)	for f in $(clips); do rm -f "${b:?}/${f:?}"; done
		$PKG/bin/wl-copy --clear ;;
	"")	[ -n "$(clips)" ] || { notify "Clipboard" "Nothing was copied yet."; return 0; }
		c=$({
			for f in $(clips); do
				printf '󰅍|'
				head -c 400 "$b/$f" | tr '|\n\t' '/  ' | awk '{ sub(/^ +/, ""); printf "%s", $0 }'
				echo "|$f"
			done
			echo "󰆴|Forget all of it|clear"
		} | pick "Clipboard  " --width 60)
		case $c in
		"")	return 1 ;;
		clear)	clipboard clear ;;
		*)	$PKG/bin/wl-copy < "$b/$c" ;;
		esac ;;
	*)	die "clipboard [clear]" ;;
	esac
}
clips() { command ls "$b" 2> /dev/null | grep '^[0-9][0-9]*$' | sort -rn; }

# The binds of keys.conf and of the user's configuration, as
# "keys|description|dispatcher|argument".
key_table() {
	awk '
	function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
	/^[$][a-z]+ *=/ { split($0, a, "="); var[trim(a[1])] = trim(a[2]); next }
	/^#: / { d = substr($0, 4); next }
	/^bind[a-z]* *=/ {
		s = $0; sub(/^bind[a-z]* *= */, "", s)
		for (x in var) while ((i = index(s, x)) > 0)
			s = substr(s, 1, i - 1) var[x] substr(s, i + length(x))
		n = split(s, f, ","); m = f[1]; arg = trim(f[4])
		for (i = 5; i <= n; i++) arg = arg "," f[i]
		k = ""
		if (m ~ /SUPER/) k = k "Super + "
		if (m ~ /CTRL/) k = k "Ctrl + "
		if (m ~ /ALT/) k = k "Alt + "
		if (m ~ /SHIFT/) k = k "Shift + "
		key = trim(f[2])
		if (key == "XF86AudioRaiseVolume") key = "Volume up"
		else if (key == "XF86AudioLowerVolume") key = "Volume down"
		else if (key == "XF86AudioMute") key = "Mute"
		else if (key == "XF86AudioMicMute") key = "Microphone off"
		else if (key == "XF86AudioPlay") key = "Play"
		else if (key == "XF86AudioPause") key = "Pause"
		else if (key == "XF86AudioStop") key = "Stop"
		else if (key == "XF86AudioNext") key = "Next"
		else if (key == "XF86AudioPrev") key = "Previous"
		else if (key == "mouse:272") key = "drag"
		else if (key == "mouse:273") key = "right drag"
		else if (key ~ /^mouse_/) key = "wheel"
		else if (key == 20) key = "minus"
		else if (key == 21) key = "equal"
		else if (key ~ /^1[0-9]$/) key = (key - 9) % 10
		else key = toupper(substr(key, 1, 1)) substr(key, 2)
		if (d == "") d = trim(f[3]) " " arg
		if ($0 ~ /^bindm/) f[3] = ""
		printf "%-28s|%s|%s|%s\n", k key, d, trim(f[3]), arg
		d = ""
	}' "$H/settings.conf" "$D/hypr/keys.conf" "$HOME/.config/hypr/hyprland.conf"
}
keys() {
	i=$(key_table | $PKG/bin/fuzzel --config "$C/fuzzel.ini" --dmenu \
	    --only-match --index --nth-delimiter='|' --with-nth='{1} {2}' \
	    --width 66 --lines 20 --prompt "Keys  " 2> /tmp/fuzzel-$(id -un).log)
	[ -n "$i" ] || exit 0
	l=$(key_table | sed -n "$((i + 1))p")
	a=${l#*|*|}; [ "${a%%|*}" = "" ] || ctl dispatch "${a%%|*}" "${a#*|}" > /dev/null
}

# --- sound -----------------------------------------------------------------

# mixer(1) says "vol   80:80  muted"; nothing without a sound card, or on a
# system from before 4.0.16.  The system keeps the settings when it is off.
level() { mixer "$1" 2> /dev/null | awk '{ split($2, v, ":"); print (v[1] + 0 > v[2] + 0 ? v[1] : v[2]) + 0 }'; }
muted() { mixer "$1" 2> /dev/null | grep -q muted; }
loud() { if muted vol; then echo off; else echo "$(level vol) %"; fi; }
# "* name text" (* chosen, > in use, else -).  A screen gives its name itself:
# it must not become a command of the menu or a tag in the bar.
names() { mixer out 2> /dev/null | tr -cd 'A-Za-z0-9 _.()*>\n-'; }
outputs() {
	names | awk '{
		c = substr($0, 1, 1) == "*" ? "*" : substr($0, 2, 1) == ">" ? ">" : "-"
		$0 = substr($0, 4); $1 = $1; print c, $0 }'
}
playing() { names | sed -n 's/^.> *//p'; }	# the output in use
icon() {	# <percent>
	if [ "$1" -ge 60 ]; then echo 󰕾; elif [ "$1" -ge 25 ]; then echo 󰖀; else echo 󰕿; fi
}
volume() {
	v=$(level vol)
	[ -n "$v" ] || die "no sound card (or a system older than MINIX 4.0.16)"
	case ${1:-} in
	"")	echo "volume $(loud)"; mixer out; return ;;
	up)	mixer vol +5 > /dev/null; mixer vol unmute > /dev/null ;;
	down)	mixer vol -5 > /dev/null ;;
	mute)	mixer vol toggle > /dev/null ;;
	mic)	mixer rec toggle > /dev/null || exit 1
		s=on i=󰍬; muted rec && s=off i=󰍭
		sign "$i  Microphone $s"; return ;;
	out)	mixer out ${2:+"$2"} || exit 1
		[ -n "${2:-}" ] || return 0
		sign "󰓃  Sound on $(playing)"; nudge; return ;;
	*[!0-9]*) die "volume up|down|mute|mic|out|0-100" ;;
	*)	[ ${#1} -le 3 ] && [ "$1" -le 100 ] || die "a volume is 0 to 100"
		mixer vol "$1" > /dev/null; mixer vol unmute > /dev/null ;;
	esac
	nudge
	v=$(level vol)
	if muted vol; then sign "󰝟  Sound off" 0; else sign "$(icon $v)  Volume $v %" $v; fi
}
# A notification that takes the place of the one before, with a bar.
sign() {	# <title> [percent]
	notify "$1" "" -t 1500 -H string:x-canonical-private-synchronous:volume ${2:+-H int:value:$2}
}
# The bar's volume: at once.  Not to the children of its script: they look the
# same, and the signal would end them.
nudge() {
	p=$(ps -axo pid,ppid,command | awk -v s="$SELF" '
		$4 == s && $5 == "bar" && $6 == "volume" { of[$1] = $2 }
		END { for (p in of) if (!(of[p] in of)) print p }')
	[ -z "$p" ] || kill -USR1 $p 2> /dev/null
}

# --- programs --------------------------------------------------------------

# <command>: in a small floating terminal, which waits at the end, but not
# when the command says with 9 that nothing was done.
run() {
	id=hyprminix
	case $1 in *" software "*) id=hyprminix-software ;; esac
	exec $PKG/bin/foot --app-id=$id --title=HyprMinix \
	    /bin/sh -c "$1; [ \$? != 9 ] || exit 0; echo; printf 'Press Return to close '; read x" \
	    > /dev/null 2>&1
}
have() { [ -x "$PKG/bin/$1" ]; }
# A terminal program in foot, which closes with it.
interm() {	# <title> <command...>
	t=$1; shift; exec $PKG/bin/foot --title="$t" "$@" > $log 2>&1
}
editor() { for e in nvim vim; do have $e && { echo $PKG/bin/$e; return; }; done; echo /usr/bin/vi; }
open() {
	log=/tmp/$1-$(id -un).log
	case $1 in
	terminal) if have kitty; then exec $PKG/bin/kitty > /tmp/kitty-$(id -un).log 2>&1
		else open foot; fi ;;
	foot)	exec $PKG/bin/foot > $log 2>&1 ;;
	browser) shift; exec $PKG/bin/web "$@" ;;
	netsurf) exec $PKG/bin/netsurf-fb -f wl > $log 2>&1 ;;
	editor)	shift; exec $PKG/bin/foot "$(editor)" "$@" > $log 2>&1 ;;
	activity) if have btop; then interm Activity $PKG/bin/btop
		else interm Activity /usr/bin/top; fi ;;
	git)	have lazygit || die "lazygit is not installed"
		interm Git $PKG/bin/lazygit ;;
	files)	shift; have yazi || die "yazi is not installed"
		EDITOR=${EDITOR:-$(editor)}; export EDITOR
		log=/tmp/files-$(id -un).log
		interm Files $PKG/bin/yazi "${@:-$HOME}" ;;
	pictures) mkdir -p "$HOME/Pictures"
		view --gallery "$HOME/Pictures" ;;
	file)	open_file "${2:?file}" ;;
	*) die "open what? (hyprminix help)" ;;
	esac
}

# The pictures of the folder are there as well (arrow keys); the theme's
# colors, unless there is a configuration of one's own.
view() {
	have swayimg || die "swayimg is not installed"
	c=$C/swayimg
	[ ! -f "$HOME/.config/swayimg/config" ] || c=$HOME/.config/swayimg/config
	exec $PKG/bin/swayimg --config-file="$c" "$@" > /tmp/swayimg-$(id -un).log 2>&1
}
open_file() {
	[ -e "$1" ] || die "$1 is not there"
	[ ! -d "$1" ] || open files "$1"
	case $(file -bL --mime-type "$1") in
	# WebKit's viewer, each file in a window of its own.
	application/pdf)
		case $1 in /*) f=$1 ;; *) f=$PWD/$1 ;; esac
		exec $PKG/bin/web --view org.hyprminix.pdf.p$$ "$f" ;;
	image/svg*) open browser "$1" ;;
	image/*) view --config=list.all=yes "$1" ;;
	# Sound gets a window as well: the keys need one.
	video/*|audio/*|application/ogg|application/x-matroska|application/vnd.rn-realmedia)
		have mpv || die "mpv is not installed"
		case $1 in /*) f=$1 ;; *) f=$PWD/$1 ;; esac
		$PKG/bin/mpv --terminal=no --force-window=yes -- "$f" \
		    > /tmp/mpv-$(id -un).log 2>&1 && return 0
		# Most often a format with patents, such as H.264 (ffmpeg.sh).
		notify "This file cannot be played" "${f##*/}: its format is not free, or it is damaged"
		return 1 ;;
	text/html|application/xhtml*) open browser "$1" ;;
	text/*|*/json|*/javascript|*/xml|inode/x-empty) open editor "$1" ;;
	*)	notify "No program for this file" "${1##*/}"; return 1 ;;
	esac
}

# Websites as programs: the entry of the launcher, hyprminix-web-<id>.desktop,
# holds all there is to know, its picture is <id>.png.  They share the
# browser's logins.
APPS=${XDG_DATA_HOME:-$HOME/.local/share}/applications
webapp() {
	case $1 in
	add)	n=${2:-} u=${3:-}
		if [ -z "$n" ]; then
			echo "A website as a program: in the launcher, with its own window."; echo
			printf "Name: "; read -r n; [ -n "$n" ] || return 9
			printf "Address: "; read -r u; [ -n "$u" ] || return 9
			echo
		fi
		case $u in
		http://*|https://*) ;;
		*://*|"") die "a web address is needed, such as example.org" ;;
		*) u=https://$u ;;
		esac
		case $n$u in *[\\\|]*|*"
"*) die "a name without | and \\" ;; esac
		case $u in *[\ \"\']*) die "no spaces or quotes in the address" ;; esac
		i=$(echo "$n" | tr A-Z a-z | tr -cs 'a-z0-9\n' - | sed 's/^-*//; s/-*$//')
		[ -n "$i" ] || i=site-$(echo "$n" | cksum | cut -d ' ' -f 1)
		mkdir -p "$APPS" || exit 1
		f=$APPS/hyprminix-web-$i p=hyprminix-web
		if webapp_picture "$u" "$f.png"; then p=$f.png; else rm -f "$f.png"; fi
		cat > "$f.desktop" <<EOT
[Desktop Entry]
Type=Application
Name=$n
GenericName=Web App
Exec=$SELF webapp open $i
Icon=$p
Categories=Network;
X-HyprMinix-Address=$u
EOT
		echo "$n is in the launcher now (Super + Space, Programs)." ;;
	open)	f=$APPS/hyprminix-web-${2:?}.desktop
		u=$(sed -n 's/^X-HyprMinix-Address=//p' "$f") a=org.hyprminix.web.app-$2
		[ -n "$u" ] || die "no web app $2"
		if ctl clients | grep -q "class: $a\$"; then
			ctl dispatch focuswindow "^($a)\$" > /dev/null
		else exec $PKG/bin/web --app "$a" "$u"; fi ;;
	remove)	i=
		if [ -n "${2:-}" ]; then
			for f in $(webapps); do [ "$(webapp_name $f)" != "$2" ] || i=$f; done
			[ -n "$i" ] || die "no web app $2"
		else
			[ -n "$(webapps)" ] || { notify "Web apps" "There are none."; return 0; }
			i=$(for f in $(webapps); do echo "󰖟|$(webapp_name $f)|$f"; done | pick "Remove  ")
			[ -n "$i" ] || return 1
		fi
		n=$(webapp_name $i)
		rm -f "$APPS/hyprminix-web-$i.desktop" "$APPS/hyprminix-web-$i.png"
		if [ -t 1 ]; then echo "$n is gone."; else notify "$n is gone" "Its website is as before."; fi ;;
	*)	die "webapp add|remove" ;;
	esac
}
webapps() {	# their ids
	for f in "$APPS"/hyprminix-web-*.desktop; do
		[ -f "$f" ] && { f=${f##*/hyprminix-web-}; echo "${f%.desktop}"; }
	done
}
webapp_name() { sed -n 's/^Name=//p' "$APPS/hyprminix-web-$1.desktop"; }
# The website's own picture, if it has one in PNG: the one for telephones, or
# one its page names.
webapp_picture() {	# <address> <file>
	get="$PKG/bin/curl -fsSL -m 15 --max-filesize 2000000 --proto =http,https"
	o=$(echo "$1" | sed 's|^\([a-z]*://[^/?#]*\).*|\1|')
	h=$($get "$1" 2> /dev/null | tr '\n' ' ' | tr '<' '\n' | awk -v o="$o" -v u="$1" '
	function attr(name,  s) {
		if (!match(tolower($0), "[ \t]" name "[ ]*=[ ]*(\"[^\"]*\"|'"'[^']*'"')")) return ""
		s = substr($0, RSTART, RLENGTH); sub(/^[^=]*=[ ]*./, "", s)
		return substr(s, 1, length(s) - 1)
	}
	tolower($0) ~ /^link[ \t]/ {
		k = tolower(attr("rel")); h = attr("href"); z = attr("sizes") + 0
		if (k !~ /(^| )(apple-touch-icon|icon)/ || h == "" || h ~ /[.](svg|ico)/) next
		if (k ~ /apple/ && z == 0) z = 180
		if (z > 256) z = 1
		if (best == "" || z > size) { best = h; size = z }
	}
	END {
		if (best == "") exit
		if (best ~ /^\/\//) { sub(/:.*/, ":", o); print o best }
		else if (best ~ /^\//) print o best
		else if (best ~ /^https?:/) print best
		else { sub(/[?#].*/, "", u); if (u != o) sub(/[^\/]*$/, "", u); else u = u "/"; print u best }
	}')
	# The page wrote $h: one address, and no option for curl.
	for a in "$h" "$o/apple-touch-icon.png"; do
		case $a in *[\ \	]*) continue ;; http://*|https://*) ;; *) continue ;; esac
		$get -o "$2" "$a" 2> /dev/null || continue
		[ "$(file -b --mime-type "$2")" = image/png ] && return 0
	done
	return 1
}

# In a terminal; mpkg needs root.
# choose <text above the list>: fzf with lines "name<tab>what to show" on
# stdin; prints the chosen names.
choose() {
	FZF_DEFAULT_OPTS='' $PKG/bin/fzf --multi --delimiter='	' --with-nth=2.. \
	    --ansi --color=base16 --layout=reverse --height=100% --no-separator \
	    --info=inline-right --prompt='  ' --pointer='▌' --marker='+ ' \
	    --bind change:first \
	    --header="$1" --header-first --preview "$PKG/bin/mpkg info {1}" \
	    --preview-window='down,11,wrap,border-top' | cut -f 1
}
READY=${XDG_RUNTIME_DIR:-/tmp}/hyprminix-updates
software() {
	k="Tab: several   Return: go on   Esc: leave"
	case $1 in
	list)	pkg_info | less -K; return 9 ;;
	install) echo "Reading the list of packages ..."
		# What is not installed comes first.
		w=$(mpkg table | awk -F'\t' '{
			l = sprintf("%s\t%s \033[36m%-24s\033[0m%s", $1,
			    ($2 == "-" ? " " : "\033[32m✓\033[0m"), $1, $7)
			if ($2 == "-") print l; else have[n++] = l
		}
		END { for (i = 0; i < n; i++) print have[i] }' | choose "Install: type a name or what it is for.   $k")
		[ -n "$w" ] || return 9
		w=$(echo $w)	# one line, before the next uses it
		c="mpkg -q update; mpkg install $w" ;;
	remove)	# What others need goes with them; the desktop itself stays.
		t=$(mpkg table | awk -F'\t' '
			$2 != "-" && $6 == "" && $1 != "minix-desktop" && $1 != "mpkg" {
				printf "%s\t\033[36m%-26s\033[0m%s\n", $1, $1, $7
			}')
		[ -n "$t" ] || { echo "There is nothing to remove: all packages are part of the desktop."; return; }
		w=$(echo "$t" | choose "Remove.   $k")
		[ -n "$w" ] || return 9
		w=$(echo $w)
		c="mpkg remove $w && mpkg autoremove" ;;
	upgrade) w= c="mpkg update && mpkg upgrade"
		if upgraded; then restart_now; return 9; fi
		echo "Looking for updates ..."
		# A new release of the system brings its packages along.
		t=$(mpkg -q system check 2> /dev/null)
		if [ -n "$t" ]; then
			c="mpkg system upgrade"
			echo; echo "$t"; echo
			echo "This is a new release of the whole system.  It is used after a restart,"
			echo "which brings the programs up to date as well.  Your files and settings"
			echo "stay.  \"Go back to\" in the boot menu starts the present one again."
		else
			t=$(mpkg check) || return 1
			echo; echo "$t"
		fi
		case $t in *" -> "*) ;; *) software_done; return ;; esac ;;
	*)	die "software install|remove|upgrade|list" ;;
	esac
	case $w in *[!A-Za-z0-9._+\ -]*) echo "A strange name: $w"; return 1 ;; esac
	echo; echo "The password of root (the administrator) is needed."
	su root -c "PATH=\$PATH:$PKG/bin:$PKG/sbin; $c"
	rc=$?
	software_done
	[ $rc != 0 ] || ! upgraded || { restart_now; return 9; }
	return $rc
}
# Is there a new system that needs a restart?
upgraded() { [ "$(head -1 $PKG/var/db/mpkg/system/state 2> /dev/null)" = switched ]; }
restart_now() {
	echo; printf 'The new system is ready.  Restart the computer now? [y/N] '
	read x
	case $x in [yY]*) down -r; sleep 60 ;; esac
}
# The bar looks again.
software_done() { for p in $(running waybar); do kill -USR2 $p; done; }

about() {
	. /etc/os-release 2> /dev/null
	mem=$(awk '{ printf "%d of %d MB in use", ($2 - $3) * $1 / 1048576, $2 * $1 / 1048576 }' /proc/meminfo)
	a=$(printf '\033[36m') b=$(printf '\033[1m') z=$(printf '\033[0m')
	cat <<EOT

  $a   __ __                     __  ___ _        _
  $a  / // /__ __ ___   ____    /  |/  /(_)___   (_)__ __
  $a / _  // // // _ \\ / __/   / /|_/ // // _ \\ / / \\ \\ /
  $a/_//_/ \\_, // .__//_/     /_/  /_//_//_//_//_/ /_\\_\\
  $a      /___//_/$z

  ${b}System$z     ${PRETTY_NAME:-HyprMinix} on $(uname -s) $(uname -r) ($(uname -m))
  ${b}Processors$z $(sysctl -n hw.ncpuonline 2> /dev/null || sysctl -n hw.ncpu)
  ${b}Memory$z     $mem
  ${b}Up$z         $(uptime | sed 's/^.*up *//; s/, *[0-9]* user.*//')
  ${b}Desktop$z    Hyprland, theme $(title $(get theme))
  ${b}Packages$z   $(pkg_info 2> /dev/null | wc -l | tr -d ' ')
EOT
}

tools() {
	b=$(printf '\033[1;36m') z=$(printf '\033[0m')
	cat <<EOT | sed "s/{/$b/g; s/}/$z/g"

  {The shell (bash)}
  {Ctrl+R}       search the commands you typed before
  {Ctrl+T}       find a file and put its name into the command
  {Alt+C}        find a directory and go there
  {Up}, {Down}     commands that start like what you typed

  {Commands}
  {cd NAME}      also a part of the name of a directory you were in before
  {ls}, {lt}, {lsa}  files; as a tree; with the hidden ones
  {ff}           find a file, with a preview
  {bat FILE}     show a file with colors
  {rg TEXT}      search in all files here       {fd NAME}  find files by name
  {n}, {n FILE}    edit in Neovim
  {y}            the file manager (yazi)        {open}     a file or web address
  {btop}         processes and load             {lazygit}  git with a screen
  {g}, {gcm TEXT}  git; commit with a message

  {Neovim}       press {Space} and wait: it shows the commands
  {Space Space}  find a file      {Space /}  search     {Space e}   explorer
  {Space g g}    lazygit          {Ctrl+S}   save       {Space q q} quit

  {Files (yazi)} {arrows} go around     {Return} open    {Space}  choose
  {y} copy  {x} cut  {p} paste  {d} to the trash  {a} new  {r} rename  {~} help

  Your own additions: ~/.bashrc and ~/.config/nvim/init.lua
EOT
}

# The first steps, in a terminal; by itself at the very first start.
welcome() {
	a=$(printf '\033[36m') b=$(printf '\033[1m') z=$(printf '\033[0m')
	k=Super; [ "$(get mod)" = alt ] && k=Alt
	while :; do
		clear
		cat <<EOT

  ${b}Welcome to HyprMinix$z

  Everything here works with the keyboard.  ${b}Super$z is the Windows key.

  $a$k + Space$z          the menu: programs, settings, power off
  $a$k + K$z              all the keys
  $a$k + Return$z         a terminal
  $a$k + Shift + B$z      the web browser
  $a$k + Shift + F$z      your files
  $a$k + W$z              close the window
  $a$k + arrows$z         go to another window (with Shift: move it)
  $a$k + 1, 2, 3 ...$z    another workspace (with Shift: take the window along)
  $a$k + Ctrl + L$z       lock the screen

  ${b}To set up now$z, if you like:

   ${a}1$z  Keyboard layout: $(get keyboard)
   ${a}2$z  Theme: $(title $(get theme))
   ${a}3$z  Your own password, for the lock screen
   ${a}4$z  Update the software
   ${a}5$z  See the tools for the terminal

EOT
		printf "  A number, or Return to close: "
		read x || return 0
		case $x in
		1) menu keyboard ;;
		2) menu theme ;;
		3) echo; password ;;
		4) software upgrade; more ;;
		5) clear; tools; more ;;
		"") echo; echo "  This is in the menu too: Learn, First steps."; sleep 2; return 0 ;;
		esac
	done
}
more() { printf "\n  Press Return to go on "; read x; }
password() {
	u=$(id -un)
	echo "  First the password of root (the administrator), then the new"
	echo "  password for $u, twice: at least six characters, not only small"
	echo "  letters."
	echo
	if su root -c "passwd $u"; then echo; echo "  This password unlocks the screen from now on."
	else echo; echo "  Nothing was changed."; fi
	more
}

show() {
	case $1 in
	about|network|settings|tools) run "$SELF print $1" ;;
	*) die "show about|network|settings|tools" ;;
	esac
}
print() {
	case $1 in
	about) about ;;
	tools) tools ;;
	settings) for s in $(defaults | awk '{ print $1 }'); do echo "$s $(get $s)"; done ;;
	network) echo; ifconfig -a | awk '
		/^[a-z]/ { i = $1; sub(/:$/, "", i); next }
		i ~ /^lo/ { next }
		$1 == "status:" { print "  " i "  " $0 }
		$1 == "inet" { print "  " i "  address " $2 }'
		echo; echo "  Name servers"; awk '$1 == "nameserver" { print "  " $2 }' /etc/resolv.conf
		echo; echo "  Gateway"; route -n show 2> /dev/null | awk '$1 == "default" { print "  " $2 }' ;;
	esac
}

# --- the bar's modules -----------------------------------------------------

bar() {
	case ${1:-toggle} in
	toggle)	w=$(running waybar)
		if [ -n "$w" ]; then kill -USR1 $w; else start_bar; fi ;;
	network) ifconfig -a | awk '
		/^[a-z]/ { i = $1; sub(/:$/, "", i) }
		$1 == "inet" && i !~ /^lo/ && a == "" { a = i " " $2 }
		END {
			if (a != "") printf "{\"text\":\"󰈀\",\"tooltip\":\"%s\",\"class\":\"up\"}\n", a
			else print "{\"text\":\"󰈂\",\"tooltip\":\"No network\",\"class\":\"down\"}"
		}' ;;
	volume)	# goes on: a line every 10 seconds, or when nudge() says so
		trap 'again=1' USR1
		while again=; do
			v=$(level vol)
			if [ -z "$v" ]; then echo '{"text":""}'
			else
				t="Volume $(loud), on $(playing)"
				if muted vol; then i=󰝟 c=off; else i="$(icon $v) $v%" c=on; fi
				echo "{\"text\":\"$i\",\"tooltip\":\"$t (right click: mute)\",\"class\":\"$c\"}"
			fi || exit
			[ -n "$again" ] || { sleep 10 & wait $!; kill $! 2> /dev/null; }
		done ;;
	cpu)	f=${XDG_RUNTIME_DIR:-/tmp}/hyprminix-cpu
		new=$(sysctl -n kern.cp_time | awk -F'[=,]' '{ for (i = 2; i <= NF; i += 2) t += $i; print t, $NF + 0 }')
		read ot oi 2> /dev/null < $f || ot=0 oi=0
		echo "$new" > $f
		echo "$new $ot $oi $(cat /proc/meminfo)" | awk '{
			t = $1 - $3; p = t > 0 ? 100 - 100 * ($2 - $4) / t : 0
			printf "{\"text\":\"󰍛 %d%%\",\"tooltip\":\"Processor %d%%, memory %d of %d MB\"}\n",
			    p, p, ($6 - $7) * $5 / 1048576, $6 * $5 / 1048576
		}' ;;
	updates) # a fresh list of packages twice a day, what is newer in it now
		if upgraded; then
			echo '{"text":"󰜉","tooltip":"The new system is ready: click to restart","class":"ready"}'
			return
		fi
		[ "$(get updates)" = on ] || { rm -f "$READY"; echo '{"text":""}'; return; }
		l=${XDG_CACHE_HOME:-$HOME/.cache}/mpkg/pkg_summary.gz
		if [ -n "$(find "$l" -mmin -720 2> /dev/null)" ] ||
		    mpkg -q check > /dev/null 2>&1 || [ -f "$l" ]; then
			{ mpkg -q system check 2> /dev/null | sed 's/ [^ ]* -> / /'
			mpkg table 2> /dev/null | awk -F'\t' '$2 ~ /[uU]/ { print $1, $3 }'; } > "$READY.new"
			mv "$READY.new" "$READY"
		fi
		[ -f "$READY" ] || : > "$READY"
		awk '{ n++; if (n <= 12) t = t "\\n" $1 " " $2 }
		END {
			if (n == 0) { print "{\"text\":\"\"}"; exit }
			if (n > 12) t = t "\\n..."
			printf "{\"text\":\"󰚰 %d\",\"tooltip\":\"%d update%s ready, click to install:%s\",\"class\":\"ready\"}\n", n, n, (n == 1 ? "" : "s"), t
		}' "$READY" ;;
	esac
}

# --- set-up ----------------------------------------------------------------

# Called by start-hyprland before every start: the files the session needs,
# and programs' configurations that load the theme, where there is none yet.
first() {	# <file>, contents on stdin; only if there is no such file
	if [ -e "$1" ]; then cat > /dev/null
	else mkdir -p "${1%/*}" && cat > "$1"; fi
}
prepare() {
	umask 022
	mkdir -p "$H/themes" "$C" || exit 1
	[ -f "$H/settings" ] || { defaults > "$H/settings"; : > "$H/first-start"; }
	write_settings
	t=$(get theme)
	theme_dir "$t" > /dev/null || { t=hyprminix; put theme $t; }
	make_theme $t
	first "$HOME/.config/kitty/kitty.conf" <<EOT
# The theme's colors and font; your own settings after it.
include $C/kitty.conf
EOT
	first "$HOME/.config/foot/foot.ini" <<EOT
# The theme's colors and font; your own settings after it.
[main]
include=$C/foot.ini
EOT
	first "$HOME/.config/fnott/fnott.ini" <<EOT
# Notifications: the theme's colors and font; your own settings after it.
include=$C/fnott.ini
EOT
	# As minix-desktop 2.3 to 2.6 wrote it, without the player; not if changed.
	case $(cksum 2> /dev/null < "$HOME/.config/yazi/yazi.toml") in
	"2210300894 312"|"3202625873 392") rm -f "$HOME/.config/yazi/yazi.toml" ;;
	esac
	first "$HOME/.config/yazi/yazi.toml" <<'EOT'
# The file manager: programs to open files with (yazi-rs.github.io/docs).
[mgr]
ratio = [ 1, 3, 4 ]
linemode = "size"

[opener]
open = [
	{ run = "hyprminix open file %s1", desc = "Open", orphan = true, for = "unix" },
]
reveal = []

[open]
prepend_rules = [
	{ mime = "text/html", use = [ "open", "edit" ] },
	{ mime = "{audio,video}/*", use = [ "open" ] },
]

[plugin]
prepend_previewers = [
	{ mime = "application/pdf", run = "file" },
]
EOT
	[ -e "$HOME/.vim/vimrc" ] || first "$HOME/.vimrc" <<EOT
source \$VIMRUNTIME/defaults.vim
source $C/colors.vim
EOT
	# Neovim takes one of the two files.  The init.vim of minix-desktop 2.0
	# and 2.1 had this one line.
	v=$HOME/.config/nvim/init
	[ "$(cat "$v.vim" 2> /dev/null)" != "source $C/colors.vim" ] || rm -f "$v.vim"
	[ -e "$v.vim" ] || first "$v.lua" <<EOT
-- HyprMinix's set-up of Neovim; your own settings after it.
dofile('$D/nvim/init.lua')
EOT
	first "$HOME/.bashrc" <<EOT
# HyprMinix's set-up of the shell; your own settings after it.
. $D/shell/bashrc
EOT
	mkdir -p "$HOME/.config/btop/themes"
	ln -sf "$C/btop.theme" "$HOME/.config/btop/themes/hyprminix.theme"
	first "$HOME/.config/btop/btop.conf" <<'EOT'
color_theme = "hyprminix"
theme_background = True
update_ms = 2000
proc_sorting = "cpu lazy"
show_battery = False
check_temp = False
EOT
}

case "${1:-help}" in
help|-h|--help) usage ;;
prepare) prepare ;;
start)	start_wallpaper; start_bar; start_notifications; start_clipboard; start_idle
	[ ! -e "$H/first-start" ] || { rm -f "$H/first-start"; "$SELF" welcome; } ;;
welcome) if [ -t 0 ]; then welcome
	else exec $PKG/bin/foot --app-id=hyprminix --title=Welcome \
	    "$SELF" welcome > /tmp/welcome-$(id -un).log 2>&1; fi ;;
lock)	lock ;;
screenshot) screenshot "${2:-region}" ;;
clipboard) clipboard "${2:-}" ;;
color)	color ;;
emoji)	emoji ;;
screensaver) screensaver "${2:-}" ;;
webapp)	shift; webapp "$@" ;;
notifications)
	case "${2:-dismiss}" in
	dismiss) $PKG/bin/fnottctl dismiss ;;
	dismiss-all) $PKG/bin/fnottctl dismiss all ;;
	*) die "notifications dismiss|dismiss-all" ;;
	esac ;;
choose)	# for fnott: the actions of a notification
	$PKG/bin/fuzzel --config "$C/fuzzel.ini" --dmenu --only-match ;;
menu)	menu "${2:-root}" ;;
keys)	keys ;;
theme)	case "${2:-}" in
	"") get theme ;;
	list) themes ;;
	next) set_theme "$(after "$(get theme)" $(themes))" ;;
	set) set_theme "${3:?theme}" ;;
	*) set_theme "$2" ;;
	esac ;;
background)
	d=$(theme_dir "$(get theme)") || exit 1
	n=${2:-next}
	[ "$n" = next ] && n=$(($(get background) % $(wallpapers "$d") + 1))
	[ -f "$d/$n.png" ] || die "no wallpaper $n in this theme"
	put background "$n"; link_wallpaper "$d"
	session && start_wallpaper ;;
set)	[ $# = 1 ] && { print settings; exit; }
	[ $# = 3 ] || die "set NAME VALUE (hyprminix help)"
	case "$2 $3" in
	"mod super"|"mod alt"|"resolution auto") ;;
	"keyboard "*[!a-z:_-]*) die "no such layout: $3" ;;
	"keyboard "?*) awk -v l="${3%%:*}" '
		/^!/ { on = ($2 == "layout"); next } on && $1 == l { f = 1 }
		END { exit !f }' $PKG/share/X11/xkb/rules/evdev.lst ||
		    die "no such layout: $3" ;;
	"resolution "[1-9]*x[1-9]*)
		case $3 in *[!0-9x]*) die "no such size: $3" ;; esac ;;
	"theme "*) set_theme "$3"; exit ;;
	"lock never"|"lock "[1-9]|"lock "[1-9][0-9]|"lock "[1-9][0-9][0-9]|\
	"screensaver never"|"screensaver "[1-9]|"screensaver "[1-9][0-9]|"screensaver "[1-9][0-9][0-9])
		put "$2" "$3"; session && start_idle; exit ;;
	*) die "cannot set $2 to $3 (hyprminix help)" ;;
	esac
	put "$2" "$3"; write_settings
	session && ctl reload > /dev/null ;;
toggle)	case "${2:-}" in
	animations|gaps) ;;
	notifications)
		if [ "$(get notifications)" = on ]; then
			put notifications off
			notify "Notifications are off" "Nothing is shown until you turn them on again."
			sleep 2; $PKG/bin/fnottctl pause
		else
			put notifications on; $PKG/bin/fnottctl unpause
			notify "Notifications are on"
		fi
		exit ;;
	lock)	if [ "$(get lock)" = never ]; then put lock 5; else put lock never; fi
		start_idle; notify "Lock when idle: $(minutes $(get lock))"
		exit ;;
	updates) v=on; [ "$(get updates)" = on ] && v=off
		put updates $v; notify "Look for updates: $v"; software_done
		exit ;;
	*) die "toggle animations|gaps|notifications|lock|updates" ;;
	esac
	v=on; [ "$(get $2)" = on ] && v=off
	put $2 $v; write_settings
	session && ctl reload > /dev/null ;;
volume)	shift; volume "$@" ;;
bar)	bar "${2:-toggle}" ;;
open)	shift; open "$@" ;;
edit)	shift; open editor "$@" ;;
show)	show "${2:-about}" ;;
print)	print "${2:-about}" ;;
run)	shift; run "$SELF $*" ;;
software) software "${2:-}" ;;
close-all)
	for a in $(ctl clients | awk '/^Window / { print $2 }'); do
		ctl dispatch closewindow address:0x$a > /dev/null
	done ;;
*)	usage >&2; exit 1 ;;
esac
