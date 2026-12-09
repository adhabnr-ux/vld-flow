# Flower Plus

[Flower](https://github.com/Ashwagandhae/debate-flow), the debate flowing app, as a 2.7 MB native Mac app with a few extras. It installs next to the original desktop build ([Flower Desktop](https://github.com/adhabnr-ux/debate-flow-desktop), `Flower.app`) and never touches it.

## Install

On a Mac (macOS 12 or newer, Apple Silicon or Intel), open **Terminal** and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/flower-plus/main/install.sh | bash
```

That installs Flower Plus to your own `~/Applications` and opens it. No admin password, no Xcode, no Homebrew.

The installer downloads the prebuilt app (about 1 MB) from this repo's release and checks it against the SHA-256 written in [`install.sh`](install.sh). It then signs the app on your Mac and opens it.

- **Updating:** run the same command again. Your flows are kept.
- **Safety:** it never replaces an app it didn't install, including `Flower.app`.
- **Other systems:** Windows, Linux and Chromebooks aren't supported; use [Flower Desktop](https://github.com/adhabnr-ux/debate-flow-desktop) there.

## How it differs from Flower

The flowing itself is identical. Both run the same Flower code, pinned to upstream commit `90c1de2` and verified file by file. Flows, shortcuts, sharing, timers and settings all work the same. The differences:

| | Flower (Flower Desktop) | Flower Plus |
|---|---|---|
| Built on | Electron: ships its own copy of Chrome | the Mac's own WebKit, through a small Swift app |
| App size | 254 MB | 2.7 MB |
| Peak memory during self-test | 435 MB | ~220 MB |
| Runs on | Mac, Windows, Linux | Mac only |
| Closing a window | autosave runs at most every 5 s, so it asks "leave?" | saves right then, no prompt |
| Window size, position, zoom | reset each launch | remembered |
| Saved flows | the 20 most recent; older ones are deleted | the 20 most recent in the app, plus every flow kept as a file in the Flow Archive |
| Opening a flow file | drag it in, or File › upload | also File › Open Flow… (⌘O), double-click or "Open With", or drop on the Dock icon |
| Finding a flow | scroll the tabs | Go › Jump to Flow… (⌘K): search flow names and the text of every box |
| Timer ends | the time flashes | also a chime (View › Chime When a Timer Ends) and a Dock bounce when the app is in the background |
| Offline, no tracking, network blocked except partner sharing | yes | yes |
| Excel export with two same-named flows | fixed | fixed |

Memory is the summed resident size of each app's processes, sampled while its self-test runs (`scripts/measure.sh`). WebKit's helper processes share system framework pages, so treat it as a rough comparison.

Flower Plus keeps its own saved flows and settings, separate from `Flower.app`. To bring flows over, download them as JSON in Flower and open them with ⌘O. Settings start at their defaults: for LD with +1ar/+2nr, open Settings and set **Debate style → Lincoln Douglas** and **Debate substyle → TOC Circuit**.

The Flow Archive lives at `~/Library/Application Support/Flower Plus/Flow Archive`; File › Show Flow Archive opens it. Each flow session is one JSON file, named by start time and tab names and updated on every autosave.

## Build from source

Needs macOS 12+, Node.js 22.12+ and the Swift compiler from Xcode or the Command Line Tools.

```bash
node build.mjs
```

That builds a universal app (Apple Silicon and Intel), self-tests it, zips it into `dist/` for a release, and installs it to `~/Applications`. Add `--no-install` to stop after the zip.

The self-test launches the app with throwaway storage and checks:
- secure context, storage, BroadcastChannel and WebRTC all work
- remote requests are blocked
- two flows with the same name export to a valid `.xlsx`
- the archive file is written
- jump-to-flow finds flows by name and by box text
- the Open Flow hook and the timer alert work

To publish a new version, upload the new zip to a release, then update `TAG` and `SHA` in `install.sh`.

## Layout

| Path | What it is |
|---|---|
| `shell/main.swift` | the native app: `flowerapp://` file server, windows, menus, downloads, save-on-close, archive, timer alert, self-test |
| `patches/common.mjs` | the original desktop build's four patches, plus save-on-close |
| `patches/variants.mjs` | Flower Plus patches: archive, timer alert, shell hooks |
| `plus/QuickSwitch.svelte` | the Jump to Flow popup |
| `overrides/` | static adapter and analytics stub, from Flower Desktop |
| `scripts/` | upstream fetch and verify, icon renderer, memory measurement, local web server for debugging |

## Uninstall

```bash
rm -rf ~/Applications/Flower\ Plus.app
```

Saved flows are in `~/Library/WebKit/io.github.adhabnr-ux.flower-plus`, and the archive is in `~/Library/Application Support/Flower Plus`.

GPL-3.0, the same as Flower.
