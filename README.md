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
| **Cooldowns** | Sturmschlag und Schocks mit Cooldown-Swipe |
| **Waffenverzauberung** | Hinweis, wenn Haupt- oder Nebenhand nicht (mehr lange) verzaubert ist – wird außerhalb des Kampfs geprüft |

Unbekannte Spell-IDs lernt das Addon außerhalb des Kampfs automatisch über den Namen dazu.

## Installation

Den Ordner `ShamanHelper` nach
`World of Warcraft\_forever_\Interface\AddOns\` kopieren und das Spiel neu starten.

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
