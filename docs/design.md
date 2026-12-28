# Design

## What it does

- Mark a unit the player's own active quests still need.
- Show a small icon left of its nameplate's health bar.
- Give every plate icon the area of a square 1.2 times the level number (`NamePlateSetupOptions.levelFontHeight`), 12 at the usual plate size. A narrow icon is taller, up to 14. At equal height the pouch looked too small (2026-12-13).
- Put each icon's visual weight, not its edges, on the level box's middle.
- Size each icon by its drawn part and not its square (`ART`, measured from the art).
- Keep each icon's own shape. Never stretch one.
- Leave the pouch's rough edge. Blizzard painted a bright highlight around its rim, one texel wide, and it breaks up when the game shrinks the art.
- Mirror the level box's gap on the right, border to border. Keep the gap inside the mark: a hidden elite or raid icon collapses, and an offset from it is lost (Deck, 2026-12-12).
- Stand left of the elite, rare and raid icons when one shows.
- Keep the same visible gap beside an elite or rare icon (`ELITE_GAP`). It measured 10 px there and 8 at the level box (Deck, 2026-12-13).
- Show the same icon left of the target frame's name bar, sized to the name as the plate's is to the level, so both marks sit in one place: left of the bar that names or measures the unit. The portrait ring's top right hides under the elite and rare border, and its bottom holds Blizzard's quest and boss icons.
- Give each place its own checkbox under "Enable Buzzbuckle", both on by default. Read nothing for a place that is off.
- Mark kill with the attack sword.
- Mark loot with the loot bag.
- Mark use with the interact gear.
- Mark a needed unit the player cannot attack with the gear. Once it can be attacked, mark it with the sword, whatever the quest wants.
- Keep that sword to the one unit that turned, by its GUID. Every hostile mob of a kind in sight can turn friendly for a while (creatures 2168 and 2169, Deck, 2026-12-19), and the rest keep their own icon.
- Mark an unsure kind with the quest "!".
- Keep the icons in Blizzard's own colors.
- Skip players, game objects and the dead.
- Hide the sword and the pouch on a mob someone outside the group tagged. Keep the gear and the "!".
- Mark a mob only a party member needs with the same icon at 50% opacity. The shape says what to do, the strength says who it is for.
- Show only the player's own need when both need it.
- Give it its own checkbox, on by default.
- Say one line in chat the first time the player's own loot shows that a kind of mob drops an item a quest wants, behind "Show Chat Alerts".
- Say nothing for a drop the seed already holds.
- Never post quest progress in chat.
- Add the quest and its count to the tooltip of a mob that drops an ordinary item, where the game's tooltip names no quest.
  - Match the game's own lines exactly, or add none. Hand the game's function (`ProcessLineData`) the same line types, the game's quest title and its objective text.
  - Place them under the creature type and above the threat line, where the game's are. Read from its lines on creature 2165 (Deck, 2026-12-28).
  - Draw an open objective in white and a finished one in gray, and list only the ones the mob counts for. The game does so on creatures 2165 and 2183 (Deck, 2026-12-28).
  - Leave out a quest the tooltip names already, and one the player failed.
  - Add none in a group yet. The game names each member there, and how is still to be read.
  - Add none in a dungeon, where the game hides which mob it is.
- Ship the drop list on for everyone, the third exception kit decision 0021 names. It is for the mobs the client's tooltip does not name.
- Share no drops. Two saves had learned no creature to send, in 199 Deck sessions with sharing on (2026-12-21). Bring it back when a save holds drops worth sending.
- Give no switch per kind of mark.

## How it reads a need

- Read the unit's tooltip data with `C_TooltipInfo.GetUnit`.
- Count an objective line with `completed` false as a need.
- Count an unfinished line under another player's `QuestPlayer` line as a party member's need.
- Count nothing for a quest the player failed, in the tooltip or the drop list, until it is taken again. Blizzard's tracker shows "Failed" in place of its objectives (`Blizzard_ObjectiveTracker/Blizzard_QuestObjectiveTracker.lua`, `UpdateSingle`).
- Take its kind from the player's own copy of the quest, finished objectives too. Mark it unsure when the client knows nothing of the quest.
- Leave out a party member's ordinary-item drops. The client lists nobody for them.
- Read shown plates again when a party member's quest log or the group changes.
- Take the kind from the quest's unfinished objectives in `C_QuestLog.GetQuestObjectives`, by the `QuestTitle` line's `id`.
- Keep only the objectives that need the same count as the tooltip line (`numRequired`).
- Call the kind unsure when those objectives differ in kind.
- Map `monster` to kill, `item` to loot, and `object` and `event` to use.
- Add mobs that drop an ordinary item the quest still lacks, by creature ID from `Data/QuestDrops.lua`. The client's tooltip names some of them itself (quest 384, creature 1125) and not others (quest 555, creature 2408, 169 reads, build 71346). What decides it is in docs/dev.md.
- Ship only the rows the client leaves out. The list still holds more than those. The client's cache shows which can go ([dev.md](dev.md)).
- Learn a new quest's drops from the player's own loot ([data.md](data.md)).
- Leave out items that drop almost everywhere, such as cloth.
- Leave the drops out for a unit the player cannot attack, such as a friendly quest giver on the list. Only its tooltip counts.
- Leave out items a vendor sells without a limited supply. The shipped list names each one a quest asks for or a mob drops (175). Refreshing Spring Water is sold by 151 vendors and drops from 247 kinds of mob, 43 of them at 5% or more (cmangos classic-db z2815).
  - Nothing the client gives tells a sold item from a drop. `C_Item.GetItemInfo` has a sell price only, the tooltip's one price line is the sell price, and no API takes an item ID without an open vendor (Blizzard source, 1.60.1, 71427).
  - The closest rule from an item's facts (white, never binds, stacks, food, drink or trade goods) catches 42 of 57 vendor-sold quest items and 120 of 2,503 others (cmangos z2815). No better one was found in 542 reads of items at loot and at vendors (Deck, 2026-12).
  - Keep marking what only a limited supply carries, since it runs out. 18 quest items, such as Peacebloom and Felcloth.
- Show loot when a mob is needed for both a kill and a drop: it must die to be looted.
- Fall back to `C_QuestLog.UnitIsRelatedToActiveQuest` when a field is hidden. Its kind is unsure.
- Count a hidden answer as no.
- Read on plate add, on target change, and once a frame after a change a mark depends on.
- Read the drops again a second after an objective finishes on a quest still short of another item, since the bags can catch up after the count (Deck, 2026-12-12).
- Read only the target again for a quest count that only moved. A mark depends on which quests are held, which objectives are finished, whether a quest failed, which drops are short, the group, a party member's quests and the options.
- Read one unit again when its hostility, rank or name changes, since a mob can turn into another.
- Read one tooltip for each kind of mob, by creature ID, name and whether the player can attack it. Forget every answer when a change a mark depends on comes, and at a loading screen. 81% of 16,342 logged reads were of a kind already read since the last quest change (Deck, 2026-12).
- Keep no answer read while the client hides the ID or the name, and none that rests on the game's yes or no.
- Look up the quests with known drops by ID each time the log's length changes and it lists fewer quests than it counts. The log lists none under a collapsed header. Ask then and not at the loading screen, where a first login found none of six new quests and a later one all (Deck, 2026-12-24).
- Read every mark again on each quest event in a group with party marks on, since only the tooltips tell what a member needs. The same while the log holds a quest it does not list, under a header collapsed since login.

## Blizzard's form

- The target frame's own quest icon sits at the portrait's bottom (`Blizzard_UnitFrame/Mainline/TargetFrame.xml`, `QuestIcon`). It shows for quest bosses only.
- Forever's plates show no quest mark.
- The icons are the soft-target cursor atlases: `Crosshair_Attack_32`, `Crosshair_pickup_32`, `Crosshair_interact_32` and `Crosshair_Quest_32`.
- The level box sits 5 off the health bar (`Blizzard_NamePlates/Camelot/Blizzard_NamePlateLevelFrame.xml`).

## Departs from Blizzard

- A quest mark on every needed unit's plate and target frame.
  - Blizzard's way: the target frame's `QuestIcon`, for quest bosses only. Forever's plates show no quest mark.
  - Ours: a mark left of the plate's health bar and left of the target frame's name bar, the plate's sized and placed by the Deck measurements under "What it does" (2026-12-12 and 2026-12-13, builds 71346 and 71427), the target's matched to it (2026-12-18).
  - Why: Forever marks no quest units itself, so a player tells them apart only by reading each tooltip.
  - Return when Forever's plates or target frame mark quest units themselves.
- An icon per kind (kill, loot, use, unsure), in the level box's place on the left.
  - Blizzard's way: one quest icon, whatever the quest wants.
  - Ours: the soft-target cursor atlases, in Blizzard's colors.
  - Why: one icon can't say whether to kill, loot or use.
  - Return when Blizzard marks what a quest wants of a unit.
