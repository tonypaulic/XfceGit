#!/bin/sh
# for OpenBSD: XFCE GIT BUILD/UPDATE SCRIPT
# Requires: doas (with /etc/doas.conf), and the comp and X11 file sets 
#
# Last updated:
#   Dec 26, 2026 changes from testing the FreeBSD version
#   Dec 24, 2026 initial version
#
# NOte: Not built, as they do not work on OpenBSD:
#       xfwl4                 needs libseat/udev
#       thunar-volman         needs libgudev 238; ports has 237
#       xfburn                not in ports
#       xfce4-cpufreq-plugin  reads Linux /proc and /sys
#       xfce4-sensors-plugin  reads Linux /proc and /sys
#
###################################################################################
# CONSTANTS
PREFIX="/usr/local"
SOURCE_DIR="$HOME/Development/Xfce.git"
LOG="$HOME/Development/$(date +%s).xfcegit.log"
GIT_URL="https://gitlab.xfce.org"
FETCH_JOBS=8            # simultaneous git fetches

###################################################################################
# PACKAGE TABLE
#
#   pkg <group> <name> [meson options] [OpenBSD dependencies]
PKGS=""

# turn a package name into one that is valid in a variable name
varname () { echo "$1" | tr '-' '_'; }

# store a table row in variables
pkg_add () {
    PKGS="$PKGS $2"
    eval "GROUP_$(varname "$2")=\$1 OPTS_$(varname "$2")=\$3 DEPS_$(varname "$2")=\$4"
}

# add a row to the package table
pkg () { pkg_add "$1" "$2" "${3-}" "${4-}"; }

# print one field of a table row
get () { eval "echo \"\$$1_$(varname "$2")\""; }

# needed by everything
BASE_DEPS="git glib2 meson gettext-tools gobject-introspection vala gtk+3 gsed gmake
    libxslt docbook-xsl desktop-file-utils dbus xdg-user-dirs hicolor-icon-theme
    gtk4-update-icon-cache"

# --- core
pkg xfce xfce4-dev-tools      ""  "bash"
pkg xfce libxfce4util
pkg xfce xfconf
pkg xfce libxfce4ui           "-Dgudev=disabled"  "startup-notification libgtop2"
pkg xfce garcon
pkg xfce exo                  ""  "autoconf%2.69 automake%1.16 libtool gtk-doc"
pkg xfce libxfce4windowing    ""  "libwnck3 libdisplay-info wayland wayland-protocols"
pkg xfce xfce4-session        "-Dxsession-prefix=$PREFIX"  "polkit consolekit2"
pkg xfce xfce4-panel          ""  "gtk-layer-shell libdbusmenu"
pkg xfce thunar               "-Dgudev=disabled"  "libnotify gvfs gexiv2 libexif pcre2"
pkg xfce xfce4-settings       "-Dsound-settings=true -Dcolord=disabled -Dxorg-libinput=disabled"  "libxklavier libcanberra hwdata"
pkg xfce xfwm4
pkg xfce xfdesktop            ""  "libyaml gstreamer1 gst-plugins-good"
pkg xfce xfce4-appfinder
pkg xfce tumbler              "-Dgst-thumbnailer=disabled"  "gdk-pixbuf ffmpegthumbnailer poppler libgsf jpeg png curl"
pkg xfce xfce4-power-manager  ""  "upower"

# --- panel plugins
pkg panel-plugins xfce4-battery-plugin
pkg panel-plugins xfce4-calculator-plugin
pkg panel-plugins xfce4-cpugraph-plugin
pkg panel-plugins xfce4-clipman-plugin      ""  "libqrencode"
pkg panel-plugins xfce4-diskperf-plugin
pkg panel-plugins xfce4-docklike-plugin
pkg panel-plugins xfce4-eyes-plugin
pkg panel-plugins xfce4-fsguard-plugin
pkg panel-plugins xfce4-generic-slider
pkg panel-plugins xfce4-genmon-plugin
pkg panel-plugins xfce4-mailwatch-plugin    ""  "gnutls"
pkg panel-plugins xfce4-mount-plugin
pkg panel-plugins xfce4-mpc-plugin          "-Dlibmpd=disabled"
pkg panel-plugins xfce4-netload-plugin
pkg panel-plugins xfce4-notes-plugin        ""  "gtksourceview4"
pkg panel-plugins xfce4-places-plugin
pkg panel-plugins xfce4-pulseaudio-plugin   ""  "pulseaudio keybinder3 pavucontrol"
pkg panel-plugins xfce4-smartbookmark-plugin
pkg panel-plugins xfce4-stopwatch-plugin
pkg panel-plugins xfce4-systemload-plugin   "-Dupower-glib=disabled"
pkg panel-plugins xfce4-time-out-plugin
pkg panel-plugins xfce4-timer-plugin
pkg panel-plugins xfce4-verve-plugin
pkg panel-plugins xfce4-wavelan-plugin
pkg panel-plugins xfce4-weather-plugin      ""  "json-c libsoup3 libxml"
pkg panel-plugins xfce4-whiskermenu-plugin  "-Daccountsservice=disabled"
pkg panel-plugins xfce4-windowck-plugin
pkg panel-plugins xfce4-xkb-plugin          ""  "librsvg"

# --- thunar plugins
# samba setup: http://goodies.xfce.org/projects/thunar-plugins/thunar-shares-plugin
pkg thunar-plugins thunar-archive-plugin
pkg thunar-plugins thunar-media-tags-plugin  ""  "taglib"
pkg thunar-plugins thunar-shares-plugin
pkg thunar-plugins thunar-vcs-plugin         ""  "subversion apr"
pkg thunar-plugins thunar-disk-usage-plugin

# --- apps
pkg apps catfish               ""  "py3-gobject3 py3-dbus py3-pexpect"
pkg apps gigolo
pkg apps mousepad              ""  "gspell"
pkg apps parole                ""  "dbus-glib gst-plugins-base gst-libav"
pkg apps ristretto             ""  "libmagic"
pkg apps xfce4-dict
pkg apps xfce4-mixer
pkg apps xfce4-notifyd         "-Dsound=disabled"  "sqlite3"
pkg apps orage                 ""  "libical libical-glib"
pkg apps xfce4-panel-profiles  ""  "py3-psutil"
pkg apps xfce4-screenshooter   ""  "help2man"
pkg apps xfce4-screensaver     "-Dsession-manager=consolekit -Dauthentication-scheme=helper -Dpasswd-helper=$PREFIX/libexec/xfce4-screensaver-ask-pass -Ddocs=disabled"
pkg apps xfce4-terminal        "-Dlibutempter=disabled"  "vte3"
pkg apps xfce4-taskmanager
pkg apps xfce4-volumed-pulse
pkg apps xfdashboard           ""  "gtk+4"
pkg apps xfmpc                 ""  "libmpd"

# --- bindings (none at present)

###################################################################################
# helpers

# print an error and stop
die () { echo "Error: $*" >&2; exit 1; }

# print a heading that stands out in the build output
banner () {
    printf '\n\n%s\n%s\n%s\n' \
        "================================================================" "$*" \
        "================================================================"
}

# true if the word is in the space-separated list
in_list () {
    case " $2 " in
        *" $1 "*)   return 0 ;;
    esac
    return 1
}

# print how many words there are
count () { echo $#; }

# log all output
logged () {
    LIVE=""
    if [ -t 1 ] && [ "$TERM" != dumb ]; then LIVE=1; fi
    export PYTHONUNBUFFERED=1   # show meson output as it happens
    (
        trap 'echo "Interrupted."; exit 130' INT TERM
        echo "$(date '+%F %T')  $CMDLINE"
        "$@"
        rc=$?
        echo "$(date '+%F %T')  finished, exit status $rc"
        echo $rc > "$TMP/exit_status"
    ) 2>&1 | tee -i -a "$LOG"   # -i: outlive Ctrl-C, to log how it ended
    echo "Log: $LOG"
    # no file means that the command gave up early
    [ -f "$TMP/exit_status" ] || return 1
    return "$(cat "$TMP/exit_status")"
}

# run git inside a package's source tree
pgit () { gitpkg=$1; shift; git -C "$SOURCE_DIR/$gitpkg" "$@"; }

# true if its source has been cloned
have () { [ -d "$SOURCE_DIR/$1/.git" ]; }

# print the last commit successfully built into .git/config as
# xfcegit.built: a commit id, or "none" if cloned but not built yet.
built () { pgit "$1" config --get xfcegit.built; }

# true if there are commits that have not been built yet
pending () {
    last=$(built "$1") && [ "$last" != "$(pgit "$1" rev-parse HEAD)" ]
}

# check to see if pending commits are just translation commits
only_translations () {
    pgit "$1" diff --quiet "$(built "$1")" HEAD -- . ':(exclude)po' 2>/dev/null
}

# fill SELECTED with the packages asked for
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

# record a failure, for the summary at the end
failed () {
    FAILED="$FAILED $1"
    echo "    $1 ($2)" >> "$TMP/failed"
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

# print the latest progress git reported, such as "Receiving 45%"
progress () {
    tr '\r' '\n' < "$TMP/$1.out" |
        sed -n 's/^\(remote: \)\{0,1\}\([A-Z][a-z]*\) [a-z]*: *\([0-9]*%\).*/\2 \3/p' | tail -n 1
}

# replace the lines that the previous draw left on the screen
draw () {
    {
        [ "$DRAWN" -gt 0 ] && printf '\033[%dA' "$DRAWN"    # up to the first old line
        printf '\033[?7l'           # cut long lines off, do not wrap
        [ $# -gt 0 ] && printf '%s\033[K\n' "$@"
        printf '\033[J\033[?7h'         # clear what is left, wrap again
    } >/dev/tty
    DRAWN=$#
}

# draw how far sync_all is and what is still running
draw_status () {
    set -- "[$finished/$total] $latest"
    for p in $active; do set -- "$@" "    $p $(progress "$p")"; done
    draw "$@"
}

# print a result of sync_all, or only log it if the live status shows it
report () {
    if [ -n "$LIVE" ]; then printf '%s\n' "$1" >>"$LOG"; else printf '%s\n' "$1"; fi
}

# sync in parallel, reporting each package as it finishes and
# what is still running every 5 seconds. Failures are added to FAILED.
sync_all () {
    export GIT_TERMINAL_PROMPT=0
    # give up on a connection that has all but stalled for a minute
    export GIT_HTTP_LOW_SPEED_LIMIT=100 GIT_HTTP_LOW_SPEED_TIME=60
    total=$# finished=0 bad=0 tick=0 latest="" active="" last=$(date +%s)
    DRAWN=0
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
                latest="$p: $(cat "$TMP/$p.result")"
                report "[$finished/$total] $latest"
            else
                failed "$p" git
                bad=$((bad + 1))
                latest="$p: FAILED"
                msg=$(echo "[$finished/$total] $latest"
                    tr '\r' '\n' < "$TMP/$p.out" | grep -v '[0-9]%' | sed 's/^/    /')
                report "$msg"
                if [ -n "$LIVE" ]; then draw; printf '%s\n' "$msg" >/dev/tty; fi
            fi
        done
        active=$still
        if [ -n "$LIVE" ]; then
            [ $((tick % 3)) -eq 0 ] && draw_status
            tick=$((tick + 1))
        fi
        if [ -n "$active" ] && [ $(( $(date +%s) - last )) -ge 5 ]; then
            last=$(date +%s)
            report "    $(date +%T) still running:"
            for p in $active; do report "        $p $(progress "$p")"; done
        fi
    done
    [ -n "$LIVE" ] && draw
    echo "Fetched $((total - bad)) of $total package(s)"
}

###################################################################################
# building

# configure, compile and install the package in the current
# directory with meson, then clean up unless --keep was given
build_meson () {
    name=$1
    # directories as in the ports: configuration is in /etc, not /usr/local/etc
    set -- --prefix="$PREFIX" --sysconfdir=/etc --localstatedir=/var --mandir="$PREFIX/man"
    [ -f build/meson-private/coredata.dat ] && set -- "$@" --reconfigure        
    # shellcheck disable=SC2046
    meson setup build "$@" $(get OPTS "$name") &&
    meson compile -C build &&
    $SUDO meson install --no-rebuild -C build || return
    [ -z "$KEEP" ] && meson compile --clean -C build
    return 0
}

# build with autotools (only deprecated exo still requires it)
build_autotools () {
    # OpenBSD has many versions of autotools side by side, and needs to be told which
    auto="AUTOCONF_VERSION=2.69 AUTOMAKE_VERSION=1.16"
    # the previous "doas gmake install" may have left files owned by root
    if [ -f Makefile ] && [ -z "$KEEP" ]; then $SUDO env $auto gmake clean; fi
    env $auto MAKE=gmake ./autogen.sh --prefix="$PREFIX" --sysconfdir=/etc \
        --localstatedir=/var --mandir="$PREFIX/man" &&
    env $auto gmake -j"$(sysctl -n hw.ncpuonline)" &&
    $SUDO env $auto gmake install
}

# manual change to a source file, for this build only
patch_source () {
    git diff --quiet -- "$1" || return 0    # you are working on it: leave it alone
    PATCHED="$PATCHED $1"
    gsed -i "$2" "$1"
}

# make the source changes before building
patch_pkg () {
    case $1 in
        thunar)
            # this hides the functions that only the BSDs have, such as
            # setgroupent; it is for strptime, which OpenBSD never hides
            patch_source thunar/meson.build "/-D_XOPEN_SOURCE=700/d"
            patch_source plugins/thunar-sbr/meson.build "/-D_XOPEN_SOURCE=700/d" ;;
        xfwm4)
            # time_t is not a long
            patch_source src/startup_notification.c \
                's/long l_sec, l_usec;/time_t l_sec; suseconds_t l_usec;/' ;;
        xfce4-taskmanager)
            # the P_ZOMBIE macro was removed from OpenBSD
            patch_source src/task-manager-bsd.c \
                's/!P_ZOMBIE (&p)/(p.p_psflags \& PS_ZOMBIE) == 0/' ;;
    esac
}

# build man pages with the stylesheets from the docbook-xsl package
local_docbook () {
    patch_source "$1" \
        "s|http://docbook.sourceforge.net/release/xsl/current|$PREFIX/share/xsl/docbook|"
}

# any post install fixes that are rquired
post_install () {
    case $1 in
        xfce4-screensaver)  install_ask_pass ;;
    esac
}

# need a program to verify screensaver password
install_ask_pass () {
	cat > "$TMP/ask-pass.c" <<-'EOF'
	#include <sys/types.h>
	#include <sys/stat.h>
	#include <bsd_auth.h>
	#include <err.h>
	#include <login_cap.h>
	#include <pwd.h>
	#include <string.h>
	#include <unistd.h>

	/* OpenBSD requires a setgid program to say that it is one, see execve(2) */
	mode_t _permit_setugid = S_ISGID;

	int
	main(void)
	{
		char pass[1024], *user;
		struct passwd *pw;
		size_t len = 0;
		ssize_t n;
		int ok;

		if ((pw = getpwuid(getuid())) == NULL)
		    errx(1, "unknown user");
		if ((user = strdup(pw->pw_name)) == NULL)
		    err(1, NULL);

		while (len < sizeof(pass) - 1 &&
		    (n = read(STDIN_FILENO, pass + len, sizeof(pass) - 1 - len)) > 0)
		    len += n;
		pass[len] = '\0';

		ok = auth_userokay(user, NULL, "auth-xfce4-screensaver", pass);
		explicit_bzero(pass, sizeof(pass));
		if (!ok)
		    sleep(2);
		return ok ? 0 : 1;
	}
	EOF
    cc -O2 -Wall -o "$TMP/ask-pass" "$TMP/ask-pass.c" &&
    $SUDO install -o root -g auth -m 2555 "$TMP/ask-pass" \
        "$PREFIX/libexec/xfce4-screensaver-ask-pass"
}

# fetch the git submodules of the package in the current directory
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

# use newer built libraries for g-ir-scanner
use_new_libs () {
	cat > "$TMP/gi-launcher" <<-EOF
	new=""
	IFS=:
	for dir in \$LD_LIBRARY_PATH; do
		case \${dir%/} in
			$PREFIX/lib|/usr/X11R6/lib|/usr/lib|"") ;;
			*) new="\${new:+\$new:}\$dir" ;;
		esac
	done
	unset IFS LD_LIBRARY_PATH
	[ -z "\$new" ] || export LD_LIBRARY_PATH="\$new"
	exec "\$@"
	EOF
	export GI_CROSS_LAUNCHER="/bin/sh $TMP/gi-launcher"
}

# build and install one package, whichever build system it uses
build_pkg () (
    banner "$1"
    cd "$SOURCE_DIR/$1" || exit
    PATCHED=""
    trap '[ -z "$PATCHED" ] || git checkout --quiet -- $PATCHED' EXIT
    trap 'exit 130' INT TERM
    export CPPFLAGS="-isystem $PREFIX/include -isystem /usr/X11R6/include"
    export LIBRARY_PATH="$PREFIX/lib:/usr/X11R6/lib"
    export MODMESON_PORT_BUILD=yes LC_CTYPE=en_US.UTF-8 AR=ar
	use_new_libs
    if [ -f .gitmodules ]; then update_submodules || exit; fi
    patch_pkg "$1"
    if [ -f meson.build ]; then build_meson "$1"; else build_autotools; fi &&
        post_install "$1"
)

# build all packages in order, record the results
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

# let the desktop know about new icons and .desktop files.
refresh_caches () {
    banner "Refreshing the icon and application caches"
    $SUDO gtk-update-icon-cache -q -t -f "$PREFIX/share/icons/hicolor"
    $SUDO update-desktop-database -q "$PREFIX/share/applications"
}

###################################################################################
# commands

# install component dependencies (not logged)
install_deps () {
    [ -d /usr/X11R6/include/X11 ] && [ -f /usr/include/stdio.h ] ||
        die "the comp, xbase and xshare file sets are needed"
    deps=$BASE_DEPS
    for p in $PKGS; do deps="$deps $(get DEPS "$p")"; done
    $SUDO pkg_add $deps || die "could not install dependencies"
}

# initialize: clone the source of every package
cmd_init () {
    sync_all $PKGS
    [ -n "$FAILED" ] && die "could not fetch:$FAILED"
    echo "System initialized. Now run with update-all parameter."
}

# update, update-all and build actions
cmd_update () {
    mode=$1
    shift
    select_pkgs "$@"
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
    [ -s "$TMP/done" ] && refresh_caches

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

# print the version number given in the package's build files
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

# list versions and what needs building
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

# show recent commits
cmd_log () {
    num=10 since="" names=""
    for arg in "$@"; do
        case $arg in
            today)      since="--since=midnight" ;;
            *[!0-9]*)   names="$names $arg" ;;
            *)      num=$arg ;;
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

# print the help text
usage () {
    cat <<-EOF
	ToZ's Xfce from git script, OpenBSD version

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
# MAIN CODE PROCESSING BLOCK

# doas is part of OpenBSD, but does nothing until it has been configured
[ -f /etc/doas.conf ] || die "doas needs to be configured first, see doas.conf(5)"
SUDO=doas

NOPULL="" KEEP="" TRANSLATIONS=""
SELECTED="" FAILED="" ARGS=""

CMDLINE="${0##*/} $*"
for arg in "$@"; do
    case $arg in
        -n|--no-pull)   NOPULL=1 ;;
        -k|--keep)  KEEP=1 ;;
        -t|--translations) TRANSLATIONS=1 ;;
        -h|--help)  usage; exit 0 ;;
        -*)     die "unknown option: $arg" ;;
        *)      ARGS="$ARGS $arg" ;;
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
    init)       install_deps; logged cmd_init ;;
    update)     logged cmd_update changed "$@" ;;
    update-all) logged cmd_update all "$@" ;;
    build)      [ $# -gt 0 ] || die "build needs at least one package name"
            logged cmd_update all "$@" ;;
    info)       cmd_info "$@" ;;
    log)        cmd_log "$@" ;;
    "")     usage ;;
    *)      die "unknown action: $action (run ${0##*/} without arguments for help)" ;;
esac
exit

###################################################################################
#
# HOW TO START XFCE:
#   # rcctl enable messagebus xenodm
#   # rcctl start messagebus
#   $ cat ~/.xsession
#      eval $(dbus-launch --sh-syntax --exit-with-x11)
#      exec /usr/local/bin/startxfce4 --with-ck-launch
#   # rcctl start xenodm        (then log in on the graphical screen)
#
###################################################################################
#
# ONE-OFF SOURCE CHANGES
# If a package does not build because of a temporary problem upstream, change its
# source by hand:
#
#   cd ~/Development/Xfce.git/<package>
#   (edit the source)
#   xfceGIT-openbsd.sh build -n <package>   # -n: build what is on disk, do not fetch
#   git checkout -- <file>          # undo the edit afterwards
#
# Undo the edit before the next update. If upstream has changed the same file in the
# meantime, git will not overwrite the edit, and the update of that package fails.
#
