#!/usr/bin/env python3
"""Economy report for ROT RUSH. Reads the real Config.luau and Characters.luau.

    python3 tests/economy_sim.py [--runs 300] [--hours 6] [--seed 1] [--strict]

Changes nothing: it prints numbers and flags. --strict exits 1 if anything is flagged.
Model: a player who stands at the belt, collects every tick, buys whatever pays back before the next
rebirth, swaps out the worst character when full and rebirths once able. Assumes mutations do not change
the price. Walking time, theft and offline income are ignored, so real play is slower.
"""
import argparse
import ast
import random
import re
import statistics
from pathlib import Path

SHARED = Path(__file__).resolve().parent.parent / "src/shared"
NUM = r"[-+*/(). \d]+?"


def number(text):
    """Evaluate a literal such as `4 * 3600`."""
    ops = {ast.Add: lambda a, b: a + b, ast.Sub: lambda a, b: a - b,
           ast.Mult: lambda a, b: a * b, ast.Div: lambda a, b: a / b}

    def ev(node):
        if isinstance(node, ast.Constant):
            return node.value
        if isinstance(node, ast.BinOp):
            return ops[type(node.op)](ev(node.left), ev(node.right))
        if isinstance(node, ast.UnaryOp) and isinstance(node.op, ast.USub):
            return -ev(node.operand)
        raise ValueError(text)
    return ev(ast.parse(text.strip(), mode="eval").body)


def fields(body):
    out = {k: v for k, v in re.findall(r'(\w+)\s*=\s*"([^"]*)"', body)}
    out.update({k: number(v) for k, v in re.findall(rf"(\w+)\s*=\s*({NUM})\s*(?:,|$)", re.sub(r'"[^"]*"', '""', body))})
    return out


def load():
    text = re.sub(r"--[^\n]*", "", (SHARED / "Config.luau").read_text("utf-8"))
    cfg = {k: number(v) for k, v in re.findall(rf"^Config\.(\w+)\s*=\s*({NUM})\s*$", text, re.M)}

    def block(name):
        return re.search(rf"^Config\.{name}\s*=\s*\{{(.*?)^\}}", text, re.M | re.S).group(1)
    for name in ("Rarities", "Mutations"):
        cfg[name] = {k: fields(b) for k, b in re.findall(r"^\s*(\w+)\s*=\s*\{(.*)\}\s*,?\s*$", block(name), re.M)}
    cfg["Events"] = [fields(b) for b in re.findall(r"^\s*\{(.*)\}\s*,?\s*$", block("Events"), re.M)]
    chars = [fields(b) for b in re.findall(r"^\s*\{\s*(id\s*=.*)\}\s*,\s*$", (SHARED / "Characters.luau").read_text("utf-8"), re.M)]
    assert chars and all({"id", "rarity", "price", "income"} <= c.keys() for c in chars), "could not parse Characters.luau"
    assert cfg["Rarities"] and cfg["Mutations"] and cfg["Events"], "could not parse Config.luau"
    return cfg, chars


def mutation_mean(cfg):
    muts = cfg["Mutations"].values()
    return 1 + sum(m["chance"] * (m["multiplier"] - 1) for m in muts)


class Belt:
    def __init__(self, cfg, chars, rng):
        self.rng, self.cfg = rng, cfg
        self.names = list(cfg["Rarities"])
        self.pools = {r: [c for c in chars if c["rarity"] == r] for r in self.names}

    def spawn(self, event):
        luck, mut_boost = (event["luck"], event["mutation"]) if event else (1, 1)
        weights = [self.cfg["Rarities"][r]["weight"] * (1 if r == "Common" else luck) for r in self.names]
        char = self.rng.choice(self.pools[self.rng.choices(self.names, weights)[0]])
        roll, mult = self.rng.random(), 1
        for m in self.cfg["Mutations"].values():
            chance = m["chance"] * mut_boost
            if roll < chance:
                mult = m["multiplier"]
                break
            roll -= chance
        return char, mult


def simulate(cfg, chars, seed, hours, share):
    """share = chance that an affordable character is not taken by somebody else first."""
    rng = random.Random(seed)
    belt = Belt(cfg, chars, rng)
    cash, owned, rebirths, t, next_spawn = cfg["StartingCash"], [], 0, 0.0, 0.0
    marks, seen, last_rebirth = {}, set(), 0.0
    end = hours * 3600
    while t < end:
        cycle = t % cfg["EventInterval"]
        event = None
        if t >= cfg["EventInterval"] and cycle < cfg["EventDuration"]:
            event = cfg["Events"][random.Random(f"{seed}/{t // cfg['EventInterval']}").randrange(len(cfg["Events"]))]
        bonus = (1 + rebirths * cfg["RebirthIncomeBonus"]) * (event["income"] if event else 1)
        cash += sum(i for i, _ in owned) * bonus
        cost = cfg["RebirthBaseCost"] * cfg["RebirthCostGrowth"] ** rebirths
        slots = min(cfg["MaxSlots"], cfg["BaseSlots"] + rebirths * cfg["SlotsPerRebirth"])
        if cash >= cost:
            rebirths += 1
            marks[f"rebirth {rebirths}"] = t
            marks[f"rebirth {rebirths} gap"] = t - last_rebirth
            last_rebirth = t
            cash, owned = cfg["StartingCash"], []
        while next_spawn <= t:
            next_spawn += cfg["SpawnInterval"] / (event["speed"] if event else 1)
            char, mult = belt.spawn(event)
            seen.add(char["rarity"])
            marks.setdefault(f"see {char['rarity']}", t)
            if rng.random() > share:
                continue
            price, income = char["price"], char["income"] * mult
            refund, replaced = 0, None
            if len(owned) >= slots:
                replaced = min(owned)
                refund = replaced[1] * cfg["SellFraction"]
                if replaced[0] >= income:
                    continue
            if cash + refund < price:
                continue
            gain = (income - (replaced[0] if replaced else 0)) * bonus
            rate = sum(i for i, _ in owned) * bonus
            remaining = (cost - cash) / rate if rate else 1e9
            if (price - refund) / gain > remaining:  # would delay the rebirth
                continue
            if replaced:
                owned.remove(replaced)
            cash += refund - price
            owned.append((income, price))
            n = marks["buys"] = marks.get("buys", 0) + 1
            if n in (1, 2, 3, 5):
                marks[f"purchase {n}"] = t
            marks.setdefault(f"own {char['rarity']}", t)
            if len(owned) == slots:
                marks.setdefault("base full", t)
        t += cfg["IncomeTick"]
    return marks


def clock(s):
    s = int(s)
    return f"{s // 3600}:{s // 60 % 60:02}:{s % 60:02}" if s >= 3600 else f"{s // 60}:{s % 60:02}"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--runs", type=int, default=300)
    ap.add_argument("--hours", type=float, default=6)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--strict", action="store_true")
    args = ap.parse_args()
    cfg, chars = load()
    flags = []
    interval = cfg["SpawnInterval"]
    total = sum(r["weight"] for r in cfg["Rarities"].values())
    luck = max(e["luck"] for e in cfg["Events"])
    lucky = sum(r["weight"] * (1 if n == "Common" else luck) for n, r in cfg["Rarities"].items())

    print("ODDS PER CONVEYOR SPAWN")
    print(f"  {'rarity':<10}{'chance':>8}{'one every':>12}{'in best luck event':>20}")
    for name, r in cfg["Rarities"].items():
        p = r["weight"] / total
        q = r["weight"] * (1 if name == "Common" else luck) / lucky
        print(f"  {name:<10}{p:>8.2%}{clock(interval / p):>12}{q:>20.2%}")
    for name, m in cfg["Mutations"].items():
        if m["chance"]:
            print(f"  {name:<10}{m['chance']:>8.2%}{clock(interval / m['chance']):>12}   x{m['multiplier']} income")
    print(f"  average mutation multiplier {mutation_mean(cfg):.2f}")
    chance_sum = sum(m["chance"] for m in cfg["Mutations"].values()) * max(e["mutation"] for e in cfg["Events"])
    if chance_sum > 1:
        flags.append(f"mutation chances add up to {chance_sum:.0%} during the mutation event")

    print("\nPAYBACK (seconds of its own income, no bonuses)")
    previous = None
    for name in cfg["Rarities"]:
        pool = [c for c in chars if c["rarity"] == name]
        if not pool:
            flags.append(f"rarity {name} has a weight but no characters")
            continue
        times = [c["price"] / c["income"] for c in pool]
        print(f"  {name:<10}" + "  ".join(f"{c['id']} {t:.0f}s" for c, t in zip(pool, times)))
        if previous and min(c["income"] for c in pool) <= previous:
            flags.append(f"cheapest {name} earns no more than the best of the rarity below")
        previous = max(c["income"] for c in pool)

    cheapest = min(c["price"] for c in chars)
    print(f"\nFIRST PURCHASE: ${cfg['StartingCash']} buys "
          + ", ".join(c["id"] for c in chars if c["price"] <= cfg["StartingCash"]))
    if cfg["StartingCash"] < cheapest:
        flags.append("a new player cannot afford anything")
    # Losing everything to a thief, or a buy-and-sell loop, can leave less than this and no income. The server
    # tops such players up (Bases.incomeTick) and rebirth resets cash to StartingCash; the harness tests both.
    print(f"below ${cheapest} with an empty base a player relies on the server's top-up")

    results = {}
    for label, share in (("alone", 1.0), ("busy server, 1 in 4 spawns reachable", 0.25)):
        runs = [simulate(cfg, chars, args.seed * 100003 + i, args.hours, share) for i in range(args.runs)]
        results[label] = runs
        print(f"\nPROGRESSION, {label} ({args.runs} runs of {args.hours:g} h)")
        print(f"  {'milestone':<16}{'fast 10%':>10}{'median':>10}{'slow 10%':>10}{'reached':>9}")
        keys = [f"purchase {n}" for n in (1, 2, 3, 5)] + ["base full"] + [f"own {r}" for r in cfg["Rarities"]]
        keys += [f"rebirth {n}" for n in range(1, 9)]
        for key in keys:
            # Runs that never got there count as infinitely slow, so the percentiles stay honest.
            vals = sorted(r.get(key, float("inf")) for r in runs)
            pick = [vals[min(len(vals) - 1, int(len(vals) * q))] for q in (0.1, 0.5, 0.9)]
            if vals[0] == float("inf"):
                continue
            reached = sum(v < float("inf") for v in vals) / len(vals)
            print(f"  {key:<16}" + "".join(f"{clock(p) if p < float('inf') else '-':>10}" for p in pick) + f"{reached:>9.0%}")

    def median(label, key):
        vals = [r.get(key, float("inf")) for r in results[label]]
        return statistics.median_low(vals)

    solo, busy = results
    first = median(solo, "rebirth 1")
    if first < 15 * 60:
        flags.append(f"first rebirth is quick: median {clock(first)} alone (typical target 15-40 min)")
    elif first > 40 * 60:
        flags.append("first rebirth is slow: over 40 min median alone")
    if median(busy, "purchase 1") > 60:
        flags.append("on a busy server the first purchase takes over a minute")
    gaps = [median(solo, f"rebirth {n} gap") for n in range(1, 9)]
    gaps = [g for g in gaps if g < float("inf")]
    if gaps:
        print("\nmedian time between rebirths, alone: " + ", ".join(clock(g) for g in gaps))
        if len(gaps) > 2 and gaps[1] < gaps[0]:
            flags.append(f"rebirth 2 comes faster ({clock(gaps[1])}) than rebirth 1 ({clock(gaps[0])})")
    top = max(c["income"] for c in chars)
    for n in range(0, 21):
        cost = cfg["RebirthBaseCost"] * cfg["RebirthCostGrowth"] ** n
        slots = min(cfg["MaxSlots"], cfg["BaseSlots"] + n * cfg["SlotsPerRebirth"])
        wall = cost / (slots * top * (1 + n * cfg["RebirthIncomeBonus"]))
        if wall > 24 * 3600:
            flags.append(f"rebirth {n + 1} costs ${cost:,.0f}: over 24 h of income even with a full base of the best character")
            break
    cap = (cfg["MaxSlots"] - cfg["BaseSlots"]) / cfg["SlotsPerRebirth"]
    print(f"slot unlocks stop at rebirth {cap:g}")
    unlock = [c["id"] for c in chars if c["price"] > cfg["RebirthBaseCost"]]
    if len(unlock) > len(chars) / 4:
        flags.append(f"{len(unlock)} of {len(chars)} characters cost more than the first rebirth, so they are only for later runs: "
                     + ", ".join(unlock))
    lock_up = cfg["LockDuration"] / (cfg["LockDuration"] + cfg["LockCooldown"])
    print(f"a player who always relocks is protected {lock_up:.0%} of the time")
    print(f"offline: up to {cfg['OfflineMaxSeconds'] * cfg['OfflineRate'] / 60:.0f} min of online income per absence")

    print("\nFLAGS")
    for flag in flags:
        print(f"  ! {flag}")
    return 1 if args.strict and flags else 0


if __name__ == "__main__":
    raise SystemExit(main())
