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
"""
import argparse
import json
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


def run(mode, reps, seed, jobs, twists, godot, stocks):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    procs, outs = [], []
    for s in range(jobs):
        out = tempfile.TemporaryFile(mode="w+")
        args = [godot, "--headless", "--path", root, "--script", "res://tools/balance_sim.gd", "--",
                mode, str(reps), str(seed), str(s), str(jobs), f"stocks={stocks}"] + (["twists"] if twists else [])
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
    ap.add_argument("--save", help="write the summary (win rates) as JSON here")
    ap.add_argument("--compare", help="a summary saved with --save to print deltas against")
    args = ap.parse_args()

    summary = {"duel": {}, "ffa": {}, "duel_arch": {}, "ffa_arch": {}}
    duels = run("duel", args.reps, args.seed, args.jobs, args.twists, args.godot, args.stocks) if args.reps > 0 else []
    if duels:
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
        ffa = run("ffa", args.ffa, args.seed, args.jobs, args.twists, args.godot, args.stocks)
        avg = sum(r["length"] for r in ffa) / len(ffa)
        print(f"\nFree-for-all: {len(ffa)} rounds of 4, {sum(1 for r in ffa if r['draw'])} draws, average {avg:.1f} s")
        print(f"  {sum(r['respawns'] for r in ffa)} respawns, {sum(r['prop_parries'] for r in ffa)} prop parries")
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
    if args.compare:
        with open(args.compare, encoding="utf-8") as f:
            old = json.load(f)
        print("\nAgainst", args.compare, "(1v1 win%, FFA share)")
        for a in ORDER:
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
