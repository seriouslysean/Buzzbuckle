# Design

## What it does

- Mark a unit the player's own active quests still need.
- Show a small gear left of its nameplate.
- Show the same gear on the target portrait's ring, top left.
- Mark kill, loot and use targets alike with one plain gear.
- Skip players, game objects and the dead.
- Mark only the player's own needs. Party needs come later.
- Say nothing in chat.

## How it reads a need

- Read the unit's tooltip data with `C_TooltipInfo.GetUnit`.
- Count an objective line with `completed` false as a need.
- Skip lines under a `QuestPlayer` line for another player.
- Fall back to `C_QuestLog.UnitIsRelatedToActiveQuest` when a field is hidden.
- Count a hidden answer as no.
- Read on plate add, on target change, and once a frame after a quest change.
- Keep no per-creature cache until a measured pull asks for one.

## Blizzard's form

- The target frame's own quest icon sits at the portrait's bottom (`Blizzard_UnitFrame/Mainline/TargetFrame.xml`, `QuestIcon`). It shows for quest bosses only.
- Forever's plates show no quest mark.
- The gear is `Interface\WorldMap\GEAR_64GREY`, the toolkit's message icon.

## Departs from Blizzard

- A quest mark on every needed unit's plate and portrait. Blizzard marks none on Forever.
- Approved 2026-12-09 ("Plate + target frame"). Size and place are pending in-game measurement.

## Open, to settle in game

- Gear size and gap on the plate and the portrait. Both are set by eye.
- Top left or bottom left on the portrait. A bottom-left build goes on its own branch.
- Which tooltip fields are hidden in combat and in instances.
- Whether loot and use objectives can be told from kill.
