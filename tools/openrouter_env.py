"""The OpenRouter key for Leaping Tiger's generator scripts (ADR 0017, ADR 0018).

Every script that calls OpenRouter (tools/audio/make_voice.py, tools/art/make_images.py,
tools/art/make_concepts.py) gets its key here, from the first of these that has one:

1. OPENROUTER_API_KEY in the environment;
2. OPENROUTER_API_KEY=... in .env at the repo root (git-ignored; copy .env.example); in a
   git worktree, which has no .env of its own, the main checkout's .env;
3. the old macOS keychain item openrouter-leaping-tiger-voice (deprecated, with a note).

The key is never printed. Standard library only:

    sys.path.insert(0, str(ROOT / "tools"))
    from openrouter_env import api_key
    key = api_key()          # exits with a message when there is none
"""

from __future__ import annotations

import functools
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENV_FILE = ROOT / ".env"
NAME = "OPENROUTER_API_KEY"
KEYCHAIN_ITEM = "openrouter-leaping-tiger-voice"


def _from_env_file(path: Path) -> str:
    """NAME's value in a .env file: KEY=VALUE lines, # comments, optional quotes and 'export'."""
    if not path.is_file():
        return ""
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        line = line.removeprefix("export ").strip()
        name, sep, value = line.partition("=")
        if not sep or name.strip() != NAME:
            continue
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
            value = value[1:-1]
        else:
            value = value.split(" #", 1)[0].strip()
        return value
    return ""


def _env_files() -> list[Path]:
    """This checkout's .env, then the main checkout's when this is a git worktree."""
    files = [ENV_FILE]
    if shutil.which("git"):
        r = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--path-format=absolute", "--git-common-dir"],
                           capture_output=True, text=True)
        if r.returncode == 0 and r.stdout.strip():
            main = Path(r.stdout.strip()).parent / ".env"
            if main.resolve() != ENV_FILE.resolve():
                files.append(main)
    return files


def _from_keychain() -> str:
    if sys.platform != "darwin" or shutil.which("security") is None:
        return ""
    r = subprocess.run(["security", "find-generic-password", "-s", KEYCHAIN_ITEM, "-w"],
                       capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


@functools.cache
def find_key() -> str:
    """The key, or "" if none of the three places has one."""
    key = os.environ.get(NAME, "").strip()
    if key:
        return key
    for path in _env_files():
        key = _from_env_file(path)
        if key:
            return key
    key = _from_keychain()
    if key:
        print(f"note: the OpenRouter key came from the macOS keychain item {KEYCHAIN_ITEM}, which is "
              f"deprecated; put it in .env instead (see .env.example)", file=sys.stderr)
    return key


def api_key() -> str:
    """The key; exits with a clear message if there is none."""
    key = find_key()
    if not key:
        sys.exit(f"no OpenRouter key: copy .env.example to .env at the repo root ({ROOT}) and set "
                 f"{NAME}= in it (or export {NAME})")
    return key
