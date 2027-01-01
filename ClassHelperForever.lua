-- Class Helper Forever
-- Stacks, missing buffs, procs, debuffs and cooldowns for every class and spec in WoW Forever. Data/<Class>.lua
-- says what each class and spec shows; this file draws it.
--
-- In WoW Forever, auras are secret in combat: addon code can't read stacks, or even whether a buff exists.
-- Blizzard's AuraContainer (CustomAuraContainerTemplate) can still SHOW an aura: a slot button that the game shows
-- only while a matching aura exists, and whose duration/application bars the game fills itself (the same technique
-- as DoesItDie's Procs.lua). Every element here is built from such slots, so nothing is compared in Lua:
--   * Stacks: icon + segmented stack bar (Maelstrom Weapon, Sunder Armor, Arcane Blast ...). A second slot whose
--     application bar spans the last stack carries the glow, so it only fills at full stacks.
--   * Buff: a warning sits BEHIND the buff slot's opaque button; while the buff is up it's covered.
--   * Debuffs: one duration bar per debuff on the target, again over a warning.
--   * Free: a big glowing icon for the proc that matters most (Clearcasting, Shadow Trance ...).
--   * Procs: a row of buffs, each shown only while it's up.
-- Weapon imbues and poisons are read out of combat only (the last state stays during combat).
-- Out of combat, auras are readable: the addon learns spell IDs the data misses by name and rebuilds the slots.

local ADDON, ns = ...
local L = ns.L
local PREFIX = "|cff0070ddClass Helper|r: "
local WHITE = "Interface\\Buttons\\WHITE8X8"
local GLOW = "Interface\\Buttons\\UI-ActionButton-Border"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Offsets of each element's center from the screen center, in UIParent units (independent of the element's scale).
local DEFAULT_POS = {
    cooldowns = { x = 0, y = -100 },
    stacks = { x = -70, y = -150 },
    buff = { x = 70, y = -150 },
    free = { x = 0, y = -150 },
    dots = { x = 0, y = -215 },
    imbue = { x = 0, y = -260 },
    procs = { x = 0, y = -55 },
}

local cls -- ns.classes[your class]
local db -- saved variables
local cdb -- db.classes[your class]: positions, learned IDs, the chosen spec
local sdb -- cdb.specs[spec]: what is switched on or off in this spec
local spec = 1 -- index of the talent tree
local elements = {}
local containers = {}
local moving = false
local dirty = false
local inCombat = false -- set by PLAYER_REGEN_*; InCombatLockdown() can still be false inside PLAYER_REGEN_DISABLED
local config -- the config window of the current spec, made on first open
local configs = {} -- [spec] = window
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
    for _, id in ipairs(cls.groups[key].ids) do set[id] = true end
    for id in pairs(cdb.learned[key] or {}) do set[id] = true end
    idCache[key] = set
    return set
end

local function spellName(id)
    local n = C_Spell and readable(C_Spell.GetSpellName, id)
    if type(n) == "string" and n ~= "" then return n end
end

local function nameSet(key)
    local g = cls.groups[key]
    if g.nameSet then return g.nameSet end
    local s = {}
    if not g.label then s[g.name:lower()] = true end
    for _, id in ipairs(g.ids) do
        local n = spellName(id)
        if n then s[n:lower()] = true end
    end
    g.nameSet = s
    return s
end

-- Names come from the client, so they are right in every language.
local function groupLabel(key)
    local g = cls.groups[key]
    local label = g.label and L[g.label] or spellName(g.ids[1]) or g.name
    if g.unit == "player" or g.filter:find("HARMFUL", 1, true) then return label end
    return label .. " (" .. L[g.unit] .. ")"
end

local function cooldownLabel(cd)
    return cd.label and L[cd.label] or spellName(cd.spells[1][1]) or cd.name
end

local function iconFor(key)
    if cdb.icons[key] then return cdb.icons[key] end
    if C_Spell and C_Spell.GetSpellTexture then
        for _, id in ipairs(cls.groups[key].ids) do
            local t = readable(C_Spell.GetSpellTexture, id)
            if t then return t end
        end
    end
    return QUESTION
end

-- The highest rank you know (ids are sorted by rank). Ranks the data misses are found by name.
local function knownRank(ids)
    for i = #ids, 1, -1 do
        if readable(IsPlayerSpell, ids[i]) == true then return ids[i] end
    end
    local tried = {}
    for _, listed in ipairs(ids) do
        local name = spellName(listed)
        if name and not tried[name] then
            tried[name] = true
            local info = readable(C_Spell.GetSpellInfo, name)
            local id = type(info) == "table" and info.spellID
            if id and not isSecret(id) and readable(IsPlayerSpell, id) == true then return id end
        end
    end
end

-- Do you know a spell that applies this aura? (No warning for a spell you haven't learned yet.)
local function knows(key)
    local g = cls.groups[key]
    return knownRank(g.cast or g.ids) ~= nil
end

local function hasSpec(entry)
    for _, s in ipairs(entry.specs) do if s == spec then return true end end
    return false
end

-- The one entry of a list (stacks, buff, free) meant for the current spec.
local function pick(list)
    for _, entry in ipairs(list) do if hasSpec(entry) then return entry end end
end

-- kind: "dots", "procs" or "cooldowns". On or off as chosen in the options, else the spec's default.
local function enabled(kind, entry)
    local v = sdb[kind][entry.key]
    if v == nil then return hasSpec(entry) end
    return v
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
-- Spec
---------------------------------------------------------------------------

-- Forever has no specs, only points in three trees: the tree with the most points counts. The trees are node groups
-- of the trait system. Returns nil without any points (or while the data isn't there yet).
local function detectSpec()
    local ok, best = pcall(function()
        local configID = C_ClassTalents.GetActiveConfigID()
        if not configID then return nil end
        local best, bestSpent = nil, 0
        for _, info in ipairs(C_Traits.GetGroupCurrencyInfo(configID, cls.trees) or {}) do
            local currency = info.currencyInfos and info.currencyInfos[1]
            local spent = currency and currency.spent
            if spent and not isSecret(spent) then
                for i, tree in ipairs(cls.trees) do
                    if tree == info.traitNodeGroupID and (spent > bestSpent or (spent == bestSpent and best and i < best)) then
                        best, bestSpent = i, spent
                    end
                end
            end
        end
        return best
    end)
    if ok then return best end
    log("spec: " .. errText(best))
end

local function useSpec()
    spec = cdb.spec or detectSpec() or cdb.lastSpec or cls.defaultSpec
    cdb.lastSpec = spec
    local s = cdb.specs[spec] or {}
    cdb.specs[spec] = s
    for _, kind in ipairs({ "elements", "dots", "procs", "cooldowns" }) do s[kind] = s[kind] or {} end
    sdb = s
end

---------------------------------------------------------------------------
-- Aura slots
---------------------------------------------------------------------------

-- A container with one slot for the group's auras on its unit. init(button) decorates the slot's button; it runs
-- inside AddAuraSlot, out of combat.
local function addSlot(parent, slotName, key, levelOffset, init)
    local g = cls.groups[key]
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
    container.chUnit = g.unit
    containers[#containers + 1] = container
    if not ready then return false, "initializeFrame: " .. tostring(initErr or "not called") end
    return true
end

local function newBar(parent, r, g, b)
    local bar = newFrame("StatusBar", parent)
    bar:SetStatusBarTexture(WHITE)
    bar:SetStatusBarColor(r, g, b)
    return bar
end

-- The aura's duration, drained by the game: a strip along the button's bottom.
local function addTimeStrip(button, r, g, b)
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("BOTTOMLEFT")
    bg:SetPoint("BOTTOMRIGHT")
    bg:SetHeight(6)
    bg:SetColorTexture(0, 0, 0, 0.75)
    local timer = newBar(button, r, g, b)
    timer:SetPoint("BOTTOMLEFT", 1, 1)
    timer:SetPoint("BOTTOMRIGHT", -1, 1)
    timer:SetHeight(4)
    timer:SetMinMaxValues(0, 1)
    timer:SetValue(0)
    button:SetDurationBar(timer, { direction = Enum.StatusBarTimerDirection.RemainingTime })
end

-- Dividers that cut a bar of the given width into n segments.
local function addSegments(bar, width, n)
    for i = 1, n - 1 do
        local d = bar:CreateTexture(nil, "OVERLAY")
        d:SetColorTexture(0, 0, 0, 1)
        d:SetWidth(2)
        d:SetPoint("TOP", bar, "TOPLEFT", width * i / n, 0)
        d:SetPoint("BOTTOM", bar, "BOTTOMLEFT", width * i / n, 0)
    end
end

-- An opaque black backdrop, so the button hides the warning behind it.
local function addCover(button)
    local cover = button:CreateTexture(nil, "BACKGROUND")
    cover:SetAllPoints()
    cover:SetColorTexture(0, 0, 0, 1)
end

-- A pulsing red box; refreshWarnings() shows or hides it. when: "always", "combat" or "target" (an enemy in combat).
local function addWarning(el, parent, when, low)
    local warn = CreateFrame("Frame", nil, parent)
    warn:SetAllPoints()
    warn:SetFrameLevel(parent:GetFrameLevel() + 2)
    local bg = warn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.55, 0, 0, 0.85)
    pulse(warn, low, 0.5)
    warn.isWarning = true
    warn:Hide()
    el.warnings[#el.warnings + 1] = { frame = warn, when = when }
    return warn
end

---------------------------------------------------------------------------
-- Elements
---------------------------------------------------------------------------

local function buildStacks(el)
    local content, size = el.content, 52
    local entry = pick(cls.stacks)
    local key, max = entry.key, entry.max
    local tex = iconFor(key)
    local results = {}

    -- Icon + stack bar, shown while the aura is up.
    results[1] = { addSlot(content, "ClassHelperStacks", key, 10, function(button)
        button:ClearAllPoints()
        button:SetAllPoints(content)
        local icon = iconTexture(button, "ARTWORK", tex, size)
        icon:SetPoint("TOP")
        addTimeStrip(button, 1, 0.8, 0.2)
        local barBg = button:CreateTexture(nil, "BACKGROUND")
        barBg:SetPoint("BOTTOMLEFT", 0, 7)
        barBg:SetPoint("BOTTOMRIGHT", 0, 7)
        barBg:SetHeight(9)
        barBg:SetColorTexture(0, 0, 0, 0.75)
        local bar = newBar(button, 0.25, 0.65, 1)
        bar:SetPoint("BOTTOMLEFT", 1, 8)
        bar:SetPoint("BOTTOMRIGHT", -1, 8)
        bar:SetHeight(7)
        bar:SetMinMaxValues(0, max)
        bar:SetValue(0)
        addSegments(bar, size - 2, max)
        button:SetApplicationBar(bar, { minApplications = 0, maxApplications = max })
    end) }

    -- Glow: a bar over the last stack, so it's empty below the maximum and full at it. Charges start full and count
    -- down, so they don't glow.
    if not entry.charges then
        results[2] = { addSlot(content, "ClassHelperStacksFull", key, 12, function(button)
            button:ClearAllPoints()
            button:SetPoint("TOP", content, "TOP")
            button:SetSize(size, size)
            local glow = newBar(button, 1, 0.85, 0.25)
            glow:SetPoint("CENTER", button, "CENTER")
            glow:SetSize(size * 1.8, size * 1.8)
            glow:SetStatusBarTexture(GLOW)
            glow:GetStatusBarTexture():SetBlendMode("ADD")
            glow:SetStatusBarColor(1, 0.85, 0.25)
            glow:SetMinMaxValues(max - 1, max)
            glow:SetValue(max - 1)
            button:SetApplicationBar(glow, { minApplications = max - 1, maxApplications = max })
            pulse(glow, 0.4, 0.4)
        end) }
    end
    return results
end

local function buildBuff(el)
    local content = el.content
    local entry = pick(cls.buff)
    local key = entry.key
    local tex = iconFor(key)

    -- The warning, behind the slot.
    if knows(key) then
        local warn = addWarning(el, content, entry.combat and "combat" or "always", 0.45)
        local ic = iconTexture(warn, "ARTWORK", tex, 32)
        ic:SetPoint("TOP", 0, -3)
        ic:SetDesaturated(true)
        ic:SetVertexColor(1, 0.45, 0.45)
        local txt = warn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        txt:SetPoint("BOTTOM", 0, 3)
        txt:SetText(L[entry.text])
        txt:SetTextColor(1, 0.9, 0.2)
    end

    -- The buff, covering the warning while it's up.
    return { { addSlot(content, "ClassHelperBuff", key, 10, function(button)
        button:ClearAllPoints()
        button:SetAllPoints(content)
        addCover(button)
        local icon = iconTexture(button, "ARTWORK", tex, 32)
        icon:SetPoint("TOP", 0, -3)
        if not entry.bar then return end
        local bar = newBar(button, 0.3, 0.9, 1)
        bar:SetPoint("BOTTOMLEFT", 3, 4)
        bar:SetPoint("BOTTOMRIGHT", -3, 4)
        bar:SetHeight(5)
        bar:SetMinMaxValues(0, entry.max or 1)
        bar:SetValue(0)
        if entry.bar == "charges" then
            button:SetApplicationBar(bar, { minApplications = 0, maxApplications = entry.max })
        else
            button:SetDurationBar(bar, { direction = Enum.StatusBarTimerDirection.RemainingTime })
        end
    end) } }
end

-- Debuffs on the target: one bar below the other. Ones you can't cast yet are left out; "quiet" ones (procs, or not
-- meant to be kept up) have no warning.
local DOT_W, DOT_H, DOT_GAP = 200, 18, 2
local function shownDots()
    local list = {}
    for _, entry in ipairs(cls.dots) do
        if enabled("dots", entry) and (entry.quiet or knows(entry.key)) then list[#list + 1] = entry end
    end
    return list
end

local function buildDots(el)
    local results, dots = {}, shownDots()
    for i, entry in ipairs(dots) do
        local key = entry.key
        local tex, name = iconFor(key), groupLabel(key)
        local row = CreateFrame("Frame", nil, el.content)
        row:SetSize(DOT_W, DOT_H)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * (DOT_H + DOT_GAP))
        if not entry.quiet then
            local warn = addWarning(el, row, "target", 0.5)
            local txt = warn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            txt:SetPoint("CENTER")
            txt:SetText(string.format(L["%s missing!"], name))
            txt:SetTextColor(1, 0.9, 0.2)
        end
        results[i] = { addSlot(row, "ClassHelperD_" .. key, key, 10, function(button)
            button:ClearAllPoints()
            button:SetAllPoints(row)
            addCover(button)
            local icon = iconTexture(button, "ARTWORK", tex, DOT_H)
            icon:SetPoint("LEFT")
            local timer = newBar(button, 1, 0.5, 0.1)
            timer:SetPoint("TOPLEFT", DOT_H + 1, -1)
            timer:SetPoint("BOTTOMRIGHT", -1, 1)
            timer:SetMinMaxValues(0, 1)
            timer:SetValue(0)
            local label = timer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("LEFT", 4, 0)
            label:SetText(name)
            button:SetDurationBar(timer, { direction = Enum.StatusBarTimerDirection.RemainingTime })
        end) }
    end
    el.root:SetSize(DOT_W, math.max(#dots, 1) * (DOT_H + DOT_GAP) - DOT_GAP)
    return results
end

-- Only visible while the proc is up (the slot's button is shown by the game), with a glow and the remaining time
-- drained at the bottom.
local function buildFree(el)
    local content, size = el.content, 44
    local entry = pick(cls.free)
    local tex = iconFor(entry.key)

    return { { addSlot(content, "ClassHelperFree", entry.key, 10, function(button)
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
        txt:SetText(L[entry.text])
        txt:SetTextColor(0.6, 1, 1)
        addTimeStrip(button, 0.4, 0.9, 1)
    end) } }
end

-- Procs: one aura slot per enabled proc, side by side. A slot's button only shows while its aura is up, so a proc
-- you don't have just leaves its place empty: that's why only the spec's own procs are on by default.
local PROC_SIZE, PROC_GAP = 36, 4

local function buildProcs(el)
    local content = el.content
    local results, n = {}, 0
    for _, p in ipairs(cls.procs) do
        if enabled("procs", p) then
            local x = n * (PROC_SIZE + PROC_GAP)
            n = n + 1
            local tex = iconFor(p.key)
            results[n] = { addSlot(content, "ClassHelperP_" .. p.key, p.key, 10, function(button)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", content, "TOPLEFT", x, 0)
                button:SetSize(PROC_SIZE, PROC_SIZE + 6)
                local icon = iconTexture(button, "ARTWORK", tex, PROC_SIZE)
                icon:SetPoint("TOP")
                addTimeStrip(button, 1, 0.8, 0.2)
                if p.charges then
                    -- Charges left, as segments over the lower edge of the icon.
                    local barBg = button:CreateTexture(nil, "OVERLAY")
                    barBg:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
                    barBg:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
                    barBg:SetHeight(6)
                    barBg:SetColorTexture(0, 0, 0, 0.75)
                    local bar = newBar(button, 0.25, 0.65, 1)
                    bar:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 1, 1)
                    bar:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
                    bar:SetHeight(4)
                    bar:SetMinMaxValues(0, p.charges)
                    bar:SetValue(0)
                    addSegments(bar, PROC_SIZE - 2, p.charges)
                    button:SetApplicationBar(bar, { minApplications = 0, maxApplications = p.charges })
                end
            end) }
        end
    end
    el.root:SetSize(math.max(n, 1) * (PROC_SIZE + PROC_GAP) - PROC_GAP, PROC_SIZE + 6)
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
-- Each entry's spells are tried in order; the first one you know is shown (a shaman's shocks share one cooldown, so
-- one icon stands for all of them). The highest known rank wins.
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

local function resolveSpell(cd)
    for _, ids in ipairs(cd.spells) do
        local id = knownRank(ids)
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
    for _, cd in ipairs(cls.cooldowns) do
        local id = enabled("cooldowns", cd) and resolveSpell(cd)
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

-- available: does the current spec have anything for this element? label: shown in the options and on the mover.
local function entryLabel(list)
    return function()
        local entry = pick(cls[list])
        return entry and groupLabel(entry.key)
    end
end
local function hasEntry(list) return function() return pick(cls[list]) ~= nil end end
local function always() return true end
local function text(s) return function() return L[s] end end

local ELEMENTS = {
    { key = "cooldowns", label = text("Cooldowns"), w = 76, h = 36, build = buildCooldowns, available = always },
    { key = "stacks", label = entryLabel("stacks"), w = 52, h = 70, build = buildStacks, available = hasEntry("stacks") },
    { key = "buff", label = entryLabel("buff"), w = 44, h = 50, build = buildBuff, available = hasEntry("buff") },
    { key = "free", label = entryLabel("free"), w = 44, h = 52, build = buildFree, available = hasEntry("free") },
    { key = "dots", label = text("Debuffs"), w = 200, h = 18, build = buildDots, available = function() return #cls.dots > 0 end },
    { key = "imbue", label = function() return L[cls.imbue.label or "Weapon imbue"] end, w = 200, h = 20, build = buildImbue, available = function() return cls.imbue ~= nil end },
    { key = "procs", label = text("Procs"), w = 116, h = 42, build = buildProcs, available = always },
}

local function isActive(def) return def.available() and sdb.elements[def.key] ~= false end

local function posOf(key)
    local p = cdb.pos[key] or DEFAULT_POS[key]
    return p.x, p.y, cdb.scale[key] or 1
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
    cdb.pos[key] = { x = math.floor((x or ox) + 0.5), y = math.floor((y or oy) + 0.5) }
    cdb.scale[key] = math.max(0.5, math.min(2.5, s or os))
    applyPos(key)
    refreshConfig()
end

local function makeRoot(def)
    local root = CreateFrame("Frame", "ClassHelperForever_" .. def.key, UIParent)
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
    m.text = t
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
    local dead = readable(UnitIsDeadOrGhost, "player") == true
    local mounted = not InCombatLockdown() and readable(IsMounted) == true
    local enemy = readable(UnitExists, "target") == true
        and readable(UnitCanAttack, "player", "target") ~= false
        and readable(UnitIsDead, "target") ~= true
    for _, el in pairs(elements) do
        for _, w in ipairs(el.warnings or {}) do
            local show
            if w.when == "target" then
                show = inCombat and enemy
            else
                show = not (dead or mounted) and (w.when == "always" or inCombat)
            end
            w.frame:SetShown(moving or show)
        end
    end
end

local function updateImbues()
    local el, texts = elements.imbue, cls.imbue
    if not el or not el.warn then return end
    if moving then
        el.warn.text:SetText(L[texts.main])
        el.warn:Show()
        return
    end
    if InCombatLockdown() then return end
    if (readable(UnitLevel, "player") or 0) < texts.minLevel then
        el.warn:Hide()
        return
    end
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
        el.warn.text:SetText(L[texts.both])
    elseif needMH then
        el.warn.text:SetText(L[texts.main])
    elseif needOH then
        el.warn.text:SetText(L[texts.off])
    end
    el.warn:SetShown(needMH or needOH)
end

-- Out of combat: find the groups' auras by name and learn IDs the data misses.
local function scanUnit(unit)
    if InCombatLockdown() or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    local byFilter = {}
    for key, g in pairs(cls.groups) do
        if g.unit == unit then
            byFilter[g.filter] = byFilter[g.filter] or {}
            table.insert(byFilter[g.filter], key)
        end
    end
    for filter, keys in pairs(byFilter) do
        pcall(function()
            for i = 1, 40 do
                local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, filter)
                if not aura then break end
                local name, id = aura.name, aura.spellId
                if isSecret(name) or isSecret(id) then break end
                for _, key in ipairs(keys) do
                    if nameSet(key)[name:lower()] and not idSet(key)[id] then
                        cdb.learned[key] = cdb.learned[key] or {}
                        cdb.learned[key][id] = true
                        idCache[key] = nil
                        if not isSecret(aura.icon) then cdb.icons[key] = aura.icon end
                        dirty = true
                        say(string.format(L["Learned new spell ID: %s (%d)"], name, id))
                        log(string.format("learned %s %s %d", key, name, id))
                    end
                end
            end
        end)
    end
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

-- Everything the layout depends on besides the options: the spec and the spells you know.
local function layoutSignature()
    local parts = { spec }
    local buff = pick(cls.buff)
    if buff then parts[#parts + 1] = tostring(knows(buff.key)) end
    for _, entry in ipairs(cls.dots) do parts[#parts + 1] = tostring(knows(entry.key)) end
    for _, cd in ipairs(cls.cooldowns) do
        parts[#parts + 1] = tostring(enabled("cooldowns", cd) and resolveSpell(cd))
    end
    return table.concat(parts, ",")
end

local signature
local function rebuild(verbose)
    if InCombatLockdown() then dirty = true return end
    dirty = false
    signature = layoutSignature()
    for _, c in ipairs(containers) do
        pcall(c.SetEnabled, c, false)
        pcall(c.Hide, c)
    end
    wipe(containers)
    local report = {}
    for _, def in ipairs(ELEMENTS) do
        local el = elements[def.key]
        if not el then
            el = { root = makeRoot(def) }
            elements[def.key] = el
            applyPos(def.key)
        end
        if el.content then el.content:Hide() end
        el.content, el.warn, el.icons = nil, nil, nil
        el.warnings = {}
        local active = isActive(def)
        el.root:SetShown(active)
        el.root.mover:SetShown(moving and active)
        if active then
            local label = def.label()
            el.root.mover.text:SetText(label)
            el.content = CreateFrame("Frame", nil, el.root)
            el.content:SetAllPoints()
            local ok, results = pcall(def.build, el)
            if not ok then
                report[#report + 1] = label .. ": |cffff4040" .. errText(results) .. "|r"
            else
                local fails = {}
                for _, r in ipairs(results) do
                    if not r[1] then fails[#fails + 1] = r[2] end
                end
                if #fails > 0 then
                    report[#report + 1] = label .. ": |cffff4040" .. table.concat(fails, "; ") .. "|r"
                elseif #results > 0 then
                    report[#report + 1] = label .. ": |cff40ff40ok|r"
                end
            end
        end
    end
    db.status = report
    log("build " .. cls.specs[spec] .. ": " .. table.concat(report, " | "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    if verbose then say(L[cls.specs[spec]] .. " – " .. table.concat(report, ", ")) end
    refreshWarnings()
    updateImbues()
    updateCooldowns()
end

local openConfig, setMoving

-- Spells or talents changed. The events fire often and frames can't be freed, so this only rebuilds when the spec or
-- the shown spells actually change.
local function refreshLayout()
    if InCombatLockdown() then dirty = true return end
    local before = spec
    useSpec()
    if dirty or layoutSignature() ~= signature then rebuild(false) end
    if spec ~= before and config then
        -- The window lists the spec's elements: switch to the one for the new spec.
        local shown = config:IsShown()
        local point, _, relPoint, x, y = config:GetPoint(1)
        local wasMoving = moving
        config:Hide()
        config = configs[spec]
        if shown then
            openConfig()
            config:ClearAllPoints()
            config:SetPoint(point, UIParent, relPoint, x, y)
            if wasMoving then setMoving(true, true) end
        end
    end
end

local layoutPending = false
local function queueLayout()
    if layoutPending then return end
    layoutPending = true
    C_Timer.After(0.5, function()
        layoutPending = false
        refreshLayout()
    end)
end

setMoving = function(on, quiet)
    if InCombatLockdown() then say(L["Not possible in combat."]) return end
    moving = on
    for _, def in ipairs(ELEMENTS) do
        elements[def.key].root.mover:SetShown(on and isActive(def))
    end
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
    say(L["Saved to SavedVariables (ClassHelperForeverDB.scan)."])
end

---------------------------------------------------------------------------
-- Config window, settings entry, minimap button
---------------------------------------------------------------------------

local toggleConfig
local minimapButton

local function resetAll()
    if InCombatLockdown() then say(L["Not possible in combat."]) return end
    wipe(cdb.pos)
    wipe(cdb.scale)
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

-- The options window: the talent background of the class and spec, with the character on its right, and the controls
-- on the darkened left side. One window per spec, since each spec has its own elements and art.
local WIN_W, COL_W = 880, 548 -- the window, and the part of it with the controls
local INSET = 30 -- clears the ornate frame
local ROW_H = 28
local TOGGLE, TOGGLE_GAP, TOGGLES_PER_ROW = 32, 6, 14

local function sound(key)
    if SOUNDKIT and SOUNDKIT[key] then pcall(PlaySound, SOUNDKIT[key]) end
end

local classColor
local function getClassColor()
    if not classColor then
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[select(2, UnitClass("player"))]
        classColor = c and { c.r, c.g, c.b } or { 0, 0.44, 0.87 }
    end
    return classColor[1], classColor[2], classColor[3]
end

-- Dark classes (shaman blue) need a lighter tone for text.
local function getTextColor()
    local r, g, b = getClassColor()
    return r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35
end

-- A one-color texture that fades from alpha a1 to a2. Without gradient support it gets the mean alpha.
local function fade(parent, layer, sub, orientation, r, g, b, a1, a2)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    local ok = pcall(function()
        t:SetGradient(orientation, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
    end)
    if not ok then t:SetColorTexture(r, g, b, (a1 + a2) / 2) end
    return t
end

local function atlasInfo(name)
    return C_Texture and name and readable(C_Texture.GetAtlasInfo, name)
end

-- Fills a texture of w x h with the spec's background, cut to shape: the character is at the top right, so the left
-- and the bottom are cut off. Without the art: a dark tone of the class color.
local function setArt(tex, name, w, h)
    local info = atlasInfo(name)
    local file = info and (info.file or info.filename)
    if not file then
        local r, g, b = getClassColor()
        tex:SetColorTexture(r * 0.2, g * 0.2, b * 0.2, 1)
        return
    end
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local edge = 0.012 -- the art fades to black at its border
    l, r = l + (r - l) * edge, r - (r - l) * edge
    t, b = t + (b - t) * edge, b - (b - t) * edge
    local cut = (w / h) / (info.width / info.height)
    if cut < 1 then l = r - (r - l) * cut else b = t + (b - t) / cut end
    tex:SetTexture(file)
    tex:SetTexCoord(l, r, t, b)
end

-- A thin frame around a region. Returns a function that colors it.
local function addBorder(parent, size, layer)
    local sides = {}
    for i = 1, 4 do sides[i] = parent:CreateTexture(nil, layer or "BORDER") end
    sides[1]:SetPoint("TOPLEFT") sides[1]:SetPoint("TOPRIGHT") sides[1]:SetHeight(size)
    sides[2]:SetPoint("BOTTOMLEFT") sides[2]:SetPoint("BOTTOMRIGHT") sides[2]:SetHeight(size)
    sides[3]:SetPoint("TOPLEFT") sides[3]:SetPoint("BOTTOMLEFT") sides[3]:SetWidth(size)
    sides[4]:SetPoint("TOPRIGHT") sides[4]:SetPoint("BOTTOMRIGHT") sides[4]:SetWidth(size)
    return function(r, g, b, a)
        for _, s in ipairs(sides) do s:SetColorTexture(r, g, b, a or 1) end
    end
end

-- The class's ornate frame around the window, drawn below the controls. Most of it sits outside the window's edge.
-- Returns false when the client doesn't have the art.
local function addClassFrame(f, set)
    local function corner(side) return set.prefix .. "-Corner" .. (set.mirror and "" or side) end
    local function edge(mark, side) -- "_" edges tile horizontally, "!" edges vertically
        return mark .. (mark == "!" and set.sides or set.prefix .. "-" .. set.edge) .. side
    end
    for _, side in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight" }) do
        if not atlasInfo(corner(side)) then return false end
    end
    for _, name in ipairs({ edge("_", "Top"), edge("_", "Bottom"), edge("!", "Left"), edge("!", "Right") }) do
        if not atlasInfo(name) then return false end
    end
    local r, g, b = getClassColor()
    local tint = set.tint or 0
    local function piece(name, flipX, flipY)
        local t = f:CreateTexture(nil, "BORDER")
        t:SetAtlas(name)
        if flipX or flipY then
            local i = atlasInfo(name)
            local left, right, top, bottom = i.leftTexCoord, i.rightTexCoord, i.topTexCoord, i.bottomTexCoord
            if flipX then left, right = right, left end
            if flipY then top, bottom = bottom, top end
            t:SetTexCoord(left, right, top, bottom)
        end
        t:SetVertexColor(1 - tint * (1 - r), 1 - tint * (1 - g), 1 - tint * (1 - b))
        return t
    end
    local out, size = 14, set.size
    local tl = piece(corner("TopLeft"))
    local tr = piece(corner("TopRight"), set.mirror)
    local bl = piece(corner("BottomLeft"), false, set.mirror)
    local br = piece(corner("BottomRight"), set.mirror, set.mirror)
    for _, c in ipairs({ tl, tr, bl, br }) do c:SetSize(size, size) end
    tl:SetPoint("TOPLEFT", -out, out)
    tr:SetPoint("TOPRIGHT", out, out)
    bl:SetPoint("BOTTOMLEFT", -out, -out)
    br:SetPoint("BOTTOMRIGHT", out, -out)
    local top, bottom = piece(edge("_", "Top")), piece(edge("_", "Bottom"))
    local left, right = piece(edge("!", "Left")), piece(edge("!", "Right"))
    local thick = size == 64 and 64 or 30
    for _, e in ipairs({ top, bottom }) do e:SetHorizTile(true) e:SetHeight(thick) end
    for _, e in ipairs({ left, right }) do e:SetVertTile(true) e:SetWidth(thick) end
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
    top:SetPoint("TOPRIGHT", tr, "TOPLEFT")
    bottom:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT")
    bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    left:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
    right:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT")
    right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    return true
end

-- A flat dark button that lights up in the class color. setActive(on) keeps it lit.
local function flatButton(parent, label, w, h, onClick, icon)
    local r, g, b = getClassColor()
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    local color = addBorder(btn, 1)
    local hover = btn:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(r, g, b, 0.25)
    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if icon then
        local ic = iconTexture(btn, "ARTWORK", icon, h - 6)
        ic:SetPoint("LEFT", 3, 0)
        txt:SetPoint("LEFT", ic, "RIGHT", 4, 0)
        txt:SetWidth(w - h - 4)
        txt:SetWordWrap(false)
    else
        txt:SetPoint("CENTER")
    end
    txt:SetText(label)
    btn.text = txt
    btn.setActive = function(on)
        bg:SetColorTexture(on and r * 0.45 or 0, on and g * 0.45 or 0, on and b * 0.45 or 0, on and 0.85 or 0.55)
        color(r, g, b, on and 1 or 0.35)
    end
    btn.setActive(false)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- [-] [value] [+]; with Shift the buttons take the fine step. Returns a function that shows the current value.
local function numberControl(parent, x, y, step, fine, fmt, get, set)
    local minus = flatButton(parent, "-", 20, 20, function() set(get() - (IsShiftKeyDown() and fine or step)) end)
    minus:SetPoint("TOPLEFT", x, y)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(46, 20)
    box:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetAutoFocus(false)
    box:SetJustifyH("CENTER")
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    local plus = flatButton(parent, "+", 20, 20, function() set(get() + (IsShiftKeyDown() and fine or step)) end)
    plus:SetPoint("LEFT", box, "RIGHT", 2, 0)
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

-- A spell icon as a switch: in color with a class-colored border when on, gray when off. Its tooltip is the spell's.
local function spellToggle(parent, icon, name, spellID, known, onClick)
    local c = CreateFrame("CheckButton", nil, parent)
    c:SetSize(TOGGLE, TOGGLE)
    local tex = iconTexture(c, "ARTWORK", icon, TOGGLE - 4)
    tex:SetPoint("CENTER")
    local color = addBorder(c, 2)
    local hover = c:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.2)
    c:SetScript("OnClick", onClick)
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not (spellID and pcall(GameTooltip.SetSpellByID, GameTooltip, spellID)) then
            GameTooltip:AddLine(name, 1, 1, 1)
        end
        if not known() then GameTooltip:AddLine(L["You haven't learned this yet."], 1, 0.4, 0.4) end
        GameTooltip:AddLine(self:GetChecked() and L["Shown. Click to hide."] or L["Hidden. Click to show."], 0.4, 1, 0.4)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local r, g, b = getClassColor()
    c.show = function(on)
        c:SetChecked(on)
        tex:SetDesaturated(not on)
        tex:SetAlpha(on and 1 or 0.45)
        if on then color(r, g, b, 1) else color(0.25, 0.25, 0.25, 0.8) end
    end
    return c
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
    local b = CreateFrame("Button", "ClassHelperForeverMinimapButton", Minimap)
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
    icon:SetTexture("Interface\\AddOns\\ClassHelperForever\\Media\\Logo")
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
        GameTooltip:AddLine("Class Helper Forever")
        GameTooltip:AddLine(L["Click: options"], 1, 1, 1)
        GameTooltip:AddLine(L["Drag: move this button"], 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    placeMinimapButton()
    updateMinimapButton()
end

local function buildConfig()
    local theme = ns.themes[select(2, UnitClass("player"))]
    local r, g, b = getClassColor()
    local tr, tg, tb = getTextColor()
    local frameName = "ClassHelperForeverConfig" .. spec
    local f = CreateFrame("Frame", frameName, UIParent)
    f:SetWidth(WIN_W) -- height set at the end
    f:SetPoint("TOP", UIParent, "TOP", 0, -40)
    f:Hide()
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, frameName) -- Escape closes it

    local function label(font, x, y, s, width)
        local t = f:CreateFontString(nil, "OVERLAY", font)
        t:SetPoint("TOPLEFT", x, y)
        if width then
            t:SetWidth(width)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
        end
        t:SetText(s)
        return t
    end
    local function heading(x, y, s)
        local t = label("GameFontNormal", x, y, s)
        t:SetTextColor(tr, tg, tb)
        return t
    end

    -- Header: crest, class and motto.
    local crest = CreateFrame("Frame", nil, f)
    crest:SetSize(56, 56)
    crest:SetPoint("TOPLEFT", INSET, -24)
    local glow = crest:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(GLOW)
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(r, g, b)
    glow:SetSize(108, 108)
    glow:SetPoint("CENTER")
    local emblem = crest:CreateTexture(nil, "ARTWORK")
    emblem:SetAllPoints()
    local class = select(2, UnitClass("player"))
    if atlasInfo("classicon-" .. class:lower()) then
        emblem:SetAtlas("classicon-" .. class:lower())
    else
        emblem:SetTexture("Interface\\Icons\\" .. theme.icons[spec])
    end
    label("GameFontNormalHuge", INSET + 70, -28, (UnitClass("player"))):SetTextColor(tr, tg, tb)
    label("GameFontHighlight", INSET + 70, -56, L[theme.motto]):SetAlpha(0.8)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -14, -14)
    close:SetScript("OnClick", function() f:Hide() end)

    -- Specs: follow the talents, or a fixed one.
    local function chooseSpec(n)
        return function()
            if InCombatLockdown() then say(L["Not possible in combat."]) return end
            sound("IG_CHARACTER_INFO_TAB")
            cdb.spec = n
            refreshLayout()
            refreshConfig()
        end
    end
    local tabW = (COL_W - 3 * 6) / 4
    local auto = flatButton(f, L["Automatic"], tabW, 28, chooseSpec(nil))
    auto:SetPoint("TOPLEFT", INSET, -92)
    local tabs = {}
    for i, name in ipairs(cls.specs) do
        tabs[i] = flatButton(f, L[name], tabW, 28, chooseSpec(i), "Interface\\Icons\\" .. theme.icons[i])
        tabs[i]:SetPoint("TOPLEFT", INSET + i * (tabW + 6), -92)
    end
    local line = fade(f, "ARTWORK", 0, "HORIZONTAL", r, g, b, 0.9, 0)
    line:SetPoint("TOPLEFT", INSET, -128)
    line:SetSize(WIN_W - 2 * INSET, 2)

    -- Elements: on/off, position and scale.
    local COL_X, COL_Y, COL_S = INSET + 212, INSET + 328, INSET + 444
    heading(INSET, -138, L["Element"])
    heading(COL_X, -138, "X")
    heading(COL_Y, -138, "Y")
    heading(COL_S, -138, L["Scale"])
    local shows, elementChecks = {}, {}
    local y = -156
    for _, def in ipairs(ELEMENTS) do
        if def.available() then
            local key = def.key
            local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
            c:SetSize(24, 24)
            c:SetPoint("TOPLEFT", INSET - 4, y + 2)
            c:SetScript("OnClick", function(self)
                if InCombatLockdown() then
                    say(L["Not possible in combat."])
                else
                    sdb.elements[key] = self:GetChecked() and true or false
                    rebuild(false)
                end
                refreshConfig()
            end)
            elementChecks[key] = c
            label("GameFontHighlight", INSET + 24, y - 4, def.label(), 180)
            shows[#shows + 1] = numberControl(f, COL_X, y, 5, 1, "%d",
                function() return (posOf(key)) end, function(v) setPos(key, v, nil, nil) end)
            shows[#shows + 1] = numberControl(f, COL_Y, y, 5, 1, "%d",
                function() return (select(2, posOf(key))) end, function(v) setPos(key, nil, v, nil) end)
            shows[#shows + 1] = numberControl(f, COL_S, y, 0.1, 0.05, "%.2f",
                function() return (select(3, posOf(key))) end, function(v) setPos(key, nil, nil, v) end)
            y = y - ROW_H
        end
    end

    -- Spell icons to switch on and off.
    local toggles = {} -- { button, kind, entry }
    local function toggleGrid(titleText, kind, describe)
        local items = cls[kind]
        if #items == 0 then return end
        heading(INSET, y - 6, titleText)
        y = y - 24
        for i, item in ipairs(items) do
            local icon, name, spellID, known = describe(item)
            local c = spellToggle(f, icon, name, spellID, known, function(self)
                if InCombatLockdown() then
                    say(L["Not possible in combat."])
                else
                    sdb[kind][item.key] = self:GetChecked() and true or false
                    rebuild(false)
                end
                refreshConfig()
            end)
            local col, row = (i - 1) % TOGGLES_PER_ROW, math.floor((i - 1) / TOGGLES_PER_ROW)
            c:SetPoint("TOPLEFT", INSET + col * (TOGGLE + TOGGLE_GAP), y - row * (TOGGLE + TOGGLE_GAP))
            toggles[#toggles + 1] = { c, kind, item }
        end
        y = y - math.ceil(#items / TOGGLES_PER_ROW) * (TOGGLE + TOGGLE_GAP)
    end
    local function describeAura(entry)
        local g = cls.groups[entry.key]
        return iconFor(entry.key), groupLabel(entry.key), g.ids[1], function() return true end
    end
    toggleGrid(L["Cooldowns"], "cooldowns", function(cd)
        local id = resolveSpell(cd) or cd.spells[1][1]
        return C_Spell and readable(C_Spell.GetSpellTexture, id) or QUESTION, cooldownLabel(cd), id,
            function() return resolveSpell(cd) ~= nil end
    end)
    toggleGrid(L["Debuffs on the target"], "dots", describeAura)
    toggleGrid(L["Procs (only while active)"], "procs", describeAura)

    -- Footer.
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", INSET, y - 8)
    hint:SetWidth(COL_W)
    hint:SetJustifyH("LEFT")
    hint:SetAlpha(0.65)
    hint:SetText(L["X/Y = offset from the screen center. +/- moves by 5, with Shift by 1. Click Move to drag the elements with the mouse, Lock to fix them in place."])
    local height = -y + 8 + 32 + 62
    f:SetHeight(height)
    local resetBtn = flatButton(f, L["Reset all"], 150, 26, resetAll)
    resetBtn:SetPoint("BOTTOMLEFT", INSET, 26)
    local mm = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    mm:SetSize(24, 24)
    mm:SetPoint("LEFT", resetBtn, "RIGHT", 16, 0)
    local mmText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mmText:SetPoint("LEFT", mm, "RIGHT", 2, 0)
    mmText:SetText(L["Show minimap button"])
    mm:SetScript("OnClick", function(self)
        db.minimap.hide = not self:GetChecked()
        updateMinimapButton()
    end)
    -- Move/Lock: unlocks the elements for dragging, or locks them again. Closing the window locks them too.
    local moveBtn = flatButton(f, L["Move"], 150, 26, function() setMoving(not moving, true) end)
    moveBtn:SetPoint("BOTTOMRIGHT", -INSET, 26)

    -- Backdrop: the art, darkened under the controls and toward the bottom.
    local art = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    art:SetAllPoints()
    setArt(art, "talents-background-" .. theme.art[spec], WIN_W, height)
    local shade = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("BOTTOMLEFT")
    shade:SetWidth(400)
    shade:SetColorTexture(0.02, 0.02, 0.03, 0.72)
    local side = fade(f, "BACKGROUND", -7, "HORIZONTAL", 0.02, 0.02, 0.03, 0.72, 0)
    side:SetPoint("TOPLEFT", 400, 0)
    side:SetPoint("BOTTOMLEFT", 400, 0)
    side:SetWidth(300)
    local floor = fade(f, "BACKGROUND", -6, "VERTICAL", 0.02, 0.02, 0.03, 0.85, 0)
    floor:SetPoint("BOTTOMLEFT")
    floor:SetPoint("BOTTOMRIGHT")
    floor:SetHeight(120)
    if not addClassFrame(f, theme.frame) then addBorder(f, 2)(r * 0.8, g * 0.8, b * 0.8, 1) end

    -- The art and the crest's glow fade in when the window opens.
    local function fadeIn(region, duration)
        local ag = region:CreateAnimationGroup()
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(0)
        a:SetToAlpha(1)
        a:SetDuration(duration)
        return ag
    end
    local artIn, glowIn = fadeIn(art, 0.5), fadeIn(glow, 1.2)
    f:SetScript("OnShow", function()
        sound("IG_SPELLBOOK_OPEN")
        artIn:Play()
        glowIn:Play()
    end)

    f.refresh = function()
        for _, show in ipairs(shows) do show() end
        auto.setActive(cdb.spec == nil)
        for i, tab in ipairs(tabs) do tab.setActive(i == spec) end
        moveBtn.text:SetText(moving and L["Lock"] or L["Move"])
        moveBtn.setActive(moving)
        mm:SetChecked(not db.minimap.hide)
        for key, c in pairs(elementChecks) do c:SetChecked(sdb.elements[key] ~= false) end
        for _, t in ipairs(toggles) do t[1].show(enabled(t[2], t[3])) end
    end
    f:SetScript("OnHide", function()
        sound("IG_SPELLBOOK_CLOSE")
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
    if not config then
        config = configs[spec] or buildConfig()
        configs[spec] = config
    end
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
        t:SetText("Class Helper Forever")
        local d = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
        d:SetText(L["Set the elements' position and scale in the Class Helper window."])
        local b = makeButton(panel, L["Open options"], 200, 26, function() openConfig() end)
        b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)
        local category = Settings.RegisterCanvasLayoutCategory(panel, "Class Helper Forever")
        Settings.RegisterAddOnCategory(category)
    end)
    if not ok then log("settings: " .. errText(err)) end
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------

local function classDB(class)
    local c = db.classes[class] or {}
    db.classes[class] = c
    for _, k in ipairs({ "pos", "scale", "specs", "learned", "icons" }) do c[k] = c[k] or {} end
    return c
end

-- ShamanHelper, this addon's predecessor: switch it off, and take over its settings the first time.
local OLD_KEYS = { maelstrom = "stacks", shield = "buff", clearcasting = "free", flameShock = "dots",
    cooldowns = "cooldowns", imbue = "imbue", procs = "procs" }
local function importShamanHelper()
    local old = ShamanHelperDB
    if type(old) ~= "table" then return false end
    if C_AddOns and C_AddOns.DisableAddOn then pcall(C_AddOns.DisableAddOn, "ShamanHelper") end
    if db.imported then return true end
    db.imported = true
    local c = classDB("SHAMAN")
    for from, to in pairs(OLD_KEYS) do
        local p = old.pos and old.pos[from]
        if p and p.x and p.y then c.pos[to] = { x = p.x, y = p.y } end
        c.scale[to] = old.scale and old.scale[from]
    end
    for i = 1, 3 do
        c.specs[i] = { cooldowns = {}, procs = {} }
        for key, on in pairs(old.cdEnabled or {}) do c.specs[i].cooldowns[key] = on end
        for key, on in pairs(old.procEnabled or {}) do c.specs[i].procs[key] = on end
    end
    if old.minimap then db.minimap = { angle = old.minimap.angle, hide = old.minimap.hide } end
    return true
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local ev = CreateFrame("Frame")
local imported = false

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
        ClassHelperForeverDB = ClassHelperForeverDB or {}
        db = ClassHelperForeverDB
        db.classes = db.classes or {}
        db.log = db.log or {}
        imported = importShamanHelper()
        db.minimap = db.minimap or { angle = 225, hide = false }
        return
    end
    if event == "PLAYER_LOGIN" then
        local class = select(2, UnitClass("player"))
        cls = ns.classes[class]
        if not cls then
            ev:UnregisterAllEvents()
            return
        end
        cdb = classDB(class)
        useSpec()
        local api = apiReady()
        log("login " .. class .. ", build " .. tostring(readable(function() return (select(4, GetBuildInfo())) end))
            .. ", AuraContainer " .. tostring(api))
        if not api then
            say(L["|cffff4040AuraContainer API not found.|r Please report the output of /ch status."])
        end
        if imported then say(L["Class Helper replaces ShamanHelper: your settings were kept and ShamanHelper is now switched off. Type /reload to finish."]) end
        inCombat = InCombatLockdown()
        scanUnit("player")
        rebuild(true)
        makeMinimapButton()
        registerSettings()
        ev:RegisterUnitEvent("UNIT_AURA", "player")
        ev:RegisterUnitEvent("UNIT_PET", "player")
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
        for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED",
            "PLAYER_TALENT_UPDATE" }) do
            pcall(ev.RegisterEvent, ev, e)
        end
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
        scanUnit("player")
        if dirty then rebuild(false) end
    elseif event == "UNIT_PET" then
        -- A new pet: point its containers at it.
        if InCombatLockdown() then return end
        for _, c in ipairs(containers) do
            if c.chUnit == "pet" then pcall(c.SetUnit, c, "pet") end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        scanUnit("target")
        if dirty then refreshLayout() end
        refreshWarnings()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        scanUnit("target")
        if dirty then refreshLayout() end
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
    elseif event == "UNIT_INVENTORY_CHANGED" then
        updateImbues()
    elseif event:find("^SPELL_ACTIVATION") then
        onProcEvent(event, ...)
    elseif event == "SPELLS_CHANGED" or event:find("TALENT") or event:find("^TRAIT_CONFIG") then
        queueLayout()
    else
        refreshWarnings()
    end
end)
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

SLASH_CLASSHELPERFOREVER1 = "/ch"
SLASH_CLASSHELPERFOREVER2 = "/classhelper"
SLASH_CLASSHELPERFOREVER3 = "/sh" -- ShamanHelper's command
SlashCmdList.CLASSHELPERFOREVER = function(msg)
    if not cls then return end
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
        say("Status: " .. cls.specs[spec] .. " – " .. table.concat(db.status or {}, ", "))
        for key in pairs(cls.groups) do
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
        say(L["Commands: /ch (options), /ch move (unlock/lock elements), /ch minimap (button on/off), /ch scan (list auras + IDs), /ch status, /ch rebuild, /ch reset, /ch debug"])
    end
end
