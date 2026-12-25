# Claude Code status

NerdDeck can show what [Claude Code](https://claude.com/claude-code) is doing on your Mac:

| Badge | Meaning |
|---|---|
| Working | Claude is busy |
| Needs you | Claude is waiting for a permission or an answer |
| Done | Claude has finished |

Tap the badge to bring that session's app forward. This also clears "Needs you" and "Done".

## Add it

Install the NerdDeck app first. Then run this in the project's folder:

```bash
python3 mac/scripts/claude_hooks.py
```

This adds small background commands, called hooks, to `~/.claude/settings.json`. It makes a
backup beside the file first, and leaves your other settings alone. Sessions that are
already open may need a restart.

## Remove it

```bash
python3 mac/scripts/claude_hooks.py --remove
```

## What is stored

Only each session's ID, state, time and app, in
`~/Library/Application Support/NerdDeck/claude`. Your prompts, Claude's answers, file names
and commands are never stored.

## Good to know

- If the script says the `claude` command is too old, update Claude Code and run the script
  again. Until then, "Working" can stay after you press Esc.
- After you approve a long command, "Needs you" can stay until that command ends.
- Sessions that run in the cloud are not shown.
