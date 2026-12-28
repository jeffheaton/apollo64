"""Tokenize Apollo64's printable BASIC V2 listings into linked Commodore PRGs."""

import re
import struct


# The order is the C64 ROM token table. In particular PRINT# precedes PRINT.
_KEYWORDS = """
END FOR NEXT DATA INPUT# INPUT DIM READ LET GOTO RUN IF RESTORE GOSUB RETURN REM
STOP ON WAIT LOAD SAVE VERIFY DEF POKE PRINT# PRINT CONT LIST CLR CMD SYS OPEN
CLOSE GET NEW TAB( TO FN SPC( THEN NOT STEP + - * / ^ AND
OR > = < SGN INT ABS USR FRE POS SQR RND LOG EXP COS SIN
TAN ATN PEEK LEN STR$ VAL ASC CHR$ LEFT$ RIGHT$ MID$ GO
""".split()
_TOKENS = {word: token for token, word in enumerate(_KEYWORDS, 0x80)}
_TOKENS["?"] = _TOKENS["PRINT"]
_KEYWORD = re.compile("|".join(map(re.escape, _TOKENS)))

_CODES = {
    # Apollo's MCI routine interprets these bytes during output.
    "newline": 0x01, "rainbow": 0x04, "upper": 0x0F,
    # PETSCII control codes and shifted letters.
    "white": 0x05, "bell": 0x07, "return": 0x0D, "lower": 0x0E,
    "down": 0x11, "rvs": 0x12, "home": 0x13, "red": 0x1C,
    "right": 0x1D, "green": 0x1E, "blue": 0x1F, "orange": 0x81,
    "f1": 0x85, "up": 0x91, "off": 0x92, "clr": 0x93,
    "gray": 0x98, "lightblue": 0x9A, "lightgray": 0x9B, "purple": 0x9C,
    "left": 0x9D, "yellow": 0x9E, "cyan": 0x9F, "pi": 0xFF,
    **{"shift-" + chr(letter): letter + 0x80 for letter in range(65, 91)},
}


def _body(text: str) -> bytes:
    """Leave quoted strings, DATA fields, REM text and Apollo's @ commands intact."""
    result = bytearray()
    quoted = data = comment = False
    pos = 0
    while pos < len(text):
        char = text[pos]
        if char == "{":
            end = text.find("}", pos)
            code = text[pos + 1:end]
            if end < 0:
                raise ValueError("unterminated PETSCII escape")
            if code in _CODES:
                result.append(_CODES[code])
            elif re.fullmatch(r"\$[0-9A-Fa-f]{2}", code) and code != "$00":
                result.append(int(code[1:], 16))
            else:
                raise ValueError(f"invalid PETSCII escape {{{code}}}")
            pos = end + 1
            continue
        if not " " <= char <= "_":
            raise ValueError(f"unexpected {char!r}, use uppercase BASIC or a PETSCII escape")
        if not comment and not quoted and not data:
            match = _KEYWORD.match(text, pos)
            if match:
                word = match.group()
                result.append(_TOKENS[word])
                comment = word == "REM"
                data = word == "DATA"
                pos = match.end()
                continue
        if char == '"':
            quoted = not quoted
        elif char == ":" and not quoted:
            data = False
        result.append(ord(char))
        pos += 1
    return bytes(result)


def tokenize(source: str, start: int = 0x0801) -> bytes:
    """Build a PRG with a load address, linked numbered lines and a zero link."""
    prg = bytearray(struct.pack("<H", start))
    previous = -1
    for row, line in enumerate(source.splitlines(), 1):
        if not line.strip():
            continue
        match = re.fullmatch(r"([0-9]+) (.+)", line)
        if not match:
            raise ValueError(f"source row {row}: expected a line number, space and statement")
        number = int(match[1])
        if not previous < number <= 63999:
            raise ValueError(f"source row {row}: BASIC lines must increase from 0 to 63999")
        previous = number
        try:
            body = _body(match[2])
        except ValueError as exc:
            raise ValueError(f"BASIC line {number}: {exc}") from exc
        # The two-byte file header is not loaded. Each line adds a link,
        # a line number and a zero terminator to the tokenized statement.
        link = start + len(prg) - 2 + 5 + len(body)
        if link > 0xFFFE or len(body) > 250:
            raise ValueError(f"BASIC line {number}: program or line too long")
        prg += struct.pack("<HH", link, number) + body + b"\0"
    return bytes(prg) + b"\0\0"
