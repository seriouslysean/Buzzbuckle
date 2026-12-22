# Third-party notices

`Libs/AceLocale-3.0` is from Ace3 (github.com/WoWUIDev/Ace3), unchanged, under the Ace3 license in `Libs/Ace3-LICENSE.txt`. `Libs/LibStub/LibStub.lua` is in the public domain, as its own header says.

`Data/QuestDrops.lua` holds quest item needs and creature drops from tables `quest_template`, `item_template`, `creature_template`, `creature_loot_template`, `reference_loot_template`, `npc_vendor` and `npc_vendor_template` in cmangos classic-db (github.com/cmangos/classic-db, commit 28ef625, file `Full_DB/ClassicDB_1_12_1_z2815.sql.gz`), licensed GPL-3.0 (`LICENSE.md` there; the same license as this addon, in `LICENSE`). Changed: `tools/quest_drops.py` keeps only items that are not quest-bound and the creatures that drop them at 5% or more, lists apart those a vendor sells without a limited supply that a quest asks for or a mob drops, and writes them as text rows of IDs in base 36.
