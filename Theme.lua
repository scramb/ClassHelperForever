-- The look of the options window per class: the talent backgrounds of the game's own talent window, the classic
-- talent tab icons, a motto (translated in Locale.lua) and a frame. All art ships with the game client.
-- frame: the atlas prefix of a frame set with corners and tiled edges. edge = what the set calls its edges, size = the
-- corners' size, sides = the prefix of the left and right edge if it differs, mirror = the set only has a top left corner, tint = how much of the class color goes in (0 to 1).
local _, ns = ...

ns.themes = {
    DRUID = { motto = "Nature stands with you.",
        frame = { prefix = "NightFae-NineSlice", edge = "Edge", size = 166 },
        art = { "druid-balance", "druid-feral", "druid-restoration" },
        icons = { "Spell_Nature_StarFall", "Ability_Racial_BearForm", "Spell_Nature_HealingTouch" } },
    HUNTER = { motto = "The hunt is on.",
        frame = { prefix = "achievement-wood-nineslice", edge = "Edge", size = 64 },
        art = { "hunter-beastmastery", "hunter-marksmanship", "hunter-survival" },
        icons = { "Ability_Hunter_BeastTaming", "Ability_Marksmanship", "Ability_Hunter_SwiftStrike" } },
    MAGE = { motto = "Knowledge is power.",
        frame = { prefix = "UI-Frame-Oribos", edge = "Tile", size = 166, tint = 0.25 },
        art = { "mage-arcane", "mage-fire", "mage-frost" },
        icons = { "Spell_Holy_MagicalSentry", "Spell_Fire_FireBolt02", "Spell_Frost_FrostBolt02" } },
    PALADIN = { motto = "The Light protects you.",
        frame = { prefix = "plunderstorm-nineslice", edge = "Edge", size = 166 },
        art = { "paladin-holy", "paladin-protection", "paladin-retribution" },
        icons = { "Spell_Holy_HolyBolt", "Spell_Holy_DevotionAura", "Spell_Holy_AuraOfLight" } },
    PRIEST = { motto = "Between Light and Shadow.",
        frame = { prefix = "Kyrian-NineSlice", edge = "Edge", sides = "UI-Frame-Kyrian-Tile", size = 166 },
        art = { "priest-discipline", "priest-holy", "priest-shadow" },
        icons = { "Spell_Holy_WordFortitude", "Spell_Holy_HolyBolt", "Spell_Shadow_ShadowWordPain" } },
    ROGUE = { motto = "They never see it coming.",
        frame = { prefix = "Venthyr-NineSlice", edge = "Edge", size = 166 },
        art = { "rogue-assassination", "rogue-outlaw", "rogue-subtlety" },
        icons = { "Ability_Rogue_Eviscerate", "Ability_BackStab", "Ability_Stealth" } },
    SHAMAN = { motto = "The elements answer your call.",
        frame = { prefix = "dragonflight-nineslice", edge = "Edge", sides = "ui-frame-dragonflight-tile", size = 166, tint = 0.45 },
        art = { "shaman-elemental", "shaman-enhancement", "shaman-restoration" },
        icons = { "Spell_Nature_Lightning", "Spell_Nature_LightningShield", "Spell_Nature_MagicImmunity" } },
    WARLOCK = { motto = "Power has its price.",
        frame = { prefix = "necrolord-nineslice", edge = "Edge", size = 166 },
        art = { "warlock-affliction", "warlock-demonology", "warlock-destruction" },
        icons = { "Spell_Shadow_DeathCoil", "Spell_Shadow_Metamorphosis", "Spell_Shadow_RainOfFire" } },
    WARRIOR = { motto = "Steel and fury.",
        frame = { prefix = "UI-Frame-GenericMetal", edge = "Tile", size = 166, mirror = true, tint = 0.4 },
        art = { "warrior-arms", "warrior-fury", "warrior-protection" },
        icons = { "Ability_Rogue_Eviscerate", "Ability_Warrior_InnerRage", "Ability_Warrior_DefensiveStance" } },
}
