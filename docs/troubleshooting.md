# Fixing problems

Open NerdDeck's menu first, because it says what the problem is.

| Problem | What to do |
|---|---|
| The board stays on "Waiting for Mac" | Check that NerdDeck is running. Try another USB cable, because some only charge |
| The upload says the port is busy | Choose **Release Board** in NerdDeck's menu, upload again, then choose **Reconnect** |
| The upload finds no port | Run `ls /dev/cu.usbserial*`. If nothing is listed, try another cable or USB port |
| "The board needs the new firmware" | [Put the firmware on the board](install.md#2-put-the-firmware-on-the-board) again |
| Taps land in the wrong place | Hold the board's BOOT button for two seconds, then press the marker in each corner |
| Colors or the picture look wrong | Your board may have a different screen. Please open an issue with a photo and a link to where you bought it |
| A new meeting is missing | Check that Calendar shows it. Work accounts can take several minutes to update |
| The song is missing | Allow NerdDeck to control Spotify under System Settings > Privacy & Security > Automation. Then play or pause the song. `Meeting first` and `Big buttons` never show it |
| Mic shows "Failed" | One of your microphones can't be muted. NerdDeck turns them all back on, so people can still hear you |
| Notifications still appear during the focus timer | Look for a problem in NerdDeck's menu, then run both shortcuts in the Shortcuts app to check them. See [the setup](settings.md#silence-notifications-with-the-focus-timer) |
| "Working" or "Needs you" stays | Tap the badge, or see [Claude Code status](claude-code.md#good-to-know) |

To see what NerdDeck has been doing:

```bash
log show --last 10m --predicate 'subsystem == "io.github.krcalcn.nerddeck"'
```
