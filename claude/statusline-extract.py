"""Fallback JSON field extractor for statusline-command.sh when jq is missing.

Reads the status line payload on stdin, prints the same 13 fields jq would,
joined by the unit separator (0x1f). Run with: python -I statusline-extract.py
"""
import json
import sys


def dig(obj, *path):
    for key in path:
        if not isinstance(obj, dict) or key not in obj or obj[key] is None:
            return ""
        obj = obj[key]
    return obj


def first(*values):
    for value in values:
        if value != "":
            return value
    return ""


def main():
    d = json.load(sys.stdin)
    pc = dig(d, "prompt_cache")
    cold = ""
    if isinstance(pc, dict) and pc.get("caching_observed") is True and pc.get("warm") is False:
        causes = dig(pc, "last_miss_cause", "causes")
        cold = causes[0] if isinstance(causes, list) and causes else "unknown"
    fields = [
        first(dig(d, "workspace", "current_dir"), dig(d, "cwd")),
        first(dig(d, "workspace", "git_worktree"), dig(d, "worktree", "name")),
        dig(d, "model", "display_name"),
        dig(d, "effort", "level"),
        dig(d, "context_window", "used_percentage"),
        dig(d, "rate_limits", "five_hour", "used_percentage"),
        dig(d, "rate_limits", "seven_day", "used_percentage"),
        dig(d, "pr", "number"),
        dig(d, "pr", "kind"),
        dig(d, "pr", "review_state"),
        cold,
        dig(d, "session_name"),
        dig(d, "agent", "name"),
    ]
    sys.stdout.write("\x1f".join(str(f) for f in fields) + "\n")


main()
