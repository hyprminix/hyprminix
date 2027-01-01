#!/bin/sh
# web [--app ID] [address] - the cog browser (WPE WebKit) for the Hyprland
# session.  --app: the name of the window and, on the bus, of the program
# (hyprminix webapp).  Logins are kept, in ~/.local/share/cog.  Without an address it opens the desktop's start page
# (/usr/pkg/share/minix-desktop/start.html; Ctrl+L brings it back with the
# current address).  Log: /tmp/web-<user>.log.
unset LD_LIBRARY_PATH	# would beat the ports' RPATH
# Mesa's software rasterizer: /dev/drm0 has no GL of its own.
LIBGL_ALWAYS_SOFTWARE=1; export LIBGL_ALWAYS_SOFTWARE
COG_START_PAGE=${COG_START_PAGE:-file:///usr/pkg/share/minix-desktop/start.html}
export COG_START_PAGE
mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/cog"	# it does not do that
app=
[ "${1:-}" != --app ] || { app=--gapplication-app-id=$2; shift 2; }
exec /usr/pkg/bin/cog -P wl $app --cookie-jar=sqlite "${1:-$COG_START_PAGE}" >> /tmp/web-$(id -un).log 2>&1
