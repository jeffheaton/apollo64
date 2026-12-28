"""Compare the source build to the 1989 disks independently of the packaging step."""

from pathlib import Path

from tools.d64 import Disk


def unpack(boot):
    """Decode the literal and repeated-byte runs in the original BOOT PRG."""
    # The original unpacker lives below its packed data at $08F0.
    index = 2 + 0x08F0 - 0x02C0
    memory = bytearray(0x0801)
    while index < len(boot):
        token = boot[index]
        index += 1
        length = token >> 2
        if token & 1:
            length = length * 256 + boot[index]
            index += 1
        if token & 2:
            memory.extend(boot[index:index + length])
            index += length
        else:
            memory.extend([boot[index]] * length)
            index += 1
    if index != len(boot) or len(memory) != 0xCFFF:
        raise ValueError("unexpected packed BOOT format")
    return memory


def compare(name, actual, expected):
    if actual != expected:
        difference = next((i for i, (a, b) in enumerate(zip(actual, expected)) if a != b),
                          min(len(actual), len(expected)))
        raise SystemExit(f"{name} differs from the 1989 disks at file offset {difference:#x}")
    print(f"{name} matches the 1989 release ({len(actual):,} bytes)")


def verify():
    boot = Disk(Path("apollo64s1.d64").read_bytes())
    system = Disk(Path("apollo64s2.d64").read_bytes())
    result = Disk(Path("build/apollo64.d64").read_bytes())
    memory = unpack(boot.read("BOOT"))
    screen = boot.read("SCREEN")
    address = int.from_bytes(screen[:2], "little")
    memory[address:address + len(screen) - 2] = screen[2:]
    compare("INTERFACE", result.read("INTERFACE"), b"\x00\xb0" + memory[0xB000:])
    for name in ("+APOLLO64", "+OVL SYSOP 1", "+PRT 1"):
        compare(name, result.read(name), system.read(name))


if __name__ == "__main__":
    verify()
