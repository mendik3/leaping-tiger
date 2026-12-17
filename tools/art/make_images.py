#!/usr/bin/env python3
"""Leaping Tiger's AI-made promotional and menu art, through OpenRouter.

Three kinds of image, each asked for once:

* A portrait of each Fighter, for the Room's fighter select (FighterCard).
* A splash of each Arena, for the Room's Arena pick (ArenaTile).
* Promo art for the itch.io page: the cover, a wide capsule and the key art.

Portraits and splashes are given the game's own render of that Fighter or Arena
as a reference image (tools/art/reference/, made by tools/art/reference_shots.gd),
so they keep its low-poly shapes and colours; the promo art gets a few Fighters'
renders. The model is always asked for no text: the logo and any words are put on
afterwards by tools/art/compose.gd, which also writes the small copies the game
loads (assets/art/portraits/, assets/art/arenas/) and the finished promo images
(tools/art/promo/).

Each image is kept in tools/art/images/<name>.<ext> with an entry in
tools/art/images/manifest.json: model, prompt, seed, aspect, size, the
references' hashes, the date and what it cost. The entry's "key" hashes all of
those, so a rerun with nothing changed fetches nothing and needs no key; change a
prompt, seed or reference and that image is fetched again. To regenerate an image
that came out off-model, bump its seed in SEEDS (so the manifest says which seed
was kept), or force it with --refetch.

    python3 tools/art/make_images.py                  # fetch what is missing, then compose
    python3 tools/art/make_images.py --list           # the image names
    python3 tools/art/make_images.py portrait_panda arena_dojo
    python3 tools/art/make_images.py --refetch portrait_frog
    python3 tools/art/make_images.py --no-compose     # skip the Godot step
    python3 tools/art/make_images.py --list-3d        # any OpenRouter model that outputs 3D meshes

Concept art for a new visual element (options to pick from before building it) is
made by its sibling, tools/art/make_concepts.py.

Fetching needs the OpenRouter key, from OPENROUTER_API_KEY or .env at the repo root
(copy .env.example; see tools/openrouter_env.py). Composing from the cache needs none.
Standard library only (no Pillow): resizing and the logo are done in Godot.
"""

from __future__ import annotations

import argparse
import base64
import datetime
import hashlib
import json
import os
import shutil
import subprocess
import sys
import threading
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from openrouter_env import api_key, find_key  # noqa: E402  (tools/openrouter_env.py)

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "tools" / "art"
REFS = ART / "reference"
IMAGES = ART / "images"
MANIFEST = IMAGES / "manifest.json"

MODEL = "google/gemini-nano-banana-3"
URL = "https://openrouter.ai/api/v1/chat/completions"
MODELS_URL = "https://openrouter.ai/api/v1/models?output_modalities=all"
# An output modality that names any of these is a 3D one (none exists on OpenRouter yet).
MESH_WORDS = ("3d", "mesh", "glb", "gltf", "obj", "fbx", "usd", "ply", "stl", "voxel")
TRIES = 3
WORKERS = 4

# --- The brief ----------------------------------------------------------------

GAME = (
    "The game is Leaping Tiger, a cartoon party brawler: kung fu animals knock each other off small "
    "floating arenas in a misty Chinese bamboo valley, sumo style, swinging themed golf clubs. Funny and "
    "family friendly, never gory. Its look: chunky, stylised low-poly 3D with soft shading, bright "
    "saturated colours and warm sunlight, with lacquer red, gold and cream ink-painting accents."
)
NO_TEXT = (
    "Absolutely no text: no letters, words, numbers, captions, logos, signatures, watermarks, seals or "
    "Chinese characters anywhere in the image. No border or frame."
)
MATCH_REF = (
    "The attached image is the character exactly as it looks in the game. Keep it on-model: the same "
    "species, body shape and proportions, the same colours, outfit, accessories and club, the same "
    "eyes and face, the same smooth stylised 3D look. Do not add clothes, weapons or details it does "
    "not have, and do not make it realistic or furry."
)

# Each Fighter: who they are and what they carry (the reference shows the rest),
# and their colour from the fighter select's spirit emblems (tools/icons/make_spirits.py).
FIGHTERS = {
    "panda": ("Master Bao, a round, cheerful kung fu master panda with a bamboo-stalk club", "#2fae5a", "jade green"),
    "bear": ("Captain Salmon, a burly fisherman bear who swings a big salmon as his club", "#9a4a26", "cinnabar brown"),
    "rhino": ("Iron Horn, a stern armoured rhino whose club is a stone pillar", "#11a59d", "slate teal"),
    "elephant": ("Lao Heffalump, a wise old elephant who swings a palm frond", "#3f51c8", "indigo"),
    "tiger": ("Tig-Hu, a cocky young tiger, the hero of the game, with a golf driver", "#e8401c", "vermilion"),
    "monkey": ("Xiao Wukong, a mischievous monkey with a staff, after the Monkey King", "#f5b800", "saffron"),
    "crane": ("Lady Lotus, a graceful red-crowned crane in a pink robe, with a fishing rod", "#d81e3c", "crimson"),
    "kangaroo": ("Roo-Roo, a bouncy boxing kangaroo with a cricket bat", "#ff8a1c", "tangerine"),
    "rabbit": ("Jade Rabbit, a rock-star rabbit who swings an electric guitar", "#ef6aa2", "peach blossom pink"),
    "mouse": ("Xiao Shu, a tiny, fast mouse who fights with a chopstick", "#8e44c4", "plum purple"),
    "frog": ("Lily-Za, a ping-pong champion frog with a table-tennis paddle", "#8cc63f", "lotus-leaf green"),
    "duck": ("Auntie Yaya, a bossy, caring auntie duck with an umbrella", "#1f9be6", "azure"),
    "unicorn": ("Princess Sparkle, a glamorous, vain unicorn princess with a rainbow mane; her horn is her club "
                "and she holds nothing", "#d660c8", "orchid"),
}

# Each Arena: what it is and its Hazard, in a few words (the reference shows its layout).
ARENAS = {
    "dojo": "the Dojo, a round wooden dojo floor floating among mountain peaks",
    "zen_garden": "the Zen Garden, a floating disc of raked sand with a sacred stone",
    "frozen_pond": "the Frozen Pond, a floating disc of slippery ice over a snowy valley",
    "bamboo_grove": "the Bamboo Grove, a floating mossy platform with clumps of standing bamboo stalks",
    "tea_house_roof": "the Tea House Roof, the sloped, tiled roof of a tea house high above the valley, with loose tiles",
    "hot_spring": "the Hot Spring, a stone platform with steaming vents, wooden buckets and steam at dusk",
    "volcano_rim": "the Volcano Rim, a dark rock platform on a volcano with glowing lava cracks and boulders",
    "lantern_raft": "the Lantern Raft, a round wooden raft at night on a dark lake, strung with glowing lanterns, crates on deck",
}

# The seed each image was kept with. Bump one to regenerate that image (and say why
# in the commit); the manifest records the seed that was used.
SEEDS: dict[str, int] = {
    "portrait_tiger": 2,      # seed 1 came out a flat 2D drawing, not the game's 3D look
    "portrait_rhino": 3,      # seeds 1 and 2 came out flat 2D drawings
    "portrait_kangaroo": 2,   # the same
    "promo_capsule": 2,       # seed 1 gave Lily-Za a turtle shell
}
DEFAULT_SEED = 1


def portrait_prompt(animal: str) -> str:
    who, colour, colour_name = FIGHTERS[animal]
    return (
        f"{GAME}\n\nMake a character portrait for the game's fighter select: {who}. {MATCH_REF}\n\n"
        "Framing: head and upper body, three-quarter view, centred, the head in the upper middle with room "
        "above the ears, looking at the viewer with a confident, characterful expression; the club may show "
        "at the side if it fits. Square image. The portrait is shown small and cropped to a circle, so keep "
        "the face large and clear and nothing important near the corners.\n\n"
        f"Background: a soft, painterly sumi-e ink wash in {colour_name} ({colour}), fading lighter around "
        "the character, with a few faint ink-brush clouds. Warm rim light separating the character from it. "
        f"\n\n{NO_TEXT}"
    )


def arena_prompt(arena: str) -> str:
    return (
        f"{GAME}\n\nMake a splash illustration of the Arena {ARENAS[arena]}, for the game's Arena pick. "
        "The attached image is this Arena as it looks in the game, seen from the match camera. Keep it "
        "recognisably the same: the same round shape, floor materials, colours, props and lighting mood, "
        "in the same stylised low-poly 3D look. Show it from a lower, more dramatic three-quarter angle, "
        "floating in the misty valley with its surroundings around it, inviting and atmospheric. No "
        "fighters or characters on it: the one or two small round capsule figures standing on the floor in "
        "the reference are placeholders, leave them out. Leave out any painted characters, seals or "
        "writing on the floor too, keeping only plain patterns. Wide 16:9 image, the arena in the middle, a little sky above it."
        f"\n\n{NO_TEXT}"
    )


PROMO_CAST = ["tiger", "panda", "rabbit", "duck", "crane", "frog"]
PROMO_REFS = [f"fighter_{a}.jpg" for a in PROMO_CAST]
CAST = (
    "The attached images are six of the game's fighters exactly as they look in the game: Tig-Hu the tiger "
    "(golf driver), Master Bao the panda (bamboo club), Jade Rabbit (electric guitar), Auntie Yaya the duck "
    "(umbrella), Lady Lotus the crane (fishing rod) and Lily-Za the frog (ping-pong paddle). Keep every one "
    "on-model: same shapes, proportions, colours, outfits and clubs, the same smooth stylised 3D look."
)

PROMO = {
    "promo_key_art": (
        "16:9", "2K",
        f"{GAME}\n\nMake the game's key art. {CAST} Render the whole scene as a polished 3D image in the "
        "game's own look, like a still from a CG animated film, not a flat 2D drawing.\n\nThe scene: Tig-Hu leaps through the air in the centre "
        "with his driver raised for a huge swing, while the others brawl around him on a round wooden arena "
        "floating above a misty bamboo valley at golden hour: Master Bao bracing, Jade Rabbit mid-strum, "
        "Auntie Yaya gliding under her open umbrella, Lady Lotus on one leg, Lily-Za tumbling off the edge "
        "with a comic yelp. Dynamic, funny and full of energy, a big vermilion sun behind the tiger, distant "
        "floating islands and pagodas. Leave the top quarter of the image calm sky (a logo goes there "
        f"later).\n\n{NO_TEXT}"),
    "promo_cover": (
        "5:4", "2K",
        f"{GAME}\n\nMake the cover image for the game's itch.io page (shown at 630 by 500 pixels). {CAST}\n\n"
        "The scene: Tig-Hu front and centre in a heroic leaping pose with his driver, a big vermilion sun "
        "behind him; Master Bao and Jade Rabbit to one side, Auntie Yaya and Lady Lotus to the other, "
        "Lily-Za flying off the arena's edge in the background. A round wooden arena floating above a "
        "misty bamboo valley. Bold, readable even small, bright colours. Keep the top fifth plain sky for a "
        f"logo added later.\n\n{NO_TEXT}"),
    "promo_capsule": (
        "16:9", "2K",
        f"{GAME}\n\nMake a wide store capsule image. {CAST}\n\nComposition: the right half shows Tig-Hu and "
        "Master Bao clashing clubs mid-air over a floating round arena, Jade Rabbit and Auntie Yaya behind "
        "them, a big vermilion sun. The left half is calm misty sky and bamboo-valley silhouettes in soft "
        f"warm tones, empty, where the game's logo goes later.\n\n{NO_TEXT}"),
}


# Painted backdrop layers round an Arena (tools/art/compose_backdrops.gd places
# them in assets/art/backdrops/<arena>/ for the Arena's view). Each is a wide
# panorama that wraps round the camera; every layer in front of the sky is
# painted on plain white paper, which compose_backdrops.gd keys out to
# transparency, so the ink thins into the mist as it would in an ink painting.
BACKDROP_STYLE = (
    "A painted backdrop layer for the game Leaping Tiger, a cartoon kung fu party brawler with a "
    "cinematic Chinese look. Style: Chinese ink-and-colour landscape painting (shanshui) crossed with the "
    "lighting of a big animated kung fu film: confident wet ink brushwork, layered silhouettes fading into "
    "mist, rich but soft colour, golden-hour light. Original artwork: do not copy any film's or artist's "
    "art. The attached image is the Arena as it looks in the game (a Chinese junk's round deck seen from "
    "above): match its warm wood, lacquer red and gold, and its stylised, simple shapes. Its grey sea and "
    "fog are what this backdrop replaces, so do not copy that grey. Very wide panorama: its left and right "
    "edges must continue into each other seamlessly, as it wraps all the way round the viewer. Nothing in "
    "it but what is asked for: no characters, animals, birds or people, no octopus, no deck."
)
PAPER = (
    "Paint it on plain, flat, pure white paper: everything that is not part of the subject must be pure "
    "white (#FFFFFF), with no sky colour, no sun, no clouds, no paper texture, no shadow and no vignette."
)
BACKDROPS = {
    "backdrop_junk_deck_sky": (
        "21:9", "2K", ["arena_junk_deck.jpg"],
        f"{BACKDROP_STYLE}\n\nThis layer: the sky only, at golden hour over a sea of the South China coast. "
        "A big soft pale-gold sun low in the left third, glowing through haze. The sky is graded from deep "
        "teal-blue at the very top, through jade and soft apricot, to warm gold and peach along the bottom "
        "edge (the horizon). Stylised Chinese auspicious clouds (xiangyun) with curling spiral ends and long, "
        "wavy horizontal ribbons of cloud with gold rims and rosy undersides, drifting across in a few "
        "layers, more of them toward the bottom. Soft, low contrast, painterly brush texture. No land, no "
        "sea, no mountains, no boats, no birds: only sky and cloud, filling the whole image."
        f"\n\n{NO_TEXT}"),
    "backdrop_junk_deck_peaks": (
        "21:9", "2K", ["arena_junk_deck.jpg"],
        f"{BACKDROP_STYLE}\n\nThis layer: a long band of distant limestone karst peaks, like the sea "
        "pillars of Ha Long Bay or the hills of Guilin, along the bottom of the image. Three overlapping "
        "ranges: the nearest in dark blue-green ink with a warm gold rim light on their left edges, the "
        "farther ones paler and bluer, the farthest a faint violet-grey. Tall, rounded, steep pillar shapes "
        "of varied heights, the tallest reaching about halfway up the image, a few tiny pine silhouettes on "
        "the tops and one tiny distant red pagoda on a peak. The feet of every range dissolve completely "
        "into mist (into the white paper) well before the bottom edge, and the top half of the image is "
        f"empty above the peaks. No water. {PAPER}\n\n{NO_TEXT}"),
    "backdrop_junk_deck_stacks": (
        "21:9", "2K", ["arena_junk_deck.jpg"],
        f"{BACKDROP_STYLE}\n\nThis layer: the nearer sea stacks round the junk, seen from a little "
        "above. Four separate clusters of steep, jagged limestone sea stacks spread across the width with "
        "empty white gaps between them, about two thirds of the image tall: dark teal-green ink rock with "
        "ochre and gold highlights on the lit left sides, ledges with gnarled windswept pines and hanging "
        "vines, one stack with a tiny red shrine and a string of glowing red paper lanterns, one with a thin "
        "white waterfall. In two of the gaps, small distant Chinese junks with red-ochre battened fan sails "
        "and a glowing red lantern at the stern. The bases of the stacks and the junks' hulls fade into "
        "white sea mist and curling white surf, with no visible water surface; the top third above the "
        f"stacks is empty. {PAPER}\n\n{NO_TEXT}"),
}


def jobs() -> dict[str, dict]:
    out: dict[str, dict] = {}
    for name, (aspect, size, refs, prompt) in BACKDROPS.items():
        out[name] = {"prompt": prompt, "refs": refs, "aspect": aspect, "size": size}
    for a in FIGHTERS:
        out[f"portrait_{a}"] = {"prompt": portrait_prompt(a), "refs": [f"fighter_{a}.jpg"], "aspect": "1:1",
                                "size": "1K"}
    for a in ARENAS:
        out[f"arena_{a}"] = {"prompt": arena_prompt(a), "refs": [f"arena_{a}.jpg"], "aspect": "16:9", "size": "1K"}
    for name, (aspect, size, prompt) in PROMO.items():
        out[name] = {"prompt": prompt, "refs": PROMO_REFS, "aspect": aspect, "size": size}
    for name, job in out.items():
        job["seed"] = SEEDS.get(name, DEFAULT_SEED)
    return out


# --- The cache ----------------------------------------------------------------

_lock = threading.Lock()


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()[:16]


def ref_hashes(job: dict) -> dict[str, str]:
    missing = [r for r in job["refs"] if not (REFS / r).exists()]
    if missing:
        sys.exit(f"missing reference render(s) {missing} in tools/art/reference/: make them with "
                 "tools/art/reference_shots.gd (see its header)")
    return {r: sha(REFS / r) for r in job["refs"]}


def key_of(job: dict) -> str:
    blob = json.dumps({"model": MODEL, "prompt": job["prompt"], "seed": job["seed"], "aspect": job["aspect"],
                       "size": job["size"], "refs": ref_hashes(job)}, sort_keys=True)
    return hashlib.sha256(blob.encode()).hexdigest()[:16]


def manifest() -> dict:
    if not hasattr(manifest, "data"):
        manifest.data = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    return manifest.data


def save_manifest() -> None:
    IMAGES.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps(dict(sorted(manifest().items())), indent=1, ensure_ascii=False) + "\n")


def cached(name: str, job: dict) -> bool:
    entry = manifest().get(name)
    return bool(entry) and entry.get("key") == key_of(job) and (IMAGES / entry["file"]).exists()


# --- Fetching -----------------------------------------------------------------

EXT = {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp"}


def request(job: dict) -> tuple[bytes, str, dict]:
    """One request: the image's bytes, its extension, and the response's metadata.
    The job's refs are file names in tools/art/reference/."""
    key = api_key()
    content: list[dict] = [{"type": "text", "text": job["prompt"]}]
    for r in job["refs"]:
        data = base64.b64encode((REFS / r).read_bytes()).decode()
        content.append({"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{data}"}})
    body = {"model": MODEL, "modalities": ["image", "text"], "seed": job["seed"],
            "image_config": {"aspect_ratio": job["aspect"], "image_size": job["size"]},
            "usage": {"include": True}, "messages": [{"role": "user", "content": content}]}
    req = urllib.request.Request(URL, data=json.dumps(body).encode(),
                                 headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json",
                                          "X-Title": "Leaping Tiger art"})
    with urllib.request.urlopen(req, timeout=300) as r:
        resp = json.load(r)
    msg = resp["choices"][0]["message"]
    images = msg.get("images") or []
    if not images:
        raise ValueError(f"no image in the reply: {(msg.get('content') or '')[:200]!r}")
    url = images[0]["image_url"]["url"]
    head, data = url.split(",", 1)
    mime = head.removeprefix("data:").split(";")[0]
    usage = resp.get("usage") or {}
    meta = {"generation_id": resp.get("id"), "provider": resp.get("provider"),
            "cost_usd": usage.get("cost"), "said": (msg.get("content") or "").strip()[:300]}
    return base64.b64decode(data), EXT.get(mime, "png"), meta


def fetch(name: str, job: dict) -> float:
    for attempt in range(1, TRIES + 1):
        try:
            data, ext, meta = request(job)
            break
        except (OSError, ValueError, KeyError) as e:
            detail = e.read().decode()[:300] if isinstance(e, urllib.error.HTTPError) else str(e)
            print(f"  {name}: try {attempt} failed: {detail}")
    else:
        raise RuntimeError(f"{name}: no image in {TRIES} tries")
    IMAGES.mkdir(parents=True, exist_ok=True)
    file = f"{name}.{ext}"
    part = IMAGES / f"{file}.part"
    part.write_bytes(data)
    with _lock:
        old = manifest().get(name)
        if old and old["file"] != file and (IMAGES / old["file"]).exists():
            (IMAGES / old["file"]).unlink()
        os.replace(part, IMAGES / file)
        manifest()[name] = {"file": file, "key": key_of(job), "model": MODEL, "seed": job["seed"],
                            "aspect_ratio": job["aspect"], "image_size": job["size"],
                            "references": {f"tools/art/reference/{r}": h for r, h in ref_hashes(job).items()},
                            "prompt": job["prompt"], "date": datetime.date.today().isoformat(), **meta}
        save_manifest()
    print(f"  fetched {name} ({len(data) // 1024} KB, ${meta['cost_usd']})")
    return float(meta["cost_usd"] or 0.0)


def lfs_pointers() -> list[str]:
    """Kept images that checked out as Git LFS pointer files (ADR 0020), not images."""
    def is_pointer(path: Path) -> bool:
        with open(path, "rb") as f:
            return f.read(23) == b"version https://git-lfs"
    return sorted(e["file"] for e in manifest().values() if (IMAGES / e["file"]).exists() and is_pointer(IMAGES / e["file"]))


def compose() -> None:
    if pointers := lfs_pointers():
        sys.exit(f"{len(pointers)} images in tools/art/images/ are Git LFS pointer files (ADR 0020), "
                 "not images: run `git lfs install && git lfs pull`")
    godot = shutil.which("godot")
    cmd = ["godot", "--headless", "--path", str(ROOT), "--script", "res://tools/art/compose.gd"]
    if godot is None:
        print("godot is not on PATH: run", " ".join(cmd))
        return
    subprocess.run(cmd, check=True)


def list_3d() -> None:
    """Print every OpenRouter model whose output includes a 3D mesh."""
    key = find_key()
    headers = {"Authorization": f"Bearer {key}"} if key else {}
    with urllib.request.urlopen(urllib.request.Request(MODELS_URL, headers=headers), timeout=60) as r:
        models = json.load(r)["data"]
    seen: set[str] = set()
    found = []
    for m in models:
        outs = [str(o) for o in (m.get("architecture") or {}).get("output_modalities") or []]
        seen.update(outs)
        mesh = [o for o in outs if any(w in o.lower() for w in MESH_WORDS)]
        if mesh:
            found.append((m["id"], m.get("name", ""), mesh))
    print(f"{len(models)} models on OpenRouter; output modalities: {', '.join(sorted(seen))}")
    if not found:
        print("no model outputs a 3D mesh: build the model in code")
        return
    print("models with 3D output (check each one's output licence before using it):")
    for mid, name, mesh in found:
        print(f"  {mid}  ({name}): {', '.join(mesh)}  https://openrouter.ai/{mid}")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("names", nargs="*", help="images to make (default: all)")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--refetch", nargs="+", default=[], metavar="NAME", help="fetch these anew")
    ap.add_argument("--no-compose", action="store_true")
    ap.add_argument("--list-3d", action="store_true", help="list OpenRouter models that output 3D meshes")
    args = ap.parse_args()
    if args.list_3d:
        list_3d()
        return
    all_jobs = jobs()
    if args.list:
        print("\n".join(all_jobs))
        return
    names = args.names or list(all_jobs)
    for n in names + args.refetch:
        if n not in all_jobs:
            sys.exit(f"unknown image {n!r} (see --list)")
    todo = [n for n in names if n in args.refetch or not cached(n, all_jobs[n])]
    todo += [n for n in args.refetch if n not in todo]
    print(f"{len(names) - len(todo)} cached, {len(todo)} to fetch with {MODEL}")
    if todo:
        api_key()                                     # find it (or stop) before the workers start
    with ThreadPoolExecutor(WORKERS) as pool:
        spent = sum(pool.map(lambda n: fetch(n, all_jobs[n]), todo))
    if todo:
        total = sum(float(e.get("cost_usd") or 0.0) for e in manifest().values())
        print(f"this run cost ${spent:.4f}; the kept images cost ${total:.4f} in all")
    if not args.no_compose:
        compose()


if __name__ == "__main__":
    main()
