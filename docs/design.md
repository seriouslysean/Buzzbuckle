# Design

## What it does

- Mark a unit the player's own active quests still need.
- Show a tiny shape left of its nameplate.
- Show the same shape on the target portrait's ring, top left.
- Mark kill with a red triangle.
- Mark loot with a light blue square.
- Mark use with a gold circle.
- Mark an unsure kind with a white diamond.
- Edge each shape with a darker stroke of its own color, like the plate's level box.
- Skip players, game objects and the dead.
- Mark only the player's own needs. Party needs come later.
- Say nothing in chat.

## How it reads a need

- Read the unit's tooltip data with `C_TooltipInfo.GetUnit`.
- Count an objective line with `completed` false as a need.
- Skip lines under a `QuestPlayer` line for another player.
- Take the kind from the quest's unfinished objectives in `C_QuestLog.GetQuestObjectives`, by the `QuestTitle` line's `id`.
- Call the kind unsure when those objectives differ in kind.
- Map `monster` to kill, `item` to loot, and `object` and `event` to use.
- Fall back to `C_QuestLog.UnitIsRelatedToActiveQuest` when a field is hidden. Its kind is unsure.
- Count a hidden answer as no.
- Read on plate add, on target change, and once a frame after a quest change.
- Keep no per-creature cache until a measured pull asks for one.

## Blizzard's form

- The target frame's own quest icon sits at the portrait's bottom (`Blizzard_UnitFrame/Mainline/TargetFrame.xml`, `QuestIcon`). It shows for quest bosses only.
- Forever's plates show no quest mark.
- The circle is `Interface\CharacterFrame\TempPortraitAlphaMask`, Blizzard's round mask.
- Red is the hostile color. Gold is the quest color.

## Departs from Blizzard

- A quest mark on every needed unit's plate and portrait. Blizzard marks none on Forever.
- Approved 2026-12-09 ("Plate + target frame"). Size and place are pending in-game measurement.
- A shape and color per kind, not a Blizzard icon. Approved 2026-12-11 ("shape + color, and we can keep them small and unobtrusive").
