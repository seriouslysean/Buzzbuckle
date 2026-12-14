# Development

## Quest drops

Regenerate `Data/QuestDrops.lua` with `tools/quest_drops.py`; never edit it by hand.

1. Download the input its docstring names; never commit it. Current one: cmangos classic-db commit 28ef625.
2. Run `tools/quest_drops.py <classicdb.sql.gz>`.

## Which rows the game covers

The client names a mob for a quest item in two cases. They explain all 57 named pairs checked, and why quest 555's turtles are silent (build 71346, 2026-12-14).

- The mob's own record lists the item.
- The quest's objective for the item lists extra entries. Quest 384 has four, one for each kind of crag boar. What the entries name is not known.

Read both from the client's cache, with no need to have the quest.

1. Press Read beside All Quest Drops in a working build's options. Wait for the chat line that says done.
2. Close the game. It saves the cache as it closes.
3. Read `Cache/WDB/enUS/questcache.wdb` and `creaturecache.wdb` in the game's `_forever_` folder.
