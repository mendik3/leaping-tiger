#!/usr/bin/env python3
"""Headless balance harness for Leaping Tiger: bots fight bots straight in RoundSim.

Usage (from the repo root, after `godot --headless --path . --import`):
    python3 tools/balance_sim.py [--reps 3] [--ffa 600] [--seed 1] [--jobs N]
                                 [--stocks N] [--golf N] [--twists] [--save out.json] [--compare old.json]

Plays every pair of animals 1v1 (mirrors left out) on every Arena from both
spawn sides, --reps rounds each (3 -> 48 rounds per pair, 528 per animal), then
--ffa four-fighter free-for-all rounds, in --jobs parallel Godot processes
running tools/balance_sim.gd (no networking, no windows), and prints:
per-animal and per-archetype win rates, the 1v1 win matrix, how fighters get
rung out (by a fresh hit, worn down, Smashed, or on their own), knockback
taken, and how each Signature lands. Seeded: the same seed and rules give the
same numbers. --save writes the summary; --compare prints win-rate deltas
against a summary saved before a rules change.
--golf adds both teams for each 1v1 pairing on the Gongball pitch.

Bot against bot (docs/bot-difficulty.md): --brains A,B names the bots (see
tools/balance_sim.gd: "today", the levels "easy", "normal" and "hard",
"frozen" = the bot before the levels, kept as the fixed yardstick, "+lag=MS"
for a slower copy, and "+KEY=N" to change one of a level's numbers). With two of them, the 1v1 rounds
become "versus" rounds instead: every animal against every animal, mirrors
included, each bot in each seat; the free-for-all seats them A,B,A,B. It then
prints A's win rate over B (with its 95% margin and the Elo gap it means) in
place of the per-animal tables. --brains today,today checks the seats are fair
(near 50%). Every run also prints how each bot plays: Parries tried and
landed, reaction times to a nearby opponent charging (the minimum and the
share under REACT_FLOOR_MS show a cheap, inhumanly quick bot), Dodges, whiffs
punished, falls it caused itself, spacing and time near the rim.
--by-animal splits that table by animal too (the personalities). --save and
--compare carry the versus result and the behaviour table.
"""
import argparse
import json
import math
import os
import subprocess
import sys
import tempfile
from collections import defaultdict

ARCH = {
    "panda": "heavy", "bear": "heavy", "rhino": "heavy", "elephant": "heavy",
    "tiger": "medium", "monkey": "medium", "crane": "medium", "kangaroo": "medium",
    "rabbit": "light", "mouse": "light", "frog": "light", "duck": "light",
    "unicorn": "medium",
}
ORDER = list(ARCH)
FRESH = 66.0  # a ring-out from a hit landing at or above this balance counts as "one fresh hit"
TICK_MS = 1000.0 / 30.0  # Rules.TICK_RATE
REACT_FLOOR_MS = 150.0   # docs/bot-difficulty.md: no level reacts faster than this
SPACING = ["<0.8", "0.8-1.2", "1.2-2", "2-4", ">4"]  # balance_sim.gd SPACING_EDGES, in reaches


def run(mode, reps, seed, jobs, twists, godot, stocks, brains="today"):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    procs, outs = [], []
    for s in range(jobs):
        out = tempfile.TemporaryFile(mode="w+")
        args = [godot, "--headless", "--path", root, "--script", "res://tools/balance_sim.gd", "--",
                mode, str(reps), str(seed), str(s), str(jobs), f"stocks={stocks}", f"brains={brains}"] + (["twists"] if twists else [])
        procs.append(subprocess.Popen(args, stdout=out, stderr=subprocess.PIPE, text=True))
        outs.append(out)
    rounds = []
    for p, out in zip(procs, outs):
        _, err = p.communicate()
        if "SCRIPT ERROR" in err or p.returncode != 0:
            print(err, file=sys.stderr)
            sys.exit("a shard failed")
        out.seek(0)
        rounds += [json.loads(l) for l in out if l.startswith("{")]
    return rounds


def per_animal(rounds):
    t = defaultdict(lambda: defaultdict(float))
    for r in rounds:
        n = len(r["fighters"])
        for f in r["fighters"]:
            row = t[f["animal"]]
            row["rounds"] += 1
            row["fair"] += 1.0 / n
            row["wins"] += 1.0 if f["won"] else (1.0 / n if r["draw"] else 0.0)
            if f["out_at"] >= 0:
                row["outs"] += 1
                row["out_time"] += f["out_at"]
                by = f["out_by"]
                if by == "self":
                    row["self_outs"] += 1
                elif f["smashed"]:
                    row["smashed"] += 1
                elif f["out_bal"] >= FRESH:
                    row["fresh_outs"] += 1
                if by == "sig":
                    row["outs_by_sig"] += 1
            row["kb_n"] += len(f["kb"])
            row["kb_sum"] += sum(f["kb"])
            row["hits_taken"] += f["hits_taken"]
            row["sig_uses"] += f["sig_uses"]
            row["sig_landed"] += f["sig_landed"]
            row["sig_hits"] += f["sig_hits"]
            row["sig_drain"] += f["sig_drain"]
            row["kos"] += f["kos"]
            row["sig_kos"] += f["sig_kos"]
            row["length"] += r["length"]
    return t


def matrix(rounds):
    m = defaultdict(lambda: [0.0, 0])  # (a, b) -> [a's wins, rounds]
    for r in rounds:
        a, b = r["fighters"]
        w = 0.5 if r["draw"] else (1.0 if a["won"] else 0.0)
        m[(a["animal"], b["animal"])][0] += w
        m[(a["animal"], b["animal"])][1] += 1
        m[(b["animal"], a["animal"])][0] += 1.0 - w
        m[(b["animal"], a["animal"])][1] += 1
    return m


def pct(x, n):
    return 100.0 * x / n if n else 0.0


def print_animals(title, t):
    print(f"\n{title}")
    print(f"  {'animal':<9}{'arch':<7}{'rds':>5}{'win%':>6}{'share':>6}{'out%':>6}{'surv s':>7}"
          f"{'fresh%':>7}{'smash%':>7}{'self%':>6}{'kb m':>6}{'hit/rd':>7}"
          f"{'sig/rd':>7}{'land%':>6}{'sdrn/rd':>8}{'sKO/rd':>7}{'KO/rd':>6}")
    for a in ORDER:
        r = t.get(a)
        if not r:
            continue
        n = r["rounds"]
        outs = r["outs"]
        print(f"  {a:<9}{ARCH[a]:<7}{int(n):>5}{pct(r['wins'], n):>6.1f}{r['wins'] / r['fair']:>6.2f}"
              f"{pct(outs, n):>6.1f}{(r['out_time'] / outs if outs else 0):>7.1f}"
              f"{pct(r['fresh_outs'], outs):>7.1f}{pct(r['smashed'], outs):>7.1f}{pct(r['self_outs'], outs):>6.1f}"
              f"{(r['kb_sum'] / r['kb_n'] if r['kb_n'] else 0):>6.2f}{r['hits_taken'] / n:>7.2f}"
              f"{r['sig_uses'] / n:>7.2f}{pct(r['sig_landed'], r['sig_uses']):>6.1f}"
              f"{r['sig_drain'] / n:>8.1f}{r['sig_kos'] / n:>7.3f}{r['kos'] / n:>6.2f}")


def arch_table(rounds, label):
    print(f"\n{label} by archetype")
    t = defaultdict(lambda: defaultdict(float))
    for r in rounds:
        n = len(r["fighters"])
        for f in r["fighters"]:
            row = t[ARCH[f["animal"]]]
            row["rounds"] += 1
            row["fair"] += 1.0 / n
            row["wins"] += 1.0 if f["won"] else (1.0 / n if r["draw"] else 0.0)
            if f["out_at"] >= 0 and f["out_by"] != "self" and not f["smashed"] and f["out_bal"] >= FRESH:
                row["fresh"] += 1
            if f["out_at"] >= 0:
                row["outs"] += 1
                row["self"] += 1 if f["out_by"] == "self" else 0
            row["kb_n"] += len(f["kb"])
            row["kb_sum"] += sum(f["kb"])
    print(f"  {'':<8}{'win%':>6}{'share':>6}{'fresh-hit outs%':>16}{'self outs%':>11}{'kb m':>6}")
    out = {}
    for a in ("heavy", "medium", "light"):
        r = t[a]
        out[a] = pct(r["wins"], r["rounds"])
        print(f"  {a:<8}{out[a]:>6.1f}{r['wins'] / r['fair']:>6.2f}{pct(r['fresh'], r['outs']):>16.1f}"
              f"{pct(r['self'], r['outs']):>11.1f}{r['kb_sum'] / max(1, r['kb_n']):>6.2f}")
    return out


def react_ms(ticks):
    """A threat seen after tick T can first be answered on tick T+1: that is 0 ms."""
    return (ticks - 1) * TICK_MS


def behaviour(rounds, key):
    """How each group (key(fighter) -> name) played, as a dict of figures."""
    t = defaultdict(lambda: defaultdict(float))
    reacts = defaultdict(list)
    for r in rounds:
        for f in r["fighters"]:
            g = key(f)
            row = t[g]
            row["n"] += 1
            for k in ("parry_tries", "parries", "dodges", "cuts", "threats", "answered", "openings",
                      "openings_taken", "falls", "live_ticks", "rim_ticks", "sig_uses", "sig_landed"):
                row[k] += f.get(k, 0)
            for k, v in f.get("self_falls", {}).items():
                row["self_" + k] += v
            for b, v in enumerate(f.get("spacing", [])):
                row[f"sp{b}"] += v
            reacts[g] += [react_ms(x) for x in f.get("react", [])]
    out = {}
    for g, row in t.items():
        mins = row["live_ticks"] * TICK_MS / 60000.0 or 1.0
        rs = sorted(reacts[g])
        sp = sum(row[f"sp{b}"] for b in range(len(SPACING))) or 1.0
        out[g] = {
            "fighter_rounds": int(row["n"]),
            "parries_per_min": row["parry_tries"] / mins,
            "parry_land_pct": pct(row["parries"], row["parry_tries"]),
            "threats_answered_pct": pct(row["answered"], row["threats"]),
            "react_median_ms": rs[len(rs) // 2] if rs else 0.0,
            "react_min_ms": rs[0] if rs else 0.0,
            "react_fast_pct": pct(sum(1 for x in rs if x < REACT_FLOOR_MS), len(rs)),
            "dodges_per_min": row["dodges"] / mins,
            "cuts_per_min": row["cuts"] / mins,
            "openings_taken_pct": pct(row["openings_taken"], row["openings"]),
            "sig_land_pct": pct(row["sig_landed"], row["sig_uses"]),
            "self_fall_pct": pct(sum(row["self_" + k] for k in ("dodge", "cut", "sig", "other")), row["falls"]),
            "self_fall_own_move_pct": pct(sum(row["self_" + k] for k in ("dodge", "cut", "sig")), row["falls"]),
            "rim_pct": pct(row["rim_ticks"], row["live_ticks"]),
            "spacing_pct": [pct(row[f"sp{b}"], sp) for b in range(len(SPACING))],
        }
    return out


def print_behaviour(title, table, order=None):
    print(f"\n{title}")
    print("  react: ms from an opponent starting to charge in reach to a Parry, Dodge or Flash Cut"
          f" (0 = the next tick; fast% = under {REACT_FLOOR_MS:.0f} ms)")
    print(f"  {'':<16}{'parry/m':>8}{'land%':>6}{'ans%':>6}{'react':>6}{'min':>5}{'fast%':>6}"
          f"{'dodge/m':>8}{'cut/m':>6}{'open%':>6}{'sig%':>6}{'self%':>6}{'own%':>5}{'rim%':>5}"
          f"   spacing in reaches {' / '.join(SPACING)}")
    for g in (order or sorted(table)):
        b = table.get(g)
        if not b:
            continue
        print(f"  {g[:16]:<16}{b['parries_per_min']:>8.2f}{b['parry_land_pct']:>6.1f}{b['threats_answered_pct']:>6.1f}"
              f"{b['react_median_ms']:>6.0f}{b['react_min_ms']:>5.0f}{b['react_fast_pct']:>6.1f}"
              f"{b['dodges_per_min']:>8.2f}{b['cuts_per_min']:>6.2f}{b['openings_taken_pct']:>6.1f}"
              f"{b['sig_land_pct']:>6.1f}{b['self_fall_pct']:>6.1f}{b['self_fall_own_move_pct']:>5.1f}{b['rim_pct']:>5.1f}"
              f"   {' / '.join(f'{x:.0f}' for x in b['spacing_pct'])}")


def versus_table(rounds, label, brains):
    """Bot A's (the first named) results against bot B, and the seat check."""
    if not rounds:
        return {}
    size = len(rounds[0]["fighters"])
    fair = 1.0 / size
    names = list(dict.fromkeys(brains.split(",")))
    a = names[0]
    seat1 = score = seats = 0.0
    by_arch = defaultdict(lambda: [0.0, 0.0])
    for r in rounds:
        fs = r["fighters"]
        seat1 += fair if r["draw"] else (1.0 if fs[0]["won"] else 0.0)
        for f in fs:
            if f["brain"] != a:
                continue
            w = fair if r["draw"] else (1.0 if f["won"] else 0.0)
            score += w
            seats += 1
            by_arch[ARCH[f["animal"]]][0] += w
            by_arch[ARCH[f["animal"]]][1] += 1
    out = {"seat1_pct": pct(seat1, len(rounds))}
    print(f"\n{label}: {len(rounds)} rounds, seat 1 won {out['seat1_pct']:.1f}% (fair: {100 * fair:.0f}%)")
    if len(names) < 2:
        print(f"  one bot only ({a}): the seat line above is the check")
        return out
    b = names[1]
    # A's win rate per seat it filled (a draw shared out): in a 1v1, against
    # 50%; in an FFA, as a multiple of a fair share.
    p = score / seats
    out.update({"a": a, "b": b})
    if size == 2:
        margin = 1.96 * math.sqrt(max(p * (1 - p), 1e-9) / seats)
        q = min(max(p, 1e-3), 1 - 1e-3)
        elo = 400 * math.log10(q / (1 - q))
        print(f"  {a} beat {b} {100 * p:.1f}% +- {100 * margin:.1f}  (Elo gap {elo:+.0f})")
        out.update({"a_win_pct": 100 * p, "margin_pct": 100 * margin, "elo": elo})
    else:
        print(f"  {a} took {p / fair:.2f}x a fair share of the wins (1.00 = level with {b})")
        out["a_share"] = p / fair
    print(f"  {a}'s results by its own fighter's archetype"
          + (" (win%): " if size == 2 else " (x fair share): ")
          + " / ".join(f"{x} {(100.0 if size == 2 else 1.0 / fair) * w / max(n, 1e-9):.1f}"
                       for x in ("heavy", "medium", "light") for w, n in [by_arch[x]]))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--reps", type=int, default=3, help="1v1 rounds per pair, per arena, per spawn side")
    ap.add_argument("--ffa", type=int, default=600, help="four-fighter free-for-all rounds (0: none)")
    ap.add_argument("--stocks", type=int, default=3, choices=range(1, 10), help="Stocks per fighter per round")
    ap.add_argument("--golf", type=int, default=0, help="Gongball rounds per pair, per team")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--twists", action="store_true", help="Twists on (off by default, for less noise)")
    ap.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    ap.add_argument("--brains", default="today", help="the bots, e.g. today,frozen (see above)")
    ap.add_argument("--by-animal", action="store_true", help="split the behaviour table by animal too")
    ap.add_argument("--save", help="write the summary (win rates) as JSON here")
    ap.add_argument("--compare", help="a summary saved with --save to print deltas against")
    args = ap.parse_args()

    summary = {"duel": {}, "ffa": {}, "duel_arch": {}, "ffa_arch": {}, "brains": args.brains, "seed": args.seed}
    versus = len(args.brains.split(",")) > 1
    if len(args.brains.split(",")) > 2:
        sys.exit("--brains takes one or two bots")
    duels = run("versus" if versus else "duel", args.reps, args.seed, args.jobs, args.twists, args.godot, args.stocks,
                args.brains) if args.reps > 0 else []
    everything = list(duels)
    if duels and versus:
        avg = sum(r["length"] for r in duels) / len(duels)
        print(f"1v1 bot against bot ({args.brains}): {len(duels)} rounds, "
              f"{sum(1 for r in duels if r['draw'])} draws, average round {avg:.1f} s")
        summary["versus"] = versus_table(duels, "1v1", args.brains)
    elif duels:
        draws = sum(1 for r in duels if r["draw"])
        avg = sum(r["length"] for r in duels) / len(duels)
        sd = sum(1 for r in duels if r["sudden_death"]) / len(duels)
        print(f"1v1: {len(duels)} rounds, {draws} draws, average round {avg:.1f} s, sudden death {sd:.0%}")
        print(f"  {sum(r['respawns'] for r in duels)} respawns, {sum(r['prop_parries'] for r in duels)} prop parries")
        t = per_animal(duels)
        print_animals("1v1 per animal (win% counts a draw as half)", t)
        summary["duel"] = {a: pct(t[a]["wins"], t[a]["rounds"]) for a in t}
        summary["duel_arch"] = arch_table(duels, "1v1")
        m = matrix(duels)
        print("\n1v1 win matrix: row's win% against column")
        print("  " + " " * 9 + "".join(f"{a[:5]:>6}" for a in ORDER))
        for a in ORDER:
            cells = "".join(f"{'':>6}" if a == b else f"{pct(*m[(a, b)]):>6.0f}" for b in ORDER)
            print(f"  {a:<9}{cells}")
        print("\n1v1 archetype vs archetype (row's win%)")
        for x in ("heavy", "medium", "light"):
            line = ""
            for y in ("heavy", "medium", "light"):
                w = n = 0.0
                for a in ORDER:
                    for b in ORDER:
                        if a != b and ARCH[a] == x and ARCH[b] == y:
                            w += m[(a, b)][0]
                            n += m[(a, b)][1]
                line += f"{pct(w, n):>8.1f}"
            print(f"  {x:<8}{line}")
        print("\n1v1 archetype win% per arena (heavy / medium / light)")
        by_arena = defaultdict(list)
        for r in duels:
            by_arena[r["arena"]].append(r)
        for arena, rs in sorted(by_arena.items()):
            t2 = defaultdict(lambda: [0.0, 0])
            for r in rs:
                for f in r["fighters"]:
                    t2[ARCH[f["animal"]]][0] += 1.0 if f["won"] else (0.5 if r["draw"] else 0.0)
                    t2[ARCH[f["animal"]]][1] += 1
            print(f"  {arena:<15}" + " / ".join(f"{pct(*t2[a]):.0f}" for a in ("heavy", "medium", "light")))
    if args.ffa > 0:
        ffa = run("ffa", args.ffa, args.seed, args.jobs, args.twists, args.godot, args.stocks, args.brains)
        everything += ffa
        avg = sum(r["length"] for r in ffa) / len(ffa)
        print(f"\nFree-for-all: {len(ffa)} rounds of 4, {sum(1 for r in ffa if r['draw'])} draws, average {avg:.1f} s")
        print(f"  {sum(r['respawns'] for r in ffa)} respawns, {sum(r['prop_parries'] for r in ffa)} prop parries")
        if versus:
            summary["versus_ffa"] = versus_table(ffa, "FFA", args.brains)
        else:
            t = per_animal(ffa)
            print_animals("FFA per animal (share 1.00 = a fair quarter of the wins)", t)
            summary["ffa"] = {a: t[a]["wins"] / t[a]["fair"] for a in t}
            summary["ffa_arch"] = arch_table(ffa, "FFA")
    if args.golf > 0:
        golf = run("golf", args.golf, args.seed, args.jobs, False, args.godot, args.stocks)
        goals = [r for r in golf if not r["draw"]]
        red_goals = sum(r["fighters"][0]["won"] for r in goals)
        avg = sum(r["length"] for r in golf) / len(golf)
        print(f"\nGongball: {len(golf)} rounds, {len(goals)} goals, average {avg:.1f} s, "
              f"{sum(r['ball_hits'] for r in golf)} ball hits")
        print(f"  Red scored {red_goals}, Jade scored {len(goals) - red_goals}")
        print("  Bot scoring share by fighter (timed-out rounds count as draws)")
        t = per_animal(golf)
        summary["golf"] = {a: pct(t[a]["wins"], t[a]["rounds"]) for a in ORDER}
        for animal, win in sorted(summary["golf"].items(), key=lambda row: -row[1]):
            print(f"  {animal:<9}{win:>6.1f}%")
    if everything:
        summary["behaviour"] = behaviour(everything, lambda f: f["brain"])
        print_behaviour("How each bot plays (1v1 and FFA together)", summary["behaviour"])
        if args.by_animal:
            for brain in sorted(summary["behaviour"]):
                table = behaviour([r for r in everything], lambda f, b=brain: f["animal"] if f["brain"] == b else "")
                table.pop("", None)
                print_behaviour(f"How {brain} plays each animal", table, ORDER)
                summary.setdefault("behaviour_by_animal", {})[brain] = table
    if args.compare:
        with open(args.compare, encoding="utf-8") as f:
            old = json.load(f)
        print("\nAgainst", args.compare, "(1v1 win%, FFA share)")
        for side in ("versus", "versus_ffa"):
            o, n = old.get(side, {}), summary.get(side, {})
            if "a_win_pct" in o and "a_win_pct" in n:
                print(f"  {side}: {o['a']} over {o['b']} {o['a_win_pct']:.1f}% -> {n['a']} over {n['b']} {n['a_win_pct']:.1f}%")
            elif "a_share" in o and "a_share" in n:
                print(f"  {side}: {o['a']} share {o['a_share']:.2f} -> {n['a_share']:.2f}")
        ob, nb = old.get("behaviour", {}), summary.get("behaviour", {})
        for brain in sorted(set(ob) & set(nb)):
            print(f"  how {brain} plays, then -> now:")
            for k, v in nb[brain].items():
                if k in ("fighter_rounds", "spacing_pct"):
                    continue
                print(f"    {k:<24}{ob[brain].get(k, 0):>8.2f} -> {v:>8.2f}")
        for a in ORDER:
            if not old.get("duel") or not summary.get("duel"):
                break
            o1, n1 = old["duel"].get(a, 0), summary["duel"].get(a, 0)
            o2, n2 = old["ffa"].get(a, 0), summary["ffa"].get(a, 0)
            print(f"  {a:<9}{o1:>6.1f} -> {n1:>5.1f}   {o2:>5.2f} -> {n2:>5.2f}")
        for a in ("heavy", "medium", "light"):
            print(f"  {a:<9}{old['duel_arch'].get(a, 0):>6.1f} -> {summary['duel_arch'].get(a, 0):>5.1f}   "
                  f"{old['ffa_arch'].get(a, 0):>5.1f} -> {summary['ffa_arch'].get(a, 0):>5.1f}")
    if args.save:
        with open(args.save, "w", encoding="utf-8") as f:
            json.dump(summary, f, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main())
