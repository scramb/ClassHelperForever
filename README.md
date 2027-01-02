<p align="center"><img src="https://raw.githubusercontent.com/scramb/ClassHelperForever/main/Media/logo.png" width="160" alt="Class Helper Forever logo"></p>

# Class Helper Forever

Stacks, missing buffs, procs, debuffs and cooldowns for **all nine classes and every spec** in **WoW Forever**.
It grew out of ShamanHelper, which it replaces.

In WoW Forever, auras, cooldowns and player stats are hidden from addons in combat ("secret values"). Class Helper
still shows what matters by using Blizzard's `AuraContainer` and status bars that the game fills itself – the addon's
Lua never compares those values.

The addon follows your talents: the tree with the most points decides what is shown. It also follows your client's
language: English by default, German on German clients.

This is the first release for all classes, and most of them have only been tested offline so far. Please report what is
missing or wrong.

## Elements

| Element | What it shows |
|---|---|
| **Stacks** | Icon with a segmented stack bar and the remaining duration; glows at full stacks |
| **Buff** | Your own important buff (seal, shield, armor, shout …); a red warning when it's missing |
| **Free** | The proc that matters most, as a big glowing icon |
| **Debuffs** | Remaining duration of your debuffs on the target; a "missing" warning in combat |
| **Cooldowns** | The spec's cooldowns with a swipe, for the spells you know |
| **Procs** | A row of buffs, each shown only while it's active |
| **Weapon imbue** | Shamans and rogues: a reminder when a weapon has no imbue or poison – checked out of combat |

| Class | Stacks | Buff | Free |
|---|---|---|---|
| **Druid** | Balance: Eclipse<br>Feral Combat: Lacerate<br>Restoration: – | Mark of the Wild | Clearcasting |
| **Hunter** | Beast Mastery: –<br>Marksmanship: Sniper Shot<br>Survival: – | Aspect | Beast Mastery: Deadly Aspects<br>Marksmanship: Rapid Killing<br>Survival: Expose Prey |
| **Mage** | Arcane: Arcane Blast<br>Fire: Heating Up<br>Frost: Winter's Chill | Armor | Arcane: Clearcasting<br>Fire: Clearcasting<br>Frost: Fingers of Frost |
| **Paladin** | Holy: –<br>Protection: Reckoning<br>Retribution: Vengeance | Holy: Blessing<br>Protection: Seal<br>Retribution: Seal | Holy: Infusion of Light<br>Protection: –<br>Retribution: – |
| **Priest** | Discipline: –<br>Holy: –<br>Shadow: Shadow Weaving | Inner Fire | Discipline: Inner Focus<br>Holy: Searing Light<br>Shadow: Spirit Tap |
| **Rogue** | Deadly Poison | Slice and Dice | Assassination: Remorseless<br>Combat: Remorseless<br>Subtlety: Boot Knife |
| **Shaman** | Maelstrom Weapon | Shield | Clearcasting |
| **Warlock** | – | Armor | Affliction: Shadow Trance<br>Demonology: Decimation<br>Destruction: Shadow Trance |
| **Warrior** | Arms: Sweeping Strikes<br>Fury: Flurry<br>Protection: Sunder Armor | Battle Shout | Arms: Bloodthrill<br>Fury: Enrage<br>Protection: – |

A dash means that spec has nothing that fits the element. Which debuffs, procs and cooldowns are on by default depends
on the spec; `/ch` lets you switch every one of them on or off per spec.

## Installation

Install it with the CurseForge app, or download the latest zip from the
[releases page](https://github.com/scramb/ClassHelperForever/releases), unzip it into
`World of Warcraft\_forever_\Interface\AddOns\` (this creates the `ClassHelperForever` folder) and restart the game.

**Coming from ShamanHelper?** Leave it installed for the first login: Class Helper takes over your positions and
choices and switches ShamanHelper off. After that you can delete it.

## Options

`/ch` opens the options window. It's dressed for your class: the talent artwork of your spec, your class's crest and
colors, and an ornate frame of its own for every class.

- **Spec:** follow your talents automatically, or pick a fixed spec.
- **Elements:** switch each one on or off and set its position (X/Y offset from the screen center) and scale.
- **Cooldowns, debuffs and procs:** click a spell icon to show or hide it; the tooltip tells you what it does.
- **Move** unlocks the elements so you can drag them with the mouse, **Lock** fixes them in place. Closing the window
  locks them as well.

Positions are saved per class, everything else you switch on or off per spec.

## Commands

| Command | What it does |
|---|---|
| `/ch` (or `/classhelper`, `/sh`) | Open the options window |
| `/ch move` | Unlock or lock the elements for dragging |
| `/ch minimap` | Minimap button on/off |
| `/ch scan` | List your buffs and your debuffs on the target, with spell IDs |
| `/ch status` | Build status of the elements and the known spell IDs |
| `/ch rebuild` | Rebuild the elements |
| `/ch reset` | Reset all positions |
| `/ch debug` | Debug output on/off (log in `ClassHelperForeverDB.log`) |

Something missing or wrong for your class? Open an
[issue](https://github.com/scramb/ClassHelperForever/issues) with the output of `/ch status` and `/ch scan`.

## Development

`Data/<Class>.lua` says what each spec shows ([format and sources](https://github.com/scramb/ClassHelperForever/blob/main/Data/README.md)), `ClassHelperForever.lua` draws it.
The offline tests load the addon for every class, spec and language: `cd tests && npm ci && npm test`.

Releases are built by [release-please](https://github.com/googleapis/release-please) from
[Conventional Commits](https://www.conventionalcommits.org/) on `main`: `fix:` bumps the patch version, `feat:` the
minor version. Merging its release PR creates the GitHub release and its tag. Every `v*` tag is
tested and uploaded to CurseForge, as long as it matches the version in the `.toc`. That needs the
secret `CF_API_KEY` and the variable `CURSEFORGE_PROJECT_ID`.

## Credits

Talent and spell data from [talentsforever.com](https://talentsforever.com)
([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)), checked against client data from
[wago.tools](https://wago.tools).

## License

[MIT](https://github.com/scramb/ClassHelperForever/blob/main/LICENSE)
