# minix-desktop: the Hyprland session of the HyprMinix desktop image, as a
# package (files from desktop/): start-hyprland, web (cog), power-menu (the
# bar's Power button), the start page, wallpapers and Waybar configuration
# in share/minix-desktop, and /etc/rc.d/hyprland (from share/examples/rc.d;
# +INSTALL copies it, adds hyprland=YES to /etc/rc.conf and makes the
# desktop user "desk").  DEPENDS:
# the compositor and every program the session's key bindings start.
# run-hyprland.sh builds the desktop image by installing this package.
LOCAL=yes
LOCAL_SRC=$RECIPE_DIR
VERSION=1.6
COMMENT="HyprMinix desktop: Hyprland session with Waybar, kitty and a web browser"
HOMEPAGE=https://github.com/hyprminix/hyprminix
LICENSE=2-clause-bsd
CATEGORIES="meta-pkgs wayland"
DEPENDS="hyprland kitty foot waybar swaybg netsurf cog"
port_configure() { :; }
port_build() { :; }
port_install() {
	D=$RECIPE_DIR/..	# this repository (the recipe is in packages/)
	_d="$DESTDIR$PREFIX"
	mkdir -p "$_d/bin" "$_d/share/minix-desktop" "$_d/share/examples/rc.d"
	install -m 755 "$D/desktop/start-hyprland.sh" "$_d/bin/start-hyprland"
	install -m 755 "$D/desktop/web.sh" "$_d/bin/web"
	install -m 755 "$D/desktop/power-menu.sh" "$_d/bin/power-menu"
	install -m 644 "$D/desktop/wallpaper.png" "$D/desktop/wallpaper-minix.png" \
	    "$D/desktop/waybar.json" "$D/desktop/waybar.css" \
	    "$D/desktop/start.html" "$_d/share/minix-desktop/"
	install -m 555 "$D/desktop/rc.d-hyprland" "$_d/share/examples/rc.d/hyprland"
}
