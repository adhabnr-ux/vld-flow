# Flower Lite and Flower Plus

Two alternative Mac builds of [Flower](https://github.com/Ashwagandhae/debate-flow), the debate flowing app. They install next to the existing Electron build (`~/Applications/Flower.app`), which this project never touches.

Both run the same pinned Flower source (`90c1de2`, verified file by file against the same SHA-256 as `debate-flow-desktop`). The difference is the shell: they use a native Swift app with the system WebKit view instead of bundling Chromium through Electron.

| | Flower (Electron) | Flower Lite | Flower Plus |
|---|---|---|---|
| App size | 254 MB | 2.5 MB | 2.7 MB |
| Peak memory during self-test | 435 MB | 204 MB | 220 MB |
| Page ready after launch | — | ~0.2 s | ~0.2 s |
| Offline, no telemetry, network blocked except sharing | yes | yes | yes |
| XLSX duplicate-name fix | yes | yes | yes |
| Saves the moment you close a window | no (5 s autosave + "leave?" prompt) | yes | yes |
| Remembers window size, position and zoom | no | yes | yes |
| Flow archive: every flow kept on disk, not just the last 20 | no | no | yes |
| Open Flow… (⌘O), double-click or drop a `.json` on the Dock icon | no | no | yes |
| Jump to Flow (⌘K): search flow names and everything you flowed | no | no | yes |
| Chime and Dock bounce when a speech or prep timer ends | no | no | yes |

Memory is the summed resident size of each app's processes, sampled while its self-test runs (`scripts/measure.sh`). WebKit's helper processes share system framework pages, so treat it as a rough comparison, not an exact number.

## Install

On a Mac (macOS 12 or newer, Apple Silicon or Intel), open **Terminal** and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/flower-plus/main/install.sh | bash
```

That installs **Flower Plus** to your own `~/Applications` and opens it. No admin password, no Xcode, no Homebrew. For **Flower Lite** instead:

```bash
curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/flower-plus/main/install.sh | bash -s lite
```

The installer downloads the prebuilt app (about 1 MB) from this repo's release, and checks it against the SHA-256 written in [`install.sh`](install.sh). It then signs the app on your Mac and opens it. Run the command again to update; your flows are kept. It never replaces an app it didn't install, including the original `Flower.app`.

Windows, Linux and Chromebooks aren't supported by these builds. Use [Flower Desktop](https://github.com/adhabnr-ux/debate-flow-desktop) there.

## Using them

Open them from Spotlight: "Flower Lite" or "Flower Plus". Each keeps its own saved flows and settings; nothing is shared with Flower.app or between the two. As with the Electron build, settings start at their defaults: for LD with +1ar/+2nr, open Settings and set **Debate style → Lincoln Douglas** and **Debate substyle → TOC Circuit**.

**Flower Plus extras**
- **File › Show Flow Archive** opens `~/Library/Application Support/Flower Plus/Flow Archive`. Each flow session is one JSON file named by start time and tab names, updated on every autosave.
- **File › Open Flow… (⌘O)** opens any Flower JSON, from the archive or a download from the website. Flower Plus also appears under **Open With** for `.json` files; it does not take over as the default app.
- **Go › Jump to Flow… (⌘K)**: type part of a flow name, or any text from a box. Arrow keys choose, Enter jumps straight to that flow and box.
- **View › Chime When a Timer Ends** turns the sound on or off (on by default). The Dock icon bounces either way if Flower Plus is in the background.

Both keep the Electron build's other features: File › New Window, File › Open Share Link from Clipboard, sharing with partners on the website, and Save dialogs for JSON and Excel downloads.

## Build from source

Needs macOS 12+, Node.js 22.12+ and the Swift compiler from Xcode or the Command Line Tools.

```bash
node build.mjs
```

That builds both as universal apps (Apple Silicon and Intel), self-tests each one, zips them into `dist/` for a release, and installs them to `~/Applications`. Use `node build.mjs lite` or `node build.mjs plus` for one, and `--no-install` to leave the result in `dist/`. The installer refuses to write over `Flower.app`, or over any app with a different bundle ID.

The self-test launches each app with throwaway storage and checks:
- secure context, storage, BroadcastChannel and WebRTC all work
- remote requests are blocked
- two flows with the same name export to a valid `.xlsx`

For Plus it also checks the archive file, jump-to-flow (by name and by box text), the Open Flow hook and the timer alert.

## Layout

| Path | What it is |
|---|---|
| `shell/main.swift` | the native app: `flowerapp://` file server, windows, menus, downloads, save-on-close, Plus features (`-DPLUS`), self-test |
| `patches/common.mjs` | patches every build gets (the Electron build's four, plus save-on-close) |
| `patches/variants.mjs` | Lite copy change; Plus archive, timer alert and hooks |
| `plus/QuickSwitch.svelte` | the Jump to Flow popup |
| `overrides/` | static adapter and analytics stub, copied from `debate-flow-desktop` |
| `scripts/` | upstream fetch and verify, icon renderer, memory measurement, local web server for debugging |

## Uninstall

```bash
rm -rf ~/Applications/Flower\ Lite.app ~/Applications/Flower\ Plus.app
```

Saved flows live in WebKit's per-app storage (`~/Library/WebKit/io.github.adhabnr-ux.flower-lite` and `…flower-plus`), and the Plus archive is under `~/Library/Application Support/Flower Plus`.

GPL-3.0, the same as Flower.
