"""Boot a disposable copy on a stock NTSC C64 and 1541 in VICE."""

from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from tools.d64 import Disk, offset

RETURN = r"\x0d"


def labels(program):
    listing = Path(f"build/{program}.lbl").read_text()
    return dict(re.findall(r"^(\w+)\s*=\s*(\$[0-9a-fA-F]+)", listing, re.MULTILINE))


class Monitor:
    """Queue keystrokes at actual C64 prompts, independent of host speed."""

    def __init__(self):
        self.labels = labels("interface")
        self.commands = []
        self.checks = []

    def wait(self, label, keys="", line=None, *, condition=None):
        # $A7AE is the BASIC statement loop. $39/$3A identify the current
        # line, also useful to distinguish calls into the same input routine.
        address = self.labels[label] if label else "$a7ae"
        command = f"break exec {address}"
        if line is not None:
            command += (f" if (@cpu:$39 == ${line & 255:02x})"
                        f" && (@cpu:$3a == ${line >> 8:02x})")
        if condition:
            command += (" && " if line is not None else " if ") + condition
        self.commands.append(command)
        if keys:
            self.commands.append(f"keybuf {keys}")
        self.commands.extend(["x", "delete 1"])

    def expect(self, expected, region="$0400 $07e7", *, absent=False):
        """Find screen text or compare a memory range with exact bytes."""
        name = f"check{len(self.checks)}.bin"
        self.commands.append(f'bsave "{name}" 0 {region}')
        self.checks.append((name, expected, absent))

    def boot_to_idle(self, start_time="091500", *, date="09/18/89", period="a"):
        self.wait("reg_line")
        self.expect("PLEASE ENTER TIME(HHMMSS)>")
        month, day, year = date.split("/")
        for answer in (start_time, period, month, day):
            self.wait("reg_line", answer + RETURN)
        self.wait(None, year + RETURN, 55311)
        self.wait(None, r"\x20", 10030)  # Skip the missing EVENT overlay.
        self.expect("CALLERS.")

    def boot(self):
        self.boot_to_idle()
        self.local_call()

    def local_call(self):
        self.wait("get_key", "l", 10110)
        self.wait("get_key", RETURN, 10127)
        self.wait("reg_line", r"\x14", 6010)
        self.expect("PLEASE ENTER USER ID#")

    def login(self, user, handle="SYSOP"):
        self.wait("reg_line", user + RETURN, 10190)
        self.wait("reg_line", "check" + RETURN, 10208)
        self.wait(None, "1234" + RETURN, 10270)
        self.expect("BBS STATS")
        self.expect(handle, "$02bc $02c5")  # Handle in the status panel.

    def run(self, emulator, image, case, *, cycles=400_000_000):
        executable = shutil.which(emulator)
        if not executable:
            raise SystemExit("Install VICE or set VICE=/path/to/x64sc")
        with tempfile.TemporaryDirectory() as directory:
            temp = Path(directory)
            (temp / "test.d64").write_bytes(image)
            script = "\n".join([*self.commands, "quit", ""])
            (temp / "boot.mon").write_text(script, encoding="ascii")
            result = subprocess.run([
                str(Path(executable).resolve()), "-default", "-console", "-silent",
                "-warp", "+sound", "-ntsc", "-drive8type", "1541", "-drive8truedrive",
                "+trapdevice8", "-8", "test.d64", "-keybuf", r'load"*",8,1\nrun\n',
                "-limitcycles", str(cycles), "-initbreak", "reset", "-moncommands", "boot.mon",
            ], cwd=temp, stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
            if result.returncode:
                raise SystemExit((result.stdout + result.stderr).decode(errors="replace")
                                 + f"\nVICE failed during {case}")
            for name, prompt, absent in self.checks:
                dump = temp / name
                if not dump.exists():
                    raise SystemExit(f"{case} failed: missing VICE dump {name}")
                data = dump.read_bytes()
                if isinstance(prompt, bytes):
                    if (data == prompt) == absent:
                        raise SystemExit(f"{case} failed: unexpected memory contents in {name}")
                    continue
                # Ignore the character set and reverse video bits in screen RAM.
                expected = bytes(ord(c) & 63 for c in prompt)
                found = expected in bytes(b & 63 for b in data)
                if found == absent:
                    problem = "unexpected" if absent else "missing"
                    raise SystemExit(f"{case} failed: {problem} {prompt} in {name}")
            return Disk((temp / "test.d64").read_bytes())


def test_disk(handle="SYSOP"):
    # Give record 1 test credentials only on the disposable disk. Keep the
    # original record length and the 1541 relative file's side sector intact.
    image = bytearray(Path("build/apollo64.d64").read_bytes())
    disk = Disk(image)
    log = next(e for e in disk.entries() if e.name == "+USERLOG")
    start = offset(*log.start) + 2
    size = log.metadata[2]
    fields = image[start:start + size].split(b"\r")
    fields[0] = handle.encode("ascii")
    fields[1] = b"CHECK"
    fields[6] = b"555-555-1234"
    record = b"\r".join(fields).ljust(size, b"\r")
    if len(record) != size:
        raise ValueError("unexpected user record layout")
    image[start:start + size] = record
    return image


def smoke(emulator):
    image = test_disk()
    for login in ("sysop", "1"):
        monitor = Monitor()
        # The splash must survive setup of the queued LOAD/RUN and help panel.
        monitor.wait(None, line=660)
        monitor.expect("COPYRIGHT (C) 2026 BY JEFF HEATON")
        monitor.expect("LGPL V3  -  WWW.HEATONRESEARCH.COM", "$06d0 $06f7")  # Row 18.
        monitor.expect("(C) 2026 JEFF HEATON  -  LGPL V3", "$07c0 $07e7")
        monitor.boot()
        monitor.login(login)
        monitor.expect("RUNNING: APOLLO64 V1.1 LGPL V3")
        monitor.run(emulator, image, f"login as {login}")
        print(f"VICE reached BBS stats as SYSOP using {login}", flush=True)


if __name__ == "__main__":
    smoke(sys.argv[1])
