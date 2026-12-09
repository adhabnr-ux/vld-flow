#!/bin/bash
# Installs Flower Plus (default) or Flower Lite for this user, no admin needed.
#
#   curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/flower-plus/main/install.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/flower-plus/main/install.sh | bash -s lite
#
# Downloads the prebuilt app from this repo's GitHub release, checks its
# SHA-256 against the value below, installs it to ~/Applications, signs it on
# this Mac, and opens it. Running it again updates the app; flows are kept.

set -euo pipefail

REPO="adhabnr-ux/flower-plus"
TAG="v1.1.8"
SHA_PLUS="17deb9317e4e001fdbcee32cc4c1a4bd1a9880d5b8fea41ebe29fc836eae7c53"
SHA_LITE="f5d3ae4536f834843558f2dc4f13aa268c5fd2fcb74845c685e29c0d0414555f"

say() { printf '\033[1m==>\033[0m %s\n' "$1"; }
die() { printf '\033[31mERROR:\033[0m %s\n' "$1" >&2; exit 1; }

if [ "$(uname -s)" != "Darwin" ]; then
	die "Flower Plus and Flower Lite are Mac apps. On Windows, Linux or a Chromebook, use Flower Desktop instead: https://github.com/adhabnr-ux/debate-flow-desktop"
fi
major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$major" -ge 12 ] || die "macOS 12 or newer is needed (this Mac has $(sw_vers -productVersion))."

case "${1:-plus}" in
	plus | Plus) NAME="Flower Plus"; ID="io.github.adhabnr-ux.flower-plus"; SHA="$SHA_PLUS" ;;
	lite | Lite) NAME="Flower Lite"; ID="io.github.adhabnr-ux.flower-lite"; SHA="$SHA_LITE" ;;
	*) die "unknown version \"$1\": use plus or lite" ;;
esac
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

# Never replace an app that isn't ours (including the original Flower.app).
if [ -e "$DEST" ]; then
	existing="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$DEST/Contents/Info.plist" 2>/dev/null || true)"
	[ "$existing" = "$ID" ] || die "$DEST already exists and is a different app, so it was left alone."
	if pgrep -xq "$NAME"; then
		say "Closing the running $NAME (your flows are saved first)"
		osascript -e "quit app \"$NAME\"" >/dev/null 2>&1 || true
		for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq "$NAME" || break; sleep 0.5; done
	fi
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
