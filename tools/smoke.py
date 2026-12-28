"""Boot a disposable copy on a stock NTSC C64 and 1541 in VICE."""

from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


def monitor_commands(labels):
    # The ROM statement loop at $A7AE exposes the current BASIC line in $39/$3A.
    # Watch the time prompt, skip the missing EVENT overlay, then log in locally.
    def at_line(number):
        return (f"break exec $a7ae if (@cpu:$39 == ${number & 255:02x}) "
                f"&& (@cpu:$3a == ${number >> 8:02x})")

    return rf"""break exec {labels['reg_line']}
x
bsave "time.bin" 0 $0400 $07e7
keybuf 091500\x0d
x
keybuf a\x0d
x
keybuf 09\x0d
x
keybuf 18\x0d
x
keybuf 89\x0d
delete 1
{at_line(55311)}
x
keybuf \x20
delete 1
{at_line(10030)}
x
bsave "waiting.bin" 0 $0400 $07e7
delete 1
break exec {labels['get_key']}
keybuf l
x
keybuf \x0d
x
keybuf \x14
delete 1
break exec {labels['reg_line']}
x
bsave "login.bin" 0 $0400 $07e7
quit
"""


def smoke(emulator):
    executable = shutil.which(emulator)
    if not executable:
        raise SystemExit("Install VICE or set VICE=/path/to/x64sc")
    labels = dict(re.findall(r"^(\w+)\s*=\s*(\$[0-9a-fA-F]+)",
                             Path("build/interface.lbl").read_text(), re.MULTILINE))
    with tempfile.TemporaryDirectory() as directory:
        temp = Path(directory)
        shutil.copyfile("build/apollo64.d64", temp / "test.d64")
        (temp / "boot.mon").write_text(monitor_commands(labels), encoding="ascii")
        result = subprocess.run([
            str(Path(executable).resolve()), "-default", "-console", "-silent",
            "-warp", "+sound", "-ntsc", "-drive8type", "1541", "-drive8truedrive",
            "+trapdevice8", "-8", "test.d64", "-keybuf", r'load"*",8,1\nrun\n',
            "-limitcycles", "400000000", "-initbreak", "reset", "-moncommands", "boot.mon",
        ], cwd=temp, stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
        if result.returncode:
            raise SystemExit((result.stdout + result.stderr).decode(errors="replace")
                             + "\nVICE failed to reach the login prompt")
        for name, prompt in (("time", "PLEASE ENTER TIME(HHMMSS)>"),
                             ("waiting", "CALLERS."),
                             ("login", "PLEASE ENTER USER ID#")):
            # Ignore the character set and reverse video bits in screen RAM.
            expected = bytes(ord(c) & 63 for c in prompt)
            dump = temp / f"{name}.bin"
            if not dump.exists() or expected not in bytes(b & 63 for b in dump.read_bytes()):
                raise SystemExit(f"Missing {name} prompt in VICE: {prompt}")
            print(f"VICE reached {prompt}")


if __name__ == "__main__":
    smoke(sys.argv[1])
