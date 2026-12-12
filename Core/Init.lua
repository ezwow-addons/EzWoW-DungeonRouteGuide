--===========================================================================
-- EzWoW - Dungeon Route Guide
-- Core/Init.lua : Safe Value Guards, GUID Parsers & Item Query Helpers
--===========================================================================
local _, ns = ...
local type, pairs, ipairs, tonumber, tostring, select, pcall = type, pairs, ipairs, tonumber, tostring, select, pcall

local CoreUtilities = ns.CoreUtilities or {}
ns.CoreUtilities = CoreUtilities

function CoreUtilities.pass(ok, ...)
    if ok then return ... end
end

function ns.UnwrapSafeValue(fn, ...)
    if type(fn) ~= "function" then return end
    return CoreUtilities.pass(pcall(fn, ...))
end

function ns.IsReadableValue(v)
    if v == nil then return false end
    if issecretvalue then
        local ok, secret = pcall(issecretvalue, v)
        if not ok or secret then return false end
    end
    if canaccessvalue then
        local ok, can = pcall(canaccessvalue, v)
        if not ok or not can then return false end
    end
    return true
end

function ns.CoerceSafeString(v)
    if ns.IsReadableValue(v) and type(v) == "string" then return v end
end

function ns.CoerceSafeNumber(v)
    if ns.IsReadableValue(v) and type(v) == "number" and v == v then return v end
end

function ns.IsTruthySafeValue(v)
    return ns.IsReadableValue(v) and v == true
end

function ns.NpcIDFromGUID(guid)
    guid = ns.CoerceSafeString(guid)
    if not guid then return end
    local kind, entityID = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(entityID) end
end

function ns.InstanceUIDFromGUID(guid)
    guid = ns.CoerceSafeString(guid)
    if not guid then return end
    local kind, zone = guid:match("^(%a+)%-%d+%-%d+%-%d+%-(%d+)%-%d+")
    if kind == "Creature" or kind == "Vehicle" then return zone end
end

function ns.UnitNpcID(unit)
    return ns.NpcIDFromGUID(ns.UnwrapSafeValue(UnitGUID, unit))
end

function ns.Normalize(s)
    s = ns.CoerceSafeString(s)
    if not s then return end
    return (s:lower():gsub("[%s%p]", ""))
end

-- Printing to chat in combat can taint the chat history, so lines written in
-- combat are held (up to MAX_HELD) and printed when combat ends.
local heldLines, MAX_HELD = {}, 20

local function writeLine(text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffea837e[EzWoW - Dungeon Route Guide]|r " .. text)
    end
end

function ns.Print(msg)
    local text = ns.IsReadableValue(msg) and tostring(msg) or "?"
    if ns.IsTruthySafeValue(ns.UnwrapSafeValue(InCombatLockdown)) then
        if #heldLines < MAX_HELD then heldLines[#heldLines + 1] = text end
        return
    end
    writeLine(text)
end

local printFlush = CreateFrame("Frame")
pcall(printFlush.RegisterEvent, printFlush, "PLAYER_REGEN_ENABLED")
printFlush:SetScript("OnEvent", function()
    if #heldLines == 0 then return end
    local lines = heldLines
    heldLines = {}
    for _, text in ipairs(lines) do writeLine(text) end
end)

function ns.FormatEnabledStateLabel(v)
    return v and ("|cff55ff55" .. ns.L.ON .. "|r") or ("|cffff5555" .. ns.L.OFF .. "|r")
end

function ns.InCombat()
    return ns.IsTruthySafeValue(ns.UnwrapSafeValue(InCombatLockdown))
end

ns.itemMissing, ns.itemAsked, ns.itemFallback = {}, {}, {}
local ITEM_WAIT = 12   

-----------------------------------------------------------------------------
-- Shared data (EzWoW-Data, optional)
-- When EzWoW-Data is installed and its table format matches, the dungeon rows (bosses, kill
-- order, loot, quests) and the loot names (name, quality, icon) come from its Dungeons
-- module; until it is loaded (never during combat; EzWoW_Data.Load waits for the combat to
-- end) and whenever it is missing, the bundled Data/DungeonData.lua rows and
-- Data/LootNames.lua are used. The shared rows are merged into this addon's own dungeon
-- tables, which keep their identity and the parts that stay here (step tips and sources,
-- dungeon notes, map geometry). Shared values are used as they are; a step's name table is
-- copied only when a name learned in game is written into it (ns.OwnStepName). The shared
-- tables are only read, never changed.
-----------------------------------------------------------------------------
local SHARED_FORMAT = 2
-- data fields a shared row may leave out (cleared here too when it does)
local DUNGEON_OPTIONAL = { "quests", "trash", "trashGroups", "subzones", "resetNames" }
local STEP_FIELDS = { "id", "n", "kind", "npc", "model", "name", "loot", "lootFactions", "quest", "quests", "optional",
    "unconfirmed", "outside", "aliases", "group", "faction" }

local function sharedAPI()
    local D = _G.EzWoW_Data
    if type(D) == "table" and D.formatVersion == SHARED_FORMAT and type(D.Load) == "function"
        and type(D.Peek) == "function" then
        return D
    end
    return nil
end

-- step name tables that still belong to the shared rows (weak keys)
local sharedStepNames = setmetatable({}, { __mode = "k" })

-- Before a learned name is written into a step's name table: copy it if it is a shared one.
function ns.OwnStepName(step)
    local t = step and step.name
    if type(t) ~= "table" or not sharedStepNames[t] then return end
    local o = {}
    for lang, text in pairs(t) do o[lang] = text end
    step.name = o
end

-- Builds everything first and only then writes into d, so a bad row leaves d as it was.
local function mergeDungeon(d, sd)
    local fields = {}
    for k, v in pairs(sd) do
        if k ~= "steps" and k ~= "notes" and k ~= "key" then fields[k] = v end
    end
    local own = {}
    for _, s in ipairs(d.steps or {}) do
        if s.id then own[s.id] = s end
    end
    local steps = {}
    for i, ss in ipairs(sd.steps) do
        if type(ss) ~= "table" or ss.id == nil then return false end
        local row = {}
        for k, v in pairs(ss) do
            if k ~= "tip" and k ~= "from" then row[k] = v end
        end
        steps[i] = { own[ss.id] or {}, row }
    end
    if #steps == 0 then return false end
    -- write
    for k, v in pairs(fields) do d[k] = v end
    for _, k in ipairs(DUNGEON_OPTIONAL) do
        if fields[k] == nil then d[k] = nil end
    end
    d.steps = d.steps or {}
    for i = #d.steps, 1, -1 do d.steps[i] = nil end
    for i, pair in ipairs(steps) do
        local s, row = pair[1], pair[2]
        for _, k in ipairs(STEP_FIELDS) do s[k] = nil end
        for k, v in pairs(row) do s[k] = v end
        if type(s.name) == "table" then sharedStepNames[s.name] = true end
        -- same rule as Data/MinimapData.lua: a step without a map spot is unconfirmed; so is one whose spot is
        -- only an estimate (approx: marked where it is said to be, e.g. somewhere in a cave)
        if d.bliz and s.kind ~= "fork" and not s.outside then
            local p = d.bliz.steps and d.bliz.steps[s.id]
            s.unconfirmed = (not (p and p.pos) or p.approx) and true or nil
        end
        d.steps[i] = s
    end
    d._npcStepIndex, d._nameStepIndex, d.flowGeo = nil, nil, nil
    if ns.ApplyDungeonMemberRules then ns.ApplyDungeonMemberRules(d) end
    return true
end

local function useSharedDungeons(D)
    local m = D.Peek("Dungeons")
    if type(m) ~= "table" or m.formatVersion ~= SHARED_FORMAT then return end
    local list, loot = m.list, m.loot
    if type(list) ~= "table" or not ns.Dungeons then return end
    -- loot names, quality and icons (same shape as Data/LootNames.lua); the bundled
    -- tables come with every release (never older), so the shared ones only stand
    -- in for missing ones
    if type(loot) == "table" and next(loot) ~= nil and (type(ns.LootNames) ~= "table" or next(ns.LootNames) == nil) then
        ns.LootNames = loot
    end
    local byKey = {}
    for _, sd in ipairs(list) do
        if type(sd) == "table" and sd.key and type(sd.steps) == "table" then byKey[sd.key] = sd end
    end
    -- only dungeons this addon has a map for; the others keep their bundled rows
    local changed = false
    for _, d in ipairs(ns.Dungeons) do
        local sd = byKey[d.key]
        if sd and not (type(d.steps) == "table" and #d.steps > 0) then
            local ok, merged = pcall(mergeDungeon, d, sd)
            changed = changed or (ok and merged)
        end
    end
    if not changed then return end
    ns.usingSharedDungeons = true
    -- names learned in game are kept over the data (same as at login)
    local tracker = ns.DungeonProgressTracker
    if ns.db and tracker and tracker.commitLearnedNames then pcall(tracker.commitLearnedNames) end
    if ns.ready and ns.RefreshAll then pcall(ns.RefreshAll) end
end

-- The map a dungeon of several floors opens on: the page that draws every floor, with every boss and the whole
-- way on it; the floors stay in the floor list as layers (2026-11-29 user: "다겹치게 그리고 레이어층을 선택할수
-- 있게", "기본 다 겹치게", "추천대로 진행해줘"; first tried as a second list entry "스칼로맨스 (한 장)").
-- ns.AllFloors[key] = { page = the page whose picture draws every floor, marks = each step's spot on it }
-- (the spots come from the building's coordinates: tools/dungeon_data, B.to_page(page, B.to_local(step page, pos))).
-- Scholomance already has a native overview. The other maps use the shared floor frames in Views3D.lua.
-- offsets[floor page] = where that page's picture lies on the all-floors page (all px = page px + offset; the
-- pages of one building are cut from one drawing at one scale). A picked floor is shown in the all-floors
-- page's frame, at its own place, so the map does not jump: only the other floors go
-- (2026-11-29 user: "레이어 선택하면 전체 기준에서 위치는 그대로고 선택한 레이어만 남는걸로").
ns.AllFloors = {
    scholo = { page = "f1", offsets = { f2 = { 70.83, 83.59 }, f3 = { 349.18, 99.57 }, f4 = { 3.31, 67.86 } }, marks = {
        s1 = { 220.2, 13.8 }, s2 = { 262.1, 106.2 }, s3 = { 36.2, 467.0 }, s4 = { 176.9, 341.9 }, s5 = { 126.8, 692.8 },
        s6 = { 125.5, 650.2 }, s7 = { 413.3, 469.3 }, s8 = { 600.2, 278.1 }, s9 = { 406.7, 92.8 }, s10 = { 412.8, 436.0 },
        s11 = { 407.6, 110.7 }, s12 = { 591.4, 285.2 }, s13 = { 420.2, 281.1 } } },
}
local ALL_NAME = { ko = "전체", en = "All floors", de = "Alle Ebenen", fr = "Tous les étages", es = "Todas las plantas",
    ru = "Все этажи", zhCN = "全部楼层", zhTW = "全部樓層" }
local BASE_MAP_NAME = { ko = "기본 지도", en = "Base map", de = "Grundkarte", fr = "Carte de base",
    es = "Mapa base", ru = "Основная карта", zhCN = "基础地图", zhTW = "基礎地圖" }

local function addGeneratedOverview(b, spec, legs)
    local view = spec.view
    local offsets = { all = { 0, 0, 1 } }
    for _, p in ipairs(b.pages) do
        local t = spec.offsets[p.key]
        if t then
            local x, y, scale = t[1], t[2], t[3]
            offsets[p.key] = t
            p.view = { (view[1] - x) / scale, (view[2] - y) / scale, view[3] / scale, view[4] / scale }
            if p.name and p.name.ko == ALL_NAME.ko then p.name = BASE_MAP_NAME end
        end
    end
    local function project(page, pos)
        local t = offsets[page]
        if t and pos then
            return { pos[1] * t[3] + t[1], pos[2] * t[3] + t[2] }
        end
    end
    local path = "Interface\\AddOns\\EzWoW-DungeonRouteGuide\\Views3D\\" .. spec.file
    local tile = { path, view[1], view[2], view[3], view[4] }
    table.insert(b.pages, 1, { key = "all", name = ALL_NAME, view = view, grid = { px = true, tiles = { tile } } })
    local marks = {}
    for id, step in pairs(b.steps or {}) do marks[id] = project(step.page, step.pos) end
    local start = b.start and project(b.start.page, b.start.pos)
    b.all = { key = "all", marks = marks, offsets = offsets, start = start, composed = true }
    for i = 1, #legs do
        local leg = legs[i]
        local t = offsets[leg.page]
        if t then
            local points = {}
            for j = 1, #leg.pts, 2 do
                points[j] = leg.pts[j] * t[3] + t[1]
                points[j + 1] = leg.pts[j + 1] * t[3] + t[2]
            end
            legs[#legs + 1] = { to = leg.to, page = "all", pts = points, out = leg.out }
        end
    end
end

-- adds the "all floors" page (key "all", first in the floor list) and the way's pieces on it; -> how many dungeons
function ns.AddAllFloorPages()
    local added = 0
    for key, spec in pairs(ns.AllFloors or {}) do
        local d = ns.DungeonByKey and ns.DungeonByKey[key]
        local b = d and d.bliz
        local legs = ns.RoutePaths and ns.RoutePaths[key]
        if type(b) == "table" and not b.all and type(b.pages) == "table" and type(legs) == "table" then
            local from
            for _, p in ipairs(b.pages) do
                if p.key == spec.page then from = p end
            end
            if from then
                local all = {}
                for k, v in pairs(from) do all[k] = v end
                -- (no sub-zones of its own: standing somewhere never picks this page, only its floor's)
                all.key, all.name, all.areas, all.areaSet = "all", ALL_NAME, nil, nil
                table.insert(b.pages, 1, all)
                local copies = {}
                for _, leg in ipairs(legs) do
                    if leg.page == spec.page then
                        local copy = {}
                        for k, v in pairs(leg) do copy[k] = v end
                        copy.page = "all"
                        copies[#copies + 1] = copy
                    end
                end
                for _, copy in ipairs(copies) do legs[#legs + 1] = copy end
                -- every floor in the all-floors page's frame (same spot on screen, same scale)
                local offsets = { all = { 0, 0 } }
                for _, p in ipairs(b.pages) do
                    if p ~= all then
                        local off = (spec.offsets and spec.offsets[p.key]) or { 0, 0 }
                        offsets[p.key] = off
                        if type(from.view) == "table" then
                            p.view = { from.view[1] - off[1], from.view[2] - off[2], from.view[3], from.view[4] }
                        end
                    end
                end
                if type(from.view) == "table" then all.view = { from.view[1], from.view[2], from.view[3], from.view[4] } end
                -- (from: the page it was made of; the entrance of that page shows on this one too)
                b.all = { key = "all", from = spec.page, marks = spec.marks, offsets = offsets }
                added = added + 1
            end
        end
    end
    for key, spec in pairs(ns.OverviewMaps or {}) do
        local d = ns.DungeonByKey and ns.DungeonByKey[key]
        local b = d and d.bliz
        local legs = ns.RoutePaths and ns.RoutePaths[key]
        if b and b.pages and #b.pages > 1 and not b.all and legs then
            addGeneratedOverview(b, spec, legs)
            added = added + 1
        end
    end
    return added
end

-- called once the addon is loaded (out of combat, or the load waits for the combat to end)
function ns.LoadSharedData()
    pcall(ns.AddAllFloorPages)
    -- the dungeon list for the other EzWoW addons, read only (the flight map's dungeon
    -- entrances); its rows have the shape of the shared Dungeons module's list
    if type(ns.Dungeons) == "table" then _G.EzWoWDungeonRouteGuideDungeons = ns.Dungeons end
    -- with the bundled loot names and every dungeon's route the shared module is not
    -- loaded at all (memory)
    local complete = type(ns.LootNames) == "table" and next(ns.LootNames) ~= nil and type(ns.Dungeons) == "table"
    if complete then
        for _, d in ipairs(ns.Dungeons) do
            if not (type(d.steps) == "table" and #d.steps > 0) then complete = false break end
        end
    end
    if complete then return end
    local D = sharedAPI()
    if not D then return end
    pcall(D.Load, "Dungeons", function(_, ok) if ok then useSharedDungeons(D) end end)
end

-- { koKR name, enUS name, quality, icon } of a route guide drop, or nil (shape of Data/LootNames.lua)
function ns.GetLootFallback(entityID)
    if entityID == nil then return nil end
    return ns.LootNames and ns.LootNames[entityID]
end

-- The server sends an item's data only after someone has found it, so a real drop can stay unknown to the client.
-- Such items fall back to the names shipped in Data/LootNames.lua (or EzWoW-Data) instead of showing as missing.
local function useFallback(entityID)
    if ns.GetLootFallback(entityID) then ns.itemFallback[entityID] = true; ns.itemMissing[entityID] = nil; return true end
    return false
end

-- An item is "missing" only when the game says so (no such item, or a failed load). A slow answer is
-- not: a long loot list is answered a few items at a time, and its last names came after the old
-- 12 s limit had turned them into "#id (not in this game)" (2026-12-03 user). They stay "loading"
-- (asked again every few seconds) and show their name the moment it comes.
local ITEM_RETRY, ITEM_GIVE_UP = 5, 60
ns.itemSeen, ns.itemRequested = {}, {}

local function itemWaited(entityID)
    local asked = ns.itemAsked[entityID]
    if not asked then return 0 end
    local currentTime = ns.CoerceSafeNumber(ns.UnwrapSafeValue(GetTime)) or 0
    return currentTime - asked
end

function ns.ItemState(entityID)
    local displayName = ns.ItemInfo(entityID)
    if displayName then ns.itemMissing[entityID] = nil; return "ok" end
    if ns.itemMissing[entityID] then return useFallback(entityID) and "ok" or "missing" end

    local exists = ns.UnwrapSafeValue(C_Item and C_Item.DoesItemExistByID, entityID)
    if ns.IsReadableValue(exists) and exists == false then
        if useFallback(entityID) then return "ok" end
        ns.itemMissing[entityID] = true; return "missing"
    end
    if not ns.itemAsked[entityID] then
        ns.itemAsked[entityID] = ns.CoerceSafeNumber(ns.UnwrapSafeValue(GetTime)) or 0
    elseif itemWaited(entityID) > ITEM_WAIT and useFallback(entityID) then
        return "ok"   -- the shipped name meanwhile; the game's own name replaces it when it comes
    end
    return "loading"
end

-- (an item still unanswered after a minute no longer holds the "loading n/m" bar; its row keeps
-- saying "loading" and fills in when the answer comes)
function ns.ItemProgress(ids)
    local settled, missing = 0, 0
    for _, entityID in ipairs(ids or {}) do
        local stateEntry = ns.ItemState(entityID)
        if stateEntry ~= "loading" or itemWaited(entityID) > ITEM_GIVE_UP then settled = settled + 1 end
        if stateEntry == "missing" then missing = missing + 1 end
    end
    return settled, #(ids or {}), missing
end

-- The game is asked once per item every few seconds, not on every redraw of a long list.
function ns.RequestItem(entityID)
    if not entityID then return end
    local currentTime = ns.CoerceSafeNumber(ns.UnwrapSafeValue(GetTime)) or 0
    local last = ns.itemRequested[entityID]
    if last and currentTime - last < ITEM_RETRY and currentTime >= last then return end
    ns.itemRequested[entityID] = currentTime
    ns.UnwrapSafeValue(C_Item and C_Item.RequestLoadItemDataByID, entityID)
end

function ns.ItemInfo(entityID)
    local resolveInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local displayName, link, quality, _, _, _, _, _, _, iconTex = ns.UnwrapSafeValue(resolveInfo, entityID)
    if not iconTex then iconTex = ns.UnwrapSafeValue((C_Item and C_Item.GetItemIconByID) or GetItemIcon, entityID) end
    if not ns.CoerceSafeString(displayName) then
        ns.RequestItem(entityID)

        displayName = ns.UnwrapSafeValue(C_Item and C_Item.GetItemNameByID, entityID)
        quality = quality or ns.UnwrapSafeValue(C_Item and C_Item.GetItemQualityByID, entityID)
    end
    if not ns.IsReadableValue(iconTex) or (type(iconTex) ~= "number" and type(iconTex) ~= "string") then iconTex = nil end
    displayName = ns.CoerceSafeString(displayName)
    -- a name once shown stays: the client forgets item data now and then, and the row must not
    -- fall back to "loading" for a moment
    local seen = ns.itemSeen[entityID]
    if displayName then
        if not seen then
            seen = {}
            ns.itemSeen[entityID] = seen
        end
        seen[1] = displayName
        seen[2] = ns.CoerceSafeString(link) or seen[2]
        seen[3] = ns.CoerceSafeNumber(quality) or seen[3]
        seen[4] = iconTex or seen[4]
    elseif seen then
        return seen[1], seen[2], seen[3], iconTex or seen[4]
    end
    if displayName then
        -- The stable display cache now owns the name. Drop the two pending timestamps.
        ns.itemAsked[entityID], ns.itemRequested[entityID] = nil, nil
        ns.itemMissing[entityID], ns.itemFallback[entityID] = nil, nil
    elseif ns.itemFallback[entityID] then
        local f = ns.GetLootFallback(entityID)     -- { ko, en, quality, icon }
        local loc = GetLocale and GetLocale()
        return (loc == "koKR" and f[1] ~= "" and f[1]) or f[2], nil, f[3], iconTex or f[4]
    end
    return displayName, ns.CoerceSafeString(link), ns.CoerceSafeNumber(quality), iconTex
end

function ns.QualityHex(q)
    local themeColor = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if themeColor and themeColor.hex then return themeColor.hex end
    return "|cffffffff"
end

function ns.FirstSentence(s)
    if type(s) ~= "string" then return "" end
    local first = s:match("^(.-[%.!?])%s") or s
    return first
end

function ns.QuestTitle(q)
    if ns.locale == "ko" then
        local titleStr = ns.CoerceSafeString(ns.UnwrapSafeValue(C_QuestLog and C_QuestLog.GetTitleForQuestID, q.id))
        if titleStr and titleStr:find("[\234-\237][\128-\191][\128-\191]") then return titleStr end
    end
    return ns.GetLocalizedText(q.name)
end

-----------------------------------------------------------------------------
-- Module Class Exports
-----------------------------------------------------------------------------
CoreUtilities.CoerceSafeNumber = ns.CoerceSafeNumber
CoreUtilities.FormatEnabledStateLabel = ns.FormatEnabledStateLabel
CoreUtilities.IsReadableValue = ns.IsReadableValue
CoreUtilities.UnwrapSafeValue = ns.UnwrapSafeValue
CoreUtilities.CoerceSafeString = ns.CoerceSafeString
CoreUtilities.IsTruthySafeValue = ns.IsTruthySafeValue
