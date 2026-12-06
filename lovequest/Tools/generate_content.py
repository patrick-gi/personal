#!/usr/bin/env python3
"""Builds LoveQuest's bundled content JSON from the curated source files.

Source files live in Tools/content/<game_id>.txt, one item per line:
    category|comfort|goals|minutes|text|stage
Stage: any, new (couples getting closer / early on) or established (couples together for a while).
Goal codes: rc=reconnect, ro=romance, co=communication, qt=qualityTime, in=intimacy, fu=fun.

Item IDs are stable: <game prefix>-<3-digit line number>. Never reorder existing
lines; append new ones at the end so saved progress keeps pointing at the same items.

Usage: python3 Tools/generate_content.py
"""
import json
import math
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "Tools" / "content"
OUT = ROOT / "Packages" / "LoveQuestCore" / "Sources" / "LoveQuestCore" / "Resources" / "content.json"

GOALS = {"rc": "reconnect", "ro": "romance", "co": "communication",
         "qt": "qualityTime", "in": "intimacy", "fu": "fun"}
COMFORT = {"gentle", "warm", "bold"}

# game id -> (id prefix, default instructions, expansion pack for the last 10 items or None)
GAMES = {
    "reignite_spark": ("rs", "Take turns. Read the card aloud and answer or do it together only if you both agree. Skip anything, anytime.", "romance_pack"),
    "fall_in_love_again": ("fl", "Take turns recalling the memory. The listener can add their own version afterwards.", "reconnect_pack"),
    "know_your_partner": ("kp", "The answerer privately writes their answer, then passes the device. The predictor writes a guess. Reveal together only when you both agree.", None),
    "truth_or_dare": ("td", "Choose truth or dare. Every dare needs both partners' consent. Skipping is always free.", "romance_pack"),
    "the_unspoken": ("un", "One speaks, one listens without interrupting or fixing. Sharing is optional. Swap roles each card.", "reconnect_pack"),
    "love_language": ("ll", "Read the challenge together and choose how you want to act on it. Small and sincere is perfect.", "romance_pack"),
    "date_night_roulette": ("dn", "Spin for an idea. If it doesn't feel right, spin again. Adapt it however you like.", None),
    "build_our_future": ("bf", "Talk it through together. There is no right answer; aim for a choice you both feel good about.", "reconnect_pack"),
    "walk_in_my_shoes": ("ws", "Discuss the scenario from both perspectives. Scenarios are fictional; focus on understanding, not winning.", "reconnect_pack"),
    "thirty_days": ("td30", "Complete the activity whenever it suits you. Missing a day is fine; pick up where you left off.", None),
    "getting_closer": ("gc", "Take turns asking and answering. Questions get gradually deeper; go only as far as you both want, and skip anything.", None),
}
STAGES = {"any", "new", "established"}
ORIGINAL_ROWS = 50   # allocation of the first 50 lines is frozen; lines appended later follow APPENDED_FREE
APPENDED_FREE = 5
FREE_PER_GAME = 20
EXPANSION_PER_GAME = 10


def free_indices(rows):
    """Spread the free sample across categories, preferring gentle items."""
    by_cat = {}
    for i, r in enumerate(rows):
        by_cat.setdefault(r[0], []).append(i)
    total = len(rows)
    chosen = []
    for cat, idxs in by_cat.items():
        share = max(1, math.floor(FREE_PER_GAME * len(idxs) / total))
        gentle_first = sorted(idxs, key=lambda i: (rows[i][1] != "gentle", i))
        chosen.extend(gentle_first[:share])
    # top up in file order if rounding left us short
    for i in range(total):
        if len(chosen) >= FREE_PER_GAME:
            break
        if i not in chosen:
            chosen.append(i)
    return set(sorted(chosen)[:FREE_PER_GAME]) if len(chosen) > FREE_PER_GAME else set(chosen)


def build():
    items = []
    errors = []
    for game_id, (prefix, instructions, expansion) in GAMES.items():
        path = SRC / f"{game_id}.txt"
        rows = []
        for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if not line.strip():
                continue
            parts = line.split("|")
            if len(parts) != 6:
                errors.append(f"{path.name}:{n}: expected 6 fields")
                continue
            cat, comfort, goals, minutes, text, stage = (p.strip() for p in parts)
            if stage not in STAGES:
                errors.append(f"{path.name}:{n}: bad stage {stage}")
            if comfort not in COMFORT:
                errors.append(f"{path.name}:{n}: bad comfort {comfort}")
            for g in goals.split(","):
                if g not in GOALS:
                    errors.append(f"{path.name}:{n}: bad goal {g}")
            rows.append((cat, comfort, goals, int(minutes), text, stage))

        original = rows[:ORIGINAL_ROWS]
        if game_id == "thirty_days":
            day_rows = [i for i, r in enumerate(original) if r[0] == "day"]
            bonus_rows = [i for i, r in enumerate(original) if r[0] == "bonus"]
            free = set(day_rows[:10]) | set(bonus_rows[:5])
        elif game_id == "getting_closer":
            free = set(range(FREE_PER_GAME))  # round 1 and the start of round 2, in order
        else:
            free = free_indices(original)
        expansion_idx = set(range(len(original) - EXPANSION_PER_GAME, len(original))) if expansion else set()
        free -= expansion_idx
        free |= set(range(ORIGINAL_ROWS, min(len(rows), ORIGINAL_ROWS + APPENDED_FREE)))

        day = 0
        for i, (cat, comfort, goals, minutes, text, stage) in enumerate(rows):
            if game_id == "thirty_days":
                ent = "free" if i in free else "thirty_days"
            elif i in expansion_idx:
                ent = expansion
            elif i in free:
                ent = "free"
            else:
                ent = "core_library"
            item = {
                "id": f"{prefix}-{i + 1:03d}",
                "gameId": game_id,
                "category": cat,
                "comfortLevel": comfort,
                "goals": [GOALS[g] for g in goals.split(",")],
                "durationMinutes": minutes,
                "text": text,
                "instructions": instructions,
                "entitlement": ent,
                "stage": stage,
            }
            if game_id == "thirty_days" and cat == "day":
                day += 1
                item["dayNumber"] = day
            items.append(item)

    if errors:
        print("\n".join(errors), file=sys.stderr)
        sys.exit(1)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps({"schemaVersion": 1, "items": items}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    counts = {}
    for it in items:
        counts.setdefault(it["gameId"], {}).setdefault(it["entitlement"], 0)
        counts[it["gameId"]][it["entitlement"]] += 1
    print(f"wrote {len(items)} items to {OUT.relative_to(ROOT)}")
    for g, c in counts.items():
        print(f"  {g}: {sum(c.values())} {c}")


if __name__ == "__main__":
    build()
