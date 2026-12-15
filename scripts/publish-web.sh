#!/bin/bash
# Publishes the browser version (dist/web, made by `node build.mjs`) to the
# gh-pages branch, which GitHub Pages serves at
# https://adhabnr-ux.github.io/vld-flow/. History is kept; never force-pushed.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=adhabnr-ux/vld-flow
SITE=dist/web
WT=.work/gh-pages
[ -f "$SITE/app.html" ] && [ -f "$SITE/sw.js" ] || { echo "Run node build.mjs first." >&2; exit 1; }

git fetch -q origin gh-pages 2>/dev/null || true
git worktree remove --force "$WT" 2>/dev/null || true
if git rev-parse -q --verify origin/gh-pages >/dev/null; then
	git worktree add -q -B gh-pages "$WT" origin/gh-pages
else
	git worktree add -q --detach "$WT"
	git -C "$WT" checkout -q --orphan gh-pages
fi
find "$WT" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -R "$SITE"/. "$WT"/
git -C "$WT" add -A
if git -C "$WT" diff --cached --quiet; then
	echo "Browser version already up to date."
else
	git -C "$WT" commit -q -m "Browser version from $(git rev-parse --short HEAD)"
	git -C "$WT" push -q origin gh-pages
fi
git worktree remove --force "$WT"

# Turn Pages on the first time.
gh api "repos/$REPO/pages" >/dev/null 2>&1 ||
	{ gh api -X POST "repos/$REPO/pages" -f "source[branch]=gh-pages" -f "source[path]=/" >/dev/null 2>&1 || gh api "repos/$REPO/pages" >/dev/null; }

URL="https://adhabnr-ux.github.io/vld-flow/app"
want=$(grep -o "vld-flow-[0-9.]*-[0-9a-f]*" "$SITE/sw.js")
echo "Waiting for $URL to serve $want ..."
for _ in $(seq 1 60); do
	if curl -fsS "https://adhabnr-ux.github.io/vld-flow/sw.js?$(date +%s)" 2>/dev/null | grep -q "$want" &&
		curl -fsSI "$URL" >/dev/null 2>&1; then
		echo "Live: $URL"
		exit 0
	fi
	sleep 10
done
echo "Pushed, but Pages hasn't served it yet. Check https://github.com/$REPO/settings/pages" >&2
exit 1
