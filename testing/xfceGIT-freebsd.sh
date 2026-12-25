#!/bin/sh
# for FreeBSD: XFCE GIT BUILD/UPDATE SCRIPT
# Requires: git and sudo or doas (init installs everything else)
###################################################################################
# init, update, update-all and build log all of their output to $LOG
###################################################################################
#
# ONE-OFF SOURCE CHANGES
# If a package does not build because of a temporary problem upstream, change its
# source by hand:
#
#	cd ~/Development/Xfce.git/<package>
#	(edit the source)
#	xfceGIT-freebsd.sh build -n <package>	# -n: build what is on disk, do not fetch
#	git checkout -- <file>			# undo the edit afterwards
#
# Undo the edit before the next update. If upstream has changed the same file in the
# meantime, git will not overwrite the edit, and the update of that package fails.
#
###################################################################################
#
# Last updated:
#	Dec 24, 2026 FreeBSD version of the Arch script xfceGIT-archlinux.sh
#
# Differences from the Arch version:
#	- plain /bin/sh, installs to /usr/local, dependencies from pkg
#	- meson options follow the FreeBSD ports, where those differ from the default
#	- not built, as they do not work on FreeBSD:
#		xfwl4                 needs libseat/udev; not in ports
#		thunar-volman         needs libgudev 238; ports has 237
#		xfce4-cpufreq-plugin  reads Linux /proc and /sys
#		xfce4-sensors-plugin  reads Linux /proc and /sys

# Lists here are plain words separated by spaces, and are split on purpose:
# shellcheck disable=SC2086,SC2329,SC2015

PREFIX="/usr/local"
SOURCE_DIR="$HOME/Development/Xfce.git"
LOG="$HOME/Development/$(date +%s).xfcegit.log"
GIT_URL="https://gitlab.xfce.org"
FETCH_JOBS=8			# simultaneous git fetches

if command -v sudo >/dev/null; then SUDO=sudo; else SUDO=doas; fi

###################################################################################
# PACKAGE TABLE
#
#   pkg <group> <name> [meson options] [FreeBSD dependencies]
#
# - ORDER MATTERS: packages are always built from top to bottom
# - <group> is the gitlab group: xfce panel-plugins thunar-plugins apps bindings
# - dependencies are port origins, or package names for ports with several flavors
# - to add a package, add a line; it is cloned the next time it is needed
#
# sh has no arrays, so a table row becomes three variables, for example:
#   GROUP_xfce4_panel  OPTS_xfce4_panel  DEPS_xfce4_panel

PKGS=""

# varname <package> : turn a package name into one that is valid in a variable name
varname () { echo "$1" | tr '-' '_'; }

# pkg_add <group> <name> <options> <dependencies> : store a table row in variables
pkg_add () {
	PKGS="$PKGS $2"
	eval "GROUP_$(varname "$2")=\$1 OPTS_$(varname "$2")=\$3 DEPS_$(varname "$2")=\$4"
}

# pkg <group> <name> [meson options] [dependencies] : add a row to the package table
pkg () { pkg_add "$1" "$2" "${3-}" "${4-}"; }

# get <GROUP|OPTS|DEPS> <package> : print one field of a table row
get () { eval "echo \"\$$1_$(varname "$2")\""; }

# needed by everything
BASE_DEPS="git glib devel/meson devel/pkgconf devel/gettext-tools devel/gettext-runtime
	gobject-introspection lang/vala lang/python3 x11-toolkits/gtk30
	textproc/gsed devel/gmake textproc/libxslt textproc/docbook-xml textproc/docbook-xsl
	devel/desktop-file-utils devel/dbus devel/xdg-user-dirs misc/hicolor-icon-theme x11/xorg"

# --- core
pkg xfce xfce4-dev-tools      ""  "shells/bash"
pkg xfce libxfce4util
pkg xfce xfconf
# b_lundef: it uses environ, which on FreeBSD is not in a library but in the startup
# code of each program, so the linker must not insist on finding it
pkg xfce libxfce4ui           "-Dvendor-info=FreeBSD -Db_lundef=false"  "x11/startup-notification devel/libgtop graphics/libepoxy"
pkg xfce garcon
pkg xfce exo                  ""  "devel/autoconf devel/automake devel/libtool textproc/gtk-doc"
pkg xfce libxfce4windowing    ""  "x11-toolkits/libwnck3 sysutils/libdisplay-info graphics/wayland graphics/wayland-protocols"
# without xsession-prefix the login session file goes to /usr/share/xsessions
pkg xfce xfce4-session        "-Dxsession-prefix=$PREFIX"  "x11/iceauth x11/xrdb sysutils/polkit sysutils/consolekit2"
pkg xfce xfce4-panel          ""  "x11-toolkits/gtk-layer-shell devel/libdbusmenu"
pkg xfce thunar               ""  "devel/libnotify filesystems/gvfs graphics/gexiv2 graphics/libexif devel/pcre2"
pkg xfce xfce4-settings       "-Dsound-settings=true"  "x11/libxklavier audio/libcanberra x11-drivers/xf86-input-libinput graphics/colord misc/hwdata"
pkg xfce xfwm4                ""  "x11/libXpresent x11/libXres"
pkg xfce xfdesktop            ""  "textproc/libyaml multimedia/gstreamer1 x11-toolkits/gstreamer1-plugins-gtk"
pkg xfce xfce4-appfinder
pkg xfce tumbler              ""  "graphics/gdk-pixbuf2 multimedia/ffmpegthumbnailer print/freetype2 devel/libgsf graphics/libopenraw graphics/poppler-glib textproc/libgepub"
pkg xfce xfce4-power-manager  ""  "sysutils/upower"

# --- panel plugins
pkg panel-plugins xfce4-clipman-plugin      ""  "graphics/libqrencode"
pkg panel-plugins xfce4-docklike-plugin
pkg panel-plugins xfce4-eyes-plugin
pkg panel-plugins xfce4-genmon-plugin
pkg panel-plugins xfce4-mailwatch-plugin    ""  "security/gnutls"
pkg panel-plugins xfce4-mpc-plugin          ""  "audio/libmpd"
pkg panel-plugins xfce4-netload-plugin
pkg panel-plugins xfce4-notes-plugin        ""  "x11-toolkits/gtksourceview4"
pkg panel-plugins xfce4-places-plugin
pkg panel-plugins xfce4-pulseaudio-plugin   ""  "audio/pulseaudio x11/keybinder-gtk3 audio/pavucontrol"
pkg panel-plugins xfce4-systemload-plugin
pkg panel-plugins xfce4-timer-plugin
pkg panel-plugins xfce4-weather-plugin      ""  "devel/json-c devel/libsoup3 textproc/libxml2"
pkg panel-plugins xfce4-whiskermenu-plugin  ""  "sysutils/accountsservice"
pkg panel-plugins xfce4-xkb-plugin          ""  "graphics/librsvg2-rust"

# --- thunar plugins
# shares and disk-usage are not in ports, so are the least tested on FreeBSD
pkg thunar-plugins thunar-archive-plugin
pkg thunar-plugins thunar-media-tags-plugin  ""  "audio/taglib"
pkg thunar-plugins thunar-shares-plugin
pkg thunar-plugins thunar-vcs-plugin         ""  "devel/subversion devel/apr1"
pkg thunar-plugins thunar-disk-usage-plugin

# --- apps
pkg apps catfish               ""  "devel/py-pygobject devel/py-dbus misc/py-pexpect"
pkg apps gigolo
pkg apps mousepad              ""  "textproc/gspell"
pkg apps parole                ""  "devel/dbus-glib multimedia/gstreamer1-plugins multimedia/gstreamer1-plugins-good"
pkg apps ristretto
pkg apps xfburn                "-Dgudev=disabled"  "devel/libburn devel/libisofs textproc/itstool sysutils/cdrdao"
pkg apps xfce4-dict
pkg apps xfce4-notifyd         ""  "sqlite3 audio/libcanberra-gtk3"
pkg apps xfce4-panel-profiles  ""  "sysutils/py-psutil"
pkg apps xfce4-screenshooter   ""  "misc/help2man"
# FreeBSD has no systemd, and the consolekit code does not compile at present. Only a
# setuid helper may check passwords; see post_install for the rest of the PAM setup.
pkg apps xfce4-screensaver     "-Dsession-manager=none -Dauthentication-scheme=helper -Dpasswd-helper=$PREFIX/bin/pam_helper"  "security/pam_helper"
pkg apps xfce4-terminal        ""  "x11-toolkits/vte3"
pkg apps xfce4-taskmanager
pkg apps xfce4-volumed-pulse
pkg apps xfdashboard           ""  "x11-toolkits/gtk40"
pkg apps xfmpc

# --- bindings (none at present)

# Names of the binary packages that install the same files as this script
PKG_CONFLICTS="xfce4-dev-tools libxfce4util xfce4-conf libxfce4menu garcon libexo
	libxfce4windowing xfce4-session xfce4-panel thunar xfce4-settings xfce4-wm
	xfce4-desktop xfce4-appfinder xfce4-tumbler xfce4-power-manager
	xfce4-clipman-plugin xfce4-docklike-plugin xfce4-eyes-plugin xfce4-genmon-plugin
	xfce4-mailwatch-plugin xfce4-mpc-plugin xfce4-netload-plugin xfce4-notes-plugin
	xfce4-places-plugin xfce4-pulseaudio-plugin xfce4-systemload-plugin
	xfce4-timer-plugin xfce4-weather-plugin xfce4-whiskermenu-plugin xfce4-xkb-plugin
	thunar-archive-plugin thunar-media-tags-plugin thunar-vcs-plugin catfish gigolo
	mousepad parole ristretto xfburn xfce4-dict-plugin xfce4-notifyd
	xfce4-panel-profiles xfce4-screenshooter-plugin xfce4-screensaver xfce4-terminal
	xfce4-taskmanager xfce4-volumed-pulse xfce4-dashboard xfmpc"

###################################################################################
# helpers

# die <message> : print an error and stop
die () { echo "Error: $*" >&2; exit 1; }

# banner <text> : print a heading that stands out in the build output
banner () {
	printf '\n\n%s\n%s\n%s\n' \
		"================================================================" "$*" \
		"================================================================"
}

# in_list <word> <list> : true if the word is in the space-separated list
in_list () {
	case " $2 " in
		*" $1 "*)	return 0 ;;
	esac
	return 1
}

# count [word]... : print how many words there are
count () { echo $#; }

# logged <command> [args] : run a command, copying all of its output to $LOG.
# Output goes through a pipe, so tools leave out colours and progress bars and the
# log is plain text. sudo asks for passwords on the terminal, not in the log.
logged () {
	export PYTHONUNBUFFERED=1	# show meson output as it happens
	(
		trap 'echo "Interrupted."; exit 130' INT TERM
		echo "$(date '+%F %T')  $CMDLINE"
		"$@"
		rc=$?
		echo "$(date '+%F %T')  finished, exit status $rc"
		echo $rc > "$TMP/exit_status"
	) 2>&1 | tee -i -a "$LOG"	# -i: outlive Ctrl-C, to log how it ended
	echo "Log: $LOG"
	# no file means that the command gave up early
	[ -f "$TMP/exit_status" ] || return 1
	return "$(cat "$TMP/exit_status")"
}

# pgit <package> <git arguments> : run git inside a package's source tree
pgit () { gitpkg=$1; shift; git -C "$SOURCE_DIR/$gitpkg" "$@"; }

# have <package> : true if its source has been cloned
have () { [ -d "$SOURCE_DIR/$1/.git" ]; }

# built <package> : print the last commit successfully built. It is kept in the repo's
# .git/config as xfcegit.built: a commit id, or "none" if cloned but not built yet.
built () { pgit "$1" config --get xfcegit.built; }

# pending <package> : true if there are commits that have not been built yet
pending () {
	last=$(built "$1") && [ "$last" != "$(pgit "$1" rev-parse HEAD)" ]
}

# only_translations <package> : true if everything since the last build is confined to
# po/. Going by files, not commit titles, is reliable; if git cannot tell (never built),
# the answer is no.
only_translations () {
	pgit "$1" diff --quiet "$(built "$1")" HEAD -- . ':(exclude)po' 2>/dev/null
}

# select_pkgs [name|group]... : fill SELECTED with the packages asked for, always in
# table (= build) order. No arguments selects everything.
select_pkgs () {
	SELECTED=$PKGS
	[ $# -eq 0 ] && return
	wanted=""
	for arg in "$@"; do
		arg=${arg%/}; arg=${arg%.git}; hit=""
		for p in $PKGS; do
			if [ "$p" = "$arg" ] || [ "$(get GROUP "$p")" = "$arg" ]; then
				wanted="$wanted $p"; hit=1
			fi
		done
		if [ -z "$hit" ]; then
			echo "Unknown package or group: $arg" >&2
			for p in $PKGS; do
				case $p in *"$arg"*) echo "  did you mean: $p" >&2 ;; esac
			done
			exit 1
		fi
	done
	SELECTED=""
	for p in $PKGS; do
		if in_list "$p" "$wanted"; then SELECTED="$SELECTED $p"; fi
	done
}

# failed <package> <reason> : record a failure, for the summary at the end
failed () {
	FAILED="$FAILED $1"
	echo "    $1 ($2)" >> "$TMP/failed"
}

# warn_conflicts : warn about Xfce packages installed by pkg. Both they and this script
# install to /usr/local, so the two must not mix.
warn_conflicts () {
	command pkg query '%n' | sort > "$TMP/installed"
	printf '%s\n' $PKG_CONFLICTS | sort > "$TMP/ours"
	found=$(comm -12 "$TMP/installed" "$TMP/ours" | xargs)
	[ -z "$found" ] && return
	echo "WARNING: these Xfce packages are installed by pkg. This script overwrites"
	echo "their files, and the next \"pkg upgrade\" would overwrite them back:"
	echo "    $found"
	echo "Remove them with \"pkg delete\", or hold them back with \"pkg lock\"."
}

###################################################################################
# fetching

# sync_pkg <package> : clone its source if missing, otherwise fast-forward to upstream
sync_pkg () {
	if ! have "$1"; then
		git clone --progress -c xfcegit.built=none \
			"$GIT_URL/$(get GROUP "$1")/$1.git" "$SOURCE_DIR/$1" || return
		echo "cloned" > "$TMP/$1.result"
		return
	fi
	old=$(pgit "$1" rev-parse HEAD) || return
	# tree not cloned by this script: assume what is there is installed
	built "$1" >/dev/null || pgit "$1" config xfcegit.built "$old"
	pgit "$1" fetch --progress && pgit "$1" merge --quiet --ff-only '@{u}' || return
	new=$(pgit "$1" rev-list --count "$old..HEAD")
	if [ "$new" -gt 0 ]; then echo "$new new commit(s)"; else echo "up to date"; fi > "$TMP/$1.result"
}

# progress <package> : print the latest progress git reported, such as "Receiving 45%"
progress () {
	tr '\r' '\n' < "$TMP/$1.out" |
		sed -n 's/^\(remote: \)\{0,1\}\([A-Z][a-z]*\) [a-z]*: *\([0-9]*%\).*/\2 \3/p' | tail -n 1
}

# sync_all <package>... : run sync_pkg in parallel, reporting each package as it finishes
# and what is still running every 5 seconds. Failures are added to FAILED.
sync_all () {
	export GIT_TERMINAL_PROMPT=0
	# give up on a connection that has all but stalled for a minute
	export GIT_HTTP_LOW_SPEED_LIMIT=100 GIT_HTTP_LOW_SPEED_TIME=60
	total=$# finished=0 active="" last=$(date +%s)
	echo "Fetching $total package(s), $FETCH_JOBS at a time..."
	while [ $# -gt 0 ] || [ -n "$active" ]; do
		while [ $# -gt 0 ] && [ "$(count $active)" -lt "$FETCH_JOBS" ]; do
			( sync_pkg "$1" >"$TMP/$1.out" 2>&1 </dev/null; echo $? >"$TMP/$1.rc" ) &
			active="$active $1"
			shift
		done
		sleep 0.2
		still=""
		for p in $active; do
			if [ ! -s "$TMP/$p.rc" ]; then still="$still $p"; continue; fi
			last=$(date +%s)
			finished=$((finished + 1))
			if [ "$(cat "$TMP/$p.rc")" = 0 ]; then
				echo "[$finished/$total] $p: $(cat "$TMP/$p.result")"
			else
				failed "$p" git
				echo "[$finished/$total] $p: FAILED"
				tr '\r' '\n' < "$TMP/$p.out" | grep -v '[0-9]%' | sed 's/^/    /'
			fi
		done
		active=$still
		if [ -n "$active" ] && [ $(( $(date +%s) - last )) -ge 5 ]; then
			last=$(date +%s)
			echo "    $(date +%T) still running:"
			for p in $active; do echo "        $p $(progress "$p")"; done
		fi
	done
}

###################################################################################
# building

# build_meson <package> : configure, compile and install the package in the current
# directory with meson, then clean up unless --keep was given
build_meson () {
	name=$1
	# given as an option too, as meson only reads the variable the first time
	set -- --prefix="$PREFIX" --pkg-config-path="$PKG_CONFIG_PATH"
	[ -f build/meson-private/coredata.dat ] && set -- "$@" --reconfigure
	# shellcheck disable=SC2046
	meson setup build "$@" $(get OPTS "$name") &&
	meson compile -C build &&
	$SUDO meson install --no-rebuild -C build || return
	[ -z "$KEEP" ] && meson compile --clean -C build
	return 0
}

# build_autotools : the same with autotools, for packages without a meson build. Only exo
# still needs this.
build_autotools () {
	# the previous "sudo gmake install" may have left files owned by root
	if [ -f Makefile ] && [ -z "$KEEP" ]; then $SUDO gmake clean; fi
	MAKE=gmake ./autogen.sh --prefix="$PREFIX" &&
	gmake -j"$(sysctl -n hw.ncpu)" &&
	$SUDO gmake install
}

# patch_source <file> <sed script> : change a source file, for this build only
patch_source () {
	git diff --quiet -- "$1" || return 0	# you are working on it: leave it alone
	PATCHED="$PATCHED $1"
	gsed -i "$2" "$1"
}

# patch_pkg <package> : make the source changes that FreeBSD needs, before building
patch_pkg () {
	case $1 in
		thunar)
			# this hides the functions that only the BSDs have, such as
			# setgroupent; it is for strptime, which FreeBSD never hides
			patch_source thunar/meson.build "/-D_XOPEN_SOURCE=700/d"
			patch_source plugins/thunar-sbr/meson.build "/-D_XOPEN_SOURCE=700/d" ;;
		xfce4-dict)
			# IPPROTO_TCP is in this header, which netdb.h does not include here
			patch_source lib/common.c \
				's/^#include <netdb.h>/#include <netinet\/in.h>\n&/' ;;
		xfce4-netload-plugin)
			# isfinite is a function in libm here, which it does not link to
			patch_source panel-plugin/meson.build \
				"s/^\( *\)glib,$/\1glib, cc.find_library('m'),/" ;;
		xfce4-systemload-plugin)
			# looks for /proc/net/dev first, and aborts if there is none
			patch_source panel-plugin/network.cc \
				's/if (read_netload_proc (&bytes\[1\]) != 0)//' ;;
	esac
}

# post_install <package> : fix up what was just installed, for packages that would not
# work without it
post_install () {
	case $1 in
		catfish)
			fix_python "$PREFIX/bin/catfish" ;;
		xfce4-screensaver)
			fix_python "$PREFIX/libexec/xfce4-screensaver-configure.py" &&
			# without this PAM service the screen locks but cannot be unlocked
			if [ ! -f "$PREFIX/etc/pam.d/xfce4-screensaver" ]; then
				printf 'auth\t\tinclude\t\tsystem\naccount\t\tinclude\t\tsystem\n' |
					$SUDO tee "$PREFIX/etc/pam.d/xfce4-screensaver" >/dev/null
			fi ;;
	esac
}

# fix_python <file> : correct the path to python in an installed script, which starts with
# #!/usr/bin/python3 but needs /usr/local/bin
fix_python () { $SUDO gsed -i "1s|^#!/usr/bin/python3|#!$PREFIX/bin/python3|" "$1"; }

# update_submodules : fetch the git submodules of the package in the current directory.
# If fetching one is cut short, git can leave it empty, and from then on take it for up
# to date. So do not rely on "git submodule update": look for the files.
update_submodules () {
	echo "Updating submodules..."
	git submodule --quiet sync
	git submodule update --init --progress
	rc=$?
	for name in $(git config -f .gitmodules --name-only --get-regexp '\.path$'); do
		path=$(git config -f .gitmodules "$name")
		name=${name#submodule.}; name=${name%.path}
		[ -n "$(ls "$path")" ] && continue
		echo "Submodule $path is empty, repairing it"
		git submodule update --init --force --progress -- "$path"
		[ -n "$(ls "$path")" ] && continue
		git submodule deinit --force -- "$path"
		rm -rf ".git/modules/${name:?}"
		git submodule update --init --progress -- "$path"
		[ -n "$(ls "$path")" ] || { echo "ERROR: could not fetch submodule $path"; return 1; }
	done
	[ $rc -eq 0 ] || git submodule update --init --progress
}

# build_pkg <package> : build and install one package, whichever build system it uses
build_pkg () (		# subshell, so that cd and the environment stay local
	banner "$1"
	cd "$SOURCE_DIR/$1" || exit
	PATCHED=""
	trap '[ -z "$PATCHED" ] || git checkout --quiet -- $PATCHED' EXIT
	trap 'exit 130' INT TERM
	# Xfce installs its pkg-config files in lib/pkgconfig, but FreeBSD looks for them
	# in libdata/pkgconfig. Without this, packages do not find the ones built before.
	export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
	# For libraries that do not use pkg-config. As in the ports, -isystem and not
	# -I: it is searched last, so that older headers already installed in
	# /usr/local are not picked up ahead of the ones being built.
	export CPPFLAGS="-isystem $PREFIX/include" LDFLAGS="-L$PREFIX/lib"
	if [ -f .gitmodules ]; then update_submodules || exit; fi
	patch_pkg "$1"
	if [ -f meson.build ]; then build_meson "$1"; else build_autotools; fi &&
		post_install "$1"
)

# build_all <package>... : build packages in the order given, and record which succeeded
# and which failed
build_all () {
	for pkgname in "$@"; do
		start=$(date +%s)
		if build_pkg "$pkgname"; then
			pgit "$pkgname" config xfcegit.built "$(pgit "$pkgname" rev-parse HEAD)"
			echo "    $pkgname ($(( $(date +%s) - start ))s)" >> "$TMP/done"
		else
			failed "$pkgname" build
			echo "### $pkgname: BUILD FAILED"
		fi
	done
}

###################################################################################
# commands

# install_deps : install missing dependencies only: "pkg install" would also upgrade the
# ones that are already there. Not logged, as pkg may hold back its question if output
# is piped.
install_deps () {
	command pkg query '%o' > "$TMP/present"
	command pkg query '%n' >> "$TMP/present"
	missing=""
	for dep in $BASE_DEPS $(for p in $PKGS; do get DEPS "$p"; done); do
		grep -qxF "$dep" "$TMP/present" || missing="$missing $dep"
	done
	if [ -z "$missing" ]; then
		echo "All dependencies are installed."
		return
	fi
	$SUDO pkg install $missing || die "could not install dependencies"
}

# cmd_init : the "init" action, clone the source of every package
cmd_init () {
	warn_conflicts
	sync_all $PKGS
	[ -n "$FAILED" ] && die "could not fetch:$FAILED"
	echo "System initialized. Now run with update-all parameter."
}

# cmd_update <changed|all> [package...] : the "update", "update-all" and "build" actions.
# Fetch, work out what to build, build it and print a summary.
cmd_update () {
	mode=$1
	shift
	select_pkgs "$@"
	warn_conflicts
	[ -z "$NOPULL" ] && sync_all $SELECTED

	queue="" skipped=""
	for p in $SELECTED; do
		if in_list "$p" "$FAILED"; then continue; fi
		if ! have "$p"; then
			echo "### $p: not cloned"; failed "$p" git; continue
		fi
		if [ "$mode" != all ]; then
			pending "$p" || continue
			if [ -z "$TRANSLATIONS" ] && only_translations "$p"; then
				skipped="$skipped $p"; continue
			fi
		fi
		queue="$queue $p"
	done

	[ -n "$skipped" ] &&
		echo "Skipped, only translations changed ($(count $skipped)):$skipped"
	echo "To build ($(count $queue)):$queue"
	build_all $queue

	banner "Summary"
	touch "$TMP/done" "$TMP/failed"
	echo "Built: $(( $(wc -l < "$TMP/done") ))"
	cat "$TMP/done"
	if [ -s "$TMP/failed" ]; then
		echo "FAILED: $(( $(wc -l < "$TMP/failed") ))"
		cat "$TMP/failed"
		echo "Failed packages are retried by the next update."
	fi
	[ -s "$TMP/done" ] && echo "Done. Log out and back in again."
	[ ! -s "$TMP/failed" ]
}

# version <package> : print the version number given in the package's build files
version () {
	if [ -f "$SOURCE_DIR/$1/meson.build" ]; then
		# the first "version : 'x'" that is not meson_version or similar
		sed -nE "s/(^|.*[[:space:],(])version[[:space:]]*:[[:space:]]*'([^']+)'.*/\2/p" \
			"$SOURCE_DIR/$1/meson.build" | head -n 1
	else
		sed -n 's/^XDT_VERSION_INIT(\[\([^]]*\)\][, ]*\[\([^]]*\)\].*/\1-\2/p' \
			"$SOURCE_DIR/$1/configure.ac"
	fi
}

# cmd_info [package...] : the "info" action, list versions and what needs building
cmd_info () {
	select_pkgs "$@"
	group=""
	for p in $SELECTED; do
		if [ "$(get GROUP "$p")" != "$group" ]; then
			group=$(get GROUP "$p"); echo "$group"
		fi
		if ! have "$p"; then
			printf '  %-26s not cloned\n' "$p"; continue
		fi
		state=""
		if pending "$p"; then
			state="needs build"
			only_translations "$p" && state="translations only"
		fi
		printf '  %-26s %-14s %-10s %s\n' "$p" "$(version "$p")" \
			"$(pgit "$p" rev-parse --short HEAD)" "$state"
	done
}

# cmd_log [LINES] [today] [package...] : the "log" action, show recent commits
cmd_log () {
	num=10 since="" names=""
	for arg in "$@"; do
		case $arg in
			today)		since="--since=midnight" ;;
			*[!0-9]*)	names="$names $arg" ;;
			*)		num=$arg ;;
		esac
	done
	select_pkgs $names
	for p in $SELECTED; do
		have "$p" || continue
		echo "========== $p =========="
		pgit "$p" --no-pager log --graph --date=short --format='%h%x09%ad  %s' \
			--invert-grep --grep='^I18n' -n "$num" ${since:+"$since"}
		echo
	done 2>&1 | less -F
}

# usage : print the help text
usage () {
	cat <<-EOF
	ToZ's Xfce from git script, FreeBSD version

	Usage: ${0##*/} <action> [options] [PACKAGE...]

	   init                  initialize the build environment MUST BE RUN FIRST!!!
	   update [PACKAGE...]   fetch, then build packages with changes, other than those
	                         where only translations changed (see -t)
	   update-all            fetch, then build all packages regardless of changes
	   build PACKAGE...      fetch, then build the named packages regardless of changes
	   info [PACKAGE...]     list current package versions
	   log [LINES] [today] [PACKAGE...]
	                         display non-translation git commits, LINES per package

	Option for update:
	   -t, --translations    also build packages where only translations changed

	Options for update, update-all and build:
	   -n, --no-pull         build the source as it is on disk, without fetching
	   -k, --keep            keep build files, so that the next build is incremental

	PACKAGE is a package name or a whole group:
	   $(for p in $PKGS; do get GROUP "$p"; done | sort -u | xargs)
	Packages are always built in dependency order, whatever order they are given in.

	All output of init, update, update-all and build is also saved to
	   ${LOG%/*}/<time>.xfcegit.log

	Examples:
	   ${0##*/} build thunar xfce4-panel
	   ${0##*/} build -n xfwm4
	   ${0##*/} update panel-plugins
	EOF
}

###################################################################################

NOPULL="" KEEP="" TRANSLATIONS=""
SELECTED="" FAILED="" ARGS=""

CMDLINE="${0##*/} $*"
for arg in "$@"; do
	case $arg in
		-n|--no-pull)	NOPULL=1 ;;
		-k|--keep)	KEEP=1 ;;
		-t|--translations) TRANSLATIONS=1 ;;
		-h|--help)	usage; exit 0 ;;
		-*)		die "unknown option: $arg" ;;
		*)		ARGS="$ARGS $arg" ;;
	esac
done
set -- $ARGS
action=${1-}
[ $# -gt 0 ] && shift

mkdir -p "$SOURCE_DIR" && cd "$SOURCE_DIR" || die "cannot use $SOURCE_DIR"
TMP=$(mktemp -d) || die "cannot create a temporary directory"
trap 'rm -rf "$TMP"' EXIT
trap 'exit 130' INT TERM

case $action in
	init)		install_deps; logged cmd_init ;;
	update)		logged cmd_update changed "$@" ;;
	update-all)	logged cmd_update all "$@" ;;
	build)		[ $# -gt 0 ] || die "build needs at least one package name"
			logged cmd_update all "$@" ;;
	info)		cmd_info "$@" ;;
	log)		cmd_log "$@" ;;
	"")		usage ;;
	*)		die "unknown action: $action (run ${0##*/} without arguments for help)" ;;
esac
exit
