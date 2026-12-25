"""Writes the board's font headers from Noto Sans. Run: python3 make_font.py (needs Pillow)."""
from pathlib import Path

from PIL import ImageFont

HERE = Path(__file__).parent
OUT = HERE / "generated"
LATIN = (0x20, 0x17F)
ASCII = (0x20, 0x7E)
CLOCK = (0x20, 0x3A)
FONTS = [
    ("NotoMedium12", "NotoSans-Medium.ttf", 12, ASCII),
    ("NotoMedium14", "NotoSans-Medium.ttf", 14, LATIN),
    ("NotoMedium18", "NotoSans-Medium.ttf", 18, LATIN),
    ("NotoBold18", "NotoSans-Bold.ttf", 18, LATIN),
    ("NotoBold22", "NotoSans-Bold.ttf", 22, CLOCK),
    ("NotoBold28", "NotoSans-Bold.ttf", 28, ASCII),
    ("NotoBold40", "NotoSans-Bold.ttf", 40, ASCII),
    ("NotoBold60", "NotoSans-Bold.ttf", 60, CLOCK),
]


def glyph(font, code):
    """Returns the packed bits and (width, height, advance, x offset, y offset from the baseline)."""
    if 0x7F <= code <= 0x9F:
        return b"", (0, 0, 0, 0, 0)
    text = chr(code)
    advance = round(font.getlength(text, mode="1"))
    left, top, right, bottom = font.getbbox(text, mode="1", anchor="ls")
    width, height = right - left, bottom - top
    if not width or not height:
        return b"", (0, 0, advance, 0, 0)
    mask = font.getmask(text, mode="1")
    assert mask.size == (width, height), (text, mask.size, (width, height))
    bits = "".join("1" if mask.getpixel((x, y)) else "0" for y in range(height) for x in range(width))
    bits += "0" * (-len(bits) % 8)
    return int(bits, 2).to_bytes(len(bits) // 8, "big"), (width, height, advance, left, top)


def header(name, file, size, first_last):
    font = ImageFont.truetype(str(HERE / file), size, layout_engine=ImageFont.Layout.BASIC)
    first, last = first_last
    data, rows = bytearray(), []
    for code in range(first, last + 1):
        bits, metrics = glyph(font, code)
        rows.append("{%d,%d,%d,%d,%d,%d}" % (len(data), *metrics))
        data += bits
    ascent, descent = font.getmetrics()
    hexes = [f"0x{b:02X}" for b in data]
    lines = [",".join(hexes[i:i + 24]) for i in range(0, len(hexes), 24)]
    return (
        f"// Made by make_font.py from {file} at {size} px. SIL Open Font License, see ../OFL.txt.\n"
        "#pragma once\n\n"
        f"const uint8_t {name}Bitmaps[] PROGMEM = {{\n" + ",\n".join(lines) + "};\n\n"
        f"const lgfx::GFXglyph {name}Glyphs[] PROGMEM = {{\n" + ",\n".join(rows) + "};\n\n"
        f"const lgfx::GFXfont {name}((uint8_t*){name}Bitmaps, (lgfx::GFXglyph*){name}Glyphs, "
        f"0x{first:X}, 0x{last:X}, {ascent + descent});\n"
    ), len(data) + 12 * len(rows)


OUT.mkdir(exist_ok=True)
for name, file, size, codes in FONTS:
    text, used = header(name, file, size, codes)
    (OUT / f"{name}.h").write_text(text)
    print(name, used, "bytes")
