# Voice

Voiced lines show the Vacuum at work. Each opens "Boltgrip's Recipe Vacuum whirs and rattles."

| Line | Said when | Alert level |
|---|---|---|
| "Extraction complete! 8 sources siphoned from Stephen Ryback!" | A vendor, trainer, quest, loot window or group roll recorded new sources | Sources |
| "Extraction complete! 8 sources siphoned from Stephen Ryback! 2 entries traced!" | The same, and recipes only seen before got their first source | Sources |
| "Extraction complete! 1 source siphoned in The Deadmines!" (also with "entries traced") | The same, with no giver to show: an unnamed creature or object, a group roll, a dungeon drop | Sources |
| "Signal received! 3 sources siphoned from friends!" | Peers' finds, merged across peers and batches, brought sources the player's own finds lack, for the character's professions; at the next transition | Sources |
| "Signal received! 3 sources siphoned from friends! 1 entry traced!" | The same, and recipes only seen before got their first visible source | Sources |
| "Analysis complete! 3 sources identified in The Deadmines!" | Outside, once every unnamed creature of a dungeon is asked to the end (named, fallen back to its fight's name, or out of asks): the sources its drop lines counted whose creature a lookup named; at the next transition | Sources |
| "2 recipes seen at the auction house!" (bags, bank, guild bank, trade, mail) | That window closes on recipes first met while it was open | Sightings |
| "14 recipes seen in a linked profession!" | Another player's profession, linked or a guild member's, was read; at the next transition | Sightings |
| "3 recipes heard in public chat!" (from your group, from your guild, in whispers, nearby) | Recipes were linked in chat; at the next transition | Everything |
| "Coordinates locked! Stephen Ryback triangulated in Stormwind City! [Map Pin Location] deployed!" | A press sets a map pin; the link is the game's own and sets the pin again from chat | any |
| "Hostiles detected! Refusing to triangulate under fire!" | Once a session, when combat starts on a recipe whose Map Pin greys out | any |

## Counting

- A shared source counts when it is new to the shared layer and the own layer has no same source.
- A dungeon drop with or without its creature is one source, as the list shows it.
- A shared source counts only for a recipe already known.
- A refresh of a shared source (later time, a name) does not count.
- A drop everyone in the group saw for themselves says nothing.
- "Analysis complete!": one line a dungeon, by instance ID; none when nothing was named; a return before it is said adds to it.

## When lines are said

- Show Chat Alerts turns every line off.
- Next-transition lines hold their counts in memory only: alerts off drops them at the transition; a reload loses them.
- A transition: a window closing, a new zone, a loading screen, a change to the group.
- A dungeon whose lookups have not ended waits for a later transition.
- Never say "Unknown": say a nameless source by its place.

## In and from

Say "from" a giver and "in" a place, as Blizzard's strings do (Forever enUS global strings):

- Giver (creature, NPC, object, container, quest, fishing, friends): `TALENT_GRANTED_BY_ITEM` ("Learned from %s.").
- Place (zone, subzone, dungeon): `CONTENT_TRACKING_BOSS_DROP_MINIMAL_FORMAT` ("Boss Drop: %s in %s"), `BIND_ZONE_DISPLAY` ("You are bound in %s.").
- Choose the line by which kind of value fills the slot, never by its text (`Announce`, `Record.lua`).

| Line | Giver | Place |
|---|---|---|
| Extraction complete! (`intake`, `intakeLocated`, `intakeLocatedOne`) | "siphoned from %s" | "siphoned in %s" (`intakeIn`, `intakeInLocated`, `intakeInLocatedOne`) |
| Signal received! (`shared` and its traced forms) | "siphoned from friends" | never a place |
| Analysis complete! (`identified`) | never a giver: no creature name in it | "identified in %s", the dungeon |
| Coordinates locked! (`pinned`, `pinnedPlace`) | "%s triangulated in %s" | "%s triangulated!", no preposition |
| Seen and heard lines | none | fixed text: "at the auction house", "in the mail", "from your group" |

- Put every line in `Voice.lua`, never inline in code.
- Rules and delivery are the toolkit's (`docs/standards.md`, "Voice"); this page holds the Vacuum's own.

## Rules

1. The shape is the toolkit's: the noise, then the report.
2. Facts stay exact: real counts, names and places. Count the recipes that gained that source this visit, and say "sources": "recipes" read as all the source has (a trainer showing five rows, one new; Deck, 2026-11-29); "new recipes" read as recipes learned (2026-11-29). The tail counts recipes with no source before, as "entries traced": a first source, never a claim that all sources are known.
3. Development lines (watch, log, scan, perf) are checkout-only and plain, not voiced.

- Settings labels and tooltips are not in this voice: follow Blizzard's wording.
- When standing out and matching the game pull apart, match the game.

## Plain text

- The level choices speak to the player directly: short sentences, everyday words, one idea each, warm.
- One gnomish touch is welcome (the choices give the scanner's range), never a second in the same text.
- The verb for what the addon does with a recipe is "tracks".
- The choices' sentences are the toolkit's (`SourceChoices`); pass "recipes" and "recipes people link in chat".

## Where the voice comes from

Read real in-game gnome text before writing a line; model on it, never copy it.

| Source | Line |
|---|---|
| Homing Robot OOX-17/TN ([Rescue OOX-17/TN!](https://warcraft.wiki.gg/wiki/Rescue_OOX-17/TN!)) | "Flight systems online! CLUCK! Engaging rockets for transport to Booty Bay!" |
| Same | "Threat analyzed! Activating combat plan beta! CLUCK!" |
| Mobile Alert System ([wiki](https://warcraft.wiki.gg/wiki/Mobile_Alert_System)) | "Internalizing subward transport! Defense units inbound!" |
| Tinkmaster Overspark ([wiki](https://warcraft.wiki.gg/wiki/Tinkmaster_Overspark)) | "Our scanners report you are a certified gnomish engineer!" |
| Gnome engineering trainers | "Access secret gnome engineering schemata!" |

## Delivery

- `toolkit:Say(ns.module, line, ...)` prints a voiced line: the entry's noise, then its report with the arguments, or `reportOne` when the first argument is 1.
- `toolkit:Print(text)` prints a plain line.
- The toolkit owns the mark, the prefix and the colors.
- The Vacuum's name takes the Druid class color (`NewModule`, `Core.lua`).
- Order at a transition (`SayHeard`, `Heard.lua`): heard and linked-profession lines, then each dungeon's "Analysis complete!" (first dropped first), then "Signal received!".
- The working-build readout "Analysis complete! … traced to their recipe items" (`scanDone`) shares the first words but is plain, not voiced.
