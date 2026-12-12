#!/usr/bin/env python3
"""Generate Data/QuestDrops.lua: the creatures that drop each ordinary item a quest asks for.

The client's unit tooltip names a quest on a mob that drops a quest-bound item, but not on one that drops an
ordinary item (docs/design.md). This fills that gap only.

Input (downloaded by hand, never committed): cmangos classic-db Full_DB/ClassicDB_1_12_1_z2815.sql.gz

Keeps an item that is not quest-bound, from a creature that drops it itself at MIN_CHANCE percent or more. Skips an
item that more than MAX_CREATURES drop that often: cloth would mark every humanoid. Refuses to drop or change an
existing entry unless --allow-changes is given, so a cut-short input can't ship (toolkit docs/rules.md, "Data").

Usage: tools/quest_drops.py <classicdb.sql.gz> [--allow-changes]
"""
import gzip
import os
import re
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Data", "QuestDrops.lua")
SOURCE = "cmangos/classic-db 28ef625 quest_template, item_template, creature_template, creature_loot_template"
MIN_CHANCE = 5
MAX_CREATURES = 150  # the widest kept item has 141 creatures, the narrowest cloth 340
QUEST_BOUND = "4"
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


def read_existing():
    if not os.path.exists(OUT):
        return {}
    return dict(re.findall(r"^((?:quests|items|common)\[\d+\]) = (\{.*\}|true)", open(OUT, encoding="utf-8").read(), re.M))


def main(argv):
    allow = "--allow-changes" in argv
    paths = [a for a in argv if not a.startswith("--")]
    if len(paths) != 1:
        sys.exit(__doc__)
    sql = gzip.open(paths[0], "rt", encoding="utf-8", errors="replace").read()
    items = {r["entry"]: r for r in table(sql, "item_template")}
    looters = {}
    for r in table(sql, "creature_template"):
        looters.setdefault(r["LootId"], []).append(int(r["Entry"]))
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

    quests, kept, wide = {}, set(), {}
    for quest in table(sql, "quest_template"):
        for slot in range(1, 5):
            item, need = quest[f"ReqItemId{slot}"], int(quest[f"ReqItemCount{slot}"])
            if item not in items or items[item]["bonding"] == QUEST_BOUND or not drops.get(item) or need < 1:
                continue
            if len(drops[item]) > MAX_CREATURES:
                wide[int(item)] = items[item]["name"]
                continue
            quests.setdefault(int(quest["entry"]), []).append((int(item), need))
            kept.add(item)

    entries, names = {}, {}
    for quest, wants in sorted(quests.items()):
        entries[f"quests[{quest}]"] = "{ " + ", ".join(f"[{item}] = {need}" for item, need in sorted(wants)) + " }"
    for item in sorted(kept, key=int):
        key = f"items[{item}]"
        entries[key] = "{ " + ", ".join(str(npc) for npc in sorted(drops[item])) + " }"
        names[key] = " -- " + " ".join(items[item]["name"].replace("\\'", "'").replace("''", "'").split())

    for item, name in sorted(wide.items()):
        entries[f"common[{item}]"] = "true"
        names[f"common[{item}]"] = f" -- {name}"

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
        "-- quests: quest ID to the ordinary items it asks for and how many. items: item ID to the creatures that drop it.",
        "-- common: items too widely dropped to mark or learn.",
        "ns.QUEST_DROPS = { quests = {}, items = {}, common = {} }",
        "local quests, items, common = ns.QUEST_DROPS.quests, ns.QUEST_DROPS.items, ns.QUEST_DROPS.common",
    ]
    lines += [f"{key} = {value}{names.get(key, '')}" for key, value in entries.items()]
    open(OUT, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print(f"wrote {len(quests)} quests, {len(kept)} items; skipped as too common: {', '.join(sorted(wide.values()))}")


if __name__ == "__main__":
    main(sys.argv[1:])
