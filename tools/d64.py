"""Read classic 35-track D64s and build Apollo's single, writable system disk."""

from dataclasses import dataclass

# Sector counts for tracks 1–35. Track 18 holds the directory and block map.
SECTORS = [0] + [21] * 17 + [19] * 7 + [18] * 6 + [17] * 5
SIZE = sum(SECTORS) * 256


def offset(track, sector):
    if not (1 <= track <= 35 and 0 <= sector < SECTORS[track]):
        raise ValueError(f"invalid track/sector {track}/{sector}")
    return (sum(SECTORS[:track]) + sector) * 256


@dataclass(frozen=True)
class Entry:
    name: str
    kind: int
    start: tuple
    metadata: bytes
    blocks: int

    def encode(self):
        return (bytes([self.kind, *self.start]) + self.name.encode("ascii").ljust(16, b"\xa0")
                + self.metadata + self.blocks.to_bytes(2, "little"))


class Disk:
    def __init__(self, data):
        if len(data) != SIZE:
            raise ValueError("expected a 35-track D64")
        self.data = data

    def sector(self, track, sector):
        i = offset(track, sector)
        return self.data[i:i + 256]

    def chain(self, start):
        seen = set()
        while start[0]:
            if start in seen:
                raise ValueError(f"circular D64 chain at {start}")
            seen.add(start)
            block = self.sector(*start)
            yield start, block
            start = tuple(block[:2])

    def entries(self):
        for _, block in self.chain((18, 1)):
            for i in range(2, 256, 32):
                record = block[i:i + 30]
                if record[0] & 7:
                    name = record[3:19].rstrip(b"\xa0").decode("ascii")
                    yield Entry(name, record[0], tuple(record[1:3]), record[19:28],
                                int.from_bytes(record[28:], "little"))

    def read(self, name):
        for entry in self.entries():
            if entry.name == name:
                return b"".join(block[2:] if block[0] else block[2:block[1] + 1]
                                for _, block in self.chain(entry.start))
        raise KeyError(name)


def system_disk(original, programs):
    """Generate a fresh directory and BAM, keeping original data and REL links."""
    blocks = {}
    resources = []
    for entry in original.entries():
        if entry.name in programs:
            continue
        # Keep physical addresses for existing data, including +USERLOG's
        # separate REL side sector that points back to its record sectors.
        chain = list(original.chain(entry.start))
        if entry.kind & 7 == 4:
            chain.extend(original.chain(tuple(entry.metadata[:2])))
        for address, block in chain:
            if address in blocks or address[0] == 18:
                raise ValueError(f"overlapping data at {address}")
            blocks[address] = block
        # +FEEDBACK's old directory count is one block too high.
        resources.append(Entry(entry.name, entry.kind, entry.start, entry.metadata, len(chain)))

    def available():
        for t in [*range(17, 0, -1), *range(19, 36)]:
            # A ten-sector interleave gives the 1541 time to send each block.
            remaining = {s for s in range(SECTORS[t]) if (t, s) not in blocks}
            s = 0
            while remaining:
                if s in remaining:
                    remaining.remove(s)
                    yield t, s
                    s = (s + 10) % SECTORS[t]
                else:
                    s = (s + 1) % SECTORS[t]

    free = available()
    directory = []
    for name, data in programs.items():
        if not data or not 1 <= len(name.encode("ascii")) <= 16:
            raise ValueError(f"invalid PRG: {name}")
        try:
            chain = [next(free) for _ in range(0, len(data), 254)]
        except StopIteration:
            raise ValueError("programs exceed disk capacity") from None
        for i, address in enumerate(chain):
            part = data[254 * i:254 * (i + 1)]
            link = chain[i + 1] if i + 1 < len(chain) else (0, len(part) + 1)
            blocks[address] = bytes(link) + part.ljust(254, b"\0")
        directory.append(Entry(name, 0x82, chain[0], bytes(9), len(chain)))

    directory.extend(resources)
    # Standard three-sector directory interleave, starting at 18/1.
    sectors = list(range(1, 19, 3)) + list(range(2, 19, 3)) + list(range(3, 19, 3))
    if len(directory) > len(sectors) * 8:
        raise ValueError("disk directory full")
    for i in range(0, len(directory), 8):
        index = i // 8
        sector = bytearray(256)
        sector[:2] = bytes((18, sectors[index + 1]) if i + 8 < len(directory) else (0, 255))
        for j, entry in enumerate(directory[i:i + 8]):
            sector[32 * j + 2:32 * j + 32] = entry.encode()
        blocks[18, sectors[index]] = sector

    bam = bytearray(256)
    bam[:4] = b"\x12\x01A\x00"
    bam[144:171] = original.sector(18, 0)[144:171]
    blocks[18, 0] = bam
    for t in range(1, 36):
        for s in range(SECTORS[t]):
            if (t, s) not in blocks:
                bam[t * 4] += 1
                bam[t * 4 + 1 + s // 8] |= 1 << (s % 8)

    image = bytearray(SIZE)
    for address, block in blocks.items():
        i = offset(*address)
        image[i:i + 256] = block
    return bytes(image)
