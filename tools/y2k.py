"""Exercise the C64 calendar, on-disk timestamps and New Scan through VICE."""

from datetime import date, timedelta
import sys

from tools.d64 import Disk, offset, system_disk
from tools.integrity import catalog_disk, main_menu
from tools.smoke import Monitor, RETURN, test_disk


def check_date(m, current, state=0):
    m.expect(bytes((current.day, current.month)), "$033f $0340")
    m.expect(bytes((current.year - 1900, state)), "$035e $035f")


def transition(m, current, *, midnight=True):
    # Start CIA 2 at 11:59:59.7. Apollo's actual interrupt must handle the
    # transition. Seed the counters so a missed or extra reset is visible.
    m.wait("irq_entry")
    hour = 0x91 if midnight else 0x11
    m.commands.extend([
        f"> 033f {current.day:02x} {current.month:02x}",
        f"> 035e {current.year - 1900:02x} 00",
        "> 0352 01 02 03 04 05 06", "> 0343 0a",
        f"> dd0b {hour:02x}", "> dd0a 59", "> dd09 59", "> dd08 07",
    ])
    m.wait("irq_done")
    check_date(m, current, 2 if midnight else 0)
    m.expect(bytes((0x59, 0x59, hour)), "$dd09 $dd0b")
    m.wait("update_ti")
    m.wait("irq_done")
    following = min(date(2155, 12, 31), current + timedelta(days=int(midnight)))
    check_date(m, following)
    m.expect(bytes(6) if midnight else bytes(range(1, 7)), "$0352 $0357")
    m.expect(bytes.fromhex("000000" if midnight else "278d00"), "$00a0 $00a2")
    m.expect(bytes([0x12 if midnight else 0x92]), "$dd0b $dd0b")
    m.commands.append("> 0352 11 22 33 44 55 66")
    m.wait("irq_done", condition="@cpu:$dd09 == $02")
    check_date(m, following)
    m.expect(bytes.fromhex("112233445566"), "$0352 $0357")
    m.expect(b"\x09", "$0343 $0343")  # One minute of caller time elapsed.


def rollovers(emulator):
    m = Monitor()
    # Enter New Year's Eve through the regular prompts and let the CIA
    # run across the boundary before setting up the remaining cases.
    m.wait("reg_line")
    for answer in ("115959", "p", "12", "31"):
        m.wait("reg_line", answer + RETURN)
    m.wait(None, "1999" + RETURN, 55311)
    m.wait("irq_done")
    check_date(m, date(1999, 12, 31), 2)
    m.commands.append("> 0352 01 02 03 04 05 06")
    m.wait("update_ti")
    m.wait("irq_done")
    check_date(m, date(2000, 1, 1))
    m.expect(bytes(6), "$0352 $0357")
    m.expect(bytes(3), "$00a0 $00a2")
    # Leave the board unattended through maintenance. A caller must be able
    # to log in and see the new date without a reset or another time prompt.
    m.wait(None, line=10030)
    m.local_call()
    m.login("1")
    m.expect("12:00 AM - 01/01/2000")
    m.wait("get_key", line=6710)
    for current in (date(1900, 2, 28), date(2000, 2, 28),
                    date(2000, 2, 29), date(2004, 2, 28), date(2026, 2, 28),
                    date(2026, 4, 30), date(2026, 12, 30), date(2026, 12, 31),
                    date(2099, 12, 31), date(2100, 2, 28), date(2155, 12, 31)):
        transition(m, current)
    transition(m, date(2026, 12, 31), midnight=False)
    m.run(emulator, test_disk(), "Gregorian date transitions")
    print("VICE verified midnight, noon, leap years and daily counters", flush=True)


def clock_input(emulator, period):
    m = Monitor()
    m.wait("reg_line")
    for bad in ("130000", "100060", "11x000"):
        m.wait("reg_line", bad + RETURN, 43030)
    m.wait("reg_line", "120000" + RETURN, 43040)
    m.wait("reg_line", period + RETURN, 43050)
    for month, day, year in (("00", "01", "00"), ("04", "31", "26"), ("02", "29", "1900"),
                             ("02", "29", "2100"), ("12", "31", "2156"), ("01", "01", "2X")):
        m.wait("reg_line", month + RETURN, 43060)
        m.wait("reg_line", day + RETURN, 43065)
        m.wait("reg_line", year + RETURN, 43050)
        m.expect("INVALID DATE")
    m.wait("reg_line", "2" + RETURN, 43060)
    m.wait("reg_line", "29" + RETURN, 43065)
    m.wait(None, ("00" if period == "a" else "2000") + RETURN, 55311)
    m.wait("irq_done", condition="@cpu:$dd09 == $02")
    check_date(m, date(2000, 2, 29))
    m.expect(bytes([0x12 if period == "a" else 0x92]), "$dd0b $dd0b")
    m.expect(bytes.fromhex("0000" if period == "a" else "278d"), "$00a0 $00a1")
    m.run(emulator, test_disk(), "clock setup")
    print(f"VICE verified input validation and 12 {period.upper()}M on leap day", flush=True)


def caller(emulator):
    # A full REL record leaves no room to grow the old eight-byte field.
    image = test_disk()
    disk = Disk(image)
    log = next(e for e in disk.entries() if e.name == "+USERLOG")
    start = offset(*log.start) + 2
    fields = disk.read("+USERLOG").split(b"\r")[:18]
    fields[2:5] = [b"12/31/99", b"60", b"  7"]
    fields[11:] = [b" 1", b"SYSOP", b"24", b"N", b" 1", b"X" * 75, b""]
    fields[17] = b"Z" * (240 - sum(len(field) + 1 for field in fields))
    image[start:start + 240] = b"\r".join(fields) + b"\r"

    m = Monitor()
    m.boot_to_idle(date="01/01/2000")
    m.local_call()
    m.login("1")
    m.expect("09:15 AM - 01/01/2000")
    m.expect(b"\x3c", "$0343 $0343")  # New day restores all 60 minutes.
    m.wait("get_key", line=6710)
    m.wait("check_timeout", line=6710)
    m.expect(b"\x02", "$d015 $d015")  # Cursor active at the prompt.
    m.wait(None, RETURN, 9502)
    m.expect(b"\x00", "$d015 $d015")  # No sprite DMA during the IEC transfer.
    m.wait("get_key", line=2000)
    m.commands.append("> 0343 1b")  # Simulate 27 minutes remaining at logoff.
    m.wait("get_key", "o", 14030)
    m.wait(None, "q", 10030)
    after = m.run(emulator, image, "first call of 2000")
    fields[2], fields[4], fields[15] = b"20000101", b" 27", b" 2"
    if after.read("+USERLOG") != b"\r".join(fields) + b"\r":
        raise SystemExit("New Year's login changed the wrong user fields")
    if b"01/01/2000" not in after.read("+LOG"):
        raise SystemExit("Missing four-digit date in the activity log")
    m = Monitor()
    m.boot_to_idle(date="01/01/00")
    m.local_call()
    m.login("1")
    m.expect("01/01/2000")
    m.expect(b"\x1b", "$0343 $0343")
    m.run(emulator, after.data, "same-day login after restarting the board")
    print("VICE verified the new year in a full 240-byte record, log and reconnect", flush=True)


def modern_board(emulator):
    m = Monitor()
    m.boot_to_idle("124500", date="12/28/2026", period="p")
    m.local_call()
    m.login("1")
    m.expect("12:45 PM - 12/28/2026")
    m.wait("get_key", line=6710)
    m.wait("get_key", RETURN, 2000)
    m.wait("get_key", "p", 22000)
    m.wait("get_key", "1", 22130)
    m.wait("reg_line", "a", 22160)
    m.wait("gr_line", "today" + RETURN, 20071)
    m.wait("gr_line", "test post" + RETURN, 20071)
    m.wait("get_key", "/s", 2000)
    m.wait("get_key", "r", 23020)
    m.wait("reg_line", "a", 3400)
    m.wait("get_key", "0" + RETURN, 2000)
    m.expect("12:45 PM - 12/28/2026")
    m.wait("get_key", "q", 2000)
    m.wait("reg_line", "=", 40060)
    m.wait("get_key", "check" + RETURN, 2000)
    m.wait("get_key", "t", 6610)
    for typed, year in (("79", 2079), ("80", 1980), ("27", 2027)):
        m.wait("reg_line", "y", 43030)
        for answer in ("120000", "a", "01", "01"):
            m.wait("reg_line", answer + RETURN)
        m.wait("get_key", typed + RETURN, 2000)
        m.wait("get_key", "t", 6610)
        m.expect(f"12:00 AM - 01/01/{year}")
    after = m.run(emulator, catalog_disk(), "modern post and sysop clock")
    if after.read("+MSG 1").split(b"\r")[5] != b"12/28/2026":
        raise SystemExit("Incorrect date saved on public post")
    print("VICE verified a 2026 post and changing the sysop clock to 2027", flush=True)


def scan_disk(last):
    original = Disk(test_disk())
    header = original.read("+CATALOG 1")

    def row(name, date, classic=False):
        start = b"\x9e\x12" + name + b",P" if classic else b"\x12\x9e" + name + b".P"
        return (start.ljust(20) + b"\x04BLKS=0001 K=0001\x01\x92UPLOADED ON " + date
                + b" BY SYSOP\x01\x9eDESC\x01\r")

    rows = (row(b"CENTURY", b"01/01/2000") + row(b"BADDATE", b"02/30/00")
            + row(b"OLDFILE", b"12/31/99", True) + row(b"LEAP", b"02/29/00", True))
    files = {
        "BOOT": original.read("BOOT"),
        "+CATALOGS": b"SECRET\r 9 \rEMPTY\r0\rABSENT\r0\rVISIBLE\r 4 \r",
        "+CATALOG 1": header + row(b"RESTRICTED", b"01/01/2001"),
        "+CATALOG 2": header,
        "+CATALOG 4": header + rows,
    }
    image = bytearray(system_disk(original, files))
    for index in range(1, len(files)):
        image[offset(18, 1) + 32 * index + 2] = 0x81
    log = next(e for e in original.entries() if e.name == "+USERLOG")
    pos = offset(*log.start) + 2
    fields = image[pos:pos + 240].split(b"\r")
    fields[2], fields[7] = last, b"4"
    image[pos:pos + 240] = b"\r".join(fields)[:240].ljust(240, b"\r")
    return image


def scan(emulator, last=b"12/31/99", entered="", invalid=False):
    image = scan_disk(last)
    m = main_menu()
    m.wait("reg_line", "n", 36210)
    m.expect("UPLOADS SINCE")
    if last == b"19991231":
        m.expect("12/31/1999")
    if invalid:
        for text in ("02/29/99", "12/31/1999x"):
            m.wait("reg_line", text + RETURN, 36210)
            m.expect("INVALID DATE")
    m.wait(None, entered + RETURN, 36240)
    m.expect("SCANNING:EMPTY")
    m.expect("SCANNING:SECRET", absent=True)
    m.wait(None, line=36380)
    m.expect("SCANNING:VISIBLE")
    m.expect("CATALOG READ ERROR")
    m.expect("LEAP,P")
    m.expect("BADDATE", absent=True)
    m.expect("OLDFILE", absent=last != b"?")
    m.expect("CENTURY", absent=entered == "01/01/2000")
    m.wait("get_key", line=2000)
    result = m.run(emulator, image, "New Scan across 1999 and 2000")
    if result.read("+CATALOG 4") != Disk(image).read("+CATALOG 4"):
        raise SystemExit("New Scan modified the catalog")
    print(f"VICE verified New Scan from {entered or last.decode()}", flush=True)


def y2k(emulator):
    rollovers(emulator)
    clock_input(emulator, "a")
    clock_input(emulator, "p")
    caller(emulator)
    modern_board(emulator)
    scan(emulator, invalid=True)
    scan(emulator, b"19991231", "01/01/2000")
    scan(emulator, b"?")


if __name__ == "__main__":
    y2k(sys.argv[1])
