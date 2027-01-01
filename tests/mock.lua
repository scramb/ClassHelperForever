-- Minimal stand-in for the WoW API. Unknown frame methods are no-ops, unknown globals stay errors.
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
tinsert = table.insert
date = os.date
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function GetLocale() return TEST_LOCALE end

WORLD = { unknownAtlases = {}, chat = {}, timers = {}, tickers = {}, frames = {}, slots = {}, auras = {}, known = true, spent = {},
    combat = false, mounted = false, dead = false, target = nil, disabled = {} }
print_real = print
function print(msg) WORLD.chat[#WORLD.chat + 1] = msg end

local widget = {}
widget.__index = function(_, k)
    local m = widget[k]
    if m then return m end
    if type(k) == "string" and k:match("^%u") then return function() end end
end
local function new(parent, kind)
    return setmetatable({ scripts = {}, shown = true, parent = parent, text = "", kind = kind, scale = 1 }, widget)
end
function widget:CreateTexture() return new(self) end
function widget:CreateFontString() return new(self) end
function widget:CreateAnimationGroup() return new(self) end
function widget:CreateAnimation() return new(self) end
function widget:GetStatusBarTexture() return new(self) end
function widget:SetText(t) assert(type(t) == "string", "SetText needs a string") self.text = t end
function widget:GetText() return self.text end
function widget:SetSize(w, h) assert(w > 0 and h > 0) self.w, self.h = w, h end
function widget:SetHeight(h) assert(h > 0) self.h = h end
function widget:SetWidth(w) assert(w > 0) self.w = w end
function widget:GetWidth() return self.w or 140 end
function widget:GetCenter() return 0, 0 end
function widget:GetFrameLevel() return 1 end
function widget:GetFrameStrata() return "MEDIUM" end
function widget:GetPoint() return "TOP", nil, "TOP", 7, -40 end
function widget:SetPoint(...) self.point = { ... } end
function widget:SetScale(s) self.scale = s end
function widget:GetScale() return self.scale end
function widget:GetEffectiveScale() return 1 end
function widget:SetScript(n, fn) self.scripts[n] = fn end
function widget:RegisterEvent(e) self.events = self.events or {} self.events[e] = true end
function widget:RegisterUnitEvent(e) self:RegisterEvent(e) end
function widget:UnregisterAllEvents() self.events = nil end
function widget:SetChecked(v) assert(type(v) == "boolean", "SetChecked needs a boolean") self.checked = v end
function widget:GetChecked() return self.checked end
function widget:IsShown() return self.shown end
function widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function widget:Show() self:SetShown(true) end
function widget:Hide() self:SetShown(false) end
function widget:SetShown(v)
    assert(type(v) == "boolean", "SetShown needs a boolean")
    local was = self.shown
    self.shown = v
    if was and not v and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function widget:AddAuraSlot(name, filter, opts)
    assert(self.kind == "AuraContainer" and not WORLD.combat)
    assert(next(opts.candidateFilters.includeSpellIDs), name .. " has no spell IDs")
    local button = new(self, "AuraButton")
    opts.initializeFrame(button)
    WORLD.slots[#WORLD.slots + 1] = { name = name, filter = filter, ids = opts.candidateFilters.includeSpellIDs, container = self, button = button }
end
function widget:SetUnit(u) self.unit = u end
function widget:SetApplicationBar(bar, o) assert(bar and o.maxApplications > o.minApplications) self.applications = o end
function widget:SetDurationBar(bar, o) assert(bar and o.direction) self.duration = o end
function CreateFrame(kind, name, parent)
    local f = new(parent, kind)
    WORLD.frames[#WORLD.frames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent, Minimap, GameTooltip = new(), new(), new()
UISpecialFrames, SlashCmdList = {}, {}
Enum = { StatusBarTimerDirection = { RemainingTime = 1 }, LuaCurveType = { Step = 1 } }

RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 0, g = 0.44, b = 0.87 } end })
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
SOUNDKIT = {}
-- TEST_SPEC 3 plays a client without the art: the window must still open.
C_Texture = { GetAtlasInfo = function(name)
    if TEST_SPEC == 3 then return nil end
    if not ATLASES[name:lower()] then
        WORLD.unknownAtlases[#WORLD.unknownAtlases + 1] = name
        return nil
    end
    return { file = 1, width = 1612, height = 774, leftTexCoord = 0, rightTexCoord = 0.79, topTexCoord = 0, bottomTexCoord = 0.38 }
end }

C_Timer = {
    After = function(_, fn) WORLD.timers[#WORLD.timers + 1] = fn end,
    NewTicker = function(_, fn) WORLD.tickers[#WORLD.tickers + 1] = fn end,
}
C_CurveUtil = { CreateCurve = function() return new() end }
C_Spell = {
    GetSpellName = function(id) return "Spell " .. id end,
    GetSpellTexture = function(id) return id end,
    GetSpellInfo = function() end,
    GetSpellCooldownDuration = function() return { EvaluateRemainingDuration = function() return 1 end } end,
}
C_AddOns = { IsAddOnLoaded = function() return true end, LoadAddOn = function() end,
    DisableAddOn = function(name) WORLD.disabled[name] = true end }
C_Item = { GetItemInfoInstant = function(id) return id, "", "", "", 1, 2 end }
C_UnitAuras = { GetAuraDataByIndex = function(unit, i, filter) return (WORLD.auras[unit .. " " .. filter] or {})[i] end }
C_ClassTalents = { GetActiveConfigID = function() return 1 end }
C_Traits = { GetGroupCurrencyInfo = function(_, trees)
    local out = {}
    for i, id in ipairs(trees) do
        out[i] = { traitNodeGroupID = id, currencyInfos = { { spent = WORLD.spent[i] or 0 } } }
    end
    return out
end }
function IsPlayerSpell() return WORLD.known end
function UnitClass() return TEST_CLASS, TEST_CLASS end
function UnitLevel() return 60 end
function UnitExists() return WORLD.target ~= nil end
function UnitCanAttack() return WORLD.target == "enemy" end
function UnitIsDead() return false end
function UnitIsDeadOrGhost() return WORLD.dead end
function IsMounted() return WORLD.mounted end
function InCombatLockdown() return WORLD.combat end
function IsShiftKeyDown() return false end
function GetBuildInfo() return "1.60.1", "71619", "", 16001 end
function GetInventoryItemID() return 1 end
function GetWeaponEnchantInfo() return false, nil, nil, nil, false, nil end

function RunTimers()
    local timers = WORLD.timers
    WORLD.timers = {}
    for _, fn in ipairs(timers) do fn() end
end
function FireEvent(event, ...)
    for _, f in ipairs(WORLD.frames) do
        if f.events and f.events[event] then f.scripts.OnEvent(f, event, ...) end
    end
    RunTimers()
end
