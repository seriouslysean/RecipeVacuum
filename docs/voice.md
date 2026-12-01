# Voice

The addon's voiced lines show the Vacuum at work. Each starts "Boltgrip's Recipe Vacuum whirs and rattles."

| Line | Said when | Alert level |
|---|---|---|
| "Extraction complete! 8 sources siphoned from Stephen Ryback!" | A vendor, trainer, quest or loot window, or a group roll, recorded new sources | Sources |
| "Extraction complete! 8 sources siphoned from Stephen Ryback! 2 entries traced!" | The same, when recipes only seen before now have their first source | Sources |
| "Extraction complete! 1 source siphoned in The Deadmines!" (also with "entries traced") | The same, when no giver may be shown: an unnamed creature or object, a group roll, a drop inside a dungeon | Sources |
| "Signal received! 3 sources siphoned from friends!" | Other players' finds, merged from any number of peers and batches, brought sources the player's own finds do not hold, for recipes of the character's professions; said at the next transition | Sources |
| "Signal received! 3 sources siphoned from friends! 1 entry traced!" | The same, when recipes only seen before now have the first source the player can see | Sources |
| "Analysis complete! 3 sources identified in The Deadmines!" | A dungeon hides its creatures' names, so its drop lines say the dungeon; once the player is outside and every unnamed creature from it has been asked for by ID to the end (named, fallen back to its fight's name, or out of asks), the sources those lines counted whose creature a lookup named. One line a dungeon, by instance ID; said at the first transition after; none when nothing was named; a return before it is said adds to it | Sources |
| "2 recipes seen at the auction house!" (bags, bank, guild bank, trade, mail) | That window closes on recipes first met while it was open | Sightings |
| "14 recipes seen in a linked profession!" | Another player's profession, linked or a guild member's, was read; said at the next transition | Sightings |
| "3 recipes heard in public chat!" (from your group, from your guild, in whispers, nearby) | Recipes were linked in chat; said at the next transition: a window closing, a new zone, a loading screen, a change to the group | Everything |
| "Coordinates locked! Stephen Ryback triangulated in Stormwind City! [Map Pin Location] deployed!" | A press sets a map pin; the link is the game's own and sets the pin again from chat | any |
| "Hostiles detected! Refusing to triangulate under fire!" | Once a session, when combat starts on a recipe whose Map Pin greys out | any |

A shared source counts once it is new to the shared layer and the player's own layer has no same source (the same dungeon drop said with or without its creature is one, as the list shows it), and only when the recipe it teaches is already known; one that only refreshes a shared source (a later time, a name) does not. A drop everyone in the group saw for themselves says nothing.

Show Chat Alerts turns every one of them off. The lines said at the next transition keep their counts only until it, in memory: with alerts off the transition drops them, and a reload loses them. A line never says "Unknown": a source with no name is said by its place. A dungeon whose lookups have not ended by a transition waits for a later one.

## In and from

A line says "from" a giver (a creature, NPC, object, container, quest, fishing, or friends) and "in" a place (a zone, a subzone or a dungeon), as Blizzard's own strings do: `TALENT_GRANTED_BY_ITEM` ("Learned from %s.") for who gave it, `CONTENT_TRACKING_BOSS_DROP_MINIMAL_FORMAT` ("Boss Drop: %s in %s") and `BIND_ZONE_DISPLAY` ("You are bound in %s.") for where (the Forever client's enUS global strings). The line is chosen by which kind of value fills the slot, never by its text (`Announce`, `Record.lua`).

| Line | Giver | Place |
|---|---|---|
| Extraction complete! (`intake`, `intakeLocated`, `intakeLocatedOne`) | "siphoned from %s" | "siphoned in %s" (`intakeIn`, `intakeInLocated`, `intakeInLocatedOne`) |
| Signal received! (`shared` and its traced forms) | "siphoned from friends" | never a place |
| Analysis complete! (`identified`) | never a giver: no creature name is in it | "identified in %s", the dungeon |
| Coordinates locked! (`pinned`, `pinnedPlace`) | "%s triangulated in %s" | "%s triangulated!", no preposition |
| The seen and heard lines | none | fixed text: "at the auction house", "in the mail", "from your group" |

Every line is in `Voice.lua`; a new or changed line goes there, never inline in code. The rules and the delivery are the toolkit's, in the library repository's `docs/standards.md` ("Voice"); this page holds what is the Vacuum's own.

## Rules

1. The shape is the toolkit's: the noise, then the report.
2. Facts stay exact: real counts, names and places. The announcement counts the recipes that gained that source on this visit, and says "sources": "recipes" alone read as all the source has (a trainer showing five rows, one of them new from her; Deck, 2026-11-29), and "new recipes" read as recipes learned (three models asked apart, 2026-11-29). The tail counts those that had no source before, as "entries traced": a first source, never a claim that a recipe's sources are all known.
3. Development lines (watch, log, scan, perf) are checkout-only and plain, not voiced.

Settings labels and tooltips are not in this voice: they follow Blizzard's wording.

## Plain text

The level choices speak to the player directly, so they are plain: short sentences, everyday words, one idea each, warm, as a friendly game explains itself. A single gnomish touch is welcome (the choices give the scanner's range), never a second in the same text. The verb for what the addon does with a recipe is "tracks". The choices' sentences are the toolkit's (`SourceChoices`; Recipe Vacuum passes "recipes" and "recipes people link in chat").

## Where the voice comes from

Read real in-game gnome text before writing a line, and model on it without copying it.

| Source | Line |
|---|---|
| Homing Robot OOX-17/TN ([Rescue OOX-17/TN!](https://warcraft.wiki.gg/wiki/Rescue_OOX-17/TN!)) | "Flight systems online! CLUCK! Engaging rockets for transport to Booty Bay!" |
| Same | "Threat analyzed! Activating combat plan beta! CLUCK!" |
| Mobile Alert System ([wiki](https://warcraft.wiki.gg/wiki/Mobile_Alert_System)) | "Internalizing subward transport! Defense units inbound!" |
| Tinkmaster Overspark ([wiki](https://warcraft.wiki.gg/wiki/Tinkmaster_Overspark)) | "Our scanners report you are a certified gnomish engineer!" |
| Gnome engineering trainers | "Access secret gnome engineering schemata!" |

## Delivery

`toolkit:Say(ns.module, line, ...)` prints a voiced line (the entry's noise, then its report formatted with the arguments, or `reportOne` for a first argument of 1) and `toolkit:Print(text)` a plain one, both through the toolkit library, which owns the mark, the prefix and the colors. The Vacuum's name takes the Druid class color (`NewModule`, `Core.lua`).

At a transition the held lines are said in this order: the heard and linked-profession lines, then each dungeon's "Analysis complete!", first dropped first, then "Signal received!" (`SayHeard`, `Heard.lua`).

The development readout "Analysis complete! … traced to their recipe items" (`scanDone`, working build only) shares the first words but is plain, not voiced.

When standing out and matching the game pull in different directions, match the game.
