# HyprMinix

**HyprMinix is MINIX 3 with a modern desktop:** the
[Hyprland](https://hyprland.org) Wayland compositor, a terminal, a web
browser and a package manager, on a microkernel that keeps drivers and
servers as isolated, restartable processes.

![The HyprMinix desktop](docs/hyprminix-desktop.png)

This repository is the distribution: the desktop session, its branding,
and how the downloadable image is built and tested. It builds on two
others, pinned here as submodules:

| Repository | What it is |
|---|---|
| [hyprminix/minix](https://github.com/hyprminix/minix) | the operating system: a fork of [MINIX 3](https://www.minix3.org), release 4.0.16, with amd64, kernel threads, shared mappings, a DRM-style display driver, evdev input, … |
| [hyprminix/minix-ports](https://github.com/hyprminix/minix-ports) | the ported software (Hyprland, Mesa, WebKit, kitty, toolchains, Rust, Go, …), the `mpkg` package manager and the package repository |
| hyprminix (this one) | the `minix-desktop` package (the session), the branding, the image |

> **Status:** a working desktop in QEMU on x86-64. Hyprland with
> animations and blur (Mesa llvmpipe), foot and kitty terminals, Waybar,
> WPE WebKit and NetSurf browsers, git, neovim, Python, Rust and Go
> programs, all installable with `mpkg`. Sound and video work, in the WebKit
> browser and in the player (mpv), in formats without patents: WebM with VP8,
> Ogg, FLAC, MP3, WAV. H.264, AAC, VP9, AV1 and Opus do not play.
> No real-hardware graphics yet.

---

## Quick start

You need an x86-64 computer with [QEMU](https://www.qemu.org/download/)
(`qemu-system-x86_64`), about 3.5 GB of free disk space and 2 GB of memory
for the virtual machine. On Linux, KVM makes it fast; tested on Linux
with KVM.

**1. Download and unpack the image** (about 330 MB; 3 GB unpacked):

```sh
V=hyprminix-4.0.16-amd64.img
curl -LO https://github.com/hyprminix/hyprminix/releases/download/v4.0.16/$V.xz
curl -LO https://github.com/hyprminix/hyprminix/releases/download/v4.0.16/$V.xz.sha256
sha256sum -c $V.xz.sha256          # macOS: shasum -a 256 -c $V.xz.sha256
xz -d $V.xz
```

**2. Boot it:**

```sh
qemu-system-x86_64 -machine pc -accel kvm -cpu max \
    -smp 4 -m 2048 -vga std \
    -global kvm-pit.lost_tick_policy=discard \
    -nic user,model=e1000 \
    -drive file=hyprminix-4.0.16-amd64.img,format=raw
```

At the first start, the system asks for a password for `root`, the
administrator. Then the desktop comes up by itself, about half a minute
after the boot menu.
Without KVM, use `-accel hvf` (macOS on Intel), `-accel whpx` (Windows)
or `-accel tcg` (anywhere, including Apple Silicon: slow, several
minutes to the desktop); these are untested. `-machine pc` (IDE disk)
and `-vga std` (the display MINIX drives) are required.

`-cpu max` gives the virtual machine all the features of your processor.
MINIX uses some of them to protect its kernel, and QEMU leaves those out
by default.

`-smp 4` gives the virtual machine four CPUs; MINIX uses up to eight. Do
not give it more than your computer has. The `-global` line only matters
for KVM on AMD processors, where it makes several CPUs work together
faster; leave it out with another `-accel`.

For sound, add a sound card. On Linux:

```sh
    -audiodev pipewire,id=snd -device intel-hda -device hda-output,audiodev=snd
```

`qemu-system-x86_64 -audiodev help` shows what your QEMU has instead of
`pipewire`: `pa`, `alsa`, `coreaudio` (macOS), `dsound` (Windows).
`hda-duplex` instead of `hda-output` also gives MINIX your microphone.

Click into the QEMU window to give it the mouse; **Ctrl+Alt+G** releases
it. If your host takes the Super (Windows) key for itself, click the menu
button at the left of the bar and choose *Setup*, *Use Alt instead of
Super for shortcuts*.

**3. Use it:** at the first start a window shows the first steps: the most
important keys, keyboard layout, theme, a password of your own, updates.

| Keys | Action |
|---|---|
| Super + Space | the menu: programs, screenshots, clipboard, emoji, appearance, setup, software, help, power |
| Super + K | all the keys (type to search) |
| Super + Return | terminal (kitty); + Alt: a lighter one (foot) |
| Super + Shift + B | web browser (cog, WPE WebKit); Ctrl+L address |
| Super + Shift + N | editor (Neovim) |
| Super + Shift + F | files (yazi), with previews; Return opens one, `~` shows its keys |
| Super + Shift + G / T | git (lazygit) / processes and load (btop) |
| Super + W | close the window |
| Super + F / T | full screen / floating |
| Super + arrows | move focus; + Shift: move the window |
| Super + 1..0 | workspace 1 to 10; + Shift: move the window there |
| Super + mouse drag | move (left button) / resize (right button) a window |
| Super + Ctrl + T | theme: nine, for the desktop, the terminals, btop and Neovim together |
| Super + Ctrl + L | lock the screen |
| Print, or Super + Shift + S | screenshot: draw a region or click a window; Ctrl + Print: the screen |
| Super + Print | copy the color of a point on the screen |
| Super + Ctrl + V | texts copied before, to copy one again |
| Super + Ctrl + E | find an emoji and copy it |
| Volume keys, or Super + Ctrl + up / down / M | louder, quieter, mute (also in the bar: wheel and right click) |
| Play, pause, stop, next and previous keys | for the player (mpv), also when it is not in front |
| Super + Ctrl + O | the next sound output: jacks, or a screen |
| Super + , | dismiss a notification; + Shift: all of them |
| Super + Escape | lock, log out, restart, power off |

The keys follow those of [Omarchy](https://omarchy.org). `hyprminix help`
lists what the menu does as commands. Your own settings go into
`~/.config/hypr/hyprland.conf`, own themes into
`~/.config/hyprminix/themes/`; upgrades leave both alone.

The terminals run `bash` with a prompt that shows the git branch (starship):

| In the terminal | Action |
|---|---|
| Ctrl + R | search the commands typed before |
| Ctrl + T / Alt + C | find a file for the command / a directory to go to |
| `cd part` | also goes to a directory you were in before, by a part of its name |
| `ls`, `lt`, `lsa` | files; as a tree; with the hidden ones (eza) |
| `ff`, `rg text`, `fd name` | find a file with a preview; search in files; find by name |
| `n`, `bat file`, `btop`, `lazygit` | edit; show with colors; processes; git |
| `y`, `open file` | file manager, and the shell goes where you went in it; a file or folder with its program |

`hyprminix show tools` shows this list. Neovim comes with the keys of
LazyVim, Omarchy's set-up: press Space and wait, and it shows the commands.
Everything is in the packages; it downloads nothing. Your own additions go
into `~/.bashrc` and `~/.config/nvim/init.lua`. MINIX has no job control:
Ctrl + Z, `fg` and `bg` do nothing.

After two minutes without a key or the mouse a screensaver starts, after
five the screen locks (*Setup* changes both). The password chosen at the first
start unlocks it, or that of the user `desk` if you give them one (as root:
`passwd desk`). Screenshots go into the clipboard and into `~/Pictures`.
What you copied before is kept until you log out.

In the terminal you are the user `desk`. `su` makes you root (it asks for
the password you chose).

**Sound:** *Setup*, *Sound* in the menu, or a click on the volume in the
bar, sets the volume, the microphone and where the sound goes. The system
remembers this when you shut it down. `playwave file.wav` plays a file,
`recwave` records one. A screen on HDMI or DisplayPort only plays if the
firmware set the graphics card up for it; this is not tested on real
hardware.

**More software:** *Software*, *Install* in the menu shows all packages.
Type a name or what it is for, mark several with Tab, press Return; root's
password is asked. *Remove* works the same way. A sign in the bar tells
when there are updates, and a click installs them. For this the desktop
gets the list of packages from GitHub twice a day; *Look for updates* in
the same menu turns that off.

**New releases of HyprMinix** are installed the same way, without a new
image: the click shows what there is, downloads only what changed (usually
some 20 to 150 MB) and asks for a restart. Your files and settings stay,
and a file in `/etc` that you changed is kept. If the new release does not
work for you, choose *Go back to HyprMinix ...* in the boot menu: it puts the
old system and its programs back. In a terminal: `mpkg system check`,
`upgrade`, `undo`, and `keep` to delete the old one and free its space.

**Web apps:** *Software*, *Add a web app* turns a website into a program
with its own window, in the launcher. They share the browser's logins,
which are kept in `~/.local/share/cog`.

The same with commands, from signed packages on GitHub (the network comes
up by DHCP at boot):

```sh
su                       # root
mpkg search editor       # what is there
mpkg install vim tig links python
mpkg upgrade             # newer versions of what is installed
mpkg system upgrade      # a new release of HyprMinix
mpkg help
poweroff                 # shut down (or Super + Escape)
```

The image file is the system's disk: changes stay. Add `,snapshot=on` to
the `-drive` option to discard them on exit instead.

Forgot the password? Choose *single user mode* in the boot menu, type
`passwd root`, then `exit`. Anyone who can use the boot menu can do this.

`start-hyprland stop` (as root) ends the session and gives the text
console back, `start-hyprland disable` keeps it from starting at boot.

---

## What you get

- **Desktop:** Hyprland 0.22 on wlroots, with Waybar, a menu for
  everything (fuzzel), nine themes, keyboard layouts, animations, a lock
  screen and screensaver, screenshots, clipboard history, notifications, a
  software menu and a first-steps window,
  through Mesa 24's llvmpipe (software OpenGL with an LLVM JIT). Weston 14
  is also available.
- **Applications:** foot and kitty terminals; WPE WebKit (cog) and
  NetSurf web browsers, links; Neovim, set up with
  highlighting, a file picker and git; yazi (files), swayimg
  (pictures), mpv (films and music) and the PDF viewer of WebKit; bash with starship, fzf, zoxide,
  eza, bat and btop; git, tig, lazygit, curl, vim, ripgrep, fd, Python 3.
- **Languages:** gcc 13 (C, C++20) cross toolchain; Rust (target
  `x86_64-unknown-minix`, std); Go (`GOOS=minix`). Programs in all three
  run on MINIX.
- **Packages:** `mpkg`, a package manager written in Rust: pkgsrc-format
  binary packages with dependencies, upgrades and removal, from a
  repository on GitHub Releases whose index is signed (ed25519).
- **The OS underneath:** a 64-bit (amd64) MINIX with kernel threads,
  thread-local storage, shared memory mappings, a DRM-style display
  driver, evdev input and Linux-style event interfaces (`epoll`,
  `eventfd`, `timerfd`, `signalfd`): see
  [hyprminix/minix](https://github.com/hyprminix/minix).

To programs the system is still MINIX: `uname -s` prints `Minix`, and
ports target `*-minix`. "HyprMinix" is the name of the distribution.

---

## Building it

All host-side work runs in the minix repository's Docker container
(`minix-dev`, Debian 12), so results do not depend on the host
distribution. amd64 only.

```sh
git clone --recursive https://github.com/hyprminix/hyprminix.git
cd hyprminix
minix/docker/dev.sh image          # one-time: the dev container
```

1. **The ports and their packages**, in `minix-ports/` (hours: a cross
   toolchain, then everything up to Hyprland, Mesa and WebKit): see its
   [README](https://github.com/hyprminix/minix-ports#readme).
   `build-port.sh` finds this repository's own recipes in `packages/`
   (`minix-ports/../packages`), so `minix-desktop` is built and packaged
   with the rest.
2. **The base image:** `./build-os.sh` builds the OS (minix's
   `build.sh`) and makes `build/amd64/hyprminix-base.img`: MINIX with
   `mpkg` preinstalled and this distribution's branding
   (`branding/brand.sh`, run by minix's image builder as its
   `DISTRO_HOOK`). `./build-os.sh image` only remakes the image.
3. **The desktop image:** `./run-hyprland.sh` installs the desktop into a
   copy of the base image (`mpkg install minix-desktop git curl vim` from
   the locally built, signed package repository) and boots it: screen on
   VNC `127.0.0.1:5901`, serial console in the terminal.
   `./run-hyprland.sh prepare` only makes it.
4. **The downloadable image:** `./release-image.sh` makes
   `build/amd64/release/hyprminix-<release>-amd64.img.xz` and its
   `.sha256`; `--publish` uploads them to this repository's release
   `v<release>` (it refuses unless all three repositories are committed
   and pushed and the submodules pin what was built).

Checkouts side by side (`minix/`, `minix-ports/` and `hyprminix/` in one
directory) work as well: the scripts use `../minix` and `../minix-ports`
when the submodules are not checked out (`paths.sh`).

### Tests

The gates boot the desktop image headless (minix's
`releasetools/x86_qemu.py`) and check it from inside and from screen
captures:

```sh
./test-desktop.sh         # autostart at boot, session as desk, kitty, foot, menu, themes, settings, web, disable
NOPREPARE=1 ./test-desktop-shell.sh   # wallpaper, Waybar, workspaces
NOPREPARE=1 ./test-desktop-tools.sh   # lock screen, screenshots, clipboard history, notifications, terminal tools, first steps, files, PDF, emoji, screensaver, sound, software menu, web apps, films and music
```

Logs and screen captures are `tests/last-*`.

### Reported security holes

`security/check.py` compares everything we ship (base system, packages, and
the Rust crates and Go modules in them) with public lists of security holes:
NVD, Debian, pkgsrc, OSV and CISA. It takes about ten seconds, downloads the
lists whole, and sends nothing about our versions. Run it before a release
and at least once a week. It reports only holes without a decision; the
decisions, with the reasons, are in `security/reviewed.txt`. Exit status 0
means nothing new, 1 something new, 2 that the check is not complete. A new
port needs an entry in `security/components.toml`.

## Layout

| Path | Contents |
|---|---|
| `desktop/` | the session: `start-hyprland`, `hyprminix` (menu, themes, settings), Hyprland's defaults and keys, themes, Waybar, the web start page, `/etc/rc.d/hyprland` |
| `packages/` | recipes for minix-ports' `build-port.sh` (`minix-desktop.sh`), with `descr/` and `scripts/` (install scripts) |
| `branding/brand.sh` | the name where users see it: boot menu, `/etc/os-release`, login banner, motd |
| `build-os.sh` | the branded base image |
| `run-hyprland.sh` | the desktop image; boot it |
| `release-image.sh` | the downloadable image |
| `security/` | the check for reported security holes |
| `test-*.sh`, `tests/` | gates |
| `minix/`, `minix-ports/` | submodules |

## Name

To programs the system is MINIX: `uname -s` prints `Minix`, ports target
`*-minix`, packages come from `packages-minix-<release>-<arch>`, and the
kernel and boot loader say MINIX. "HyprMinix" is the name of the
distribution: the boot menu, `/etc/os-release`, the login banner, the
motd and the desktop.

## License and credits

This repository: BSD 2-Clause (see [`LICENSE`](LICENSE)). MINIX 3 is © Vrije Universiteit Amsterdam and contributors, under a
BSD-style license. Ported software keeps its own license. HyprMinix
builds on the work of the MINIX 3 team and the Stichting MINIX Research
Foundation, and on Hyprland, wlroots, Mesa, WebKit and the other
projects it packages. The names of the emoji are Unicode's
([`desktop/emoji-LICENSE.txt`](desktop/emoji-LICENSE.txt)).
