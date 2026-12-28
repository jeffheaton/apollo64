"""Exercise Apollo's writers in VICE, then inspect the actual 1541 files."""

import sys

from tools.d64 import Disk, offset, system_disk
from tools.smoke import Monitor, RETURN, test_disk


def main_menu(handle="SYSOP"):
    m = Monitor()
    m.boot()
    m.login("1", handle)
    m.wait("get_key", line=6710)
    m.wait("get_key", RETURN, 2000)
    return m


def start_signup(m, name, duplicate=False):
    m.wait("get_key", "new" + RETURN, 6710)
    m.wait("reg_line", RETURN, 11010)
    m.wait("reg_line", name + RETURN, 10190 if duplicate else 11060)
    # The running status bar can overwrite the first row on later calls.
    if duplicate:
        m.expect("ALREADY A MEMBER")


def signup_details(m):
    m.wait("reg_line", "check" + RETURN, 11070)
    m.wait("reg_line", "test" + RETURN, 11080)
    m.wait("get_key", "555/555-1234" + RETURN, 6610)
    m.wait("reg_line", "n", 11240)


def finish_signup(m, number):
    signup_details(m)
    m.wait("get_key", "24" + RETURN, 11270)
    m.expect(f"AND YOUR ID# IS {number}.")


def timeout(m):
    # Advance the CIA idle clock after get_key has reset it. Let Apollo's
    # own timeout handler take the caller all the way back to the idle board.
    m.wait("wait_key")
    m.commands.append(f'> {m.labels["idle_minutes"]} 02')
    m.wait("timeout")
    m.wait(None, line=10030)
    m.expect("CALLERS.")


def fill_disk(image):
    # Mark all data blocks in use in the 1541 block availability map.
    for track in range(1, 36):
        if track != 18:
            pos = offset(18, 0) + 4 * track
            image[pos:pos + 4] = bytes(4)


def failed_signup(emulator):
    image = test_disk()
    fill_disk(image)
    m = Monitor()
    m.boot()
    start_signup(m, "unsaved")
    signup_details(m)
    m.wait(None, "24" + RETURN, 14500)
    m.expect("USER RECORD NOT SAVED")
    m.wait(None, line=10030)
    m.expect("CALLERS.")
    after = m.run(emulator, image, "signup on a full disk")
    if after.read("+USERLOG") != Disk(image).read("+USERLOG"):
        raise SystemExit("Failed signup changed the user log")
    print("VICE verified signup failure on a full disk", flush=True)


def registration(emulator):
    image = test_disk()
    before = Disk(image).read("+USERLOG")
    m = Monitor()
    m.boot()
    start_signup(m, "unfinished")
    m.expect("PICK A PASSWORD")
    timeout(m)
    after = m.run(emulator, image, "interrupted signup")
    if after.read("+USERLOG") != before:
        raise SystemExit("Interrupted signup changed the user log")

    # Let the real drive extend the REL file, including its side sector.
    m = Monitor()
    m.boot()
    for number, name in ((2, "first"), (3, "second")):
        start_signup(m, name)
        finish_signup(m, number)
        timeout(m)  # At the welcome prompt the account is already complete.
        if number == 2:
            m.local_call()
    saved = m.run(emulator, image, "completed signups")
    records = saved.read("+USERLOG")
    if len(records) != 720 or records[:240] != before:
        raise SystemExit("Adding two users damaged the user log")
    for start, name in ((240, b"FIRST"), (480, b"SECOND")):
        fields = records[start:start + 240].split(b"\r")
        if fields[:5] != [name, b"CHECK", b"?", b"10", b"10"] or fields[17] != b"NONE":
            raise SystemExit("Incomplete new user record or changed time allowance")

    # Record 2 begins in the last 14 data bytes of sector 1. Mark it deleted
    # without disturbing the next user or the drive's own record pointers.
    image = bytearray(saved.data)
    log = next(e for e in saved.entries() if e.name == "+USERLOG")
    pos = offset(*log.start) + 2 + 240
    image[pos:pos + 5] = b"EMPTY"
    m = Monitor()
    m.boot()
    start_signup(m, "second", duplicate=True)
    timeout(m)
    m.local_call()
    start_signup(m, "replacement")
    finish_signup(m, 2)
    m.wait(None, RETURN, 10270)
    m.expect("TOTAL CALLS")
    after = m.run(emulator, image, "reuse of a deleted record").read("+USERLOG")
    if (after[:240] != before or after[480:] != records[480:]
            or not after[240:].startswith(b"REPLACEMENT\r")):
        raise SystemExit("Reusing a deleted slot damaged the user log")
    print("VICE verified signup, timeout, duplicate detection and deleted slot reuse", flush=True)


def messages(emulator):
    image = test_disk()
    m = main_menu()
    m.wait("get_key", "f", 6610)
    m.wait("gr_line", "y", 20071)
    lines = [f"line{i}" for i in range(1, 45)]
    for i, text in enumerate(lines, 1):
        if i in (2, 44):
            m.wait("gr_line", "/u", 20071)
        if i < 44:
            m.wait("gr_line", text + RETURN, 20071)
        else:
            m.wait("get_key", text + RETURN, 2000)
    after = m.run(emulator, image, "feedback editor")
    before = Disk(image).read("+FEEDBACK")
    expected = b"".join(line.upper().encode() + b"\r" for line in lines) + b"\x01"
    saved = after.read("+FEEDBACK")
    if not saved.startswith(before) or not saved[len(before):].endswith(expected):
        raise SystemExit("Feedback changed prior data or lost text during /U or auto-save")
    print("VICE verified /U and all 44 saved feedback lines", flush=True)


def catalog_disk():
    # Construct two populated catalogs. Include all PETSCII bytes, embedded
    # NULs, sector boundaries and a final byte that isn't a carriage return.
    original = Disk(test_disk())
    header = original.read("+CATALOG 1")
    files = {
        "BOOT": original.read("BOOT"),
        "+CATALOG 1": header + bytes(range(256)) * 2 + b"END",
        "+CATALOG 2": header + b"OTHER FILE\r",
        "+CATALOGS": original.read("+CATALOGS") + b"OTHER\r0\r",
    }
    image = bytearray(system_disk(original, files))
    # system_disk packs its supplied files as PRGs in insertion order.
    for index in (1, 2, 3):
        image[offset(18, 1) + 32 * index + 2] = 0x81  # Closed SEQ.
    config = next(e for e in original.entries() if e.name == "+CONFIG")
    fields = original.read("+CONFIG").split(b"\r")
    if len(fields[4]) != 5:
        raise ValueError("unexpected system password length")
    pos = offset(*config.start) + 2 + sum(len(f) + 1 for f in fields[:4])
    image[pos:pos + 5] = b"CHECK"
    return image


def catalogs(emulator, edit, full=False):
    image = catalog_disk()
    if full:
        fill_disk(image)
    before = Disk(image)
    m = main_menu()
    m.wait("reg_line", "=", 40060)
    m.wait("get_key", "check" + RETURN, 2000)
    m.wait("reg_line", "1", 540)
    m.wait("get_key", "8" + RETURN, 891)
    m.wait("get_key", "y", 51080)
    if edit:
        m.wait("reg_line", "2", 60000)
        m.wait("reg_line", RETURN, 60000)  # Keep the number of disks.
        for disk in (1, 2):
            m.wait("reg_line", ("edited" if disk == 1 else "") + RETURN, 60000)
            for _ in range(5):
                m.wait("reg_line", RETURN, 60000)
            m.wait("get_key", RETURN, 61010)
            if disk == 1:
                m.wait("reg_line", "y", 60000)
            else:
                m.wait("get_key", "y", 51080)
    m.wait("get_key", "7" if edit else "6", 61010)
    m.wait("get_key", RETURN, 61010)
    m.expect("IS THIS OKAY")
    m.wait("get_key", "y", 50020 if full else 51080)
    m.expect("SAVE FAILED" if full else "CONFIG PROGRAM")
    case = "full disk" if full else ("edited header" if edit else "unchanged save")
    after = m.run(emulator, image, f"catalogs, {case}")
    files = ("+CATALOG 1", "+CATALOG 2", "+CATALOGS", "+CONFIG", "+MESSAGE BASE")
    expected = {name: before.read(name) for name in files}
    if edit and not full:
        expected["+CATALOG 1"] = expected["+CATALOG 1"].replace(b"GENERAL", b"EDITED", 1)
        expected["+CATALOGS"] = b"EDITED\r0 \rOTHER\r0\r"
    for name, content in expected.items():
        if after.read(name) != content:
            raise SystemExit(f"Unexpected change to {name} during {case}")
    if any(e.name in ("+A64.NEW", "+A64.OLD") for e in after.entries()):
        raise SystemExit(f"Temporary file left on disk during {case}")
    print(f"VICE verified catalogs on {case}", flush=True)


def integrity(emulator):
    registration(emulator)
    failed_signup(emulator)
    messages(emulator)
    catalogs(emulator, edit=False)
    catalogs(emulator, edit=True)
    catalogs(emulator, edit=True, full=True)


if __name__ == "__main__":
    integrity(sys.argv[1])
