#!/usr/bin/env python3
"""Point Claude Code's status line at this clone's statusline-command.sh.

Sets only the "statusLine" key in ~/.claude/settings.json (after a timestamped
backup). Works on Windows (Git Bash) and Linux; standard library only.

    python install-statusline.py             install / update
    python install-statusline.py --dry-run   print the command, change nothing
    python install-statusline.py --uninstall remove the statusLine key
"""
import argparse
import datetime
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "statusline-command.sh"
SETTINGS = Path.home() / ".claude" / "settings.json"


def fwd(path):
    return str(path).replace("\\", "/")


def quote(text):
    return f'"{text}"' if " " in text else text


def windows_git_bash():
    """Git for Windows' bash. Never a bare `bash`: System32's is WSL."""
    candidates = [Path("C:/Program Files/Git/bin/bash.exe")]
    git_dirs = []
    try:
        out = subprocess.run(["git", "--exec-path"], capture_output=True, text=True, check=True).stdout.strip()
        if out:
            git_dirs.append(Path(out))  # <git>/mingw64/libexec/git-core
    except (OSError, subprocess.CalledProcessError):
        pass
    try:
        out = subprocess.run(["where", "git"], capture_output=True, text=True, check=True).stdout
        git_dirs += [Path(line.strip()) for line in out.splitlines() if line.strip()]
    except (OSError, subprocess.CalledProcessError):
        pass
    for start in git_dirs:
        for parent in [start, *start.parents]:
            candidates.append(parent / "bin" / "bash.exe")
    for candidate in candidates:
        if candidate.is_file() and "system32" not in fwd(candidate).lower():
            return fwd(candidate)
    sys.exit("Git Bash not found (tried C:/Program Files/Git/bin/bash.exe and paths derived from git). "
             "Install Git for Windows; a bare `bash` would resolve to WSL and is not used.")


def build_command():
    bash = windows_git_bash() if os.name == "nt" else (shutil.which("bash") or "/usr/bin/env bash")
    if bash == "/usr/bin/env bash":
        return f"{bash} {quote(fwd(SCRIPT))}"
    return f"{quote(bash)} {quote(fwd(SCRIPT))}"


def load_settings():
    if not SETTINGS.exists():
        return {}
    return json.loads(SETTINGS.read_text(encoding="utf-8"))


def backup():
    if not SETTINGS.exists():
        return None
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    target = SETTINGS.with_name(f"settings.json.bak-{stamp}")
    shutil.copy2(SETTINGS, target)
    return target


def save(settings):
    SETTINGS.parent.mkdir(parents=True, exist_ok=True)
    # Keep the file's existing line-ending style (LF unless it already used CRLF).
    crlf = SETTINGS.exists() and b"\r\n" in SETTINGS.read_bytes()
    text = json.dumps(settings, indent=2, ensure_ascii=False) + "\n"
    with open(SETTINGS, "w", encoding="utf-8", newline="\r\n" if crlf else "\n") as handle:
        handle.write(text)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dry-run", action="store_true", help="print the command it would set; change nothing")
    parser.add_argument("--uninstall", action="store_true", help="remove the statusLine key")
    args = parser.parse_args()

    if args.uninstall:
        if args.dry_run:
            print("would remove the statusLine key from", SETTINGS)
            return
        settings = load_settings()
        bak = backup()
        settings.pop("statusLine", None)
        save(settings)
        print("removed statusLine; backup:", bak)
        return

    command = build_command()
    if args.dry_run:
        print(command)
        return
    settings = load_settings()
    bak = backup()
    settings["statusLine"] = {"type": "command", "command": command}
    save(settings)
    print("statusLine set to:", command)
    print("backup:", bak)


main()
