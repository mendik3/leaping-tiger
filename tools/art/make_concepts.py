#!/usr/bin/env python3
"""Concept art for a new visual element, before anyone builds it (ADR 0018, Concepts first).

Given a brief ("a pangolin fighter with a folding-fan club"), an image model on
OpenRouter makes a few options (4 by default), each going in a different direction.
Each option is a turnaround sheet (front, side, back) in the game's chunky low-poly
look, made with in-game renders (tools/art/reference/) as style references. The
user picks one, or a mix, and only then is the element built, in code (or Blender,
or as an OpenRouter mesh when ADR 0018 allows it), with the chosen sheet as its
reference. Concept art never ships: it is never loaded by the game.

Everything goes in art/concepts/<slug>/ (Godot ignores art/):

    option_<n>.<ext>     each option, cached like tools/art/images/
    manifest.json        the brief, the kind, each option's direction, model, prompt,
                         seed, references' hashes, generation id, cost and date,
                         and the pick once the user has chosen
    contact_sheet.jpg    every option side by side, numbered (tools/art/concept_sheet.gd)

An option whose entry still matches (same model, prompt, seed and references) is not
fetched again, so a rerun costs nothing and needs no key.

    python3 tools/art/make_concepts.py "a pangolin fighter with a folding-fan club"
    python3 tools/art/make_concepts.py "a tea-kettle Prop for the Hot Spring" --kind prop -n 3
    python3 tools/art/make_concepts.py "..." --direction "a wandering scholar" --direction "a street acrobat"
    python3 tools/art/make_concepts.py --slug pangolin --reseed 3       # option 3 again, a new seed
    python3 tools/art/make_concepts.py --slug pangolin --pick 2 --note "2, with 4's fan"
    python3 tools/art/make_concepts.py --list                          # every concept set and its pick

Fetching needs the OpenRouter key, from OPENROUTER_API_KEY or .env at the repo root
(copy .env.example; see tools/openrouter_env.py). Standard library only.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.error
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import make_images as mi  # tools/art/make_images.py: the brief, the request, the references
from openrouter_env import api_key  # tools/openrouter_env.py (make_images put tools/ on the path)

ROOT = mi.ROOT
CONCEPTS = ROOT / "art" / "concepts"
MODEL = mi.MODEL
ASPECT = "16:9"
SIZE = "1K"
DEFAULT_N = 4

KINDS = {
    # kind: (what it is, the views, the default style references in tools/art/reference/)
    "fighter": (
        "a new animal Fighter (a playable kung fu animal) and its Club",
        "Show it as a turnaround model sheet: the same Fighter three times side by side at the same scale, "
        "front view, side view (profile, facing left) and back view, full body, standing in a relaxed "
        "neutral stance with its Club held at its side, on a plain light cream background, evenly lit, "
        "like a 3D character model sheet. Keep the head, arms, legs and Club clearly readable as separate "
        "chunky parts, and give it a strong silhouette that reads from a high top-down camera.",
        ["fighter_tiger.jpg", "fighter_panda.jpg", "fighter_rabbit.jpg"],
    ),
    "club": (
        "a new Club (the themed golf club a Fighter swings)",
        "Show it as a turnaround model sheet: the same Club three times side by side at the same scale, "
        "front, side and back, laid upright, on a plain light cream background, evenly lit.",
        ["fighter_tiger.jpg", "fighter_bear.jpg", "fighter_rabbit.jpg"],
    ),
    "prop": (
        "a new Prop (a thing on an Arena that Fighters knock about or break)",
        "Show it as a turnaround model sheet: the same Prop three times side by side at the same scale, "
        "front, side and back, on a plain light cream background, evenly lit.",
        ["arena_hot_spring.jpg", "arena_lantern_raft.jpg", "fighter_panda.jpg"],
    ),
    "arena": (
        "a new Arena (a small round floating platform that Fighters fight on, with one Hazard)",
        "Show it three times side by side: from above at a steep angle like the match camera, "
        "three-quarter view, and from the side showing the floating base, on a plain light cream background.",
        ["arena_dojo.jpg", "arena_bamboo_grove.jpg", "arena_hot_spring.jpg"],
    ),
    "hazard": (
        "the look of a new Hazard (an area of an Arena that changes how Fighters move or fight)",
        "Show it three times side by side: from above at a steep angle like the match camera, "
        "three-quarter view, and a close-up, on a plain light cream background.",
        ["arena_volcano_rim.jpg", "arena_frozen_pond.jpg", "arena_hot_spring.jpg"],
    ),
    "ui": (
        "a new piece of menu art or UI art",
        "Show the element large, alone on a plain light cream background, in three small variations of "
        "colour or state side by side.",
        ["fighter_tiger.jpg", "arena_dojo.jpg"],
    ),
}

# The directions the options take, in order, unless --direction gives them.
DIRECTIONS = {
    "fighter": [
        "a disciplined kung fu master: clean, heroic and confident, closest to the current roster",
        "comic and chunky: rounder, squatter, exaggerated proportions, a big silly personality",
        "elegant and theatrical: tall and poised, with Chinese opera or court-dancer flair in outfit and pose",
        "a scrappy street brawler: patched clothes, cocky underdog grin, rough-and-ready",
    ],
    "default": [
        "the obvious reading of the brief: clean, simple and readable",
        "playful: exaggerated, toy-like and funny",
        "ornate: rich Chinese decoration in lacquer red, gold and jade",
        "a surprising twist on the brief that still fits the game",
    ],
}
MORE = "a fresh direction unlike the obvious ones, still on-style"

STYLE = (
    "The attached images are from the game, rendered in-game: use them only as style references. Match "
    "their style exactly: chunky, toy-like low-poly 3D with flat soft shading, simple shapes, the same "
    "eyes, proportions and level of detail. Design something new: do not copy them, and do not make it "
    "realistic, furry or a flat 2D drawing."
)


def slugify(text: str) -> str:
    words = [w for w in re.findall(r"[a-z0-9]+", text.lower()) if w not in {"a", "an", "the", "with", "and", "of"}]
    return "_".join(words)[:40].rstrip("_") or "concept"


def prompt_for(kind: str, brief: str, direction: str) -> str:
    what, views, _refs = KINDS[kind]
    return (f"{mi.GAME}\n\nConcept art for {what}: {brief}.\n\nThis is one of several options, each going a "
            f"different way. This one's direction: {direction}.\n\n{STYLE}\n\n{views}\n\n{mi.NO_TEXT}")


def load(folder: Path) -> dict:
    path = folder / "manifest.json"
    return json.loads(path.read_text()) if path.exists() else {}


def save(folder: Path, data: dict) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "manifest.json").write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n")


def key_of(job: dict) -> str:
    blob = json.dumps({"model": MODEL, "prompt": job["prompt"], "seed": job["seed"], "aspect": job["aspect"],
                       "size": job["size"], "refs": mi.ref_hashes(job)}, sort_keys=True)
    return hashlib.sha256(blob.encode()).hexdigest()[:16]


def fetch(folder: Path, n: str, job: dict) -> dict:
    for attempt in range(1, mi.TRIES + 1):
        try:
            data, ext, meta = mi.request(job)
            break
        except (OSError, ValueError, KeyError) as e:
            detail = e.read().decode()[:300] if isinstance(e, urllib.error.HTTPError) else str(e)
            print(f"  option {n}: try {attempt} failed: {detail}")
    else:
        raise RuntimeError(f"option {n}: no image in {mi.TRIES} tries")
    file = f"option_{n}.{ext}"
    part = folder / f"{file}.part"
    part.write_bytes(data)
    os.replace(part, folder / file)
    print(f"  fetched option {n} ({len(data) // 1024} KB, ${meta['cost_usd']})")
    return {"file": file, "key": key_of(job), "direction": job["direction"], "model": MODEL, "seed": job["seed"],
            "aspect_ratio": job["aspect"], "image_size": job["size"],
            "references": {f"tools/art/reference/{r}": h for r, h in mi.ref_hashes(job).items()},
            "prompt": job["prompt"], "date": datetime.date.today().isoformat(), **meta}


def sheet(folder: Path) -> None:
    rel = folder.relative_to(ROOT).as_posix()
    cmd = ["godot", "--headless", "--path", str(ROOT), "--script", "res://tools/art/concept_sheet.gd", "--", rel]
    if shutil.which("godot") is None:
        print("godot is not on PATH: run", " ".join(cmd))
        return
    subprocess.run(cmd, check=True)


def list_sets() -> None:
    for m in sorted(CONCEPTS.glob("*/manifest.json")):
        d = json.loads(m.read_text())
        pick = d.get("pick") or {}
        chosen = f"picked {pick['options']}" + (f" ({pick['note']})" if pick.get("note") else "") if pick else "no pick yet"
        print(f"{m.parent.name}: {d.get('kind')}, {len(d.get('options', {}))} options, {chosen}: {d.get('brief')}")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("brief", nargs="?", help="what to design (omit with --slug to reuse the set's brief)")
    ap.add_argument("--slug", help="the folder under art/concepts/ (default: from the brief)")
    ap.add_argument("--kind", choices=sorted(KINDS), help="what it is (default fighter, or the set's)")
    ap.add_argument("-n", type=int, help=f"how many options (default {DEFAULT_N}, or the set's)")
    ap.add_argument("--direction", action="append", default=[], help="an option's direction, in order (repeat)")
    ap.add_argument("--ref", action="append", default=[], help="a style reference in tools/art/reference/ (repeat)")
    ap.add_argument("--reseed", action="append", default=[], metavar="N", help="make option N again with a new seed")
    ap.add_argument("--pick", metavar="N[,N]", help="record the user's choice (an option, or several for a mix)")
    ap.add_argument("--note", default="", help="with --pick: what to take from each")
    ap.add_argument("--no-sheet", action="store_true", help="skip the contact sheet (the Godot step)")
    ap.add_argument("--list", action="store_true", help="list the concept sets and their picks")
    args = ap.parse_args()
    if args.list:
        list_sets()
        return
    if not args.brief and not args.slug:
        ap.error("give a brief, or --slug of an existing set")
    folder = CONCEPTS / (args.slug or slugify(args.brief))
    data = load(folder)
    brief = args.brief or data.get("brief")
    if not brief:
        sys.exit(f"no concept set in {folder.relative_to(ROOT)}: give a brief")
    if args.pick:
        picked = [p.strip() for p in args.pick.split(",") if p.strip()]
        unknown = [p for p in picked if p not in data.get("options", {})]
        if unknown:
            sys.exit(f"no option {', '.join(unknown)} in {folder.relative_to(ROOT)}")
        data["pick"] = {"options": picked, "note": args.note, "date": datetime.date.today().isoformat()}
        save(folder, data)
        print(f"recorded the pick for {folder.name}: {', '.join(picked)}")
        return
    kind = args.kind or data.get("kind") or "fighter"
    old = data.get("options", {})
    n = args.n or (len(old) if old else DEFAULT_N)
    defaults = DIRECTIONS.get(kind, DIRECTIONS["default"])
    directions = []
    for i in range(n):
        if i < len(args.direction):
            directions.append(args.direction[i])
        elif not args.direction and str(i + 1) in old and data.get("brief") == brief and data.get("kind") == kind:
            directions.append(old[str(i + 1)]["direction"])   # keep the set's own directions on a rerun
        else:
            directions.append(defaults[i] if i < len(defaults) else MORE)
    refs = args.ref or data.get("refs") or KINDS[kind][2]
    jobs: dict[str, dict] = {}
    for i, direction in enumerate(directions):
        num = str(i + 1)
        seed = int(old.get(num, {}).get("seed", 1)) + (1 if num in args.reseed else 0)
        jobs[num] = {"prompt": prompt_for(kind, brief, direction), "refs": refs, "aspect": ASPECT, "size": SIZE,
                     "seed": seed, "direction": direction}
    todo = [num for num, job in jobs.items()
            if not (old.get(num, {}).get("key") == key_of(job) and (folder / old[num]["file"]).exists())]
    print(f"{folder.relative_to(ROOT)}: {len(jobs) - len(todo)} cached, {len(todo)} to fetch with {MODEL}")
    folder.mkdir(parents=True, exist_ok=True)
    options = {num: old[num] for num in jobs if num not in todo}
    if todo:
        api_key()                                     # find it (or stop) before the workers start
        with ThreadPoolExecutor(mi.WORKERS) as pool:
            for num, entry in zip(todo, pool.map(lambda k: fetch(folder, k, jobs[k]), todo)):
                old_file = old.get(num, {}).get("file")
                if old_file and old_file != entry["file"] and (folder / old_file).exists():
                    (folder / old_file).unlink()
                options[num] = entry
    for num in old:                                   # options beyond n go, with their files
        if num not in jobs and (folder / old[num]["file"]).exists():
            (folder / old[num]["file"]).unlink()
    pick = data.get("pick")
    if pick and any(p in todo or p not in jobs for p in pick["options"]):
        print(f"the pick ({', '.join(pick['options'])}) was made on images that changed: ask the user again")
        pick = None
    data = {"brief": brief, "kind": kind, "refs": refs, "options": dict(sorted(options.items(), key=lambda kv: int(kv[0]))),
            **({"pick": pick} if pick else {})}
    save(folder, data)
    spent = sum(float(options[k].get("cost_usd") or 0.0) for k in todo)
    total = sum(float(e.get("cost_usd") or 0.0) for e in options.values())
    print(f"this run cost ${spent:.4f}; the set cost ${total:.4f} in all")
    for num, e in data["options"].items():
        print(f"  {num}. {e['direction']}  ({folder.relative_to(ROOT)}/{e['file']})")
    if not args.no_sheet:
        sheet(folder)


if __name__ == "__main__":
    main()
