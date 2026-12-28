# Apollo64 BBS for the Commodore 64

![Apollo64 V1.1 boot screen in VICE](docs/splash.png)

Apollo64 was the software behind Jeff Heaton’s Mission Control BBS in the 314 area code.

This project rebuilds **Apollo64 V1.1** on a single 1541 disk. The BBS still runs in Commodore BASIC V2 and 6510 assembly. The original repository snapshot is tagged `1989-classic-apollo64`. Both original D64s and the [original screenshots](apollo64.png) are preserved.

## Build

Run this in the project directory on macOS or Linux.

```sh
make
```

The result is **`build/apollo64.d64`**. The build uses Python 3.9 or newer, GNU Make, and 64tass. On the first run, Make downloads a pinned 64tass source archive, checks its SHA-256 digest and compiles it under `.tools/`. This requires curl, shasum, tar with xz support, and a C compiler. Later builds work offline. If 64tass is already installed, use `make TASS=64tass` to skip the download.

**Run a copy of the disk.** Apollo64 writes to its system disk. Each build replaces `build/apollo64.d64` with a fresh image containing the original board's data. Treat that historical data as private before putting a board online.

## Start the BBS

With VICE's `x64sc` on your path, run `make run`. This starts an NTSC C64 with a new writable disk in `build/session.*/` and prints the path. To resume that board, mount the same session disk again. Set `VICE=/path/to/x64sc` on the Make command line if needed.

On a C64, attach the disk as drive 8 and type

```basic
LOAD"*",8,1
RUN
```

1. Enter the time, AM or PM, month, day, and year. For 9:15 AM on December 28, 2026, enter `091500`, `A`, `12`, `28`, and `2026`, pressing Return after each answer. Four-digit years from 1900 through 2155 work. Two-digit years `80`–`99` mean 1980–1999 and `00`–`79` mean 2000–2079.
2. Press **Space** at the maintenance countdown. The original system disk lacks the `+OVL EVENT` program.
3. At the callers screen, press **L** for a local session. Press **Return**, then **Delete** at the graphics prompt. Apollo64 asks for a user ID or handle.

## Edit the BASIC

Open [src/apollo.bas](src/apollo.bas) in a text editor. For a first experiment, change the text inside the quotes on line 43030, save, and run `make` again. Keep the line numbers in ascending order. The tokenizer accepts uppercase BASIC, Apollo's `@` commands, named controls such as `{clr}` and `{white}`, shifted letters such as `{shift-A}`, and raw PETSCII bytes such as `{$93}`. See [the tokenizer](tools/basic.py) for the complete list.

The BASIC on the disk is also editable. On a freshly reset C64, use a working copy of the disk and type

```basic
LOAD"+APOLLO64",8
LIST 43030
```

Edit a numbered line and use `SAVE"MY EDIT",8` to keep a separate copy. The launcher looks for `+APOLLO64`. Use `BOOT` to run the BBS so the machine code and buffers are set up first. Changes made on the C64 stay on that disk. The next build reads the listings under `src/`.

## Check the build

| Command | What it checks |
| --- | --- |
| `make test` | BASIC tokenization, directory order, file contents, relative records, block allocation, resizing and reproducibility |
| `make classic` | The tests above plus a strict byte comparison with the 1989 release. The fixes intentionally change `INTERFACE`, `+APOLLO64` and `+OVL SYSOP 1`. |
| `make smoke` | Check the splash and sysop panel in VICE, then log in by handle and by user number. Both must reach BBS stats with the right handle on disposable disks. |
| `make integrity` | Run VICE with a 1541 and check the saved user records, feedback and catalogs, including a timeout and a full disk. |
| `make stability` | Exercise log flushes, feedback exits, invalid input, unreadable posts and Punter uploads in VICE. |
| `make correctness` | Check caller time and counts, the post office, download lookup, baud rates and saved sysop settings in VICE. |
| `make y2k` | Run the clock through midnight on New Year's Eve 1999 in VICE and verify leap years, saved dates and scans across centuries. |

The VICE tests run in console mode using temporary disk copies. They leave your session disks alone. Set `VICE=/path/to/x64sc` if needed. The longer suites boot several disks and can take a few minutes.

See [Recovery and disk layout](docs/recovery.md) for the source map, memory constraints, and known gaps in the archive.

## Jeff’s original project notes

This is a [BBS system](https://en.wikipedia.org/wiki/Bulletin_board_system) that I wrote back in the late 1980s.  This was to run the Mission Control BBS in area code 314, it still appears on a few [old BBS lists](http://happy.kiev.ua/pub/nodelist/old/nodelist/1990/nodelist.313).  The BBS is written about half in [CBM basic](https://en.wikipedia.org/wiki/Commodore_BASIC) and half in [6510 assembly code](https://en.wikipedia.org/wiki/MOS_Technology_6510) for speed. It spread from my Mission Control BBS to a number of other systems. This system was useful because it provided many of the features available in the Color 64 BBS system, but did not require a [1764 RAM Expansion Unit](https://en.wikipedia.org/wiki/Commodore_REU).

I did find two working .D64 image files of it on the net, I believe from another 314 area BBS.  All are included here.

Probably not of much use in this day and age, but this was one of my earliest attempts at a decent length program.  I do not miss line-number BASIC one bit!

## License

Copyright (c) 2026 [Jeff Heaton](https://www.heatonresearch.com)

[GNU Lesser General Public License, version 3 (LGPL v3)](LICENSE)
