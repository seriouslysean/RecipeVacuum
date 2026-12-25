# The sharing chain

Only a player's own finds are sent, and nothing is passed on.

- Built: each player's texts are saved apart by the player's ID ([data.md](data.md), "Sharing"). Nothing on screen changes.
- Not built: the labels on screen, Trusted, passing on, and fixes that travel.
- A text says neither when a find was seen nor in which game or addon version, so what below needs a time or a version needs a new `format`.

## The goal

- Label every find by how near the person who saw it is to the player.
- Move a find up as more people see it, until it is Trusted.
- Pass a find on once it is Trusted.
- Never turn another player's find into the player's own.
- Keep false data from being passed on.
- Let a player see when a find came from someone they do not know.

## The labels

Nearest first. The label is where a find starts. Trusted is where it climbs to.

| Label | Who saw it |
|---|---|
| Firsthand | The player, on their own visit |
| Friend | The player's friend, who told the player |
| Friend's friend | A friend of the player's friend, passed on by the player's friend |
| Known | A guild or group member who is not the player's friend, who told the player |
| Stranger | Anyone further away, passed on by someone else |

- Give a find no label when what its sender is to the player is not known. Hold it as Unknown, below Stranger, until a new report or the player's own visit replaces it.

## The rules

- Take every client as honest. No one falsifies addon data.
- Send the player's own finds always.
- Let every new person who saw it move a find up, from any label.
- Make a find Trusted once two different people saw it, whatever their labels. Start at two, and settle the number from real counts.
- Pass on another player's find only once it is Trusted.
- Show one Friend's report as Friend. It is not Trusted, and not Firsthand.
- Keep the starting label on a Trusted find, so a Stranger's find still shows as one.
- Never hide or remove a find because people missed it. Show when it was last seen.
- Keep Trusted below Firsthand. Only the player's own visit makes a find Firsthand.
- Let the nearer label win where two reports differ.
- Send the addon version that recorded a find with the find. Let a release reject a bad version.

## One find down a line of friends

A saw it, and enough others did for it to be Trusted. The table gives the label A's report starts with.

| Player | Label |
|---|---|
| A | Firsthand |
| B | Friend |
| C | Friend's friend |
| D, E | Stranger |

- C holds it as Stranger where C is only B's guildmate.

## Proposed, not decided

- Count the people who saw it, never the people who passed it on.
- Count one person once, by whatever route their report came. A repeat replaces their last report.
- Count the player's own visit as one of them, and pass on the other people's reports too.
- Count Unknown as nobody.
- Work Trusted out from the saved texts every time. Never save it or send it, so a rejected report moves a find down by itself.
- Ignore the player's own find when it comes back to the player.
- Never pass on an Unknown find.
- Approve only that a source gives a recipe. Keep each price with the person who saw it.
- Save each person's report apart, with what they saw, when, the game build, the addon version and an ID that never changes. The account's ID can change (`Libs/JigBoltgripToolkit/Share.lua`, `Share:Load`).
- Send a fix or a "not there" report the way a find travels, even when the find no longer has enough people.
- Let a person's newer report replace their own older one everywhere.
- Stop passing a find on after one newer "not there" report. Keep showing it.
- Keep the "not there" report, so an old copy cannot undo it. Pass the find on again after a newer sighting.
- Make a "not there" report only at a vendor whose window was open and whose whole list was read.
- Never take a vendor who is not standing there as gone. The Gizelton Caravan's robots in Desolace (NPCs 12245 and 12246) come and go.
- Count a "not there" report only when nobody has seen the recipe there since the last big patch. Stock can change from visit to visit, and a sighting wins over a miss in the same game version.
- Take nothing from a trainer's filters or a missed drop.
- Ask for one new sighting after a patch that raises the Interface version before passing a find on again.
- Keep the newer Interface version over the nearer label where two reports differ.
- Save the label when a report arrives. The game lists only the friends online, and a saved find holds no name.
- Keep every person's report for now. Set a limit once saves show a need, and drop rejected and oldest reports first.
- Send who saw it, when, the game version and the addon version with a passed-on find. Leave out class, race, level and skills.
- Save the witness apart from the sender once passing on starts. Until then they are the same person.
- Build passing on switched off.

## Changed, sometimes there, or gone

Proposed, not decided.

- Changed. The same source is seen again with another value. Take the newer game version's value. A price one tenth lower can be a discount.
- Sometimes there. The game gives a vendor item's stock as a number or as unlimited, and nothing about the next visit. A recipe seen again after a whole read without it comes and goes, and keeps when it was last missing (`missed`).
- Missing from a vendor. Nobody has seen it since the last big patch, and someone has read the whole list without it since then. Stop passing it on and keep showing it.
- NPC gone. The game has no call that says an NPC still exists. Show the game version it was last seen in, stop passing it on, and never remove it.
- Recipe gone. Ask the client for the item and the recipe. Drop the find when it has neither.

## Limits

- A find only one person ever sees is never Trusted, and stops at the people they told. Most drops are like this.
- One player with two accounts, or with two devices, counts as two people.
- A bug every copy has passes any number. Only the addon version removes it.
- Nothing removes a wrong find today except a later text with another value for the same field.
