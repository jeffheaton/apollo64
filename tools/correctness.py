"""Check caller limits, menus, catalog lookup and settings with VICE's 1541 emulation."""

import sys

from tools.d64 import Disk, offset, system_disk
from tools.integrity import catalog_disk, main_menu
from tools.smoke import Monitor, RETURN, test_disk


def allowance(emulator, date, remaining, expected, prior_calls=0):
    image = test_disk()
    disk = Disk(image)
    log = next(e for e in disk.entries() if e.name == "+USERLOG")
    start = offset(*log.start) + 2
    fields = image[start:start + 240].split(b"\r")
    fields[2:5] = [date, b"60", remaining]
    image[start:start + 240] = b"\r".join(fields)[:240].ljust(240, b"\r")

    m = Monitor()
    m.boot_to_idle()
    if prior_calls:
        m.commands.append(f"> 0353 {prior_calls:02x}")
    m.local_call()
    m.login("1")
    m.expect(f"CALLS TODAY: {prior_calls + 1}")
    m.expect(bytes([expected]), "$0343 $0343")
    m.wait("get_key", line=6710)
    if expected == 0:
        m.wait(None, RETURN, 14500)
        m.expect("TIME LIMIT!")
    else:
        m.wait("get_key", RETURN, 2000)
        m.expect(f"TIME LEFT= {expected}")
        m.wait("get_key", "o", 14030)
        m.wait(None, "q", 10030)
        m.expect(f"{prior_calls + 1}  CALLERS.")
    after = m.run(emulator, image, f"{expected} minutes remaining")
    if expected and int(after.read("+USERLOG").split(b"\r")[4]) != expected:
        raise SystemExit("Logoff wrote the wrong number of remaining minutes")
    print(f"VICE verified {expected} minutes remaining and the call count", flush=True)


def baud(emulator):
    m = main_menu()
    m.expect("TIME LEFT=N/A")
    m.wait("reg_line", "b", 13030)
    for bad in ("0", "601", "300x", "2401"):
        m.wait("reg_line", bad + RETURN, 13030)
        m.expect(b"1200", "$02c6 $02c9")
    for rate in ("2400", "1200", "50", "600"):
        m.wait("get_key", rate + RETURN, 13060)
        m.expect(rate.zfill(4).encode(), "$02c6 $02c9")
        m.wait("get_key", RETURN, 2000)
        m.wait("reg_line", "b", 13030)
    m.wait("get_key", RETURN, 2000)
    m.expect(b"0600", "$02c6 $02c9")
    m.run(emulator, test_disk(), "baud selection")
    print("VICE verified unlimited time, baud changes, invalid rates and cancel", flush=True)


def messages(emulator, empty):
    image = test_disk()
    disk = Disk(image)
    m = main_menu()
    if empty:
        entry = next(e for e in disk.entries() if e.name == "+MESSAGE BASE")
        image[offset(*entry.start) + 2 + 19] = 0  # Total bases for access level 9.
        m.wait("get_key", "r", 2000)
        m.expect("NO MESSAGE BASES AVAILABLE")
        m.wait("get_key", "p", 22000)
        m.wait("get_key", "1", 2000)
        m.expect("NO MESSAGE BASES AVAILABLE")
        m.expect("MENU-?")
    else:
        m.wait("get_key", "p", 22000)
        m.wait("get_key", "3", 6610)
        m.expect("SEND FEEDBACK TO SYSOP")
        m.wait("get_key", "n", 2000)
        m.wait("get_key", "p", 22000)
        m.wait("get_key", "4", 2000)
        m.expect("YOUR MAIL BOX IS EMPTY")
        # Only A is listed. Both prompts must reject B and wait for another key.
        m.wait("get_key", "r", 23020)
        m.wait("get_key", "b", 23020)
        m.wait("reg_line", "a", 3400)
        m.wait("get_key", "0" + RETURN, 2000)
        m.expect("END OF SEARCH")
        m.wait("get_key", "p", 22000)
        m.wait("get_key", "1", 22130)
        m.wait("get_key", "b", 22130)
        m.wait("reg_line", "a", 22160)
        m.expect("SUBJECT>")
        m.commands.append("> 0354 ff")  # A busy board already has 255 posts.
        m.wait("gr_line", "subject" + RETURN, 20071)
        m.wait("gr_line", "public" + RETURN, 20071)
        m.wait("get_key", "/s", 2000)
        m.expect(b"\xff", "$0354 $0354")
        m.wait("get_key", "r", 23020)
        m.wait("reg_line", "a", 3400)
        m.wait("get_key", "0" + RETURN, 2000)
        m.expect("PUBLIC")
    case = "empty message base list" if empty else "post office and base selection"
    after = m.run(emulator, image, case)
    if empty and after.read("+MESSAGE BASE") != disk.read("+MESSAGE BASE"):
        raise SystemExit("Selecting a missing base changed the message index")
    if not empty and b"PUBLIC\r" not in after.read("+MSG 1"):
        raise SystemExit("Failed to save the public message")
    print(f"VICE verified {case}", flush=True)


def download_disk(case):
    image = test_disk()
    if case == "empty":
        return image  # Apollo ships with a header and no files listed.
    original = Disk(image)
    header = original.read("+CATALOG 1")

    def row(name, description, color=b"\x12\x9e"):
        return (color + name.ljust(18) + b"\x04BLKS=0001 K=0001\x01\x92"
                + b"UPLOADED ON 09/18/89 BY SYSOP\x01\x9e" + description + b"\x01\r")

    # Place a prefix collision first, a long description second, and a classic
    # color sequence with comma separator and digit-leading name at EOF.
    data = (header + row(b"TINYFILE.P", b"LONGER") + row(b"TINY.P", b"SHORTER" + b"X" * 60)
            + row(b"64GAME,P", b"LAST", b"\x9e\x12"))
    if case == "truncated":
        data = data[:-1]
    files = {"BOOT": original.read("BOOT"), "+CATALOG 1": data}
    files.update({name: b"\x01\x08\0\0" for name in ("TINYFILE", "TINY", "64GAME")})
    image = bytearray(system_disk(original, files))
    if case != "DOS error":
        image[offset(18, 1) + 32 + 2] = 0x81  # Closed SEQ. PRG causes a type mismatch.
    return image


def download(emulator, case):
    image = download_disk(case)
    m = main_menu()
    m.wait("get_key", "d", 30050)
    if case == "tiny":
        m.wait("get_key", "b", 30050)  # Only disk A is listed.
    if case == "DOS error":
        m.wait("get_key", "a", 2000)
        m.expect("CATALOG READ ERROR")
    elif case == "empty":
        m.wait("reg_line", "a", 33530)
        m.wait(None, "tiny" + RETURN, 33510)
        m.expect("FILE NOT FOUND")
    else:
        m.wait("get_key", "a", 6610)
        if case == "truncated":
            m.wait("get_key", "y", 2000)
            m.expect("CATALOG READ ERROR")
        else:
            m.wait("reg_line", "y", 33530)
            if case == "multi":
                # Skip a nonmatching prefix, then queue two valid downloads.
                m.wait("get", "tin,tiny,64game" + RETURN, 37192)
                m.expect("64GAME,P")
                m.expect("SELECT MULTI REC")
                m.wait("jsr_vec", "g", 37195)
                m.expect("TINY,P")
            else:
                m.wait("get_key", case + RETURN, 2120)
                m.expect("TINY.P" if case == "tiny" else "64GAME,P")
                m.wait("get_key", "1", 54003)
                m.expect("DOWNLOAD NOW!")
    # The three-name queue rereads the whole catalog for each lookup.
    after = m.run(emulator, image, f"download lookup {case}",
                  cycles=500_000_000 if case == "multi" else 400_000_000)
    if after.read("+CATALOG 1") != Disk(image).read("+CATALOG 1"):
        raise SystemExit(f"Download lookup changed the catalog for {case}")
    print(f"VICE verified download lookup {case}", flush=True)


def settings(emulator):
    image = catalog_disk()
    original = Disk(image)
    config = original.read("+CONFIG").split(b"\r")
    config[25:27] = [b"AT,X1", b" 1200 "]
    hold = original.read("+HOLD").split(b"\r")
    hold[3] = b" 1 "

    for mode in ("edit", "keep", "clear"):
        m = main_menu()
        m.wait("reg_line", "=", 40060)
        m.wait("get_key", "check" + RETURN, 2000)
        m.wait("reg_line", "1", 540)
        m.wait("get_key", "8" + RETURN, 891)
        m.wait("get_key", "n", 51080)
        if mode != "clear":
            m.wait("reg_line", "1", 60000)
            m.expect("LOWEST MESSAGE[ 0]?" if mode == "edit" else "LOWEST MESSAGE[ 1]?")
            if mode == "edit":
                m.wait("reg_line", "65536" + RETURN, 60000)
                m.expect("LOWEST MESSAGE[ 0]?")
            m.wait("reg_line", ("1" if mode == "edit" else "") + RETURN, 60000)
            # Highest message, base count, one name, then ten access levels.
            for _ in range(12):
                m.wait("reg_line", RETURN, 60000)
            m.wait("get_key", RETURN, 51080)
        m.wait("get_key", "5", 15070)
        m.expect("NETWORK PASSWORD (OFF)" if mode == "edit" else "NETWORK PASSWORD (SET)")
        m.wait("reg_line", "7", 15130)
        m.wait("get_key", RETURN, 15070)
        m.wait("reg_line", "8", 15200)
        password = {"edit": "net,1", "keep": "", "clear": "-"}[mode]
        m.wait("get_key", password + RETURN, 15070)
        if mode == "edit":
            m.wait("reg_line", "a", 60000)
            m.wait("get_key", "at,x1" + RETURN, 15070)
            m.wait("reg_line", "9", 60000)
            for bad in ("0", "49", "600.5", "601", "300x", "2401"):
                m.wait("reg_line", bad + RETURN, 60000)
                m.expect("ENTER 50-600, 1200 OR 2400")
            m.wait("get_key", "1200" + RETURN, 15070)
        m.expect("INIT STRING:AT,X1")
        m.expect("MAX BAUD RATE: 1200")
        m.wait("get_key", RETURN, 51080)
        m.wait("get_key", "7", 61010)
        m.wait("get_key", "y", 51080)
        m.expect("CONFIG PROGRAM")
        after = m.run(emulator, image, f"sysop settings {mode}")
        expected = config if mode == "clear" else config[:-1] + [b"NET,1", b""]
        if after.read("+CONFIG") != b"\r".join(expected) or after.read("+HOLD") != b"\r".join(hold):
            raise SystemExit(f"Unexpected saved settings after {mode}")
        for name in ("+MESSAGE BASE", "+CATALOGS", "+CATALOG 1", "+CATALOG 2"):
            if after.read(name) != original.read(name):
                raise SystemExit(f"Changing settings altered {name}")
        image = after.data  # Boot the saved disk for the next pass.
        print(f"VICE verified sysop settings {mode}", flush=True)
        if mode == "edit":
            # Before 4 AM the network password enables automatic callout.
            # Without +OVL NET2 the local board must still answer.
            m = Monitor()
            m.boot_to_idle("031500")
            m.local_call()
            m.login("1")
            m.run(emulator, image, "missing network overlay")
            print("VICE verified local login with no network overlay", flush=True)


def correctness(emulator):
    allowance(emulator, b"09/18/89", b"7", 7, prior_calls=255)
    allowance(emulator, b"09/17/89", b"7", 60)
    allowance(emulator, b"09/18/89", b"0", 0)
    baud(emulator)
    messages(emulator, empty=False)
    messages(emulator, empty=True)
    settings(emulator)
    for case in ("tiny", "3", "multi", "empty", "DOS error", "truncated"):
        download(emulator, case)


if __name__ == "__main__":
    correctness(sys.argv[1])
