#!/bin/sh
# test-desktop-tools.sh - gate for the desktop's lock screen, screenshots,
# clipboard history, notifications, the terminal's tools, Neovim and the first
# steps, the file manager, pictures, PDF, emoji, screensaver, sound, the
# player, the software menu and web apps: nine guests at the same time, each
# a snapshot of the desktop image (run-hyprland.sh prepare), with the keys
# and the mouse from here.  What is checked: tests/desktop/tools.sh.
#
#   ./test-desktop-tools.sh [lock] [idle] [tools] [term] [files] [soft] [pdf] [sound]
#                             [media]
#
# NOPREPARE=1 reuses the image, SMP=<n> virtual CPUs (default 4), BOOTDIR as
# for test-desktop.sh.  Logs and pictures: tests/last-tools-*.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/paths.sh"
IMG="$HERE/build/amd64/desktop/minix-desktop.img"
BOOTDIR=${BOOTDIR:-$OBJROOT/obj.docker.amd64/destdir.amd64/boot/minix/.temp}
[ -n "${NOPREPARE:-}" ] && [ -f "$IMG" ] || "$HERE/run-hyprland.sh" prepare
W="$HERE/build/amd64/test-tools"; O="$HERE/tests/last-tools"
mkdir -p "$W"; cp "$HERE/tests/desktop/tools.sh" "$W/"

# x86_qemu.py takes a third of a second for each: keep texts short.
keys() {	# <text>: one sendkey for each letter
	echo "$1" | sed 's/./&\n/g' | awk '
	$0 == "" { next } $0 == " " { $0 = "spc" } $0 == "/" { $0 = "slash" }
	$0 == ":" { $0 = "shift-semicolon" } $0 == ";" { $0 = "semicolon" }
	$0 == ">" { $0 = "shift-dot" } $0 == "$" { $0 = "shift-4" }
	$0 == "-" { $0 = "minus" } $0 == "." { $0 = "dot" }
	/^[A-Z_]$/ { $0 = $0 == "_" ? "shift-minus" : "shift-" tolower($0) }
	{ printf "%ssendkey %s", s, $0; s = "; " } END { print "; sendkey ret" }'
}
# The pointer: into a corner, then to a place (flat acceleration: 1:1).
# In small steps: QEMU's mouse holds about 500 pixels at a time.
to() {
	for i in 1 2 3 4 5; do printf 'mouse_move -300 -300; wait 100; '; done
	x=$1 y=$2
	while [ $x -gt 0 ] || [ $y -gt 0 ]; do
		dx=$((x > 100 ? 100 : x)) dy=$((y > 100 ? 100 : y))
		printf 'mouse_move %d %d; wait 100; ' $dx $dy
		x=$((x - dx)) y=$((y - dy))
	done
}
# For "soft": two packages that the image does not have, and one that it has.
NEW="links tig" UP=fyi
guest() {	# <mode>: rc in $W/<mode>.rc
	OK="TOOLS-$(echo $1 | tr a-z A-Z)-OK"
	rm -f "$O-$1.log" "$O-$1"-*.ppm; mkdir -p "$W/$1"; cp "$W/tools.sh" "$W/$1/"
	[ $1 != soft ] || python3 "$HERE/tests/desktop/softrepo.py" "$PORTS_DIR" \
	    "$W/soft" "$NEW" $UP "$HERE/desktop/themes/nord/1.png"
	[ $1 != pdf ] || python3 "$HERE/tests/desktop/mkpdf.py" "$W/pdf"
	[ $1 != media ] || cp "$HERE"/tests/desktop/media/* "$W/$1/"
	card=; [ $1 != sound ] || card="--sound none"
	[ $1 != media ] || card="--sound $O-media.wav"
	"$MINIX_DIR/releasetools/x86_qemu.py" $card --arch amd64 --image "$IMG" \
	    --bootdir "$BOOTDIR" --payload "$W/$1" --net --timeout 300 --mem 1024 \
	    --smp "${SMP:-4}" --cmd "sh /mnt/tools.sh $1" --expect "$OK" \
	    --expect HARNESS:DONE:0 --log "$O-$1.log" \
	    --input "lock=sendkey meta_l-ctrl-l" --input "wrong=$(keys falsch)" \
	    --input "right=$(keys geheim)" --input "term=sendkey meta_l-ret" \
	    --input "menu=sendkey meta_l-spc" --input "cancel=sendkey esc" \
	    --input "touch=$(keys 'touch /tmp/after')" \
	    --input "touch2=$(keys 'touch /tmp/dead')" \
	    --input "touch3=$(keys 'touch /tmp/open')" \
	    --input "shift=sendkey shift" --input "empty=sendkey ret" \
	    --input "shotlock=screendump $O-$1-lock.ppm" \
	    --input "shotdead=screendump $O-$1-dead.ppm" \
	    --input "screen=sendkey ctrl-print" --input "window=sendkey shift-print" \
	    --input "region=sendkey print" --input "region2=sendkey meta_l-shift-s" \
	    --input "click=$(to 500 400) mouse_button 1; wait 300; mouse_button 0" \
	    --input "drag=$(to 300 300) mouse_button 1; wait 300; mouse_move 100 50; mouse_move 100 50; wait 300; mouse_button 0" \
	    --input "shotnote=screendump $O-$1-note.ppm" \
	    --input "history=sendkey meta_l-ctrl-v" --input "eins=$(keys eins)" \
	    --input "shothist=screendump $O-$1-hist.ppm" \
	    --input "dismiss=sendkey meta_l-comma" \
	    --input "dismissall=sendkey meta_l-shift-comma" \
	    --input "shotwelcome=screendump $O-$1-welcome.ppm" \
	    --input "three=$(keys 3)" --input "own=$(keys Eigenes1)" \
	    --input "foot=sendkey meta_l-alt-ret" \
	    --input "shell=$(keys '. /tmp/a')" \
	    --input "ctrlr=sendkey ctrl-r" --input "findshell=$(keys mpa)" \
	    --input "zoxide=$(keys '. /tmp/c'); $(keys cd); $(keys 'cd fzf'); $(keys '. /tmp/b')" \
	    --input "ctrlt=sendkey e; sendkey c; sendkey h; sendkey o; sendkey spc; sendkey ctrl-t" \
	    --input "findkeys=$(keys keyb)" --input "toz=$(keys '>/tmp/z')" \
	    --input "lt=$(keys 'lt ..')" \
	    --input "shotshell=screendump $O-$1-shell.ppm" \
	    --input "ctrlz=sendkey ctrl-z" --input "editor=sendkey meta_l-shift-n" \
	    --input "shotnvim=screendump $O-$1-nvim.ppm" \
	    --input "newfile=sendkey n; wait 500; sendkey i; $(keys hallo); sendkey esc" \
	    --input "write=$(keys ':w /tmp/nv')" --input "quit=$(keys ':qa!' | sed 's/sendkey !/sendkey shift-1/')" \
	    --input "activity=sendkey meta_l-shift-t" --input "q=sendkey q" \
	    --input "shotbtop=screendump $O-$1-btop.ppm" \
	    --input "git=sendkey meta_l-shift-g" \
	    --input "files=sendkey meta_l-shift-f" --input "proj=sendkey down; wait 500; sendkey right" \
	    --input "copyfile=sendkey down; sendkey y; sendkey up; sendkey right; sendkey p" \
	    --input "trash=sendkey g; sendkey g; sendkey d; wait 800; sendkey y" \
	    --input "emoji=sendkey meta_l-ctrl-e" --input "rocket=$(keys rocket | sed 's/; sendkey ret$//')" \
	    --input "color=sendkey meta_l-print" --input "nudge=mouse_move 20 20" \
	    --input "software=sendkey meta_l-spc; wait 1500; $(keys software); wait 1500; sendkey ret" \
	    --input "findnew=$(keys "${NEW% *}" | sed 's/; sendkey ret$//')" --input "yes=$(keys y)" \
	    --input "secondnew=sendkey tab; wait 300; sendkey ctrl-u; wait 300; $(keys "${NEW#* }" | sed 's/; sendkey ret$//'); wait 800; sendkey tab" \
	    --input "tabs=sendkey tab; wait 300; sendkey tab" \
	    --input "n=sendkey n" --input "end=sendkey end" \
	    --input "smaller=sendkey ctrl-minus; wait 400; sendkey ctrl-minus; wait 400; sendkey ctrl-minus; wait 400; sendkey ctrl-minus" \
	    --input "first=sendkey home" --input "save=sendkey ctrl-s" \
	    --input "search=sendkey ctrl-f; wait 800; $(keys dritte)" \
	    --input "shotpdf=screendump $O-$1-pdf.ppm" \
	    --input "shotfind=screendump $O-$1-find.ppm" \
	    --input "shotsmile=screendump $O-$1-smile.ppm" \
	    --input "programs=sendkey meta_l-alt-spc" --input "wiki=$(keys wiki | sed 's/; sendkey ret$//')" \
	    --input "shotfiles=screendump $O-$1-files.ppm" \
	    --input "shotnew=screendump $O-$1-new.ppm" \
	    --input "shotprev=screendump $O-$1-prev.ppm" \
	    --input "shotview=screendump $O-$1-view.ppm" \
	    --input "shotgallery=screendump $O-$1-gallery.ppm" \
	    --input "shotemoji=screendump $O-$1-emoji.ppm" \
	    --input "shotsaver=screendump $O-$1-saver.ppm" \
	    --input "shotbar=screendump $O-$1-bar.ppm" \
	    --input "shotsoft=screendump $O-$1-soft.ppm" \
	    --input "shotfound=screendump $O-$1-found.ppm" \
	    --input "shotup=screendump $O-$1-up.ppm" \
	    --input "shotsys=screendump $O-$1-sys.ppm" \
	    --input "shotremove=screendump $O-$1-remove.ppm" \
	    --input "shotlaunch=screendump $O-$1-launch.ppm" \
	    --input "shotapp=screendump $O-$1-app.ppm" \
	    --input "up=sendkey volumeup" --input "down=sendkey volumedown" \
	    --input "mute=sendkey audiomute" --input "held=sendkey volumedown 3000" \
	    --input "clickfilm=$(to 500 600)mouse_button 1; wait 200; mouse_button 0" \
	    --input "shotweb=screendump $O-$1-web.ppm" \
	    --input "play=sendkey audioplay" --input "stop=sendkey audiostop" \
	    --input "videos=sendkey g; sendkey g; wait 300; $(keys /vid); wait 500; sendkey right" \
	    --input "shotp1=screendump $O-$1-1.ppm" --input "shotp2=screendump $O-$1-2.ppm" \
	    --input "shotp3=screendump $O-$1-3.ppm" --input "shotp4=screendump $O-$1-4.ppm" \
	    --input "superup=sendkey meta_l-ctrl-up" --input "superdown=sendkey meta_l-ctrl-down" \
	    --input "superm=sendkey meta_l-ctrl-m" --input "mute2=sendkey ret" \
	    --input "locknow=sendkey meta_l-ctrl-l" --input "unlock=$(keys geheim)" \
	    --input "shotvol=screendump $O-$1-vol.ppm" \
	    --input "shotmute=screendump $O-$1-mute.ppm" \
	    --input "shotsound=screendump $O-$1-menu.ppm" \
	    --input "shottheme=screendump $O-$1-theme.ppm" > /dev/null
}
[ $# -gt 0 ] || set -- lock idle tools term files soft pdf sound media
rc=0 p=
for m; do guest $m & p="$p $!"; done
for q in $p; do wait $q || rc=1; done
for m; do grep -a '^TOOLS' "$O-$m.log" | tr -d '\r'; done
# Behind the lock nothing of the session may be seen.
if [ -f "$O-lock-dead.ppm" ]; then
	python3 - "$O-lock-dead.ppm" <<'PY' && echo "TOOLS: ok   lock program gone: an empty screen" || { echo "TOOLS: FAIL lock program gone: something is on the screen"; rc=1; }
import sys
px = open(sys.argv[1], 'rb').read().split(b'\n', 3)[3]
n = len(px) // 3
same = sum(1 for i in range(0, n * 3, 3) if px[i:i + 3] == px[-3:])
sys.exit(not (same > 0.998 * n and px[-3] < 100))	# the pointer may stay
PY
fi
# The player's picture moves, and stands still when paused; the tone is clean.
if [ -f "$O-media-4.ppm" ]; then
	python3 "$HERE/tests/desktop/media.py" "$MINIX_DIR" "$O-media" || rc=1
fi
exit $rc
