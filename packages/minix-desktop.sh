# minix-desktop: the Hyprland session of the HyprMinix desktop image, as a
# package (files from desktop/): start-hyprland, hyprminix (menu, themes,
# settings), web (cog), the screensaver, and in share/minix-desktop the Hyprland defaults and
# keys, themes, templates, bar, desktop entries and start page; and
# /etc/rc.d/hyprland (from share/examples/rc.d;
# +INSTALL copies it, adds hyprland=YES to /etc/rc.conf and makes the
# desktop user "desk").  DEPENDS:
# the compositor and every program the session's key bindings start.
# run-hyprland.sh builds the desktop image by installing this package.
LOCAL=yes
LOCAL_SRC=$RECIPE_DIR
VERSION=2.7
COMMENT="HyprMinix desktop: Hyprland session with a menu, themes and a web browser"
HOMEPAGE=https://github.com/hyprminix/hyprminix
LICENSE=2-clause-bsd
CATEGORIES="meta-pkgs wayland"
DEPENDS="hyprland kitty foot fuzzel waybar swaybg netsurf cog
 jetbrains-mono-nerd x11-compose dbus fnott fyi swaylock swayidle grim
 slurp wl-clipboard bash starship zoxide eza bat fzf fd ripgrep btop neovim
 mini-nvim git lazygit yazi swayimg mpv noto-color-emoji curl mpkg"
port_configure() { :; }
port_build() {
	"$TARGET-gcc" --sysroot="$SYSROOT" -O2 -Wall -o "$BUILD/hyprminix-saver" \
	    "$LOCAL_SRC/../desktop/saver.c"
}
port_install() {
	D=$RECIPE_DIR/..	# this repository (the recipe is in packages/)
	_d="$DESTDIR$PREFIX"
	_s="$_d/share/minix-desktop"
	mkdir -p "$_d/bin" "$_s/hypr" "$_s/templates" "$_s/applications" \
	    "$_s/icons/hicolor/scalable/apps" \
	    "$_d/share/examples/rc.d"
	install -m 755 "$D/desktop/start-hyprland.sh" "$_d/bin/start-hyprland"
	install -m 755 "$D/desktop/hyprminix.sh" "$_d/bin/hyprminix"
	install -m 755 "$D/desktop/web.sh" "$_d/bin/web"
	mkdir -p "$_d/libexec"
	install -m 755 "$BUILD/hyprminix-saver" "$_d/libexec/"
	install -m 644 "$D/desktop/waybar.json" "$D/desktop/waybar.css" \
	    "$D/desktop/start.html" "$D/desktop/emoji.txt" "$D/desktop/emoji-LICENSE.txt" "$D/desktop/logo.txt" \
	    "$_s/"
	install -m 644 "$D"/desktop/hypr/*.conf "$_s/hypr/"
	install -m 644 "$D"/desktop/templates/* "$_s/templates/"
	mkdir -p "$_s/shell" "$_s/nvim"
	install -m 644 "$D"/desktop/shell/* "$_s/shell/"
	install -m 644 "$D"/desktop/nvim/init.lua "$_s/nvim/"
	install -m 644 "$D"/desktop/applications/*.desktop "$_s/applications/"
	install -m 644 "$D/desktop/icons/index.theme" "$_s/icons/hicolor/"
	install -m 644 "$D"/desktop/icons/*.svg "$_s/icons/hicolor/scalable/apps/"
	for _t in "$D"/desktop/themes/*/; do
		_n=$(basename "$_t")
		mkdir -p "$_s/themes/$_n"
		install -m 644 "$_t"/colors "$_t"/*.png "$_s/themes/$_n/"
	done
	# Where sessions with a configuration from before 2.0 look.
	ln -sf themes/hyprminix/1.png "$_s/wallpaper-minix.png"
	ln -sf themes/hyprminix/2.png "$_s/wallpaper.png"
	install -m 555 "$D/desktop/rc.d-hyprland" "$_d/share/examples/rc.d/hyprland"
}
