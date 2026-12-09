# VLD FLOW

A flowing app built only for **varsity Lincoln-Douglas** on the national circuit. It's [Flower](https://github.com/Ashwagandhae/debate-flow) locked to LD, with tools for the middle of a round: start a new round in one keystroke, see every unanswered or dropped argument, and run the timers from the keyboard. A 2.8 MB native Mac app.

## Install

On a Mac (macOS 12 or newer, Apple Silicon or Intel), open **Terminal** and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/vld-flow/main/install.sh | bash
```

That installs VLD FLOW to your own `~/Applications` and opens it. No admin password, no Xcode, no Homebrew. Run the same command again to update; your flows are kept.

- **Verified download:** the installer checks the app against the SHA-256 written in [`install.sh`](install.sh), then signs it on your Mac.
- **Safe for other apps:** it never replaces an app it didn't install, including the original Flower desktop app.
- **Coming from Flower Plus:** your flows, Flow Archive and settings move over automatically, and the old app goes to the Trash.

## Built for LD

Nothing to set up and nothing to switch: there is no debate-style or substyle setting.

| | |
|---|---|
| Sheets | **AC** (AC · NC · 1AR · 2NR · 2AR), **NC** (NC · 1AR · 2NR · 2AR), **1AR** and **2NR** for new arguments in the rebuttals |
| Speech timer | AC 6:00, CX 3:00, NC 7:00, CX 3:00, 1AR 4:00, 2NR 6:00, 2AR 3:00 |
| Prep | 4:00 aff, 4:00 neg |

## Mid-round

| Shortcut | What it does |
|---|---|
| ⌘⇧N | **New round**: fresh AC and NC sheets. The last round stays in Saved flows and the Flow Archive. |
| ⌘U | **Unanswered arguments**. Lists every argument with no response. **Dropped** = the next speech on that sheet happened and skipped it. The rest are grouped by the speech that still has to answer them ("needs an answer in the 1AR"). Filter by aff or neg arguments; Enter jumps to the box. Crossed-out arguments are left out. |
| ⌘K | **Jump to flow**: type part of a sheet name or anything you flowed, then Enter to go there. |
| ⌘T | Start or pause the speech timer |
| ⌘] | Next speech |
| ⌘1 / ⌘2 | Start or pause aff prep / neg prep |
| ⌘J | Show or hide the notes panel (for CX questions and judge notes) |

- **Timer alerts:** a soft tick at 30 seconds left and a chime at 0:00, plus a Dock bounce if VLD FLOW is in the background. Turn either sound off in the **Timer** menu.
- **Nothing is lost:** every flow is saved the moment you close the window. Each round is also kept as a file in the Flow Archive (File › Show Flow Archive), so the 20-flow limit never deletes anything.
- **Opening flows:** File › Open Flow… (⌘O) opens any Flower JSON, including flows downloaded from the Flower website.
- **Everything else from Flower is still there:** cross-outs, bold, extensions, the Excel export (fixed for two same-named flows), partner sharing, and the full shortcut list under the help button.

Offline by design: no tracking, and the page can't reach the internet except for Flower's own partner sharing.

## How it compares

| | Flower (desktop app) | VLD FLOW |
|---|---|---|
| Debate formats | 11, picked in Settings | varsity LD only |
| App size | 254 MB | 2.8 MB |
| Peak memory during self-test | ~435 MB | ~220 MB |
| Runs on | Mac, Windows, Linux | Mac only |
| New round, unanswered/dropped list, jump, timer keys, 30 s warning | no | yes |
| Flow archive beyond the 20 most recent | no | yes |

Memory is the summed resident size of each app's processes during its self-test (`scripts/measure.sh`), a rough comparison.

On Windows, Linux or a Chromebook, use [Flower Desktop](https://github.com/adhabnr-ux/debate-flow-desktop) with **Debate style → Lincoln Douglas** and **Debate substyle → TOC Circuit**.

## Build from source

Needs macOS 12+, Node.js 22.12+ and the Swift compiler from Xcode or the Command Line Tools.

```bash
node build.mjs
```

That does five things:
1. Downloads Flower at a pinned commit (`90c1de2`) and verifies every file.
2. Applies the patches in `patches/`.
3. Builds a universal app (Apple Silicon and Intel).
4. Self-tests it.
5. Zips it into `dist/` and installs it to `~/Applications`.

Add `--no-install` to stop after the zip. Set `FLOWER_SMOKE_SNAPSHOT=<folder>` to also save light and dark screenshots from the self-test.

The self-test launches the app with throwaway storage and checks:
- **The basics:** secure context, storage and WebRTC work, and remote requests are blocked.
- **Excel export:** two same-named flows export correctly.
- **Archive and jump:** the archive file is written, and jump-to-flow finds both names and box text.
- **LD lock:** only LD sheets and speeches are offered.
- **Unanswered list:** an untouched AC argument is listed as needing an answer in the NC.
- **Timers:** the speech timer starts and pauses from the keyboard.
- **New round:** creates exactly an AC and an NC sheet.

To publish a new version, upload the zip to a release, then update `TAG` and `SHA` in `install.sh`.

| Path | What it is |
|---|---|
| `shell/main.swift` | the native app: file server, windows, menus, downloads, save-on-close, archive, timer alerts, self-test |
| `patches/common.mjs` | offline build, no analytics, share links, Excel fix, save-on-close |
| `patches/pro.mjs` | archive, timer alert, jump-to-flow and open-file hooks |
| `patches/ld.mjs` | the LD lock, LD sheets and times, 30 s warning, timer keys, new round, unanswered list |
| `pro/` | the Jump to Flow and Unanswered Arguments panels |

## Uninstall

```bash
rm -rf ~/Applications/VLD\ FLOW.app
```

Saved flows are in `~/Library/WebKit/io.github.adhabnr-ux.vld-flow`; the archive is in `~/Library/Application Support/VLD FLOW`.

Built on Flower by Ashwagandhae and contributors. GPL-3.0, the same as Flower.
