# Development

## Quest drops

Regenerate `Data/QuestDrops.lua` with `tools/quest_drops.py`; never edit it by hand.

1. Download the input its docstring names; never commit it. Current one: cmangos classic-db commit 28ef625.
2. Run `tools/quest_drops.py <classicdb.sql.gz>`.
