#!/bin/bash
# Installs VLD FLOW for this user, no admin needed.
#
#   curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/vld-flow/main/install.sh | bash
#
# Downloads the prebuilt app from this repo's GitHub release, checks its
# SHA-256 against the value below, installs it to ~/Applications, signs it on
# this Mac, and opens it. Running it again updates the app; flows are kept.

set -euo pipefail

REPO="adhabnr-ux/vld-flow"
TAG="v1.1.8"
SHA="cc65be61dbd51ed6ed124639e45d48176223556eb7d131a33027ffba99a0d085"

say() { printf '\033[1m==>\033[0m %s\n' "$1"; }
die() { printf '\033[31mERROR:\033[0m %s\n' "$1" >&2; exit 1; }

if [ "$(uname -s)" != "Darwin" ]; then
	die "VLD FLOW is a Mac app. On Windows, Linux or a Chromebook, use Flower Desktop instead: https://github.com/adhabnr-ux/debate-flow-desktop"
fi
major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$major" -ge 12 ] || die "macOS 12 or newer is needed (this Mac has $(sw_vers -productVersion))."

NAME="VLD FLOW"
ID="io.github.adhabnr-ux.vld-flow"
ZIP="${NAME// /-}-mac.zip"
APPS="$HOME/Applications"
DEST="$APPS/$NAME.app"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "Downloading $NAME ($TAG)"
curl -fL --retry 3 --progress-bar -o "$TMP/$ZIP" "https://github.com/$REPO/releases/download/$TAG/$ZIP" ||
	die "Could not download from github.com. Try another network (a phone hotspot works) just for the install."

got="$(shasum -a 256 "$TMP/$ZIP" | cut -d' ' -f1)"
[ "$got" = "$SHA" ] || die "The download does not match its pinned checksum, so nothing was installed.
  expected $SHA
  got      $got"
say "Checksum verified"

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

say "Opening $NAME"
open "$DEST"
echo
echo "Installed. Next time, open it from Spotlight (Cmd+Space, type \"$NAME\")."
echo "Run the same command again to update. Your flows are kept."
