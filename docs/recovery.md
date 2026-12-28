# Recovery and disk layout

The reference is the pair of disk images included at Git tag `1989-classic-apollo64`. The original README describes them as copies found online, possibly from another BBS in the 314 area code. A match here establishes what is on those disks. It cannot establish exactly what ran on Mission Control.

## Where to make changes

| Disk file | Source | Purpose |
| --- | --- | --- |
| `BOOT` | [boot.bas](../src/boot.bas) | Listable startup program and splash with the original PETSCII logo |
| `INTERFACE` | [interface.asm](../src/interface.asm) | 6510 routines, including the `@` commands, interrupt handler, display and modem I/O |
| `+APOLLO64` | [apollo.bas](../src/apollo.bas) | Main BBS in BASIC V2, including setup, calls, messages and transfers |
| `+OVL SYSOP 1` | [sysop.bas](../src/sysop.bas) | BASIC configuration overlay |
| `+PRT 1` | [punter.asm](../src/punter.asm) | Punter file transfer routines, loaded at `$A000` |

The version is display text in four places. See line 510 in both `boot.bas` and `sysop.bas`, `VR$` on line 60000 in `apollo.bas`, and `panel_title` in `interface.asm`. The old number after V1.0 was a license serial. The open source build omits it.

The original listings remain in the repository for historical reference. Some PETSCII control codes were lost in `a64_bas.txt`. The older `a64-interface.asm` lacks, among other things, the disk release's `@F` field reader and `@L` overlay loader. The recovered assembly has reconstructed names and comments. The byte comparison tests the generated code, not the interpretation of each label.

## How the disks were recovered

* The active `BOOT` on side 1 loads at `$02C0`. Its packed data begins at `$08F0`. The expanded image starts at `$0801` and ends at `$CFFE`. The compiled startup program occupies the low part of that image. The BBS needs the code under BASIC ROM at `$B000–$B967` and the interface at `$C000–$CFFE`. The original `SCREEN` file adds 138 bytes at `$BD00`. [The classic check](../tools/classic.py) expands the original only for comparison.
* An older, deleted copy of `BOOT` survives on side 1 starting at track 17, sector 6. Its uncompiled BASIC explains the startup sequence and preserves the PETSCII artwork. The new loader reuses that artwork and replaces the disk swap with a single-disk startup. There is no warm-start vector trick, compiled loader, or packed executable in the build.
* Side 2 already contains the complete tokenized BASIC programs. The original main file has 850 lines and the sysop overlay has 217. The build preserves even the four unused bytes after the overlay's end marker. The [tokenizer](../tools/basic.py) reconstructs the line links, numeric tokens and PETSCII directly from printable source.

## How startup works

1. The directory starts with `BOOT`, a regular BASIC program at `$0801`. It loads `INTERFACE` at its own address using `,8,1`. BASIC restarts the loader with `A=1` and skips the splash.
2. `SYS49152` installs the interface. The loader moves the BASIC start to `$0F01`, leaving room for the message index at `$0800–$0BFF` and the receive, transmit and utility buffers at `$0C00–$0EFF`.
3. Like the surviving original loader, it prints `LOAD"+APOLLO64",8` and `RUN` on the appropriate screen rows, then queues two Return keys. This lets the BASIC ROM relocate the program, relink it and set up variables for its actual length. Keep the screen positions in lines 630–640 intact when editing the splash.
4. The main program reads `+CONFIG`, `+HOLD`, `+DATA` and `+MESSAGE BASE` and asks for the time. The original modem interface is unchanged.

## Handle lookup fix

The original BASIC stopped reading a handle match after the first field. Login could then reach line 10211 with an empty name and call `ASC("")`. Lines 6070–6071 now call the same record reader at 3001 as numeric lookup. It repositions the open relative file at the matched record, loads the fields into the caller's selected user array and closes the file. The search still scans handles in order.

The [VICE test](../tools/smoke.py) uses temporary credentials on disposable disk copies and verifies that both login methods reach the stats screen and populate the status panel. The 1989 disks remain unchanged. For a byte-identical comparison of the original programs, the pre-fix source build is at commit `c9c0760`.

## Protecting board data

* **User records.** Registration keeps the pending slot in `NI%`. It remembers the first deleted record while checking later handles for duplicates. `ID%` stays zero until the stats screen, so a timeout cannot write an unfinished account or change a new account's initial time allowance. Lines 3100–3120 check the 240-byte limit including all 18 field terminators before writing `+USERLOG`. Error 51 means the record is too long. The editor checks the requested field and permissions before changing the record.
* **Messages.** The shared editor counts a line after storing the text. Slash commands such as `/U` leave the line count alone. Line 44 is included when the editor saves automatically.
* **Catalogs.** The sysop overlay requires an explicit **Y** to save. It skips unchanged catalogs and copies all bytes after the six header fields when a header changes. The catalog index is saved after the catalogs. File area edits leave the message base alone.

The overlay stages one file at a time on the selected drive. It needs space for the new copy. It checks drive status before renaming the original to `+A64.OLD`, installing `+A64.NEW` and removing the backup. Earlier files can already be updated if a later one fails. If an interruption leaves either temporary file behind, back up the disk and inspect those files before retrying.

Run `make integrity` to [exercise the fixes](../tools/integrity.py) on disposable VICE disks. The tests drive the actual BASIC prompts, advance the emulated idle clock for timeouts and inspect the resulting D64 files after VICE exits.

## Stability checks

Run `make stability` for the [VICE regression tests](../tools/stability.py).

* **Command log.** The 240-byte flush uses channels 12 and 13 so it preserves the selected command, its drive and its open channels. The tests vary the test handle by one character to reach 239, 240 and 241 bytes with the same command sequence. Login failures record the user number. The test checks that neither successful nor failed verification answers appear in `+LOG`. Existing log files can still contain old entries.
* **Feedback.** Sending, declining and canceling feedback return to the menu that requested it. The logoff test tries all three before leaving the board and checks that only the submitted message was appended.
* **Messages.** A failed open or invalid header skips the post without deleting its file or index entry. The test gives the first post the wrong disk file type, reads the next one and compares both files and the index in C64 memory. The assembly reader still accepts either a byte of `$01` or physical EOF at the end of a message body. It cannot always detect a truncated body.
* **Uploads.** Punter receives into `+A64.UP` on the destination disk. Apollo checks the receiver and drive results before renaming the file and granting credit. A preexisting staging file blocks uploads. Inspect it before removing it after a power failure. The tests feed packets into the emulated KERNAL receive buffer and simulate carrier loss during the final handshake. They check the file, catalog, activity log and credits. This leaves the original 6510 receiver in control of the transfer result. Physical modem timing remains untested.
* **Input.** The tests enter zero and then 300 baud in MiniTerm, and try Delete on an empty sysop ad before editing it.

## Caller and sysop behavior

Run `make correctness` for the [VICE regression tests](../tools/correctness.py). Each test boots a disposable disk with a stock NTSC C64 and a 1541.

* **Session time.** Field 4 of `+USERLOG` is the daily allowance. Field 5 holds the minutes remaining. A same-day login resumes field 5, and a different date restores field 4. The live timer at 835 holds 0–255 minutes. An expired caller goes to logoff before the mailbox check. Unlimited accounts keep `N/A`.
* **Daily totals.** The idle screen and login stats use the same caller count. Address 851 holds the low byte and 853 holds the high byte. Both survive a BASIC restart and the existing midnight routine clears them. Address 850 is the maintenance flag. The post counter at 852 stops at 255 because zero can trigger a network call.
* **Messages.** Post office choice 3 sends feedback and 4 reads mail. Read and post accept only the bases available at the caller’s access level. An empty or invalid list returns to the main menu. The sysop command list labels `*` as Edit Stats, matching the disk menus.
* **Downloads.** Single and multiple downloads share one lookup. It accepts an exact filename or a list number, including the last entry. It recognizes either order of the reverse-video and yellow codes and both separators before the file type. The tests check selection through the Punter send prompts. They do not require a remote modem.
* **Modem.** The BBS baud command, MiniTerm and the sysop maximum accept whole numbers from 50 to 600, plus 1200 and 2400. Press Return at the BBS baud prompt to cancel. Edit the modem initialization string with **A** under **Misc Stuff**.
* **Saved settings.** Lowest Message updates the fourth field of `+HOLD`. Changing it alone leaves `+MESSAGE BASE` intact. A network password adds one optional line after the maximum baud rate in `+CONFIG`. Older disks work without it. Return keeps a password, and `-` clears the network password and removes its line. Both passwords are masked on screen and stored as plain text on disk. Use **Back Stats to Disk** and confirm with **Y** to save. Apollo checks for the optional network overlays before trying to load them.

## Dates and the C64 clock

Enter a four-digit year at startup or in the sysop time editor. For old records and two-digit input, Apollo treats `80`–`99` as 1980–1999 and `00`–`79` as 2000–2079. This preserves dates from the original board. Use all four digits outside that window.

| Location | Date format |
| --- | --- |
| Last login in `+USERLOG`, field 3 | New saves use eight digits, `YYYYMMDD`, within the existing 240-byte REL record. The reader expands valid dates for display and comparison. |
| Messages, feedback, activity log and upload listings | New timestamps use `MM/DD/YYYY`. Shortening `A.M.` and `P.M.` to `AM` and `PM` keeps the timestamp the same width on a 40-column screen. |
| New Scan | Accepts old and new dates, including mixed catalog entries. Return uses the caller's last login. Only uploads strictly after the cutoff qualify. |

The build retains the archived records byte for byte. A caller's record changes when the running board saves it. Back up a session before using it with an older Apollo release, which expects two-digit dates.

The BASIC call `SYS49209,Z$,Z$` accepts `MM/DD/YY`, `MM/DD/YYYY` or `YYYYMMDD`. It returns the date as `MM/DD/YYYY` and puts the month, day and years since 1900 at 864–866. Invalid input leaves the destination string alone and sets 864 to zero. The parser and the midnight interrupt share one Gregorian month-length routine. BASIC line 9800 uses a sortable key with 512 slots per year and 32 per month.

The year byte at 862 covers 1900–2155. At the upper limit, the date stays at December 31, 2155 and daily counters still reset. The interrupt watches CIA 2 advance from 11:59 PM to midnight. Address 863 prevents a manual clock change from counting as a new day.

Run `make y2k` for the [VICE calendar tests](../tools/y2k.py). The suite enters 11:59:59 PM on December 31, 1999 at the normal prompts, then checks the date, KERNAL clock and daily counters. It also exercises century leap rules, the sysop clock, a full user record and catalogs with both date widths.

## Cursor and 1541 timing

During a disk operation, the VIC-II could fetch the cursor sprite and character data at the same time, delaying the C64 long enough to miss the 1541's end-of-information signal. This could leave the KERNAL waiting at `$ED58` while opening a file. Apollo now enables the cursor sprite during keyboard input and MiniTerm and disables it before returning to disk work. The calendar test checks the sprite register during login and the next disk command.

## Editing constraints

* The main file has the conventional `$0801` header. Once relocated, its first free byte is `$0F01` plus the PRG length minus the two-byte header. Variables, arrays and strings also need space below `$A000`. The build rejects outright overlaps, but the remaining memory is shared.
* The sysop overlay loads over the front of the main program while its variables remain resident. The overlay must fit inside the main program. The assembly routine `run_overlay` assumes the seven arrays in BASIC lines 60010–60020 occupy 449 bytes. Review that constant before changing their dimensions.
* The new directory and block availability map are built from scratch. [The disk builder](../tools/d64.py) retains the system data from side 2 at its original sector addresses, including the relative user file and its side sector. It corrects the block count for `+FEEDBACK` and leaves unallocated sectors empty. It does not copy deleted files into the new image.
* The archived disk lacks the event and network overlays referenced as `+OVL EVENT`, `+OVL NET1` and `+OVL NET2`. Optional greeting files such as `+TITLE 1` and `+AUTO` are absent too. The rebuild does not invent replacements. Modem calls, transfers and extended sessions require separate testing.
