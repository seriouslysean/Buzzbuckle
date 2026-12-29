# Data

## Quest drops

The order is the game's own data, then the seed, then the player's own loot.

- Seed: `Data/QuestDrops.lua` (`ns.QUEST_DROPS`), shipped, made by `tools/quest_drops.py`. It holds only ordinary items, less those the client's cache shows it names on every mob (4) and those no quest the server answers for asks for (70). Its source and license are in `THIRD-PARTY-NOTICES.md`.
  - `sold` lists the items a vendor sells without a limited supply that a quest asks for or a mob drops (175). They are never learned or marked.
  - It is text. `Drops.lua` unpacks the rows of the quests in the log and drops them when the quest goes.
  - Measured on the Mac in LuaJIT, 2026-12-12: 27 KB of memory, against 174 KB as tables.
- Steps: `steps` in `Drops.lua`, kept by hand. A quest can want an item for an objective that never names it, such as mementos to bury. The client then names no quest on the item's mobs, and no text fits the loot. Each row holds the quest, the item, the objective that uses it up and the mobs.
  - The mobs come from the client's own creature record, which lists the quest items a mob drops (`creaturecache.wdb`). An addon cannot read it.
  - A mob is marked while the bags hold fewer than are left to use. No quest event follows the loot, so the loot window asks for one more read as it closes.
  - A working build logs `mark missed` for a quest drop from a mob with no mark, which is how the next row is found. For a mob it knows, it logs `known drop` with how many the bags held.
- Learned: `BuzzbuckleDB.drops[quest ID][item ID]`, account-wide, for quests newer than the seed's last (`last`).
  - `need`: how many the quest asks for.
  - `mobs[creature ID]`: true for each kind of mob whose loot window held the item.
- Options: `BuzzbuckleDB.enabled`, `markPlates`, `markTarget`, `markFriends` and `chatAlerts`, each true or false.
- A character's own options: the same keys in `BuzzbuckleCharDB.settings`, in use while `BuzzbuckleCharDB.characterSettings` is true (toolkit decision 0144). The learned drops stay account-wide.
- The kit keeps `schema` and the log (`log`, `logLevel`) in the same table (toolkit docs/rules.md, "Saved data", "Logging").
- The kit numbers the characters for the log: `BuzzbuckleDB.characters` is how many it has numbered, and `BuzzbuckleCharDB.character` is this one's number. `BuzzbuckleCharDB` has its own `schema`.
- All of it holds IDs, counts, switches and the log only.
- Ship and save no names. They are localized.

## How it learns

1. Read each loot window as it opens (`LOOT_READY`), while the log holds a quest newer than the seed's last. An older quest teaches nothing.
2. Compare each item's name with the text of that quest's unfinished item objectives. Both strings are the client's own, so any language works. Take the count and the "optional" wrapper off first, and keep a name's own numbers.
3. Skip a quest item, which the client links to its mobs itself. Skip the seed's `common` items, which more than 150 kinds of mob drop or the client names itself, and its `sold` items.
4. Save the quest, the item, how many, and the mob the item came from (`GetLootSourceInfo`). One body is enough. The window names the item and the body, and the quest names the item.
5. For a mob the seed holds for that item, save the quest and the item alone and say nothing in chat.
6. Mark that mob while the bags hold too few, and the seed's creatures for that item with it.

Learn nothing while the addon is off. Drop at login the quests a newer seed covers. Ask the server for no item, except the one a chat line names when the client does not hold it yet.

## Known gaps

- No loot window has been matched to a new quest's text in game yet. Wherever both texts were logged, the quest's text was the item's name (6 quests). Settled by: a `drop learned` line after looting an ordinary item for a quest the seed lacks.
- A mob is marked only after it has dropped the item once. Reach: every player on a quest the seed lacks.
- A quest up to the seed's last that the seed holds no row for gets no mark from the drop list and learns none. The source lacks 1 of the 174 such quests logged (quest 490). It also leaves out an ordinary item every mob drops below 5%. Fix on: a report of a needed mob with no mark.
- A mob that drops the item once by a rare chance is marked as if it dropped it often. Reach: a new quest for an item 150 kinds of mob or fewer drop. Fix on: a report.
- A listed quest marks only the seed's creatures. Reach: a quest whose seeded creatures are wrong on this client. Never seen. Fix on: a report.
- A new quest whose objective has words of its own, not its item's name, is never learned. Reach: none in 27 texts logged for new quests. Fix on: a report of a needed mob with no mark.
- An item only a new Forever vendor sells can be learned as a drop. Reach: such an item that also drops, in a new quest. Never seen. Fix on: a report.
- A pickpocketed or skinned item may teach its mob as a drop. Reach: a new quest for such an item. Not tested.
- The quest log hides quests under a header collapsed since login. A new quest there with no learned drop is first seen when its count rises, so its first loot teaches nothing. A quest that asks for one item is finished by then, so it never teaches. Fix on: a missed drop in a log.
- A quest-bound item the client fails to link is never learned, since the loot window does not say which quest wants it. In WotLK sniff data 16 of 753 are unlinked. Seen once on Forever (quest 94829, Deck, 2026-12), and listed as a step. Fix on: a `mark missed` line, which gets a step.
- An item whose name holds a count of its own, such as "1/2", never fits a quest's text. Reach: no such item is known.
- A mob that turns into another with the same ID, name and side, with no quest change, keeps its kind's answer. Never seen. Fix on: a report.
- The client hides every creature ID in a five-player dungeon, and the quest lines with it (1,785 of 1,785 reads, 2026-12). A mark there rests on the game's yes or no and shows the "!". A mob only the drop list knows has no mark. Learning there is untested. It also keeps some nameplates there from addons (400 of the 401 seen, Deck, 2026-12), and those get no mark. Raids and battlegrounds are untested.
- The game's yes or no does not say which quest it is for, and whether it counts a failed one is not known. Reach: a failed quest's mob where the client hides the quest lines, as in a dungeon. Fix on: a mark there with no other quest that needs the mob.
- The client does not say that a party member failed a quest, so its mob may keep the faded mark. Never seen. Fix on: a report.
- The target mark hides when the target reads as dead or unreadable, and shows again only on the next target, quest or unit change. Reach: not seen. Fix on: a live target with no target mark in a log.
- An enemy's buff icons hang on the same anchor as the plate mark, so the two can overlap. Reach: a needed mob with a buff its nameplate shows. Fix on: a report.
