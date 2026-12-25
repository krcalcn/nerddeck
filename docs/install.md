# Install NerdDeck

You build both parts yourself. There is no ready-made download yet.

> [!WARNING]
> Step 2 erases what is on the board, including a NerdMiner's settings.
> [Back it up first](nerdminer-backup.md) if you may want it back.

## 1. Get the tools and the code

You need Xcode 26 or its command line tools, and [Homebrew](https://brew.sh).

```bash
xcode-select --install
```

```bash
brew install platformio
```

```bash
git clone https://github.com/krcalcn/nerddeck.git
```

```bash
cd nerddeck
```

## 2. Put the firmware on the board

Plug the board into the Mac and run:

```bash
pio run -d firmware -t upload
```

The first time, the board asks you to press a marker in each corner to set up the
touchscreen. It then shows "Waiting for Mac".

## 3. Install the Mac app

```bash
mac/scripts/bundle.sh
```

```bash
open ~/Applications/NerdDeck.app
```

A small grid icon appears in the menu bar, and the board shows the dashboard within about
10 seconds. To open NerdDeck when you log in, choose **Start at Login** in its menu.

## 4. Allow what you want to use

macOS asks for these the first time they are needed. It may ask again after you update.

| Permission | Used for |
|---|---|
| Calendars | Reading your next meeting |
| Automation: Spotify | Play, pause, next song and the song's name |
| Accessibility | Only for buttons that press a keyboard shortcut |

Meetings come from the Mac's Calendar app, so add your work account under
**System Settings > Internet Accounts**. The starter Confetti button needs
[Raycast](https://www.raycast.com), which asks once whether links may open it.

## Update

1. Get the new code with `git pull`.
2. Choose **Quit NerdDeck** in its menu.
3. Repeat steps 2 and 3 above. Your settings and touch setup are kept.

## Uninstall

1. Turn off **Start at Login**, then choose **Quit NerdDeck**.
2. If you added the Claude Code hooks, [remove them](claude-code.md#remove-it).
3. Delete `~/Applications/NerdDeck.app`, `~/.config/nerddeck`,
   `~/Library/Application Support/NerdDeck` and `~/Library/Logs/NerdDeck`.
4. To mine again, [restore your NerdMiner](nerdminer-backup.md#restore-it).
