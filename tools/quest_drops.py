#!/usr/bin/env python3
"""Generate Data/QuestDrops.lua: the creatures that drop each ordinary item a quest asks for.

The client's unit tooltip names a quest on a mob that drops a quest-bound item, but not on every one that drops an
ordinary item (docs/design.md). This covers the ordinary ones, less the items in CLIENT_NAMES and NO_QUEST. An item a
vendor sells without a limited supply goes in the sold set instead, since the client says nothing that tells it from a drop (docs/design.md).

Input (downloaded by hand, never committed): cmangos classic-db Full_DB/ClassicDB_1_12_1_z2815.sql.gz

Keeps an item that is not quest-bound, from a creature that drops it itself at MIN_CHANCE percent or more. Skips an
item that more than MAX_CREATURES drop that often: cloth would mark every humanoid. Lists as common, never to learn,
each item but gear and recipes that more than MAX_CREATURES drop at any chance. Refuses to drop or change an
existing entry unless --allow-changes is given, so a cut-short input can't ship (toolkit docs/rules.md, "Data").

Usage: tools/quest_drops.py <classicdb.sql.gz> [--allow-changes]
"""
import gzip
import os
import re
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Data", "QuestDrops.lua")
SOURCE = ("cmangos/classic-db 28ef625 quest_template, item_template, creature_template, creature_loot_template, "
          "reference_loot_template, npc_vendor, npc_vendor_template")
MIN_CHANCE = 5
MAX_CREATURES = 150  # the widest kept item has 141 creatures, the narrowest cloth 340
QUEST_BOUND = "4"
# From the client's own cache, build 71346 (docs/dev.md, "Which rows the game covers"). Read again on a client update.
# The client names every listed creature for these itself.
CLIENT_NAMES = {2296, 2798, 2886, 3164}
# The server answered for no quest that asks for these.
NO_QUEST = {
    3466, 4265, 7080, 8150, 8152, 8244, 9061, 11382, 12804, 14227, 16666, 16667, 17010, 17011, 18143, 18144, 18145,
    18146, 18147, 18206, 18207, 18704, 18705, 18944, 18945, 19018, 20384, 20407, 20514, 20515, 20866, 20868, 20869,
    20870, 20871, 20872, 20873, 20884, 20885, 20886, 20888, 20889, 20890, 20926, 20927, 20928, 20929, 20930, 20931,
    20932, 20933, 20944, 21024, 22354, 22355, 22356, 22358, 22361, 22362, 22363, 22365, 22368, 22369, 22370, 22372,
    22373, 22374, 22375, 22376, 22637,
}
GEAR = {"2", "4", "9"}  # the item classes weapon, armor and recipe
DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
VALUE = re.compile(r"'((?:[^'\\]|\\.|'')*)'|([^,()']+)")


def table(sql, name):
    """Yield a table's rows as dicts, over however many INSERTs the dump splits them."""
    create = re.search(r"CREATE TABLE `%s` \((.*?)\n\)" % name, sql, re.S)
    if not create:
        sys.exit(f"no table {name}")
    columns = re.findall(r"^\s+`(\w+)`", create.group(1), re.M)
    count = 0
    for insert in re.finditer(r"^INSERT INTO `%s`[^\n]*?VALUES\s*" % name, sql, re.M):
        at = insert.end()
        while sql[at] == "(":
            row, at = [], at + 1
            while True:
                value = VALUE.match(sql, at)
                row.append(value.group(1) if value.group(1) is not None else value.group(2))
                at = value.end() + 1
                if sql[value.end()] == ")":
                    break
            if len(row) != len(columns):
                sys.exit(f"{name}: a row has {len(row)} values for {len(columns)} columns")
            count += 1
            yield dict(zip(columns, row))
            while sql[at] in ", \r\n":
                at += 1
    if not count:
        sys.exit(f"no {name} rows")


def all_drops(loot, shared, looters):
    """Every creature that drops each item at any chance, through the shared loot tables too."""
    points, holds, drops = {}, {}, {}
    for r in shared:
        if int(r["mincountOrRef"]) < 0:
            points.setdefault(r["entry"], set()).add(str(-int(r["mincountOrRef"])))
        else:
            holds.setdefault(r["entry"], set()).add(r["item"])
    for r in loot:
        creatures, count = looters.get(r["entry"], []), int(r["mincountOrRef"])
        if count > 0:
            drops.setdefault(r["item"], set()).update(creatures)
            continue
        waiting, seen = [str(-count)], set()
        while waiting:
            entry = waiting.pop()
            if entry in seen:
                continue
            seen.add(entry)
            waiting += points.get(entry, ())
            for item in holds.get(entry, ()):
                drops.setdefault(item, set()).update(creatures)
    return drops


def base36(number):
    digits = ""
    while number:
        number, digit = divmod(number, 36)
        digits = DIGITS[digit] + digits
    return digits or "0"


def read_existing():
    """Every row as {"quests[555]": "2v4:a"}, whichever block it is in."""
    if not os.path.exists(OUT):
        return {}
    text, old = open(OUT, encoding="utf-8").read(), {}
    for block in ("quests", "items"):
        found = re.search(r"^\t%s = \[\[\n(.*?)\]\]" % block, text, re.S | re.M)
        for key, value in re.findall(r"^(\d+)=(.+)$", found.group(1) if found else "", re.M):
            old[f"{block}[{key}]"] = value
    for block in ("common", "sold"):
        found = re.search(r"^\t%s = \{\n(.*?)^\t\}" % block, text, re.S | re.M)
        old.update({f"{block}[{item}]": "true" for item in re.findall(r"\[(\d+)\] = true", found.group(1) if found else "")})
    return old


def main(argv):
    allow = "--allow-changes" in argv
    paths = [a for a in argv if not a.startswith("--")]
    if len(paths) != 1:
        sys.exit(__doc__)
    sql = gzip.open(paths[0], "rt", encoding="utf-8", errors="replace").read()
    items = {r["entry"]: {**r, "name": r["name"].replace("\\'", "'")} for r in table(sql, "item_template")}
    looters = {}
    for r in table(sql, "creature_template"):
        looters.setdefault(r["LootId"], []).append(int(r["Entry"]))
    # A limited supply runs out, so players still farm what only such vendors carry.
    vended = {r["item"] for name in ("npc_vendor", "npc_vendor_template") for r in table(sql, name) if r["maxcount"] == "0"}
    loot = list(table(sql, "creature_loot_template"))
    # In a group, the rows with no chance of their own share what the others leave.
    group_left, group_open = {}, {}
    for r in loot:
        if r["groupid"] != "0":
            key, chance = (r["entry"], r["groupid"]), abs(float(r["ChanceOrQuestChance"]))
            group_left[key] = group_left.get(key, 100) - chance
            group_open[key] = group_open.get(key, 0) + (chance == 0)
    drops = {}
    for r in loot:
        key, chance = (r["entry"], r["groupid"]), abs(float(r["ChanceOrQuestChance"]))
        if chance == 0 and r["groupid"] != "0":
            chance = max(0, group_left[key]) / group_open[key]
        # A negative minimum points at a shared loot table, which is how world drops are stored.
        if int(r["mincountOrRef"]) > 0 and chance >= MIN_CHANCE:
            drops.setdefault(r["item"], set()).update(looters.get(r["entry"], []))

    quests, kept, wide, named, last = {}, set(), {}, {}, 0
    # A new quest can ask for any of these, so each one a mob can drop is listed, however rarely.
    shared = list(table(sql, "reference_loot_template"))
    dropped = {r["item"] for r in loot + shared if int(r["mincountOrRef"]) > 0}
    sold = {int(item): items[item]["name"] for item in vended & dropped
            if item in items and items[item]["bonding"] != QUEST_BOUND}
    for quest in table(sql, "quest_template"):
        last = max(last, int(quest["entry"]))
        for slot in range(1, 5):
            item, need = quest[f"ReqItemId{slot}"], int(quest[f"ReqItemCount{slot}"])
            if item not in items or items[item]["bonding"] == QUEST_BOUND or need < 1:
                continue
            if item in vended:
                sold[int(item)] = items[item]["name"]
                continue
            if not drops.get(item):
                continue
            if int(item) in CLIENT_NAMES:
                named[int(item)] = items[item]["name"]
                continue
            if int(item) in NO_QUEST:
                continue
            if len(drops[item]) > MAX_CREATURES:
                wide[int(item)] = items[item]["name"]
                continue
            quests.setdefault(int(quest["entry"]), []).append((int(item), need))
            kept.add(item)

    # No quest asks for gear or a recipe that drops this widely, and they are most of the list.
    everywhere = {int(item): items[item]["name"] for item, creatures in all_drops(loot, shared, looters).items()
                  if len(creatures) > MAX_CREATURES and item in items and item not in kept and item not in vended
                  and items[item]["bonding"] != QUEST_BOUND and items[item]["class"] not in GEAR}

    quest_rows = {quest: ",".join(f"{base36(item)}:{base36(need)}" for item, need in sorted(wants))
                  for quest, wants in sorted(quests.items())}
    item_rows = {int(item): ",".join(base36(npc) for npc in sorted(drops[item])) for item in sorted(kept, key=int)}
    entries = {f"quests[{quest}]": row for quest, row in quest_rows.items()}
    entries.update({f"items[{item}]": row for item, row in item_rows.items()})
    entries.update({f"common[{item}]": "true" for item in {**everywhere, **wide, **named}})
    entries.update({f"sold[{item}]": "true" for item in sold})

    old = read_existing()
    changed = [key for key in old if entries.get(key) != old[key]]
    if changed and not allow:
        sys.exit(f"refusing: {len(changed)} existing entries would change or go, e.g. {changed[:5]}; "
                 "rerun with --allow-changes if that is intended")
    lines = [
        "local _, ns = ...",
        "",
        "-- Generated by tools/quest_drops.py; do not edit by hand.",
        f"-- Source: {SOURCE}.",
        "-- Text, since a table per quest and item takes about six times the memory. Drops.lua unpacks only what is needed.",
        "-- Each text opens with an empty line, so every row follows a line end.",
        "-- quests: quest ID = item:how many, ... items: item ID = creature, ... Values are in base 36.",
        "-- common: items never to mark or learn, too widely dropped or named on their mobs by the client. last: the highest quest ID in the source.",
        "-- sold: items a vendor sells without a limited supply that a quest asks for or a mob drops, never to mark or learn.",
        "ns.QUEST_DROPS = {",
        f"\tlast = {last},",
        "\tcommon = {",
    ]
    lines += [f"\t\t[{item}] = true, -- {name}" for item, name in sorted({**everywhere, **wide, **named}.items())]
    lines += ["\t},", "\tsold = {"]
    lines += [f"\t\t[{item}] = true, -- {name}" for item, name in sorted(sold.items())]
    lines += ["\t},"]
    for block, rows in (("quests", quest_rows), ("items", item_rows)):
        lines += [f"\t{block} = [[", ""] + [f"{key}={row}" for key, row in rows.items()] + ["]],"]
    lines += ["}"]
    open(OUT, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print(f"wrote {len(quests)} quests, {len(kept)} items, {len(sold)} sold; skipped as too common: {', '.join(sorted(wide.values()))}")


if __name__ == "__main__":
    main(sys.argv[1:])
