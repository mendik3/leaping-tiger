#!/usr/bin/env python3
"""Summarise a Zoon playtest log for a balance pass.

The server writes one JSON line per finished round (scripts/server/playtest_log.gd).
Usage:
    python3 tools/balance_report.py LOG [LOG ...] [--min-rounds N]

"Share" is a fighter's wins divided by its fair share of wins: in a 3-player
round each fighter's fair share is 1/3. Share 1.00 is perfectly even; a fighter
well above or below it, over enough rounds, is a candidate for a trait or
archetype change in rules.gd.
"""
import argparse
import json
import sys
from collections import defaultdict

ARCHETYPE = {
    "panda": "heavy", "bear": "heavy", "rhino": "heavy", "elephant": "heavy",
    "tiger": "medium", "monkey": "medium", "crane": "medium", "kangaroo": "medium",
    "rabbit": "light", "mouse": "light", "frog": "light", "duck": "light",
}
FLAG_HIGH = 1.3
FLAG_LOW = 0.7


def load(paths):
    rounds = []
    for p in paths:
        with open(p, encoding="utf-8") as f:
            for n, line in enumerate(f, 1):
                line = line.strip()
                if not line:
                    continue
                try:
                    rounds.append(json.loads(line))
                except json.JSONDecodeError:
                    print(f"skipping bad line {p}:{n}", file=sys.stderr)
    return rounds


def tally(rounds, key_of):
    t = defaultdict(lambda: {"rounds": 0, "wins": 0, "fair": 0.0, "landed": 0, "taken": 0, "ringouts": 0})
    for r in rounds:
        if r.get("draw"):
            continue
        n = max(1, int(r.get("players", len(r["fighters"]))))
        for f in r["fighters"]:
            row = t[key_of(r, f)]
            row["rounds"] += 1
            row["wins"] += 1 if f.get("won") else 0
            row["fair"] += 1.0 / n
            row["landed"] += int(f.get("landed", 0))
            row["taken"] += int(f.get("taken", 0))
            row["ringouts"] += 1 if f.get("ringout_at") is not None else 0
    return t


def print_table(title, t, min_rounds):
    print(f"\n{title}")
    print(f"  {'':<10} {'rounds':>6} {'wins':>5} {'share':>6} {'hits/rd':>8} {'taken/rd':>9}")
    rows = sorted(t.items(), key=lambda kv: -(kv[1]["wins"] / kv[1]["fair"] if kv[1]["fair"] else 0))
    flagged = []
    for name, row in rows:
        share = row["wins"] / row["fair"] if row["fair"] else 0.0
        mark = ""
        if row["rounds"] >= min_rounds and (share >= FLAG_HIGH or share <= FLAG_LOW):
            mark = "  <-- strong" if share >= FLAG_HIGH else "  <-- weak"
            flagged.append((name, share))
        elif row["rounds"] < min_rounds:
            mark = "  (few rounds)"
        rds = row["rounds"]
        print(f"  {name:<10} {rds:>6} {row['wins']:>5} {share:>6.2f} {row['landed'] / rds:>8.1f} "
              f"{row['taken'] / rds:>9.1f}{mark}")
    return flagged


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("logs", nargs="+")
    ap.add_argument("--min-rounds", type=int, default=10, help="rounds before a fighter can be flagged")
    args = ap.parse_args()
    rounds = load(args.logs)
    if not rounds:
        print("no rounds in the log")
        return 1
    draws = sum(1 for r in rounds if r.get("draw"))
    print(f"{len(rounds)} rounds ({draws} draws) from {len(args.logs)} log file(s)")

    flagged = print_table("Fighters", tally(rounds, lambda r, f: f["animal"]), args.min_rounds)
    print_table("Archetypes", tally(rounds, lambda r, f: ARCHETYPE.get(f["animal"], "?")), args.min_rounds)

    print("\nArenas")
    print(f"  {'':<15} {'rounds':>6} {'avg len':>8} {'sudden death':>13} {'draws':>6}")
    by_arena = defaultdict(list)
    for r in rounds:
        by_arena[r["arena"]].append(r)
    for arena, rs in sorted(by_arena.items(), key=lambda kv: -len(kv[1])):
        n = len(rs)
        avg = sum(float(r["length"]) for r in rs) / n
        sd = sum(1 for r in rs if r.get("sudden_death")) / n
        dr = sum(1 for r in rs if r.get("draw")) / n
        print(f"  {arena:<15} {n:>6} {avg:>7.0f}s {sd:>12.0%} {dr:>6.0%}")

    if flagged:
        print("\nLook at these traits in rules.gd (ANIMALS):")
        for name, share in flagged:
            print(f"  {name}: share {share:.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
