# Data

## Quest drops

- Seed: `Data/QuestDrops.lua` (`ns.QUEST_DROPS`), shipped, made by `tools/quest_drops.py`. It holds only ordinary items the client names no quest for.
- Learned: `BuzzbuckleDB.learned`, account-wide, what the player's loot showed and the seed lacks.
  - `quests[quest ID][item ID]`: how many the quest asks for.
  - `items[item ID]`: the creature IDs it came from.
- Both hold IDs only.

## How it learns

1. Read each loot window's items, good for 3 seconds, and the creatures they came from (`GetLootSourceInfo`).
2. When a quest's item count rises, wait a second for the bags to catch up. Then take the looted item the bags now hold exactly as many of.
3. Learn nothing when two items match. A later drop tells them apart.
4. Skip the seed's `common` items.
5. Drop at login what a newer seed covers.

## Known gaps

- A mob is marked only after it has dropped the item once. A seeded mob is marked from the start.
- An item won by a roll arrives after its loot window, so it may teach nothing.
- The quest log hides quests under a header collapsed since login. One with no known drop is first seen when its count rises, so that rise teaches nothing. Reach: a new quest in a collapsed zone that asks for one item. Fix on: a missed drop in a log. The fix saves each character's active quests.
