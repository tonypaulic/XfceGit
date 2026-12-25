#!/bin/bash
# for Arch: XFCE GIT BUILD/UPDATE SCRIPT
# Requires: git meson (init installs these along with everything else)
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
#	xfceGIT-archlinux.sh build -n <package>	# -n: build what is on disk, do not fetch
#	git checkout -- <file>			# undo the edit afterwards
#
# Undo the edit before the next update. If upstream has changed the same file in the
# meantime, git will not overwrite the edit, and the update of that package fails.
#
###################################################################################
#
# Last updated:
#	Jul 16, 2025 (migration to meson)
#	Sep 13, 2025 (sound-settings enabled)
#	Feb 18, 2026 (xfdashboard migration to meson and fix build)
#		(it needed clutter and cogl from the AUR until it moved to gtk4)
#	Jul 01, 2026 added xfce-wayland-protocols and xfwl4
#	Oct 12, 2026 (adapt for wayland changes)
#	Nov 22, 2026 convert xfce4-dev-tools to meson builds
#	Nov 24, 2026 add 2 thunar plugins (vcs & disk-usage)
#	Dec 24, 2026 single package table, build named packages, parallel fetch,
#		track the last commit successfully built, stop on build errors,
#		update ignores translation-only changes unless -t is given,
#		log all output automatically (replaces "screen -L")

PREFIX="/usr"			# meson default is /usr/local
SOURCE_DIR="$HOME/Development/Xfce.git"
LOG="$HOME/Development/$(date +%s).xfcegit.log"
GIT_URL="https://gitlab.xfce.org"
FETCH_JOBS=8			# simultaneous git fetches

###################################################################################
# PACKAGE TABLE
#
#   pkg <group> <name> [meson options] [Arch dependencies]
#
# - ORDER MATTERS: packages are always built from top to bottom
# - <group> is the gitlab group: xfce panel-plugins thunar-plugins apps bindings
# - to add a package, add a line; it is cloned the next time it is needed

declare -a PKGS
declare -A GROUP OPTS DEPS

# pkg <group> <name> [meson options] [dependencies] : add a row to the package table
pkg () { PKGS+=("$2"); GROUP[$2]=$1; OPTS[$2]=${3-}; DEPS[$2]=${4-}; }

# needed by everything
BASE_DEPS="base-devel git meson xorg xorg-xinit pipewire libxslt docbook-xsl libxmu
	xdg-user-dirs hicolor-icon-theme desktop-file-utils vim"

# --- core
pkg xfce xfce4-dev-tools
pkg xfce libxfce4util         ""  "gtk-doc gobject-introspection"
pkg xfce xfconf               ""  "glib2-devel vala"
pkg xfce libxfce4ui           ""  "gtk3 startup-notification libgtop libgudev glade wayland wayland-protocols"
pkg xfce garcon
pkg xfce exo
pkg xfce libxfce4windowing    ""  "libwnck3 libdisplay-info wlr-protocols"
pkg xfce xfce4-session        ""  "polkit xorg-iceauth"
pkg xfce xfce4-panel          ""  "gtk-layer-shell libdbusmenu-gtk3"
pkg xfce thunar               ""  "libnotify gexiv2 pcre2"
pkg xfce xfce4-settings       "-Dsound-settings=true"  "libxklavier libcanberra xf86-input-libinput colord"
pkg xfce xfwm4                ""  "libxpresent"
pkg xfce xfdesktop            ""  "libyaml gst-plugin-gtk"
pkg xfce xfce4-appfinder
pkg xfce tumbler              ""  "gdk-pixbuf2 ffmpegthumbnailer freetype2 libgsf libopenraw poppler-glib libgepub"
pkg xfce thunar-volman
pkg xfce xfce4-power-manager  "--sbindir=/usr/bin"  "upower"
pkg xfce xfwl4                "-Duse-system-gettext=true"  "rust seatd libinput libdrm mesa pixman"

# --- panel plugins
pkg panel-plugins xfce4-clipman-plugin      ""  "qrencode"
pkg panel-plugins xfce4-cpufreq-plugin
pkg panel-plugins xfce4-docklike-plugin
pkg panel-plugins xfce4-eyes-plugin
pkg panel-plugins xfce4-genmon-plugin
pkg panel-plugins xfce4-mailwatch-plugin    ""  "gnutls"
pkg panel-plugins xfce4-mpc-plugin          ""  "libmpd"
pkg panel-plugins xfce4-netload-plugin
pkg panel-plugins xfce4-notes-plugin        ""  "gtksourceview4"
pkg panel-plugins xfce4-places-plugin
pkg panel-plugins xfce4-pulseaudio-plugin   ""  "libkeybinder3 pavucontrol"
pkg panel-plugins xfce4-sensors-plugin
pkg panel-plugins xfce4-systemload-plugin
pkg panel-plugins xfce4-timer-plugin
pkg panel-plugins xfce4-weather-plugin      ""  "json-c libsoup3 libxml2"
pkg panel-plugins xfce4-whiskermenu-plugin  ""  "cmake accountsservice"
pkg panel-plugins xfce4-xkb-plugin          ""  "librsvg"

# --- thunar plugins
# samba setup: http://goodies.xfce.org/projects/thunar-plugins/thunar-shares-plugin
pkg thunar-plugins thunar-archive-plugin
pkg thunar-plugins thunar-media-tags-plugin  ""  "taglib"
pkg thunar-plugins thunar-shares-plugin
pkg thunar-plugins thunar-vcs-plugin         ""  "subversion"
pkg thunar-plugins thunar-disk-usage-plugin

# --- apps
pkg apps catfish               ""  "zeitgeist python-gobject python-dbus python-pexpect"
pkg apps gigolo
pkg apps mousepad              ""  "gspell"
pkg apps parole                ""  "dbus-glib gst-plugins-base"
pkg apps ristretto             ""  "libexif"
pkg apps xfburn                ""  "libburn libisofs"
pkg apps xfce4-dict
pkg apps xfce4-notifyd         ""  "sqlite"
pkg apps xfce4-panel-profiles  ""  "python-psutil"
pkg apps xfce4-screenshooter   ""  "help2man"
pkg apps xfce4-screensaver     ""  "libxrandr libxss xmlto"
pkg apps xfce4-terminal        ""  "vte3"
pkg apps xfce4-taskmanager
pkg apps xfce4-volumed-pulse
pkg apps xfdashboard           ""  "gtk4"
pkg apps xfmpc

# --- bindings (none at present)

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

# logged <command> [args] : run a command, copying all of its output to $LOG.
# Output goes through a pipe, so tools leave out colours and progress bars and the
# log is plain text. sudo asks for passwords on the terminal, not in the log.
logged () {
	local rc
	export PYTHONUNBUFFERED=1	# show meson output as it happens
	(
		trap 'echo "Interrupted."; exit 130' INT TERM
		echo "$(date '+%F %T')  $CMDLINE"
		"$@"
		rc=$?
		echo "$(date '+%F %T')  finished, exit status $rc"
		exit $rc
	) 2>&1 | tee -i -a "$LOG"	# -i: outlive Ctrl-C, to log how it ended
	rc=${PIPESTATUS[0]}
	echo "Log: $LOG"
	return "$rc"
}

# pgit <package> <git arguments> : run git inside a package's source tree
pgit () { local p=$1; shift; git -C "$SOURCE_DIR/$p" "$@"; }

# have <package> : true if its source has been cloned
have () { [[ -d $SOURCE_DIR/$1/.git ]]; }

# built <package> : print the last commit successfully built. It is kept in the repo's
# .git/config as xfcegit.built: a commit id, or "none" if cloned but not built yet.
built () { pgit "$1" config --get xfcegit.built; }

# pending <package> : true if there are commits that have not been built yet
pending () {
	local b
	b=$(built "$1") && [[ $b != "$(pgit "$1" rev-parse HEAD)" ]]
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
	local arg p hit
	local -A want
	for arg in "$@"; do
		arg=${arg%/}; arg=${arg%.git}; hit=
		for p in "${PKGS[@]}"; do
			[[ $p == "$arg" || ${GROUP[$p]} == "$arg" ]] && want[$p]=1 hit=1
		done
		if [[ -z $hit ]]; then
			echo "Unknown package or group: $arg" >&2
			[[ -n $arg ]] && printf '%s\n' "${PKGS[@]}" | grep -F -- "$arg" |
				sed 's/^/  did you mean: /' >&2
			exit 1
		fi
	done
	SELECTED=()
	for p in "${PKGS[@]}"; do
		[[ $# -eq 0 || -n ${want[$p]-} ]] && SELECTED+=("$p")
	done
}

###################################################################################
# fetching

# sync_pkg <package> : clone its source if missing, otherwise fast-forward to upstream
sync_pkg () {
	local p=$1 old new
	if ! have "$p"; then
		git clone --progress -c xfcegit.built=none \
			"$GIT_URL/${GROUP[$p]}/$p.git" "$SOURCE_DIR/$p" || return
		echo "cloned" > "$TMP/$p.result"
		return
	fi
	old=$(pgit "$p" rev-parse HEAD) || return
	# tree from an older version of this script: assume what is there is installed
	built "$p" >/dev/null || pgit "$p" config xfcegit.built "$old"
	pgit "$p" fetch --progress && pgit "$p" merge --quiet --ff-only '@{u}' || return
	new=$(pgit "$p" rev-list --count "$old..HEAD")
	if (( new )); then echo "$new new commit(s)"; else echo "up to date"; fi > "$TMP/$p.result"
}

# progress <package> : print the latest progress git reported, such as "Receiving 45%"
progress () {
	tr '\r' '\n' < "$TMP/$1.out" |
		sed -n 's/^\(remote: \)\{0,1\}\([A-Z][a-z]*\) [a-z]*: *\([0-9]*%\).*/\2 \3/p' | tail -n 1
}

# sync_all <package>... : run sync_pkg in parallel, reporting each package as it finishes
# and what is still running every 5 seconds. Failures are added to FAILED.
sync_all () {
	local p total=$# count=0 last=$SECONDS active=() still=()
	export GIT_TERMINAL_PROMPT=0
	# give up on a connection that has all but stalled for a minute
	export GIT_HTTP_LOW_SPEED_LIMIT=100 GIT_HTTP_LOW_SPEED_TIME=60
	echo "Fetching $total package(s), $FETCH_JOBS at a time..."
	while (( $# || ${#active[@]} )); do
		while (( $# && ${#active[@]} < FETCH_JOBS )); do
			( sync_pkg "$1" >"$TMP/$1.out" 2>&1 </dev/null; echo $? >"$TMP/$1.rc" ) &
			active+=("$1")
			shift
		done
		sleep 0.2
		still=()
		for p in "${active[@]}"; do
			if [[ ! -s $TMP/$p.rc ]]; then still+=("$p"); continue; fi
			last=$SECONDS
			(( ++count ))
			if [[ $(<"$TMP/$p.rc") == 0 ]]; then
				echo "[$count/$total] $p: $(<"$TMP/$p.result")"
			else
				FAILED[$p]="git"
				echo "[$count/$total] $p: FAILED"
				tr '\r' '\n' < "$TMP/$p.out" | grep -v '[0-9]%' | sed 's/^/    /'
			fi
		done
		active=("${still[@]}")
		if (( SECONDS - last >= 5 && ${#active[@]} )); then
			last=$SECONDS
			echo "    $(date +%T) still running:"
			for p in "${active[@]}"; do echo "        $p $(progress "$p")"; done
		fi
	done
}

###################################################################################
# building

# build_meson <package> : configure, compile and install the package in the current
# directory with meson, then clean up unless --keep was given
build_meson () {
	local p=$1 opts reconf=()
	read -ra opts <<< "${OPTS[$p]}"
	[[ -f build/meson-private/coredata.dat ]] && reconf=(--reconfigure)
	meson setup "${reconf[@]}" build --prefix="$PREFIX" "${opts[@]}" &&
	meson compile -C build &&
	sudo meson install --no-rebuild -C build || return
	[[ $KEEP ]] && return
	case $p in
		xfwl4)	rm -rf build ;;		# cargo output is large and survives --clean
		*)	meson compile --clean -C build ;;
	esac
	return 0
}

# build_autotools : the same with autotools, for packages without a meson build. Only exo
# still needs this.
build_autotools () {
	# the previous "sudo make install" may have left files owned by root
	if [[ -f Makefile && ! $KEEP ]]; then sudo make clean; fi
	./autogen.sh --prefix="$PREFIX" &&
	make -j"$(nproc)" &&
	sudo make install
}

# update_submodules : fetch the git submodules of the package in the current directory.
# If fetching one is cut short, git can leave it empty, and from then on take it for up
# to date. So do not rely on "git submodule update": look for the files.
update_submodules () {
	local name path rc skip='' sub=(git submodule)
	# this one is only a fallback for the Arch package of the same name
	if pkg-config --exists wlr-protocols; then
		skip=protocols/wlr-protocols
		sub=(git -c "submodule.$skip.update=none" submodule)
	fi

	echo "Updating submodules..."
	git submodule --quiet sync
	"${sub[@]}" update --init --progress
	rc=$?
	for name in $(git config -f .gitmodules --name-only --get-regexp '\.path$'); do
		path=$(git config -f .gitmodules "$name")
		name=${name#submodule.}; name=${name%.path}
		[[ $name == "$skip" || $(ls "$path") ]] && continue
		echo "Submodule $path is empty, repairing it"
		"${sub[@]}" update --init --force --progress -- "$path"
		[[ $(ls "$path") ]] && continue
		git submodule deinit --force -- "$path"
		rm -rf ".git/modules/${name:?}"
		"${sub[@]}" update --init --progress -- "$path"
		[[ $(ls "$path") ]] || { echo "ERROR: could not fetch submodule $path"; return 1; }
	done
	(( rc == 0 )) || "${sub[@]}" update --init --progress
}

# build_pkg <package> : build and install one package, whichever build system it uses
build_pkg () (		# subshell, so that cd stays local
	banner "$1"
	cd "$SOURCE_DIR/$1" || exit
	if [[ -f .gitmodules ]]; then update_submodules || exit; fi
	if [[ -f meson.build ]]; then build_meson "$1"; else build_autotools; fi
)

# build_all <package>... : build packages in the order given, and record which succeeded
# and which failed
build_all () {
	local p start
	for p in "$@"; do
		start=$SECONDS
		if build_pkg "$p"; then
			pgit "$p" config xfcegit.built "$(pgit "$p" rev-parse HEAD)"
			DONE+=("$p ($(( SECONDS - start ))s)")
		else
			FAILED[$p]="build"
			echo "### $p: BUILD FAILED"
		fi
	done
}

# refresh_caches : let the desktop know about new icons and .desktop files. Package
# managers do this after installing something, but nobody does it for this script, and
# with an outdated cache the new icons do not show.
refresh_caches () {
	banner "Refreshing the icon and application caches"
	sudo gtk-update-icon-cache -q -t -f "$PREFIX/share/icons/hicolor"
	sudo update-desktop-database -q "$PREFIX/share/applications"
}

###################################################################################
# commands

# install_deps : install the dependencies of all packages. Not logged, so that pacman shows
# its questions and progress bars as usual; it keeps its own log in /var/log/pacman.log.
install_deps () {
	local deps
	read -d '' -ra deps <<< "$BASE_DEPS ${DEPS[*]}"
	sudo pacman -S --needed "${deps[@]}" || die "could not install dependencies"
}

# cmd_init : the "init" action, clone the source of every package
cmd_init () {
	sync_all "${PKGS[@]}"
	(( ${#FAILED[@]} )) && die "could not fetch: ${!FAILED[*]}"
	echo "System initialized. Now run with update-all parameter."
}

# cmd_update <changed|all> [package...] : the "update", "update-all" and "build" actions.
# Fetch, work out what to build, build it and print a summary.
cmd_update () {
	local mode=$1 p queue=() skipped=()
	shift
	select_pkgs "$@"
	[[ $NOPULL ]] || sync_all "${SELECTED[@]}"

	for p in "${SELECTED[@]}"; do
		[[ ${FAILED[$p]-} ]] && continue
		if ! have "$p"; then
			echo "### $p: not cloned"; FAILED[$p]="git"; continue
		fi
		if [[ $mode != all ]]; then
			pending "$p" || continue
			if [[ ! $TRANSLATIONS ]] && only_translations "$p"; then
				skipped+=("$p"); continue
			fi
		fi
		queue+=("$p")
	done

	(( ${#skipped[@]} )) &&
		echo "Skipped, only translations changed (${#skipped[@]}): ${skipped[*]}"

	echo "To build (${#queue[@]}): ${queue[*]-}"
	build_all "${queue[@]}"
	(( ${#DONE[@]} )) && refresh_caches

	banner "Summary"
	echo "Built: ${#DONE[@]}"
	for p in "${DONE[@]}"; do echo "    $p"; done
	if (( ${#FAILED[@]} )); then
		echo "FAILED: ${#FAILED[@]}"
		for p in "${SELECTED[@]}"; do
			[[ ${FAILED[$p]-} ]] && echo "    $p (${FAILED[$p]})"
		done
		echo "Failed packages are retried by the next update."
	fi
	(( ${#DONE[@]} )) && echo "Done. Log out and back in again."
	(( ${#FAILED[@]} == 0 ))
}

# version <package> : print the version number given in the package's build files
version () {
	if [[ -f $SOURCE_DIR/$1/meson.build ]]; then
		# the first "version : 'x'" that is not meson_version or similar
		grep -oP "(^|[\s,(])version\s*:\s*'\K[^']+" "$SOURCE_DIR/$1/meson.build" | head -1
	else
		sed -n 's/^XDT_VERSION_INIT(\[\([^]]*\)\][, ]*\[\([^]]*\)\].*/\1-\2/p' \
			"$SOURCE_DIR/$1/configure.ac"
	fi
}

# cmd_info [package...] : the "info" action, list versions and what needs building
cmd_info () {
	local p group='' state
	select_pkgs "$@"
	for p in "${SELECTED[@]}"; do
		[[ ${GROUP[$p]} != "$group" ]] && group=${GROUP[$p]} && echo "$group"
		if ! have "$p"; then
			printf '  %-26s not cloned\n' "$p"; continue
		fi
		state=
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
	local arg p num=10 since=() names=()
	for arg in "$@"; do
		case $arg in
			today)		since=(--since=midnight) ;;
			*[!0-9]*)	names+=("$arg") ;;
			*)		num=$arg ;;
		esac
	done
	select_pkgs "${names[@]}"
	for p in "${SELECTED[@]}"; do
		have "$p" || continue
		echo "========== $p =========="
		pgit "$p" --no-pager log --graph --date=short --format='%h%x09%ad  %s' \
			--invert-grep --grep='^I18n' -n "$num" "${since[@]}"
		echo
	done |& less -F
}

# usage : print the help text
usage () {
	cat <<-EOF
	ToZ's Xfce from git script
	Built on base arch install
	Tested only on Arch Linux!!!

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
	   $(printf '%s\n' "${GROUP[@]}" | sort -u | xargs)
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

NOPULL='' KEEP='' TRANSLATIONS=''
SELECTED=() DONE=() ARGS=()
declare -A FAILED=()

CMDLINE="${0##*/} $*"
for arg in "$@"; do
	case $arg in
		-n|--no-pull)	NOPULL=1 ;;
		-k|--keep)	KEEP=1 ;;
		-t|--translations) TRANSLATIONS=1 ;;
		-h|--help)	usage; exit 0 ;;
		-*)		die "unknown option: $arg" ;;
		*)		ARGS+=("$arg") ;;
	esac
done
set -- "${ARGS[@]}"
action=${1-}
shift

mkdir -p "$SOURCE_DIR" && cd "$SOURCE_DIR" || die "cannot use $SOURCE_DIR"
TMP=$(mktemp -d) || die "cannot create a temporary directory"
trap 'rm -rf "$TMP"' EXIT
trap 'exit 130' INT TERM

case $action in
	init)		install_deps; logged cmd_init ;;
	update)		logged cmd_update changed "$@" ;;
	update-all)	logged cmd_update all "$@" ;;
	build)		(( $# )) || die "build needs at least one package name"
			logged cmd_update all "$@" ;;
	info)		cmd_info "$@" ;;
	log)		cmd_log "$@" ;;
	"")		usage ;;
	*)		die "unknown action: $action (run ${0##*/} without arguments for help)" ;;
esac
exit
