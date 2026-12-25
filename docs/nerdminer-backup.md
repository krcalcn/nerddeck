# Back up and restore a NerdMiner

This saves everything on the board, so you can go back to mining later.

> [!CAUTION]
> The backup contains your Wi-Fi password and mining settings. Keep it private: don't share
> it or add it to git.

## Back it up

1. Install the tool:

   ```bash
   brew install esptool
   ```

2. Plug the board in and find its port:

   ```bash
   ls /dev/cu.usbserial*
   ```

3. Read the board. This takes about six minutes. Use your port if it is different:

   ```bash
   esptool --port /dev/cu.usbserial-110 read-flash 0 0x400000 ~/nerdminer-backup.bin
   ```

4. Check the backup against the board:

   ```bash
   esptool --port /dev/cu.usbserial-110 verify-flash 0 ~/nerdminer-backup.bin
   ```

If reading stops with an error, plug the board straight into the Mac instead of a hub.

## Restore it

Choose **Quit NerdDeck** in its menu, then run:

```bash
esptool --port /dev/cu.usbserial-110 write-flash 0 ~/nerdminer-backup.bin
```

Without a backup, you can install the
[NerdMiner firmware](https://github.com/BitMaker-hub/NerdMiner_v2) again and enter your
settings once more.
