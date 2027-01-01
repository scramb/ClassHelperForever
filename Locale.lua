-- Localization: English text is both the key and the default; other client languages override it below.
-- Spell names aren't here: they come from the client, in its language.
local _, ns = ...
ns.classes = {} -- filled by Data/<Class>.lua

local L = setmetatable({}, { __index = function(_, k) return k end })
ns.L = L

if GetLocale() == "deDE" then
    for en, de in pairs({
        -- Specs
        ["Arms"] = "Waffen", ["Fury"] = "Furor", ["Protection"] = "Schutz",
        ["Holy"] = "Heilig", ["Retribution"] = "Vergeltung",
        ["Beast Mastery"] = "Tierherrschaft", ["Marksmanship"] = "Treffsicherheit", ["Survival"] = "Überleben",
        ["Assassination"] = "Meucheln", ["Combat"] = "Kampf", ["Subtlety"] = "Täuschung",
        ["Discipline"] = "Disziplin", ["Shadow"] = "Schatten",
        ["Elemental"] = "Elementar", ["Enhancement"] = "Verstärkung", ["Restoration"] = "Wiederherstellung",
        ["Arcane"] = "Arkan", ["Fire"] = "Feuer", ["Frost"] = "Frost",
        ["Affliction"] = "Gebrechen", ["Demonology"] = "Dämonologie", ["Destruction"] = "Zerstörung",
        ["Balance"] = "Gleichgewicht", ["Feral Combat"] = "Wilder Kampf",
        -- Mottos (Theme.lua)
        ["Nature stands with you."] = "Die Natur steht dir bei.",
        ["The hunt is on."] = "Die Jagd ist eröffnet.",
        ["Knowledge is power."] = "Wissen ist Macht.",
        ["The Light protects you."] = "Das Licht beschützt dich.",
        ["Between Light and Shadow."] = "Zwischen Licht und Schatten.",
        ["They never see it coming."] = "Sie sehen dich nie kommen.",
        ["The elements answer your call."] = "Die Elemente folgen deinem Ruf.",
        ["Power has its price."] = "Macht hat ihren Preis.",
        ["Steel and fury."] = "Stahl und Zorn.",
        -- Spell families
        ["Armor"] = "Rüstung", ["Aspect"] = "Aspekt", ["Bane"] = "Omen", ["Blessing"] = "Segen",
        ["Curse"] = "Fluch", ["Judgement"] = "Richturteil", ["Sacrifice"] = "Opferung", ["Seal"] = "Siegel",
        ["Seal echo"] = "Siegel-Echo", ["Shield"] = "Schild", ["Shocks"] = "Schocks",
        ["target"] = "Ziel", ["pet"] = "Begleiter",
        -- Missing buffs
        ["ARMOR!"] = "RÜSTUNG!", ["ASPECT!"] = "ASPEKT!", ["BLESSING!"] = "SEGEN!", ["FIRE!"] = "FEUER!",
        ["MARK!"] = "MAL!", ["SEAL!"] = "SIEGEL!", ["SHIELD!"] = "SCHILD!", ["SHOUT!"] = "RUF!", ["SLICE!"] = "HÄCKSELN!",
        -- Procs
        ["BITE!"] = "BISS!", ["CHEAP"] = "GÜNSTIG", ["CRIT"] = "KRIT", ["ENRAGE"] = "WUT", ["FAST"] = "SCHNELL",
        ["FREE"] = "GRATIS", ["FROZEN"] = "FROST", ["HASTE"] = "TEMPO", ["INSTANT"] = "SOFORT",
        ["OVERPOWER"] = "ÜBERW.", ["SOUL FIRE"] = "SEELENF.", ["SPIRIT"] = "WILLE",
        ["+20%"] = "+20%",
        -- Elements and warnings
        ["Cooldowns"] = "Cooldowns", ["Debuffs"] = "Debuffs", ["Procs"] = "Procs",
        ["Weapon imbue"] = "Waffenverzauberung", ["Poisons"] = "Gifte",
        ["%s missing!"] = "%s fehlt!",
        ["Imbue main hand!"] = "Haupthand verzaubern!",
        ["Imbue off hand!"] = "Nebenhand verzaubern!",
        ["Imbue both weapons!"] = "Beide Waffen verzaubern!",
        ["Poison main hand!"] = "Haupthand vergiften!",
        ["Poison off hand!"] = "Nebenhand vergiften!",
        ["Poison both weapons!"] = "Beide Waffen vergiften!",
        -- Messages
        ["Not possible in combat."] = "Im Kampf nicht möglich.",
        ["Only out of combat."] = "Nur außerhalb des Kampfs.",
        ["Learned new spell ID: %s (%d)"] = "Neue Spell-ID gelernt: %s (%d)",
        ["Elements unlocked: drag them with the mouse."] = "Elemente entsperrt: mit der Maus verschieben.",
        ["Elements locked, positions saved."] = "Elemente gesperrt, Positionen gespeichert.",
        ["Saved to SavedVariables (ClassHelperForeverDB.scan)."] = "Gespeichert in SavedVariables (ClassHelperForeverDB.scan).",
        ["Positions reset."] = "Positionen zurückgesetzt.",
        ["|cffff4040AuraContainer API not found.|r Please report the output of /ch status."] = "|cffff4040AuraContainer-API nicht gefunden.|r Bitte die Ausgabe von /ch status melden.",
        ["Class Helper replaces ShamanHelper: your settings were kept and ShamanHelper is now switched off. Type /reload to finish."] = "Class Helper ersetzt ShamanHelper: Deine Einstellungen sind übernommen und ShamanHelper ist jetzt deaktiviert. Zum Abschließen /reload eingeben.",
        ["on"] = "an",
        ["off"] = "aus",
        ["Commands: /ch (options), /ch move (unlock/lock elements), /ch minimap (button on/off), /ch scan (list auras + IDs), /ch status, /ch rebuild, /ch reset, /ch debug"] = "Befehle: /ch (Einstellungen), /ch move (Elemente entsperren/sperren), /ch minimap (Button an/aus), /ch scan (Buffs + IDs auflisten), /ch status, /ch rebuild, /ch reset, /ch debug",
        -- Options
        ["Automatic"] = "Automatisch",
        ["Element"] = "Element",
        ["Scale"] = "Größe",
        ["Debuffs on the target"] = "Debuffs auf dem Ziel",
        ["Procs (only while active)"] = "Procs (nur solange aktiv)",
        ["Shown. Click to hide."] = "Wird angezeigt. Klicken zum Ausblenden.",
        ["Hidden. Click to show."] = "Ausgeblendet. Klicken zum Anzeigen.",
        ["You haven't learned this yet."] = "Noch nicht gelernt.",
        ["X/Y = offset from the screen center. +/- moves by 5, with Shift by 1. Click Move to drag the elements with the mouse, Lock to fix them in place."] = "X/Y = Abstand zur Bildschirmmitte. +/- verschiebt um 5, mit Shift um 1. Mit „Verschieben“ ziehst du die Elemente mit der Maus, „Sperren“ fixiert sie.",
        ["Reset all"] = "Alles zurücksetzen",
        ["Show minimap button"] = "Minimap-Button anzeigen",
        ["Move"] = "Verschieben",
        ["Lock"] = "Sperren",
        ["Set the elements' position and scale in the Class Helper window."] = "Position und Größe der Elemente stellst du im Class-Helper-Fenster ein.",
        ["Open options"] = "Einstellungen öffnen",
        ["Click: options"] = "Klick: Einstellungen",
        ["Drag: move this button"] = "Ziehen: Button verschieben",
    }) do L[en] = de end
end
