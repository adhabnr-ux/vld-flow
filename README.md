# VLD FLOW

A flowing app built only for **varsity Lincoln-Douglas** on the national circuit. It's [Flower](https://github.com/Ashwagandhae/debate-flow) locked to LD, with tools for the middle of a round:
- a speech checklist of what to answer, extend and watch
- a list of every unanswered or dropped argument
- two sheets: 1AC and 1NC
- No settings: notes always open, timer sounds always on
- Icon: Abraham Lincoln and Stephen A. Douglas, the debaters of 1858 (public-domain photographs, credits in `assets/CREDITS.md`)
- the timers on the keyboard

A 2.8 MB native Mac app.

![Speech checklist planning a 1AR: the DA still needs an answer, and the NC dropped C1, so extend it](docs/speech-checklist.png)

## Install

On a Mac (macOS 12 or newer, Apple Silicon or Intel), open **Terminal** and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/vld-flow/main/install.sh | bash
```

That installs VLD FLOW to your own `~/Applications` and opens it. No admin password, no Xcode, no Homebrew. Run the same command again to update; your flows are kept.

- **Verified download:** the installer checks the app against the SHA-256 written in [`install.sh`](install.sh), then signs it on your Mac.
- **Safe for other apps:** it never replaces an app it didn't install, including the original Flower desktop app.
- **Coming from Flower Plus:** your flows and Flow Archive move over automatically, and the old app goes to the Trash.
- **School networks:** if GitHub's download server is blocked, the installer fetches the same file from the cdn.jsdelivr.net mirror, and it retries with the Mac's keychain certificates when the network inspects secure traffic. If it still fails, it says which step stopped and saves `VLD FLOW install log.txt` to the Desktop.

If the command itself fails before printing anything (the network blocks raw.githubusercontent.com, or shows an SSL certificate error), use one of these instead:

```bash
curl -fsSL https://cdn.jsdelivr.net/gh/adhabnr-ux/vld-flow@main/install.sh | bash
```

```bash
CURL_SSL_BACKEND=secure-transport curl -fsSL https://raw.githubusercontent.com/adhabnr-ux/vld-flow/main/install.sh | bash
```

### Windows, Chromebook or any other computer

Open this in Chrome or Edge:

**https://adhabnr-ux.github.io/vld-flow/**

It's the same app in a browser, with nothing to install and no admin rights needed. After it loads once, it keeps working with no internet. To give it its own window and icon, use the install button at the right end of the address bar (Chrome) or ⋯ › Apps › Install (Edge).

- **Flows are saved in that browser**, the 20 most recent. Use File › download as JSON to keep a round or move it to another computer. The Mac app's Flow Archive isn't available here.
- **The round tools are in the File button**: New round, Speech checklist, Unanswered arguments and Jump to flow.
- **Keys:** browsers keep Ctrl+T, Ctrl+N and Ctrl+1/2 for their tabs, so the speech timer is Alt+T and New round is Alt+N. Ctrl+P (your prep), Ctrl+L (checklist), Ctrl+U (unanswered), Ctrl+K (jump) and Ctrl+] (next speech) match the Mac app. Click the timers in the sidebar to run either side's prep.

## Built for LD

Nothing to set up and nothing to switch: there is no debate-style or substyle setting, and VLD FLOW refuses to open a flow file or saved flow from any other format.

| | |
|---|---|
| Sheets | **AC** (AC · NC · 1AR · 2NR · 2AR), **NC** (NC · 1AR · 2NR · 2AR), **1AR** and **2NR** for new arguments in the rebuttals |
| Sheets | Two: **1AC** (AC, NC, 1AR, 2NR, 2AR columns) and **1NC** (NC, 1AR, 2NR, 2AR). Nothing else in the sidebar's add list. |
| Speech timer | AC 6:00, CX 3:00, NC 7:00, CX 3:00, 1AR 4:00, 2NR 6:00, 2AR 3:00 |
| Prep | 4:00 aff, 4:00 neg |

## Mid-round

| Shortcut | What it does |
|---|---|
| ⌘⇧N | **New round**. Pick your side (required), then optionally the opponent, judge and round. You get fresh AC and NC sheets, and the round details go at the top of your notes. The window title becomes "Aff vs Jane Doe, Round 4". The last round stays in Saved flows and the Flow Archive. |
| ⌘L | **Speech checklist** for the speech you're about to give (or pick one), with a big clock. It has three lists to tick off as you go: **Answer** (their arguments still waiting on this speech), **Extend** (your arguments they dropped) and **Watch** (their arguments you dropped, which they'll extend). Click any item to jump to it. |
| ⌘U | **Unanswered arguments**: every argument with no response yet, with dropped ones on top, the rest grouped by the speech that has to answer them. Filter by aff or neg. |
| ⌘K | **Jump to flow**: type part of a sheet name or anything you flowed. |
| ⌘P | Start or pause **your** prep (from the side you picked) |
| ⌘1 / ⌘2 | Start or pause aff prep / neg prep |
| ⌘T / ⌘] | Start or pause the speech timer / next speech |

![Round setup: your side is required, everything else is optional](docs/new-round.png)

- **Timer alerts:** a soft tick at 30 seconds left and a chime at 0:00, plus a Dock bounce if VLD FLOW is in the background.
- **Nothing is lost:** every flow is saved the moment you close the window. Each round is also kept as a file in the Flow Archive (File › Show Flow Archive), so the 20-flow limit never deletes anything.
- **Opening flows:** File › Open Flow… (⌘O) opens any LD flow JSON, including LD flows from the Flower website.
- **Kept from Flower:** cross-outs, bold, extensions, and the Excel export (fixed for two same-named flows). The sidebar's top row is only the file button: no help, share or settings. There's no toolbar above the flow; undo, bold, cross-out, extend and the rest stay on the keyboard. Every mid-round shortcut is listed in the menu bar.

![A sample round in dark mode, with notes open](docs/flow-dark.png)

Offline by design: no tracking, and the page can't reach the internet except for Flower's own partner sharing.

## How it compares

| | Flower (desktop app) | VLD FLOW |
|---|---|---|
| Debate formats | 11, picked in Settings | varsity LD only |
| App size | 254 MB | 2.8 MB |
| Peak memory during self-test | ~435 MB | ~220 MB |
| Runs on | Mac, Windows, Linux | Mac only |
| Round setup, speech checklist, unanswered/dropped list, jump, my-prep and timer keys, 30 s warning | no | yes |
| Settings | many | none: notes always open |
| Opens flows from other formats | yes | no, LD only |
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

It also writes the browser version to `dist/web`. `node scripts/serve-web.mjs dist/web` serves it locally, and `scripts/publish-web.sh` publishes it to GitHub Pages.

Add `--no-install` to stop after the zip. Set `FLOWER_SMOKE_SNAPSHOT=<folder>` to also save light and dark screenshots from the self-test.

The self-test launches the app with throwaway storage and checks:
- **The basics:** secure context, storage and WebRTC work, and remote requests are blocked.
- **Excel export:** two same-named flows export correctly.
- **Archive and jump:** the archive file is written, and jump-to-flow finds both names and box text.
- **LD lock:** only LD sheets and speeches are offered, and a policy flow file is refused.
- **Unanswered list:** an untouched AC argument is listed as needing an answer in the NC.
- **Timers:** the speech timer starts and pauses from the keyboard.
- **New round:** the setup asks for a side first, and the round creates exactly an AC and an NC sheet and sets the title.
- **Speech checklist:** planning the NC, the untouched AC argument is listed under "Answer".
- **Your prep, notes and settings:** ⌘P runs only your side's prep, the notes panel is open, and there is no settings button or saved settings.

To publish a new version, upload the zip to a release, then update `TAG` and `SHA` in `install.sh`.

| Path | What it is |
|---|---|
| `shell/main.swift` | the native app: file server, windows, menus, downloads, save-on-close, archive, timer alerts, self-test |
| `patches/common.mjs` | offline build, no analytics, share links, Excel fix, save-on-close |
| `patches/pro.mjs` | archive, timer alert, jump-to-flow and open-file hooks |
| `patches/ld.mjs` | the LD lock, LD sheets (1AC, 1NC) and times, 30 s warning, timer keys, round setup, LD-only file guard |
| `pro/ld.ts` | LD rules shared by the panels: what counts as LD, unanswered and dropped, speakers |
| `pro/web.ts` | browser version: round tools in File, keyboard shortcuts, Web Audio timer chime |
| `web/sw.js` | browser version's offline cache |
| `pro/*.svelte` | Jump to Flow, Unanswered Arguments, Round Setup and Speech Checklist panels |

## Uninstall

```bash
rm -rf ~/Applications/VLD\ FLOW.app
```

Saved flows are in `~/Library/WebKit/io.github.adhabnr-ux.vld-flow`; the archive is in `~/Library/Application Support/VLD FLOW`.

Built on Flower by Ashwagandhae and contributors. GPL-3.0, the same as Flower.
