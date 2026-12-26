# Settings

Choose **Edit Config** in NerdDeck's menu, or open `~/.config/nerddeck/config.json`.
Changes apply about a second after you save. If there is a mistake, the menu says what it
is, and the board keeps the last settings that worked.

This is what you start with:

```json
{
  "buttons": [
    { "label": "Mic", "action": { "type": "toggle-mic" } },
    { "label": "Spotify", "action": { "type": "spotify" } },
    { "label": "Focus", "action": { "type": "focus" } },
    { "label": "Confetti", "action": { "type": "link", "url": "raycast://confetti" } }
  ],
  "focusMinutes": 25,
  "calendars": [],
  "layout": "Today",
  "theme": "Midnight"
}
```

| Setting | Meaning |
|---|---|
| `buttons` | Up to four buttons |
| `focusMinutes` | Length of the focus timer, from 1 to 180 |
| `focusShortcuts` | Optional. Turns on [macOS Focus](#silence-notifications-with-the-focus-timer) with the timer |
| `calendars` | Names of the calendars to use. Empty means all |
| `layout` | One of the [layouts](#layouts) |
| `theme` | One of the [themes](#themes) |

## Buttons

Every button needs a `label` and an `action`. Two more settings are optional:

- `"color": "4A154B"` replaces the theme's color.
- `"confirm": true` asks for a second tap.

| Action | What it does |
|---|---|
| `{ "type": "toggle-mic" }` | Mutes or unmutes every microphone |
| `{ "type": "spotify" }` | Tap to play or pause, hold to skip |
| `{ "type": "focus" }` | Starts the timer. While it runs, tap twice to stop it |
| `{ "type": "link", "url": "https://example.com" }` | Opens a link, including app links such as `raycast://confetti` |
| `{ "type": "app", "name": "Slack" }` | Opens an app |
| `{ "type": "shortcut", "keys": "cmd+shift+4" }` | Presses keys. Needs the Accessibility permission |
| `{ "type": "script", "path": "~/bin/deploy.sh" }` | Runs an executable script and shows whether it worked |

What a script prints is kept in `~/Library/Logs/NerdDeck`, one file per script, from its
latest run.

## Silence notifications with the focus timer

The focus timer can turn on Do Not Disturb, or another macOS Focus, and turn it off when the
timer ends or you stop it. macOS allows this only through the Shortcuts app, so you create
two shortcuts once:

1. Open **Shortcuts** and create a shortcut named `NerdDeck Focus On`.
2. Add the **Set Focus** action and set it to turn **Do Not Disturb** **On** until
   **Turned Off**.
3. Create a second shortcut named `NerdDeck Focus Off`, with **Set Focus** set to turn
   **Do Not Disturb** **Off**.
4. Add this to your settings:

   ```json
   "focusShortcuts": { "on": "NerdDeck Focus On", "off": "NerdDeck Focus Off" },
   ```

You can pick another Focus, such as Work, but use the same one in both shortcuts.

- If **Share across devices** is on in your Mac's Focus settings, your iPhone goes quiet too.
- If the same Focus was already on, it is also turned off when the timer ends.
- If you quit NerdDeck while the timer runs, Focus stays on until you open NerdDeck again and
  the timer ends.

## Layouts

| `Today` | `Side rail` |
|---|---|
| ![Today](images/layout-today.png) | ![Side rail](images/layout-side-rail.png) |

| `Big clock` | `Meeting first` |
|---|---|
| ![Big clock](images/layout-big-clock.png) | ![Meeting first](images/layout-meeting-first.png) |

| `Big buttons` | `Split` |
|---|---|
| ![Big buttons](images/layout-big-buttons.png) | ![Split](images/layout-split.png) |

`Meeting first` and `Big buttons` have no room for the song.

## Themes

| `Midnight` | `Paper` |
|---|---|
| ![Midnight](images/theme-midnight.png) | ![Paper](images/theme-paper.png) |

| `Amber` | `Mono` |
|---|---|
| ![Amber](images/theme-amber.png) | ![Mono](images/theme-mono.png) |

| `Ocean` | |
|---|---|
| ![Ocean](images/theme-ocean.png) | |

Muted is always red, whatever the theme.

## What the meeting shows

- Only events with other people or a call link count.
- The time turns amber 5 minutes before the start, and red for the first 5 minutes.
- Tapping joins Google Meet, Zoom, Teams and Webex calls. Without a call link, it opens
  Calendar.

## When you are muted

The top of the screen and the Mic button turn red, and this label is on every display. The
menu bar icon turns into a red crossed-out microphone.

![A red Mic muted label at the top of the Mac's screen](images/mac-label.png)
