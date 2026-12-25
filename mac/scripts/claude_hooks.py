#!/usr/bin/env python3
"""Adds NerdDeck's hooks to Claude Code's settings, or takes them out with --remove."""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

MARK = "nerddeck-claude-hook"
HOOK = f"$HOME/Applications/NerdDeck.app/Contents/Resources/{MARK}"

# event, matcher, state
EVENTS = [
    ("UserPromptSubmit", None, "working"),
    ("PostToolUse", None, "working"),
    ("PostToolUseFailure", None, "working"),
    ("PermissionRequest", None, "needs"),
    ("PreToolUse", "AskUserQuestion", "needs"),
    # Comes a few seconds later, in case other work running at the same time hid the request.
    ("Notification", "permission_prompt", "needs"),
    ("Stop", None, "done"),
    ("StopFailure", None, "done"),
    ("Interrupt", None, "idle"),
    ("SessionEnd", None, "idle"),
]
# Claude Code 2.1.100 ignores a whole settings file that names an event it does not know.
# This is the oldest version in which Interrupt was seen to work.
INTERRUPT_SINCE = (2, 1, 358)


def terminal_version():
    """The version of the claude command, or None if there is no such command."""
    claude = shutil.which("claude")
    if not claude:
        return None
    return subprocess.run([claude, "--version"], capture_output=True, text=True, timeout=30).stdout


def knows_interrupt(version):
    match = re.match(r"(\d+)\.(\d+)\.(\d+)", (version or "").strip())
    return bool(match) and tuple(map(int, match.groups())) >= INTERRUPT_SINCE


def check(settings):
    hooks = settings.get("hooks", {}) if isinstance(settings, dict) else None
    fine = isinstance(hooks, dict) and all(
        isinstance(groups, list) and all(isinstance(g, dict) and isinstance(g.get("hooks"), list) for g in groups)
        for groups in hooks.values()
    )
    if not fine:
        raise ValueError("it does not look like Claude Code settings")


def without_ours(settings):
    result = dict(settings)
    if "hooks" not in settings:
        return result
    hooks = {}
    for event, groups in settings["hooks"].items():
        kept = []
        for group in groups:
            others = [h for h in group["hooks"] if MARK not in str(h.get("command", ""))]
            if others or not group["hooks"]:
                kept.append({**group, "hooks": others})
        if kept or not groups:
            hooks[event] = kept
    if hooks or not settings["hooks"]:
        result["hooks"] = hooks
    else:
        del result["hooks"]
    return result


def with_ours(settings, interrupt):
    result = without_ours(settings)
    hooks = dict(result.get("hooks", {}))
    for event, matcher, state in EVENTS:
        if event == "Interrupt" and not interrupt:
            continue
        # Does nothing if NerdDeck was deleted without removing the hooks.
        command = f'hook="{HOOK}"; [ ! -x "$hook" ] || "$hook" {state}'
        group = {"hooks": [{"type": "command", "command": command, "async": True}]}
        if matcher:
            group = {"matcher": matcher, **group}
        hooks[event] = hooks.get(event, []) + [group]
    result["hooks"] = hooks
    return result


def back_up(file):
    backup = file.with_name(file.name + ".before-nerddeck")
    number = 2
    while backup.exists():
        backup = file.with_name(f"{file.name}.before-nerddeck-{number}")
        number += 1
    shutil.copy2(file, backup)
    return backup


def replace(file, settings):
    file.parent.mkdir(parents=True, exist_ok=True)
    handle, temp = tempfile.mkstemp(dir=file.parent)
    with os.fdopen(handle, "w", encoding="utf-8") as out:
        out.write(json.dumps(settings, indent=2, ensure_ascii=False) + "\n")
    if file.exists():
        shutil.copymode(file, temp)
    os.replace(temp, file)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--remove", action="store_true")
    parser.add_argument("--settings", type=Path, default=Path.home() / ".claude/settings.json")
    parser.add_argument("--claude-version", help="instead of asking the claude command")
    args = parser.parse_args()

    version = None if args.remove else args.claude_version or terminal_version()
    file = Path(os.path.realpath(args.settings))
    try:
        old = json.loads(file.read_text(encoding="utf-8")) if file.exists() else {}
        check(old)
    except (OSError, ValueError) as error:
        sys.exit(f"{file} was left alone: {error}")

    interrupt = knows_interrupt(version)
    new = without_ours(old) if args.remove else with_ours(old, interrupt)
    if not interrupt and not args.remove:
        if version is None:
            print("No claude command was found, so pressing Esc will not be reported. If every Claude Code here is\n"
                  "2.1.358 or newer, run this again with --claude-version 2.1.358.")
        else:
            print("The claude command is too old to report Esc. Update it, then run this again.")
    if new == old:
        print("Nothing to change.")
        return
    if file.exists() and not args.remove:
        print(f"Backup: {back_up(file)}")
    replace(file, new)
    print(f"{'Removed from' if args.remove else 'Added to'} {file}")


if __name__ == "__main__":
    main()
