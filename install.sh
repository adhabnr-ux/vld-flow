#!/bin/bash
# Installs VLD FLOW for this user, no admin needed.
#
#   curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/vld-flow/main/install.sh | bash
#
# Downloads the prebuilt app (GitHub release, or the cdn.jsdelivr.net mirror
# when a school network blocks GitHub), checks its
# SHA-256 against the value below, installs it to ~/Applications, signs it on
# this Mac, and opens it. Running it again updates the app; flows are kept.

set -euo pipefail

REPO="adhabnr-ux/vld-flow"
TAG="v1.1.8-202612150104"
BUILD_REF="7bded44ec8059c3d0a744d7e44899832f0c00805" # commit on the builds branch holding the same zip (CDN mirror)
SHA="1035be660a034144b5564a5aaa6f0d18308fe5c21dd18e2a90da69f2f7e85bed"

NAME="VLD FLOW"
ID="io.github.adhabnr-ux.vld-flow"
ZIP="${NAME// /-}-mac.zip"
APPS="$HOME/Applications"
DEST="$APPS/$NAME.app"

# Everything printed is also kept in a log, copied to the Desktop if anything fails.
LOG_DIR="$HOME/Library/Logs"
mkdir -p "$LOG_DIR" 2>/dev/null || LOG_DIR="${TMPDIR:-/tmp}"
LOG="$LOG_DIR/VLD FLOW install.log"
: >"$LOG" 2>/dev/null || LOG="/dev/null"
exec > >(tee -a "$LOG") 2>&1
STEP="starting"

say() { STEP="$1"; printf '\033[1m==>\033[0m %s\n' "$1"; }
fail_report() {
	echo
	printf '\033[31mVLD FLOW was not installed.\033[0m It stopped while: %s\n' "$STEP"
	echo "macOS $(sw_vers -productVersion 2>/dev/null) on $(uname -m), user $(id -un)"
	if [ "$LOG" != "/dev/null" ] && cp "$LOG" "$HOME/Desktop/VLD FLOW install log.txt" 2>/dev/null; then
		echo "A copy of everything above is on your Desktop: \"VLD FLOW install log.txt\"."
	fi
	echo "Take a photo of this window so it can be fixed."
}
die() { printf '\033[31mERROR:\033[0m %s\n' "$1" >&2; exit 1; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/vldflow.XXXXXX")"
done_ok=0
cleanup() { rc=$?; rm -rf "$TMP"; if [ "$done_ok" != 1 ] && [ "$rc" != 0 ]; then fail_report; fi; }
trap cleanup EXIT

if [ "$(uname -s)" != "Darwin" ]; then
	die "VLD FLOW is a Mac app. On Windows, Linux or a Chromebook, use Flower Desktop instead: https://github.com/adhabnr-ux/debate-flow-desktop"
fi
major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$major" -ge 12 ] || die "macOS 12 or newer is needed (this Mac has $(sw_vers -productVersion))."

# School networks often block GitHub's download server, or inspect secure
# traffic with a certificate only the Mac's keychain trusts. Try GitHub, then a
# CDN mirror, each first with curl's default certificates and then with the
# keychain's. The checksum below decides whether a download is accepted.
fetch() { # url out [backend]
	if [ -n "${3:-}" ]; then
		CURL_SSL_BACKEND="$3" curl -fL --retry 2 --connect-timeout 15 --max-time 300 --progress-bar -o "$2" "$1"
	else
		curl -fL --retry 2 --connect-timeout 15 --max-time 300 --progress-bar -o "$2" "$1"
	fi
}
say "Downloading $NAME"
got=""
for src in "https://github.com/$REPO/releases/download/$TAG/$ZIP" "https://cdn.jsdelivr.net/gh/$REPO@$BUILD_REF/$ZIP"; do
	for backend in "" secure-transport; do
		rm -f "$TMP/$ZIP"
		echo "    from ${src%%/$REPO*}${backend:+ (keychain certificates)}"
		if fetch "$src" "$TMP/$ZIP" "$backend"; then
			got="$(shasum -a 256 "$TMP/$ZIP" | cut -d' ' -f1)"
			[ "$got" = "$SHA" ] && break 2
			echo "    that copy did not match the expected checksum; trying the next source"
		fi
	done
done
[ "$got" = "$SHA" ] || die "Could not download $NAME from github.com or cdn.jsdelivr.net (the school network may block both).
  Try once on another network (a phone hotspot works); after that it runs offline."
say "Checksum verified"

say "Unpacking"
/usr/bin/ditto -x -k "$TMP/$ZIP" "$TMP/unpacked"
NEW="$TMP/unpacked/$NAME.app"
[ -d "$NEW" ] || die "the download did not contain $NAME.app"

# VLD FLOW used to be called Flower Plus. Bring its flows, archive and
# settings across (only where VLD FLOW has none of its own yet), then put the
# old app in the Trash, where it can still be restored.
OLD_NAME="Flower Plus"
OLD_ID="io.github.adhabnr-ux.flower-plus"
OLD_APP="$APPS/$OLD_NAME.app"
OLD_WK="$HOME/Library/WebKit/$OLD_ID"
NEW_WK="$HOME/Library/WebKit/$ID"
OLD_SUPPORT="$HOME/Library/Application Support/$OLD_NAME"
NEW_SUPPORT="$HOME/Library/Application Support/$NAME"
trash() { mv "$1" "$HOME/.Trash/$(basename "$1") $(date "+%Y-%m-%d %H.%M.%S")"; }
quit_app() {
	if pgrep -xq "$1"; then
		say "Closing $1 (your flows are saved first)"
		osascript -e "quit app \"$1\"" >/dev/null 2>&1 || true
		for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq "$1" || break; sleep 0.5; done
		sleep 1 # let WebKit finish writing storage
	fi
}
old_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$OLD_APP/Contents/Info.plist" 2>/dev/null || true)"
# Saved flows live in WebsiteData/Default; the folder alone can exist without any.
if [ "$old_id" = "$OLD_ID" ] || [ -d "$OLD_WK/WebsiteData/Default" ] || [ -d "$OLD_SUPPORT" ]; then
	quit_app "$OLD_NAME"
	moved=0
	if [ -d "$OLD_WK/WebsiteData/Default" ] && [ ! -d "$NEW_WK/WebsiteData/Default" ]; then
		quit_app "$NAME"
		[ -e "$NEW_WK" ] && trash "$NEW_WK"
		mv "$OLD_WK" "$NEW_WK" && moved=1
	fi
	if [ -d "$OLD_SUPPORT" ] && [ ! -e "$NEW_SUPPORT" ]; then
		mv "$OLD_SUPPORT" "$NEW_SUPPORT" && moved=1
	fi
	if defaults read "$OLD_ID" >/dev/null 2>&1 && ! defaults read "$ID" >/dev/null 2>&1; then
		defaults export "$OLD_ID" - | defaults import "$ID" - && moved=1
	fi
	[ "$moved" = 1 ] && say "Moved your $OLD_NAME flows, archive and settings to $NAME"
	if [ "$old_id" = "$OLD_ID" ]; then
		mv "$OLD_APP" "$HOME/.Trash/$OLD_NAME $(date "+%Y-%m-%d %H.%M.%S").app" && say "Moved the old $OLD_NAME app to the Trash"
	fi
fi

# Never replace an app that isn't ours (including the original Flower.app).
if [ -e "$DEST" ]; then
	existing="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$DEST/Contents/Info.plist" 2>/dev/null || true)"
	[ "$existing" = "$ID" ] || die "$DEST already exists and is a different app, so it was left alone."
	quit_app "$NAME"
fi

say "Installing to $DEST"
mkdir -p "$APPS"
rm -rf "$DEST"
/usr/bin/ditto "$NEW" "$DEST"
xattr -cr "$DEST" 2>/dev/null || true
# Apple Silicon only runs signed code: sign ad hoc, on this Mac.
/usr/bin/codesign --force --deep --sign - "$DEST" >/dev/null 2>&1
/usr/bin/codesign --verify --strict "$DEST" || die "could not sign the app on this Mac"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true

done_ok=1
say "Opening $NAME"
if ! open "$DEST"; then
	echo "Installed to $DEST, but this Mac would not open it. A school management"
	echo "profile may only allow approved apps; ask IT to allow \"$NAME\"."
	exit 1
fi
echo
echo "Installed. Next time, open it from Spotlight (Cmd+Space, type \"$NAME\")."
echo "Run the same command again to update. Your flows are kept."
