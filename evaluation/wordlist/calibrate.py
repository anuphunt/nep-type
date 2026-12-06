"""Grid-search fallback::WEIGHTS (frequency, generated, min_count; min_count_over_generated
and ratio_over_generated were then chosen at 20 and 10 by the same comparison, with the
short-input and spelled-out-letter guards; see docs/ACCURACY_LOG.md) on reviewed dictionary entries (not on the test sets).

    (cd engine && cargo run --release --example calibration_pool -- 12) > build/wordlist/pools.jsonl
    python3 evaluation/wordlist/calibrate.py build/wordlist/pools.jsonl

For each reviewed Roman key, the ranking sees the generated entries and trusted-list
readings it would see if the reviewed entry did not exist, and is right when its first
choice equals the reviewed first spelling. "Old" is the order before the trusted list:
the first generated entry, else the plain reading.
"""
import itertools, json, math, sys

rows = [json.loads(l) for l in open(sys.argv[1], encoding="utf8")]


def score(c, f, g, m):
    cost = c["cost"] if c["cost"] is not None else g
    if c.get("gen") and not c.get("raw"):
        cost = min(cost, g)
    return cost - (f * math.log(c["count"]) if c["count"] >= m else 0)


def first(row, f, g, m):
    """The best trusted word if it outscores the old first choice, else the old first choice.
    Reviewed entries (dev set only; the reviewed-entry set hides them) always win."""
    if row.get("reviewed"):
        return row["reviewed"][0]
    o = old(row)
    trusted = [c for c in row["pool"] if c["count"] >= m]
    if not trusted:
        return o
    best = min(trusted, key=lambda c: score(c, f, g, m))
    current = next((c for c in row["pool"] if c["w"] == o), None)
    if current is None or score(best, f, g, m) < score(current, f, g, m):
        return best["w"]
    return o


def old(row):
    if "reviewed" in row:
        return row["old"]  # the current engine's first Nepali suggestion
    return row["generated"][0] if row["generated"] else next((c["w"] for c in row["pool"] if c.get("raw")), None)


if "reviewed" in rows[0]:
    subsets = {"all": rows, "no reviewed entry": [r for r in rows if not r["reviewed"]],
               "reviewed": [r for r in rows if r["reviewed"]]}
else:
    subsets = {"all": rows,
               "target trusted": [r for r in rows if r["targetCount"] >= 5],
               "target not trusted": [r for r in rows if r["targetCount"] < 5]}
print({k: len(v) for k, v in subsets.items()})
print("old:", {k: f"{sum(old(r) == r['target'] for r in v) / len(v):.1%}" for k, v in subsets.items()})
results = []
for f, g, m in itertools.product([0, 0.5, 1, 1.5, 2, 2.5, 3, 4, 6], [4, 6, 8, 10, 12, 16, 20], [3, 5, 10, 20, 50]):
    acc = {k: sum(first(r, f, g, m) == r["target"] for r in v) / len(v) for k, v in subsets.items()}
    results.append((acc["all"], f, g, m, acc))
results.sort(reverse=True)
for a, f, g, m, acc in results[:15]:
    print(f"frequency {f:4} generated {g:3} min_count {m:3}: " + ", ".join(f"{k} {v:.1%}" for k, v in acc.items()))
