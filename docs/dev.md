# Development

## Setup

- Turn on the pre-push hook once per clone: `git config core.hooksPath .githooks`.
- Link a worktree, never the main clone, into the client's `AddOns` folder as `Buzzbuckle`, and `/reload` after each change.
- In a linked worktree also run `git config core.fileMode false`. The launcher changes file modes through the link.

## Checks

- `scripts/check` runs the toolkit's shared module check. The pre-push hook and CI run the same.
- `tests/share_spec.lua` loads the addon's real files on the kit's stand-in client. Each spec names the bug or contract it guards.

## Steam Deck

- `scripts/deploy-deck` runs the checks and copies the working build to the Deck's `AddOns` folder over SSH, stamped with the copy's time and commit.
- Run it from a folder named `Buzzbuckle`. The copy takes the folder's name.

## Development commands

- `/buzzbuckle help` lists them. A tagged build has none.
- `/boltgrip log` shows each addon's run, `log all` every addon's lines, and `log clear` empties them. The log is written at `/reload` or logout.

## Working build

- `Troubleshooting.lua` sits in a debug block, and so do the traces in `Drops.lua` and `Marks.lua`. A checkout runs all of it.
- A tagged build is a tester build (toolkit `docs/rules.md`, "Tester build"). It keeps the `target mark`, `drop unsure` and `forbidden plate` lines (`module.testerKeep`, `module.testerWatch`) and the kit's `state` line.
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
