from pathlib import Path
import unittest

from tools.basic import tokenize
from tools.d64 import Disk, SECTORS, SIZE, offset, system_disk


class DiskTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.original = Disk(Path("apollo64s2.d64").read_bytes())
        cls.disk = Disk(Path("build/apollo64.d64").read_bytes())
        cls.programs = {
            name: Path(f"build/{file}.prg").read_bytes()
            for name, file in (("BOOT", "boot"), ("INTERFACE", "interface"),
                               ("+APOLLO64", "apollo"), ("+OVL SYSOP 1", "sysop"),
                               ("+PRT 1", "punter"))
        }

    def test_boot_order_and_programs(self):
        entries = list(self.disk.entries())
        programs = entries[:len(self.programs)]
        self.assertEqual([e.name for e in programs], list(self.programs))
        self.assertTrue(all(e.kind == 0x82 for e in programs))
        for name, prg in self.programs.items():
            self.assertEqual(self.disk.read(name), prg)
        self.assertEqual(self.disk.read("+APOLLO64"),
                         tokenize(Path("src/apollo.bas").read_text(encoding="ascii")))

    def test_data_and_relative_file(self):
        files = {e.name: e for e in self.disk.entries()}
        self.assertEqual(len(files), len(list(self.original.entries())) + 2)
        for entry in self.original.entries():
            if entry.name not in self.programs:
                self.assertEqual(files[entry.name].kind, entry.kind)
                self.assertEqual(self.disk.read(entry.name), self.original.read(entry.name))
        log = files["+USERLOG"]
        self.assertEqual(log.metadata[2], 240)
        side = self.disk.sector(*log.metadata[:2])
        self.assertEqual(side[3], 240)
        self.assertEqual(side[4:6], log.metadata[:2])
        self.assertEqual(tuple(side[16:18]), log.start)

    def test_no_cross_links_and_exact_free_map(self):
        bam = self.disk.sector(18, 0)
        used = {(18, 0)}
        used.update(address for address, _ in self.disk.chain((18, 1)))
        for entry in self.disk.entries():
            chain = list(self.disk.chain(entry.start))
            if entry.kind == 0x84:
                chain.extend(self.disk.chain(tuple(entry.metadata[:2])))
            self.assertEqual(entry.blocks, len(chain), entry.name)
            for address, _ in chain:
                self.assertNotIn(address, used)
                used.add(address)
        for track in range(1, 36):
            free = [s for s in range(SECTORS[track]) if (track, s) not in used]
            i = 4 * track
            self.assertEqual(bam[i], len(free))
            self.assertEqual(int.from_bytes(bam[i + 1:i + 4], "little"),
                             sum(1 << s for s in free))

    def test_rebuild_and_resize(self):
        self.assertEqual(self.disk.data, system_disk(self.original, self.programs))
        for length in (253, 254, 255, len(self.programs["+APOLLO64"]) + 500):
            programs = dict(self.programs)
            programs["+APOLLO64"] = b"A" * length
            changed = Disk(system_disk(self.original, programs))
            self.assertEqual(changed.read("+APOLLO64"), programs["+APOLLO64"])
            self.assertEqual(changed.read("+USERLOG"), self.original.read("+USERLOG"))

    def test_bad_images(self):
        with self.assertRaises(ValueError):
            Disk(b"")
        data = bytearray(SIZE)
        i = offset(18, 1)
        data[i:i + 2] = bytes((18, 1))
        with self.assertRaisesRegex(ValueError, "circular"):
            list(Disk(data).entries())
        with self.assertRaisesRegex(ValueError, "capacity"):
            system_disk(self.original, {"TOO BIG": bytes(SIZE)})
