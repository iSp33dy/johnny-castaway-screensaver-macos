# Johnny Castaway – macOS 15+

**English** · [Deutsch](README.md)

![Johnny Castaway screen saver](docs/preview.png)

> **Johnny Castaway** is the 1992 **Windows 3.1** screen saver by
> **Dynamix / Sierra On-Line** (Jeff Tunnell, Rich Rayl, Shawn Bird,
> Sherry Wheeler, Brian Hahn). This project is a native macOS 15+
> ScreenSaverView host for the open-source
> [johnny_web](https://github.com/khawkins98/johnny_web) engine.
> **The original game data is not included** (see [LEGAL.md](LEGAL.md)).

## Install

Requirements: macOS 15+, Xcode Command Line Tools, Node 24+, pnpm 10.

```bash
git clone https://github.com/iSp33dy/johnny-castaway-screensaver-macos.git
cd johnny-castaway-screensaver-macos
./install.sh
```

The installer clones the MIT engine, applies `patches/wide-stage.patch`,
downloads the original 1.44M floppy from the Internet Archive on this machine
for personal use, builds the saver and the "Johnny Castaway Optionen" app,
installs both, disables the macOS screen-saver clock and opens the settings.

Build only:

```bash
./install.sh --build-only
```

## Picture

The original **4:3** picture stays **1:1 and uncropped** in the centre.
The side areas are filled with a **time-of-day gradient** (day: cyan/blue,
night: deep blue) that matches the sky and sea – no stretching, no upscaling,
and none of the old mirroring that duplicated planes, boats or helicopters.

The macOS screen-saver clock is turned off (`showClock = false`). Sound is on
by default; the live preview stays muted.

## Options

macOS 15 no longer exposes the legacy `.saver` configure sheet in the screen
saver card, and the preview is a non-interactive snapshot. The working UI is
the app **`~/Applications/Johnny Castaway Optionen.app`** (sound, clock, CRT,
clouds, waves, holiday, story). Without the app the same values can be edited
in:

```
~/Library/Application Support/JohnnyCastaway/settings.json
```

Time of day and holiday are saved immediately on every change and written to
all container files so they are picked up reliably.

## Sources

- [Ken Hawkins – Rehabilitating Johnny Castaway for the browser](https://www.allaboutken.com/posts/20261019-johnny-castaway-browser/)
- [johnny_web](https://github.com/khawkins98/johnny_web) (MIT)
- [Original 1.44M disk image](https://archive.org/details/screen-antics-johnny-castaway-16-color-v1.01-int.-1.4.93-win3.1-1.44m)
- [Jeff Tunnell Q&A](https://jefftunnell.com/johnny-castaway-common-questions/),
  [Sierra Chest](https://sierrachest.com/index.php?a=games&id=255&title=johnny-castaway&fld=making)
- ScummVM DGDS (Vasco Costa and team), xesf/castaway, Hans Milling

Original artwork and data © 1992 Dynamix / Sierra On-Line. Personal use only;
do not redistribute. Not affiliated with the rights holders.
