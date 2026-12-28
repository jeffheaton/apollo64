"""Package the source-built programs with Apollo64's original system data."""

from pathlib import Path

from tools.basic import tokenize
from tools.d64 import Disk, system_disk


def basic(name, start=0x0801):
    return tokenize(Path(f"src/{name}.bas").read_text(encoding="ascii"), start)


def build():
    output = Path("build")
    original = Disk(Path("apollo64s2.d64").read_bytes())
    boot = basic("boot")
    interface = (output / "interface.prg").read_bytes()
    punter = (output / "punter.prg").read_bytes()
    main = basic("apollo")
    # Four unused bytes follow the zero link in the 1989 overlay.
    sysop = basic("sysop", 0x0F01) + b"ES S"

    if len(boot) - 2 + 0x0801 > 0x0C00:
        raise ValueError("BOOT overlaps the serial buffers at $0C00")
    if len(main) - 2 + 0x0F01 >= 0xA000:
        raise ValueError("+APOLLO64 exceeds BASIC memory when relocated to $0F01")
    if len(sysop) > len(main):
        raise ValueError("sysop overlay would overwrite the main program's variables")
    if interface[:2] != b"\x00\xb0" or len(interface) > 0x2002:
        raise ValueError("interface must fit at $B000–$CFFF")
    if punter[:2] != b"\x00\xa0" or len(punter) - 2 + 0xA000 > 0xAA00:
        raise ValueError("Punter must start at $A000 and fit below its workspace at $AA00")

    image = system_disk(original, {
        "BOOT": boot,
        "INTERFACE": interface,
        "+APOLLO64": main,
        "+OVL SYSOP 1": sysop,
        "+PRT 1": punter,
    })
    (output / "boot.prg").write_bytes(boot)
    (output / "apollo.prg").write_bytes(main)
    (output / "sysop.prg").write_bytes(sysop)
    (output / "apollo64.d64").write_bytes(image)
    print("Built build/apollo64.d64")


if __name__ == "__main__":
    build()
