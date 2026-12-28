# Recovery and disk layout

The reference is the pair of disk images included at Git tag `1989-classic-apollo64`. The original README describes them as copies found online, possibly from another BBS in the 314 area code. A match here establishes what is on those disks. It cannot establish exactly what ran on Mission Control.

## Where to make changes

| Disk file | Source | Purpose |
| --- | --- | --- |
| `BOOT` | [boot.bas](../src/boot.bas) | Listable startup program and the original PETSCII splash |
| `INTERFACE` | [interface.asm](../src/interface.asm) | 6510 routines, including the `@` commands, interrupt handler, display and modem I/O |
| `+APOLLO64` | [apollo.bas](../src/apollo.bas) | Main BBS in BASIC V2, including setup, calls, messages and transfers |
| `+OVL SYSOP 1` | [sysop.bas](../src/sysop.bas) | BASIC configuration overlay |
| `+PRT 1` | [punter.asm](../src/punter.asm) | Punter file transfer routines, loaded at `$A000` |

The original listings remain in the repository for historical reference. Some PETSCII control codes were lost in `a64_bas.txt`. The older `a64-interface.asm` lacks, among other things, the disk release's `@F` field reader and `@L` overlay loader. The recovered assembly has reconstructed names and comments. The byte comparison tests the generated code, not the interpretation of each label.

## How the disks were recovered

* The active `BOOT` on side 1 loads at `$02C0`. Its packed data begins at `$08F0`. The expanded image starts at `$0801` and ends at `$CFFE`. The compiled startup program occupies the low part of that image. The BBS needs the code under BASIC ROM at `$B000–$B967` and the interface at `$C000–$CFFE`. The original `SCREEN` file adds 138 bytes at `$BD00`. [The classic check](../tools/classic.py) expands the original only for comparison.
* An older, deleted copy of `BOOT` survives on side 1 starting at track 17, sector 6. Its uncompiled BASIC explains the startup sequence and preserves the PETSCII artwork. The new loader reuses that artwork and replaces the disk swap with a single-disk startup. There is no warm-start vector trick, compiled loader, or packed executable in the build.
* Side 2 already contains the complete tokenized BASIC programs. The main file has 850 lines and the sysop overlay has 217. The build preserves even the four unused bytes after the overlay's end marker. The [tokenizer](../tools/basic.py) reconstructs the line links, numeric tokens and PETSCII directly from printable source.

## How startup works

1. The directory starts with `BOOT`, a regular BASIC program at `$0801`. It loads `INTERFACE` at its own address using `,8,1`. BASIC restarts the loader with `A=1` and skips the splash.
2. `SYS49152` installs the interface. The loader moves the BASIC start to `$0F01`, leaving room for the message index at `$0800–$0BFF` and the receive, transmit and utility buffers at `$0C00–$0EFF`.
3. Like the surviving original loader, it prints `LOAD"+APOLLO64",8` and `RUN` on the appropriate screen rows, then queues two Return keys. This lets the BASIC ROM relocate the program, relink it and set up variables for its actual length. Keep the screen positions in lines 630–640 intact when editing the splash.
4. The main program reads `+CONFIG`, `+HOLD`, `+DATA` and `+MESSAGE BASE` and asks for the time. The original modem interface is unchanged.

## Editing constraints

* The main file has the conventional `$0801` header. Once relocated, its first free byte is `$8430`. Variables, arrays and strings also need space below `$A000`. The build rejects outright overlaps, but the remaining memory is shared.
* The sysop overlay loads over the front of the main program while its variables remain resident. The overlay must fit inside the main program. The assembly routine `run_overlay` assumes the seven arrays in BASIC lines 60010–60020 occupy 449 bytes. Review that constant before changing their dimensions.
* The new directory and block availability map are built from scratch. [The disk builder](../tools/d64.py) retains the system data from side 2 at its original sector addresses, including the relative user file and its side sector. It corrects the block count for `+FEEDBACK` and leaves unallocated sectors empty. It does not copy deleted files into the new image.
* The archived disk lacks the event and network overlays referenced as `+OVL EVENT`, `+OVL NET1` and `+OVL NET2`. Optional greeting files such as `+TITLE 1` and `+AUTO` are absent too. The rebuild does not invent replacements. The [VICE test](../tools/smoke.py) exercises the local path through the user ID prompt. Modem calls, transfers and extended sessions require separate testing.
