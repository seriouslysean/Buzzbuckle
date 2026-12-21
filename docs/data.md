# Data

## Quest drops

The order is the game's own data, then the seed, then play.

- Seed: `Data/QuestDrops.lua` (`ns.QUEST_DROPS`), shipped, made by `tools/quest_drops.py`. It holds only ordinary items, less those the client's cache shows it names on every mob (4) and those no quest the server answers for asks for (70). Its source and license are in `THIRD-PARTY-NOTICES.md`.
  - `sold` lists the items a quest asks for that a vendor sells without a limited supply (33). They are never learned, marked or sent.
  - It is text. `Drops.lua` unpacks the rows of the quests in the log and drops them when the quest goes.
  - Measured on the Mac in LuaJIT, 2026-12-12: 27 KB of memory, against 174 KB as tables.
- Learned: `BuzzbuckleDB.learned`, account-wide, what play showed and the seed lacks.
  - `quests[quest ID][item ID]`: `need` how many, `objective` its place in the quest, `seen` how often it matched, `sure` when the hand-in window named it, `rev` the revision the toolkit sent it at (kit docs/sharing.md).
  - `items[item ID][creature ID]`: how many bodies gave it.
- Sold: `BuzzbuckleDB.sold[item ID]`, account-wide, every item an opened vendor sells without a limited supply that the seed does not list. Its learned and heard drops are deleted, except a hand-in's answer, and it is never learned, marked or sent again.
- Options: `BuzzbuckleDB.enabled`, `markPlates`, `markTarget`, `markFriends` and `chatAlerts`, each true or false, and `sourceLevel`, the Track Drops From level.
- Exchange: `BuzzbuckleDB.exchange`, the share's collection ID, revision and each peer's cursor (toolkit docs/sharing.md).
- The kit keeps `schema` and the log (`devLog`, `devLogRun`, `devLogKind`) in the same table (toolkit docs/rules.md, "Saved data", "Logging").
- All of it holds IDs, counts, switches and the log only.
- Ship, save and share no names. They are localized.

## How it learns

Two facts, kept apart, since one is certain and one is a match.

A creature drops an item.

1. Read each loot window's items and the bodies they came from (`GetLootSourceInfo`).
2. Count the creature when an active quest is known to want the item. Count each body once.

A quest wants an item.

1. When a quest's item count rises, wait a second for the bags to catch up. Then take the item looted or taken from the window in the last 3 seconds that the bags now hold exactly as many of.
2. Learn nothing when two items match. A later drop tells them apart.
   - Count a body once for each quest and item. Drop a match when its one loot also fits another objective. Start again when a later loot fits another objective.
3. When an objective has matched several items, use the one seen most. Use none on a tie.
4. When the quest is newer than the seed (`last`), ask the client for the name of each item with known drops, by ID, and compare it with the quest's own text. Both strings are the client's, so any language works. Take the count and the "optional" wrapper off first, and keep a name's own numbers. Walk the names 20 at a time, ten times a second, ask the server for each missing one, never again for one that failed, and listen for answers only while one is due. A fit replaces the matches for that objective. It is found again each session and never saved.
5. When the hand-in window opens (`QUEST_PROGRESS`), take the items it lists. It is the one place the client gives their IDs. They replace every match, and the seed's own row for that quest. Keep them all, and let no later match by count change them.

Match neither the seed's `common` items nor quest-bound ones, which the client links to their mobs itself. Drop at login what a newer seed covers, except what a hand-in window named. Learn nothing while the addon is off.

## Sharing

Send what play taught to friends, guild and group, and take theirs in. The kit carries it (kit `docs/sharing.md`). `Finds.lua` holds the rows.

- Send one row for each quest and item: `k` "drop", `q` quest ID, `i` item ID, `n` how many, `s` when a hand-in named it, `c` up to 20 creature IDs, the most seen first.
- Send a hand-in's item at once. Send a match by count after two loots, with no other item matched to its objective.
- Send nothing for an item with no creature learned.
- Withdraw a row that is no longer sure enough. A player who took it keeps it.
- Withdraw and delete a match by count when an item name fits its objective for another item.
- Send IDs and counts only. No names, places or times.
- Skip a field this build does not know and keep the row, so a later build can add one. `tests/share_spec.lua` guards it.
- Keep what others send in `BuzzbuckleDB.shared[quest ID][item ID]`: `need`, `sure`, `creatures`. Never send it on. Never move it into learned.
- Take it in at every level, so a switch to Friends shows what came before. Show it only at Track Drops From, Friends.
- Use an item of it only while an unfinished objective asks for exactly that many and neither the seed nor the player's finds name one still short. A hand-in's item beats a guess. Use none when more items fit than objectives are open.
- Add its creatures to an item the player already knows.
- Drop at login what a newer seed covers.

## Known gaps

- A new creature for an item the seed lists is sent only once a hand-in names that item. Reach: every player on such a quest, who still has the seed's creatures. Fix on: a quest whose seeded creatures are wrong on this client.
- An item keeps the first 20 creatures others sent. Wrong ones can fill it, and later right ones are left out. The player's own finds have no such limit. Reach: a friend, guild or group member with a modified copy. Never seen. Fix on: a report.
- A wrong creature on a right item, sent by another player, stays marked until the quest is done. Reach: a friend, guild or group member with a modified copy. Never seen. Fix on: a report.
- A new quest whose objective has words of its own, not its item's name, is found only by its first drop. Reach: not seen yet. The log's `item text` lines show it.
- Two items of one name in a language both fit a new quest. Reach: none known among the items with known drops, beyond variants of one boss's head.
- A mob is marked only after it has dropped the item once. A seeded mob is marked from the start, in a new quest too when the item's name fits the quest's text. Reach: every player on a quest the seed lacks.
- Cloth or a quest-bound item that the bags hold exactly as many of blocks a match. One of them may be the quest's own, so a guess could be wrong. Reach: most of all a quest that asks for one item, which has no later drop to try. Fix on: such a quest seen twice in a log.
- An item won by a roll arrives after its loot window, so it may teach nothing. Reach: a group that rolls for an ordinary quest item. Fix on: a missed drop in a log.
- The quest log hides quests under a header collapsed since login. One with no known drop, the seed's, the player's or a friend's, is first seen when its count rises, so that rise teaches nothing. Reach: a new quest in a collapsed zone that asks for one item. Fix on: a missed drop in a log. The fix saves each character's active quests.
- A quest-bound item the client fails to link is never learned. In WotLK sniff data 16 of 753 are unlinked. Never seen on Forever. Fix on: a needed mob with no mark whose item is quest-bound.
- The bags get one second to catch up with a quest's count. Slower bags teach nothing. Reach: not seen. Fix on: a `drop unsure` line with `matches=0` right after a loot.
- One loot that fits two objectives says "traced to" before the second objective drops the match. The drop is true, the quest's need for it unproven. Reach: two objectives rising within 3 seconds from one loot. Never seen.
- An item whose name holds a count of its own, such as "1/2", never fits a new quest's text. Reach: no such item is known. Fix on: an `item text` line that shows one.
- A drop mark in a dungeon rests on the game's yes or no, since the client hides the unit's GUID there. A mob only the drop list knows may lose its mark. Reach: unknown, since dungeon plates are not yet tested. Fix on: the `forbidden plate` and `target mark` lines from a dungeon run.
- The target mark hides when the target reads as dead or unreadable, and shows again only on the next target or unit change, or a quest change a mark depends on. Reach: not seen. Fix on: a live target with no target mark in a log.
