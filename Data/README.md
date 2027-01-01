# Class data

One file per class. `Locale.lua` creates `ns.classes`; each file fills `ns.classes[CLASS]`.

| Field | Meaning |
|---|---|
| `specs`, `trees` | The three talent trees: English name (translated in `Locale.lua`) and trait node group ID |
| `defaultSpec` | Used until a talent point is spent |
| `groups` | Auras by key: `unit`, aura `filter` and the spell IDs of all ranks. `name` is the English spell name. `label` replaces the client's spell name when a group holds different spells. `cast` lists the spells that apply the aura when their IDs differ from the aura's |
| `stacks` | Stack bar. `max` = full; `charges` = counts down, so it never glows |
| `buff` | Warning when your own buff is missing. `bar` = `"time"` or `"charges"`; `combat` = only warn in combat |
| `free` | The big glowing proc icon with its `text` |
| `dots` | Bars for debuffs on the target. `quiet` = no "missing" warning |
| `procs` | Icons shown only while the aura is up. `charges` = segments for the charges |
| `cooldowns` | `spells` = lists of ranks (lowest first); the first spell you know is shown |
| `imbue` | Reminder texts for weapon imbues or poisons, from level `minLevel`; `label` renames the element |

`specs` in an entry lists the trees (1–3) it's switched on for by default. Players can switch debuffs, procs and
cooldowns on or off per spec; `stacks`, `buff` and `free` take the one entry for the current spec.

## Sources

- Talents, spells and spec trees: [talentsforever.com](https://talentsforever.com), licensed under
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The IDs were selected and rearranged for this addon.
- Aura, target and cooldown checks: client tables of build 1.60.1.71619 from [wago.tools](https://wago.tools).
