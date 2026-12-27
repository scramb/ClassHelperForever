<p align="center"><img src="Media/logo.png" width="160" alt="ShamanHelper logo"></p>

# ShamanHelper

A small addon for shamans in **WoW Forever**, focused on Enhancement, with procs from all three talent trees.

In WoW Forever, auras, cooldowns and player stats are hidden from addons in combat ("secret values"). ShamanHelper
still shows everything that matters by using Blizzard's `AuraContainer` and status bars that the game fills itself –
the addon's Lua never compares those values.

The addon follows your client's language: English by default, German on German clients.

## Elements

| Element | What it shows |
|---|---|
| **Maelstrom** | Icon with a 5-segment stack bar and the remaining duration; glows at 5 stacks |
| **Shield** | Lightning/Water/Earth Shield with its charges; a red "SHIELD!" warning when it's missing |
| **Freecast** | Clearcasting from *Elemental Focus*: a glowing icon with the remaining duration while your next damage spell costs no mana |
| **Flame Shock** | Remaining duration on your target; "FLAME SHOCK MISSING" warning in combat |
| **Cooldowns** | Stormstrike and shocks with a cooldown swipe; also Rage of the Farseer, Lightning Mastery, Nature's Swiftness, Riptide and Mana Tide Totem when you know them |
| **Procs** | A row of talent buffs from all three trees, each shown only while it's active: Flurry (with charges), Stormstrike's buff, Rage of the Farseer, Lightning Mastery, Elemental Devastation, Nature's Swiftness and Riptide on your target. The Enhancement procs are on by default; switch the others on in `/sh` |
| **Weapon imbue** | A reminder when your main or off hand isn't imbued (or the imbue is about to run out) – checked out of combat |

Spell IDs the addon doesn't know yet are learned automatically by name, out of combat.

## Installation

Download the latest `ShamanHelper-vX.Y.Z.zip` from the [releases page](https://github.com/scramb/ShamanHelper/releases),
unzip it into `World of Warcraft\_forever_\Interface\AddOns\` (this creates the `ShamanHelper` folder) and restart
the game.

## Options

`/sh` opens the options window: position (X/Y offset from the screen center) and scale of every element, which
cooldowns and procs to show, and the minimap button. Click **Move** to drag the elements with the mouse and **Lock**
to fix them in place; closing the window locks them as well.

## Commands

| Command | What it does |
|---|---|
| `/sh` | Open the options window |
| `/sh move` | Unlock or lock the elements for dragging |
| `/sh minimap` | Minimap button on/off |
| `/sh scan` | List your buffs and your debuffs on the target, with spell IDs |
| `/sh status` | Build status of the elements and the known spell IDs |
| `/sh rebuild` | Rebuild the elements |
| `/sh reset` | Reset all positions |
| `/sh debug` | Debug output on/off (log in `ShamanHelperDB.log`) |

## Releases

Releases are built automatically by [release-please](https://github.com/googleapis/release-please) from
[Conventional Commits](https://www.conventionalcommits.org/) on `main`:

- `fix: …` → patch version (0.5.0 → 0.5.1)
- `feat: …` → minor version (0.5.0 → 0.6.0); before 1.0.0 a breaking change (`feat!: …`) also only bumps the minor version
- `docs:`, `chore:`, `ci:` … → no release

release-please keeps a release PR open that bumps the version (`ShamanHelper.toc`, `version.txt`) and updates
`CHANGELOG.md`. Merging it creates the GitHub release with the addon zip.

## Notes

- WoW Forever ships its own swing timer (`Blizzard_SwingTimer`), so ShamanHelper doesn't add one.

## License

[MIT](LICENSE)
