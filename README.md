# NerdDeck

Turn an unused NerdMiner V2 into a small touch dashboard for your Mac.

![The board in its case on a wooden desk, showing the time, the current song and four buttons](docs/images/photo.jpg)

- **Next meeting:** counts down, and joins the call when you tap it.
- **Microphone:** one tap mutes every microphone. The top of the screen turns red, and
  a label appears on your Mac's displays, so you don't forget. It also notices when you
  mute with your keyboard.
- **Spotify:** shows the current song. Tap to play or pause, and hold to skip.
- **Focus timer:** 25 minutes, or any length you choose. It can also silence your Mac's
  notifications.
- **Claude Code:** shows when it is working, needs you or is done. Tap to go to it.
- **Your own buttons:** open links and apps, press keyboard shortcuts, or run scripts.
- **Six layouts and five themes.**

| Muted | Something needs you |
|---|---|
| ![The top of the screen and the Mic button are red](docs/images/muted.png) | ![An amber Needs you badge, with a meeting in 4 minutes](docs/images/needs-you.png) |

The board connects over USB and never uses Wi-Fi. A small menu bar app on the Mac works
out what to show and does what you tap.

## What you need

- A NerdMiner V2 built on the **ESP32-2432S028R** board, also sold as the "Cheap Yellow
  Display". It has a 2.8 inch, 320x240 touchscreen.
- A Mac with **macOS 15** or later. There is no Windows or Linux version.
- A USB cable that carries data. Some only charge.

> [!NOTE]
> This has been tested on one board and one Mac. Boards sold under the same name can have
> a different screen, so please open an issue if yours looks wrong.

## Get started

1. [Back up your NerdMiner](docs/nerdminer-backup.md) if you may want to mine again.
   Installing NerdDeck erases it.
2. [Install NerdDeck](docs/install.md) on the board and the Mac.
3. [Choose your buttons, layout and theme](docs/settings.md).
4. Optional: [show Claude Code's status](docs/claude-code.md).

If something doesn't work, see [Fixing problems](docs/troubleshooting.md). To change the
code, see [Development](docs/development.md).

## Privacy

NerdDeck has no account, server or tracking, and makes no network requests of its own. It
reads your calendar on your Mac, and sends only what the screen shows to the board over
USB. For Claude Code, it stores a session's ID, state, time and app, and never what you or
Claude wrote.

## License and credits

The code is under the [MIT License](LICENSE). The Noto Sans fonts are under the
[SIL Open Font License](firmware/fonts/OFL.txt).

NerdDeck is not connected to the [NerdMiner project](https://github.com/BitMaker-hub/NerdMiner_v2),
Spotify, Raycast or Anthropic. It was built with [Claude Code](https://claude.com/claude-code).
