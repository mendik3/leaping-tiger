#!/usr/bin/env python3
"""Translates Leaping Tiger's lines (locale/messages.pot) into Russian and
Hebrew through OpenRouter, and writes locale/<lang>.po (ADR 0018).

Two steps, each asked of the model once and cached in files that are committed:

1. The per-language glossary, locale/glossary/<lang>.csv: every term of
   GLOSSARY.md and every proper name players read (fighters, Signatures,
   Arenas, Bosses, Twists...), with its translation and a short note. The
   whole GLOSSARY.md goes with the request, so each term is translated for
   what it means in the game.
2. The lines, tools/l10n/cache/<lang>.json: each line asked once, in batches,
   with the glossary, the line's file and the code it is used in. A line
   already in the cache is not asked again; a line that left the game drops out.

Then each .po is written from the cache alone, so writing them needs no
network and no key:

    python3 tools/l10n/translate.py                 # translate what is missing, write the .po files
    python3 tools/l10n/translate.py --offline       # only write the .po files from the cache
    python3 tools/l10n/translate.py --redo "Play"   # ask for these lines again (every language)
    python3 tools/l10n/translate.py --redo-glossary # ask for the glossaries again

The key comes from OPENROUTER_API_KEY (the same as tools/audio/make_voice.py):
    export OPENROUTER_API_KEY=$(security find-generic-password -s openrouter-leaping-tiger-voice -w)

Every translation keeps the line's placeholders (%s, %d, {title}...) and
[tags]; one that does not is asked again, then the run stops and names it.
Standard library only.
"""
from __future__ import annotations

import csv
import datetime
import io
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LOCALE = ROOT / "locale"
POT = LOCALE / "messages.pot"
GLOSSARY_MD = ROOT / "GLOSSARY.md"
GLOSSARY_DIR = LOCALE / "glossary"
CACHE_DIR = Path(__file__).resolve().parent / "cache"

MODEL = "anthropic/claude-sonnet-5.5"
URL = "https://openrouter.ai/api/v1/chat/completions"
BATCH = 70
TRIES = 3
WORKERS = 3

LANGS = {
    "ru": {
        "name": "Russian",
        "plural_forms": "nplurals=3; plural=(n%10==1 && n%100!=11 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);",
        "plurals": 3,
        "style": ("Address the player informally (ты). Natural, punchy game Russian, not a word-for-word calque. "
                  "Use «ёлочки» for quotes. Fighter names are transliterated (Master Bao -> Мастер Бао) unless "
                  "the glossary says otherwise."),
    },
    "he": {
        "name": "Hebrew",
        "plural_forms": "nplurals=2; plural=(n != 1);",
        "plurals": 2,
        "style": ("Modern Israeli Hebrew without niqqud. Address the player in the masculine singular imperative "
                  "where a gendered form is unavoidable (as Hebrew games usually do), or with a neutral form "
                  "(infinitive or plural) where it reads just as well. Keep Latin-script technical tokens "
                  "(file names, commands, version numbers, key names) in Latin; the game lays the text out right "
                  "to left. Fighter names are transliterated (Master Bao -> מאסטר באו) unless the glossary says "
                  "otherwise."),
    },
}

GAME_BRIEF = (
    "Leaping Tiger is a cartoon 3D party brawler for friends: kung fu animal Fighters (a panda, a tiger, a frog, "
    "a duck, a unicorn...) knock each other off small floating Arenas in a misty Chinese bamboo valley with "
    "charged, golf-style Swings. The rules come from sumo. Funny, warm and family friendly, never gory. The Giant "
    "AI, LAO-9000, is a boss: a wall of screens that taunts the players in a calm, sarcastic, passive-aggressive "
    "voice (a male GLaDOS)."
)

RULES = """Rules for every line:
- Keep every placeholder exactly as written and the same number of times: %s, %d, %.1f, %02d, %%, {title}, {pool}, {0} and the like. You may move them where the grammar needs them.
- Keep [tags] in square brackets, "\\n" line breaks, and leading or trailing spaces and punctuation such as "  ·  ".
- "Hajime!" (はじめ) is the Japanese referee call: keep it as "Hajime!" in Latin letters. Keep "LAO-9000", "GG", file names (rage.dll, patience.exe), terminal commands (anything starting with ">"), error codes and key or button names (Esc, Shift, Tab, LB, RT, A, B, X, Y...) as they are.
- Use the glossary's translation for every game term and name, in the grammatical form the sentence needs.
- A line in ALL CAPS stays in capitals. Keep lines about as short as the English: they sit on buttons, HUD labels and banners.
- Lines that are only a name or a single word are still translated (or transliterated), never left in English, unless a rule above says to keep them.
"""


# --- OpenRouter ---------------------------------------------------------------------

COST = {"usd": 0.0}
RAW_LOG = Path("/tmp/leaping-tiger-l10n-responses.jsonl")


MIN_CREDIT = 0.10       # dollars: a request is not sent when the key has less left than this


def credit_left(key: str) -> float | None:
    """What the key may still spend (None: no limit, or the check failed)."""
    req = urllib.request.Request("https://openrouter.ai/api/v1/key", headers={"Authorization": f"Bearer {key}"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            left = json.loads(r.read())["data"].get("limit_remaining")
    except (OSError, ValueError, KeyError):
        return None
    return None if left is None else float(left)


def ask(system: str, user: str, max_tokens: int = 16000) -> str:
    key = os.environ.get("OPENROUTER_API_KEY")
    if not key:
        raise RuntimeError("set OPENROUTER_API_KEY to translate (or use --offline)")
    left = credit_left(key)
    if left is not None and left < MIN_CREDIT:
        raise RuntimeError(f"the OpenRouter key has ${left:.2f} left (under ${MIN_CREDIT:.2f}); stopping. "
                           "What was translated so far is cached; run again once it has credit")
    body = {"model": MODEL, "max_tokens": max_tokens, "temperature": 0.2, "usage": {"include": True}, "reasoning": {"effort": "low"},
            "response_format": {"type": "json_object"},
            "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}]}
    last = ""
    for attempt in range(TRIES):
        req = urllib.request.Request(URL, data=json.dumps(body).encode(),
                                     headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=600) as r:
                data = json.loads(r.read())
        except (OSError, ValueError) as e:
            last = str(e)
            print(f"  request failed ({e}); trying again", flush=True)
            time.sleep(3 * (attempt + 1))
            continue
        use = data.get("usage") or {}
        COST["usd"] += float(use.get("cost") or 0.0)
        print(f"  {use.get('prompt_tokens')} tokens in, {use.get('completion_tokens')} out "
              f"({(use.get('completion_tokens_details') or {}).get('reasoning_tokens', 0)} reasoning), "
              f"${float(use.get('cost') or 0):.4f}", flush=True)
        try:
            content = data["choices"][0]["message"]["content"]
            RAW_LOG.parent.mkdir(parents=True, exist_ok=True)
            with RAW_LOG.open("a", encoding="utf-8") as f:   # not committed: a lost parse costs nothing
                f.write(json.dumps({"user": user[:200], "content": content}, ensure_ascii=False) + "\n")
            return content
        except (KeyError, IndexError):
            last = json.dumps(data)[:300]
    raise RuntimeError(f"{MODEL} failed {TRIES} times: {last}")


def parse_json(text: str) -> dict:
    text = text.strip()
    if text.startswith("```"):
        text = re.sub(r"^```\w*\n|\n```$", "", text)
    start, end = text.find("{"), text.rfind("}")
    return json.loads(text[start:end + 1])


# --- The template ----------------------------------------------------------------------

def po_unquote(s: str) -> str:
    s = s.strip()[1:-1]
    out, i = [], 0
    while i < len(s):
        if s[i] == "\\" and i + 1 < len(s):
            out.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\"}.get(s[i + 1], s[i + 1]))
            i += 2
        else:
            out.append(s[i])
            i += 1
    return "".join(out)


def po_quote(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t") + '"'


def read_pot() -> list[dict]:
    """Each entry: msgid, plural ("" for none), refs, notes."""
    entries, cur = [], None
    for line in POT.read_text(encoding="utf-8").splitlines():
        if line.startswith("#. "):
            cur = cur or {"refs": [], "notes": [], "plural": ""}
            cur["notes"].append(line[3:])
        elif line.startswith("#: "):
            cur = cur or {"refs": [], "notes": [], "plural": ""}
            cur["refs"].append(line[3:])
        elif line.startswith("msgid "):
            cur = cur or {"refs": [], "notes": [], "plural": ""}
            cur["msgid"] = po_unquote(line[6:])
        elif line.startswith("msgid_plural "):
            cur["plural"] = po_unquote(line[13:])
        elif line.strip() == "" and cur is not None:
            if cur.get("msgid"):
                entries.append(cur)
            cur = None
    if cur is not None and cur.get("msgid"):
        entries.append(cur)
    return entries


def entry_key(e: dict) -> str:
    return e["msgid"] if not e["plural"] else e["msgid"] + "\u0004" + e["plural"]


def usage(e: dict) -> str:
    """Where a line is used: its notes, and the code around it in its files."""
    bits = list(e["notes"])
    needle = json.dumps(e["msgid"], ensure_ascii=False)[1:-1]
    for ref in e["refs"][:2]:
        if ref.endswith("rules.gd"):
            continue
        try:
            for ln in (ROOT / ref).read_text(encoding="utf-8").splitlines():
                if needle in ln:
                    bits.append(f"{ref}: {ln.strip()[:220]}")
                    break
        except OSError:
            pass
    return " | ".join(bits)


PLACEHOLDER = re.compile(r"%(?:\d+\$)?[-+ 0#]*\d*(?:\.\d+)?[sdifxXc%]|\{[a-z_0-9]*\}|\[[^\]\s]{1,24}\]")


def placeholders(s: str) -> list[str]:
    return sorted(PLACEHOLDER.findall(s))


def check(e: dict, forms: list[str]) -> str:
    """"" when the translation keeps the line's placeholders, else what is wrong."""
    for i, f in enumerate(forms):
        src = e["msgid"] if (i == 0 or not e["plural"]) else e["plural"]
        want = placeholders(src)
        if e["plural"]:
            want = [p for p in want if p != "%d"]
            got = [p for p in placeholders(f) if p != "%d"]
        else:
            got = placeholders(f)
        if got != want:
            return f"placeholders {got} != {want}"
        if f.strip() == "" and src.strip() != "":
            return "empty"
    return ""


# --- The glossary ----------------------------------------------------------------------

def glossary_terms(entries: list[dict]) -> list[str]:
    terms = re.findall(r"^\*\*(.+?)\*\*:", GLOSSARY_MD.read_text(encoding="utf-8"), re.M)
    names = [e["msgid"] for e in entries
             if any(n.split(".")[-1] in ("title", "name", "short", "arena_title") or n in ("Rules.TEAM_NAMES",)
                    for n in e["notes"])]
    return list(dict.fromkeys(terms + names))


def glossary_path(lang: str) -> Path:
    return GLOSSARY_DIR / f"{lang}.csv"


def read_glossary(lang: str) -> list[dict]:
    p = glossary_path(lang)
    if not p.exists():
        return []
    return list(csv.DictReader(io.StringIO(p.read_text(encoding="utf-8"))))


def make_glossary(lang: str, entries: list[dict]) -> None:
    info = LANGS[lang]
    terms = glossary_terms(entries)
    system = (f"You are the lead {info['name']} localiser of a video game. {GAME_BRIEF}\n\n"
              f"{info['style']}\n\nThe game's own glossary (English) follows; it defines every term.\n\n"
              f"{GLOSSARY_MD.read_text(encoding='utf-8')}")
    user = (f"Make the {info['name']} glossary the whole translation will follow. For each English term below, "
            f"give the {info['name']} term players will read (the base form: nominative singular, or how it is "
            f"written on a button), and a short note in English: why this choice, grammatical gender, and how it "
            f"must or must not be used. Game mechanics get one consistent, natural gaming term each; proper "
            f"names (fighters, Signatures, Arenas, Bosses) get a translation or transliteration that keeps their "
            f"pun or flavour where possible. Answer with JSON only: "
            f'{{"terms": [{{"term": "...", "translation": "...", "note": "..."}}]}} with every term, in order.\n\n'
            + "\n".join(terms))
    raw = ask(system, user, 24000)
    data = parse_json(raw)
    norm = lambda t: re.sub(r"\W+", " ", t).strip().casefold()
    rows = {norm(r["term"]): r for r in data.get("terms", []) if isinstance(r, dict) and r.get("term")}
    missing = [t for t in terms if norm(t) not in rows]
    if missing:                                   # ask for just those
        print(f"  {len(missing)} term(s) missing, asking for them: {missing}", flush=True)
        more = parse_json(ask(system, user.split("\n\n")[0] + "\n\n" + "\n".join(missing), 4000))
        rows.update({norm(r["term"]): r for r in more.get("terms", []) if isinstance(r, dict) and r.get("term")})
    missing = [t for t in terms if norm(t) not in rows]
    if missing:
        raise RuntimeError(f"{lang} glossary is missing {len(missing)} terms: {missing[:8]}")
    rows = {t: rows[norm(t)] for t in terms}
    GLOSSARY_DIR.mkdir(parents=True, exist_ok=True)
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["term", "translation", "note"])
    for t in terms:
        w.writerow([t, rows[t]["translation"].strip(), rows[t].get("note", "").strip()])
    glossary_path(lang).write_text(buf.getvalue(), encoding="utf-8")
    print(f"wrote {glossary_path(lang).relative_to(ROOT)}: {len(terms)} terms", flush=True)


# --- The lines -------------------------------------------------------------------------

def cache_path(lang: str) -> Path:
    return CACHE_DIR / f"{lang}.json"


def read_cache(lang: str) -> dict:
    p = cache_path(lang)
    return json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}


def write_cache(lang: str, cache: dict) -> None:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    cache_path(lang).write_text(json.dumps(dict(sorted(cache.items())), indent=1, ensure_ascii=False) + "\n",
                                encoding="utf-8")


def translate_batch(lang: str, batch: list[dict], glossary: str) -> dict[str, list[str]]:
    info = LANGS[lang]
    system = (f"You are the lead {info['name']} localiser of a video game. {GAME_BRIEF}\n\n{info['style']}\n\n"
              f"{RULES}\nThe {info['name']} glossary to follow (term, translation, note):\n{glossary}")
    items = []
    for i, e in enumerate(batch):
        item = {"id": str(i), "en": e["msgid"], "used": usage(e)}
        if e["plural"]:
            item["en_plural"] = e["plural"]
            item["forms"] = info["plurals"]
        items.append(item)
    user = (f"Translate each line into {info['name']}. \"used\" says where it shows (a file and the code around "
            f"it); use it for tone and length, never translate it. A line with \"forms\" is a plural: give that "
            f"many {info['name']} forms in gettext order ({info['plural_forms']}), each with the %d count. "
            f'Answer with JSON only: {{"<id>": "translation"}}, or {{"<id>": ["form 0", ...]}} for plurals, '
            f"for every id.\n\n" + json.dumps(items, ensure_ascii=False, indent=0))
    data = parse_json(ask(system, user))
    out = {}
    for i, e in enumerate(batch):
        v = data.get(str(i))
        if v is None:
            continue
        forms = [str(x) for x in v] if isinstance(v, list) else [str(v)]
        if e["plural"] and len(forms) != info["plurals"]:
            continue
        if not e["plural"]:
            forms = forms[:1]
        if check(e, forms) == "":
            out[entry_key(e)] = forms
    return out


def translate_lang(lang: str, entries: list[dict], redo: set[str]) -> None:
    cache = read_cache(lang)
    gl = glossary_path(lang).read_text(encoding="utf-8")
    todo = [e for e in entries if entry_key(e) not in cache or e["msgid"] in redo]
    for attempt in range(TRIES):
        if not todo:
            break
        print(f"{lang}: translating {len(todo)} line(s) with {MODEL}" + (f" (try {attempt + 1})" if attempt else ""),
              flush=True)
        batches = [todo[i:i + BATCH] for i in range(0, len(todo), BATCH)]
        results, failed = [], None
        with ThreadPoolExecutor(WORKERS) as pool:
            for fut in [pool.submit(translate_batch, lang, b, gl) for b in batches]:
                try:
                    results.append(fut.result())
                except RuntimeError as e:          # out of credit, or the model failed: keep the rest
                    failed = e
        today = datetime.date.today().isoformat()
        for res in results:
            for k, forms in res.items():
                cache[k] = {"text": forms if len(forms) > 1 or "\u0004" in k else forms[0], "model": MODEL,
                            "date": today}
        write_cache(lang, cache)
        if failed is not None:
            raise failed
        todo = [e for e in todo if entry_key(e) not in cache or (e["msgid"] in redo and
                                                                 cache[entry_key(e)].get("date") != today)]
    if todo:
        bad = "; ".join(e["msgid"][:60] for e in todo[:5])
        raise RuntimeError(f"{lang}: {len(todo)} line(s) not translated after {TRIES} tries: {bad}")


def write_po(lang: str, entries: list[dict]) -> int:
    info = LANGS[lang]
    cache = read_cache(lang)
    out = [f"# Leaping Tiger, {info['name']} (ADR 0018). Made by tools/l10n/translate.py from",
           f"# tools/l10n/cache/{lang}.json; do not edit by hand (fix the cache, or --redo the line).",
           'msgid ""', 'msgstr ""', '"Content-Type: text/plain; charset=UTF-8\\n"', f'"Language: {lang}\\n"',
           f'"Plural-Forms: {info["plural_forms"]}\\n"', ""]
    missing = 0
    for e in entries:
        hit = cache.get(entry_key(e))
        if hit is None:
            missing += 1
            continue
        out.append(f"msgid {po_quote(e['msgid'])}")
        if e["plural"]:
            out.append(f"msgid_plural {po_quote(e['plural'])}")
            for i, f in enumerate(hit["text"]):
                out.append(f"msgstr[{i}] {po_quote(f)}")
        else:
            out.append(f"msgstr {po_quote(hit['text'])}")
        out.append("")
    (LOCALE / f"{lang}.po").write_text("\n".join(out), encoding="utf-8")
    keys = {entry_key(e) for e in entries}
    stale = [k for k in cache if k not in keys]
    if stale:
        for k in stale:
            del cache[k]
        write_cache(lang, cache)
    print(f"wrote locale/{lang}.po: {len(entries) - missing} lines" + (f", {missing} MISSING" if missing else "")
          + (f" ({len(stale)} old line(s) dropped from the cache)" if stale else ""), flush=True)
    return missing


def main(argv: list[str]) -> int:
    offline = "--offline" in argv
    redo_glossary = "--redo-glossary" in argv
    redo: set[str] = set()
    if "--redo" in argv:
        redo = set(argv[argv.index("--redo") + 1:])
    langs = [a for a in argv if a in LANGS] or list(LANGS)
    entries = read_pot()
    try:
        if not offline:
            for lang in langs:
                if redo_glossary or not glossary_path(lang).exists():
                    make_glossary(lang, entries)
            for lang in langs:
                translate_lang(lang, entries, redo)
    except RuntimeError as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    finally:
        if COST["usd"]:
            print(f"OpenRouter cost this run: ${COST['usd']:.4f}")
    missing = sum(write_po(lang, entries) for lang in langs)
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
