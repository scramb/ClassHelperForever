-- One run: a level 60 character of TEST_CLASS with its points in tree TEST_SPEC.
local function eq(got, want, what)
    if got ~= want then error(what .. ": got " .. tostring(got) .. ", want " .. tostring(want), 2) end
end
local cls = NS.classes[TEST_CLASS]

-- Every text has a German translation.
local missing = {}
if TEST_LOCALE == "deDE" then
    getmetatable(NS.L).__index = function(_, k) missing[#missing + 1] = k return k end
end

if TEST_CLASS == "SHAMAN" then
    ShamanHelperDB = { pos = { maelstrom = { x = 11, y = 22 }, flameShock = { x = 33, y = 44 } }, scale = { shield = 1.5 },
        cdEnabled = { shocks = false }, procEnabled = { riptide = true }, minimap = { angle = 90, hide = false } }
end
WORLD.spent = { 5, 5, 5 }
WORLD.spent[TEST_SPEC] = 31
FireEvent("ADDON_LOADED", "ClassHelperForever")
FireEvent("PLAYER_LOGIN")

if not cls then -- a class the addon doesn't know: stays silent
    eq(#WORLD.chat, 0, "messages")
    SlashCmdList.CLASSHELPERFOREVER("")
    return
end

local db = ClassHelperForeverDB
local cdb = db.classes[TEST_CLASS]
eq(cdb.lastSpec, TEST_SPEC, "detected spec")

local function checkBuild(when)
    assert(#db.status > 0, when .. ": nothing was built")
    for _, line in ipairs(db.status) do assert(line:find("ok|r", 1, true), when .. ": " .. line) end
end
checkBuild("login")
if TEST_CLASS == "SHAMAN" then
    eq(cdb.pos.stacks.x, 11, "imported position")
    eq(cdb.pos.dots.y, 44, "imported position")
    eq(cdb.scale.buff, 1.5, "imported scale")
end

local function has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end
local function root(key) return _G["ClassHelperForever_" .. key] end
local function pickFor(list, spec) for _, e in ipairs(list) do if has(e.specs, spec) then return e end end end

-- Data: keys are unique and refer to groups; at most one stacks/buff/free entry per spec; something for every spec.
for _, list in ipairs({ "stacks", "buff", "free", "dots", "procs" }) do
    local seen = {}
    for _, e in ipairs(cls[list]) do
        assert(cls.groups[e.key], list .. ": no group " .. e.key)
        assert(not seen[e.key], list .. ": " .. e.key .. " twice")
        seen[e.key] = true
    end
end
for _, list in ipairs({ "stacks", "buff", "free" }) do
    for s = 1, 3 do
        local n = 0
        for _, e in ipairs(cls[list]) do if has(e.specs, s) then n = n + 1 end end
        assert(n <= 1, list .. ": " .. n .. " entries for spec " .. s)
        eq(root(list):IsShown() and s == TEST_SPEC, pickFor(cls[list], s) ~= nil and s == TEST_SPEC, list .. " shown")
    end
end

-- Warnings.
local function warnings()
    local n = {}
    for _, f in ipairs(WORLD.frames) do
        if f.kind == "Frame" and f:IsVisible() then
            for _, key in ipairs({ "buff", "dots" }) do
                local p = f.parent
                while p and p ~= root(key) do p = p.parent end
                if p and f.isWarning then n[key] = (n[key] or 0) + 1 end
            end
        end
    end
    return n.buff or 0, n.dots or 0
end
local buff = pickFor(cls.buff, TEST_SPEC)
local dots = 0
for _, e in ipairs(cls.dots) do if has(e.specs, TEST_SPEC) and not e.quiet then dots = dots + 1 end end
local function expect(b, d, when)
    local gb, gd = warnings()
    eq(gb, b, when .. ": buff warnings")
    eq(gd, d, when .. ": debuff warnings")
end
local outside = (buff and not buff.combat) and 1 or 0
expect(outside, 0, "out of combat")
WORLD.mounted = true
WORLD.tickers[1]()
expect(0, 0, "mounted")
WORLD.mounted = false
WORLD.target = "enemy"
FireEvent("PLAYER_TARGET_CHANGED")
expect(outside, 0, "target, out of combat")
FireEvent("PLAYER_REGEN_DISABLED")
WORLD.combat = true
expect(buff and 1 or 0, dots, "fight")
WORLD.target = "friend"
FireEvent("PLAYER_TARGET_CHANGED")
expect(buff and 1 or 0, 0, "friendly target")
FireEvent("SPELL_UPDATE_COOLDOWN")
FireEvent("UNIT_AURA", "player", { addedAuras = {} })
FireEvent("SPELLS_CHANGED") -- must not build in combat (the mock's AddAuraSlot would fail)
WORLD.combat = false
FireEvent("PLAYER_REGEN_ENABLED")
WORLD.target = nil
expect(outside, 0, "after the fight")
checkBuild("after the fight")

-- Options: every check box toggles and toggles back; the window fits the screen.
local function window() return _G["ClassHelperForeverConfig" .. cdb.lastSpec] end
SlashCmdList.CLASSHELPERFOREVER("")
assert(window():IsShown(), "options closed")
assert(window().h <= 740, "options window too high: " .. window().h)
local theme = NS.themes[TEST_CLASS]
assert(theme and theme.frame and #theme.art == 3 and #theme.icons == 3, "incomplete theme")
eq(table.concat(WORLD.unknownAtlases, ", "), "", "atlases the game does not know")
local boxes = {}
for _, f in ipairs(WORLD.frames) do if f.kind == "CheckButton" then boxes[#boxes + 1] = f end end
for _, box in ipairs(boxes) do
    local was = box.checked
    for _ = 1, 2 do
        box.checked = not box.checked
        box.scripts.OnClick(box)
        checkBuild("options")
    end
    eq(box.checked, was, "check box")
end

-- Respec: other tree, other layout, other window; a fixed spec beats the talents.
local other = TEST_SPEC % 3 + 1
WORLD.spent = {}
WORLD.spent[other] = 20
local old = window()
FireEvent("TRAIT_CONFIG_UPDATED")
eq(cdb.lastSpec, other, "spec after respec")
checkBuild("respec")
assert(window() ~= old and window():IsShown() and not old:IsShown(), "options window after respec")
local builds = #WORLD.slots
FireEvent("SPELLS_CHANGED")
eq(#WORLD.slots, builds, "no rebuild without a change")
cdb.spec = TEST_SPEC
FireEvent("SPELLS_CHANGED")
eq(cdb.lastSpec, TEST_SPEC, "fixed spec")
cdb.spec = nil
WORLD.spent = {}
FireEvent("SPELLS_CHANGED")
eq(cdb.lastSpec, TEST_SPEC, "without points the last spec stays")

-- A new rank of a known aura is learned by name.
for key, g in pairs(cls.groups) do
    if g.unit == "player" then
        WORLD.auras["player " .. g.filter] = { { name = "Spell " .. g.ids[1], spellId = 99999999, icon = 1 } }
        FireEvent("UNIT_AURA", "player", { addedAuras = { 1 } })
        assert(cdb.learned[key] and cdb.learned[key][99999999], "not learned: " .. key)
        WORLD.auras = {}
        break
    end
end

-- Nothing learned yet: no warnings, no cooldowns.
WORLD.known = false
FireEvent("SPELLS_CHANGED")
FireEvent("PLAYER_REGEN_DISABLED")
WORLD.target = "enemy"
FireEvent("PLAYER_TARGET_CHANGED")
expect(0, 0, "no spells")
FireEvent("PLAYER_REGEN_ENABLED")

for _, cmd in ipairs({ "move", "move", "minimap", "scan", "status", "rebuild", "debug", "debug", "reset", "help", "", "" }) do
    SlashCmdList.CLASSHELPERFOREVER(cmd)
end
for _, fn in ipairs(WORLD.tickers) do fn() end

if TEST_CLASS == "SHAMAN" then
    assert(WORLD.disabled.ShamanHelper, "ShamanHelper still on")
    eq(cdb.scale.buff, nil, "reset scale") -- /ch reset above
    eq(db.minimap.angle, 90, "minimap angle")
    eq(cdb.specs[1].cooldowns.shocks, false, "cooldown choice")
    eq(cdb.specs[3].procs.riptide, true, "proc choice")
end
eq(table.concat(missing, " | "), "", "missing translations")
