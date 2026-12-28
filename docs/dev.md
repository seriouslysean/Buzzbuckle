# Development

## Setup

- Copy a build into the game with `scripts/deploy-deck` or `scripts/deploy-mac`, from any checkout or worktree. Never link one.

## Checks

- `scripts/check` runs the toolkit's shared module check. CI runs the same.
- A pre-push hook in the machine's own git config runs it at each push. Run it by hand first where there is none.
- `tests/drops_spec.lua` loads the addon's real files on the kit's stand-in client. Each spec names the bug or contract it guards.

## Steam Deck

- `scripts/deploy-deck` runs the checks and copies the working build to the Deck's `AddOns` folder over SSH, stamped with the copy's time and commit.

## Development commands

- `/buzzbuckle help` lists them. A tagged build has none.
- `/boltgrip log` shows each addon's lines from this session, `log all` adds the saved ones, and `log clear` empties both but for this session's first line. The log is written at `/reload` or logout.

## Working build

- Only a checkout or a test copy loads `Troubleshooting.lua`. A tagged build leaves it out.
- A beta writes the `target mark` and `drop learned` lines too, and a release only the kit's own (toolkit `docs/rules.md`, "Working build").
- Each question a trace answers is named at the top of `Troubleshooting.lua`.

## Quest drops

Regenerate `Data/QuestDrops.lua` with `tools/quest_drops.py`. Never edit it by hand.

1. Download the input its docstring names, cmangos classic-db commit 28ef625. Never commit it.
2. Run `tools/quest_drops.py <classicdb.sql.gz>`. Add `--allow-changes` when rows are meant to change.

## Which rows the game covers

The client names a mob for a quest item in two cases. They explain all 57 named pairs checked, and why quest 555's turtles are silent (build 71346, 2026-12-14).
They also gave the right answer for quest 4161 before it was taken. The client named none of its 18 listed mobs, and stayed silent on a Webwood Lurker in play (build 71427, 2026-12-14).

- The mob's own record lists the item.
- The quest's objective for the item lists extra entries. Quest 384 has four, one for each kind of crag boar. What the entries name is not known.

Three other places do not name the quest of an ordinary item. Do not log them again (Deck log, builds 71346 and 71427, 2026-12-14).

- `GetNumQuestItemDrops` gave 0 in all 235 answers.
- `C_Container.GetContainerItemQuestInfo` named a quest only for an item that starts one. The item's tooltip had no quest line.
- `GetLootSlotInfo` gave no quest for such an item.

Each quest objective reports one of five kinds: item, monster, log, event or object (14,648 objective reads, Deck and Mac, builds 71346 to 71542, 2026-12-12 to 2026-12-18). `KINDS` in `Marks.lua` maps them, and log falls to unsure.

Keep the answers in `CLIENT_NAMES` and `NO_QUEST` in `tools/quest_drops.py`.

- Eleven more items have entries for at least some of their mobs. No game answer for them is seen yet.
- On a client update, empty both sets, regenerate and deploy before the sweep. It asks only for what the list holds.

Read both from the client's cache, with no need to have the quest.

1. Press Read beside All Quest Drops in a working build's options. It asks 60 first. Press it again for the rest when chat says to, about 8 minutes.
2. Close the game. It saves the cache as it closes.
3. Count a mob or quest only when the cache holds its record. No record is no answer, not a silent mob.
4. Read `Cache/WDB/enUS/questcache.wdb` and `creaturecache.wdb` in the game's `_forever_` folder.
