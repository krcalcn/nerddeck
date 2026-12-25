# Development

The Mac works out every word, color and position. The board draws them and reports taps. So
most changes, including new layouts and themes, need no new firmware.

| Folder | Contents |
|---|---|
| `firmware/` | The board: drawing, touch and USB messages |
| `mac/Sources/NerdDeckCore` | Decisions without any input or output: settings, layouts, meetings, messages |
| `mac/Sources/NerdDeckSystem` | The Mac side: microphones, calendar, Spotify, USB |
| `mac/Sources/NerdDeck` | The menu bar app |
| `mac/hooks`, `mac/scripts` | The Claude Code hook, its installer and the app build |

## Tests

```bash
swift test --package-path mac
```

```bash
pio test -d firmware -e native
```

```bash
python3 mac/scripts/test_claude_hooks.py
```

With the board plugged in and NerdDeck not running, this also tests the real connection:

```bash
NERDDECK_BOARD=1 swift test --package-path mac --filter BoardTests
```

## Add a layout or theme

Add it to `mac/Sources/NerdDeckCore/Designs.swift`, including the `all` list. The tests
check that a layout fills the 320x240 screen and that a theme's text is easy to read.

## Messages

Each message is one line: JSON, a tab, a CRC-32 checksum and a newline, at 460800 baud. The
board asks for the whole screen again if it misses one. If you change the messages, raise
the version number on both sides.

## Fonts

`firmware/fonts/make_font.py` makes the font files in `firmware/fonts/generated` from Noto
Sans. It needs Pillow.
