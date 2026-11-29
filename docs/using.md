# Using Recipe Vacuum

Recipe Vacuum tracks where recipes come from and which ones you don't know yet. It leaves Blizzard's profession window alone, so controller navigation and other windows keep working; a panel of its own beside the window lists the recipes you have found and not yet learned, by rank, with a discovery bar and each recipe's details and sources.

It tracks a recipe once you have come across it, and fills in where it comes from as you learn more. Recipe sources are recorded from the trainers, vendors, quests and loot you see. How far it listens beyond that is a choice under Settings → AddOns → Jig Boltgrip's Toolkit → Recipe Vacuum:

On a new install, a character is asked the first time it opens a profession, and is on Self Found until then. A new character on an account that already has options starts from those and is not asked.

- **Solo Self Found**: only what this character has found or seen. Finds from before characters were told apart count for every character you had then; a character made later starts with none.
- **Self Found**: only what you have found yourself, on any of your characters. A recipe linked in chat counts as seen, without where it comes from. Nothing is taken in from other players.
- **Friends** (the default): also what your party, raid, guild and friends who use Recipe Vacuum find.

On a profession's rank bar, a mark appears when the next rank has a known place; clicking it sets a map pin. **Show Chat Alerts** turns the chat lines on or off, and **Alert Me About** sets how much is said: Sources for recipes with a new source, Sightings to add recipes seen in your bags, banks, mail, trades and the auction house, Everything to add recipes linked in chat. Map Pin's line ends in a link that sets the pin again; with **Open Map With Pin** off, the press only sets the pin.

## Sharing

**Share My Finds** (on by default) sends what you find to your party, guild and friends who use Recipe Vacuum; turn it off to keep your finds to yourself.

What sharing shows them that the game does not: that your characters are one player (your finds carry one ID for the whole account), and, for a drop or a fishing find, where you stood and when. With Share My Finds off, neither is sent.

## Commands

`/recipevacuum help` (or `/boltgrip recipevacuum help`) lists the commands in chat. Player commands also appear in the options page's Commands section.

To contribute discoveries collected while playing alone, type `/recipevacuum export` (or press Run next to it in the options), copy the selected text, and send it to the maintainer as a JSON file. The export contains firsthand observations across the account.

## Reporting a problem

Recipe Vacuum logs data while you play that can be sent with any bug reports to help fix any issues. It is in `WTF\Account\<account>\SavedVariables\RecipeVacuum.lua`, in the game's Forever folder, written when you log out or reload. Your characters are numbered in it, not named; the text of a game error can still hold another player's name.

- A friend testing a beta: send the file to whoever gave you the addon, on Discord or by text.
- Everyone else: attach it to an [issue](https://github.com/seriouslysean/RecipeVacuum/issues).
