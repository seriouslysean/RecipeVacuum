# Changelog

## v0.1.0-beta.12 (2026-12-29)

### Added

- At a vendor, recipes you know now have a green check, and recipes in your bags or bank a yellow one
- Vendors who only come for an event, like the Feast of Winter Veil, now show its name. Once it's over they turn gray, and Map Pin leaves them out
- When you see a profession book at a vendor, like Expert Cookbook, its rank in the list now shows where to buy it

## v0.1.0-beta.11 (2026-12-27)

### Changed

- You and your friends all need this version to share finds. It can't swap finds with beta 10 or older
- The finds your friends shared with you are cleared once. They come back when you're online with friends who have this version too. Your own finds stay
- If the last version you played with is older than beta 9, your own finds start over. To keep them, log in once with beta 10 before you install this one
- All your characters now share the same options. The first one you log in with after updating sets them for the rest
- A recipe that asks for a reputation you don't have yet now counts as Unavailable, and its details say which one

### Added

- Keep one character's options its own, with Character Specific Settings in Options
- When a recipe has several places, Map Pin's list now shows the city or zone of each, so you can pick one near you
- A recipe's tooltip now says Limited stock under a vendor who only carries a few, so you know it may be sold out

### Fixed

- After a game update, the recipe list could take about two seconds to show the first time you opened a profession. That work now happens shortly after you log in
- After a long auction house search, the game could stutter each time you bought or looked at an item. Now it does so less
- If you only saw a quest when you handed it in, its recipe could show as the other faction's, and friends got no place for it. Both are now right
- If a trainer's list changed just after you opened it, a recipe could be missed. It's now recorded
- A recipe you saw for the first time just before logging out could be forgotten. It's now kept
- Spell books, like a warlock's grimoires, no longer count as recipes

## v0.1.0-beta.10 (2026-12-19)

### Added

- Pin the neutral auction house for cross faction recipes
- Show the auction house for a tradable recipe with no known source

### Changed

- New characters start on Friends, with Self Found in the options
- Show one drop line, from the creature to Several or Many, in the closest place it was seen
- Remove the Unknown line and the trainer's skill need from tooltips

### Fixed

- Show a quest's name, not its number
- Show the quest giver on Map Pin

## v0.1.0-beta.9 (2026-12-15)

### Added

- Show the Blackwater Auction House for a tradable recipe only the other faction sells

### Changed

- Simplify sharing to one setting
- Shorten the stutter at trainers who teach many recipes you've learned
- Remove cost to focus on availability

### Fixed

- Record trainers whose only rank you already know
- Keep a trainer's finds when you close the window early
- Record recipes in your bags that load slowly
- Show the recipe list after switching professions quickly
- Announce a recipe roll once
- Keep Chat Alerts available with Track Personal Finds off

## v0.1.0-beta.8 (2026-12-14)

### Added

- Announce in chat when another player has a newer Recipe Vacuum than yours

### Changed

- Optimize sending finds to friends
- Shorten the stutter at trainers for professions you haven't learned

### Fixed

- Share only the NPC locations and factions you've seen yourself

## v0.1.0-beta.7 (2026-12-12)

### Changed

- Choose chat alerts in one Chat Alerts option, with None to turn them off
- Reword the option tooltips
- Rewrite the description
- Open the Professions window faster
- Open and close the recipe panel's sections faster
- Remove `/recipevacuum show`, which the recipe panel's button replaces

### Fixed

- Say nothing at a trainer or vendor when a friend's finds already list its recipes
- Accept friends' finds of recipes only the other faction can learn
- Keep a sync going when a player logs out partway through
- Show the recipe panel button's border on hover
- Match the recipe panel button's size and spacing to the link button

## v0.1.0-beta.6 (2026-12-09)

### Added

- Show and hide the recipe panel by the button beside the profession window's link button
- Filter the recipe panel by reach, source and Already Known, with a reset
- Show learned recipes with a check when Already Known is ticked
- List each profession rank not reached, with its requirements and sources

### Changed

- Reword the chat lines for a linked profession and a whisper
- Rename Export Recipe Sources to Copy Recipe Sources
- Keep a smaller log
- Rewrite the description in Jig's words

### Fixed

- List a drop once when one player loots and another rolls
- Count every source friends' finds add, whatever the profession
- Name a quest's NPC in its chat lines, and its title only when nothing better can be shown
- Scroll Map Pin's list of places when it is too long for the screen
- Make none of the recipe panel's frames under the profession window in combat, where the Gamepad UI shows a blocked-action message for one
- Close an open list with B, in combat and when focus leaves
- Back up saved entries that cannot be read and start again, and say so in chat
- Leave saved entries from a newer version unchanged, and say so in chat

## v0.1.0-beta.5 (2026-12-01)

### Fixed

- Ask again for shared finds that arrive incomplete
- Send shared finds one message at a time
- Keep a long sync going past 64 replies

## v0.1.0-beta.4 (2026-12-01)

### Added

- Announce sources shared by friends
- Announce a dungeon's sources once its creatures are named
- Log sharing in both directions

### Changed

- Show creature names in your own language
- Show chat alerts in any chat tab with System Messages
- Redraw the addon icon

### Fixed

- Record a recipe won on a roll in a dungeon
- Name dungeon creatures after you leave
- Keep the gamepad's row when the mouse hovers another
- Keep the list's scroll bar when every recipe fits
- Fix an error reading a trainer's learned recipes
- Reach the list by gamepad with every heading closed
- Keep a recipe's sources in its tooltip

## v0.1.0-beta.3 (2026-11-30)

### Added

- Show the unlearned count on the discovery bar
- Fill the discovery bar as recipes are learned
- Add an addon icon and an addon menu entry
- Scroll the list and the details with the right stick
- Glow with the profession window on gamepad focus

### Changed

- Build only the list rows in view
- Drop the recipe total from the discovery bar
- Match the profession window's edges, buttons and backgrounds

### Fixed

- Return to the last recipe when re-entering the list by gamepad
- Stop the list scrolling under a resting mouse

## v0.1.0-beta.2 (2026-11-30)

### Changed

- Explain the beta install in the README

## v0.1.0-beta.1 (2026-11-30)

First beta

### Added

- List unlearned recipes beside the profession window
- Show each recipe's sources once found
- Add Map Pin to mark a source on the map
- Share finds with party, guild and friends
- Add Share My Finds to turn sharing off account-wide
- Add chat alerts for new sources
- Add Alert Me About to choose your alerts
- Link Map Pin's chat line to the pin
- Add per-character options
- Log play data for bug reports
