# Third-party notices

`Data/QuestDrops.lua` holds quest item needs and creature drops from tables `quest_template`, `item_template`, `creature_template` and `creature_loot_template` in cmangos classic-db (github.com/cmangos/classic-db, commit 28ef625, file `Full_DB/ClassicDB_1_12_1_z2815.sql.gz`), licensed GPL-3.0 (`LICENSE.md` there; the same license as this addon, in `LICENSE`). Changed: `tools/quest_drops.py` keeps only items that are not quest-bound and the creatures that drop them at 5% or more, and writes them as text rows of IDs in base 36.
