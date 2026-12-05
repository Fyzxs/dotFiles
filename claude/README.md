# Claude Code status line

One line: working directory | git branch and dirty counts | up/down | model and effort | context % | rate limits (only above 50%).
On Windows the path is shown in native `D:\...` form; on Linux it is shown as is.

Needs `bash`, `git` and Python 3 (or `jq`). Windows needs Git for Windows (Git Bash).

## Install

```
python claude/install-statusline.py --dry-run   # show the command, change nothing
python claude/install-statusline.py
```

The installer points `statusLine` in `~/.claude/settings.json` straight at this clone's
`statusline-command.sh` (no symlinks), so `git pull` updates the status line. It backs the file up
to `settings.json.bak-<timestamp>` first and touches no other key. Re-running is safe.

If you move the clone, run the installer again.

## Uninstall / revert

```
python claude/install-statusline.py --uninstall
```

This removes only the `statusLine` key (after a backup). To revert further, copy a
`settings.json.bak-<timestamp>` over `settings.json`.
