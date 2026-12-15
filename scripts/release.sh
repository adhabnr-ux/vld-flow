#!/bin/bash
# Publishes dist/VLD-FLOW-mac.zip so the one-line installer picks it up.
#
#   scripts/release.sh
#
# Every build gets its own release tag and its own commit on the `builds`
# branch (served by cdn.jsdelivr.net as a mirror for school networks that block
# GitHub downloads). Nothing is ever replaced in place, so an installer that a
# cache is still serving keeps pointing at the exact zip its checksum expects.
# Order matters: both copies of the zip are live before install.sh changes.

set -euo pipefail
cd "$(dirname "$0")/.."

REPO="adhabnr-ux/vld-flow"
ZIP="dist/VLD-FLOW-mac.zip"
[ -f "$ZIP" ] || { echo "build first: node build.mjs" >&2; exit 1; }
[ -z "$(git status --porcelain -- . ':!install.sh')" ] || { echo "commit your changes first" >&2; exit 1; }

SHA="$(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
VERSION="$(sed -n 's/.*CURRENT_VERSION[^"]*"\([0-9.]*\)".*/\1/p' .work/pro/src/lib/models/version.ts | head -1)"
TAG="v${VERSION:-1}-$(date -u +%Y%m%d%H%M)"

# 1. CDN mirror: a new commit on the builds branch (history kept, never forced).
WT=".work/builds"
git fetch -q origin builds 2>/dev/null || true
rm -rf "$WT"; git worktree prune
if git rev-parse -q --verify origin/builds >/dev/null; then
	git worktree add -q -B builds "$WT" origin/builds
else
	git worktree add -q --detach "$WT"
	git -C "$WT" checkout -q --orphan builds
	git -C "$WT" rm -rfq . >/dev/null
	printf 'Release zips for the VLD FLOW installer (mirror for cdn.jsdelivr.net). See main.\n' >"$WT/README.md"
fi
cp "$ZIP" "$WT/VLD-FLOW-mac.zip"
git -C "$WT" add -A
git -C "$WT" commit -qm "$TAG $SHA"
BUILD_REF="$(git -C "$WT" rev-parse HEAD)"
git -C "$WT" push -q origin builds
git worktree remove --force "$WT"

# 2. GitHub release under a new tag.
gh release create "$TAG" "$ZIP" -R "$REPO" --title "VLD FLOW ($TAG)" \
	--notes "Install or update: curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | bash"

# 3. Both are reachable and byte-identical before the installer points at them.
for url in "https://github.com/$REPO/releases/download/$TAG/VLD-FLOW-mac.zip" \
	"https://cdn.jsdelivr.net/gh/$REPO@$BUILD_REF/VLD-FLOW-mac.zip"; do
	for i in 1 2 3 4 5 6; do
		got="$(curl -fsL "$url" | shasum -a 256 | cut -d' ' -f1)"
		[ "$got" = "$SHA" ] && break
		sleep 10
	done
	[ "$got" = "$SHA" ] || { echo "not serving the new zip yet: $url" >&2; exit 1; }
	echo "ok  $url"
done

# 4. Point the installer at them.
sed -i '' -E \
	-e "s/^TAG=\"[^\"]*\"/TAG=\"$TAG\"/" \
	-e "s/^BUILD_REF=\"[^\"]*\"/BUILD_REF=\"$BUILD_REF\"/" \
	-e "s/^SHA=\"[^\"]*\"/SHA=\"$SHA\"/" install.sh
git commit -qm "install.sh: $TAG" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" install.sh
git push -q origin HEAD:main
echo "released $TAG ($SHA)"
