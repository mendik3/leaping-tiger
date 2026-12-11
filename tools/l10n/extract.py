#!/usr/bin/env python3
"""Collects every player-facing line of Leaping Tiger into locale/messages.pot
(ADR 0018). The English line is its own key (gettext style). A line is found:

- in a call that translates it, anywhere under scripts/: tr("..."),
  tr_n("...", "...", n), atr("..."), L10n.t("..."), TranslationServer.translate("...");
- on a line marked "# l10n": every string literal on it (constants whose
  entries are translated where they are shown, and text the host sends that
  each player's game translates);
- in scripts/shared/rules.gd, in the constants that hold names and lines
  players read (RULES_TEXT): Rules stays English, the client translates
  what it shows from it (L10n).

    python3 tools/l10n/extract.py           # writes locale/messages.pot
    python3 tools/l10n/extract.py --check   # exit 1 if messages.pot is out of date

Standard library only. tools/l10n/translate.py turns the template into
locale/ru.po and locale/he.po.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPTS = ROOT / "scripts"
RULES_GD = SCRIPTS / "shared" / "rules.gd"
POT = ROOT / "locale" / "messages.pot"

# A GDScript string literal (double quotes; the game uses no single-quoted text).
STR = r'"((?:[^"\\\n]|\\.)*)"'
CALL = re.compile(r"(?:\btr|\batr|\bL10n\.t|\bTranslationServer\.translate)\(\s*" + STR)
CALL_N = re.compile(r"\btr_n\(\s*" + STR + r"\s*,\s*" + STR)
MARK = re.compile(r"#\s*l10n\b")
LITERAL = re.compile(STR)

# rules.gd: const -> the dictionary keys whose string values players read, or
# None for "every string value" (lists of lines, and dictionaries of them).
RULES_TEXT: dict[str, tuple[str, ...] | None] = {
    "GOLF_FU_COURSES": ("title",),
    "TEAM_NAMES": None,
    "DUMMY_MODE_TITLES": None,
    "ARENAS": ("title",),
    "BOSSES": ("title", "short", "arena_title"),
    "AI_SPEECH": ("text",),
    "AI_TAUNTS": None,
    "AI_TAUNTS_ANIMAL": None,
    "TWISTS": ("title",),
    "ANIMALS": ("title", "tagline", "trait"),
    "SIGNATURES": ("name", "about"),
    "COMBOS": ("name",),
}


def unescape(s: str) -> str:
    """A GDScript literal's text."""
    out, i = [], 0
    simple = {"n": "\n", "t": "\t", '"': '"', "\\": "\\", "'": "'", "r": "\r"}
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            if n in simple:
                out.append(simple[n])
                i += 2
                continue
            if n == "u" and i + 6 <= len(s):
                out.append(chr(int(s[i + 2:i + 6], 16)))
                i += 6
                continue
        out.append(c)
        i += 1
    return "".join(out)


def code_part(line: str) -> str:
    """The line without its trailing comment (a # outside a string)."""
    in_str = False
    i = 0
    while i < len(line):
        c = line[i]
        if c == "\\" and in_str:
            i += 2
            continue
        if c == '"':
            in_str = not in_str
        elif c == "#" and not in_str:
            return line[:i]
        i += 1
    return line


class Catalog:
    def __init__(self) -> None:
        self.entries: dict[tuple[str, str], dict] = {}   # (msgid, plural) -> {"refs": [...], "notes": [...]}

    def add(self, msgid: str, ref: str, plural: str = "", note: str = "") -> None:
        if msgid.strip() == "":
            return
        e = self.entries.setdefault((msgid, plural), {"refs": [], "notes": []})
        if ref not in e["refs"]:
            e["refs"].append(ref)
        if note and note not in e["notes"]:
            e["notes"].append(note)


def scan_scripts(cat: Catalog) -> None:
    for path in sorted(SCRIPTS.rglob("*.gd")):
        rel = path.relative_to(ROOT).as_posix()
        for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            code = code_part(line)
            if code.lstrip().startswith("#"):
                continue
            ref = rel
            for m in CALL_N.finditer(code):
                cat.add(unescape(m.group(1)), ref, plural=unescape(m.group(2)))
            for m in CALL.finditer(code):
                cat.add(unescape(m.group(1)), ref)
            if MARK.search(line[len(code):]):
                for m in LITERAL.finditer(code):
                    cat.add(unescape(m.group(1)), ref)


def const_block(lines: list[str], name: str) -> tuple[int, list[str]]:
    """The lines of `const NAME ...` up to the next top-level statement."""
    start = next(i for i, ln in enumerate(lines) if re.match(rf"const {name}\b", ln))
    end = start + 1
    while end < len(lines) and (lines[end][:1] in ("\t", " ", "}", "]") or lines[end].strip() == ""):
        if lines[end].strip() == "" and end + 1 < len(lines) and not lines[end + 1][:1] in ("\t", " ", "}", "]"):
            break
        end += 1
    return start, lines[start:end]


def scan_rules(cat: Catalog) -> None:
    lines = RULES_GD.read_text(encoding="utf-8").splitlines()
    rel = RULES_GD.relative_to(ROOT).as_posix()
    for name, keys in RULES_TEXT.items():
        start, block = const_block(lines, name)
        for k, line in enumerate(block):
            code = code_part(line)
            ref = rel
            if keys is None:
                for m in LITERAL.finditer(code):
                    if re.match(r"\s*:", code[m.end():]) or (k == 0 and code.find("=") > m.start()):
                        continue                                  # a dictionary key, or before the "="
                    cat.add(unescape(m.group(1)), ref, note=f"Rules.{name}")
            else:
                for m in re.finditer(r'"(' + "|".join(keys) + r')":\s*' + STR, code):
                    cat.add(unescape(m.group(2)), ref, note=f"Rules.{name}.{m.group(1)}")


def po_quote(s: str) -> str:
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t")
    return f'"{s}"'


def render(cat: Catalog) -> str:
    out = ['# Leaping Tiger: every player-facing line, English as the key (ADR 0018).',
           '# Made by tools/l10n/extract.py; do not edit by hand.',
           'msgid ""', 'msgstr ""', '"Content-Type: text/plain; charset=UTF-8\\n"', '']
    for (msgid, plural), e in sorted(cat.entries.items(), key=lambda kv: (kv[0][0], kv[0][1])):
        for n in e["notes"]:
            out.append(f"#. {n}")
        for r in e["refs"]:
            out.append(f"#: {r}")
        if "%" in msgid or "%" in plural:
            out.append("#, c-format")
        out.append(f"msgid {po_quote(msgid)}")
        if plural:
            out.append(f"msgid_plural {po_quote(plural)}")
            out.append('msgstr[0] ""')
            out.append('msgstr[1] ""')
        else:
            out.append('msgstr ""')
        out.append("")
    return "\n".join(out)


def build() -> str:
    cat = Catalog()
    scan_scripts(cat)
    scan_rules(cat)
    return render(cat)


def main(argv: list[str]) -> int:
    text = build()
    if "--check" in argv:
        if not POT.exists() or POT.read_text(encoding="utf-8") != text:
            print(f"{POT.relative_to(ROOT)} is out of date: run python3 tools/l10n/extract.py", file=sys.stderr)
            return 1
        print(f"{POT.relative_to(ROOT)} is up to date")
        return 0
    POT.parent.mkdir(parents=True, exist_ok=True)
    POT.write_text(text, encoding="utf-8")
    count = text.count("\nmsgid ") - 1
    print(f"wrote {POT.relative_to(ROOT)}: {count} lines")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
