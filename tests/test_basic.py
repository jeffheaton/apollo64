import unittest

from tools.basic import tokenize


class BasicTests(unittest.TestCase):
    def test_links_and_load_address(self):
        self.assertEqual(
            tokenize("1 GOTO10\n10 END\n", 0x0F01),
            b"\x01\x0f"
            b"\x09\x0f\x01\x00\x8910\x00"
            b"\x0f\x0f\x0a\x00\x80\x00"
            b"\x00\x00",
        )

    def test_apollo_commands_and_petscii(self):
        prg = tokenize('10 @P"{clr}{shift-H}ELLO{newline}{$ff}";:@KA$')
        self.assertEqual(prg[6:-3], b'@P"\x93\xc8ELLO\x01\xff";:@KA$')

    def test_literals_and_statement_boundaries(self):
        prg = tokenize('10 DATA GOTO,"A:PRINT":PRINT#5,"?":REM GOTO10')
        self.assertEqual(prg[6:-3], b'\x83 GOTO,"A:PRINT":\x985,"?":\x8f GOTO10')

    def test_invalid_lines(self):
        for source in ("10 END\n10 STOP", "20 END\n10 STOP", "64000 END", "PRINT"):
            with self.subTest(source=source), self.assertRaises(ValueError):
                tokenize(source)

    def test_bad_escape_reports_basic_line(self):
        for code in ("{clr", "{unknown}", "{$00}", "{$gg}"):
            with self.subTest(code=code), self.assertRaisesRegex(ValueError, "BASIC line 100"):
                tokenize(f'100 @P"{code}"')
