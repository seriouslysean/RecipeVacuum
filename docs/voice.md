# Voice

Voiced lines show the Vacuum at work. Each opens "Boltgrip's Recipe Vacuum whirs and rattles."

## Lines

Every line lives in `Voice.lua`. Its alert level follows it in parentheses.

- "Extraction complete! 8 sources siphoned from Stephen Ryback!": a vendor, trainer, quest, loot window or roll gave sources not yet on the list (Sources).
- "... siphoned in The Deadmines!": the same with no giver to show (Sources).
- "Signal received! 3 sources siphoned from friends!": peers' finds added sources to the shared layer, at the next transition (Sources).
- "Analysis complete! 3 sources identified in The Deadmines!": outside, once a dungeon's unnamed creatures are asked to the end, the sources a lookup named (Sources).
- "2 recipes seen at the auction house!" (bags, bank, guild bank, trade, mail): that window closes on recipes first met in it (Sightings).
- "14 recipes read from another crafter!": another player's profession was read (Sightings).
- "3 recipes heard in public chat!" (group, guild, nearby): recipes linked in chat (Everything).
- "3 recipes whispered to you!": recipes linked in a whisper (Everything).
- "Coordinates locked! Stephen Ryback triangulated in Stormwind City! [Map Pin Location] deployed!": a press set a map pin (any level).
- "Hostile contact detected! Refusing to triangulate under fire!": once a session, combat greyed out Map Pin (any level).
- "Malfunction detected! Memory banks unreadable! Your recipe finds have been reset!", after the noise "sputters and grinds": once, at the login that finds a saved file that is not a table or is from before beta 9, and starts it fresh (always; Chat Alerts does not turn it off).
- "Mismatch detected! Memory banks tuned to a newer model! Upgrade to resume storing finds!", after the noise "clicks rapidly": at each login while the saved file is from a newer version (always; Chat Alerts does not turn it off).
- "Newer model detected! Upgrade available!", after the noise "clicks rapidly": once a session, at the next transition after a shared find recorded by a newer release (always; Chat Alerts does not turn it off). Only released versions compare, so a working build neither says it nor sets it off.
- Add "N recipes traced!" to an "Extraction complete!" line, or "N entries traced!" to a "Signal received!" line, when recipes only seen before got their first source.

## Counting

- Count an own find only when the list did not show it yet. A source already listed from a friend is saved and shared without a line.
- Count a shared source when new to the shared layer, whatever its recipe's profession and whether the own layer holds it too.
- Count a drop with or without its creature, in a dungeon or a zone, as one source, in either layer and in a roll.
- Count nothing for a refreshed shared source or a drop everyone saw.
- Say one "Analysis complete!" a dungeon, by instance ID, and none when nothing was named.

## When lines are said

- Hold next-transition counts in memory only: alerts off drops them, and a reload loses them.
- Order at a transition: heard and linked lines, then each dungeon's "Analysis complete!", then "Signal received!" (`SayHeard`, `Heard.lua`).
- Never say "Unknown": say a nameless source by its place.

## In and from

Say "from" a giver and "in" a place, as Blizzard's strings do: `TALENT_GRANTED_BY_ITEM` ("Learned from %s."), `CONTENT_TRACKING_BOSS_DROP_MINIMAL_FORMAT` ("Boss Drop: %s in %s").

- Giver: creature, NPC, object, container, fishing, friends.
- Say a quest's sources by the first that can be shown: its NPC, the item that starts it, the dungeon when its NPC's name cannot be shown there (said "in"), its title.
- Name a quest's pinned NPC in Map Pin's line, and its title when no NPC name can be shown.
- Place: zone, subzone, dungeon.
- Choose the line by the kind of value in the slot, never by its text (`Announce`, `Record.lua`).
- "Signal received!" never names a place, and "Analysis complete!" never a giver.

## Rules

1. Follow the toolkit's shape: the noise, then the report (kit standards, "Voice").
2. Keep facts exact. Count the recipes that gained a source this visit and say "sources": "recipes" read as all the source has (Deck, 2026-11-29). Say "recipes traced" or "entries traced" for a first source, never a claim that all are known.
3. Keep development lines (watch, log, scan, perf) plain and checkout-only.

- Follow Blizzard's wording in settings labels and tooltips.
- When standing out and matching the game pull apart, match the game.
- In the level choices use short everyday sentences, one gnomish touch at most, with the verb "tracks".

## Where the voice comes from

Read real gnome text before writing a line. Model on it, never copy it:

- Homing Robot OOX-17/TN ([Rescue OOX-17/TN!](https://warcraft.wiki.gg/wiki/Rescue_OOX-17/TN!)): "Threat analyzed! Activating combat plan beta! CLUCK!"
- Mobile Alert System ([wiki](https://warcraft.wiki.gg/wiki/Mobile_Alert_System)): "Internalizing subward transport! Defense units inbound!"
- Tinkmaster Overspark ([wiki](https://warcraft.wiki.gg/wiki/Tinkmaster_Overspark)): "Our scanners report you are a certified gnomish engineer!"
