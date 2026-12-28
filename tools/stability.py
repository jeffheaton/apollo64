"""Replay crashes and disk errors against the assembled BBS in VICE."""

import sys

from tools.d64 import Disk, offset, system_disk
from tools.integrity import catalog_disk, main_menu, timeout
from tools.smoke import Monitor, RETURN, labels, test_disk


def log_boundary(emulator, length):
    # Vary the login header by one byte per case. Each graphics command
    # logs three bytes, so the 67th reaches exactly 239, 240 or 241 bytes.
    handle = "SYSOP"[:length - 236]
    m = main_menu(handle)
    for _ in range(67):
        m.wait("get_key", "g", 12200)
        m.wait("get_key", "1", 2000)
    m.expect("MENU-?")
    disk = m.run(emulator, test_disk(handle), f"log length {length}")
    if length < 240:
        if any(e.name == "+LOG" for e in disk.entries()):
            raise SystemExit("Flushed the command log before the threshold")
    else:
        log = disk.read("+LOG")
        if len(log) != length or not log.endswith(b"\x1e G" * 67):
            raise SystemExit("Lost or duplicated commands during log flush")
    print(f"VICE verified command dispatch at {length} log bytes", flush=True)


def login_and_feedback(emulator):
    image = test_disk()
    m = Monitor()
    m.boot()
    m.wait("reg_line", "1" + RETURN, 10190)
    m.wait("reg_line", "secret" + RETURN, 6010)
    m.wait("reg_line", "1" + RETURN, 10190)
    m.wait("reg_line", "check" + RETURN, 10208)
    m.wait("reg_line", "4682" + RETURN, 6010)
    m.login("1")
    m.wait("get_key", line=6710)
    m.wait("get_key", RETURN, 2000)
    m.wait("get_key", "o", 14030)
    for body in (None, "", "hello"):
        m.wait("get_key", "f", 6610)
        if body is None:
            m.wait("get_key", "n", 14030)
        else:
            m.wait("gr_line", "y", 20071)
            if body:
                m.wait("gr_line", body + RETURN, 20071)
            m.wait("get_key", "/s", 14030)
        m.expect("LOGOFF")
    m.wait(None, "q", 10030)
    m.expect("CALLERS.")
    after = m.run(emulator, image, "login retries and logoff feedback")
    log = after.read("+LOG")
    if log.count(b"LOGIN FAILED # 1") != 2 or not log.endswith(b"LOGOFF\r"):
        raise SystemExit("Missing login or logoff events")
    if any(value in log for value in (b"SECRET", b"CHECK", b"4682", b"1234")):
        raise SystemExit("The command log contains a verification answer")
    before = Disk(image).read("+FEEDBACK")
    saved = after.read("+FEEDBACK")
    if (not saved.startswith(before) or saved[len(before):].count(b"\x01") != 1
            or not saved.endswith(b"HELLO\r\x01")):
        raise SystemExit("Expected just the completed feedback message")
    print("VICE verified login logging and all three logoff feedback exits", flush=True)


def input_guards(emulator):
    m = Monitor()
    m.boot_to_idle()
    m.wait("term", "t", 55001)
    m.wait(None, r"\x5f", 55040)
    m.wait(None, "b", 55130)
    m.wait("term", "0" + RETURN + "300" + RETURN, 55001)
    m.expect(b"0300", "$02c6 $02c9")
    m.run(emulator, test_disk(), "MiniTerm zero baud")

    m = main_menu()
    m.wait("reg_line", "=", 40060)
    m.wait("get_key", "check" + RETURN, 2000)
    m.wait("reg_line", "1", 540)
    m.expect("COPYRIGHT (C) 2026 BY JEFF HEATON")
    m.expect("LGPL V3  -  WWW.HEATONRESEARCH.COM")
    m.wait("get_key", "8" + RETURN, 891)
    m.wait("get_key", "n", 51080)
    m.wait("get_key", "5", 15070)
    m.wait("get_key", "2", 62020)
    m.wait("get_key", r"\x14", 62020)
    m.wait("get_key", r"\x14ax\x14b" + RETURN, 15070)
    m.expect("AD1:AB")
    m.run(emulator, catalog_disk(), "Delete on an empty ad")
    print("VICE verified MiniTerm baud and ad editor input", flush=True)


def message_read_error(emulator):
    original = Disk(test_disk())
    # Two top-level posts. The first has the wrong file type, making the
    # 1541 reject its SEQ open. The second is readable.
    old = original.read("+MESSAGE BASE")
    posts = b"\xff\xff\x01\x00\xff\xff\x02\x00"
    base = old[:3] + b"\x03\x00" + old[5:-5] + posts + old[-5:]
    message = b"2\rMESSAGE BASE\rTEST\r 1 \r091500\r09/18/89\rSAMPLE\rHELLO WORLD\r\x01"
    files = {"+MESSAGE BASE": base, "+MSG 2": message, "+MSG 1": b"KEEP ME"}
    image = bytearray(system_disk(original, {"BOOT": original.read("BOOT"), **files}))
    image[offset(18, 1) + 32 * 2 + 2] = 0x81  # +MSG 2 is a closed SEQ.
    m = main_menu()
    m.wait("get_key", "r", 23020)
    m.wait("reg_line", "a", 3400)
    m.wait("get_key", "0" + RETURN, 2000)
    m.expect("HELLO WORLD")
    m.expect("09:15 AM - 09/18/1989")
    m.expect("COMMAND")
    # Skip the PRG load address, board flag and final carriage return.
    index = base[3:-1]
    m.expect(index, f"$0801 ${0x800 + len(index):04x}")
    after = m.run(emulator, image, "message read error")
    if any(after.read(name) != data for name, data in files.items()):
        raise SystemExit("Message read error changed files on disk")
    print("VICE verified unreadable posts keep their files and index", flush=True)


def packet(body):
    """Add Punter's two checksums to a short test packet."""
    rolling = 0
    for byte in body:
        rolling ^= byte
        rolling = ((rolling << 1) & 65535) | (rolling >> 15)
    return sum(body).to_bytes(2, "little") + rolling.to_bytes(2, "little") + body


def upload(emulator, disconnect):
    image = test_disk()
    original = Disk(image)
    log = next(e for e in original.entries() if e.name == "+USERLOG")
    pos = offset(*log.start) + 2
    fields = original.read("+USERLOG").split(b"\r")
    fields[5], fields[10] = b"2", b"  0"  # Two credits per block, starting at zero.
    record = b"\r".join(fields)
    if len(record) != 240:
        raise ValueError("unexpected user record layout")
    image[pos:pos + 240] = record
    m = main_menu()
    punter = labels("punter")
    for name in ("wait_code", "read_block", "verify_block"):
        m.labels[name] = punter[name]

    def feed(label, data):
        # Simulate the remote sender at the KERNAL's receive buffer. The
        # original 6510 receiver verifies the packets and sets its own result.
        m.wait(label)
        m.commands.extend(["> 034a ff", f'> 0c00 {data.hex(" ")}',
                           f"> 029b {len(data):02x} 00"])

    def block(body):
        feed("wait_code", b"ACK")
        feed("read_block", packet(body))

    def finish():
        for code in (b"ACK", b"SYN", b"S/B"):
            feed("wait_code", code)

    m.wait("get_key", "u", 30050)
    m.wait("reg_line", "a", 33030)
    m.wait("reg_line", "tiny" + RETURN, 1460)
    m.wait("get_key", "tiny upload" + RETURN, 2120)
    m.wait("get_key", "1", 1210)
    m.wait(None, RETURN, 53000)
    payload = b"\x00\x08\x00\x00"
    block(bytes((7, 255, 255, 1)))  # PRG
    finish()
    block(bytes((7 + len(payload), 0, 0)))
    block(bytes((7, 1, 255)) + payload)
    m.wait("verify_block")
    # The injected bytes have no physical stop bit. Mark the serial port
    # idle so the KERNAL can switch to the disk drive.
    m.commands.append("> 02a1 90")
    if disconnect:
        m.wait("wait_code")
        m.commands.append("> 034a 00")
    else:
        finish()
    m.wait("get_key", line=2000)
    if disconnect:
        m.expect("UPLOAD ABORTED")
    timeout(m)  # Flush the user record and log.
    case = "interrupted" if disconnect else "completed"
    after = m.run(emulator, image, f"{case} Punter upload")
    files = {e.name for e in after.entries()}
    stats = after.read("+USERLOG").split(b"\r")
    catalog = after.read("+CATALOG 1")
    initial = original.read("+CATALOG 1")
    activity = after.read("+LOG")
    if "+A64.UP" in files:
        raise SystemExit("Left a staged upload on disk")
    if disconnect:
        if ("TINY" in files or catalog != initial or b"UL:TINY" in activity
                or stats[8].strip() != b"0" or stats[10].strip() != b"0"):
            raise SystemExit("Interrupted upload treated as a success")
    elif (after.read("TINY") != payload or not catalog.startswith(initial)
          or b"UPLOADED ON 09/18/1989 BY SYSOP" not in catalog[len(initial):]
          or catalog[len(initial):].count(b"TINY.P") != 1 or activity.count(b"UL:TINY") != 1
          or stats[8].strip() != b"1" or stats[10].strip() != b"2"):
        raise SystemExit("Missing file, log, catalog entry or credits for completed upload")
    print(f"VICE verified {case} Punter upload", flush=True)


def stability(emulator):
    for length in (239, 240, 241):
        log_boundary(emulator, length)
    login_and_feedback(emulator)
    input_guards(emulator)
    message_read_error(emulator)
    upload(emulator, disconnect=True)
    upload(emulator, disconnect=False)


if __name__ == "__main__":
    stability(sys.argv[1])
