# Recipe Vacuum

A WoW Forever addon. It records where recipes come from (trainer, vendor, quest or drop) and works out which recipes a character hasn't learned. It writes nothing into Blizzard's profession window; the player-facing list is a panel of its own (docs/design.md, "Gamepad"). First module of Jig Boltgrip's Toolkit.

Client: WoW Forever 1.60.1 (Interface 16001; measured on builds 71037 to 71139), the modern client with Forever's `Camelot` overrides. Blizzard's UI source for this client: [Gethe/wow-ui-source, `forever` branch](https://github.com/Gethe/wow-ui-source/tree/forever).

## Toolkit

This is a module of Jig Boltgrip's Toolkit.

- Follow the toolkit's [rules](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/rules.md).
- Meet its [quality bar](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/rules.md#part-4-quality-bar) before a release.
- Add only this module's own rules below.
- Never change `Libs/JigBoltgripToolkit` here, and change it in the toolkit repository.

Check.

- Run only the specs that cover your change while you work.
- Leave `scripts/check`, which runs everything CI runs, to the push, whose hook runs it once.
- Turn the hook on once per clone with `git config core.hooksPath .githooks`, unless the machine's own pre-push hook already runs `scripts/check`.
- Never skip the hook.
- Run `scripts/check` by hand only where no hook runs it.
- Copy a build into the game with `scripts/deploy-deck` or `scripts/deploy-mac`, never a link.
- Give a new script its bit with `git update-index --chmod=+x`.

Build.

- Find Blizzard's form for a job first, from its source.
- Get a measured reason and the maintainer's approval before a departure, and record it in `docs/design.md`, "Departs from Blizzard".
- Check mouse and keyboard and gamepad in game before a release.
- Read saved data and the game's data before stating a game fact or asking for one.
- Put decisions in the toolkit's [docs/decisions](https://github.com/seriouslysean/JigBoltgripToolkit/tree/main/docs/decisions).

Write.

- Write short imperative lines with one idea each in plain, everyday words.
- State the fact and cut filler, history and inline reasons.
- Never join clauses with a colon or semicolon.
- Keep exact names and numbers.
- Write only what was asked.
- Say why or a measurement in a comment, never history.

Answer.

- Restate a missed point in one line and wait for a yes.
- Answer why, or what something means, with the effect seen in game and one example.
- Write the rule the first time a correction costs a round.

Test in game.

- Write steps for one module at a time.
- Give each step one named action.
- Use buttons and menu actions only.
- Never ask to press every one of something.
- Ask for no Reload UI or settings change unless it is the test.

Skills are in the toolkit repository, cloned beside the module, at `.claude/skills/<name>/SKILL.md`.

- Load `module-build` before building or changing a feature or a pattern.
- Load `module-review` after every committed batch, and before every release and Deck copy.
- Load `module-profile` to debug, profile or measure in game.
  - Read the module's records and logs first.
  - Ask only what no file, log or test can answer.
  - Ask one question per run.
- Load `client-audit` on every client update, and when Gethe's `forever` branch moves.

## Rules

The short form of the shared standards, as they apply here.

- Build on Blizzard's frames and look: its templates, atlases, fonts, colors, global strings, enums and APIs. Copy a Blizzard value only when no API exposes it, and mark the copy with the file it came from.
- Patterns follow Blizzard's own code, which needs no citation; nothing names another addon as a source (toolkit decision 0086). Nothing custom without a real need.
- Keep it simple and in one place (DRY). Data lives in tables, not in branches.
- Fast: no per-row or per-rebuild work that can be cached. Non-recipe loot costs one item-class check.
- Quiet: no chat output except the voiced lines in `docs/voice.md`, all turned off and limited by Chat Alerts (`docs/design.md`, "Chat alerts").
- Never write into Blizzard's frames, lists, menus or panels, and open none of its windows except the world map through Map Pin: it taints Blizzard's gamepad navigation and secure code (docs/design.md, "Gamepad"). Reading Blizzard's state through post-hooks is fine.
- Name every path, and every number used twice, copied from Blizzard or measured, at the top of the file; a one-off layout offset may stay inline.
- Works in every client language: identify things by ID, never by matching English text. Names are for display only. Where the game gives no ID, say so in a comment and list it under known gaps.
- Sit nicely with other addons: hooks that read Blizzard's state run after its code (`hooksecurefunc`), and the only globals are the saved variables, slash commands and names the game looks up (see `.luacheckrc`).
- Comments say only what the code cannot: why, a measured number with its build and device, or a trap; never what or history. Explanations go in `docs/`, pointed to at most once a function.
- Write docs and comments imperatively in one voice: no third person, no attributions or quotes of who decided (toolkit decision 0081).

## Layout

| File | What it does |
|---|---|
| `Core.lua` | Saved data, schema number, the oldest save still read, ordered migrations, the log's start |
| `Data/Seed.lua` | Seed data read from the game client; generated, never edited by hand |
| `tools/seed.lua` | Generates `Data/Seed.lua` from the item scan (repository only) |
| `Voice.lua` | Every chat line the addon says, with the voice rules |
| `Sources.lua` | Source types, lookups across data layers, tooltips, marks, linking recipe items; the rank band arithmetic (`ns.NextBand`, `ns.BandCap`), a rank spell's seeded line and band (`ns.SeededRank`) and a child line's parent (`ns.EffectiveLine`); whether a recipe item's reputation is met (`ns.ReputationMet`) |
| `Events.lua` | The seasonal event a vendor comes with: which one and whether it is over, from the calendar, and its name (`ns.SourceEvent`) |
| `Record.lua` | Records trainers, vendors, loot and quest rewards |
| `Heard.lua` | Recipes come across without a source: chat links, nearby loot, shown professions |
| `Finds.lua` | What the toolkit's share sends and reads: an own find as text, a friend's text checked and added to the shared layer; the export; and the count of sources new to the player, said at the next transition |
| `Unlearned.lua` | Which recipes the character hasn't learned, and those it has while Already Known is ticked (`ns.GetUnlearnedRecipes`), the panel's flat list in skill-up order (`ns.GetListedRecipes`) and rank bands (`ns.BandOf`, the rank line, its cap and its spells: `ns.RankLine`, `ns.RankCap`, `ns.RankSpells`); no UI |
| `Ranks.lua` | Profession ranks: sources from trainers, book use and quest turn-ins, and the ranks not reached, with the reached ones too while Already Known is ticked, shaped as rows for the list (`ns.BandRanks`) |
| `RecipePanel.lua` | Map pins for sources (`ns.ShowOnMap`) and the details' source rows (`ns.SourceRows`) |
| `Navigation.lua` | The gamepad's way through the panel, one object made with it (`panel.Nav`): the jumps between list and details, what the cursor may enter, the right stick's scroll frame, the focus glow and hints; and the mixin for every frame of ours the cursor can stop on |
| `List.lua` | The list on its frame (`panel.List`): the window of frames kept only near the view, the row and heading mixins, the filter arrow's boxes (`ns.LIST_FILTERS`, saved by `ns.SetListFilter`), the recipes' filters and layout in rank bands, each band's rank row first, the scroll frame the details share, and `ns.layout`, the measures the files lay out from |
| `Details.lua` | The chosen recipe's or rank's details on their frame (`panel.Details`): the made item, reagents, background and the sources; and Map Pin's buttons and list of places (`details.Pins`), on the dropped list the filter arrow shares (`ns.OpenDropList`) |
| `Panel.lua` | The unlearned recipes panel beside the Professions window, made on the crafting page's first draw: follows its search and filters, shows the discovery bar and its filter arrow (`panel.Filters`) and the empty list's reason, rebuilds only when its content changes; closes by its X; its toggle right of the window's link button shows and hides it, kept per character; holds the hooks and events that run before the panel exists |
| `Settings.lua` | Options page and player commands |
| `Gather.lua` | Working build only: keeps what only building the addon needs of each visit apart from the finds, in `devFinds` (docs/data.md, "Gathered") |
| `LayoutViews.lua` | Working build only: records each named view of the layout once per session |
| `Art/Icon.tga` | The module's logo, the TOC's `IconTexture` for the AddOns list and the addon menu; the panel's portrait is the stock `INV_Gizmo_01` (`PORTRAIT_ICON` in `Panel.lua`) |
| `Locales/enUS.lua` | Player text, keyed by its English words (AceLocale) |
| `tools/layout-diff.lua` | Prints Blizzard's profession window against our panel from the working build's layout records (repository only) |
| `Troubleshooting.lua` | Working build only: development commands, probes, the log's questions and its working handlers (`ns.workingEvents`) |
| `Libs/JigBoltgripToolkit` | The toolkit's core (shared page, `/boltgrip`, copy window, log views) and `Work.lua`, which loads into this addon's namespace as `ns.toolkit` (commands, help, voice, options rows and the log's lines), and `Share.lua`, the sharing transport |

## Docs

Reference material lives in `docs/`; code comments stay short and point there.

| Doc | Holds |
|---|---|
| [README.md](README.md) | What a player does with it: the project page |
| [docs/design.md](docs/design.md) | This addon's rules and choices, each with its test or measurement; known gaps; what is not seen in game |
| [docs/data.md](docs/data.md) | Saved data and what friends are sent |
| [docs/sharing-chain.md](docs/sharing-chain.md) | How finds are to travel between players and be labelled, and which part is built |
| [docs/voice.md](docs/voice.md) | The chat voice: rules, sources, delivery |
| [docs/dev.md](docs/dev.md) | Setup, checks, the working build, tools, seeding, release |
| [docs/media/](docs/media/) | The page images: two initial images, mouse and gamepad, then what the addon does (toolkit rules, "Repository") |
| [Toolkit docs/decisions/](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/decisions/README.md) | Every choice, Recipe Vacuum's included, one file each with dates, cited reasons, versions and tests; add Recipe Vacuum's there |

The push runs `scripts/check` (docs/dev.md, "Checks").
