<p align="center"><img src="Media/logo.png" width="160" alt="ShamanHelper-Logo"></p>

# ShamanHelper

Ein kleines Addon für Verstärker-Schamanen in **WoW Forever**.

In WoW Forever sind Auren, Cooldowns und Spielerwerte im Kampf für Addons gesperrt („secret values“). ShamanHelper
zeigt trotzdem alles Wichtige an, indem es Blizzards `AuraContainer` und StatusBars nutzt, die das Spiel selbst
füllt – Lua vergleicht dabei nichts.

## Anzeigen

| Element | Was es zeigt |
|---|---|
| **Maelstrom** | Icon mit 5-teiliger Stapelleiste und Restdauer; leuchtet bei 5 Stapeln |
| **Schild** | Blitzschlag-/Wasser-/Erdschild mit Ladungen; rote Warnung „SCHILD!“, wenn er fehlt |
| **Freecast** | Freizaubern (Clearcasting durch *Elementarfokus*): leuchtendes Icon mit Restdauer, solange der nächste Schadenszauber kein Mana kostet |
| **Flammenschock** | Restdauer auf dem Ziel; Warnung „FLAMMENSCHOCK FEHLT“ im Kampf |
| **Cooldowns** | Sturmschlag und Schocks mit Cooldown-Swipe; außerdem Rage of the Farseer, Lightning Mastery, Nature's Swiftness, Riptide und Mana Tide Totem, sofern du sie kennst |
| **Procs** | Eine Leiste mit Talent-Buffs aus allen drei Bäumen, jeder nur sichtbar, solange er aktiv ist: Flurry (mit Ladungen), Sturmschlag-Buff, Rage of the Farseer, Lightning Mastery, Elemental Devastation, Nature's Swiftness und Riptide auf dem Ziel. Standardmäßig an sind die Verstärker-Procs, die anderen schaltest du in `/sh` dazu |
| **Waffenverzauberung** | Hinweis, wenn Haupt- oder Nebenhand nicht (mehr lange) verzaubert ist – wird außerhalb des Kampfs geprüft |

Unbekannte Spell-IDs lernt das Addon außerhalb des Kampfs automatisch über den Namen dazu.

## Installation

Die neueste `ShamanHelper-vX.Y.Z.zip` von der [Releases-Seite](https://github.com/scramb/ShamanHelper/releases)
laden, nach `World of Warcraft\_forever_\Interface\AddOns\` entpacken (es entsteht der Ordner `ShamanHelper`) und das
Spiel neu starten.

## Releases

Releases baut [release-please](https://github.com/googleapis/release-please) automatisch aus
[Conventional Commits](https://www.conventionalcommits.org/de/) auf `main`:

- `fix: …` → Patch-Version (0.3.1 → 0.3.2)
- `feat: …` → Minor-Version (0.3.1 → 0.4.0); vor 1.0.0 zählt auch ein Breaking Change (`feat!: …`) nur als Minor-Version
- `docs:`, `chore:`, `ci:` … → kein Release

release-please hält dafür einen Release-PR offen, der Version (`ShamanHelper.toc`, `version.txt`) und `CHANGELOG.md`
nachführt. Wird er gemergt, entsteht das GitHub-Release samt Addon-ZIP.

## Befehle

| Befehl | Wirkung |
|---|---|
| `/sh` | Einstellungen öffnen (Position, Größe, Cooldowns, Minimap-Button); Elemente lassen sich dann mit der Maus ziehen |
| `/sh move` | Elemente verschiebbar machen |
| `/sh minimap` | Minimap-Button an/aus |
| `/sh scan` | Eigene Buffs und Debuffs auf dem Ziel samt Spell-IDs auflisten |
| `/sh status` | Bau-Status der Elemente und bekannte Spell-IDs |
| `/sh rebuild` | Elemente neu aufbauen |
| `/sh reset` | Positionen zurücksetzen |
| `/sh debug` | Debug-Ausgaben an/aus (Log in `ShamanHelperDB.log`) |

## Hinweise

- Einen Swing-Timer bringt WoW Forever selbst mit (`Blizzard_SwingTimer`), deshalb hat ShamanHelper keinen eigenen.
- Die Oberfläche ist auf Deutsch.

## Lizenz

[MIT](LICENSE)
