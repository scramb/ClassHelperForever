-- ShamanHelper
-- Shaman helpers for WoW Forever (mainly Enhancement, plus procs from all three trees).
--
-- In WoW Forever, auras are secret in combat: addon code can't read stacks, or even whether a buff exists.
-- Blizzard's AuraContainer (CustomAuraContainerTemplate) can still SHOW an aura: a slot button that the game shows
-- only while a matching aura exists, and whose duration/application bars the game fills itself (the same technique
-- as DoesItDie's Procs.lua). Every element here is built from such slots, so nothing is compared in Lua:
--   * Maelstrom Weapon: icon + 5-segment stack bar. A second slot whose application bar spans 4..5 stacks carries
--     the glow, so it only fills at 5 stacks.
--   * Missing shield: a warning sits BEHIND the shield slot's opaque button; while the shield is up it's covered.
--   * Flame Shock: a duration bar on the target, again over a warning.
--   * Freecast (Clearcasting from Elemental Focus): a glowing icon with a duration bar, shown only while it's up.
--   * Procs: a row of talent buffs from all three trees (Flurry, Stormstrike's buff, Rage of the Farseer, Lightning
--     Mastery, Elemental Devastation, Nature's Swiftness, Riptide on the target), each shown only while it's up.
-- Weapon imbues are read out of combat only (the last state stays during combat).
-- Out of combat, auras are readable: the addon learns the real spell IDs by name and rebuilds the slots.

local ADDON = ...
local PREFIX = "|cff0070ddShamanHelper|r: "
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Localization: English text is both the key and the default; other client languages override it below.
local L = setmetatable({}, { __index = function(_, k) return k end })
if GetLocale() == "deDE" then
    for en, de in pairs({
        ["SHIELD!"] = "SCHILD!",
        ["FLAME SHOCK MISSING"] = "FLAMMENSCHOCK FEHLT",
        ["Flame Shock"] = "Flammenschock",
        ["FREE"] = "GRATIS",
        ["Stormstrike buff"] = "Sturmschlag-Buff",
        ["Riptide (target)"] = "Springflut (Ziel)",
        ["Stormstrike"] = "Sturmschlag",
        ["Shocks"] = "Schocks",
        ["Shield"] = "Schild",
        ["Weapon imbue"] = "Waffenverzauberung",
        ["Not possible in combat."] = "Im Kampf nicht möglich.",
        ["Imbue main hand!"] = "Haupthand verzaubern!",
        ["Imbue both weapons!"] = "Beide Waffen verzaubern!",
        ["Imbue off hand!"] = "Nebenhand verzaubern!",
        ["Learned new spell ID: %s (%d)"] = "Neue Spell-ID gelernt: %s (%d)",
        ["Elements unlocked: drag them with the mouse."] = "Elemente entsperrt: mit der Maus verschieben.",
        ["Elements locked, positions saved."] = "Elemente gesperrt, Positionen gespeichert.",
        ["Only out of combat."] = "Nur außerhalb des Kampfs.",
        ["Saved to SavedVariables (ShamanHelperDB.scan)."] = "Gespeichert in SavedVariables (ShamanHelperDB.scan).",
        ["Positions reset."] = "Positionen zurückgesetzt.",
        ["Click: options"] = "Klick: Einstellungen",
        ["Drag: move this button"] = "Ziehen: Button verschieben",
        ["ShamanHelper – Options"] = "ShamanHelper – Einstellungen",
        ["Element"] = "Element",
        ["Scale"] = "Größe",
        ["Show cooldowns:"] = "Cooldowns anzeigen:",
        ["Show procs (only while active):"] = "Procs anzeigen (nur solange aktiv):",
        ["X/Y = offset from the screen center. +/- moves by 5, with Shift by 1. Click Move to drag the elements with the mouse, Lock to fix them in place."] = "X/Y = Abstand zur Bildschirmmitte. +/- verschiebt um 5, mit Shift um 1. Mit „Verschieben“ ziehst du die Elemente mit der Maus, „Sperren“ fixiert sie.",
        ["Reset all"] = "Alles zurücksetzen",
        ["Show minimap button"] = "Minimap-Button anzeigen",
        ["Set the elements' position and scale in the ShamanHelper window."] = "Position und Größe der Elemente stellst du im ShamanHelper-Fenster ein.",
        ["Open options"] = "Einstellungen öffnen",
        ["|cffff4040AuraContainer API not found.|r Please report the output of /sh status."] = "|cffff4040AuraContainer-API nicht gefunden.|r Bitte die Ausgabe von /sh status melden.",
        ["on"] = "an",
        ["Commands: /sh (options), /sh move (unlock/lock elements), /sh minimap (button on/off), /sh scan (list auras + IDs), /sh status, /sh rebuild, /sh reset, /sh debug"] = "Befehle: /sh (Einstellungen), /sh move (Elemente entsperren/sperren), /sh minimap (Button an/aus), /sh scan (Buffs + IDs auflisten), /sh status, /sh rebuild, /sh reset, /sh debug",
        ["off"] = "aus",
        ["Move"] = "Verschieben",
        ["Lock"] = "Sperren",
        ["Freecast"] = "Freecast",
        ["Procs"] = "Procs",
        ["Cooldowns"] = "Cooldowns",
        ["Maelstrom"] = "Mahlstrom",
        ["Flurry"] = "Schlaghagel",
        ["Nature's Swiftness"] = "Schnelligkeit der Natur",
        ["Riptide"] = "Springflut",
        ["Mana Tide"] = "Manaflut",
    }) do L[en] = de end
end
local GLOW = "Interface\\Buttons\\UI-ActionButton-Border"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Candidate IDs: Classic Era ranks, Season of Discovery runes, later expansions. Unverified on Forever; the real
-- ones are learned by name out of combat.
local GROUPS = {
    maelstrom = { names = { "Maelstrom Weapon" }, filter = "HELPFUL", unit = "player",
        ids = { 408505, 53817, 344179, 187881 } },
    shield = { names = { "Lightning Shield", "Water Shield", "Earth Shield" }, filter = "HELPFUL", unit = "player",
        ids = { 324, 325, 905, 945, 8134, 10431, 10432, 408510, 52127, 974, 408514 } },
    flameShock = { names = { "Flame Shock" }, filter = "HARMFUL|PLAYER", unit = "target",
        ids = { 8050, 8052, 8053, 10447, 10448, 29228 } },
    -- Freecast: Clearcasting from Elemental Focus (next damage spell costs no mana).
    clearcasting = { names = { "Clearcasting" }, filter = "HELPFUL", unit = "player",
        ids = { 16246 } },
    -- Procs and talent buffs (see PROCS). Forever renamed or added several of these, so some IDs are only learned
    -- by name: an empty list means the slot waits until the buff was seen once out of combat.
    flurry = { names = { "Flurry" }, filter = "HELPFUL", unit = "player",
        ids = { 16257, 16277, 16278, 16279, 16280 } },
    ssBuff = { names = { "Stormstrike" }, filter = "HELPFUL", unit = "player",
        ids = { 17364 } },
    farseer = { names = { "Rage of the Farseer" }, filter = "HELPFUL", unit = "player",
        ids = {} },
    lightningMastery = { names = { "Lightning Mastery", "Elemental Mastery" }, filter = "HELPFUL", unit = "player",
        ids = { 16166 } },
    elementalDevastation = { names = { "Elemental Devastation" }, filter = "HELPFUL", unit = "player",
        ids = { 29177, 29178, 30165 } },
    naturesSwiftness = { names = { "Nature's Swiftness" }, filter = "HELPFUL", unit = "player",
        ids = { 16188 } },
    riptide = { names = { "Riptide" }, filter = "HELPFUL|PLAYER", unit = "target",
        ids = { 1239242, 1239243 } },
}
-- Player buffs learned by name out of combat (UNIT_AURA / login).
local PLAYER_SCAN = { "maelstrom", "shield", "clearcasting", "flurry", "ssBuff", "farseer", "lightningMastery",
    "elementalDevastation", "naturesSwiftness" }

-- Offsets of each element's center from the screen center, in UIParent units (independent of the element's scale).
local DEFAULT_POS = {
    cooldowns = { x = 0, y = -100 },
    maelstrom = { x = -70, y = -150 },
    shield = { x = 70, y = -150 },
    clearcasting = { x = 0, y = -150 },
    flameShock = { x = 0, y = -205 },
    imbue = { x = 0, y = -235 },
    procs = { x = 0, y = -55 },
}

local db
local elements = {}
local containers = {}
local moving = false
local dirty = false
local inCombat = false -- set by PLAYER_REGEN_*; InCombatLockdown() can still be false inside PLAYER_REGEN_DISABLED
local config -- the config window, made on first open
local refreshConfig = function() end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function isSecret(v)
    if type(issecretvalue) ~= "function" then return false end
    local ok, r = pcall(issecretvalue, v)
    return ok and r or false
end

local function readable(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not isSecret(v) then return v end
end

local function say(msg) print(PREFIX .. msg) end

local function errText(err)
    if isSecret(err) or type(err) ~= "string" then return "restricted" end
    return (err:gsub("^.-:%d+: ", ""):sub(1, 120))
end

local function log(msg)
    if not db then return end
    table.insert(db.log, date("%Y-%m-%d %H:%M:%S") .. " " .. msg)
    while #db.log > 300 do table.remove(db.log, 1) end
    if db.debug then say(msg) end
end

local function newFrame(kind, parent)
    local ok, f = pcall(CreateFrame, kind, nil, parent, "DisableUntrustedLayoutScriptsTemplate")
    if ok and f then return f end
    return CreateFrame(kind, nil, parent)
end

local idCache = {} -- [key] = set; cleared when an ID is learned
local function idSet(key)
    if idCache[key] then return idCache[key] end
    local set = {}
    for _, id in ipairs(GROUPS[key].ids) do set[id] = true end
    for id in pairs(db.learned[key]) do set[id] = true end
    idCache[key] = set
    return set
end

local function nameSet(key)
    local g = GROUPS[key]
    if g.nameSet then return g.nameSet end
    local s = {}
    for _, n in ipairs(g.names) do s[n:lower()] = true end
    if C_Spell and C_Spell.GetSpellName then
        for _, id in ipairs(g.ids) do
            local n = readable(C_Spell.GetSpellName, id)
            if type(n) == "string" then s[n:lower()] = true end
        end
    end
    g.nameSet = s
    return s
end

local function iconFor(key)
    if db.icons[key] then return db.icons[key] end
    if C_Spell and C_Spell.GetSpellTexture then
        for _, id in ipairs(GROUPS[key].ids) do
            local t = readable(C_Spell.GetSpellTexture, id)
            if t then return t end
        end
    end
    return QUESTION
end

local function pulse(frame, low, duration)
    local ag = frame:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(low or 0.35)
    a:SetDuration(duration or 0.45)
    ag:Play()
    return ag
end

local function iconTexture(parent, layer, tex, size)
    local t = parent:CreateTexture(nil, layer)
    t:SetSize(size, size)
    t:SetTexture(tex)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return t
end

local function apiReady()
    if C_AddOns and C_AddOns.LoadAddOn and readable(C_AddOns.IsAddOnLoaded, "Blizzard_AuraContainer") ~= true then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
        local ok, info = pcall(C_XMLUtil.GetTemplateInfo, "CustomAuraContainerTemplate")
        if ok and info == nil then return false end
    end
    return Enum ~= nil and Enum.StatusBarTimerDirection ~= nil
end

---------------------------------------------------------------------------
-- Aura slots
---------------------------------------------------------------------------

-- A container with one slot for the group's auras on its unit. init(button) decorates the slot's button; it runs
-- inside AddAuraSlot, out of combat.
local function addSlot(parent, slotName, key, levelOffset, init)
    local g = GROUPS[key]
    local container
    local ok, err = pcall(function()
        container = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
        container:SetSize(1, 1)
        container:SetPoint("TOPLEFT", parent, "TOPLEFT")
        container:SetFrameStrata(parent:GetFrameStrata())
        container:SetFrameLevel(parent:GetFrameLevel() + levelOffset)
    end)
    if not ok then return false, "container: " .. errText(err) end

    local ready, initErr = false, nil
    local added, addErr = pcall(container.AddAuraSlot, container, slotName, g.filter, {
        candidateFilters = { includeSpellIDs = idSet(key) },
        initializeFrame = function(button)
            local iok, ierr = pcall(init, button)
            if iok then ready = true else initErr = errText(ierr) end
        end,
    })
    if not added then return false, "AddAuraSlot: " .. errText(addErr) end
    pcall(container.SetUnit, container, g.unit)
    pcall(container.SetEnabled, container, true)
    pcall(container.Show, container)
    containers[#containers + 1] = container
    if not ready then return false, "initializeFrame: " .. tostring(initErr or "not called") end
    return true
end

---------------------------------------------------------------------------
-- Elements
---------------------------------------------------------------------------

local function buildMaelstrom(el)
    local content, size = el.content, 52
    local tex = iconFor("maelstrom")
    local results = {}

    -- Icon + stack bar, shown while Maelstrom Weapon is up.
    results[1] = { addSlot(content, "ShamanHelperMW", "maelstrom", 10, function(button)
        button:ClearAllPoints()
        button:SetAllPoints(content)
        local icon = iconTexture(button, "ARTWORK", tex, size)
        icon:SetPoint("TOP")
        -- Buff duration, drained by the game: the bottom strip.
        local timeBg = button:CreateTexture(nil, "BACKGROUND")
        timeBg:SetPoint("BOTTOMLEFT")
        timeBg:SetPoint("BOTTOMRIGHT")
        timeBg:SetHeight(6)
        timeBg:SetColorTexture(0, 0, 0, 0.75)
        local timer = newFrame("StatusBar", button)
        timer:SetPoint("BOTTOMLEFT", 1, 1)
        timer:SetPoint("BOTTOMRIGHT", -1, 1)
        timer:SetHeight(4)
        timer:SetStatusBarTexture(WHITE)
        timer:SetStatusBarColor(1, 0.8, 0.2)
        timer:SetMinMaxValues(0, 1)
        timer:SetValue(0)
        button:SetDurationBar(timer, { direction = Enum.StatusBarTimerDirection.RemainingTime })

        -- Stacks: 5 segments above it.
        local barBg = button:CreateTexture(nil, "BACKGROUND")
        barBg:SetPoint("BOTTOMLEFT", 0, 7)
        barBg:SetPoint("BOTTOMRIGHT", 0, 7)
        barBg:SetHeight(9)
        barBg:SetColorTexture(0, 0, 0, 0.75)
        local bar = newFrame("StatusBar", button)
        bar:SetPoint("BOTTOMLEFT", 1, 8)
        bar:SetPoint("BOTTOMRIGHT", -1, 8)
        bar:SetHeight(7)
        bar:SetStatusBarTexture(WHITE)
        bar:SetStatusBarColor(0.25, 0.65, 1)
        bar:SetMinMaxValues(0, 5)
        bar:SetValue(0)
        for i = 1, 4 do
            local d = bar:CreateTexture(nil, "OVERLAY")
            d:SetColorTexture(0, 0, 0, 1)
            d:SetWidth(2)
            d:SetPoint("TOP", bar, "TOPLEFT", (size - 2) * i / 5, 0)
            d:SetPoint("BOTTOM", bar, "BOTTOMLEFT", (size - 2) * i / 5, 0)
        end
        button:SetApplicationBar(bar, { minApplications = 0, maxApplications = 5 })
    end) }

    -- Glow: a bar over 4..5 stacks, so it's empty below 5 and full at 5.
    results[2] = { addSlot(content, "ShamanHelperMW5", "maelstrom", 12, function(button)
        button:ClearAllPoints()
        button:SetPoint("TOP", content, "TOP")
        button:SetSize(size, size)
        local glow = newFrame("StatusBar", button)
        glow:SetPoint("CENTER", button, "CENTER")
        glow:SetSize(size * 1.8, size * 1.8)
        glow:SetStatusBarTexture(GLOW)
        glow:GetStatusBarTexture():SetBlendMode("ADD")
        glow:SetStatusBarColor(1, 0.85, 0.25)
        glow:SetMinMaxValues(4, 5)
        glow:SetValue(4)
        button:SetApplicationBar(glow, { minApplications = 4, maxApplications = 5 })
        pulse(glow, 0.4, 0.4)
    end) }
    return results
end

local function buildShield(el)
    local content = el.content
    local tex = iconFor("shield")

    -- The warning, behind the slot.
    local warn = CreateFrame("Frame", nil, content)
    warn:SetAllPoints()
    warn:SetFrameLevel(content:GetFrameLevel() + 2)
    local bg = warn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.55, 0, 0, 0.85)
    local ic = iconTexture(warn, "ARTWORK", tex, 32)
    ic:SetPoint("TOP", 0, -3)
    ic:SetDesaturated(true)
    ic:SetVertexColor(1, 0.45, 0.45)
    local txt = warn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    txt:SetPoint("BOTTOM", 0, 3)
    txt:SetText(L["SHIELD!"])
    txt:SetTextColor(1, 0.9, 0.2)
    pulse(warn, 0.45, 0.5)
    el.warn = warn

    -- The shield, covering the warning while it's up.
    return { { addSlot(content, "ShamanHelperShield", "shield", 10, function(button)
        button:ClearAllPoints()
        button:SetAllPoints(content)
        local cover = button:CreateTexture(nil, "BACKGROUND")
        cover:SetAllPoints()
        cover:SetColorTexture(0, 0, 0, 1)
        local icon = iconTexture(button, "ARTWORK", tex, 32)
        icon:SetPoint("TOP", 0, -3)
        local bar = newFrame("StatusBar", button)
        bar:SetPoint("BOTTOMLEFT", 3, 4)
        bar:SetPoint("BOTTOMRIGHT", -3, 4)
        bar:SetHeight(5)
        bar:SetStatusBarTexture(WHITE)
        bar:SetStatusBarColor(0.3, 0.9, 1)
        bar:SetMinMaxValues(0, 3)
        bar:SetValue(0)
        button:SetApplicationBar(bar, { minApplications = 0, maxApplications = 3 })
    end) } }
end

local function buildFlameShock(el)
    local content = el.content
    local tex = iconFor("flameShock")

    local warn = CreateFrame("Frame", nil, content)
    warn:SetAllPoints()
    warn:SetFrameLevel(content:GetFrameLevel() + 2)
    local bg = warn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.55, 0, 0, 0.85)
    local txt = warn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    txt:SetPoint("CENTER")
    txt:SetText(L["FLAME SHOCK MISSING"])
    txt:SetTextColor(1, 0.9, 0.2)
    pulse(warn, 0.5, 0.5)
    el.warn = warn

    return { { addSlot(content, "ShamanHelperFS", "flameShock", 10, function(button)
        button:ClearAllPoints()
        button:SetAllPoints(content)
        local cover = button:CreateTexture(nil, "BACKGROUND")
        cover:SetAllPoints()
        cover:SetColorTexture(0, 0, 0, 1)
        local h = 18 -- the element's height (GetHeight may not be laid out yet)
        local icon = iconTexture(button, "ARTWORK", tex, h)
        icon:SetPoint("LEFT")
        local timer = newFrame("StatusBar", button)
        timer:SetPoint("TOPLEFT", h + 1, -1)
        timer:SetPoint("BOTTOMRIGHT", -1, 1)
        timer:SetStatusBarTexture(WHITE)
        timer:SetStatusBarColor(1, 0.5, 0.1)
        timer:SetMinMaxValues(0, 1)
        timer:SetValue(0)
        local label = timer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("LEFT", 4, 0)
        label:SetText(L["Flame Shock"])
        button:SetDurationBar(timer, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    end) } }
end

-- Freecast: only visible while Clearcasting is up (the slot's button is shown by the game), with a glow and the
-- remaining time drained at the bottom.
local function buildClearcasting(el)
    local content, size = el.content, 44
    local tex = iconFor("clearcasting")

    return { { addSlot(content, "ShamanHelperCC", "clearcasting", 10, function(button)
        button:ClearAllPoints()
        button:SetAllPoints(content)
        local icon = iconTexture(button, "ARTWORK", tex, size)
        icon:SetPoint("TOP")
        -- Pulse a child frame, not the button: the game controls the button's visibility.
        local holder = CreateFrame("Frame", nil, button)
        holder:SetAllPoints(icon)
        local glow = holder:CreateTexture(nil, "OVERLAY")
        glow:SetTexture(GLOW)
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(0.4, 0.9, 1)
        glow:SetSize(size * 1.8, size * 1.8)
        glow:SetPoint("CENTER", icon, "CENTER")
        pulse(holder, 0.3, 0.35)
        local txt = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        txt:SetPoint("BOTTOM", icon, "BOTTOM", 0, 2)
        txt:SetText(L["FREE"])
        txt:SetTextColor(0.6, 1, 1)
        local timeBg = button:CreateTexture(nil, "BACKGROUND")
        timeBg:SetPoint("BOTTOMLEFT")
        timeBg:SetPoint("BOTTOMRIGHT")
        timeBg:SetHeight(6)
        timeBg:SetColorTexture(0, 0, 0, 0.75)
        local timer = newFrame("StatusBar", button)
        timer:SetPoint("BOTTOMLEFT", 1, 1)
        timer:SetPoint("BOTTOMRIGHT", -1, 1)
        timer:SetHeight(4)
        timer:SetStatusBarTexture(WHITE)
        timer:SetStatusBarColor(0.4, 0.9, 1)
        timer:SetMinMaxValues(0, 1)
        timer:SetValue(0)
        button:SetDurationBar(timer, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    end) } }
end

-- Procs: one aura slot per enabled proc, side by side. A slot's button only shows while its aura is up, so a proc
-- you don't have just leaves its place empty: that's why the defaults are the Enhancement ones and the rest are
-- switched on in the config window. A proc without any known ID yet is left out until it's learned by name.
local PROCS = {
    { key = "flurry", label = L["Flurry"], charges = 3, default = true },
    { key = "ssBuff", label = L["Stormstrike buff"], default = true },
    { key = "farseer", label = "Farseer", default = true },
    { key = "lightningMastery", label = "Lightning Mastery" },
    { key = "elementalDevastation", label = "Elem. Devastation" },
    { key = "naturesSwiftness", label = L["Nature's Swiftness"] },
    { key = "riptide", label = L["Riptide (target)"] },
}
local PROC_SIZE, PROC_GAP = 36, 4

local function procEnabled(p)
    local v = db.procEnabled[p.key]
    if v == nil then return p.default == true end
    return v
end

local function buildProcs(el)
    local content = el.content
    local results, n, waiting = {}, 0, {}
    for _, p in ipairs(PROCS) do
        if procEnabled(p) then
            if next(idSet(p.key)) == nil then
                waiting[#waiting + 1] = p.label
            else
                local x = n * (PROC_SIZE + PROC_GAP)
                n = n + 1
                local tex = iconFor(p.key)
                results[#results + 1] = { addSlot(content, "ShamanHelperP_" .. p.key, p.key, 10, function(button)
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", content, "TOPLEFT", x, 0)
                    button:SetSize(PROC_SIZE, PROC_SIZE + 6)
                    local icon = iconTexture(button, "ARTWORK", tex, PROC_SIZE)
                    icon:SetPoint("TOP")
                    local timeBg = button:CreateTexture(nil, "BACKGROUND")
                    timeBg:SetPoint("BOTTOMLEFT")
                    timeBg:SetPoint("BOTTOMRIGHT")
                    timeBg:SetHeight(6)
                    timeBg:SetColorTexture(0, 0, 0, 0.75)
                    local timer = newFrame("StatusBar", button)
                    timer:SetPoint("BOTTOMLEFT", 1, 1)
                    timer:SetPoint("BOTTOMRIGHT", -1, 1)
                    timer:SetHeight(4)
                    timer:SetStatusBarTexture(WHITE)
                    timer:SetStatusBarColor(1, 0.8, 0.2)
                    timer:SetMinMaxValues(0, 1)
                    timer:SetValue(0)
                    button:SetDurationBar(timer, { direction = Enum.StatusBarTimerDirection.RemainingTime })
                    if p.charges then
                        -- Charges left, as segments over the lower edge of the icon.
                        local barBg = button:CreateTexture(nil, "OVERLAY")
                        barBg:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
                        barBg:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
                        barBg:SetHeight(6)
                        barBg:SetColorTexture(0, 0, 0, 0.75)
                        local bar = newFrame("StatusBar", button)
                        bar:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 1, 1)
                        bar:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
                        bar:SetHeight(4)
                        bar:SetStatusBarTexture(WHITE)
                        bar:SetStatusBarColor(0.25, 0.65, 1)
                        bar:SetMinMaxValues(0, p.charges)
                        bar:SetValue(0)
                        for i = 1, p.charges - 1 do
                            local d = bar:CreateTexture(nil, "OVERLAY")
                            d:SetColorTexture(0, 0, 0, 1)
                            d:SetWidth(2)
                            d:SetPoint("TOP", bar, "TOPLEFT", (PROC_SIZE - 2) * i / p.charges, 0)
                            d:SetPoint("BOTTOM", bar, "BOTTOMLEFT", (PROC_SIZE - 2) * i / p.charges, 0)
                        end
                        button:SetApplicationBar(bar, { minApplications = 0, maxApplications = p.charges })
                    end
                end) }
            end
        end
    end
    el.root:SetSize(math.max(n, 1) * (PROC_SIZE + PROC_GAP) - PROC_GAP, PROC_SIZE + 6)
    if #waiting > 0 then log("procs waiting for an ID: " .. table.concat(waiting, ", ")) end
    return results
end

local function buildImbue(el)
    local warn = CreateFrame("Frame", nil, el.content)
    warn:SetAllPoints()
    local bg = warn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.35, 0.2, 0, 0.85)
    local txt = warn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    txt:SetPoint("CENTER")
    txt:SetTextColor(1, 0.85, 0.2)
    warn.text = txt
    warn:Hide()
    el.warn = warn
    return {}
end

-- Cooldowns: spell cooldown times are secret in combat too. C_Spell.GetSpellCooldownDuration returns a duration
-- object that a Cooldown frame draws itself (swipe + numbers), and the icon is dimmed through a step curve the game
-- evaluates (as ElvUI_MerathilisUI's MovementAlert does). Under 1.6 s left (the GCD) counts as ready.
-- Each entry's spells are tried in order; the first one you know is shown (the shocks share one cooldown, so one
-- icon stands for all of them). IDs are Classic Era ranks, highest known rank wins; failing that, by name.
local COOLDOWNS = {
    { key = "stormstrike", label = L["Stormstrike"], spells = {
        { name = "Stormstrike", ids = { 17364 } },
    } },
    { key = "shocks", label = L["Shocks"], spells = {
        { name = "Earth Shock", ids = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 } },
        { name = "Flame Shock", ids = { 8050, 8052, 8053, 10447, 10448, 29228 } },
        { name = "Frost Shock", ids = { 8056, 8058, 10472, 10473 } },
    } },
    -- Other trees; only shown when you know the spell. Forever-only spells are found by name.
    { key = "farseer", label = "Farseer", spells = {
        { name = "Rage of the Farseer", ids = {} },
    } },
    { key = "lightningMastery", label = "Lightning Mastery", spells = {
        { name = "Lightning Mastery", ids = {} },
        { name = "Elemental Mastery", ids = { 16166 } },
    } },
    { key = "naturesSwiftness", label = L["Nature's Swiftness"], spells = {
        { name = "Nature's Swiftness", ids = { 16188 } },
    } },
    { key = "riptide", label = L["Riptide"], spells = {
        { name = "Riptide", ids = { 1239242, 1239243 } },
    } },
    { key = "manaTide", label = L["Mana Tide"], spells = {
        { name = "Mana Tide Totem", ids = { 16190, 17354, 17359 } },
    } },
}
local CD_SIZE, CD_GAP, CD_DIM = 36, 4, 0.35

local dimCurve
local function getDimCurve()
    if dimCurve == nil then
        dimCurve = false
        if C_CurveUtil and C_CurveUtil.CreateCurve and Enum.LuaCurveType then
            local ok, c = pcall(function()
                local curve = C_CurveUtil.CreateCurve()
                curve:SetType(Enum.LuaCurveType.Step)
                curve:AddPoint(0, 1)
                curve:AddPoint(1.6, CD_DIM)
                return curve
            end)
            if ok and c then dimCurve = c end
        end
        log("cooldown dim curve: " .. tostring(dimCurve ~= false))
    end
    return dimCurve or nil
end

local function resolveOne(spell)
    for i = #spell.ids, 1, -1 do
        if readable(IsPlayerSpell, spell.ids[i]) == true then return spell.ids[i] end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = readable(C_Spell.GetSpellInfo, spell.name)
        local id = type(info) == "table" and info.spellID
        if id and not isSecret(id) and readable(IsPlayerSpell, id) ~= false then return id end
    end
end

local function resolveSpell(cd)
    for _, spell in ipairs(cd.spells) do
        local id = resolveOne(spell)
        if id then return id end
    end
end

-- Sets the swipe from a fresh duration object. Only on cooldown events: setting a Cooldown frame restarts its
-- animation and countdown, so doing it on a timer is expensive.
local function refreshIcon(ic)
    local d = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(ic.spellID, true)
    if d then
        ic.cd:SetCooldownFromDurationObject(d, true)
        ic.duration = d
        return
    end
    -- Older API: only readable out of combat.
    ic.duration = nil
    local info = C_Spell.GetSpellCooldown(ic.spellID)
    if info and not isSecret(info.startTime) and not isSecret(info.duration) then
        if (info.duration or 0) > 1.6 then
            ic.cd:SetCooldown(info.startTime, info.duration)
            ic.tex:SetAlpha(CD_DIM)
        else
            ic.cd:Clear()
            ic.tex:SetAlpha(1)
        end
    end
end

-- Dims the icon from the stored duration object; the object keeps counting down by itself, so this is cheap.
local function dimIcon(ic)
    local d, curve = ic.duration, getDimCurve()
    if d and curve and d.EvaluateRemainingDuration then
        ic.tex:SetAlpha(d:EvaluateRemainingDuration(curve, 1))
    end
end

local function eachIcon(fn)
    local el = elements.cooldowns
    if not el or not el.icons or not C_Spell then return end
    for _, ic in ipairs(el.icons) do
        if not ic.failed then
            local ok, err = pcall(fn, ic)
            if not ok then
                ic.failed = true
                log("cooldown " .. tostring(ic.spellID) .. ": " .. errText(err))
            end
        end
    end
end

-- SPELL_UPDATE_COOLDOWN fires several times per cast: handle it once per frame.
local cdPending = false
local function updateCooldowns()
    if cdPending then return end
    cdPending = true
    C_Timer.After(0, function()
        cdPending = false
        eachIcon(refreshIcon)
        eachIcon(dimIcon)
    end)
end

local function dimCooldowns() eachIcon(dimIcon) end

local function buildCooldowns(el)
    local content = el.content
    el.icons = {}
    for _, cd in ipairs(COOLDOWNS) do
        local id = db.cdEnabled[cd.key] ~= false and resolveSpell(cd)
        if id then
            local n = #el.icons
            local f = CreateFrame("Frame", nil, content)
            f:SetSize(CD_SIZE, CD_SIZE)
            f:SetPoint("LEFT", n * (CD_SIZE + CD_GAP), 0)
            local bg = f:CreateTexture(nil, "BACKGROUND")
            bg:SetPoint("TOPLEFT", -1, 1)
            bg:SetPoint("BOTTOMRIGHT", 1, -1)
            bg:SetColorTexture(0, 0, 0, 1)
            local tex = iconTexture(f, "ARTWORK", (C_Spell and readable(C_Spell.GetSpellTexture, id)) or QUESTION, CD_SIZE)
            tex:SetAllPoints()
            local cdf = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
            cdf:SetAllPoints()
            cdf:SetDrawEdge(false)
            cdf:SetHideCountdownNumbers(false)
            el.icons[n + 1] = { spellID = id, frame = f, tex = tex, cd = cdf }
        end
    end
    local n = math.max(#el.icons, 1)
    el.root:SetSize(n * (CD_SIZE + CD_GAP) - CD_GAP, CD_SIZE)
    return {}
end

local ELEMENTS = {
    { key = "cooldowns", label = L["Cooldowns"], w = 76, h = 36, build = buildCooldowns },
    { key = "maelstrom", label = L["Maelstrom"], w = 52, h = 70, build = buildMaelstrom },
    { key = "shield", label = L["Shield"], w = 44, h = 50, build = buildShield },
    { key = "clearcasting", label = L["Freecast"], w = 44, h = 52, build = buildClearcasting },
    { key = "flameShock", label = L["Flame Shock"], w = 200, h = 18, build = buildFlameShock },
    { key = "imbue", label = L["Weapon imbue"], w = 200, h = 20, build = buildImbue },
    { key = "procs", label = L["Procs"], w = 116, h = 42, build = buildProcs },
}

local function posOf(key)
    local p = db.pos[key] or DEFAULT_POS[key]
    return p.x, p.y, db.scale[key] or 1
end

-- Anchors the element at its saved center. SetPoint offsets are in the frame's own (scaled) units.
local function applyPos(key)
    local el = elements[key]
    if not el then return end
    local x, y, s = posOf(key)
    el.root:SetScale(s)
    el.root:ClearAllPoints()
    el.root:SetPoint("CENTER", UIParent, "CENTER", x / s, y / s)
end

local function setPos(key, x, y, s)
    if InCombatLockdown() then say(L["Not possible in combat."]) return end
    local ox, oy, os = posOf(key)
    db.pos[key] = { x = math.floor((x or ox) + 0.5), y = math.floor((y or oy) + 0.5) }
    db.scale[key] = math.max(0.5, math.min(2.5, s or os))
    applyPos(key)
    refreshConfig()
end

local function makeRoot(def)
    local root = CreateFrame("Frame", "ShamanHelper_" .. def.key, UIParent)
    root:SetSize(def.w, def.h)
    root:SetFrameStrata("MEDIUM")
    root:SetMovable(true)
    root:SetClampedToScreen(true)

    local m = CreateFrame("Frame", nil, root)
    m:SetAllPoints()
    m:SetFrameLevel(root:GetFrameLevel() + 50)
    local bg = m:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0.45, 0.9, 0.5)
    local t = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t:SetPoint("CENTER")
    t:SetText(def.label)
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    m:SetScript("OnDragStart", function() root:StartMoving() end)
    m:SetScript("OnDragStop", function()
        root:StopMovingOrSizing()
        local s = root:GetScale()
        local cx, cy = root:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if cx and ux then setPos(def.key, cx * s - ux, cy * s - uy) end
    end)
    m:Hide()
    root.mover = m
    return root
end

---------------------------------------------------------------------------
-- State that Lua can read
---------------------------------------------------------------------------

local function refreshWarnings()
    local s = elements.shield
    if s and s.warn then
        local dead = readable(UnitIsDeadOrGhost, "player") == true
        local mounted = not InCombatLockdown() and readable(IsMounted) == true
        s.warn:SetShown(moving or not (dead or mounted))
    end
    local f = elements.flameShock
    if f and f.warn then
        local exists = readable(UnitExists, "target") == true
        local hostile = readable(UnitCanAttack, "player", "target")
        local dead = readable(UnitIsDead, "target") == true
        f.warn:SetShown(moving or (inCombat and exists and hostile ~= false and not dead))
    end
end

local function updateImbues()
    local el = elements.imbue
    if not el or not el.warn then return end
    if moving then
        el.warn.text:SetText(L["Imbue main hand!"])
        el.warn:Show()
        return
    end
    if InCombatLockdown() then return end
    local ok, hasMH, mhExp, _, _, hasOH, ohExp = pcall(GetWeaponEnchantInfo)
    if not ok or isSecret(hasMH) or isSecret(mhExp) or isSecret(hasOH) or isSecret(ohExp) then return end
    local soon = 60 * 1000
    local needMH = GetInventoryItemID("player", 16) ~= nil and (not hasMH or (mhExp or 0) < soon)
    local ohID = GetInventoryItemID("player", 17)
    local ohWeapon = false
    if ohID and C_Item and C_Item.GetItemInfoInstant then
        ohWeapon = select(6, C_Item.GetItemInfoInstant(ohID)) == 2
    end
    local needOH = ohWeapon and (not hasOH or (ohExp or 0) < soon)
    if needMH and needOH then
        el.warn.text:SetText(L["Imbue both weapons!"])
    elseif needMH then
        el.warn.text:SetText(L["Imbue main hand!"])
    elseif needOH then
        el.warn.text:SetText(L["Imbue off hand!"])
    end
    el.warn:SetShown(needMH or needOH)
end

-- Out of combat: find the group's auras by name and learn IDs the candidate lists miss.
local function scanUnit(unit, filter, keys)
    if InCombatLockdown() or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    pcall(function()
        for i = 1, 40 do
            local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, filter)
            if not aura then break end
            local name, id = aura.name, aura.spellId
            if isSecret(name) or isSecret(id) then break end
            for _, key in ipairs(keys) do
                if nameSet(key)[name:lower()] and not idSet(key)[id] then
                    db.learned[key][id] = true
                    idCache[key] = nil
                    if not isSecret(aura.icon) then db.icons[key] = aura.icon end
                    dirty = true
                    say(string.format(L["Learned new spell ID: %s (%d)"], name, id))
                    log(string.format("learned %s %s %d", key, name, id))
                end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

local function rebuild(verbose)
    if InCombatLockdown() then dirty = true return end
    dirty = false
    for _, c in ipairs(containers) do
        pcall(c.SetEnabled, c, false)
        pcall(c.Hide, c)
    end
    wipe(containers)
    local report = {}
    for _, def in ipairs(ELEMENTS) do
        local el = elements[def.key]
        if not el then
            el = { root = makeRoot(def), build = def.build }
            elements[def.key] = el
            applyPos(def.key)
        end
        if el.content then el.content:Hide() end
        el.warn = nil
        el.content = CreateFrame("Frame", nil, el.root)
        el.content:SetAllPoints()
        local ok, results = pcall(def.build, el)
        if not ok then
            report[#report + 1] = def.label .. ": |cffff4040" .. errText(results) .. "|r"
        else
            local fails = {}
            for _, r in ipairs(results) do
                if not r[1] then fails[#fails + 1] = r[2] end
            end
            if #fails > 0 then
                report[#report + 1] = def.label .. ": |cffff4040" .. table.concat(fails, "; ") .. "|r"
            elseif #results > 0 then
                report[#report + 1] = def.label .. ": |cff40ff40ok|r"
            end
        end
    end
    db.status = report
    log("build: " .. table.concat(report, " | "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    if verbose then say(table.concat(report, ", ")) end
    refreshWarnings()
    updateImbues()
    updateCooldowns()
end

-- Only the cooldown icons (spells learned, a cooldown switched on or off).
-- SPELLS_CHANGED fires often; frames can't be freed, so only rebuild when the shown spells actually change.
local cdSignature
local function rebuildCooldowns()
    local el = elements.cooldowns
    if not el or InCombatLockdown() then return end
    local parts = {}
    for _, cd in ipairs(COOLDOWNS) do
        parts[#parts + 1] = tostring(db.cdEnabled[cd.key] ~= false and resolveSpell(cd))
    end
    local sig = table.concat(parts, ",")
    if sig == cdSignature then return end
    cdSignature = sig
    if el.content then el.content:Hide() end
    el.content = CreateFrame("Frame", nil, el.root)
    el.content:SetAllPoints()
    local ok, err = pcall(buildCooldowns, el)
    if not ok then log("cooldowns: " .. errText(err)) end
    updateCooldowns()
end

local function setMoving(on, quiet)
    if InCombatLockdown() then say(L["Not possible in combat."]) return end
    moving = on
    for _, el in pairs(elements) do el.root.mover:SetShown(on) end
    refreshWarnings()
    updateImbues()
    refreshConfig()
    if not quiet then say(on and L["Elements unlocked: drag them with the mouse."] or L["Elements locked, positions saved."]) end
end

local function scanCommand()
    if InCombatLockdown() then say(L["Only out of combat."]) return end
    db.scan = {}
    local function dump(unit, filter)
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if not ok or not aura then break end
            local line = string.format("%s %s: %s (%s) stacks=%s", unit, filter, tostring(aura.name),
                tostring(aura.spellId), tostring(aura.applications))
            db.scan[#db.scan + 1] = line
            say(line)
        end
    end
    dump("player", "HELPFUL")
    dump("target", "HARMFUL|PLAYER")
    say(L["Saved to SavedVariables (ShamanHelperDB.scan)."])
end

---------------------------------------------------------------------------
-- Config window, settings entry, minimap button
---------------------------------------------------------------------------

local toggleConfig, openConfig
local minimapButton

local function resetAll()
    if InCombatLockdown() then say(L["Not possible in combat."]) return end
    wipe(db.pos)
    wipe(db.scale)
    for _, def in ipairs(ELEMENTS) do applyPos(def.key) end
    refreshConfig()
    say(L["Positions reset."])
end

local function makeButton(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- [-] [value] [+]; with Shift the buttons take the fine step. Returns a function that shows the current value.
local function numberControl(parent, x, y, step, fine, fmt, get, set)
    local minus = makeButton(parent, "-", 22, 22, function() set(get() - (IsShiftKeyDown() and fine or step)) end)
    minus:SetPoint("TOPLEFT", x, y)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(48, 20)
    box:SetPoint("LEFT", minus, "RIGHT", 8, 0)
    box:SetAutoFocus(false)
    box:SetJustifyH("CENTER")
    local plus = makeButton(parent, "+", 22, 22, function() set(get() + (IsShiftKeyDown() and fine or step)) end)
    plus:SetPoint("LEFT", box, "RIGHT", 4, 0)
    local function show() box:SetText(string.format(fmt, get())) end
    box:SetScript("OnEnterPressed", function(self)
        local v = tonumber((self:GetText():gsub(",", ".")))
        if v then set(v) end
        self:ClearFocus()
        show()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        show()
    end)
    box:SetScript("OnEditFocusLost", show)
    return show
end

local function updateMinimapButton()
    if minimapButton then minimapButton:SetShown(not db.minimap.hide) end
end

local function placeMinimapButton()
    local a = math.rad(db.minimap.angle or 225)
    local r = Minimap:GetWidth() / 2 + 5
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function makeMinimapButton()
    if minimapButton or not Minimap then return end
    local b = CreateFrame("Button", "ShamanHelperMinimapButton", Minimap)
    minimapButton = b
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\ShamanHelper\\Media\\Logo")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    b:SetScript("OnClick", function() toggleConfig() end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local sc = Minimap:GetEffectiveScale()
            db.minimap.angle = math.deg(math.atan2(py / sc - my, px / sc - mx))
            placeMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("ShamanHelper")
        GameTooltip:AddLine(L["Click: options"], 1, 1, 1)
        GameTooltip:AddLine(L["Drag: move this button"], 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    placeMinimapButton()
    updateMinimapButton()
end

local function buildConfig()
    local f = CreateFrame("Frame", "ShamanHelperConfig", UIParent, "BasicFrameTemplateWithInset")
    local rowH = 32
    f:SetWidth(520) -- height set after the check boxes are laid out
    f:SetPoint("TOP", UIParent, "TOP", 0, -80)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "ShamanHelperConfig") -- Esc closes it
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText(L["ShamanHelper – Options"])

    for _, h in ipairs({ { L["Element"], 16 }, { "X", 150 }, { "Y", 270 }, { L["Scale"], 390 } }) do
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", h[2], -36)
        t:SetText(h[1])
    end
    local shows = {}
    for i, def in ipairs(ELEMENTS) do
        local key = def.key
        local y = -58 - (i - 1) * rowH
        local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", 16, y - 4)
        label:SetText(def.label)
        shows[#shows + 1] = numberControl(f, 150, y, 5, 1, "%d",
            function() return (posOf(key)) end, function(v) setPos(key, v, nil, nil) end)
        shows[#shows + 1] = numberControl(f, 270, y, 5, 1, "%d",
            function() return (select(2, posOf(key))) end, function(v) setPos(key, nil, v, nil) end)
        shows[#shows + 1] = numberControl(f, 390, y, 0.1, 0.05, "%.2f",
            function() return (select(3, posOf(key))) end, function(v) setPos(key, nil, nil, v) end)
    end

    -- Check boxes, four to a row, below the element rows. Returns the boxes and the next free y.
    local function checkGrid(titleText, items, top, onClick)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", 16, top)
        t:SetText(titleText)
        local checks = {}
        for i, item in ipairs(items) do
            local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
            local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
            c:SetSize(24, 24)
            c:SetPoint("TOPLEFT", 16 + col * 122, top - 18 - row * 24)
            local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("LEFT", c, "RIGHT", 2, 0)
            label:SetText(item.label)
            c:SetScript("OnClick", function(self) onClick(item, self:GetChecked() and true or false) end)
            checks[item.key] = c
        end
        return checks, top - 18 - math.ceil(#items / 4) * 24 - 10
    end

    local top = -58 - #ELEMENTS * rowH - 4
    local cdChecks, procChecks
    cdChecks, top = checkGrid(L["Show cooldowns:"], COOLDOWNS, top, function(cd, on)
        db.cdEnabled[cd.key] = on
        rebuildCooldowns()
    end)
    procChecks, top = checkGrid(L["Show procs (only while active):"], PROCS, top, function(p, on)
        if InCombatLockdown() then say(L["Not possible in combat."]) return end
        db.procEnabled[p.key] = on
        rebuild(false)
    end)
    f:SetHeight(-top + 100) -- room for the hint (up to three lines) and the buttons

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 46)
    hint:SetWidth(488)
    hint:SetJustifyH("LEFT")
    hint:SetText(L["X/Y = offset from the screen center. +/- moves by 5, with Shift by 1. Click Move to drag the elements with the mouse, Lock to fix them in place."])
    local resetBtn = makeButton(f, L["Reset all"], 160, 24, resetAll)
    resetBtn:SetPoint("BOTTOMLEFT", 16, 14)
    local mm = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    mm:SetSize(24, 24)
    mm:SetPoint("LEFT", resetBtn, "RIGHT", 20, 0)
    local mmText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mmText:SetPoint("LEFT", mm, "RIGHT", 2, 0)
    mmText:SetText(L["Show minimap button"])
    mm:SetScript("OnClick", function(self)
        db.minimap.hide = not self:GetChecked()
        updateMinimapButton()
    end)
    -- Move/Lock: unlocks the elements for dragging, or locks them again. Closing the window locks them too.
    local moveBtn = makeButton(f, L["Move"], 120, 24, function() setMoving(not moving, true) end)
    moveBtn:SetPoint("BOTTOMRIGHT", -16, 14)

    f.refresh = function()
        for _, show in ipairs(shows) do show() end
        moveBtn:SetText(moving and L["Lock"] or L["Move"])
        mm:SetChecked(not db.minimap.hide)
        for key, c in pairs(cdChecks) do c:SetChecked(db.cdEnabled[key] ~= false) end
        for _, p in ipairs(PROCS) do procChecks[p.key]:SetChecked(procEnabled(p)) end
    end
    f:SetScript("OnHide", function()
        if moving and not InCombatLockdown() then setMoving(false, true) end
    end)
    return f
end

refreshConfig = function()
    if config and config:IsShown() then config.refresh() end
end

openConfig = function()
    if InCombatLockdown() then say(L["Not possible in combat."]) return end
    if SettingsPanel and SettingsPanel:IsShown() then pcall(HideUIPanel, SettingsPanel) end
    config = config or buildConfig()
    config:Show()
    config.refresh()
end

toggleConfig = function()
    if config and config:IsShown() then config:Hide() else openConfig() end
end

-- An entry under Options > AddOns that opens the window.
local function registerSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local ok, err = pcall(function()
        local panel = CreateFrame("Frame")
        local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        t:SetPoint("TOPLEFT", 16, -16)
        t:SetText("ShamanHelper")
        local d = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
        d:SetText(L["Set the elements' position and scale in the ShamanHelper window."])
        local b = makeButton(panel, L["Open options"], 200, 26, function() openConfig() end)
        b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)
        local category = Settings.RegisterCanvasLayoutCategory(panel, "ShamanHelper")
        Settings.RegisterAddOnCategory(category)
    end)
    if not ok then log("settings: " .. errText(err)) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local ev = CreateFrame("Frame")

local function onProcEvent(event, spellID)
    if isSecret(spellID) then
        log(event .. " spellID=secret")
        return
    end
    local name = C_Spell and readable(C_Spell.GetSpellName, spellID)
    log(string.format("%s %s (%s)", event, tostring(name), tostring(spellID)))
end

ev:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        ShamanHelperDB = ShamanHelperDB or {}
        db = ShamanHelperDB
        db.pos = db.pos or {}
        for key, p in pairs(db.pos) do
            -- 0.1.0 saved { point, relPoint, x, y }; keep only center-anchored ones
            if p.x == nil then
                db.pos[key] = (p[1] == "CENTER" and p[2] == "CENTER") and { x = p[3], y = p[4] } or nil
            end
        end
        db.scale = db.scale or {}
        db.cdEnabled = db.cdEnabled or {}
        db.procEnabled = db.procEnabled or {}
        db.minimap = db.minimap or { angle = 225, hide = false }
        db.learned = db.learned or {}
        for key in pairs(GROUPS) do db.learned[key] = db.learned[key] or {} end
        db.icons = db.icons or {}
        db.log = db.log or {}
        return
    end
    if event == "PLAYER_LOGIN" then
        if select(2, UnitClass("player")) ~= "SHAMAN" then
            ev:UnregisterAllEvents()
            return
        end
        local api = apiReady()
        log("login, build " .. tostring(readable(function() return (select(4, GetBuildInfo())) end))
            .. ", AuraContainer " .. tostring(api))
        if not api then
            say(L["|cffff4040AuraContainer API not found.|r Please report the output of /sh status."])
        end
        inCombat = InCombatLockdown()
        scanUnit("player", "HELPFUL", PLAYER_SCAN)
        rebuild(true)
        makeMinimapButton()
        registerSettings()
        ev:RegisterUnitEvent("UNIT_AURA", "player")
        ev:RegisterEvent("PLAYER_TARGET_CHANGED")
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
        ev:RegisterEvent("PLAYER_REGEN_DISABLED")
        ev:RegisterEvent("PLAYER_DEAD")
        ev:RegisterEvent("PLAYER_ALIVE")
        ev:RegisterEvent("PLAYER_UNGHOST")
        ev:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
        pcall(ev.RegisterEvent, ev, "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
        pcall(ev.RegisterEvent, ev, "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
        pcall(ev.RegisterEvent, ev, "SPELL_ACTIVATION_OVERLAY_SHOW")
        ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        ev:RegisterEvent("SPELL_UPDATE_CHARGES")
        ev:RegisterEvent("SPELLS_CHANGED")
        -- Mounting and imbue expiry have no cheap event; everything else is event-driven.
        C_Timer.NewTicker(1, function()
            refreshWarnings()
            updateImbues()
        end)
        -- The dimming reads the stored duration objects, no API calls.
        C_Timer.NewTicker(0.25, dimCooldowns)
        return
    end
    if event == "UNIT_AURA" then
        -- Learning only matters out of combat, and only when an aura was added.
        if InCombatLockdown() then return end
        local _, info = ...
        if info and not info.isFullUpdate and not info.addedAuras then return end
        scanUnit("player", "HELPFUL", PLAYER_SCAN)
        if dirty then rebuild(false) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        scanUnit("target", "HARMFUL|PLAYER", { "flameShock" })
        scanUnit("target", "HELPFUL|PLAYER", { "riptide" })
        if dirty then rebuild(false) end
        refreshWarnings()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        scanUnit("target", "HARMFUL|PLAYER", { "flameShock" })
        scanUnit("target", "HELPFUL|PLAYER", { "riptide" })
        if dirty then rebuild(false) end
        refreshWarnings()
        updateImbues()
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        if moving then
            moving = false
            for _, el in pairs(elements) do el.root.mover:Hide() end
        end
        if config then config:Hide() end
        refreshWarnings()
    elseif event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES" then
        updateCooldowns()
    elseif event == "SPELLS_CHANGED" then
        rebuildCooldowns()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        updateImbues()
    elseif event:find("^SPELL_ACTIVATION") then
        onProcEvent(event, ...)
    else
        refreshWarnings()
    end
end)
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

SLASH_SHAMANHELPER1 = "/sh"
SLASH_SHAMANHELPER2 = "/shamanhelper"
SlashCmdList.SHAMANHELPER = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    if cmd == "" or cmd == "config" then
        toggleConfig()
    elseif cmd == "move" then
        setMoving(not moving)
    elseif cmd == "minimap" then
        db.minimap.hide = not db.minimap.hide
        updateMinimapButton()
    elseif cmd == "scan" then
        scanCommand()
    elseif cmd == "status" then
        say("Status: " .. table.concat(db.status or {}, ", "))
        for key in pairs(GROUPS) do
            local ids = {}
            for id in pairs(idSet(key)) do ids[#ids + 1] = id end
            table.sort(ids)
            say(key .. ": " .. table.concat(ids, ", "))
        end
    elseif cmd == "rebuild" then
        rebuild(true)
    elseif cmd == "reset" then
        resetAll()
    elseif cmd == "debug" then
        db.debug = not db.debug
        say("Debug " .. (db.debug and L["on"] or L["off"]))
    else
        say(L["Commands: /sh (options), /sh move (unlock/lock elements), /sh minimap (button on/off), /sh scan (list auras + IDs), /sh status, /sh rebuild, /sh reset, /sh debug"])
    end
end
