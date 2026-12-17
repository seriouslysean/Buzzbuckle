# Design

## What it does

- Mark a unit the player's own active quests still need.
- Show a small icon left of its nameplate's health bar.
- Give every plate icon the area of a square 1.2 times the level number (`NamePlateSetupOptions.levelFontHeight`), 12 at the usual plate size. A narrow icon is taller, up to 14. At equal height the pouch looked too small (2026-12-13).
- Put each icon's visual weight, not its edges, on the level box's middle.
- Size each icon by its drawn part and not its square (`ART`, measured from the art). Asked 2026-12-12 ("consider any margin or padding on the images to equalize them properly").
- Keep each icon's own shape. Never stretch one.
- Leave the pouch's rough edge. Blizzard painted a bright highlight around its rim, one texel wide, and it breaks up when the game shrinks the art. Shipping cleaned copies and drawing four soft copies were both turned down (2026-12-13).
- Mirror the level box's gap on the right, border to border. Keep the gap inside the mark: a hidden elite or raid icon collapses, and an offset from it is lost (Deck, 2026-12-12).
- Stand left of the elite, rare and raid icons when one shows ("we need to pad more when an elite frame is there", 2026-12-12).
- Keep the same visible gap beside an elite or rare icon (`ELITE_GAP`). It measured 10 px there and 8 at the level box (Deck, 2026-12-13).
- Show the same icon on the target portrait's ring, top left.
- Give each place its own checkbox under "Enable Buzzbuckle", both on by default. Read nothing for a place that is off.
- Mark kill with the attack sword.
- Mark loot with the loot bag.
- Mark use with the interact gear.
- Mark a needed unit the player cannot attack with the gear. Once it can be attacked, mark it with the sword, whatever the quest wants ("we need to see the interact icon, then the kill icon", 2026-12-12).
- Mark an unsure kind with the quest "!".
- Keep the icons in Blizzard's own colors.
- Skip players, game objects and the dead.
- Hide the sword and the pouch on a mob someone outside the group tagged. Keep the gear and the "!" ("Another tagged mob prevents all looting in forever, classic rules", 2026-12-13).
- Mark a mob only a party member needs with the same icon at 50% opacity. The shape says what to do, the strength says who it is for. Approved 2026-12-13.
- Show only the player's own need when both need it.
- Give it its own checkbox, on by default.
- Say one line in chat the first time the player's own loot shows that a kind of mob drops an item a quest wants, behind "Show Chat Alerts". Approved 2026-12-12 ("New quest drops").
- Say nothing for a drop the seed already holds.
- Offer Friends and Self Found under "Track Drops From", Friends by default. Approved 2026-12-13.
- Send the player's own finds and keep friends' finds at both levels. The level only sets what shows (kit decision 0126, "I think we always share", 2026-12-14).
- Say one line in chat for each batch of drops others sent that are new here, behind "Show Chat Alerts". Approved 2026-12-13.
- Never post quest progress in chat ("I hate that", 2026-12-13).
- Ship the drop list on for everyone, at Self Found too, the third exception kit decision 0021 names. It is for the mobs the client's tooltip does not name ("the drop list is a necessary evil", 2026-12-13).
- Give no switch per kind of mark. Decided 2026-12-12 ("No, keep it small").

## How it reads a need

- Read the unit's tooltip data with `C_TooltipInfo.GetUnit`.
- Count an objective line with `completed` false as a need.
- Count an unfinished line under another player's `QuestPlayer` line as a party member's need.
- Take its kind from the player's own copy of the quest, finished objectives too. Mark it unsure when the client knows nothing of the quest.
- Leave out a party member's ordinary-item drops. The client lists nobody for them.
- Read shown plates again when a party member's quest log or the group changes.
- Take the kind from the quest's unfinished objectives in `C_QuestLog.GetQuestObjectives`, by the `QuestTitle` line's `id`.
- Keep only the objectives that need the same count as the tooltip line (`numRequired`).
- Call the kind unsure when those objectives differ in kind.
- Map `monster` to kill, `item` to loot, and `object` and `event` to use.
- Add mobs that drop an ordinary item the quest still lacks, by creature ID from `Data/QuestDrops.lua`. The client's tooltip names some of them itself (quest 384, creature 1125) and not others (quest 555, creature 2408, 169 reads, build 71346). What decides it is in docs/dev.md.
- Ship only the rows the client leaves out. The list still holds more than those. The working log's `list check` and `ask ahead` lines show which can go ("I want to only ship the absolute minimal data we need and nothing more", 2026-12-14).
- Learn the rest from the player's own loot, the new quests above all ([data.md](data.md)). Approved 2026-12-11 ("learning while you play").
- Leave out items that drop almost everywhere, such as cloth.
- Leave out items a vendor sells without a limited supply. The seed lists the ones quests ask for (33), and each vendor the player opens adds its goods. Refreshing Spring Water is sold by 151 vendors and drops from 247 kinds of mob, 43 of them at 5% or more (cmangos classic-db z2815).
  - Nothing the client gives tells a sold item from a drop. `C_Item.GetItemInfo` has a sell price only, the tooltip's one price line is the sell price, and no API takes an item ID without an open vendor (Blizzard source, 1.60.1, 71427).
  - The closest rule from an item's facts (white, never binds, stacks, food, drink or trade goods) catches 42 of 57 vendor-sold quest items and 120 of 2,503 others (cmangos z2815). The working build logs `item facts` at loot and at vendors, to test for a better one.
  - Keep marking what only a limited supply carries, since it runs out. 18 quest items, such as Peacebloom and Felcloth.
- Show loot when a mob is needed for both a kill and a drop: it must die to be looted. Approved 2026-12-11 ("Bag only").
- Fall back to `C_QuestLog.UnitIsRelatedToActiveQuest` when a field is hidden. Its kind is unsure.
- Keep a plate's last readable answer while the plate holds the same unit, and show it while the game's yes or no says yes. A restriction hides the unit's GUID as well, so the plate is the only key. The target with no plate keeps its own until the target changes. Asked 2026-12-15 ("wouldn't that also mean we get data initially and could retain it", and "you still get the true false").
- Count a hidden answer as no.
- Read on plate add, on target change, and once a frame after a quest change.
- Read one unit again when its hostility, rank or name changes, since a mob can turn into another.
- Keep no per-creature cache until a measured pull asks for one.

## Blizzard's form

- The target frame's own quest icon sits at the portrait's bottom (`Blizzard_UnitFrame/Mainline/TargetFrame.xml`, `QuestIcon`). It shows for quest bosses only.
- Forever's plates show no quest mark.
- The icons are the soft-target cursor atlases: `Crosshair_Attack_32`, `Crosshair_pickup_32`, `Crosshair_interact_32` and `Crosshair_Quest_32`.
- The level box sits 5 off the health bar (`Blizzard_NamePlates/Camelot/Blizzard_NamePlateLevelFrame.xml`).

## Departs from Blizzard

- A quest mark on every needed unit's plate and portrait. Blizzard marks none on Forever.
- Approved 2026-12-09 ("Plate + target frame"). Size and place are pending in-game measurement.
- An icon per kind, in the level box's place on the left. Approved 2026-12-11 ("we're going to use blizzard icons. We need to use their colors").
