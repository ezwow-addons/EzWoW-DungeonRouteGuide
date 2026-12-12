--===========================================================================
-- EzWoW - Dungeon Route Guide
-- UI/DungeonMapWindow.lua : Interactive Dungeon Map Canvas, Flow Lines & 3D Boss Cards
--===========================================================================
local _, ns = ...

local DungeonRouteWindow = ns.DungeonRouteWindow or {}
ns.DungeonRouteWindow = DungeonRouteWindow
local L, translationHelper = ns.L, ns.GetLocalizedText
local unitState = ns.state

local HEADER, PAD, LISTW = 28, 6, 240
local LIST_CONTENT_W = LISTW - PAD - 24
local FOOT_H = 14
-- nothing sits on the map (2026-11-27 user): the floor picker goes beside the dungeon picker in the header (or on
-- a header row of its own when that has no room), the north badge and the fit button under the map next to the
-- legend. One legend row is LEGEND_ROW high; a narrow map wraps it.
local FLOOR_ROW, FLOOR_MIN, LEGEND_ROW = 24, 170, 18
local DD_W = 200            -- the dungeon box: one size for every dungeon (its list opens as wide as the map)
local BOX_MIN_W = 60        -- the narrowest the dungeon box and the area box get when they share a short row
local NEXT_MIN_W = 60       -- room the "next objective" tag needs beside the two boxes, else it is left out
-- entrance / exit door and floor change marks on the map (2026-11-27 user: smaller)
local DOOR_SIZE, LINK_SIZE = 10, 7
local MAP_PATH = "Interface\\AddOns\\EzWoW-DungeonRouteGuide\\Maps\\"
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"

local CAT = {
    entrance = { 0.30, 0.85, 0.45 },
    boss     = { 0.78, 0.14, 0.10 },
    rare     = { 0.66, 0.30, 0.90 },
    npc      = { 0.20, 0.50, 0.95 },
    quest    = { 0.95, 0.76, 0.10 },
    done     = { 0.38, 0.38, 0.38 },
    link     = { 0.70, 0.70, 0.70 },
}
-- Map marks drawn with the game's own map icons (atlases); the plain coloured circle stays as the fallback.
local MARK_ATLAS = {
    boss = "skull-gold", rare = "skull-silver", npc = "QuestRepeatableTurnin",
    quest = "QuestNormal", object = "VignetteLoot", entrance = "poi-door-down",
}
local QUEST_BADGE_ATLAS = "QuestNormal"
local function atlasExists(name)
    if not name or not (C_Texture and C_Texture.GetAtlasInfo) then return false end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
end
-- boss: gold skull, rare: silver skull (the white skull raid mark, tinted)
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local SKULL_COLOR = { ["skull-gold"] = { 1, 0.78, 0.18 }, ["skull-silver"] = { 0.80, 0.84, 0.92 } }
ns.SKULL_TEXTURE, ns.SKULL_COLOR = SKULL, SKULL_COLOR
-- size of a step's icon on the map; the skulls a little smaller (2026-11-25, user: the skulls were too big on
-- the maps, most of all on a big page like Blackrock Depths' one page)
local MAP_MARK_SIZE, MAP_SKULL_SIZE = 11, 10
DungeonRouteWindow.MAP_MARK_SIZE, DungeonRouteWindow.MAP_SKULL_SIZE = MAP_MARK_SIZE, MAP_SKULL_SIZE
ns.MARK_ATLAS = MARK_ATLAS
local atlasOk = {}
function DungeonRouteWindow.setMarkAtlas(tex, name)
    local skull = SKULL_COLOR[name]
    if skull then
        tex:SetTexture(SKULL)
        tex:SetVertexColor(skull[1], skull[2], skull[3], 1)
        return true
    end
    if tex.SetVertexColor then tex:SetVertexColor(1, 1, 1, 1) end
    if atlasOk[name] == nil then atlasOk[name] = atlasExists(name) end
    if not atlasOk[name] or not tex.SetAtlas then return false end
    tex:SetAtlas(name)
    return true
end
function DungeonRouteWindow.markAtlasFor(step)
    if step.kind == "object" then return MARK_ATLAS.object end
    return MARK_ATLAS[DungeonRouteWindow.resolveCategory(step)]
end

function DungeonRouteWindow.resolveCategory(step)
    if step.kind == "object" or step.kind == "task" then return "quest" end
    return CAT[step.kind] and step.kind or "boss"
end

local containerFrame, canvasFrame, map2DLayer, overlay, mapTex, noMapText, titleStr, footerRegion, legend, itemList, menu, picker
local markers, alts, links, rowWidgets, qrows, masks, tiles, questSpotPins = {}, {}, {}, {}, {}, {}, {}, {}
local hoveredQuestRow, questModFrame
local floorBtn, floorNext, floorList, floorRows = nil, nil, nil, {}
local dropdown, currentBtn
local cardLayout, anchorCard, buildCard, plotCard, buildFloorPicker
local CARD_W = 232
local lootBar, lootLabel, lootBtns = nil, nil, {}
local trashBtns = {}
local TRASH_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local entranceMark, tabRoute, tabQuest, tabNotes, progressText, tipText, questNote
local orientationBadge
local listScroll, listContent, listScrollKey, listRestoreOffset
local listOffsets = {}
local zoomReset
local navigation, baseView, nav = {}, nil, nil   -- baseView is set by the view builder below

-----------------------------------------------------------------------------
-- Apply Panel Backdrop
-----------------------------------------------------------------------------
function DungeonRouteWindow.applyPanelBackdrop(f, a)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(0.071, 0.094, 0.122, a or 0.94)
    f:SetBackdropBorderColor(0.918, 0.514, 0.494, 0.90)
    if ns.Skin then ns.Skin.Window(f) end
end

function DungeonRouteWindow.createStyledButton(parent, text, w, tip, onClick)
    local buttonWidget = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    buttonWidget:SetSize(w, 20)
    if buttonWidget.SetBackdrop then
        buttonWidget:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
            insets   = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        buttonWidget:SetBackdropColor(0.114, 0.157, 0.192, 0.96)
        buttonWidget:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
        if ns.Skin then ns.Skin.Button(buttonWidget) end
    end
    local labelRegion = buttonWidget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    labelRegion:SetPoint("CENTER")
    labelRegion:SetTextColor(0.929, 0.957, 0.969, 1.00)
    labelRegion:SetText(text or "")
    ns.UIKit:FitFontString(labelRegion, w - 8, 1)
    buttonWidget.label = labelRegion
    function buttonWidget:SetText(txt)
        labelRegion:SetText(txt or "")
        -- auto-sized buttons (minW) are fitted by fitButtonWidthToLabel instead
        if not buttonWidget.minW then ns.UIKit:FitFontString(labelRegion, buttonWidget:GetWidth() - 8, 1) end
    end
    function buttonWidget:GetText() return labelRegion:GetText() end
    function buttonWidget:GetFontString() return labelRegion end
    buttonWidget:SetScript("OnClick", onClick)
    buttonWidget:SetScript("OnEnter", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.18, 0.23, 0.29, 1.00)
            self:SetBackdropBorderColor(0.918, 0.514, 0.494, 1.00)
        end
        if tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(type(tip) == "function" and tip() or tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    buttonWidget:SetScript("OnLeave", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.114, 0.157, 0.192, 0.96)
            self:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
        end
        if tip then GameTooltip_Hide() end
    end)
    buttonWidget:SetScript("OnMouseDown", function() labelRegion:SetPoint("CENTER", 1, -1) end)
    buttonWidget:SetScript("OnMouseUp", function() labelRegion:SetPoint("CENTER", 0, 0) end)
    return buttonWidget
end

function DungeonRouteWindow.getSafeFrameWidth(f, def) return ns.CoerceSafeNumber(ns.UnwrapSafeValue(f and f.GetWidth, f)) or def or 0 end
function DungeonRouteWindow.getSafeFrameHeight(f, def) return ns.CoerceSafeNumber(ns.UnwrapSafeValue(f and f.GetHeight, f)) or def or 0 end
function DungeonRouteWindow.getSafeStringWidth(labelRegion, def) return ns.CoerceSafeNumber(ns.UnwrapSafeValue(labelRegion and labelRegion.GetStringWidth, labelRegion)) or def or 0 end
function DungeonRouteWindow.getSafeStringHeight(labelRegion, def) return ns.CoerceSafeNumber(ns.UnwrapSafeValue(labelRegion and labelRegion.GetStringHeight, labelRegion)) or def or 0 end
-- the whole text's width even when the string is cut to its frame (a label anchored on both sides)
function DungeonRouteWindow.fullTextWidth(labelRegion, def)
    if labelRegion and type(labelRegion.GetUnboundedStringWidth) == "function" then
        local v = ns.CoerceSafeNumber(ns.UnwrapSafeValue(labelRegion.GetUnboundedStringWidth, labelRegion))
        if v and v > 0 then return v end
    end
    return DungeonRouteWindow.getSafeStringWidth(labelRegion, def)
end
function DungeonRouteWindow.titleText(d)
    return ("%s |cffaaaaaa%s|r"):format(translationHelper(d.name), d.levels or "")
end

local fitBtns = {}
-- Grows with the label up to maxW (long German / Russian texts); beyond that the text shrinks.
function DungeonRouteWindow.fitButtonWidthToLabel(buttonWidget)
    local labelRegion = buttonWidget:GetFontString()
    if buttonWidget.maxW then
        ns.UIKit:SizeButtonToText(buttonWidget, labelRegion, buttonWidget.minW or 20, buttonWidget.maxW, 14)
        return
    end
    local swVal = DungeonRouteWindow.getSafeStringWidth(labelRegion, 0)
    buttonWidget:SetWidth(math.max(buttonWidget.minW or 20, math.floor(swVal + 14)))
end
function DungeonRouteWindow.shrinkFontStringToFit(buttonWidget, minW, maxW)
    buttonWidget.minW = minW
    buttonWidget.maxW = maxW
    fitBtns[#fitBtns + 1] = buttonWidget
    DungeonRouteWindow.fitButtonWidthToLabel(buttonWidget)
    return buttonWidget
end

function DungeonRouteWindow.applyCircularMask(parent, layer, size, sub)
    local resolvedValue = parent:CreateTexture(nil, layer, nil, sub)
    resolvedValue:SetSize(size, size)
    resolvedValue:SetPoint("CENTER")
    resolvedValue:SetColorTexture(1, 1, 1, 1)
    if parent.CreateMaskTexture then
        local matchRef = parent:CreateMaskTexture()
        matchRef:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        matchRef:SetAllPoints(resolvedValue)
        resolvedValue:AddMaskTexture(matchRef)
    end
    return resolvedValue
end

local AVIEW = { 0, 0, 512, 512 }
local blizFailed = {}

function DungeonRouteWindow.useBliz(d)
    return (d and d.bliz and not blizFailed[d.key]) and true or false
end

function DungeonRouteWindow.resolveFlowGeo(d)
    if d.flowGeo then return d.flowGeo end
    local order = {}
    for index, stateFlag in ipairs(d.steps) do
        if stateFlag.kind ~= "fork" then order[#order + 1] = index end
    end
    local nodeEntry = #order
    local cols = (nodeEntry <= 3) and math.max(1, nodeEntry) or 3
    local rowWidgets = math.max(1, math.ceil(nodeEntry / cols))
    local steps = {}
    for entryKey, index in ipairs(order) do
        local rowEntry, themeColor = math.floor((entryKey - 1) / cols), (entryKey - 1) % cols
        if rowEntry % 2 == 1 then themeColor = cols - 1 - themeColor end            
        steps[d.steps[index].id] = { page = "flow", pos = { math.floor(512 * (themeColor + 1) / (cols + 1)), math.floor(60 + 400 * (rowEntry + 0.5) / rowWidgets) } }
    end
    d.flowGeo = { pages = { { key = "flow", flow = true, colW = 512 / (cols + 1) } }, steps = steps, order = order }
    return d.flowGeo
end

function DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    if DungeonRouteWindow.useBliz(d) then return d.bliz end
    return DungeonRouteWindow.resolveFlowGeo(d) 
end
function DungeonRouteWindow.containsMap(d) local greenVal = DungeonRouteWindow.resolveDungeonFloorGeometry(d); return greenVal.pages and #greenVal.pages > 0 end
function DungeonRouteWindow.viewOf(page)
    if page and page.view then return page.view end
    return AVIEW
end

function DungeonRouteWindow.stepGeo(d, index)
    local step = d.steps[index]
    local recordEntry = ns.GetDungeonManualRouteEdits(d, step)
    local g0Val = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    if g0Val ~= d then
        local greenVal = g0Val.steps and g0Val.steps[step.id]
        if not greenVal then return nil end
        return greenVal.page, (g0Val == d.bliz and recordEntry and recordEntry.bpos) or greenVal.pos, greenVal.alt
    end
    if not step.pos then return nil end
    return step.page, (recordEntry and recordEntry.pos) or step.pos, step.alt
end
ns.ProjectStepToCanvasGeometry = DungeonRouteWindow.stepGeo

-- The page that draws every floor (Core/Init.lua ns.AllFloors): the map a dungeon of several floors opens on.
-- allKey: that page's key, or nil. stepOn: where a step is on a page (its own floor's page, and that page too).
-- stepShown: where a step is on the map as it shows now (on the all-floors page while that one is shown).
function DungeonRouteWindow.allKey(d)
    local geo = d and DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    return geo and geo ~= d and geo.all and geo.all.key or nil
end
function DungeonRouteWindow.stepOn(d, index, pageKey)
    local spage, spos, salt = DungeonRouteWindow.stepGeo(d, index)
    if pageKey and spage ~= pageKey then
        local geo = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
        local all = geo ~= d and geo.all
        local at
        if all and all.key == pageKey then
            local t = all.composed and spage and all.offsets[spage]
            if t and spos then
                at = { spos[1] * t[3] + t[1], spos[2] * t[3] + t[2] }
            else
                at = all.marks[d.steps[index].id]
            end
        end
        if at then return pageKey, at, nil end
    end
    return spage, spos, salt
end

function DungeonRouteWindow.entranceOn(geo, pageKey)
    local start, all = geo.start, geo.all
    if not start or not start.pos then return nil end
    if start.page == pageKey then return start.pos end
    if all and all.key == pageKey then
        return all.start or (all.from == start.page and start.pos) or nil
    end
end
function DungeonRouteWindow.stepShown(d, index)
    local allKey = DungeonRouteWindow.allKey(d)
    if allKey and unitState.shownPage == allKey then return DungeonRouteWindow.stepOn(d, index, allKey) end
    return DungeonRouteWindow.stepGeo(d, index)
end

local view = AVIEW
function DungeonRouteWindow.calculateCanvasScale() return (ns.db.mapSize or 380) / view[4] end
function DungeonRouteWindow.clampCenter(nodeEntry, buttonWidget)
    local w, headerBar = buttonWidget[3] / nodeEntry.zoom, buttonWidget[4] / nodeEntry.zoom
    nodeEntry.x = math.max(buttonWidget[1] + w / 2, math.min(buttonWidget[1] + buttonWidget[3] - w / 2, nodeEntry.x))
    nodeEntry.y = math.max(buttonWidget[2] + headerBar / 2, math.min(buttonWidget[2] + buttonWidget[4] - headerBar / 2, nodeEntry.y))
end
function DungeonRouteWindow.resolveNavigationView(d, page)
    baseView = DungeonRouteWindow.viewOf(page)
    if not page or page.flow or page.unavailable then nav = nil; return baseView end
    local lookupKey = d.key .. "/" .. page.key
    nav = navigation[lookupKey]
    if not nav then
        nav = { zoom = 1, x = baseView[1] + baseView[3]/2, y = baseView[2] + baseView[4]/2 }
        navigation[lookupKey] = nav
    end
    DungeonRouteWindow.clampCenter(nav, baseView)
    return {nav.x-baseView[3]/nav.zoom/2, nav.y-baseView[4]/nav.zoom/2, baseView[3]/nav.zoom, baseView[4]/nav.zoom}
end
function DungeonRouteWindow.zoomMap(delta)
    if not nav or unitState.edit then return end
    local previousVal = nav.zoom
    local cxVal, cyVal = ns.UnwrapSafeValue(GetCursorPosition)
    cxVal, cyVal = ns.CoerceSafeNumber(cxVal), ns.CoerceSafeNumber(cyVal)
    local esVal = ns.CoerceSafeNumber(ns.UnwrapSafeValue(canvasFrame.GetEffectiveScale, canvasFrame)) or 1
    local left = ns.CoerceSafeNumber(ns.UnwrapSafeValue(canvasFrame.GetLeft, canvasFrame)) or 0
    local top = ns.CoerceSafeNumber(ns.UnwrapSafeValue(canvasFrame.GetTop, canvasFrame)) or 0
    local cwVal, chVal = DungeonRouteWindow.getSafeFrameWidth(canvasFrame, 380), DungeonRouteWindow.getSafeFrameHeight(canvasFrame, 380)
    if not cxVal or not cyVal or cwVal <= 0 or chVal <= 0 then return end
    local fxVal = math.max(0, math.min(1, (cxVal/esVal-left)/cwVal))
    local fyVal = math.max(0, math.min(1, (top-cyVal/esVal)/chVal))
    local pxVal, pyVal = view[1]+fxVal*view[3], view[2]+fyVal*view[4]
    nav.zoom = math.max(1, math.min(5, previousVal * (delta>0 and 1.25 or 0.8)))
    nav.x = pxVal + (0.5-fxVal)*baseView[3]/nav.zoom
    nav.y = pyVal + (0.5-fyVal)*baseView[4]/nav.zoom
    ns.RefreshMap(true)
end

-- The step tooltip open now. While loot names are still loading it is built again when they
-- arrive and every half second while it is open: it stood at "#id loading" until the
-- mouse moved (2026-11-22).
local shownTip, tipToken = nil, 0
function DungeonRouteWindow.refreshStepTooltip(token)
    local t = shownTip
    if not t or (token and t.token ~= token) then return end
    local owner = t.owner
    if not (GameTooltip:IsShown() and GameTooltip:GetOwner() == owner and owner:IsVisible() and owner:IsMouseOver()) then
        shownTip = nil
        return
    end
    if owner.index ~= nil and owner.index ~= t.index then shownTip = nil; return end
    DungeonRouteWindow.stepTooltip(owner, t.d, t.index)
end
function DungeonRouteWindow.stepTooltip(owner, d, index)
    local step = d.steps[index]
    local loading = false
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.ResolveRouteStepDisplayTitle(d, index), 1, 0.82, 0)
    local kind = L["KIND_" .. step.kind] or step.kind
    if step.optional then kind = kind .. " · " .. L.OPTIONAL end
    if step.unconfirmed then kind = kind .. " · " .. L.UNCONFIRMED end
    if step.outside then kind = kind .. " · " .. translationHelper(step.outside) end
    GameTooltip:AddLine(kind, 0.7, 0.7, 0.7)
    local _, remaining = ns.BossMembers(d, index)
    if remaining and #remaining > 0 then GameTooltip:AddLine(L.MEMBERS_LEFT:format(table.concat(remaining, ", ")), 1, 0.82, 0.35, true) end
    if step.quest then GameTooltip:AddLine("! " .. L.QUEST_MARK, 1, 0.82, 0) end
    local position = d.bliz and d.bliz.steps and d.bliz.steps[step.id]
    if position and position.candidates then GameTooltip:AddLine(L.PIN_CANDIDATES, 1, 0.75, 0.3, true) end
    -- the sub-zone players looted the boss in (Modules/EntranceArrow.lua)
    local bossArea = ns.BossAreas and ns.BossAreas.stepArea(d, step)
    if bossArea then GameTooltip:AddLine(L.BOSS_AREA:format(bossArea), 0.55, 0.8, 1, true) end
    local tip = translationHelper(step.tip)
    if tip and tip ~= "" then GameTooltip:AddLine(tip, 1, 1, 1, true) end
    local loot = DungeonRouteWindow.visibleStepLoot(step)
    if loot and #loot > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.LOOT, 1, 0.82, 0)
        for entryKey, entityID in ipairs(loot) do
            if entryKey > 12 then GameTooltip:AddLine(("+%d"):format(#loot - 12), 0.7, 0.7, 0.7); break end
            local itemState = ns.ItemState(entityID)   -- lets a long-unknown item fall back to its shipped name
            local displayName, _, priorityQueue, iconTex = ns.ItemInfo(entityID)
            local textureRegion = iconTex and ("|T" .. iconTex .. ":14:14|t ") or ""
            -- no item number while a name loads: "loading", then the name in the same row (2026-12-03 user)
            local missingItem = not displayName and itemState == "missing"
            GameTooltip:AddLine(textureRegion .. (displayName and (ns.QualityHex(priorityQueue) .. displayName .. "|r")
                or ("|cff888888" .. (missingItem and L.ITEM_MISSING or L.LOADING) .. "|r")))
            if not displayName and not missingItem then loading = true end
        end
    end
    GameTooltip:AddLine(L.CLICK_HINT, 0.5, 0.8, 1, true)
    GameTooltip:Show()
    -- kept up to date while it is open and a name is still loading; stops once all are in,
    -- or when the mouse leaves (refreshStepTooltip checks the owner)
    tipToken = tipToken + 1
    local token = tipToken
    shownTip = loading and { owner = owner, d = d, index = index, token = token } or nil
    if shownTip and C_Timer and C_Timer.After then
        C_Timer.After(0.5, function() DungeonRouteWindow.refreshStepTooltip(token) end)
    end
end

function DungeonRouteWindow.focusMapPosition(d, pageKey, pos)
    if not pageKey then return end
    unitState.page, unitState.pageManual = pageKey, true
    if pos then
        unitState.mapFocusSerial = (unitState.mapFocusSerial or 0) + 1
        local key = d.key .. "/" .. pageKey
        local position = navigation[key]
        if position then
            position.x, position.y = pos[1], pos[2]
        else
            navigation[key] = { x = pos[1], y = pos[2], zoom = 1 }
        end
    end
end

function DungeonRouteWindow.stepClick(d, index, button, fromList)
    local step = d.steps[index]
    if not fromList and button == "LeftButton" and step and step.floorLink then
        DungeonRouteWindow.selectFloor(d, step.floorLink)
        ns.RefreshMap()
        return
    end
    if button == "RightButton" then
        ns.SetRouteStepCompleted(d, index, not ns.IsRouteStepCompleted(d, index))
    else
        if fromList or unitState.selected ~= index then unitState.selected = index else unitState.selected = nil end
        unitState.cardTrash = nil
        unitState.selectedQuest = nil
        local pageKey, pos
        if fromList then
            pageKey, pos = DungeonRouteWindow.stepGeo(d, index)
        else
            pageKey, pos = DungeonRouteWindow.stepShown(d, index)
        end
        DungeonRouteWindow.focusMapPosition(d, pageKey, unitState.selected and pos)
        ns.RefreshMap()
    end
end

-- the entrance row in the list: the entrance's map, centred on the door, its icon switched back on
function DungeonRouteWindow.showEntrance(d)
    local geo = d and DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    local start = geo and geo.start
    if not (start and start.pos) then return end
    unitState.selected, unitState.cardTrash, unitState.selectedQuest = nil, nil, nil
    DungeonRouteWindow.focusMapPosition(d, start.page, start.pos)
    if not DungeonRouteWindow.markKindShown("entrance") then DungeonRouteWindow.toggleMarkKind("entrance") end
    ns.RefreshMap()
end

function DungeonRouteWindow.resolvePageHasArea(p, area)
    if not area or not p.areas then return false end
    if not p.areaSet then
        p.areaSet = {}
        for _, a in ipairs(p.areas) do
            local nodeEntry = ns.Normalize(a)
            if nodeEntry then p.areaSet[nodeEntry] = true end
        end
    end
    return p.areaSet[area] == true
end

function DungeonRouteWindow.resolvePageByKey(greenVal, lookupKey)
    if not lookupKey then return nil end
    for _, p in ipairs(greenVal.pages) do if p.key == lookupKey then return p end end
end

function DungeonRouteWindow.learnedSet(d, greenVal)
    local all = ns.db.floorAreas
    return all and all[d.key .. (d.editSpace or "") .. (greenVal == d.bliz and ":b" or ":a")]
end
-- the floor of the boss steps whose players' loot sub-zone (Modules/EntranceArrow.lua)
-- is this one (normalized name); nil when none is, or they lie on different floors
function DungeonRouteWindow.bossAreaPage(d, area)
    local bossAreas = ns.BossAreas
    if not (area and bossAreas and bossAreas.stepArea) then return nil end
    local found
    for index, step in ipairs(d.steps or {}) do
        local text = bossAreas.stepArea(d, step)
        if text and ns.Normalize(text) == area then
            local pageKey = DungeonRouteWindow.stepGeo(d, index)
            if pageKey then
                if found and found ~= pageKey then return nil end
                found = pageKey
            end
        end
    end
    return found
end

function DungeonRouteWindow.learnedPage(d, greenVal, area)
    if not area or (ns.IsMainDungeonZone and ns.IsMainDungeonZone(d, area)) then return nil end
    local resolvedValue = DungeonRouteWindow.learnedSet(d, greenVal)
    local pageKey = resolvedValue and resolvedValue[area]
    -- not learned on this character (false: learned on two floors): where the bosses of this sub-zone are
    if pageKey == nil then pageKey = DungeonRouteWindow.bossAreaPage(d, area) end
    return pageKey and DungeonRouteWindow.resolvePageByKey(greenVal, pageKey) or nil
end
function ns.LearnFloor(d, index)
    local area = unitState.area
    if not area or area == "" or (ns.IsMainDungeonZone and ns.IsMainDungeonZone(d, area)) then return end
    local greenVal = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    if not (greenVal.pages and #greenVal.pages > 1) then return end
    local pgVal = DungeonRouteWindow.stepGeo(d, index)
    if not pgVal then return end
    ns.db.floorAreas = ns.db.floorAreas or {}
    local lookupKey = d.key .. (d.editSpace or "") .. (greenVal == d.bliz and ":b" or ":a")
    local resolvedValue = ns.db.floorAreas[lookupKey] or {}
    ns.db.floorAreas[lookupKey] = resolvedValue
    if resolvedValue[area] == nil then resolvedValue[area] = pgVal elseif resolvedValue[area] ~= pgVal then resolvedValue[area] = false end
end

function DungeonRouteWindow.resolveFirstStepOnPage(d, pageKey)
    if not d or not pageKey then return nil end
    local firstVisible, firstUndone
    for index, step in ipairs(d.steps) do
        if ns.IsRouteStepVisibleOnFloor(step) and DungeonRouteWindow.stepOn(d, index, pageKey) == pageKey then
            if not firstVisible then firstVisible = index end
            if not firstUndone and not ns.IsRouteStepCompleted(d, index) then firstUndone = index end
            if ns.IsPrimaryRouteStep(step) and not ns.IsRouteStepCompleted(d, index) then return index end
        end
    end
    return firstUndone or firstVisible
end

function DungeonRouteWindow.selectFloor(d, pageKey)
    if not pageKey then return end
    -- layers of one drawing (a dungeon with an all-floors page): the picked layer shows the same spot at the
    -- same zoom as the page looked at now (2026-11-29 user: "위치는 그대로고 선택한 레이어만 남는걸로")
    local geo = d and DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    local offsets = geo and geo ~= d and geo.all and geo.all.offsets
    local fromKey = unitState.shownPage
    unitState.keep3DView = nil
    if offsets and fromKey and fromKey ~= pageKey and offsets[fromKey] and offsets[pageKey] then
        unitState.keep3DView = d
        local fromNav = navigation[d.key .. "/" .. fromKey]
        if fromNav then
            local a, b = offsets[fromKey], offsets[pageKey]
            local sa, sb = a[3] or 1, b[3] or 1
            navigation[d.key .. "/" .. pageKey] = {
                zoom = fromNav.zoom,
                x = (fromNav.x * sa + a[1] - b[1]) / sb,
                y = (fromNav.y * sa + a[2] - b[2]) / sb,
            }
        end
    end
    unitState.page, unitState.pageManual = pageKey, true
    unitState.cardTrash = nil
    if d and (not unitState.selected or DungeonRouteWindow.stepOn(d, unitState.selected, pageKey) ~= pageKey) then
        -- a finished step is not picked: the bright way then stays on the next target, which may lead
        -- through this area (2026-11-28 in game: an area with only finished bosses lit the way to them)
        local first = DungeonRouteWindow.resolveFirstStepOnPage(d, pageKey)
        unitState.selected = (first and not ns.IsRouteStepCompleted(d, first)) and first or nil
    end
end

-- Only unambiguous local evidence identifies where the player actually stands.
function DungeonRouteWindow.confirmedFloor(d)
    if d ~= unitState.current or not unitState.area then return end
    local geo = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    local observed = DungeonRouteWindow.learnedSet(d, geo)
    if observed and observed[unitState.area] == false then return end
    local learned = DungeonRouteWindow.learnedPage(d, geo, unitState.area)
    local found
    for _, page in ipairs(geo.pages or {}) do
        if DungeonRouteWindow.resolvePageHasArea(page, unitState.area) then
            if found then return nil end
            found = page
        end
    end
    if found and learned and found ~= learned then return nil end
    return found or learned
end

function DungeonRouteWindow.resolveCurrentPage(d)
    if not DungeonRouteWindow.containsMap(d) then return nil end
    local greenVal = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    if unitState.pageDungeon ~= d or unitState.pageGeo ~= greenVal then
        unitState.pageDungeon, unitState.pageGeo, unitState.page, unitState.pageManual = d, greenVal, nil, false
    end
    -- A dungeon with a page that draws every floor opens on it and stays on it; a floor shows when the player
    -- picks one in the floor list, or by itself with "follow floors" on (ns.db.autoFloor: the floor stood on,
    -- else the next target's). 2026-11-29 user: "기본 다 겹치게", "레이어 자동 전환 된다든가", "추천대로 진행해줘".
    local allPage = greenVal.all and DungeonRouteWindow.resolvePageByKey(greenVal, greenVal.all.key)
    if allPage and not ns.db.autoFloor then
        if unitState.pageManual and unitState.page then
            local p = DungeonRouteWindow.resolvePageByKey(greenVal, unitState.page)
            if p then return p end
        end
        return allPage
    end
    local here = (d == unitState.current) and #greenVal.pages > 1
    
    if here and unitState.areaChanged then
        unitState.areaChanged = nil
        for _, p in ipairs(greenVal.pages) do
            if DungeonRouteWindow.resolvePageHasArea(p, unitState.area) then unitState.pageManual = false; break end
        end
        if DungeonRouteWindow.learnedPage(d, greenVal, unitState.area) then unitState.pageManual = false end
    end
    if unitState.pageManual and unitState.page then
        local p = DungeonRouteWindow.resolvePageByKey(greenVal, unitState.page)
        if p then return p end
    end
    if here and allPage and ns.db.autoFloor and not unitState.targetStep then
        return DungeonRouteWindow.confirmedFloor(d) or allPage
    end
    if here then

        local p = unitState.targetStep and DungeonRouteWindow.resolvePageByKey(greenVal, (DungeonRouteWindow.stepGeo(d, unitState.targetStep)))
        if p then return p end

        local fits = {}
        for _, priorityQueue in ipairs(greenVal.pages) do
            if DungeonRouteWindow.resolvePageHasArea(priorityQueue, unitState.area) then fits[#fits + 1] = priorityQueue end
        end
        if #fits > 0 then
            local niVal = ns.ResolveNextIncompleteStep(d)
            local want = niVal and DungeonRouteWindow.stepGeo(d, niVal)
            for _, priorityQueue in ipairs(fits) do if priorityQueue.key == want then return priorityQueue end end
            for _, priorityQueue in ipairs(fits) do if priorityQueue.key == unitState.shownPage then return priorityQueue end end
            return fits[1]
        end
        local lpVal = DungeonRouteWindow.learnedPage(d, greenVal, unitState.area)
        if lpVal then return lpVal end
    end
    local index = ns.ResolveNextIncompleteStep(d)
    local want = index and DungeonRouteWindow.stepGeo(d, index)
    for _, p in ipairs(greenVal.pages) do if p.key == want then return p end end
    return greenVal.pages[1]
end

-----------------------------------------------------------------------------
-- Sync Menu
-----------------------------------------------------------------------------
function DungeonRouteWindow.syncMenu()
    local cfVal = ns.GetConfigFrame and ns.GetConfigFrame()
        if cfVal and cfVal:IsShown() and cfVal.RefreshCfg then
            cfVal.RefreshCfg()
    end
end

-----------------------------------------------------------------------------
-- Build Picker
-----------------------------------------------------------------------------
-- The dungeon box has one size for every dungeon (2026-11-28 user: "모두 이사이즈로 해 콤보 열때만 넓게 하고"); the list
-- opens at the map's width, within the available screen space.
local PICKER_MIN_W = 200
local PICKER_ROW_H, PICKER_EDGE, PICKER_GAP = 20, 8, 2
function DungeonRouteWindow.pickerWidth(boxWidth)
    local w = tonumber(boxWidth) or 0
    return math.max(PICKER_MIN_W, math.floor(w + 0.5))
end
function DungeonRouteWindow.fitPickerWidth(maxWidth)
    if not (picker and dropdown) then return end
    local w = DungeonRouteWindow.pickerWidth(math.max(dropdown:GetWidth(), canvasFrame and canvasFrame:GetWidth() or 0))
    w = math.min(w, maxWidth or w)
    picker:SetWidth(w)
    local rowWidth = math.max(1, w - (picker.scrollable and 30 or 12))
    if picker.content then picker.content:SetWidth(rowWidth) end
    for _, buttonWidget in ipairs(picker.buttons or {}) do buttonWidget:SetWidth(rowWidth) end
    return w
end

function DungeonRouteWindow.scrollPicker(offset)
    offset = math.max(0, math.min(picker.maxOffset or 0, offset))
    picker.scroll:SetVerticalScroll(offset)
    if picker.scrollBar then picker.scrollBar:SetValue(offset) end
end

function DungeonRouteWindow.layoutPicker(selected)
    local left, bottom, top = dropdown:GetLeft(), dropdown:GetBottom(), dropdown:GetTop()
    if not (left and bottom and top) then return end
    -- Frame positions are in the dropdown's own scale. Convert the screen to the same units.
    local scale = UIParent:GetEffectiveScale() / dropdown:GetEffectiveScale()
    local screenW, screenH = UIParent:GetWidth() * scale, UIParent:GetHeight() * scale
    local contentHeight = #picker.buttons * PICKER_ROW_H
    local desired = contentHeight + 8
    local below, above = bottom - PICKER_EDGE - PICKER_GAP, screenH - top - PICKER_EDGE - PICKER_GAP
    local opensUp = below < desired and above > below
    local room = math.max(1, math.floor(opensUp and above or below))
    local rows = math.max(1, math.floor((room - 8) / PICKER_ROW_H))
    local height = math.min(desired, room, rows * PICKER_ROW_H + 8)
    picker.maxOffset = math.max(0, contentHeight - math.max(1, height - 8))
    picker.scrollable = picker.maxOffset > 0
    local offset = picker.scroll:GetVerticalScroll()

    local width = DungeonRouteWindow.fitPickerWidth(math.max(1, screenW - 2 * PICKER_EDGE))
    local x = math.max(PICKER_EDGE, math.min(left, screenW - PICKER_EDGE - width)) - left
    picker:ClearAllPoints()
    picker:SetPoint(opensUp and "BOTTOMLEFT" or "TOPLEFT", dropdown, opensUp and "TOPLEFT" or "BOTTOMLEFT", x,
                    opensUp and PICKER_GAP or -PICKER_GAP)
    picker:SetHeight(height)
    picker.scroll:ClearAllPoints()
    picker.scroll:SetPoint("TOPLEFT", 6, -4)
    picker.scroll:SetPoint("BOTTOMRIGHT", picker.scrollable and -24 or -6, 4)
    if picker.scroll.UpdateScrollChildRect then picker.scroll:UpdateScrollChildRect() end
    if picker.scrollBar then
        picker.scrollBar:SetMinMaxValues(0, picker.maxOffset)
        picker.scrollBar:SetShown(picker.scrollable)
    end
    if selected then offset = (selected - math.floor(height / (2 * PICKER_ROW_H))) * PICKER_ROW_H end
    DungeonRouteWindow.scrollPicker(offset)
end

function DungeonRouteWindow.buildPicker()
    picker = CreateFrame("Frame", nil, containerFrame, "BackdropTemplate")
    DungeonRouteWindow.applyPanelBackdrop(picker, 0.97)
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:SetFrameLevel(containerFrame:GetFrameLevel() + 40)
    picker:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2)
    picker:SetSize(250, PICKER_ROW_H + 8)
    picker:EnableMouse(true)
    local scroll = CreateFrame("ScrollFrame", "EzWoW_DungeonRouteGuidePickerScroll", picker, "UIPanelScrollFrameTemplate")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(238, math.max(1, #ns.Dungeons * PICKER_ROW_H))
    scroll:SetScrollChild(content)
    picker.scroll, picker.content = scroll, content
    picker.scrollBar = scroll.ScrollBar or _G.EzWoW_DungeonRouteGuidePickerScrollScrollBar
    local function wheel(_, delta)
        DungeonRouteWindow.scrollPicker(scroll:GetVerticalScroll() - delta * PICKER_ROW_H * 3)
    end
    picker:EnableMouseWheel(true)
    picker:SetScript("OnMouseWheel", wheel)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", wheel)

    picker.buttons = {}
    for entryKey, d in ipairs(ns.Dungeons) do
        local buttonWidget = CreateFrame("Button", nil, content)
        buttonWidget:SetSize(238, PICKER_ROW_H)
        buttonWidget:SetPoint("TOPLEFT", 0, -(entryKey - 1) * PICKER_ROW_H)
        buttonWidget:EnableMouseWheel(true)
        buttonWidget:SetScript("OnMouseWheel", wheel)
        local hlVal = buttonWidget:CreateTexture(nil, "HIGHLIGHT"); hlVal:SetAllPoints(); hlVal:SetColorTexture(1, 1, 1, 0.1)
        buttonWidget.text = buttonWidget:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        buttonWidget.text:SetPoint("LEFT", 4, 0)
        buttonWidget.lv = buttonWidget:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        buttonWidget.lv:SetPoint("RIGHT", -4, 0)
        buttonWidget.text:SetPoint("RIGHT", buttonWidget.lv, "LEFT", -6, 0)
        buttonWidget.text:SetJustifyH("LEFT")
        if buttonWidget.text.SetWordWrap then buttonWidget.text:SetWordWrap(false) end
        buttonWidget:SetScript("OnClick", function()
            picker:Hide(); if floorList then floorList:Hide() end
            ns.SelectDungeon(d)
        end)
        picker.buttons[entryKey] = buttonWidget
    end
    picker:SetScript("OnShow", function()
        local selected = 1
        for entryKey, d in ipairs(ns.Dungeons) do
            local buttonWidget = picker.buttons[entryKey]
            buttonWidget.text:SetText((d == unitState.current and "|cff55ff55> |r" or "") .. translationHelper(d.name))
            buttonWidget.lv:SetText(d.levels or "")
            if d == unitState.viewed then
                selected = entryKey
                buttonWidget.text:SetTextColor(1, 0.82, 0)
            else
                buttonWidget.text:SetTextColor(1, 1, 1)
            end
        end
        DungeonRouteWindow.layoutPicker(selected)
    end)
    pcall(picker.RegisterEvent, picker, "DISPLAY_SIZE_CHANGED")
    pcall(picker.RegisterEvent, picker, "UI_SCALE_CHANGED")
    picker:SetScript("OnEvent", function(self)
        if self:IsShown() then DungeonRouteWindow.layoutPicker() end
    end)
    picker:Hide()
end

-----------------------------------------------------------------------------
-- Resolve Marker
-----------------------------------------------------------------------------
function DungeonRouteWindow.resolveMarker(entryKey)
    local matchRef = markers[entryKey]
    if matchRef then return matchRef end
    matchRef = CreateFrame("Button", nil, overlay)
    matchRef:SetSize(MAP_MARK_SIZE, MAP_MARK_SIZE)
    matchRef:SetFrameLevel(overlay:GetFrameLevel() + 4)
    matchRef.leader = overlay:CreateLine(nil, "ARTWORK")
    matchRef.leader:SetThickness(1)
    matchRef.leader:SetColorTexture(1, 1, 1, 0.65)
    matchRef.leader:Hide()
    matchRef.glow = DungeonRouteWindow.applyCircularMask(matchRef, "BACKGROUND", 13)
    matchRef.glow:SetVertexColor(1, 0.82, 0, 0.55)
    matchRef.glow:SetBlendMode("ADD")
    if matchRef.glow.CreateAnimationGroup then
        local agVal = matchRef.glow:CreateAnimationGroup()
        local a = agVal:CreateAnimation("Alpha")
        a:SetFromAlpha(1); a:SetToAlpha(0.25); a:SetDuration(0.7)
        agVal:SetLooping("BOUNCE")
        matchRef.pulse = agVal
    end
    matchRef.ring = DungeonRouteWindow.applyCircularMask(matchRef, "BORDER", 8.5)
    matchRef.circle = DungeonRouteWindow.applyCircularMask(matchRef, "ARTWORK", 8)
    matchRef.text = matchRef:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    matchRef.text:SetPoint("CENTER", 0, 0)
    matchRef.icon = matchRef:CreateTexture(nil, "OVERLAY")
    matchRef.icon:SetSize(6.5, 6.5); matchRef.icon:SetPoint("CENTER", 0, 0)
    matchRef.label = matchRef:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    matchRef.label:SetPoint("TOP", matchRef, "BOTTOM", 0, -3)
    matchRef.label:Hide()
    matchRef.badge = DungeonRouteWindow.applyCircularMask(matchRef, "OVERLAY", 4, 1)
    matchRef.badge:ClearAllPoints(); matchRef.badge:SetPoint("TOPRIGHT", 1.5, 1.5)
    matchRef.badge:SetVertexColor(1, 0.82, 0, 1)
    matchRef.badgeText = matchRef:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    matchRef.badgeText:SetPoint("CENTER", matchRef.badge, "CENTER", 0, 0)
    matchRef.badgeText:SetText("!"); matchRef.badgeText:SetTextColor(0, 0, 0)
    -- dark disc under the game icon so it stands out on the parchment
    matchRef.back = DungeonRouteWindow.applyCircularMask(matchRef, "BORDER", MAP_MARK_SIZE, 1)
    matchRef.back:SetVertexColor(0, 0, 0, 0.55)
    matchRef.back:Hide()
    matchRef.mark = matchRef:CreateTexture(nil, "ARTWORK", nil, 2)
    matchRef.mark:SetSize(MAP_MARK_SIZE, MAP_MARK_SIZE); matchRef.mark:SetPoint("CENTER", 0, 0)
    matchRef.mark:Hide()
    matchRef.num = matchRef:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    matchRef.num:SetPoint("CENTER", matchRef, "BOTTOMRIGHT", 2, -1)
    do local face = matchRef.num:GetFont(); if face then matchRef.num:SetFont(face, 9, "OUTLINE") end end
    matchRef.num:SetTextColor(1, 0.9, 0.35)
    matchRef.num:Hide()
    matchRef.questMark = matchRef:CreateTexture(nil, "OVERLAY", nil, 2)
    matchRef.questMark:SetSize(7.5, 9); matchRef.questMark:SetPoint("CENTER", matchRef, "TOPRIGHT", 0, 0)
    matchRef.questMark:Hide()
    matchRef.check = matchRef:CreateTexture(nil, "OVERLAY", nil, 3)
    matchRef.check:SetTexture(CHECK)
    matchRef.check:SetSize(6, 6)
    matchRef.check:SetPoint("BOTTOMRIGHT", 2.5, -2)
    matchRef:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    matchRef:SetScript("OnEnter", function(self) DungeonRouteWindow.stepTooltip(self, unitState.viewed, self.index) end)
    matchRef:SetScript("OnLeave", GameTooltip_Hide)
    matchRef:SetScript("OnClick", function(self, button) DungeonRouteWindow.stepClick(unitState.viewed, self.index, button) end)
    markers[entryKey] = matchRef
    return matchRef
end

-- Entrance / exit: the game's dungeon door icon on a dark disc, with a label under it
local DOOR_ATLAS = { "Dungeon", "poi-door-down", "poi-door" }
local LINK_ATLAS = { "poi-door-arrow-up", "poi-door-up", "poi-door" }
function DungeonRouteWindow.createDoorMark(labelKey, color, parent)
    parent = parent or overlay
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(DOOR_SIZE, DOOR_SIZE)
    f:SetFrameLevel(parent:GetFrameLevel() + 3)
    f.back = DungeonRouteWindow.applyCircularMask(f, "BORDER", DOOR_SIZE + 1)
    f.back:SetVertexColor(0, 0, 0, 0.6)
    f.ring = DungeonRouteWindow.applyCircularMask(f, "BACKGROUND", DOOR_SIZE + 2.5)
    f.ring:SetVertexColor(color[1], color[2], color[3], 0.9)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(DOOR_SIZE - 1.5, DOOR_SIZE - 1.5); f.icon:SetPoint("CENTER", 0, 0)
    local ok = false
    for _, name in ipairs(DOOR_ATLAS) do
        if DungeonRouteWindow.setMarkAtlas(f.icon, name) then ok = true; break end
    end
    if not ok then
        f.icon:SetColorTexture(color[1], color[2], color[3], 1)
        f.icon:SetSize(4, 4)
    end
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.text:SetPoint("TOP", f, "BOTTOM", 0, -2)
    do local face, size = f.text:GetFont(); if face then f.text:SetFont(face, (size or 12) - 1, "OUTLINE") end end
    ns.GetLocalizedEntryField(f.text, labelKey)
    f.text:SetTextColor(color[1], color[2], color[3])
    return f
end

function DungeonRouteWindow.createEntranceMark(parent)
    return DungeonRouteWindow.createDoorMark("LEG_ENTRANCE", CAT.entrance, parent)
end

local portalMarks = {}
function DungeonRouteWindow.plotPortals(greenVal, page, sc)
    local n = 0
    for _, po in ipairs(greenVal and greenVal.portals or {}) do
        if page and po.page == page.key and DungeonRouteWindow.inView(po.pos) then
            n = n + 1
            local f = portalMarks[n]
            if not f then f = DungeonRouteWindow.createDoorMark("LEG_EXIT", CAT.link); portalMarks[n] = f end
            DungeonRouteWindow.updateWidgetAnchorPosition(f, sc, po.pos)
            f:Show()
        end
    end
    for i = n + 1, #portalMarks do portalMarks[i]:Hide() end
end

function DungeonRouteWindow.resolveAlt(entryKey)
    local a = alts[entryKey]
    if a then return a end
    a = CreateFrame("Button", nil, overlay)
    a:SetSize(5.5, 5.5)
    a:SetFrameLevel(overlay:GetFrameLevel() + 2)
    a.ring = DungeonRouteWindow.applyCircularMask(a, "BORDER", 5.5)
    a.inner = DungeonRouteWindow.applyCircularMask(a, "ARTWORK", 4)
    a.inner:SetVertexColor(0, 0, 0, 0.3)
    a.text = a:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    a.text:SetPoint("CENTER", 0, 0)
    a.icon = a:CreateTexture(nil, "OVERLAY")
    a.icon:SetSize(4, 4); a.icon:SetPoint("CENTER", 0, 0)
    a:SetAlpha(0.6)
    a:SetScript("OnEnter", function(self)
        DungeonRouteWindow.stepTooltip(self, unitState.viewed, self.index)
        GameTooltip:AddLine(L.LEG_ALT, 0.8, 0.8, 0.8); GameTooltip:Show()
    end)
    a:SetScript("OnLeave", GameTooltip_Hide)
    alts[entryKey] = a
    return a
end

local LINK_ICON = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up"
function DungeonRouteWindow.resolveLink(entryKey)
    local leftPos = links[entryKey]
    if leftPos then return leftPos end
    leftPos = CreateFrame("Button", nil, overlay)
    leftPos:SetFrameLevel(overlay:GetFrameLevel() + 3)
    leftPos.leader = overlay:CreateLine(nil, "ARTWORK")
    leftPos.leader:SetThickness(1); leftPos.leader:SetColorTexture(0.45,0.8,1,0.65); leftPos.leader:Hide()
    leftPos:SetSize(LINK_SIZE, LINK_SIZE)
    leftPos.bg = DungeonRouteWindow.applyCircularMask(leftPos, "BACKGROUND", LINK_SIZE + 1)
    leftPos.bg:SetVertexColor(0.02, 0.06, 0.12, 0.8)
    leftPos.tex = leftPos:CreateTexture(nil, "ARTWORK")
    -- floor change: the game's door icon (arrow icon as the fallback)
    local doorOk = false
    for _, name in ipairs(LINK_ATLAS) do
        if DungeonRouteWindow.setMarkAtlas(leftPos.tex, name) then doorOk = true; break end
    end
    if doorOk then leftPos.tex:SetSize(LINK_SIZE - 1.5, LINK_SIZE - 1.5); leftPos.tex:SetPoint("CENTER", 0, 0)
    else leftPos.tex:SetSize(4.5, 4.5); leftPos.tex:SetPoint("BOTTOMRIGHT", 1.5, -1); leftPos.tex:SetTexture(LINK_ICON) end
    leftPos.doorIcon = doorOk
    leftPos.number=leftPos:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    leftPos.number:SetPoint("CENTER");leftPos.number:SetTextColor(0.55,0.85,1)
    leftPos.name = leftPos:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    leftPos.name:SetPoint("TOP", leftPos, "BOTTOM", 0, -1)
    do local face, size = leftPos.name:GetFont(); if face then leftPos.name:SetFont(face, (size or 12) - 1, "OUTLINE") end end
    leftPos.name:SetTextColor(0.55, 0.85, 1)
    leftPos.nameBg = leftPos:CreateTexture(nil, "BORDER")
    leftPos.nameBg:SetColorTexture(0, 0, 0, 0.6)
    leftPos.nameBg:SetPoint("TOPLEFT", leftPos.name, "TOPLEFT", -3, 1)
    leftPos.nameBg:SetPoint("BOTTOMRIGHT", leftPos.name, "BOTTOMRIGHT", 3, -1)
    leftPos:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.label or "", 1, 1, 1, 1, true)
        if not self.name:IsShown() and (self.name:GetText() or "") ~= "" then GameTooltip:AddLine(self.name:GetText(), 0.55, 0.85, 1) end
        if self.approx then GameTooltip:AddLine(L.APPROX, 1, 0.75, 0.3, true) end
        if self.toPage then GameTooltip:AddLine(L.LINK_CLICK, 0.5, 0.8, 1) end
        GameTooltip:Show()
    end)
    leftPos:SetScript("OnLeave", GameTooltip_Hide)
    leftPos:SetScript("OnClick", function(self)
        if not self.toPage then return end
        DungeonRouteWindow.selectFloor(unitState.viewed, self.toPage)
        if self.toPos then DungeonRouteWindow.focusMapPosition(unitState.viewed, self.toPage, self.toPos) end
        GameTooltip_Hide(); ns.RefreshMap()
    end)
    links[entryKey] = leftPos
    return leftPos
end

-----------------------------------------------------------------------------
-- List Scroll Bar
-----------------------------------------------------------------------------
function DungeonRouteWindow.listScrollBar()
    return listScroll and (listScroll.ScrollBar or _G.EzWoW_DungeonRouteGuideListScrollScrollBar)
end

function DungeonRouteWindow.assignListOffset(offset)
    local maximum = listScroll.maxOffset or 0
    offset = math.max(0, math.min(maximum, offset or 0))
    listScroll:SetVerticalScroll(offset)
    local statusBar = DungeonRouteWindow.listScrollBar()
    if statusBar and statusBar.SetValue then statusBar:SetValue(offset) end
    if listScrollKey then listOffsets[listScrollKey] = offset end
end

function DungeonRouteWindow.listWheel(_, delta)
    DungeonRouteWindow.assignListOffset((listOffsets[listScrollKey] or 0) - delta * 36)
end

function DungeonRouteWindow.beginList(d, tab)
    listScrollKey = d.key .. ":" .. tab
    listRestoreOffset = listOffsets[listScrollKey] or 0
end

function DungeonRouteWindow.finishList(height)
    local viewport = DungeonRouteWindow.getSafeFrameHeight(listScroll, 300)
    listContent:SetHeight(math.max(viewport, height))
    listScroll.maxOffset = math.max(0, height - viewport)
    if listScroll.UpdateScrollChildRect then listScroll:UpdateScrollChildRect() end
    local statusBar = DungeonRouteWindow.listScrollBar()
    if statusBar then
        if statusBar.SetMinMaxValues then statusBar:SetMinMaxValues(0, listScroll.maxOffset) end
        statusBar:SetShown(listScroll.maxOffset > 0)
    end
    DungeonRouteWindow.assignListOffset(listRestoreOffset or 0)
end

function DungeonRouteWindow.resolveTextHeight(labelRegion, text, width)
    labelRegion:SetWidth(width)
    labelRegion:SetHeight(0)
    labelRegion:SetText(text)
    local height = math.max(12, math.ceil(DungeonRouteWindow.getSafeStringHeight(labelRegion, 12)))
    labelRegion:SetHeight(height)
    return height
end

function DungeonRouteWindow.resolveRow(entryKey)
    local rowEntry = rowWidgets[entryKey]
    if rowEntry then return rowEntry end
    rowEntry = CreateFrame("Button", nil, listContent)
    rowEntry:SetSize(LIST_CONTENT_W, 17)
    rowEntry:EnableMouseWheel(true)
    rowEntry:SetScript("OnMouseWheel", DungeonRouteWindow.listWheel)
    rowEntry.hl = rowEntry:CreateTexture(nil, "HIGHLIGHT"); rowEntry.hl:SetAllPoints(); rowEntry.hl:SetColorTexture(1, 1, 1, 0.08)
    rowEntry.bg = rowEntry:CreateTexture(nil, "BACKGROUND"); rowEntry.bg:SetAllPoints(); rowEntry.bg:SetColorTexture(1, 0.82, 0, 0.12)
    rowEntry.dot = DungeonRouteWindow.applyCircularMask(rowEntry, "ARTWORK", 8)
    
    rowEntry.dot:ClearAllPoints(); rowEntry.dot:SetPoint("TOPLEFT", 4, -4)
    rowEntry.mark = rowEntry:CreateTexture(nil, "ARTWORK", nil, 1)     -- same game icon as the map mark
    rowEntry.mark:SetSize(14, 14); rowEntry.mark:SetPoint("TOPLEFT", 1, -1.5)
    rowEntry.mark:Hide()
    rowEntry.check = rowEntry:CreateTexture(nil, "OVERLAY")
    rowEntry.check:SetTexture(CHECK); rowEntry.check:SetSize(14, 14); rowEntry.check:SetPoint("TOPLEFT", 1, -1)
    rowEntry.num = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    rowEntry.num:SetPoint("TOPLEFT", 14, -2); rowEntry.num:SetSize(18, 12); rowEntry.num:SetJustifyH("RIGHT")
    rowEntry.kicon = rowEntry:CreateTexture(nil, "ARTWORK")
    rowEntry.kicon:SetSize(13, 13); rowEntry.kicon:SetPoint("TOPLEFT", 20, -1.5)
    rowEntry.tag = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    rowEntry.tag:SetPoint("TOPRIGHT", -2, -2)
    rowEntry.tag:SetHeight(12)
    if rowEntry.tag.SetWordWrap then rowEntry.tag:SetWordWrap(false) end
    rowEntry.name = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    rowEntry.name:SetPoint("TOPLEFT", 37, -2)
    rowEntry.name:SetJustifyH("LEFT")
    if rowEntry.name.SetWordWrap then rowEntry.name:SetWordWrap(true) end
    rowEntry:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    rowEntry:SetScript("OnEnter", function(self)
        if self.entrance then
            local c = CAT.entrance
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.LEG_ENTRANCE, c[1], c[2], c[3])
            GameTooltip:AddLine(L.ENTRANCE_ROW_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        elseif self.group then
            local greenVal = unitState.viewed.trashGroups[self.group]
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(translationHelper(greenVal.name), 1, 0.82, 0)
            GameTooltip:AddLine(L.TRASH_ROW_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        else
            DungeonRouteWindow.stepTooltip(self, unitState.viewed, self.index)
        end
    end)
    rowEntry:SetScript("OnLeave", GameTooltip_Hide)
    rowEntry:SetScript("OnClick", function(self, button)
        if self.entrance then
            DungeonRouteWindow.showEntrance(unitState.viewed)
        elseif self.group then

            unitState.selected = nil
            unitState.cardTrash = (unitState.cardTrash == self.group) and nil or self.group
            ns.RefreshMap()
        else
            DungeonRouteWindow.stepClick(unitState.viewed, self.index, button, true)
        end
    end)
    rowWidgets[entryKey] = rowEntry
    return rowEntry
end

function DungeonRouteWindow.locateQuestSteps(d, qid)
    if not d or not qid then return nil, nil end
    local firstIdx, names = nil, {}
    for index, step in ipairs(d.steps or {}) do
        for _, entityID in ipairs(step.quests or {}) do
            if entityID == qid then
                if not firstIdx then firstIdx = index end
                names[#names + 1] = ns.ResolveRouteStepDisplayTitle(d, index)
                break
            end
        end
    end
    return firstIdx, (#names > 0 and table.concat(names, ", ") or nil)
end

function DungeonRouteWindow.launchQuestInMapFinder(priorityQueue, npcName)
    if not priorityQueue then return end
    local qName = (priorityQueue.name and (translationHelper(priorityQueue.name) or priorityQueue.name.ko or priorityQueue.name.en)) or ns.QuestTitle(priorityQueue)
    if not qName or qName == "" then return end
    -- with the gamepad on, a map opened by addon code taints the gamepad
    -- navigation (Libs/EzWoWGamePad): the search only runs on an open map
    local padOn = ns.GamePad and ns.GamePad.IsActive()
    -- opened by the game itself (C_Map.OpenWorldMap): opened from addon code, the
    -- map keeps values written by tainted code and its own pins are then
    -- blocked in combat (SetPassThroughButtons)
    if WorldMapFrame and not WorldMapFrame:IsShown() and not padOn and C_Map and C_Map.OpenWorldMap
        and not (InCombatLockdown and InCombatLockdown()) then
        pcall(C_Map.OpenWorldMap)
    end
    if _G.SlashCmdList and type(_G.SlashCmdList.EZWOWMAPFINDER) == "function" then
        local npc = npcName and translationHelper(npcName)
        pcall(_G.SlashCmdList.EZWOWMAPFINDER, npc and ("N " .. npc) or ("Q " .. qName))
    end
end

function DungeonRouteWindow.questSpotsFor(d, qid)
    local byDungeon = d and qid and ns.QuestSpots and ns.QuestSpots[d.key]
    return byDungeon and byDungeon[qid] or nil
end

function DungeonRouteWindow.questById(d, qid)
    if not (d and qid and d.quests) then return nil end
    for _, q in ipairs(d.quests) do
        if q.id == qid then return q end
    end
end

function DungeonRouteWindow.summarizeQuestSpots(spots)
    if not spots or #spots == 0 then return nil end
    local counts, order = {}, {}
    for _, sp in ipairs(spots) do
        local label = translationHelper(sp.name)
        if label and label ~= "" then
            if not counts[label] then
                counts[label] = 0
                order[#order + 1] = label
            end
            counts[label] = counts[label] + 1
        end
    end
    local parts = {}
    for i = 1, math.min(#order, 4) do
        local label = order[i]
        parts[#parts + 1] = counts[label] > 1 and ("%s (%d)"):format(label, counts[label]) or label
    end
    if #order > 4 then parts[#parts + 1] = "..." end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

function DungeonRouteWindow.questSpotTooltip(owner, d, qid, spot)
    if not (owner and d and spot) then return end
    local q = DungeonRouteWindow.questById(d, qid)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(q and ns.QuestTitle(q) or translationHelper(spot.name), 1, 0.82, 0)
    local target = translationHelper(spot.name)
    if target and target ~= "" and (not q or target ~= ns.QuestTitle(q)) then
        GameTooltip:AddLine(target, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

function DungeonRouteWindow.liveQuestObjectives(questID)
    local objectives = ns.UnwrapSafeValue(C_QuestLog and C_QuestLog.GetQuestObjectives, questID)
    if ns.IsReadableValue(objectives) and type(objectives) == "table" then return objectives end
    return {}
end

local function questReady(questID)
    return ns.IsTruthySafeValue(ns.UnwrapSafeValue(C_QuestLog and C_QuestLog.IsComplete, questID))
end

local function itemCount(itemID, includeBank)
    return ns.CoerceSafeNumber(ns.UnwrapSafeValue((C_Item and C_Item.GetItemCount) or GetItemCount, itemID, includeBank))
end

local function itemInBank(itemID, carried)
    if carried ~= 0 then return false end
    local total = itemCount(itemID, true)
    return total ~= nil and total > 0
end

local function questObjectiveDone(objective)
    if ns.IsTruthySafeValue(objective.finished) then return true end
    local have = ns.CoerceSafeNumber(objective.numFulfilled)
    local want = ns.CoerceSafeNumber(objective.numRequired)
    return have ~= nil and want ~= nil and want > 0 and have >= want
end

local BARROW_SHARDS = { 277172, 277175, 277174, 277178, 277179 }
local WARDENS_BROOCH, CORRUPTED_GEMSTONE, INTRICATE_FILIGREE = 277136, 277154, 277153
local HONORED_REACTION = 6

function DungeonRouteWindow.barrowBroochProgress()
    local first = DungeonRouteWindow.resolveQuestStatus(96265)
    local followup = DungeonRouteWindow.resolveQuestStatus(96266)
    local out = {
        first = first,
        followup = followup,
        brooch = itemCount(WARDENS_BROOCH, false),
        gemstone = itemCount(CORRUPTED_GEMSTONE, false),
        filigree = itemCount(INTRICATE_FILIGREE, false),
        materials = {},
    }
    out.inBank = itemInBank(WARDENS_BROOCH, out.brooch)
    out.gemstoneInBank = first ~= "done" and itemInBank(CORRUPTED_GEMSTONE, out.gemstone)
    out.filigreeInBank = followup == "active" and itemInBank(INTRICATE_FILIGREE, out.filigree)
    if first ~= "missing" or followup ~= "missing" or (out.gemstone and out.gemstone > 0)
        or out.gemstoneInBank or (out.brooch and out.brooch > 0) or out.inBank then
        out.shards = #BARROW_SHARDS
        out.combined = true
    else
        local collected = 0
        for _, id in ipairs(BARROW_SHARDS) do
            local count = itemCount(id, false)
            if not count then collected = nil; break end
            if count > 0 then collected = collected + 1 end
        end
        out.shards = collected
    end
    local faction = ns.UnwrapSafeValue(C_Reputation and C_Reputation.GetFactionDataByID, 2819)
    if ns.IsReadableValue(faction) and type(faction) == "table" then
        out.reaction = ns.CoerceSafeNumber(faction.reaction)
        local current = ns.CoerceSafeNumber(faction.currentStanding)
        local lo = ns.CoerceSafeNumber(faction.currentReactionThreshold)
        local hi = ns.CoerceSafeNumber(faction.nextReactionThreshold)
        if current and lo and hi and hi > lo then out.reputation = ("%d/%d"):format(current - lo, hi - lo) end
    end
    if followup == "active" then
        out.turnIn = questReady(96266)
        for _, objective in ipairs(DungeonRouteWindow.liveQuestObjectives(96266)) do
            if ns.IsReadableValue(objective) and type(objective) == "table" then
                local what = ns.CoerceSafeString(objective.text)
                if what and not questObjectiveDone(objective) then
                    out.materials[#out.materials + 1] = what
                end
            end
        end
    end
    return out
end

function DungeonRouteWindow.barrowBroochText(q, state)
    local unknown = L.Q_GOAL_UNKNOWN or "Progress unavailable"
    if q.id == 96265 then
        if state.first == "done" then return L.BROOCH_GEM_TURNED_IN end
        if state.gemstoneInBank and not questReady(q.id) then return L.BROOCH_GEM_BANK end
        if state.first == "active" then return L.BROOCH_GEM_RETURN end
        if state.gemstone and state.gemstone > 0 then return L.BROOCH_GEM_USE end
        return state.shards and L.BROOCH_SHARDS:format(state.shards, #BARROW_SHARDS) or unknown
    end
    if state.brooch and state.brooch > 0 then return L.BROOCH_CARRIED end
    if state.inBank then return L.BROOCH_BANK end
    local phase = state.followup == "done" and L.BROOCH_CHECK_BAGS
        or state.turnIn and L.BROOCH_TURN_IN
        or state.followup == "active" and L.BROOCH_COLLECT
        or state.first == "done" and L.BROOCH_ACCEPT
        or L.BROOCH_START_FIRST
    local rank = state.reaction and ns.CoerceSafeString(_G["FACTION_STANDING_LABEL" .. state.reaction]) or unknown
    if state.reputation then rank = rank .. " " .. state.reputation end
    local filigree = state.filigree and (state.filigree > 0 and L.Q_DONE
        or state.filigreeInBank and L.BROOCH_FILIGREE_BANK
        or state.reaction and (state.reaction < HONORED_REACTION and L.BROOCH_FILIGREE_HONORED
            or L.BROOCH_FILIGREE_NEEDED)) or unknown
    local lines = { phase, L.BROOCH_WATCHERS:format(rank), L.BROOCH_FILIGREE:format(filigree) }
    if not state.turnIn and #state.materials > 0 then lines[#lines + 1] = table.concat(state.materials, "\n") end
    return table.concat(lines, "\n")
end

function DungeonRouteWindow.questSpotState(q, spot, status, objectives, brooch)
    if spot.item then
        if brooch and brooch.combined then return "done" end
        local count = itemCount(spot.item, false)
        if count then return count > 0 and "done" or "pending" end
    end
    if not spot.match then return "unknown" end
    if status == "done" or (status == "active" and questReady(q.id)) then return "done" end
    local function objectiveState(objective)
        local have = ns.CoerceSafeNumber(objective.numFulfilled)
        local want = ns.CoerceSafeNumber(objective.numRequired)
        if questObjectiveDone(objective) then return "done" end
        if ns.IsReadableValue(objective.finished) or (have and want and want > 0) then return "pending" end
        return "unknown"
    end
    for _, objective in ipairs(objectives) do
        if ns.IsReadableValue(objective) and type(objective) == "table" then
            local label = ns.CoerceSafeString(objective.text)
            if label then
                label = label:lower()
                for _, match in ipairs(spot.match) do
                    if label:find(match:lower(), 1, true) then
                        return objectiveState(objective)
                    end
                end
            end
        end
    end
    if spot.objective and #objectives == spot.objectiveCount then
        local objective = objectives[spot.objective]
        if ns.IsReadableValue(objective) and type(objective) == "table" then return objectiveState(objective) end
    end
    return "unknown"
end

function DungeonRouteWindow.questGoalRows(d, q, status, brooch)
    local spots = DungeonRouteWindow.questSpotsFor(d, q.id)
    local objectives = status == "active" and DungeonRouteWindow.liveQuestObjectives(q.id) or {}
    local rows = {}
    for _, spot in ipairs(spots or {}) do
        if DungeonRouteWindow.showQuestSpot(spot, q.id, status, brooch) then
            rows[#rows + 1] = { spot = spot, state = spot.phase and "pending"
                or DungeonRouteWindow.questSpotState(q, spot, status, objectives, brooch) }
        end
    end
    return rows
end

function DungeonRouteWindow.showQuestSpot(spot, questID, status, brooch)
    if not spot.phase then return true end
    if spot.phase == "unlock" then
        local carried = brooch and brooch.brooch or itemCount(WARDENS_BROOCH, false)
        return carried ~= nil and carried > 0
    end
    status = status or DungeonRouteWindow.resolveQuestStatus(questID)
    return (spot.phase == "accept" and status == "missing"
            and (not spot.requires or DungeonRouteWindow.resolveQuestStatus(spot.requires) == "done"))
        or (spot.phase == "turnin" and status == "active" and questReady(questID))
end

function DungeonRouteWindow.nextQuestSpot(rows)
    local pending, unknown
    for _, row in ipairs(rows) do
        if row.spot.phase == "turnin" then return row.spot end
        if row.state == "pending" and not pending then pending = row.spot end
        if row.state == "unknown" and not unknown then unknown = row.spot end
    end
    return pending or unknown
end

function DungeonRouteWindow.focusedQuestSpot(d, questID)
    local focus = unitState.questFocus
    if focus and focus.d == d and focus.id == questID then return focus.spot end
end

function DungeonRouteWindow.focusQuestGoal(d, q, spot, follow)
    unitState.selectedQuest, unitState.cardTrash = q.id, nil
    unitState.questFocus = (spot or follow) and { d = d, id = q.id, spot = spot, follow = follow } or nil
    unitState.selected = nil
    if spot then DungeonRouteWindow.focusMapPosition(d, spot.page, spot.pos) end
end

function DungeonRouteWindow.questGuideStage(d, q)
    local status = DungeonRouteWindow.resolveQuestStatus(q.id)
    if status == "missing" and d.key == "hyjal-summit" then
        for i = #d.quests, 1, -1 do
            local previous = d.quests[i]
            if previous.nextQuest == q.id then
                local previousStatus = DungeonRouteWindow.resolveQuestStatus(previous.id)
                if previousStatus == "done" then break end
                q, status = previous, previousStatus
                if status == "active" then break end
            end
        end
    end
    if status == "done" and q.nextQuest then
        local nextID = q.nextQuest
        for _, followup in ipairs(d.quests or {}) do
            if followup.id == nextID then
                local nextStatus = DungeonRouteWindow.resolveQuestStatus(nextID)
                if nextStatus ~= "done" then
                    q, status = followup, nextStatus
                    break
                end
                nextID = followup.nextQuest
            end
        end
    end
    return q, status
end

function DungeonRouteWindow.updateTrackedQuest(d, focus)
    local q = DungeonRouteWindow.questById(d, focus.id)
    if not q then return end
    local stage, status = DungeonRouteWindow.questGuideStage(d, q)
    local rows = DungeonRouteWindow.questGoalRows(d, stage, status)
    local spot = DungeonRouteWindow.nextQuestSpot(rows)
    if stage.id ~= focus.id or spot ~= focus.spot then
        DungeonRouteWindow.focusQuestGoal(d, stage, spot, status ~= "done")
    end
end

function DungeonRouteWindow.clickQuestSpot(pin, button)
    if button == "RightButton" then
        unitState.selectedQuest, unitState.questFocus = nil, nil
    elseif button == "LeftButton" then
        local q = DungeonRouteWindow.questById(pin.d, pin.qid)
        if not (q and pin.spot) then return end
        DungeonRouteWindow.focusQuestGoal(pin.d, q, pin.spot)
    else
        return
    end
    ns.RefreshMap()
end

function DungeonRouteWindow.activateQuestGoal(d, q)
    if not d then return end
    local status
    q, status = DungeonRouteWindow.questGuideStage(d, q)
    local barrow = d.key == "barrow-deeps" and (q.id == 96265 or q.id == 96266)
    local brooch = barrow and DungeonRouteWindow.barrowBroochProgress() or nil
    if brooch and q.id == 96266 and status == "missing" and brooch.first ~= "done"
        and not ((brooch.brooch and brooch.brooch > 0) or brooch.inBank) then
        local first = DungeonRouteWindow.questById(d, 96265)
        if first then q, status = first, brooch.first end
    end
    local rows = DungeonRouteWindow.questGoalRows(d, q, status, brooch)
    local stepIdx = DungeonRouteWindow.locateQuestSteps(d, q.id)
    local spot = DungeonRouteWindow.nextQuestSpot(rows)
    if spot and stepIdx and not (barrow or spot.match or spot.phase) then
        spot, rows = nil, {}
    end
    if spot then
        DungeonRouteWindow.focusQuestGoal(d, q, spot, d.key == "hyjal-summit")
    elseif brooch then
        DungeonRouteWindow.focusQuestGoal(d, q)
        if q.id == 96265 and brooch.first == "active"
            and (not brooch.gemstoneInBank or questReady(q.id)) then
            DungeonRouteWindow.launchQuestInMapFinder(q, q.finish and q.finish.name)
        elseif q.id == 96266 and not brooch.inBank then
            if brooch.turnIn or (brooch.first == "done" and brooch.followup == "missing") then
                DungeonRouteWindow.launchQuestInMapFinder(q, q.start and q.start.name)
            elseif brooch.followup == "active" and brooch.filigree == 0 and not brooch.filigreeInBank
                and brooch.reaction and brooch.reaction >= HONORED_REACTION then
                DungeonRouteWindow.launchQuestInMapFinder(q, { ko = "넬란나 킨아이", en = "Nelanna Keeneye" })
            end
        end
    elseif status == "active" and questReady(q.id) and q.finish then
        DungeonRouteWindow.focusQuestGoal(d, q)
        DungeonRouteWindow.launchQuestInMapFinder(q, q.finish.name)
    elseif #rows > 0 then
        DungeonRouteWindow.focusQuestGoal(d, q)
        if q.finish then DungeonRouteWindow.launchQuestInMapFinder(q) end
    else
        DungeonRouteWindow.focusQuestGoal(d, q)
        unitState.selected = stepIdx
        if stepIdx then
            local pageKey, pos = DungeonRouteWindow.stepGeo(d, stepIdx)
            DungeonRouteWindow.focusMapPosition(d, pageKey, pos)
        else
            DungeonRouteWindow.launchQuestInMapFinder(q)
        end
    end
    ns.RefreshMap()
end


function DungeonRouteWindow.resolveQuestRow(entryKey)
    local rowEntry = qrows[entryKey]
    if rowEntry then return rowEntry end
    rowEntry = CreateFrame("Button", nil, listContent)
    rowEntry:SetSize(LIST_CONTENT_W, 30)
    rowEntry:EnableMouse(true)
    rowEntry:EnableMouseWheel(true)
    rowEntry:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    rowEntry:SetScript("OnMouseWheel", DungeonRouteWindow.listWheel)
    rowEntry.sel = rowEntry:CreateTexture(nil, "BACKGROUND")
    rowEntry.sel:SetAllPoints()
    rowEntry.sel:SetColorTexture(1, 0.82, 0.25, 0.14)
    rowEntry.sel:Hide()
    rowEntry.hl = rowEntry:CreateTexture(nil, "HIGHLIGHT")
    rowEntry.hl:SetAllPoints()
    rowEntry.hl:SetColorTexture(1, 1, 1, 0.08)
    rowEntry.name = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    rowEntry.name:SetPoint("TOPLEFT", 2, 0)
    rowEntry.name:SetJustifyH("LEFT")
    if rowEntry.name.SetWordWrap then rowEntry.name:SetWordWrap(true) end
    rowEntry.status = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    rowEntry.status:SetPoint("TOPRIGHT", -2, 0)
    rowEntry.status:SetJustifyH("RIGHT")
    if rowEntry.status.SetWordWrap then rowEntry.status:SetWordWrap(false) end
    rowEntry.giver = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    rowEntry.giver:SetPoint("TOPLEFT", rowEntry.name, "BOTTOMLEFT", 6, -2)
    rowEntry.giver:SetJustifyH("LEFT")
    if rowEntry.giver.SetWordWrap then rowEntry.giver:SetWordWrap(true) end
    if not questModFrame and CreateFrame then
        questModFrame = CreateFrame("Frame")
        if questModFrame.RegisterEvent then
            questModFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
            questModFrame:SetScript("OnEvent", function(_, _, key)
                if (key == "LSHIFT" or key == "RSHIFT") and hoveredQuestRow and hoveredQuestRow.q and type(hoveredQuestRow.goal) ~= "table"
                    and (not hoveredQuestRow.IsShown or hoveredQuestRow:IsShown())
                    and GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(hoveredQuestRow)) then
                    DungeonRouteWindow.showQuestRowTooltip(hoveredQuestRow)
                end
            end)
        end
    end
    rowEntry:SetScript("OnEnter", function(self)
        if not self.q then return end
        hoveredQuestRow = self
        if type(self.goal) == "table" then
            DungeonRouteWindow.questSpotTooltip(self, unitState.viewed, self.q.id, self.goal)
        else
            DungeonRouteWindow.showQuestRowTooltip(self)
        end
    end)
    rowEntry:SetScript("OnLeave", function(self)
        if hoveredQuestRow == self then hoveredQuestRow = nil end
        GameTooltip_Hide()
    end)
    rowEntry:SetScript("OnClick", function(self, button)
        if not self.q then return end
        if button == "RightButton" then
            DungeonRouteWindow.launchQuestInMapFinder(self.q)
            return
        end
        local d = unitState.viewed
        if type(self.goal) == "table" then
            DungeonRouteWindow.focusQuestGoal(d, self.q, self.goal)
            ns.RefreshMap()
        else
            DungeonRouteWindow.activateQuestGoal(d, self.q)
        end
    end)
    qrows[entryKey] = rowEntry
    return rowEntry
end

function DungeonRouteWindow.showQuestRowTooltip(self)
    if not (self and self.q) then return end
    local expanded = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
    local shiftHint = L.Q_SHIFT_EXPAND or "Hold Shift to expand"
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.QuestTitle(self.q), 1, 0.82, 0)
    if self.q.level then GameTooltip:AddLine(("Lv %d"):format(self.q.level), 0.7, 0.7, 0.7) end
    if self.q.minLevel then
        local low = (ns.CoerceSafeNumber(ns.UnwrapSafeValue(UnitLevel, "player")) or 0) < self.q.minLevel
        GameTooltip:AddLine(L.Q_MINLEVEL_TIP:format(self.q.minLevel), low and 1 or 0.7, low and 0.4 or 0.7, low and 0.4 or 0.7)
    end
    -- where the quest is taken and handed in (2026-11-29 user: "퀘스트 목록 보상 받는곳 등")
    for _, row in ipairs({ { self.q.start, L.Q_START }, { self.q.finish, L.Q_FINISH } }) do
        local place, fmt = row[1], row[2]
        local who = place and translationHelper(place.name)
        if who and who ~= "" and fmt then
            local zone = place.zone and translationHelper(place.zone) or ""
            GameTooltip:AddLine(fmt:format(zone ~= "" and (who .. " (" .. zone .. ")") or who), 0.85, 0.85, 0.85, true)
        end
    end
    GameTooltip:AddLine(translationHelper(self.q.giver), 1, 1, 1, true)
    if DungeonRouteWindow.resolveQuestPrereqs then
        local preList, preDone, preTotal = DungeonRouteWindow.resolveQuestPrereqs(self.q)
        if preTotal > 0 then
            GameTooltip:AddLine(" ")
            local allDone = preDone == preTotal
            local header = (L.Q_PREREQS or "Prerequisites (%d/%d)"):format(preDone, preTotal)
            if allDone then
                GameTooltip:AddLine(header, 0.33, 1, 0.33)
            else
                GameTooltip:AddLine(header, 1, 0.82, 0)
            end
            local firstTodo
            for idx, entry in ipairs(preList) do
                if entry.status ~= "done" then firstTodo = idx; break end
            end
            local fromIdx, toIdx = 1, preTotal
            if not expanded and preTotal > 8 then
                if not firstTodo then
                    fromIdx = preTotal - 1
                else
                    fromIdx = math.max(1, firstTodo - 2)
                    toIdx = math.min(preTotal, fromIdx + 7)
                end
            end
            if fromIdx > 1 then
                local topLine = "  " .. (L.Q_PREREQ_MORE_DONE or "... %d earlier done"):format(fromIdx - 1)
                if toIdx >= preTotal then topLine = topLine .. " (" .. shiftHint .. ")" end
                GameTooltip:AddLine(topLine, 0.45, 0.85, 0.45)
            end
            local READY_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t "
            local WAIT_ICON  = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12:12|t "
            local TODO_ICON  = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12:12|t "
            for idx = fromIdx, toIdx do
                local entry = preList[idx]
                local title = (ns.QuestTitle and ns.QuestTitle(entry.p)) or translationHelper(entry.p.name)
                if entry.status == "done" then
                    GameTooltip:AddLine(("%s|cff55ff55%d. %s (%s)|r"):format(READY_ICON, idx, title, L.Q_DONE or "Done"))
                elseif entry.status == "active" then
                    GameTooltip:AddLine(("%s|cffffd100%d. %s (%s)|r"):format(WAIT_ICON, idx, title, L.Q_ACTIVE or "In log"))
                else
                    GameTooltip:AddLine(("%s|cffcccccc%d. %s|r |cff999999(%s)|r"):format(TODO_ICON, idx, title, L.Q_PREREQ_TODO or "Incomplete"))
                end
            end
            if toIdx < preTotal then
                local moreLine = "  " .. (L.Q_PREREQ_MORE or "... and %d more"):format(preTotal - toIdx) .. " (" .. shiftHint .. ")"
                GameTooltip:AddLine(moreLine, 0.65, 0.80, 0.95)
            end
        end
    end
    local stepIdx, stepNames = DungeonRouteWindow.locateQuestSteps(unitState.viewed, self.q.id)
    local spots = DungeonRouteWindow.questSpotsFor and DungeonRouteWindow.questSpotsFor(unitState.viewed, self.q.id) or nil
    local spotNames = (not stepNames) and DungeonRouteWindow.summarizeQuestSpots and DungeonRouteWindow.summarizeQuestSpots(spots) or nil
    if stepNames or spotNames then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.Q_TARGET_STEPS:format(stepNames or spotNames), 0.95, 0.78, 0.35, true)
    end
    if self.q.rewards and #self.q.rewards > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.Q_REWARDS, 1, 0.82, 0)
        local rewTotal = #self.q.rewards
        local rewLimit = (not expanded and rewTotal > 8) and 8 or rewTotal
        for idx = 1, rewLimit do
            local reward = self.q.rewards[idx]
            local displayName, _, quality, iconTex = ns.ItemInfo(reward.id)
            displayName = displayName or translationHelper(reward.name)
            local textureRegion = iconTex and ("|T" .. iconTex .. ":14:14|t ") or ""
            GameTooltip:AddLine(textureRegion .. ns.QualityHex(quality) .. displayName .. "|r")
        end
        if rewLimit < rewTotal then
            local moreRew = "  " .. (L.Q_PREREQ_MORE or "... and %d more"):format(rewTotal - rewLimit) .. " (" .. shiftHint .. ")"
            GameTooltip:AddLine(moreRew, 0.65, 0.80, 0.95)
        end
    end
    local containsStep = (stepIdx ~= nil) or (spots ~= nil and #spots > 0)
    local containsEMF = _G.SlashCmdList and type(_G.SlashCmdList.EZWOWMAPFINDER) == "function"
    if containsStep or containsEMF then
        GameTooltip:AddLine(" ")
        if containsStep then
            GameTooltip:AddLine(L.Q_CLICK_STEP, 0.5, 0.8, 1, true)
        end
        if containsEMF then
            GameTooltip:AddLine(L.Q_CLICK_MAP, 0.294, 0.784, 0.910, true)
        end
    end
    GameTooltip:Show()
end

function DungeonRouteWindow.resolveQuestStatus(entityID)
    if ns.IsTruthySafeValue(ns.UnwrapSafeValue(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, entityID))
        or ns.IsTruthySafeValue(ns.UnwrapSafeValue(IsQuestFlaggedCompleted, entityID)) then return "done" end
    if ns.IsTruthySafeValue(ns.UnwrapSafeValue(C_QuestLog and C_QuestLog.IsOnQuest, entityID)) then return "active" end
    return "missing"
end
ns.QuestStatus = DungeonRouteWindow.resolveQuestStatus

function DungeonRouteWindow.resolvePrereqStatus(prereq)
    if not prereq then return "missing" end
    if prereq.ids then
        local anyActive = false
        for _, qid in ipairs(prereq.ids) do
            local st = DungeonRouteWindow.resolveQuestStatus(qid)
            if st == "done" then return "done" end
            if st == "active" then anyActive = true end
        end
        return anyActive and "active" or "missing"
    end
    return DungeonRouteWindow.resolveQuestStatus(prereq.id)
end

function DungeonRouteWindow.resolveQuestPrereqs(q)
    local out, doneCnt = {}, 0
    if not q or not q.prereqs or #q.prereqs == 0 then return out, 0, 0 end
    local pFac = ns.CoerceSafeString and ns.CoerceSafeString(ns.UnwrapSafeValue(UnitFactionGroup, "player")) or nil
    for _, p in ipairs(q.prereqs) do
        if not p.faction or not pFac or p.faction == pFac then
            local st = DungeonRouteWindow.resolvePrereqStatus(p)
            if st == "done" then doneCnt = doneCnt + 1 end
            out[#out + 1] = { p = p, status = st }
        end
    end
    return out, doneCnt, #out
end

function DungeonRouteWindow.assignTab(tab) ns.db.listTab = tab; ns.RefreshMap() end

-----------------------------------------------------------------------------
-- Persist Position
-----------------------------------------------------------------------------
function DungeonRouteWindow.persistPosition()
    local p, _, relativePoint, coordX, coordY = containerFrame:GetPoint(1)
    ns.db.frames.map = { p, relativePoint, coordX, coordY }
    if cardLayout and cardLayout:IsShown() then anchorCard() end
end

-- Header buttons. With the list shown they line up with the list's tabs under them (2026-11-27/28 user): "current"
-- over "route", "list" over "quests", "settings" over "prep", each pair one width; only X stays at the
-- window's right end. When the columns do not fit (long words), the buttons line up from the right as before.
-- Returns the x where the header's button group starts.
function DungeonRouteWindow.layoutHeaderButtons(w, CW)
    local hb = DungeonRouteWindow.headerButtons
    if not hb then return w - PAD end
    local close, menuBtn, listBtn, cur = hb[1], hb[2], hb[3], hb[4]
    local cols = { { cur, tabRoute }, { listBtn, tabQuest }, { menuBtn, tabNotes } }
    for _, c in ipairs(cols) do
        for _, btn in ipairs(c) do if btn then DungeonRouteWindow.fitButtonWidthToLabel(btn) end end
    end
    local listLeft = PAD + CW + PAD
    local widths
    if ns.db.showList and tabRoute and tabQuest and tabNotes then
        local need, sum = {}, 0
        for i, c in ipairs(cols) do
            need[i] = math.max(DungeonRouteWindow.fullTextWidth(c[1]:GetFontString(), 30),
                DungeonRouteWindow.fullTextWidth(c[2]:GetFontString(), 30))
            sum = sum + need[i]
        end
        -- the three columns, their two gaps, a gap, X
        local budget = (w - PAD) - listLeft - (close:GetWidth() or 22) - 6
        local pad = 14
        while pad > 6 and sum + 3 * pad > budget do pad = pad - 1 end
        if sum + 3 * pad <= budget then
            widths = {}
            for i = 1, 3 do widths[i] = math.floor(need[i] + pad + 0.5) end
        end
    end
    cur:ClearAllPoints(); listBtn:ClearAllPoints(); menuBtn:ClearAllPoints()
    if widths then
        cur:SetPoint("TOPLEFT", containerFrame, "TOPLEFT", listLeft, -4)
        listBtn:SetPoint("LEFT", cur, "RIGHT", 2, 0)
        menuBtn:SetPoint("LEFT", listBtn, "RIGHT", 2, 0)
        for i, c in ipairs(cols) do c[1]:SetWidth(widths[i]); c[2]:SetWidth(widths[i]) end
        return listLeft
    end
    menuBtn:SetPoint("RIGHT", close, "LEFT", -2, 0)
    listBtn:SetPoint("RIGHT", menuBtn, "LEFT", -2, 0)
    cur:SetPoint("RIGHT", listBtn, "LEFT", -6, 0)
    local used = 10
    for _, btn in ipairs(hb) do used = used + (btn:GetWidth() or 0) end
    return w - PAD - used
end

-----------------------------------------------------------------------------
-- Window size by the bottom-right corner (2026-11-28 user: drag the corner; text and pictures grow with it):
-- dragging sets the window's scale, so the map, list, text and icons all grow or shrink together; the
-- top-left corner stays where it is. Saved as ns.db.scale; "reset positions" in the settings sets it back.
-----------------------------------------------------------------------------
local SCALE_MIN, SCALE_MAX = 0.6, 2.0
local resizeGrip, resizing
function DungeonRouteWindow.clampScale(s)
    s = tonumber(s) or 1
    if s ~= s then s = 1 end
    return math.max(SCALE_MIN, math.min(SCALE_MAX, s))
end

-- The scale that puts the bottom-right corner nearest to the cursor while the top-left corner stays put
-- (left / top / cursor in UIParent units, w / h the window's own unscaled size); never larger than what
-- still fits on the screen from there.
function DungeonRouteWindow.resizeScaleAt(left, top, w, h, cx, cy, screenW, screenH)
    if not (w and h and w > 0 and h > 0) then return DungeonRouteWindow.clampScale(1) end
    local dx, dy = cx - left, top - cy
    local s = (dx * w + dy * h) / (w * w + h * h)
    if screenW and screenH then s = math.min(s, (screenW - left) / w, top / h) end
    return DungeonRouteWindow.clampScale(s)
end

local function gripTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(L.TIP_RESIZE:format(math.floor((containerFrame:GetScale() or 1) * 100 + 0.5)), 1, 1, 1, 1, true)
    GameTooltip:Show()
end

function DungeonRouteWindow.resizeTick()
    if not resizing or not containerFrame then return end
    local ui = UIParent:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    if not (cx and cy and ui and ui > 0) then return end
    local s = DungeonRouteWindow.resizeScaleAt(resizing.left, resizing.top, containerFrame:GetWidth(), containerFrame:GetHeight(),
        cx / ui, cy / ui, UIParent:GetWidth(), UIParent:GetHeight())
    if math.abs(s - (containerFrame:GetScale() or 1)) < 0.005 then return end
    containerFrame:SetScale(s)
    containerFrame:ClearAllPoints()
    containerFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", resizing.left / s, resizing.top / s)
    ns.db.scale = s
    if GameTooltip:IsOwned(resizeGrip) then gripTooltip(resizeGrip) end
end

function DungeonRouteWindow.beginResize()
    if not containerFrame or ns.db.locked then return end
    local s = containerFrame:GetScale() or 1
    local left, top = containerFrame:GetLeft(), containerFrame:GetTop()
    if not (left and top) then return end
    if picker then picker:Hide() end
    if floorList then floorList:Hide() end
    resizing = { left = left * s, top = top * s }
    resizeGrip:SetScript("OnUpdate", DungeonRouteWindow.resizeTick)
end

function DungeonRouteWindow.endResize()
    if not resizing then return end
    resizing = nil
    resizeGrip:SetScript("OnUpdate", nil)
    DungeonRouteWindow.persistPosition()
    -- text widths measured at the old scale no longer fit (in game 11-28: the list's area tags cut to "지..."):
    -- everything is measured and laid out again at the new one
    containerFrame.layoutSig = nil
    DungeonRouteWindow.layoutWindowRegions()
    if ns.OnLanguageChanged then ns.OnLanguageChanged() else ns.RefreshMap() end
end

function DungeonRouteWindow.buildResizeGrip()
    resizeGrip = CreateFrame("Button", nil, containerFrame)
    resizeGrip:SetSize(16, 16)
    resizeGrip:SetPoint("BOTTOMRIGHT", -2, 2)
    resizeGrip:SetFrameLevel(containerFrame:GetFrameLevel() + 30)
    resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeGrip:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then DungeonRouteWindow.beginResize() end end)
    resizeGrip:SetScript("OnMouseUp", function() DungeonRouteWindow.endResize() end)
    resizeGrip:SetScript("OnHide", function() DungeonRouteWindow.endResize() end)
    resizeGrip:SetScript("OnEnter", gripTooltip)
    resizeGrip:SetScript("OnLeave", GameTooltip_Hide)
    resizeGrip:SetShown(not ns.db.locked)
end

-- the settings' "reset positions": normal size again
function ns.ResetMapWindowScale()
    ns.db.scale = 1
    if containerFrame then containerFrame:SetScale(1) end
end

function DungeonRouteWindow.layoutWindowRegions()
    local StyleService = ns.db.mapSize
    local d = unitState.viewed
    local is3D = ns.Map3D and ns.Map3D.Active(d)
    local entryValue = DungeonRouteWindow.viewOf(d and DungeonRouteWindow.resolveCurrentPage(d))
    local CW = is3D and StyleService or math.floor(StyleService * entryValue[3] / entryValue[4] + 0.5)
    local w = math.max(360, PAD + CW + PAD + (ns.db.showList and LISTW or 0))
    -- the dungeon box has one size for every dungeon (DD_W; 2026-11-28 user), never running under the header buttons;
    -- a dungeon with several areas puts the area box and the next-objective tag right beside it on the same row
    -- ("한줄로"): when the row is tight they use their short forms (plotFloors)
    local supportsAreas = not is3D or (ns.Map3D.HasRegions and ns.Map3D.HasRegions(d))
    local floors = supportsAreas and d and #(DungeonRouteWindow.resolveDungeonFloorGeometry(d).pages or {}) >= 2
    local floorRow, floorRoom, floorBox = false, 0, 0
    local headerLeft = DungeonRouteWindow.layoutHeaderButtons(w, CW)
    if dropdown and DungeonRouteWindow.headerButtons then
        local room = headerLeft - 4 - PAD
        local ddW = math.max(120, math.min(DD_W, room))
        if floors then
            -- The dungeon box and the area box are one size, side by side in the room the header buttons leave
            -- (2026-11-29 user: "상단 콤보 선택 사이즈 같게 해줘"; the area box took its width from its words:
            -- 95, 110, 155 px from page to page). With the list hidden the row is short: the two halves still
            -- fit, and no box runs under a header button (same report: "목록 버튼 누르면 겹칩 생겨", the area
            -- box had a floor of 100 px and lay over "현재 던전").
            ddW = math.max(BOX_MIN_W, math.min(DD_W, math.floor((room - 4) / 2)))
            floorBox = ddW
            if titleStr then titleStr:SetText(DungeonRouteWindow.titleText(d)) end
            floorRoom = math.max(0, room - ddW - 4)
        end
        dropdown:SetWidth(ddW)
    end
    if floorBtn then
        floorBtn:ClearAllPoints()
        if floorRow then floorBtn:SetPoint("TOPLEFT", containerFrame, "TOPLEFT", PAD, -(HEADER - 2))
        else floorBtn:SetPoint("LEFT", dropdown, "RIGHT", 4, 0) end
        floorBtn.room, floorBtn.box = floorRoom, floorBox
    end
    local top = HEADER + (floorRow and FLOOR_ROW or 0)
    local legendH = DungeonRouteWindow.layoutLegend(CW)
    containerFrame:SetSize(w, top + StyleService + 3 + legendH + FOOT_H + 6)
    canvasFrame:ClearAllPoints()
    canvasFrame:SetPoint("TOPLEFT", PAD, -top)
    canvasFrame:SetSize(CW, StyleService)
    if picker and picker:IsShown() then DungeonRouteWindow.layoutPicker() end
    legend:ClearAllPoints()
    legend:SetPoint("TOPLEFT", canvasFrame, "BOTTOMLEFT", 0, -3)
    itemList:SetShown(ns.db.showList)
    itemList:SetHeight(StyleService + 3 + legendH)
    listScroll:SetHeight(StyleService + 3 + legendH - 26)
end

-----------------------------------------------------------------------------
-- The icon switches wrap on narrow maps, with the north badge at the right edge of the last row.
-- A selected step stays shown.
-----------------------------------------------------------------------------
local legendItems = {}
local LEGEND_KEYS = { "entrance", "boss", "rare", "npc", "quest", "link", "path" }

function DungeonRouteWindow.hiddenMarks()
    local hidden = ns.db and ns.db.hiddenMarks
    if type(hidden) ~= "table" then
        hidden = {}
        if ns.db then ns.db.hiddenMarks = hidden end
    end
    return hidden
end

function DungeonRouteWindow.markKindShown(key)
    if key == "path" then return not (ns.db and ns.db.showPath == false) end
    return not DungeonRouteWindow.hiddenMarks()[key]
end

function DungeonRouteWindow.syncLegend(d)
    d = d or (unitState and unitState.viewed)
    for _, it in ipairs(legendItems) do
        local on = DungeonRouteWindow.markKindShown(it.key)
        it.check:SetShown(on)
        if it.key == "path" then
            local has = (not d) or (ns.RoutePaths and ns.RoutePaths[d.key]) and true or false
            it.dot:SetAlpha(has and (on and 1 or 0.35) or 0.25)
            it.fs:SetAlpha(has and (on and 1 or 0.45) or 0.35)
        else
            it.dot:SetAlpha(on and 1 or 0.35)
            it.fs:SetAlpha(on and 1 or 0.45)
        end
    end
end

function DungeonRouteWindow.toggleMarkKind(key)
    if key == "path" then
        if ns.db then ns.db.showPath = not (ns.db.showPath ~= false) end
    else
        local hidden = DungeonRouteWindow.hiddenMarks()
        hidden[key] = (not hidden[key]) or nil
    end
    DungeonRouteWindow.syncLegend()
    ns.RefreshMap(true)
end

-- places the items (and the map tools) in rows as wide as the map; returns the legend's height
function DungeonRouteWindow.layoutLegend(width)
    if not legend then return LEGEND_ROW end
    width = width or DungeonRouteWindow.getSafeFrameWidth(canvasFrame, 300)
    local x, row = 0, 0
    for _, it in ipairs(legendItems) do
        it.fs:SetText(L["LEG_" .. it.key:upper()])
        local w = 30 + math.ceil(DungeonRouteWindow.getSafeStringWidth(it.fs, 40)) + 2
        if x > 0 and x + w > width then x, row = 0, row + 1 end
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", legend, "TOPLEFT", x, -row * LEGEND_ROW)
        it:SetSize(w, LEGEND_ROW)
        x = x + w + 8
    end
    if orientationBadge and orientationBadge:IsShown() then
        if x > 0 and x + orientationBadge:GetWidth() > width then row = row + 1 end
        orientationBadge:ClearAllPoints()
        orientationBadge:SetPoint("TOPRIGHT", legend, "TOPLEFT", width, -row * LEGEND_ROW - 1)
    end
    legend:SetSize(math.max(1, width), (row + 1) * LEGEND_ROW)
    return (row + 1) * LEGEND_ROW
end

function DungeonRouteWindow.buildLegend()
    legend = CreateFrame("Frame", nil, containerFrame)
    legend:SetSize(400, LEGEND_ROW)
    for _, lookupKey in ipairs(LEGEND_KEYS) do
        local it = CreateFrame("Button", nil, legend)
        it.key = lookupKey
        it.edge = it:CreateTexture(nil, "BORDER")
        it.edge:SetSize(12, 12); it.edge:SetPoint("LEFT", 0, 0)
        it.edge:SetColorTexture(0.42, 0.52, 0.60, 0.95)
        it.box = it:CreateTexture(nil, "ARTWORK")
        it.box:SetSize(10, 10); it.box:SetPoint("CENTER", it.edge, "CENTER", 0, 0)
        it.box:SetColorTexture(0.06, 0.09, 0.11, 1)
        it.check = it:CreateTexture(nil, "OVERLAY")
        it.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        it.check:SetSize(16, 16); it.check:SetPoint("CENTER", it.edge, "CENTER", 1, 1)
        local dot = it:CreateTexture(nil, "ARTWORK")
        if lookupKey == "path" then
            dot:SetSize(12, 3); dot:SetPoint("LEFT", 16, 0)
            dot:SetColorTexture(1, 0.84, 0.25, 1)
        else
            dot:SetSize(14, 14); dot:SetPoint("LEFT", 15, 0)
            local names = (lookupKey == "entrance" and DOOR_ATLAS) or (lookupKey == "link" and LINK_ATLAS) or { MARK_ATLAS[lookupKey] }
            local okIcon = false
            for _, name in ipairs(names) do
                if DungeonRouteWindow.setMarkAtlas(dot, name) then okIcon = true; break end
            end
            if not okIcon then
                dot:Hide()
                dot = DungeonRouteWindow.applyCircularMask(it, "ARTWORK", 9)
                dot:ClearAllPoints(); dot:SetPoint("LEFT", 17, 0)
                dot:SetVertexColor(CAT[lookupKey][1], CAT[lookupKey][2], CAT[lookupKey][3], 1)
            end
        end
        it.dot = dot
        it.fs = it:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        it.fs:SetPoint("LEFT", 30, 0)
        local hl = it:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.06)
        it:SetScript("OnClick", function(self) DungeonRouteWindow.toggleMarkKind(self.key) end)
        it:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L["LEG_" .. self.key:upper()], 1, 1, 1)
            if self.key == "path" then
                GameTooltip:AddLine(L.TIP_PATH, 0.8, 0.8, 0.8, true)
                local d = unitState and unitState.viewed
                if d and not (ns.RoutePaths and ns.RoutePaths[d.key]) then
                    GameTooltip:AddLine(L.NO_PATH, 0.65, 0.65, 0.65, true)
                end
            else
                GameTooltip:AddLine(L.LEGEND_TOGGLE_TIP, 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end)
        it:SetScript("OnLeave", GameTooltip_Hide)
        legendItems[#legendItems + 1] = it
    end
    DungeonRouteWindow.syncLegend()
    DungeonRouteWindow.layoutLegend()
end

function ns.OnLanguageChanged()
    for _, buttonWidget in ipairs(fitBtns) do DungeonRouteWindow.fitButtonWidthToLabel(buttonWidget) end
    if legend then DungeonRouteWindow.layoutLegend() end
    if containerFrame then DungeonRouteWindow.layoutWindowRegions() end   -- button widths changed: picker width too
    if ns.RefreshAll then ns.RefreshAll() end
end

-----------------------------------------------------------------------------
-- Resolve Page Name
-----------------------------------------------------------------------------
function DungeonRouteWindow.resolvePageName(p, entryKey) return p.name and translationHelper(p.name) or L.PAGE:format(entryKey) end

function DungeonRouteWindow.resolveDarkBackdrop(f, a)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(0.114, 0.157, 0.192, a or 0.92)
    f:SetBackdropBorderColor(0.204, 0.298, 0.357, 0.90)
    if ns.Skin then ns.Skin.Button(f) end
end

local plotFloors

function buildFloorPicker()
    -- in the header beside the dungeon picker, never on the map (layoutWindowRegions places it)
    floorBtn = CreateFrame("Button", nil, containerFrame, "BackdropTemplate")
    floorBtn:SetFrameLevel(containerFrame:GetFrameLevel() + 6)
    floorBtn:SetPoint("LEFT", dropdown, "RIGHT", 4, 0)
    floorBtn:SetSize(160, 20)
    floorBtn:EnableMouse(true)
    floorBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    DungeonRouteWindow.resolveDarkBackdrop(floorBtn, 0.94)
    local arrow = floorBtn:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    arrow:SetSize(14, 14); arrow:SetPoint("RIGHT", -4, -2)
    floorBtn.text = floorBtn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    floorBtn.text:SetPoint("LEFT", 6, 0)
    floorBtn.text:SetPoint("RIGHT", arrow, "LEFT", -2, 0)
    floorBtn.text:SetJustifyH("LEFT")
    if floorBtn.text.SetWordWrap then floorBtn.text:SetWordWrap(false) end
    local hlVal = floorBtn:CreateTexture(nil, "HIGHLIGHT"); hlVal:SetAllPoints(); hlVal:SetColorTexture(1, 1, 1, 0.08)
    floorBtn:SetScript("OnClick", function()
        if menu then menu:Hide() end
        picker:Hide()
        floorList:SetShown(not floorList:IsShown())
    end)
    floorBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L.AREA_TIP:format(self.count or 0), 1, 1, 1, 1, true); GameTooltip:Show()
    end)
    floorBtn:SetScript("OnLeave", GameTooltip_Hide)

    floorNext = CreateFrame("Button", nil, containerFrame, "BackdropTemplate")
    floorNext:SetFrameLevel(containerFrame:GetFrameLevel() + 6)
    floorNext:SetPoint("LEFT", floorBtn, "RIGHT", 3, 0)
    floorNext:SetSize(120, 20)
    floorNext:EnableMouse(true)
    floorNext:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    DungeonRouteWindow.resolveDarkBackdrop(floorNext, 0.94)
    if floorNext.SetBackdropBorderColor then floorNext:SetBackdropBorderColor(0.918, 0.514, 0.494, 0.85) end
    floorNext.text = floorNext:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    floorNext.text:SetPoint("LEFT", 5, 0)
    floorNext.text:SetPoint("RIGHT", -5, 0)
    floorNext.text:SetJustifyH("LEFT")
    if floorNext.text.SetWordWrap then floorNext.text:SetWordWrap(false) end
    local nhl = floorNext:CreateTexture(nil, "HIGHLIGHT"); nhl:SetAllPoints(); nhl:SetColorTexture(0.918, 0.514, 0.494, 0.14)
    floorNext:SetScript("OnClick", function(self)
        DungeonRouteWindow.selectFloor(unitState.viewed, self.key)
        floorList:Hide(); ns.RefreshMap()
    end)
    floorNext:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.full or "", 1, 1, 1, 1, true)
        GameTooltip:AddLine(L.LINK_CLICK, 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    floorNext:SetScript("OnLeave", GameTooltip_Hide)

    floorList = CreateFrame("Frame", nil, containerFrame, "BackdropTemplate")
    DungeonRouteWindow.applyPanelBackdrop(floorList, 0.97)
    floorList:SetFrameStrata("FULLSCREEN_DIALOG")
    floorList:SetFrameLevel(containerFrame:GetFrameLevel() + 40)
    floorList:SetPoint("TOPLEFT", floorBtn, "BOTTOMLEFT", 0, -2)
    floorList:SetSize(220, 6 * 20 + 8)
    floorList:EnableMouse(true)   -- a click on the drawn list (between its rows too) stays on it
    for entryKey = 1, 6 do
        local rowEntry = CreateFrame("Button", nil, floorList)
        rowEntry:SetSize(208, 20)
        rowEntry:SetPoint("TOPLEFT", 6, -4 - (entryKey - 1) * 20)
        local rhl = rowEntry:CreateTexture(nil, "HIGHLIGHT"); rhl:SetAllPoints(); rhl:SetColorTexture(1, 1, 1, 0.1)
        rowEntry.text = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rowEntry.text:SetPoint("LEFT", 4, 0)
        rowEntry.text:SetJustifyH("LEFT")
        if rowEntry.text.SetWordWrap then rowEntry.text:SetWordWrap(false) end
        rowEntry.tag = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        rowEntry.tag:SetPoint("RIGHT", -4, 0)
        rowEntry:SetScript("OnClick", function(self)
            DungeonRouteWindow.selectFloor(unitState.viewed, self.key)
            floorList:Hide(); ns.RefreshMap()
        end)
        floorRows[entryKey] = rowEntry
    end
    floorList:SetScript("OnShow", function()
        if unitState.viewed then plotFloors(unitState.viewed, DungeonRouteWindow.resolveCurrentPage(unitState.viewed)) end
    end)
    floorList:Hide()
    floorBtn:Hide(); floorNext:Hide()
end

function DungeonRouteWindow.resolveFloorRow(entryKey)
    return floorRows[entryKey]
end

function DungeonRouteWindow.resolveFloorInfo(d)
    local left, nextPage = {}, nil
    local niVal = ns.ResolveNextIncompleteStep(d)
    for index, step in ipairs(d.steps) do
        local pgVal = DungeonRouteWindow.stepGeo(d, index)
        if pgVal and ns.IsPrimaryRouteStep(step) and not ns.IsRouteStepCompleted(d, index) then left[pgVal] = (left[pgVal] or 0) + 1 end
        if index == niVal then nextPage = pgVal end
    end
    local allKey = DungeonRouteWindow.allKey(d)
    if allKey then
        local sum = 0
        for _, count in pairs(left) do sum = sum + count end
        left[allKey] = sum
    end
    return left, nextPage
end

plotFloors = function(d, page)
    local pages = DungeonRouteWindow.resolveDungeonFloorGeometry(d).pages or {}
    local map3D = ns.Map3D
    local hideAreas = map3D and map3D.Active(d) and not (map3D.HasRegions and map3D.HasRegions(d))
    if #pages < 2 or not page or hideAreas then
        floorNext.hasNext = false
        floorBtn:Hide(); floorNext:Hide(); floorList:Hide()
        return
    end
    if floorList.d ~= d then floorList:Hide(); floorList.d = d end
    local left, nextPage = DungeonRouteWindow.resolveFloorInfo(d)
    local current = DungeonRouteWindow.confirmedFloor(d)
    local entryIndex, nextName = 1, nil
    for entryKey, p in ipairs(pages) do
        if p == page then entryIndex = entryKey end
        if p.key == nextPage then nextName = DungeonRouteWindow.resolvePageName(p, entryKey) end
    end
    -- the room the header leaves for the picker and the "next objective" button (layoutWindowRegions)
    local room = floorBtn.room or 0
    if room <= 0 then room = math.floor(ns.db.mapSize * view[3] / view[4] + 0.5) - 8 end
    floorBtn.count = #pages
    local pageName = DungeonRouteWindow.resolvePageName(page, entryIndex)
    local hasNext = (nextName and nextPage ~= page.key) and true or false
    local textW = DungeonRouteWindow.fullTextWidth
    -- full words first; the short forms ("2/3 name", "→ name") when the row is tight
    floorBtn.text:SetText(("|cffea837e%s|r  %s"):format(L.AREA:format(entryIndex, #pages), pageName))
    local btnWant = textW(floorBtn.text, 110) + 30
    local nextWant = 0
    if hasNext then
        floorNext.full = L.NEXT_AREA:format(nextName)
        floorNext.text:SetText(floorNext.full)
        nextWant = textW(floorNext.text, 100) + 12
    end
    if btnWant + (hasNext and nextWant + 3 or 0) > room then
        floorBtn.text:SetText(("|cffea837e%d/%d|r %s"):format(entryIndex, #pages, pageName))
        btnWant = textW(floorBtn.text, 90) + 30
        if hasNext then
            floorNext.text:SetText("→ " .. nextName)
            nextWant = textW(floorNext.text, 60) + 12
        end
    end
    local btnW
    local box = floorBtn.box or 0
    if box > 0 then
        -- one size with the dungeon box (layoutWindowRegions); its words are cut by the box when they are long.
        -- The "next objective" tag only where room is left over beside the two boxes (the floor list tags the
        -- next objective's area anyway)
        if btnWant > box then
            floorBtn.text:SetText(("|cffea837e%d/%d|r %s"):format(entryIndex, #pages, pageName))
            if hasNext then
                floorNext.text:SetText("→ " .. nextName)
                nextWant = textW(floorNext.text, 60) + 12
            end
        end
        btnW = box
        local over = room - box - 3
        if hasNext and over >= NEXT_MIN_W then floorNext:SetWidth(math.floor(math.min(nextWant, over))) else hasNext = false end
    else
        btnW = math.min(btnWant, room)
        if hasNext then
            local nextW = math.min(nextWant, math.max(60, room - btnWant - 3))
            btnW = math.min(btnWant, room - nextW - 3)
            if btnW < 100 then
                -- no room for both: the floor list still tags the next objective's area
                hasNext, btnW = false, math.min(btnWant, room)
            else
                floorNext:SetWidth(math.floor(nextW))
            end
        end
        btnW = math.floor(math.max(100, btnW))
    end
    floorBtn:SetWidth(btnW)
    floorBtn:Show()
    floorNext.hasNext = hasNext
    if hasNext then
        floorNext.key = nextPage
        floorNext:Show()
    else
        floorNext:Hide()
    end
    -- a long floor name must not run under the "next / N left" tag at the row's right: widen the list to fit
    local w = math.max(220, btnW)
    for entryKey, p in ipairs(pages) do
        local rowEntry = DungeonRouteWindow.resolveFloorRow(entryKey)
        if rowEntry then
            rowEntry.key = p.key
            rowEntry.text:SetText((p == page and "|cff55ff55> |r" or "") .. entryKey .. ". " .. DungeonRouteWindow.resolvePageName(p, entryKey))
            if p == page then rowEntry.text:SetTextColor(1, 0.82, 0) else rowEntry.text:SetTextColor(1, 1, 1) end
            local tag = {}
            if p == current then tag[#tag + 1] = L.FLOOR_HERE end
            if p.key == nextPage then tag[#tag + 1] = "|cffea837e" .. L.AREA_NEXT .. "|r" end
            if left[p.key] then tag[#tag + 1] = L.AREA_LEFT:format(left[p.key]) end
            rowEntry.tag:SetText(table.concat(tag, " · "))
            local need = DungeonRouteWindow.getSafeStringWidth(rowEntry.text, 150) + DungeonRouteWindow.getSafeStringWidth(rowEntry.tag, 0) + 32
            if need > w then w = math.floor(need + 0.5) end
            rowEntry:Show()
        end
    end
    floorList:SetSize(w, #pages * 20 + 8)
    for entryKey = 1, #pages do
        local rowEntry = DungeonRouteWindow.resolveFloorRow(entryKey)
        if rowEntry then rowEntry:SetWidth(w - 12) end
    end
    for subIndex = #pages + 1, #floorRows do floorRows[subIndex]:Hide() end
end

function ns.ResolveFloorEncounterWidgets() return floorBtn, floorNext, floorList, floorRows end

function DungeonRouteWindow.createPrimaryWidget()
    containerFrame = CreateFrame("Frame", "EzWoW_DungeonRouteGuideFrame", UIParent, "BackdropTemplate")
    -- ESC does not close the route map (2026-11-23, user: it closed with every ESC press during a run);
    -- it is closed with its X button or the toggle key/command
    DungeonRouteWindow.applyPanelBackdrop(containerFrame)
    containerFrame:SetFrameStrata("MEDIUM")
    containerFrame:SetClampedToScreen(true)
    containerFrame:SetMovable(true)
    containerFrame:EnableMouse(true)
    containerFrame:RegisterForDrag("LeftButton")
    containerFrame:SetScript("OnDragStart", function(self) if not ns.db.locked then self:StartMoving() end end)
    containerFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        DungeonRouteWindow.persistPosition()
        if picker and picker:IsShown() then DungeonRouteWindow.layoutPicker() end
    end)
    -- the window's own scale first: the saved position is in its scaled coordinates
    containerFrame:SetScale(DungeonRouteWindow.clampScale(ns.db.scale))
    local coordPos = ns.db.frames.map
    if coordPos then containerFrame:SetPoint(coordPos[1], UIParent, coordPos[2], coordPos[3], coordPos[4]) else containerFrame:SetPoint("CENTER", 200, 40) end

    local close = DungeonRouteWindow.createStyledButton(containerFrame, "X", 22, nil, function() containerFrame:Hide() end)
    close:SetPoint("TOPRIGHT", -PAD, -4)
    local menuBtn = DungeonRouteWindow.createStyledButton(containerFrame, L.BTN_MENU, 44, function() return L.BTN_MENU .. " (/ezdg config)" end, function()
        if picker then picker:Hide() end
        if floorList then floorList:Hide() end
        ns.ToggleConfig()
    end)
    menuBtn:SetPoint("RIGHT", close, "LEFT", -2, 0)
    local listBtn = DungeonRouteWindow.createStyledButton(containerFrame, L.BTN_LIST, 40, nil, function() ns.db.showList = not ns.db.showList; DungeonRouteWindow.layoutWindowRegions(); ns.RefreshMap() end)
    listBtn:SetPoint("RIGHT", menuBtn, "LEFT", -2, 0)
    
    currentBtn = DungeonRouteWindow.createStyledButton(containerFrame, L.BTN_CURRENT, 64, function() return L.TIP_CURRENT end, function()
        if unitState.current then
            unitState.viewed, unitState.selected, unitState.cardTrash, unitState.selectedQuest = unitState.current, nil, nil, nil
            unitState.page, unitState.pageManual = nil, false
            picker:Hide(); ns.RefreshMap()
        end
    end)
    currentBtn:SetPoint("RIGHT", listBtn, "LEFT", -6, 0)
    ns.GetLocalizedEntryField(menuBtn, "BTN_MENU"); ns.GetLocalizedEntryField(listBtn, "BTN_LIST"); ns.GetLocalizedEntryField(currentBtn, "BTN_CURRENT")
    DungeonRouteWindow.shrinkFontStringToFit(menuBtn, 40, 72); DungeonRouteWindow.shrinkFontStringToFit(listBtn, 36, 64); DungeonRouteWindow.shrinkFontStringToFit(currentBtn, 52, 96)
    
    local titleBtn = CreateFrame("Button", nil, containerFrame, "BackdropTemplate")
    dropdown = titleBtn
    titleBtn:SetPoint("TOPLEFT", PAD, -4)
    titleBtn:SetSize(200, 20)          -- width follows the map (layoutWindowRegions)
    DungeonRouteWindow.headerButtons = { close, menuBtn, listBtn, currentBtn }
    if titleBtn.SetBackdrop then
        titleBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        titleBtn:SetBackdropColor(0.114, 0.157, 0.192, 0.94)
        titleBtn:SetBackdropBorderColor(0.918, 0.514, 0.494, 0.90)
        if ns.Skin then ns.Skin.Button(titleBtn) end
    end
    local arrow = titleBtn:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    arrow:SetSize(14, 14)
    arrow:SetPoint("RIGHT", -4, -2)
    local thl = titleBtn:CreateTexture(nil, "HIGHLIGHT"); thl:SetAllPoints(); thl:SetColorTexture(1, 1, 1, 0.08)
    titleStr = titleBtn:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    titleStr:SetPoint("LEFT", 6, 0)
    titleStr:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
    titleStr:SetJustifyH("LEFT")
    if titleStr.SetWordWrap then titleStr:SetWordWrap(false) end
    titleBtn:SetScript("OnClick", function() if menu then menu:Hide() end; floorList:Hide(); picker:SetShown(not picker:IsShown()) end)
    titleBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L.PICK_DUNGEON, 1, 1, 1); GameTooltip:Show()
    end)
    titleBtn:SetScript("OnLeave", GameTooltip_Hide)

    canvasFrame = CreateFrame("Frame", nil, containerFrame)
    canvasFrame:SetPoint("TOPLEFT", PAD, -HEADER)
    local backdropTex = canvasFrame:CreateTexture(nil, "BACKGROUND", nil, -8)
    backdropTex:SetAllPoints(); backdropTex:SetColorTexture(0, 0, 0, 0.5)
    map2DLayer = CreateFrame("Frame", nil, canvasFrame)
    map2DLayer:SetAllPoints()
    map2DLayer:SetFrameLevel(canvasFrame:GetFrameLevel())
    mapTex = map2DLayer:CreateTexture(nil, "BACKGROUND")
    mapTex:SetAllPoints()
    for entryKey = 1, 12 do tiles[entryKey] = map2DLayer:CreateTexture(nil, "BACKGROUND") end
    noMapText = map2DLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    noMapText:SetPoint("CENTER"); ns.GetLocalizedEntryField(noMapText, "NO_MAP")
    overlay = CreateFrame("Frame", nil, map2DLayer)
    overlay:SetAllPoints()
    if overlay.SetClipsChildren then overlay:SetClipsChildren(true) end
    overlay:SetFrameLevel(canvasFrame:GetFrameLevel() + 2)
    -- under the map at the legend's right end (layoutLegend places it)
    orientationBadge = CreateFrame("Button", nil, containerFrame)
    orientationBadge:SetSize(40, 16)
    orientationBadge:SetPoint("TOPRIGHT", canvasFrame, "BOTTOMRIGHT", 0, -4)
    orientationBadge.text = orientationBadge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    orientationBadge.text:SetPoint("RIGHT")
    orientationBadge:Hide()
    orientationBadge:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.northUp and L.MAP_NORTH_TIP or L.MAP_GUIDE_TIP, 1, 1, 1, 1, true)
        if self.partial then GameTooltip:AddLine(L.PARTIAL_MINIMAP, 1, 0.7, 0.3, true) end
        if self.supplementalNative then GameTooltip:AddLine(L.MAP_CLASSIC_SUPPLEMENT, 1, 0.8, 0.4, true) end
        GameTooltip:Show()
    end)
    orientationBadge:SetScript("OnLeave", GameTooltip_Hide)

    canvasFrame:EnableMouse(true)
    canvasFrame:EnableMouseWheel(true)
    canvasFrame:SetScript("OnMouseWheel", function(_, delta) DungeonRouteWindow.zoomMap(delta) end)
    canvasFrame:RegisterForDrag("LeftButton")
    canvasFrame:SetScript("OnDragStart", function(self)
        if nav and nav.zoom > 1 and not unitState.edit then
            local coordX, coordY = GetCursorPosition()
            self.pan = {coordX, coordY, nav.x, nav.y, DungeonRouteWindow.calculateCanvasScale(), self:GetEffectiveScale()}
            self:SetScript("OnUpdate", function(themeColor)
                local cxVal, cyVal = GetCursorPosition(); local p = themeColor.pan
                if not p or not nav then return end
                if cxVal == p[7] and cyVal == p[8] then return end     
                p[7], p[8] = cxVal, cyVal
                nav.x = p[3] - (cxVal-p[1])/p[6]/p[5]
                nav.y = p[4] + (cyVal-p[2])/p[6]/p[5]
                ns.RefreshMap(true)
            end)
        elseif not ns.db.locked then containerFrame:StartMoving() end
        self.dragged = true
    end)
    canvasFrame:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil); self.pan = nil
        containerFrame:StopMovingOrSizing(); DungeonRouteWindow.persistPosition()
    end)
    canvasFrame:SetScript("OnMouseDown", function(self) self.dragged = false end)
    canvasFrame:SetScript("OnMouseUp", function(self, button)
        if self.dragged then return end
        if unitState.edit then ns.HandleRouteCanvasEditClick(button) else DungeonRouteWindow.pathClick(button) end
    end)
    canvasFrame:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil); self.pan=nil end)
    -- the path lines answer the mouse: hovering names the step, a click makes its way the bright one
    local pathHover = CreateFrame("Frame", nil, canvasFrame)
    pathHover.elapsed = 0
    pathHover:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed < 0.08 then return end
        self.elapsed = 0
        DungeonRouteWindow.pathHoverTick()
    end)
    pathHover:Hide()
    canvasFrame:HookScript("OnEnter", function() pathHover:Show() end)
    canvasFrame:HookScript("OnLeave", function() pathHover:Hide(); DungeonRouteWindow.pathHoverEnd() end)
    zoomReset = DungeonRouteWindow.createStyledButton(canvasFrame, L.MAP_FIT, 46, L.MAP_ZOOM_TIP, function()
        if nav then nav.zoom=1; ns.RefreshMap(true) end
    end)
    zoomReset:SetHeight(16)
    zoomReset:SetFrameLevel(overlay:GetFrameLevel() + 6)
    zoomReset:SetPoint("TOPRIGHT", canvasFrame, "TOPRIGHT", -5, -5)
    if ns.Map3D then ns.Map3D.Attach(canvasFrame, zoomReset) end

    entranceMark = DungeonRouteWindow.createEntranceMark()

    buildFloorPicker()

    DungeonRouteWindow.buildLegend()
    footerRegion = containerFrame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footerRegion:SetPoint("BOTTOMLEFT", PAD, 4)
    footerRegion:SetPoint("BOTTOMRIGHT", -PAD, 4)
    footerRegion:SetJustifyH("LEFT")
    if footerRegion.SetWordWrap then footerRegion:SetWordWrap(false) end
    DungeonRouteWindow.buildResizeGrip()

    itemList = CreateFrame("Frame", nil, containerFrame)
    itemList:SetPoint("TOPLEFT", canvasFrame, "TOPRIGHT", PAD, 0)
    itemList:SetWidth(LISTW - PAD)
    tabRoute = DungeonRouteWindow.createStyledButton(itemList, L.TAB_ROUTE, 54, nil, function() DungeonRouteWindow.assignTab("route") end)
    tabRoute:SetPoint("TOPLEFT", 0, 0)
    tabQuest = DungeonRouteWindow.createStyledButton(itemList, L.TAB_QUEST, 58, nil, function() DungeonRouteWindow.assignTab("quest") end)
    tabQuest:SetPoint("LEFT", tabRoute, "RIGHT", 2, 0)
    tabNotes = DungeonRouteWindow.createStyledButton(itemList, L.TAB_NOTES, 50, nil, function() DungeonRouteWindow.assignTab("notes") end)
    tabNotes:SetPoint("LEFT", tabQuest, "RIGHT", 2, 0)
    ns.GetLocalizedEntryField(tabRoute, "TAB_ROUTE"); ns.GetLocalizedEntryField(tabQuest, "TAB_QUEST"); ns.GetLocalizedEntryField(tabNotes, "TAB_NOTES")
    DungeonRouteWindow.shrinkFontStringToFit(tabRoute, 40, 62); DungeonRouteWindow.shrinkFontStringToFit(tabQuest, 40, 62); DungeonRouteWindow.shrinkFontStringToFit(tabNotes, 36, 62)
    progressText = itemList:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    progressText:SetPoint("TOPRIGHT", -4, -4)
    listScroll = CreateFrame("ScrollFrame", "EzWoW_DungeonRouteGuideListScroll", itemList, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 0, -26)
    listScroll:SetWidth(LIST_CONTENT_W)
    listContent = CreateFrame("Frame", nil, listScroll)
    listContent:SetSize(LIST_CONTENT_W, 1)
    listScroll:SetScrollChild(listContent)
    listScroll:EnableMouseWheel(true)
    listScroll:SetScript("OnMouseWheel", DungeonRouteWindow.listWheel)
    listScroll:HookScript("OnVerticalScroll", function(_, offset)
        if listScrollKey then listOffsets[listScrollKey] = offset end
    end)
    tipText = listContent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    tipText:SetJustifyH("LEFT"); tipText:SetJustifyV("TOP")
    tipText:SetWidth(LIST_CONTENT_W - 8)
    if tipText.SetWordWrap then tipText:SetWordWrap(true) end
    
    lootBar = CreateFrame("Frame", nil, listContent)
    lootBar:SetSize(LIST_CONTENT_W, 62)
    lootLabel = lootBar:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    lootLabel:SetPoint("TOPLEFT", 4, 0)
    lootBar:EnableMouseWheel(true)
    lootBar:SetScript("OnMouseWheel", DungeonRouteWindow.listWheel)
    questNote = listContent:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    questNote:SetJustifyH("LEFT"); questNote:SetJustifyV("TOP")
    questNote:SetWidth(LIST_CONTENT_W - 8)
    if questNote.SetWordWrap then questNote:SetWordWrap(true) end

    DungeonRouteWindow.buildPicker()
    buildCard()
    containerFrame:SetScript("OnHide", function()
        if picker then picker:Hide() end
        if floorList then floorList:Hide() end
    end)
    DungeonRouteWindow.layoutWindowRegions()
    ns.ApplyAlpha()
end

-----------------------------------------------------------------------------
-- Resolve Loot On Enter
-----------------------------------------------------------------------------
-- The loot button's own lines (drop sources, the Shift+click hint). They are added in each fill of the
-- item: the game fills the tooltip again when an item's data comes, and that fill drops lines added once
-- after SetItemByID (2026-12-12 check: the lines were missing on the first hover and came on the next one,
-- so the same tooltip changed its height).
local lootTipOwner = nil

local function addLootLines(tip, btn)
    if btn.from == "worldBonus" then
        tip:AddLine(L.SRC_WORLD_BONUS, 0.75, 0.75, 0.75, true)
    elseif btn.from == "world" then
        tip:AddLine(L.SRC_WORLD, 0.75, 0.75, 0.75, true)
    elseif type(btn.from) == "table" then
        tip:AddLine(L.SRC_FROM, 1, 0.82, 0)
        for _, stateFlag in ipairs(btn.from) do
            tip:AddDoubleLine(translationHelper(stateFlag.n), ("%.1f%%"):format(stateFlag.r), 1, 1, 1, 0.75, 0.75, 0.75)
        end
    end
    tip:AddLine(L.LOOT_HINT, 0.5, 0.8, 1)
end

local lootFillHooked = false
local function hookLootFills()
    if lootFillHooked then return true end
    local processor = _G.TooltipDataProcessor
    local itemType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
    if type(processor) ~= "table" or type(processor.AddTooltipPostCall) ~= "function" or itemType == nil then
        return false
    end
    processor.AddTooltipPostCall(itemType, function(tip)
        local btn = lootTipOwner
        if tip ~= GameTooltip or not btn then return end
        local ok, owner = pcall(tip.GetOwner, tip)
        if not ok or owner ~= btn then return end
        pcall(addLootLines, tip, btn)
    end)
    lootFillHooked = true
    return true
end

function DungeonRouteWindow.resolveLootOnEnter(self)
    local perFill = hookLootFills()
    lootTipOwner = perFill and self or nil
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, self.id) then
        GameTooltip:SetHyperlink("item:" .. self.id)
    end
    -- (a client without fill hooks: the lines once, as before)
    if not perFill then addLootLines(GameTooltip, self) end
    GameTooltip:Show()
end

function DungeonRouteWindow.resolveSourceText(from)
    if from == "worldBonus" then return L.SRC_WORLD_BONUS end
    if from == "world" then return L.SRC_WORLD end
    if type(from) ~= "table" or not from[1] then return nil end
    local stateFlag = ("%s %.1f%%"):format(translationHelper(from[1].n), from[1].r)
    if #from > 1 then stateFlag = stateFlag .. " " .. L.SRC_MORE:format(#from - 1) end
    return stateFlag
end

function DungeonRouteWindow.resolveLootOnClick(self)
    local _, link = ns.ItemInfo(self.id)
    if link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(link)
    elseif link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
end

function DungeonRouteWindow.resolveQualityBorder(resolvedValue, priorityQueue)
    local themeColor = priorityQueue and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[priorityQueue]
    if themeColor then resolvedValue:SetColorTexture(themeColor.r, themeColor.g, themeColor.b, 0.9) else resolvedValue:SetColorTexture(0, 0, 0, 0) end
end

local cardRows = {}
local MODEL_H = 170

function DungeonRouteWindow.resolveCardRow(entryKey)
    local rowEntry = cardRows[entryKey]
    if rowEntry then return rowEntry end
    rowEntry = CreateFrame("Button", nil, cardLayout.content)
    rowEntry:SetSize(CARD_W - 40, 20)
    rowEntry.icon = rowEntry:CreateTexture(nil, "ARTWORK")
    rowEntry.icon:SetSize(18, 18); rowEntry.icon:SetPoint("LEFT", 1, 0)
    rowEntry.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    rowEntry.border = rowEntry:CreateTexture(nil, "BACKGROUND")
    rowEntry.border:SetPoint("TOPLEFT", rowEntry.icon, "TOPLEFT", -1, 1); rowEntry.border:SetPoint("BOTTOMRIGHT", rowEntry.icon, "BOTTOMRIGHT", 1, -1)
    rowEntry.name = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    rowEntry.name:SetPoint("LEFT", rowEntry.icon, "RIGHT", 5, 0); rowEntry.name:SetPoint("RIGHT", -2, 0)
    rowEntry.name:SetJustifyH("LEFT")
    if rowEntry.name.SetWordWrap then rowEntry.name:SetWordWrap(false) end
    rowEntry.src = rowEntry:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    rowEntry.src:SetPoint("TOPLEFT", rowEntry.name, "BOTTOMLEFT", 0, -1); rowEntry.src:SetPoint("RIGHT", -2, 0)
    rowEntry.src:SetJustifyH("LEFT")
    if rowEntry.src.SetWordWrap then rowEntry.src:SetWordWrap(false) end
    local hlVal = rowEntry:CreateTexture(nil, "HIGHLIGHT"); hlVal:SetAllPoints(); hlVal:SetColorTexture(1, 1, 1, 0.08)
    rowEntry:RegisterForClicks("LeftButtonUp")
    rowEntry:SetScript("OnEnter", DungeonRouteWindow.resolveLootOnEnter)
    rowEntry:SetScript("OnLeave", GameTooltip_Hide)
    rowEntry:SetScript("OnClick", DungeonRouteWindow.resolveLootOnClick)
    cardRows[entryKey] = rowEntry
    return rowEntry
end

function DungeonRouteWindow.resolveModelCall(matchRef, method, ...)
    if not matchRef[method] then return false end
    return (pcall(matchRef[method], matchRef, ...))
end

function DungeonRouteWindow.resolveModelRotate(self)
    local coordX = GetCursorPosition()
    self.rot = (self.rot or 0) + (coordX - (self.dragX or coordX)) * 0.012
    self.dragX = coordX
    DungeonRouteWindow.resolveModelCall(self, "SetRotation", self.rot)
end

function buildCard()
    cardLayout = CreateFrame("Frame", nil, containerFrame, "BackdropTemplate")
    DungeonRouteWindow.applyPanelBackdrop(cardLayout, 0.92)
    cardLayout:SetWidth(CARD_W)
    cardLayout:EnableMouse(true)
    local close = DungeonRouteWindow.createStyledButton(cardLayout, "X", 22, nil, function() unitState.selected, unitState.cardTrash = nil, nil; ns.RefreshMap() end)
    close:SetPoint("TOPRIGHT", -4, -4)
    cardLayout.title = cardLayout:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    cardLayout.title:SetPoint("TOPLEFT", 8, -8); cardLayout.title:SetPoint("RIGHT", close, "LEFT", -4, 0)
    cardLayout.title:SetJustifyH("LEFT")
    if cardLayout.title.SetWordWrap then cardLayout.title:SetWordWrap(false) end
    cardLayout.kind = cardLayout:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    cardLayout.kind:SetPoint("TOPLEFT", cardLayout.title, "BOTTOMLEFT", 0, -3)
    local mbg = cardLayout:CreateTexture(nil, "BACKGROUND", nil, 1)
    mbg:SetPoint("TOPLEFT", 6, -44); mbg:SetPoint("TOPRIGHT", -6, -44); mbg:SetHeight(MODEL_H)
    mbg:SetColorTexture(0, 0, 0, 0.45)
    cardLayout.mbg = mbg
    local matchRef = CreateFrame("PlayerModel", nil, cardLayout)
    matchRef:SetAllPoints(mbg)
    matchRef:EnableMouse(true)
    if matchRef.EnableMouseWheel then matchRef:EnableMouseWheel(true) end
    matchRef:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" then
            self.rot, self.zoom = 0.5, 1
            DungeonRouteWindow.resolveModelCall(self, "SetRotation", self.rot); DungeonRouteWindow.resolveModelCall(self, "SetCamDistanceScale", self.zoom)
        else
            self.dragX = GetCursorPosition()
            self:SetScript("OnUpdate", DungeonRouteWindow.resolveModelRotate)
        end
    end)
    matchRef:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    matchRef:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    matchRef:SetScript("OnMouseWheel", function(self, delta)
        self.zoom = math.max(0.4, math.min(2.5, (self.zoom or 1) - delta * 0.1))
        DungeonRouteWindow.resolveModelCall(self, "SetCamDistanceScale", self.zoom)
    end)
    matchRef:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L.MODEL_HINT, 1, 1, 1, 1, true); GameTooltip:Show()
    end)
    matchRef:SetScript("OnLeave", GameTooltip_Hide)
    cardLayout.model = matchRef
    cardLayout.noModel = cardLayout:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    cardLayout.noModel:SetPoint("CENTER", mbg, "CENTER")
    ns.GetLocalizedEntryField(cardLayout.noModel, "NO_MODEL")
    cardLayout.lootLabel = cardLayout:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    cardLayout.lootLabel:SetPoint("TOPLEFT", mbg, "BOTTOMLEFT", 2, -8)
    
    cardLayout.scroll = CreateFrame("ScrollFrame", nil, cardLayout, "UIPanelScrollFrameTemplate")
    cardLayout.content = CreateFrame("Frame", nil, cardLayout.scroll)
    cardLayout.content:SetSize(CARD_W - 40, 10)
    cardLayout.scroll:SetScrollChild(cardLayout.content)
    
    local lbVal = CreateFrame("StatusBar", nil, cardLayout)
    lbVal:SetPoint("BOTTOMLEFT", 8, 7); lbVal:SetPoint("BOTTOMRIGHT", -8, 7)
    lbVal:SetHeight(12)
    lbVal:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    lbVal:SetStatusBarColor(0.25, 0.6, 1)
    lbVal:SetMinMaxValues(0, 1)
    local lbg = lbVal:CreateTexture(nil, "BACKGROUND"); lbg:SetAllPoints(); lbg:SetColorTexture(0, 0, 0, 0.6)
    lbVal.text = lbVal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbVal.text:SetPoint("CENTER")
    lbVal:Hide()
    cardLayout.loadBar = lbVal
    cardLayout.more = cardLayout.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    cardLayout.more:SetJustifyH("LEFT")
    cardLayout:SetScript("OnShow", function() cardLayout.modelFor = nil end)
    cardLayout:Hide()
end

function anchorCard()
    cardLayout:ClearAllPoints()
    local right = ns.CoerceSafeNumber(ns.UnwrapSafeValue(containerFrame.GetRight, containerFrame)) or 0
    local screen = (UIParent and ns.CoerceSafeNumber(ns.UnwrapSafeValue(UIParent.GetRight, UIParent))) or (GetScreenWidth and ns.CoerceSafeNumber(ns.UnwrapSafeValue(GetScreenWidth))) or 1e6
    if right + CARD_W + 4 > screen then
        cardLayout:SetPoint("TOPRIGHT", containerFrame, "TOPLEFT", -2, 0)
    else
        cardLayout:SetPoint("TOPLEFT", containerFrame, "TOPRIGHT", 2, 0)
    end
    cardLayout:SetHeight(DungeonRouteWindow.getSafeFrameHeight(containerFrame, 480))
end

function DungeonRouteWindow.assignCardModel(step)
    local matchRef = cardLayout.model
    local entityID = step.model or (step.npc and step.npc[1])
    if cardLayout.modelFor == entityID then return end   
    cardLayout.modelFor = entityID
    matchRef.rot, matchRef.zoom = 0.5, 1
    matchRef:Show()   
    DungeonRouteWindow.resolveModelCall(matchRef, "ClearModel")
    local isCallOk = false
    if step.model then isCallOk = DungeonRouteWindow.resolveModelCall(matchRef, "SetDisplayInfo", step.model) end
    if not isCallOk and step.npc then isCallOk = DungeonRouteWindow.resolveModelCall(matchRef, "SetCreature", step.npc[1]) end
    if isCallOk then
        DungeonRouteWindow.resolveModelCall(matchRef, "SetPortraitZoom", 0)
        DungeonRouteWindow.resolveModelCall(matchRef, "SetCamDistanceScale", matchRef.zoom)
        DungeonRouteWindow.resolveModelCall(matchRef, "SetRotation", matchRef.rot)
    end
    matchRef:SetShown(isCallOk)
    cardLayout.noModel:SetShown(not isCallOk)
end

function DungeonRouteWindow.visibleStepLoot(step)
    local loot = step and step.loot
    if not loot or not step.lootFactions then return loot end
    local faction = ns.CoerceSafeString(ns.UnwrapSafeValue(UnitFactionGroup, "player"))
    if not faction then return loot end
    local visible = {}
    for _, item in ipairs(loot) do
        local requiredFaction = step.lootFactions[item]
        if not requiredFaction or requiredFaction == faction then visible[#visible + 1] = item end
    end
    return visible
end

function plotCard(d)
    local index = unitState.selected
    local step = index and d.steps[index]
    local radioOptionGroup = unitState.cardTrash and d.trashGroups and d.trashGroups[unitState.cardTrash]
    if unitState.cardTrash and not radioOptionGroup then unitState.cardTrash = nil end
    if not radioOptionGroup and (not step or not (step.model or step.npc or (step.loot and #step.loot > 0))) then
        cardLayout:Hide(); cardLayout.modelFor = nil
        return
    end
    cardLayout:Show()
    anchorCard()
    local ids, top
    if radioOptionGroup then
        cardLayout.title:SetText(translationHelper(radioOptionGroup.name))
        cardLayout.kind:SetText(radioOptionGroup.trash and L.TRASH_ALL or (radioOptionGroup.source and L.LOOT or L.TRASH_NAMED))
        cardLayout.mbg:Hide(); cardLayout.model:Hide(); cardLayout.noModel:Hide(); cardLayout.modelFor = nil
        cardLayout.lootLabel:ClearAllPoints(); cardLayout.lootLabel:SetPoint("TOPLEFT", 10, -44)
        cardLayout.lootLabel:SetText(L.LOOT .. (" (%d)"):format(#radioOptionGroup.loot))
        ids, top = radioOptionGroup.loot, 44
    else
        cardLayout.title:SetText(ns.ResolveRouteStepDisplayTitle(d, index))
        local kind = L["KIND_" .. step.kind] or step.kind
        if step.optional then kind = kind .. " · " .. L.OPTIONAL end
        cardLayout.kind:SetText(kind)
        cardLayout.mbg:Show()
        DungeonRouteWindow.assignCardModel(step)
        cardLayout.lootLabel:ClearAllPoints(); cardLayout.lootLabel:SetPoint("TOPLEFT", cardLayout.mbg, "BOTTOMLEFT", 2, -8)
        ids, top = DungeonRouteWindow.visibleStepLoot(step) or {}, 44 + MODEL_H
        cardLayout.lootLabel:SetText(L.LOOT .. (#ids > 0 and (" (%d)"):format(#ids) or ""))
    end
    local from = radioOptionGroup and radioOptionGroup.from
    local world = not radioOptionGroup and step and step.lootWorld
    local rowTop = 0
    local settled, grandTotal, missing = ns.ItemProgress(ids)
    local loading = settled < grandTotal
    if loading then
        cardLayout.loadBar:SetMinMaxValues(0, grandTotal)
        cardLayout.loadBar:SetValue(settled)
        cardLayout.loadBar.text:SetText(L.ITEMS_LOADING:format(settled, grandTotal))
        cardLayout.loadBar:Show()
        
        if not cardLayout.ticking and C_Timer and C_Timer.After then
            cardLayout.ticking = true
            C_Timer.After(1, function() cardLayout.ticking = false; if cardLayout:IsShown() then ns.RefreshMap() end end)
        end
    else
        cardLayout.loadBar:Hide()
    end
    cardLayout.scroll:ClearAllPoints()
    cardLayout.scroll:SetPoint("TOPLEFT", cardLayout.lootLabel, "BOTTOMLEFT", -2, -4)
    cardLayout.scroll:SetPoint("BOTTOMRIGHT", cardLayout, "BOTTOMRIGHT", -28, loading and 24 or 8)
    
    local listKey = radioOptionGroup and ("g" .. tostring(radioOptionGroup)) or ("s" .. tostring(step))
    if cardLayout.listKey ~= listKey then
        cardLayout.listKey = listKey
        if cardLayout.scroll.SetVerticalScroll then cardLayout.scroll:SetVerticalScroll(0) end
    end
    local shown = 0
    for entryKey, entityID in ipairs(ids) do
        local rowEntry = DungeonRouteWindow.resolveCardRow(entryKey)
        rowEntry.id = entityID
        rowEntry.from = world and world[entityID] and "worldBonus" or (from and from[entityID])
        local rowH = (from or rowEntry.from) and 30 or 21
        local stateEntry = DungeonRouteWindow.resolveSourceText(rowEntry.from)
        rowEntry:SetHeight(rowH)
        rowEntry.name:ClearAllPoints()
        rowEntry.name:SetPoint(stateEntry and "TOPLEFT" or "LEFT", rowEntry.icon, stateEntry and "TOPRIGHT" or "RIGHT", 5, stateEntry and 2 or 0)
        rowEntry.name:SetPoint("RIGHT", -2, 0)
        rowEntry.src:SetText(stateEntry or "")
        rowEntry.src:SetShown(stateEntry ~= nil)
        local displayName, _, priorityQueue, iconTex = ns.ItemInfo(entityID)
        rowEntry.icon:SetTexture(iconTex or "Interface\\Icons\\INV_Misc_QuestionMark")
        DungeonRouteWindow.resolveQualityBorder(rowEntry.border, priorityQueue)
        local missingItem = not displayName and ns.ItemState(entityID) == "missing"
        rowEntry.name:SetText(displayName and (ns.QualityHex(priorityQueue) .. displayName .. "|r")
            or ("|cff888888" .. (missingItem and L.ITEM_MISSING or L.LOADING) .. "|r"))
        rowEntry:ClearAllPoints()
        rowEntry:SetPoint("TOPLEFT", cardLayout.content, "TOPLEFT", 0, -rowTop)
        rowTop = rowTop + rowH
        rowEntry:Show()
        shown = entryKey
    end
    for subIndex = shown + 1, #cardRows do cardRows[subIndex]:Hide() end
    cardLayout.more:ClearAllPoints()
    cardLayout.more:SetPoint("TOPLEFT", cardLayout.content, "TOPLEFT", 2, -2 - rowTop)
    local empty = not radioOptionGroup and step and step.lootPending and L.PENDING_LOOT or L.NO_LOOT
    cardLayout.more:SetText(#ids == 0 and empty or (missing > 0 and L.ITEMS_MISSING:format(missing) or ""))
    cardLayout.content:SetHeight(rowTop + ((#ids == 0 or missing > 0) and 18 or 4))
end

-----------------------------------------------------------------------------
-- Update Widget Anchor Position
-----------------------------------------------------------------------------
function DungeonRouteWindow.updateWidgetAnchorPosition(f, sc, p, dx, dy)
    f:ClearAllPoints()
    f:SetPoint("CENTER", canvasFrame, "TOPLEFT", (p[1] - view[1]) * sc + (dx or 0), -(p[2] - view[2]) * sc + (dy or 0))
end
function DungeonRouteWindow.inView(p)
    return p and p[1]>=view[1] and p[1]<=view[1]+view[3] and p[2]>=view[2] and p[2]<=view[2]+view[4]
end
function DungeonRouteWindow.resolveMarkerSpot(p, sc, occupied)
    local axVal, ayVal = (p[1]-view[1])*sc, (p[2]-view[2])*sc
    local widgetHelper, headerFrameRef = DungeonRouteWindow.getSafeFrameWidth(canvasFrame, ns.db.mapSize), DungeonRouteWindow.getSafeFrameHeight(canvasFrame, ns.db.mapSize)
    local function free(coordX,coordY)
        for _,priorityQueue in ipairs(occupied)do if (priorityQueue[1]-coordX)^2+(priorityQueue[2]-coordY)^2 < 12^2 then return false end end
        return true
    end
    for _,radius in ipairs({0,13,22,32,44,60,80,104,132})do
        for angle=0,15 do
            local a=angle*math.pi/8
            local coordX=math.max(8,math.min(widgetHelper-8,axVal+radius*math.cos(a)))
            local coordY=math.max(8,math.min(headerFrameRef-8,ayVal+radius*math.sin(a)))
            if free(coordX,coordY)then occupied[#occupied+1]={coordX,coordY};return coordX-axVal, ayVal-coordY end
        end
    end
    occupied[#occupied+1]={axVal,ayVal};return 0,0
end

function DungeonRouteWindow.plotMarkers(d, page, nextIndex, sc)
    local entryKey, kaVal = 0, 0
    local greenVal = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    -- icon kinds switched off in the legend; the selected step stays shown
    local hidden = DungeonRouteWindow.hiddenMarks()
    local doorPos = DungeonRouteWindow.entranceOn(greenVal, page.key)
    local showDoor = not hidden.entrance and doorPos and DungeonRouteWindow.inView(doorPos)
    local occupied={}
    for _,lnVal in ipairs(greenVal.links or{})do
        if not hidden.link and lnVal.page==page.key and DungeonRouteWindow.inView(lnVal.pos)then occupied[#occupied+1]={(lnVal.pos[1]-view[1])*sc,(lnVal.pos[2]-view[2])*sc}end
    end
    if showDoor then
        occupied[#occupied+1]={(doorPos[1]-view[1])*sc,(doorPos[2]-view[2])*sc}
    end
    local reservedCount=#occupied
    for index, step in ipairs(d.steps) do
        local spage, spos, salt = DungeonRouteWindow.stepOn(d, index, page.key)
        if spos and spage == page.key and DungeonRouteWindow.inView(spos) and ns.IsRouteStepVisibleOnFloor(step)
            and (unitState.selected == index or not hidden[DungeonRouteWindow.resolveCategory(step)]) then
            local done = ns.IsRouteStepCompleted(d, index)
            local categoryKey = DungeonRouteWindow.resolveCategory(step)
            local themeColor = done and CAT.done or CAT[categoryKey]
            
            for _, apVal in ipairs((unitState.selected==index or unitState.targetStep==index) and (salt or {}) or {}) do
                if DungeonRouteWindow.inView(apVal) then
                kaVal = kaVal + 1
                local a = DungeonRouteWindow.resolveAlt(kaVal)
                a.index = index
                DungeonRouteWindow.updateWidgetAnchorPosition(a, sc, apVal)
                a.ring:SetVertexColor(themeColor[1], themeColor[2], themeColor[3], 1)
                local abn, aic = ns.ResolveBossEncounterOrderIndex(d, index), ns.ResolveStepCategoryIcon(step)
                a.text:SetText(abn and tostring(abn) or "")
                if not abn and aic then a.icon:SetTexture(aic); a.icon:Show() else a.icon:Hide() end
                a:Show()
                end
            end
            entryKey = entryKey + 1
            local matchRef = DungeonRouteWindow.resolveMarker(entryKey)
            matchRef.index = index
            local selected = unitState.selected == index
            matchRef:SetFrameLevel(overlay:GetFrameLevel() + (selected and 6 or 4))
            local dx,dy=0,0
            if not page.flow then dx,dy=DungeonRouteWindow.resolveMarkerSpot(spos,sc,occupied) end
            DungeonRouteWindow.updateWidgetAnchorPosition(matchRef, sc, spos,dx,dy)
            local displaced=dx*dx+dy*dy>1
            matchRef.leader:SetShown(displaced)
            if displaced then
                local axVal,ayVal=(spos[1]-view[1])*sc,-(spos[2]-view[2])*sc
                matchRef.leader:SetStartPoint("TOPLEFT",canvasFrame,axVal,ayVal)
                matchRef.leader:SetEndPoint("TOPLEFT",canvasFrame,axVal+dx,ayVal+dy)
            end
            if page.flow then
                
                matchRef.label:SetWidth(math.max(40, page.colW * sc - 8))
                if matchRef.label.SetWordWrap then matchRef.label:SetWordWrap(true) end
                matchRef.label:SetText(translationHelper(step.name)); matchRef.label:Show()
            else
                matchRef.label:Hide()
            end
            
            local bnVal, icVal = ns.ResolveBossEncounterOrderIndex(d, index), ns.ResolveStepCategoryIcon(step)
            local presentBadge = step.quest and not done and step.kind ~= "object" and step.kind ~= "task"
            local markAtlas = DungeonRouteWindow.markAtlasFor(step)
            local useAtlas = DungeonRouteWindow.setMarkAtlas(matchRef.mark, markAtlas)
            if useAtlas then
                local markSize = SKULL_COLOR[markAtlas] and MAP_SKULL_SIZE or MAP_MARK_SIZE
                matchRef.mark:SetSize(markSize, markSize); matchRef.back:SetSize(markSize, markSize)
                matchRef.ring:SetSize(markSize + 3.5, markSize + 3.5)
                -- game map icon; the number sits at its corner, a quest on it shows the game's quest mark
                matchRef.mark:SetDesaturated(done and true or false)
                if done then matchRef.mark:SetVertexColor(0.6, 0.6, 0.6, 1) end
                matchRef.mark:SetAlpha((done or step.optional) and 0.6 or 1)
                matchRef.mark:Show(); matchRef.back:Show()
                matchRef.circle:Hide(); matchRef.text:SetText(""); matchRef.icon:Hide()
                matchRef.ring:SetShown(selected)
                matchRef.ring:SetVertexColor(1, 0.82, 0.25, 0.95)
                matchRef.num:SetText(bnVal and tostring(bnVal) or ""); matchRef.num:Show()
                matchRef.badge:Hide(); matchRef.badgeText:Hide()
                matchRef.questMark:SetShown(presentBadge and DungeonRouteWindow.setMarkAtlas(matchRef.questMark, QUEST_BADGE_ATLAS))
            else
                matchRef.mark:Hide(); matchRef.back:Hide(); matchRef.num:Hide(); matchRef.questMark:Hide()
                matchRef.circle:Show(); matchRef.ring:Show()
                matchRef.circle:SetVertexColor(themeColor[1], themeColor[2], themeColor[3], step.optional and 0.45 or 0.6)
                local ringSize = selected and 11.5 or 8.5
                matchRef.ring:SetSize(ringSize, ringSize)
                if selected then matchRef.ring:SetVertexColor(1, 0.82, 0.25, 0.95) else matchRef.ring:SetVertexColor(0, 0, 0, 0.5) end
                matchRef.text:SetText(bnVal and tostring(bnVal) or "")
                if not bnVal and icVal then matchRef.icon:SetTexture(icVal); matchRef.icon:Show() else matchRef.icon:Hide() end
                matchRef.badge:SetShown(presentBadge); matchRef.badgeText:SetShown(presentBadge)
            end
            local members = ns.BossMembers(d, index)
            if members and not done then
                matchRef.num:SetText("|cffffd460" .. members .. "|r")
                matchRef.num:Show()
            end
            matchRef.check:SetShown(done)
            local hasNext2 = (index == nextIndex) or (unitState.targetStep == index and unitState.current == d)
            matchRef.glow:SetShown(hasNext2)
            if matchRef.pulse then if hasNext2 then matchRef.pulse:Play() else matchRef.pulse:Stop() end end
            matchRef:Show()
        end
    end
    for subIndex = entryKey + 1, #markers do markers[subIndex]:Hide(); markers[subIndex].leader:Hide() end
    for subIndex = kaVal + 1, #alts do alts[subIndex]:Hide() end
    
    if showDoor then
        DungeonRouteWindow.updateWidgetAnchorPosition(entranceMark, sc, doorPos)
        entranceMark.text:ClearAllPoints()
        if (doorPos[2] - view[2]) / view[4] > 0.92 then
            entranceMark.text:SetPoint("BOTTOM", entranceMark, "TOP", 0, 1)
        else
            entranceMark.text:SetPoint("TOP", entranceMark, "BOTTOM", 0, -1)
        end
        entranceMark:Show()
    else
        entranceMark:Hide()
    end
    DungeonRouteWindow.plotPortals(not hidden.entrance and greenVal or nil, page, sc)
    local klVal = 0
    local linkOccupied={}
    for subIndex=reservedCount+1,#occupied do linkOccupied[#linkOccupied+1]=occupied[subIndex]end
    if showDoor then linkOccupied[#linkOccupied+1]={(doorPos[1]-view[1])*sc,(doorPos[2]-view[2])*sc}end

    local labelRects, named = {}, {}
    local widgetHelper, headerFrameRef = DungeonRouteWindow.getSafeFrameWidth(canvasFrame, ns.db.mapSize), DungeonRouteWindow.getSafeFrameHeight(canvasFrame, ns.db.mapSize)
    local function resolveLabelFits(x0, y0, x1, y1)
        if x0 < 0 or y1 > headerFrameRef or (widgetHelper > 0 and x1 > widgetHelper) then return false end
        for _, rowEntry in ipairs(labelRects) do
            if x0 < rowEntry[3] and x1 > rowEntry[1] and y0 < rowEntry[4] and y1 > rowEntry[2] then return false end
        end
        for _, priorityQueue in ipairs(occupied) do
            if priorityQueue[1] > x0 - 9 and priorityQueue[1] < x1 + 9 and priorityQueue[2] > y0 - 9 and priorityQueue[2] < y1 + 9 then return false end
        end
        return true
    end
    for _, lnVal in ipairs(hidden.link and {} or greenVal.links or {}) do
        if lnVal.page == page.key and DungeonRouteWindow.inView(lnVal.pos) then
            klVal = klVal + 1
            local leftPos = DungeonRouteWindow.resolveLink(klVal)
            leftPos.label = translationHelper(lnVal.text)
            leftPos.toPage, leftPos.toPos = lnVal.toPage, lnVal.toPos
            leftPos.approx = lnVal.approx
            local dest = DungeonRouteWindow.resolvePageByKey(greenVal, lnVal.toPage)
            local nameText = (dest and dest.name and translationHelper(dest.name)) or (lnVal.to and translationHelper(lnVal.to)) or ""
            leftPos.name:SetText(nameText ~= "" and ("→ " .. nameText) or "")
            leftPos.number:SetText(leftPos.doorIcon and "" or (lnVal.caption and translationHelper(lnVal.caption):match("^(%d+)") or "↗"))
            local dx,dy=DungeonRouteWindow.resolveMarkerSpot(lnVal.pos,sc,linkOccupied)
            DungeonRouteWindow.updateWidgetAnchorPosition(leftPos, sc, lnVal.pos,dx,dy)
            local cxVal, cyVal = (lnVal.pos[1]-view[1])*sc + dx, (lnVal.pos[2]-view[2])*sc - dy
            local show = nameText ~= ""
            if show then
                for _, p in ipairs(named[nameText] or {}) do
                    if (p[1]-cxVal)^2 + (p[2]-cyVal)^2 < 90^2 then show = false; break end
                end
            end
            if show then
                
                local w = DungeonRouteWindow.getSafeStringWidth(leftPos.name, 40) / 2 + 3
                local shift = 0
                if widgetHelper > 0 then shift = math.max(0 - (cxVal - w), math.min(0, widgetHelper - (cxVal + w))) end
                local x0, x1 = cxVal - w + shift, cxVal + w + shift
                local placed
                if resolveLabelFits(x0, cyVal + 10, x1, cyVal + 24) then placed = "below"
                elseif resolveLabelFits(x0, cyVal - 24, x1, cyVal - 10) then placed = "above" end
                show = placed ~= nil
                if show then
                    labelRects[#labelRects + 1] = placed == "below" and { x0, cyVal + 10, x1, cyVal + 24 } or { x0, cyVal - 24, x1, cyVal - 10 }
                    named[nameText] = named[nameText] or {}
                    table.insert(named[nameText], { cxVal, cyVal })
                    leftPos.name:ClearAllPoints()
                    if placed == "below" then leftPos.name:SetPoint("TOP", leftPos, "BOTTOM", shift, -1)
                    else leftPos.name:SetPoint("BOTTOM", leftPos, "TOP", shift, 1) end
                end
            end
            leftPos.name:SetShown(show); leftPos.nameBg:SetShown(show)
            leftPos.leader:SetShown(dx*dx+dy*dy>1)
            if dx*dx+dy*dy>1 then
                local axVal,ayVal=(lnVal.pos[1]-view[1])*sc,-(lnVal.pos[2]-view[2])*sc
                leftPos.leader:SetStartPoint("TOPLEFT",canvasFrame,axVal,ayVal);leftPos.leader:SetEndPoint("TOPLEFT",canvasFrame,axVal+dx,ayVal+dy)
            end
            leftPos:Show()
        end
    end
    for subIndex = klVal + 1, #links do links[subIndex]:Hide();links[subIndex].leader:Hide() end
    DungeonRouteWindow.plotQuestSpots(d, page, sc)
end

function DungeonRouteWindow.resolveQuestSpotPin(i)
    local pin = questSpotPins[i]
    if pin then return pin end
    pin = CreateFrame("Button", nil, overlay)
    pin:SetSize(MAP_MARK_SIZE + 6, MAP_MARK_SIZE + 6)
    pin:SetFrameLevel(overlay:GetFrameLevel() + 8)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pin.ring = DungeonRouteWindow.applyCircularMask(pin, "BACKGROUND", MAP_MARK_SIZE + 6)
    pin.ring:SetVertexColor(1, 0.85, 0.15, 0.95)
    pin.back = DungeonRouteWindow.applyCircularMask(pin, "BORDER", MAP_MARK_SIZE + 2)
    pin.back:SetVertexColor(0.08, 0.06, 0.02, 0.92)
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetSize(MAP_MARK_SIZE + 1, MAP_MARK_SIZE + 1)
    pin.icon:SetPoint("CENTER")
    pin:SetScript("OnEnter", function(self)
        DungeonRouteWindow.questSpotTooltip(self, self.d, self.qid, self.spot)
    end)
    pin:SetScript("OnLeave", GameTooltip_Hide)
    pin:SetScript("OnClick", DungeonRouteWindow.clickQuestSpot)
    questSpotPins[i] = pin
    return pin
end

function DungeonRouteWindow.plotQuestSpots(d, page, sc)
    local shown = 0
    local qid = unitState.selectedQuest
    local spots = qid and DungeonRouteWindow.questSpotsFor(d, qid)
    if spots and page and not page.flow then
        local allOffsets = (page.key == DungeonRouteWindow.allKey(d)) and d.bliz and d.bliz.all and d.bliz.all.offsets or nil
        for _, spot in ipairs(spots) do
            local pos
            if spot.pos then
                if spot.page == page.key then
                    pos = spot.pos
                elseif allOffsets and spot.page and allOffsets[spot.page] then
                    local t = allOffsets[spot.page]
                    pos = { spot.pos[1] * t[3] + t[1], spot.pos[2] * t[3] + t[2] }
                end
            end
            if pos and DungeonRouteWindow.inView(pos) and DungeonRouteWindow.showQuestSpot(spot, qid) then
                shown = shown + 1
                local pin = DungeonRouteWindow.resolveQuestSpotPin(shown)
                pin.d, pin.qid, pin.spot = d, qid, spot
                local focused = DungeonRouteWindow.focusedQuestSpot(d, qid)
                pin.ring:SetAlpha((not focused or focused == spot) and 1 or 0.5)
                DungeonRouteWindow.updateWidgetAnchorPosition(pin, sc, pos)
                local atlas = spot.kind == "npc" and MARK_ATLAS.npc or QUEST_BADGE_ATLAS
                if not DungeonRouteWindow.setMarkAtlas(pin.icon, atlas) then
                    pin.icon:SetColorTexture(1, 0.85, 0.15, 1)
                end
                pin:Show()
            end
        end
    end
    for i = shown + 1, #questSpotPins do questSpotPins[i]:Hide() end
end

function DungeonRouteWindow.plotMasks(page, sc)
    local entryKey = 0
    for _, p in ipairs(page.mask or {}) do
        entryKey = entryKey + 1
        local matchRef = masks[entryKey]
        if not matchRef then
            matchRef = { outer = map2DLayer:CreateTexture(nil, "BACKGROUND", nil, 2), inner = map2DLayer:CreateTexture(nil, "BACKGROUND", nil, 3) }
            for _, resolvedValue in ipairs({ matchRef.outer, matchRef.inner }) do
                resolvedValue:SetColorTexture(1, 1, 1, 1)
                if canvasFrame.CreateMaskTexture then
                    local mkVal = canvasFrame:CreateMaskTexture()
                    mkVal:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                    mkVal:SetAllPoints(resolvedValue)
                    resolvedValue:AddMaskTexture(mkVal)
                end
            end
            matchRef.outer:SetVertexColor(0.08, 0.07, 0.06, 0.45)
            matchRef.inner:SetVertexColor(0.08, 0.07, 0.06, 0.85)
            masks[entryKey] = matchRef
        end
        matchRef.outer:SetSize(24 * sc, 24 * sc); matchRef.inner:SetSize(17 * sc, 17 * sc)
        for _, resolvedValue in ipairs({ matchRef.outer, matchRef.inner }) do
            resolvedValue:ClearAllPoints()
            resolvedValue:SetPoint("CENTER", canvasFrame, "TOPLEFT", p[1] * sc, -p[2] * sc)
            resolvedValue:Show()
        end
    end
    for subIndex = entryKey + 1, #masks do masks[subIndex].outer:Hide(); masks[subIndex].inner:Hide() end
end

function DungeonRouteWindow.resolveTileSet(page, probe)
    probe = probe or tiles[1]
    if page.set ~= nil then return page.set or nil end
    page.set = false
    if page.img then page.set = page.img; return page.set end      
    if page.grid then
        if #page.grid.tiles == 0 then return nil end
        for _, tile in ipairs(page.grid.tiles) do
            local isCallOk, loaded = pcall(probe.SetTexture, probe, tile[1])
            if not isCallOk or loaded == false then return nil end
        end
        page.set = page.grid
        return page.set
    end
    for _, set in ipairs(page.tiles) do
        local isCallOk, loaded = pcall(probe.SetTexture, probe, set[1])
        if isCallOk and loaded ~= false then page.set = set; break end
    end
    return page.set or nil
end

function DungeonRouteWindow.drawTileLayer(page, set, view, sc, canvasFrame, map2DLayer, tiles)
    local nodeEntry = 0
    local function put(file, tx, ty, size, layer, th, border, fileSize)
        local twVal = size
        th = th or size
        local x0, x1 = math.max(tx, view[1]), math.min(tx + twVal, view[1] + view[3])
        local y0, y1 = math.max(ty, view[2]), math.min(ty + th, view[2] + view[4])
        if x1 <= x0 or y1 <= y0 then return end
        nodeEntry = nodeEntry + 1
        local resolvedValue = tiles[nodeEntry]
        if not resolvedValue then resolvedValue = map2DLayer:CreateTexture(nil, "BACKGROUND"); tiles[nodeEntry] = resolvedValue end
        resolvedValue:SetTexture(file)
        resolvedValue:SetDrawLayer("BACKGROUND", layer or 0)
        if border and fileSize then
            resolvedValue:SetTexCoord((border+x0-tx)/fileSize,(border+x1-tx)/fileSize,(border+y0-ty)/fileSize,(border+y1-ty)/fileSize)
        else
            resolvedValue:SetTexCoord((x0 - tx) / twVal, (x1 - tx) / twVal, (y0 - ty) / th, (y1 - ty) / th)
        end
        resolvedValue:ClearAllPoints()
        resolvedValue:SetPoint("TOPLEFT", canvasFrame, "TOPLEFT", (x0 - view[1]) * sc, -(y0 - view[2]) * sc)
        resolvedValue:SetSize((x1 - x0) * sc, (y1 - y0) * sc)
        resolvedValue:Show()
    end
    if set and page.img then
        put(MAP_PATH .. page.img[1], page.img[2], page.img[3], page.img[4])
    elseif set and page.grid then
        local size = page.grid.size or 512
        for _, greenVal in ipairs(page.grid.tiles) do
            if page.grid.px then

                put(greenVal[1], greenVal[2], greenVal[3], greenVal[4], math.min(1, (greenVal[6] or 0) - 7), greenVal[5], greenVal[7], greenVal[8])
            else
                put(greenVal[1], greenVal[2] * size, greenVal[3] * size, size)
            end
        end
    elseif set then
        for entryKey = 1, 12 do put(set[entryKey], ((entryKey - 1) % 4) * 256, math.floor((entryKey - 1) / 4) * 256, 256) end
    end
    for entryKey = nodeEntry + 1, #tiles do tiles[entryKey]:Hide() end
    return set ~= nil
end

function DungeonRouteWindow.plotTiles(page, sc)
    local set = page and (page.tiles or page.grid or page.img) and DungeonRouteWindow.resolveTileSet(page)
    return DungeonRouteWindow.drawTileLayer(page, set, view, sc, canvasFrame, map2DLayer, tiles)
end

-- Drawn map pages carry an empty title banner: put the dungeon name on it in the client language.
local bannerText
-- the game's own title-style fonts per client language (map titles, book pages)
local BANNER_FONTS = {
    koKR = "Fonts\\K_Pagetext.TTF", zhCN = "Fonts\\ARKai_T.ttf", zhTW = "Fonts\\bKAI00M.ttf", ruRU = "Fonts\\MORPHEUS_CYR.TTF",
}
local function setBannerFont(fs, size)
    local face = BANNER_FONTS[GetLocale()] or "Fonts\\MORPHEUS.TTF"
    if not fs:SetFont(face, size, "") then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end
function DungeonRouteWindow.plotBannerTitle(d, page, sc)
    local spot = d and page and not page.unavailable and page.title
    if not spot then
        if bannerText then bannerText:Hide() end
        return
    end
    if not bannerText then
        bannerText = overlay:CreateFontString(nil, "OVERLAY")
        setBannerFont(bannerText, 14)
        bannerText:SetTextColor(0.35, 0.22, 0.08)
        bannerText:SetShadowColor(1, 0.9, 0.6, 0.5)
        bannerText:SetShadowOffset(1, -1)
    end
    local x, y = spot[1], spot[2]
    if x < view[1] or x > view[1] + view[3] or y < view[2] or y > view[2] + view[4] then
        bannerText:Hide()
        return
    end
    setBannerFont(bannerText, math.max(8, math.floor((spot[3] or 26) * sc + 0.5)))
    bannerText:SetText(translationHelper(d.name))
    bannerText:ClearAllPoints()
    bannerText:SetPoint("CENTER", canvasFrame, "TOPLEFT", (x - view[1]) * sc, -(y - view[2]) * sc)
    bannerText:Show()
end

local flowLines = {}
function DungeonRouteWindow.plotFlowLines(d, page, sc)
    local entryKey = 0
    if page and page.flow and not d.raidSize then
        local greenVal = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
        local prev
        for _, index in ipairs(greenVal.order or {}) do
            local stateFlag = greenVal.steps[d.steps[index].id]
            if stateFlag and ns.IsRouteStepVisibleOnFloor(d.steps[index]) then
                if prev then
                    entryKey = entryKey + 1
                    local lnVal = flowLines[entryKey]
                    if not lnVal then lnVal = overlay:CreateLine(nil, "BACKGROUND"); flowLines[entryKey] = lnVal end
                    lnVal:SetThickness(2)
                    lnVal:SetColorTexture(0.7, 0.7, 0.7, 0.45)
                    lnVal:SetStartPoint("TOPLEFT", canvasFrame, prev[1] * sc, -prev[2] * sc)
                    lnVal:SetEndPoint("TOPLEFT", canvasFrame, stateFlag.pos[1] * sc, -stateFlag.pos[2] * sc)
                    lnVal:Show()
                end
                prev = stateFlag.pos
            end
        end
    end
    for subIndex = entryKey + 1, #flowLines do flowLines[subIndex]:Hide() end
end

-----------------------------------------------------------------------------
-- Path: the way from boss to boss as a line on the map (Data/RoutePaths.lua, ns.RoutePaths[key]).
-- Legs in route order, each { to = step id, page = page key, pts = { u1, v1, u2, v2, ... } } in page px; a leg
-- that changes floor is one entry per page. Legs to finished steps are dim, the leg to the next step is bright with
-- direction marks, later legs are softer. Drawn under the step marks; the header button "Path" hides it.
-----------------------------------------------------------------------------
do
local W = DungeonRouteWindow
-- Room names only identify small, unambiguous areas with a mapped landmark.
local rooms = {
    dm = { s4 = { "Goblin Foundry", "고블린 주물 공장" } },
    sfk = { s12 = { "Arugal's Chamber", "아루갈의 방" } },
    st = { s9 = { "Chamber of the Dreamer", "꿈꾸는 자의 방" } },
    brd = {
        s12 = { "The Black Vault", "검은 금고" },
        s20 = { "The Grim Guzzler", "험상궂은 주정뱅이 선술집" },
        s26 = { "The Lyceum", "훈련강당" },
        s27 = { "The Iron Hall", "철의 전당" },
        s28 = { "The Imperial Seat", "옥좌" },
    },
    ["barrow-deeps"] = { s3 = { "Silken Hollow", "비단결 공동" } },
    ["hyjal-summit"] = {
        s6 = { "The Sunken Monolith", "가라앉은 비석" },
        s7 = { "Burial Chamber", "매장실" },
        s13 = { "Dreambound Pinnacle", "Pinnacle of the Dream", "꿈결속 최정상" },
    },
}
local function roomIndex(d, area)
    local found
    local known = rooms[d.key]
    for i, step in ipairs(d.steps) do
        local point = d.bliz and d.bliz.steps and d.bliz.steps[step.id]
        local names = known and known[step.id]
        if point and point.source == "wmo-area" then names = step.name end
        local hit
        if names then
            for _, name in pairs(names) do
                if ns.Normalize(name) == area then hit = true; break end
            end
        end
        if not hit and ns.BossAreas and ns.BossAreas.stepArea then
            hit = ns.Normalize(ns.BossAreas.stepArea(d, step)) == area
        end
        if hit then
            if found or not point or not point.pos or point.alt then return end
            found = i
        end
    end
    return found
end

-- Cache only the current area, including misses. 3D rotation and 2D
-- zooming should not keep scanning the boss area history.
local cache = {}
function W.playerEstimate(d)
    local loc = ns and ns.PlayerLocation
    if not loc or not loc.enabled(d) or ns.state.edit or ns.db.showPath == false then return end
    local geo = W.resolveDungeonFloorGeometry(d)
    if geo ~= d.bliz then return end
    local area = ns.state.area
    if not area and not loc.near and not loc.plate then return end
    local version, now = ns.BossAreas and ns.BossAreas.version, GetTime()
    local learned = W.learnedSet(d, geo)
    local observed = learned and learned[area]
    if d ~= cache.d or area ~= cache.area or version ~= cache.version or observed ~= cache.observed
        or now < cache.time or now - cache.time > 60 then
        cache.d, cache.area, cache.version, cache.observed, cache.time = d, area, version, observed, now
        cache.index, cache.floor = nil, nil
        if area then
            cache.floor = W.confirmedFloor(d)
            local ambiguous = observed == false
            if not cache.floor then
                for _, p in ipairs(geo.pages) do
                    if W.resolvePageHasArea(p, area) then ambiguous = true; break end
                end
            end
            if not ambiguous then cache.index = roomIndex(d, area) end
        end
    end
    local index = loc.near or cache.index or loc.plate
    if not index then return end
    local key, pos, alt = W.stepGeo(d, index)
    if pos and not alt and (not cache.floor or cache.floor.key == key) then
        return index, loc.near == index
    end
end

-- Anchor the estimate to a real waypoint before projecting it. Two routes
-- can appear to cross in the 3D camera even when they are on different floors.
local match = {}
local function matchWaypoint(legs, page, scene, id, pos, limit)
    local stride = scene and 3 or 2
    local best, at, nearest
    local maxDist = limit * limit
    for _, leg in ipairs(legs) do
        if scene or leg.page == page.key then
            local points = scene and leg.p or leg.pts
            if points and #points >= stride * 2 then
                -- Most landmarks end a leg. Some are only the start of
                -- the following leg or a waypoint in a shared room.
                local last = #points - stride + 1
                local function distance(j)
                    local dx, dy = points[j] - pos[1], points[j + 1] - pos[2]
                    local dz = scene and points[j + 2] - pos[3] or 0
                    return dx * dx + dy * dy + dz * dz
                end
                if leg.to == id and distance(last) <= maxDist then
                    return leg, last
                end
                for j = 1, last, stride do
                    local dist = distance(j)
                    if dist <= maxDist and (not nearest or dist < nearest) then
                        best, at, nearest = leg, j, dist
                    end
                end
            end
        end
    end
    return best, at
end

function W.routeEstimate(d, legs, page, scene)
    local index, close = W.playerEstimate(d)
    if not index then return end
    local id = d.steps[index].id
    local pos, span
    if scene then
        pos, span = scene.marks[id], 2 * scene.half
    else
        local key, point = W.stepOn(d, index, page.key)
        if key ~= page.key then return end
        pos, span = point, W.viewOf(page)[4]
    end
    if not pos then return end
    -- One cached match, independent of pan, zoom, camera rotation or selection.
    if legs ~= match.legs or page ~= match.page or scene ~= match.scene or id ~= match.id
        or pos[1] ~= match.x or pos[2] ~= match.y or pos[3] ~= match.z then
        match.legs, match.page, match.scene, match.id = legs, page, scene, id
        match.x, match.y, match.z = pos[1], pos[2], pos[3]
        match.leg, match.at = matchWaypoint(legs, page, scene, id, pos, span * 10 / 380)
    end
    if not match.leg then return end
    local p, j = scene and match.leg.p or match.leg.pts, match.at
    return { leg = match.leg, x = p[j], y = p[j + 1], z = scene and p[j + 2],
             close = close, radius = close and 19 or 31 }
end

-- Record only the actually drawn pieces of the matched leg, after clipping,
-- smoothing and lane separation. Keep the original clicks and moving dots.
function W.collectEstimate(trail, x0, y0, x1, y1, dashed)
    local x, y, r = trail.x, trail.y, trail.radius + 6
    if (x0 < x - r and x1 < x - r) or (x0 > x + r and x1 > x + r)
        or (y0 < y - r and y1 < y - r) or (y0 > y + r and y1 > y + r) then return end
    local dx, dy, n = x1 - x0, y1 - y0, #trail
    local sq = dx * dx + dy * dy
    if sq < 0.0001 then return end
    trail[n+1], trail[n+2], trail[n+3], trail[n+4] = x0, y0, x1, y1
    if dashed then
        trail.dash = trail.dash or {}
        trail.dash[n+1] = true
    end
    local t = math.max(0, math.min(1, ((x - x0) * dx + (y - y0) * dy) / sq))
    local px, py = x0 + t * dx, y0 + t * dy
    local dist = (px - x)^2 + (py - y)^2
    if dist <= 36 and (not trail.best or dist < trail.best) then
        trail.best, trail.first, trail.px, trail.py = dist, n + 1, px, py
    end
end

local edge, near, area, core = {0.01, 0.12, 0.16}, {0.05, 1, 0.87}, {0.14, 0.89, 0.83}, {0.9, 1, 1}
function W.paintEstimate(trail, put)
    if not trail or not trail.first then return end
    -- Walk a fixed screen length along the line. Never join gaps, cover a
    -- portal connector, or paint a neighbouring lane at an intersection.
    for direction = -1, 1, 2 do
        local j, left, x, y = trail.first, trail.radius, trail.px, trail.py
        while left > 0 and trail[j] do
            local dest = direction == 1 and j + 2 or j
            local dx, dy = trail[dest] - x, trail[dest + 1] - y
            local len = math.sqrt(dx * dx + dy * dy)
            if len > 0.01 then
                local f = math.min(1, left / len)
                local bx, by = x + dx * f, y + dy * f
                put(x, y, bx, by, 9, edge, 0.94, 3)
                put(x, y, bx, by, 6, trail.close and near or area, trail.close and 1 or 0.85, 4)
                if trail.close then put(x, y, bx, by, 2, core, 1, 5) end
                x, y, left = bx, by, left - len
            end
            local previous = j
            j = j + 4 * direction
            local start = direction == 1 and j or j + 2
            if not trail[start] or left <= 0 then break end
            local gap = math.sqrt((trail[start] - x)^2 + (trail[start + 1] - y)^2)
            if gap > 0.01 then
                -- Count the dash spacing without painting across the blank pixels.
                if not (trail.dash and (trail.dash[previous] or trail.dash[j])) or gap > trail.dashOff + 0.01 then break end
                left = left - gap
            end
            x, y = trail[start], trail[start+1]
        end
    end
end
end

local pathLines = {}
local MIN_SEG_PX = 2        -- route line pieces shorter than this on screen are merged with the next one
local DASH_ON, DASH_OFF = 6, 4   -- screen px of a dash and of the space after it (ground the map does not draw)
local BRIDGE_MIN_PX = 6           -- map px between two pieces of one way on a map: further apart, a dashed bridge
-- the drawn pieces in canvas px for the mouse: { x0, y0, x1, y1, step index }, pathHits.n in use
local pathHits = { n = 0 }
local PATH_HIT_PX = 7
local pathHoverIndex
local PATH_GOLD, PATH_DONE = { 1.0, 0.84, 0.30 }, { 0.55, 0.55, 0.55 }
-- one colour per leg (2026-11-28 user: walked lines overlap, give every way its own colour); by the step's place in
-- the route, so neighbouring legs always differ and a leg keeps its colour on every page
local PATH_COLORS = {
    PATH_GOLD,
    { 0.35, 0.85, 1.00 },
    { 1.00, 0.45, 0.80 },
    { 0.55, 1.00, 0.40 },
    { 1.00, 0.58, 0.25 },
    { 0.70, 0.55, 1.00 },
    { 0.30, 1.00, 0.80 },
    { 1.00, 0.40, 0.40 },
}
function DungeonRouteWindow.pathColor(stepIndex)
    return PATH_COLORS[((stepIndex or 1) - 1) % #PATH_COLORS + 1]
end

function DungeonRouteWindow.pathLine(n)
    local ln = pathLines[n]
    if not ln then ln = overlay:CreateLine(nil, "BACKGROUND"); pathLines[n] = ln end
    return ln
end

-- dots flow along the way to the next step (2026-11-28 user: "an effect toward where you go"; "a dot appears at the
-- start and runs to the end"; then "every 3 s, faster"). plotPath keeps that way's screen pieces in pathFlow; a light ticker
-- moves the dots along them.
local pathDots, pathFlow, pathFlowDriver = {}, nil, nil
local FLOW_SPEED, FLOW_EVERY, FLOW_MAX = 90, 3.0, 80      -- screen px per second, a new dot every 3 s (user), dots at most

local function pathDot(dots, parent, layer, n)
    local dot = dots[n]
    if not dot then
        dot = { back = DungeonRouteWindow.applyCircularMask(parent, layer, 9, 4),
                core = DungeonRouteWindow.applyCircularMask(parent, layer, 6, 5) }
        dot.back:SetVertexColor(0, 0, 0, 0.65)
        dots[n] = dot
    end
    return dot
end

function DungeonRouteWindow.renderPathFlow(f, dots, parent, anchor, layer)
    local n = 0
    if f and f.total > 0 then
        local gap = FLOW_SPEED * FLOW_EVERY
        local at = ((GetTime and GetTime() or 0) % FLOW_EVERY) * FLOW_SPEED
        local segs, si = f.segs, 1
        while at <= f.total and n < FLOW_MAX do
            while segs[si] and segs[si].cum + segs[si].len < at do si = si + 1 end
            local s = segs[si]
            if not s then break end
            local u = at - s.cum
            local px, py = s.x0 + s.ux * u, s.y0 + s.uy * u
            n = n + 1
            local dot = pathDot(dots, parent, layer, n)
            dot.back:ClearAllPoints(); dot.back:SetPoint("CENTER", anchor, "TOPLEFT", px, py); dot.back:Show()
            dot.core:ClearAllPoints(); dot.core:SetPoint("CENTER", anchor, "TOPLEFT", px, py)
            dot.core:SetVertexColor(f.col[1], f.col[2], f.col[3], 1); dot.core:Show()
            at = at + gap
        end
    end
    for i = n + 1, #dots do dots[i].back:Hide(); dots[i].core:Hide() end
end

function DungeonRouteWindow.placePathFlow()
    DungeonRouteWindow.renderPathFlow(pathFlow, pathDots, overlay, canvasFrame, "BACKGROUND")
end

local PATH_OVERLAP_PX = 1.25
local PATH_BUCKET_PX = 16
local PATH_LANE_PX = 4

-- Intersect the other segment with the narrow strip around p, then project that interval along p.
local function sharedPathInterval(p, q)
    local dot = p.ux * q.ux + p.uy * q.uy
    if math.abs(dot) < 0.98 then return end
    local dx, dy = q.x0 - p.x0, q.y0 - p.y0
    local along = dx * p.ux + dy * p.uy
    local side = dy * p.ux - dx * p.uy
    local slope = q.uy * p.ux - q.ux * p.uy
    local first, last = 0, q.len
    if math.abs(slope) > 0.0001 then
        local a, b = (-PATH_OVERLAP_PX - side) / slope, (PATH_OVERLAP_PX - side) / slope
        first, last = math.max(first, math.min(a, b)), math.min(last, math.max(a, b))
        if last <= first then return end
    elseif math.abs(side) > PATH_OVERLAP_PX then
        return
    end
    local a, b = along + dot * first, along + dot * last
    local lo, hi = math.max(0, math.min(a, b)), math.min(p.len, math.max(a, b))
    if hi - lo >= math.min(2, p.len * 0.55) then return lo, hi, dot end
end

local function routePiecesMeet(a, b)
    if not (a and b and a.step == b.step) then return false end
    local dx, dy = a.x1 - b.x0, a.y1 - b.y0
    return dx * dx + dy * dy <= 0.0001
end

local function shortRouteChord(pieces, first, last)
    local x, y = pieces[first].x0, pieces[first].y0
    local dx, dy = pieces[last].x1 - x, pieces[last].y1 - y
    local lengthSq = dx * dx + dy * dy
    -- Stay close to every removed vertex, including near a turn or a short reversal.
    for i = first, last - 1 do
        local vx, vy = pieces[i].x1 - x, pieces[i].y1 - y
        local t = lengthSq > 0 and math.max(0, math.min(1, (vx * dx + vy * dy) / lengthSq)) or 0
        if (vx - t * dx) ^ 2 + (vy - t * dy) ^ 2 > 4 then return false end
    end
    return true
end

local function smoothRoutePieces(pieces)
    local smooth, first = {}, 1
    while first <= #pieces do
        local p = pieces[first]
        local last, walked = first, math.sqrt((p.x1 - p.x0) ^ 2 + (p.y1 - p.y0) ^ 2)
        if not (p.skipLanes or p.dashed or p.fixed) then
            while last < #pieces and last - first < 10 do
                local q = pieces[last + 1]
                if q.skipLanes or q.dashed or q.fixed or q.style ~= p.style or not routePiecesMeet(pieces[last], q) then break end
                walked = walked + math.sqrt((q.x1 - q.x0) ^ 2 + (q.y1 - q.y0) ^ 2)
                if walked > 24 or not shortRouteChord(pieces, first, last + 1) then break end
                last = last + 1
            end
        end
        if first == last then
            smooth[#smooth + 1] = p
        else
            local q = pieces[last]
            smooth[#smooth + 1] = { x0 = p.x0, y0 = p.y0, x1 = q.x1, y1 = q.y1, step = p.step, style = p.style }
        end
        first = last + 1
    end
    return smooth
end

local function sharedAtJoin(a, b)
    return routePiecesMeet(a, b) and a.ranges and b.ranges
        and a.len - a.ranges[#a.ranges][2] <= PATH_OVERLAP_PX and b.ranges[1][1] <= PATH_OVERLAP_PX
end

local function laneAtJoin(a, b)
    if not sharedAtJoin(a, b) then return 0, 0 end
    return (a.sx + b.sx) / 2, (a.sy + b.sy) / 2
end

-- Separate shared stretches in screen pixels. Drawing, hit testing and flow all use the same shifted points.
function DungeonRouteWindow.drawSeparatedRoutes(pieces, draw)
    pieces = smoothRoutePieces(pieces)
    local cells = {}
    for index, p in ipairs(pieces) do
        local dx, dy = p.x1 - p.x0, p.y1 - p.y0
        p.len = math.sqrt(dx * dx + dy * dy)
        if not p.skipLanes and p.len > 0.5 then
            p.ux, p.uy = dx / p.len, dy / p.len
            local minX = math.floor((math.min(p.x0, p.x1) - PATH_OVERLAP_PX) / PATH_BUCKET_PX)
            local maxX = math.floor((math.max(p.x0, p.x1) + PATH_OVERLAP_PX) / PATH_BUCKET_PX)
            local minY = math.floor((math.min(p.y0, p.y1) - PATH_OVERLAP_PX) / PATH_BUCKET_PX)
            local maxY = math.floor((math.max(p.y0, p.y1) + PATH_OVERLAP_PX) / PATH_BUCKET_PX)
            local checked, steps, count, earliest, direction = {}, {}, 0, index, 1
            local overlaps = {}
            for x = minX, maxX do
                local col = cells[x]
                if not col then col = {}; cells[x] = col end
                for y = minY, maxY do
                    local bucket = col[y]
                    if not bucket then bucket = {}; col[y] = bucket end
                    for _, j in ipairs(bucket) do
                        local q = pieces[j]
                        if q.step ~= p.step and not checked[j] then
                            checked[j] = true
                            local lo, hi, dot = sharedPathInterval(p, q)
                            if lo then
                                overlaps[#overlaps + 1] = { lo, hi }
                                if not steps[q.step] then steps[q.step], count = true, count + 1 end
                                if j < earliest then earliest, direction = j, dot < 0 and -1 or 1 end
                            end
                        end
                    end
                    bucket[#bucket + 1] = index
                end
            end
            if count > 0 then
                local shift = math.min(2, math.ceil(count / 2)) * PATH_LANE_PX * direction
                if count % 2 == 0 then shift = -shift end
                p.shift = shift
                table.sort(overlaps, function(a, b) return a[1] < b[1] end)
                local ranges = {}
                for _, span in ipairs(overlaps) do
                    local last = ranges[#ranges]
                    if last and span[1] <= last[2] + PATH_LANE_PX * 2 then
                        last[2] = math.max(last[2], span[2])
                    else
                        ranges[#ranges + 1] = span
                    end
                end
                p.ranges = ranges
            end
        end
    end

    -- Keep neighboring fragments on the same side of the corridor through turns and short sampling gaps.
    for index, p in ipairs(pieces) do
        local previous, following = pieces[index - 1], pieces[index + 1]
        if not p.ranges and p.ux and p.len <= PATH_LANE_PX * 1.5 and routePiecesMeet(previous, p)
            and routePiecesMeet(p, following) and previous.ranges and following.ranges
            and previous.len - previous.ranges[#previous.ranges][2] <= PATH_OVERLAP_PX
            and following.ranges[1][1] <= PATH_OVERLAP_PX then
            p.ranges, p.shift = { { 0, p.len } }, previous.shift
        end
        if p.ranges then
            if sharedAtJoin(previous, p) then p.shift = previous.shift end
            if p.len < PATH_LANE_PX and not sharedAtJoin(previous, p) and not sharedAtJoin(p, following) then
                p.ranges = nil
            else
                p.sx, p.sy = -p.uy * p.shift, p.ux * p.shift
            end
        end
    end

    for index, p in ipairs(pieces) do
        if p.ranges then
            local sx, sy = laneAtJoin(pieces[index - 1], p)
            local ex, ey = laneAtJoin(p, pieces[index + 1])
            local x, y = p.x0 + sx, p.y0 + sy
            local function drawTo(distance, ox, oy)
                local nx, ny = p.x0 + distance * p.ux + ox, p.y0 + distance * p.uy + oy
                if (nx - x) ^ 2 + (ny - y) ^ 2 > 0.0001 then draw(p, x, y, nx, ny) end
                x, y = nx, ny
            end
            local taper = math.min(PATH_LANE_PX, p.len / 3)
            for _, span in ipairs(p.ranges) do
                local first, last = span[1], span[2]
                if first > taper then drawTo(first - taper, 0, 0) end
                if sx == 0 and sy == 0 then first = math.max(first, taper) end
                if ex == 0 and ey == 0 then last = math.min(last, p.len - taper) end
                if last >= first then
                    if first > 0.01 then drawTo(first, p.sx, p.sy) end
                    if last < p.len - 0.01 then drawTo(last, p.sx, p.sy) end
                end
                if span[2] + taper < p.len then drawTo(span[2] + taper, 0, 0) end
            end
            drawTo(p.len, ex, ey)
        else
            draw(p, p.x0, p.y0, p.x1, p.y1)
        end
    end
end

local function clipEdge(p, q, t0, t1)
    if p == 0 then return q >= 0, t0, t1 end
    local r = q / p
    if p < 0 then
        if r > t1 then return false end
        if r > t0 then t0 = r end
    else
        if r < t0 then return false end
        if r < t1 then t1 = r end
    end
    return true, t0, t1
end

-- a segment in page px cut to the shown part of the page (Liang-Barsky); nil when it is outside
function DungeonRouteWindow.clipToView(x0, y0, x1, y1)
    local dx, dy = x1 - x0, y1 - y0
    local ok, t0, t1 = true, 0, 1
    ok, t0, t1 = clipEdge(-dx, x0 - view[1], t0, t1); if not ok then return nil end
    ok, t0, t1 = clipEdge(dx, view[1] + view[3] - x0, t0, t1); if not ok then return nil end
    ok, t0, t1 = clipEdge(-dy, y0 - view[2], t0, t1); if not ok then return nil end
    ok, t0, t1 = clipEdge(dy, view[2] + view[4] - y0, t0, t1); if not ok then return nil end
    return x0 + t0 * dx, y0 + t0 * dy, x0 + t1 * dx, y0 + t1 * dy
end

function DungeonRouteWindow.pathLegs(d)
    if not d or ns.db.showPath == false then return nil end
    local legs = ns.RoutePaths and ns.RoutePaths[d.key]
    if type(legs) ~= "table" or #legs == 0 then return nil end
    return legs
end

-- the step the bright leg leads to: the step picked in the list or on the map (2026-11-27 user: clicking a step
-- thickens its way), else the next step when a leg goes there, else the first unfinished leg's step.
-- The second value is true for a picked step: its leg stays bright even when it is done.
function DungeonRouteWindow.pathCurrentTo(d, legs, nextIndex, byId)
    local focus = DungeonRouteWindow.focusedQuestSpot and DungeonRouteWindow.focusedQuestSpot(d, unitState.selectedQuest)
    if focus and focus.step then
        for _, leg in ipairs(legs) do
            if leg.to == focus.step then return focus.step, true end
        end
    end
    local picked = unitState.selected and d.steps[unitState.selected]
    if picked then
        for _, leg in ipairs(legs) do
            if leg.to == picked.id then return leg.to, true end
        end
        -- a picked step with no walked way of its own shows no bright way (2026-11-28 user: picking step 6 lit
        -- step 1's way); the next target's way would look like the picked one's
        return nil, true
    end
    local nextStep = nextIndex and d.steps[nextIndex]
    if nextStep then
        for _, leg in ipairs(legs) do
            if leg.to == nextStep.id then
                -- the way to the next step passes the steps before it that are not done yet (optional ones the
                -- next-step pick skips), so their legs light up with it (2026-11-29 user: picking the entrance lit
                -- only Kirtonos -> Jandice in Scholomance; Kirtonos is optional)
                local also
                for k = nextIndex - 1, 1, -1 do
                    if ns.IsRouteStepCompleted(d, k) then break end
                    if ns.IsRouteStepVisibleOnFloor(d.steps[k]) then
                        also = also or {}
                        also[d.steps[k].id] = true
                    end
                end
                return leg.to, nil, also
            end
        end
    end
    for _, leg in ipairs(legs) do
        local i = byId[leg.to]
        if i and not ns.IsRouteStepCompleted(d, i) and ns.IsRouteStepVisibleOnFloor(d.steps[i]) then return leg.to end
    end
    return nil
end

function DungeonRouteWindow.plotPath(d, page, sc, nextIndex)
    local n, nh = 0, 0
    local legs = page and not page.flow and DungeonRouteWindow.pathLegs(d)
    local flowSegs, flowTotal, flowCol = {}, 0, nil
    local pieces = {}
    local trail = legs and DungeonRouteWindow.routeEstimate and DungeonRouteWindow.routeEstimate(d, legs, page)
    if trail then
        trail.x, trail.y = (trail.x - view[1]) * sc, -(trail.y - view[2]) * sc
        if trail.x < 0 or trail.y > 0 or trail.x > view[3] * sc or -trail.y > view[4] * sc then trail = nil end
    end
    local function queue(ax, ay, bx, by, style, dashed, bridge)
        ax, ay, bx, by = DungeonRouteWindow.clipToView(ax, ay, bx, by)
        if not ax then return end
        pieces[#pieces + 1] = { x0 = (ax - view[1]) * sc, y0 = -(ay - view[2]) * sc,
                               x1 = (bx - view[1]) * sc, y1 = -(by - view[2]) * sc,
                               step = style.step, style = style, dashed = dashed, skipLanes = bridge }
    end
    if legs then
        local byId = d.stepIndexById
        if not byId then
            byId = {}
            for i, s in ipairs(d.steps) do byId[s.id] = i end
            d.stepIndexById = byId
        end
        local currentTo, picked, also = DungeonRouteWindow.pathCurrentTo(d, legs, nextIndex, byId)
        local lastEnd = {}
        for _, leg in ipairs(legs) do
            local i = byId[leg.to]
            local stepRef = i and d.steps[i]
            local pts = leg.pts
            if stepRef and leg.page == page.key and type(pts) == "table" and #pts >= 4 and ns.IsRouteStepVisibleOnFloor(stepRef) then
                local done = ns.IsRouteStepCompleted(d, i)
                local current = (leg.to == currentTo or (also ~= nil and also[leg.to] == true)) and (picked or not done)
                if current then done = false end
                local col = done and PATH_DONE or DungeonRouteWindow.pathColor(i)
                local style = { step = i, done = done, current = current, col = col,
                                alpha = done and 0.22 or (current and 0.95 or 0.55), width = current and 4 or 2 }
                if trail and trail.leg == leg then style.trail = trail end
                -- The dashed connector is a hint for a route that leaves this map and returns to it.
                local was = lastEnd[leg.to]
                if was and not leg.noGapConnector then
                    local gx, gy = pts[1] - was[1], pts[2] - was[2]
                    if gx * gx + gy * gy > BRIDGE_MIN_PX * BRIDGE_MIN_PX then
                        queue(was[1], was[2], pts[1], pts[2], style, true, true)
                    end
                end
                lastEnd[leg.to] = { pts[#pts - 1], pts[#pts] }
                local outSet = {}
                for _, j in ipairs(leg.out or {}) do outSet[j] = true end
                local ax, ay = pts[1], pts[2]
                local last = #pts - 1
                local dashed = false
                for k = 3, last, 2 do
                    local bx, by = pts[k], pts[k + 1]
                    local dx, dy = bx - ax, by - ay
                    dashed = dashed or outSet[(k - 1) / 2]
                    if k == last or math.sqrt(dx * dx + dy * dy) * sc >= MIN_SEG_PX then
                        queue(ax, ay, bx, by, style, dashed)
                        ax, ay, dashed = bx, by, false
                    end
                end
            end
        end
    end
    local function put(x0, y0, x1, y1, width, col, alpha, layer)
        n = n + 1
        local line = DungeonRouteWindow.pathLine(n)
        line:SetDrawLayer("BACKGROUND", layer)
        line:SetThickness(width)
        line:SetColorTexture(col[1], col[2], col[3], alpha)
        line:SetStartPoint("TOPLEFT", canvasFrame, x0, y0)
        line:SetEndPoint("TOPLEFT", canvasFrame, x1, y1)
        line:Show()
    end
    local outline = { 0, 0, 0 }
    DungeonRouteWindow.drawSeparatedRoutes(pieces, function(p, x0, y0, x1, y1)
        local dx, dy = x1 - x0, y1 - y0
        local len = math.sqrt(dx * dx + dy * dy)
        if len <= 0 then return end
        local style = p.style
        local col, alpha, width = style.col, style.alpha, style.width
        nh = nh + 1
        local hit = pathHits[nh]
        if not hit then hit = {}; pathHits[nh] = hit end
        hit[1], hit[2], hit[3], hit[4], hit[5] = x0, y0, x1, y1, p.step
        if p.dashed then
            local ux, uy = dx / len, dy / len
            local t0 = p.dashPhase or 0
            while t0 < len do
                local current = math.max(0, t0)
                local t1 = math.min(len, t0 + DASH_ON)
                if t1 > current then
                    local ax, ay = x0 + ux * current, y0 + uy * current
                    local bx, by = x0 + ux * t1, y0 + uy * t1
                    put(ax, ay, bx, by, p.skipLanes and math.max(2, width - 1) or width, col, alpha, 2)
                    if style.trail and not p.skipLanes then
                        style.trail.dashOff = DASH_OFF
                        DungeonRouteWindow.collectEstimate(style.trail, ax, ay, bx, by, true)
                    end
                end
                t0 = t0 + DASH_ON + DASH_OFF
            end
            p.dashPhase = t0 - len - DASH_ON - DASH_OFF
        else
            if not style.done then put(x0, y0, x1, y1, width + 2, outline, alpha * 0.55, 1) end
            put(x0, y0, x1, y1, width, col, alpha, 2)
            if style.trail then DungeonRouteWindow.collectEstimate(style.trail, x0, y0, x1, y1) end
        end
        if style.current then
            flowSegs[#flowSegs + 1] = { x0 = x0, y0 = y0, ux = dx / len, uy = dy / len, len = len, cum = flowTotal }
            flowTotal = flowTotal + len
            flowCol = col
        end
    end)
    if trail then DungeonRouteWindow.paintEstimate(trail, put) end
    for i = n + 1, #pathLines do pathLines[i]:Hide() end
    pathHits.n = nh
    pathFlow = flowCol and { segs = flowSegs, total = flowTotal,
                             col = { (flowCol[1] + 1) / 2, (flowCol[2] + 1) / 2, (flowCol[3] + 1) / 2 } } or nil
    DungeonRouteWindow.placePathFlow()
    if pathFlow and not pathFlowDriver and CreateFrame then
        -- moves the dots about 30 times a second while the map is on screen (a hidden window gets no updates)
        pathFlowDriver = CreateFrame("Frame", nil, overlay)
        pathFlowDriver:SetScript("OnUpdate", function(self, elapsed)
            self.wait = (self.wait or 0) - elapsed
            if self.wait > 0 then return end
            self.wait = 0.033
            if pathFlow then DungeonRouteWindow.placePathFlow() end
        end)
    end
end

-- the step whose drawn way runs within PATH_HIT_PX of a canvas point (x right, y down negative); the nearest wins
function DungeonRouteWindow.pathStepAt(x, y)
    local best, bestD = nil, PATH_HIT_PX * PATH_HIT_PX
    for k = 1, pathHits.n or 0 do
        local h = pathHits[k]
        local dx, dy = h[3] - h[1], h[4] - h[2]
        local len2 = dx * dx + dy * dy
        local t = len2 > 0 and ((x - h[1]) * dx + (y - h[2]) * dy) / len2 or 0
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        local ex, ey = h[1] + t * dx - x, h[2] + t * dy - y
        local d2 = ex * ex + ey * ey
        if d2 < bestD then best, bestD = h[5], d2 end
    end
    return best
end

function DungeonRouteWindow.pathStepAtCursor()
    if not canvasFrame or (pathHits.n or 0) == 0 then return nil end
    local cx, cy = GetCursorPosition()
    local s = canvasFrame:GetEffectiveScale()
    local left, top = canvasFrame:GetLeft(), canvasFrame:GetTop()
    if not (cx and cy and s and s > 0 and left and top) then return nil end
    return DungeonRouteWindow.pathStepAt(cx / s - left, cy / s - top)
end

-- a click on a way makes it the bright one, like picking its step in the list (2026-11-27 user)
function DungeonRouteWindow.pathClick(button)
    if button ~= "LeftButton" then return end
    local d = unitState.viewed
    local index = DungeonRouteWindow.pathStepAtCursor()
    if not (d and index and d.steps and d.steps[index]) then return end
    unitState.selected, unitState.cardTrash = index, nil
    pathHoverIndex = nil
    ns.RefreshMap()
end

function DungeonRouteWindow.pathHoverEnd()
    pathHoverIndex = nil
    if canvasFrame and GameTooltip:GetOwner() == canvasFrame then GameTooltip:Hide() end
end

function DungeonRouteWindow.pathHoverTick()
    local d = unitState.viewed
    if ns.Map3D and ns.Map3D.Active(d) then return end      -- the 3D map covers the 2D lines
    local index = (not unitState.edit) and DungeonRouteWindow.pathStepAtCursor() or nil
    if index and not (d and d.steps and d.steps[index]) then index = nil end
    if index == pathHoverIndex then return end
    pathHoverIndex = index
    if index then
        GameTooltip:SetOwner(canvasFrame, "ANCHOR_CURSOR")
        GameTooltip:SetText(ns.ResolveRouteStepDisplayTitle(d, index) or "", 1, 0.84, 0.30)
        GameTooltip:AddLine(L.PATH_CLICK, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    elseif GameTooltip:GetOwner() == canvasFrame then
        GameTooltip:Hide()
    end
end

-----------------------------------------------------------------------------
-- Path check (dev, /ezdg pathcheck [seconds]; 2026-11-28 user: "던전들 경로 다 나오나 봐봐 하나씩 · 층별로 다봐"):
-- every dungeon's every area in turn on the window, a game screenshot of each, counting the path pieces drawn
-- there. Then the areas with path data but nothing drawn, and the areas with route steps but no path data;
-- printed and kept in ns.db.pathCheck (rows: dungeon key, area key and name, steps, legs, pieces drawn).
-----------------------------------------------------------------------------
function ns.PathCheck(delay)
    delay = math.max(1, tonumber(delay) or 2)
    local jobs = {}
    for _, d in ipairs(ns.Dungeons or {}) do
        local pages = DungeonRouteWindow.resolveDungeonFloorGeometry(d).pages or {}
        for index, p in ipairs(pages) do jobs[#jobs + 1] = { d = d, page = p, index = index } end
        if #pages == 0 then jobs[#jobs + 1] = { d = d } end
    end
    local wasPath = ns.db.showPath
    ns.db.showPath = true
    local out = { at = time(), rows = {} }
    ns.db.pathCheck = out
    local i = 0
    local function step()
        i = i + 1
        local job = jobs[i]
        if not job then
            ns.db.showPath = wasPath
            local bad = 0
            for _, r in ipairs(out.rows) do
                if r.problem then bad = bad + 1; ns.Print(r.name .. ": " .. r.problem) end
            end
            ns.Print(("path check: %d areas, %d with a problem"):format(#out.rows, bad))
            ns.RefreshMap()
            return
        end
        local d, page = job.d, job.page
        ns.ShowMap(d)
        if page then
            DungeonRouteWindow.selectFloor(d, page.key)
            unitState.selected = nil
            local view = navigation[d.key .. "/" .. page.key]
            if view then view.zoom = 1 end
        end
        ns.RefreshMap()
        local legs, steps = 0, 0
        if page then
            for _, leg in ipairs((ns.RoutePaths and ns.RoutePaths[d.key]) or {}) do
                if leg.page == page.key then legs = legs + 1 end
            end
            for index in ipairs(d.steps or {}) do
                if DungeonRouteWindow.stepOn(d, index, page.key) == page.key then steps = steps + 1 end
            end
        end
        local drawn = pathHits.n or 0
        local problem
        if not page then problem = "no map"
        elseif unitState.shownPage ~= page.key then problem = "area not shown"
        elseif legs > 0 and drawn == 0 then problem = "path data but no line drawn"
        elseif steps > 0 and legs == 0 then problem = "steps but no path data" end
        local name = translationHelper(d.name) .. " · " .. (page and DungeonRouteWindow.resolvePageName(page, job.index) or "-")
        out.rows[#out.rows + 1] = { key = d.key, page = page and page.key, name = name, steps = steps, legs = legs,
            drawn = drawn, problem = problem, shot = date("%H:%M:%S") }
        C_Timer.After(0.6, function() if type(Screenshot) == "function" then pcall(Screenshot) end end)
        C_Timer.After(delay, step)
    end
    step()
end

-----------------------------------------------------------------------------
-- Step check (/ezdg stepcheck): every step that has a way, in every dungeon, is (1) picked, on each area its
-- way is drawn on, and (2) made the next target with the steps before it done. Each time the window must
-- show that area with a bright way on it. Counts the clicks and lists the ones with no bright way; printed
-- and kept in ns.db.stepCheck. The run's own progress, pick and dungeon are put back afterwards.
-----------------------------------------------------------------------------
function ns.StepCheck(delay)
    delay = math.max(0.05, tonumber(delay) or 0.1)
    local jobs = {}
    for _, d in ipairs(ns.Dungeons or {}) do
        local legs = ns.RoutePaths and ns.RoutePaths[d.key]
        for index, stepRef in ipairs(d.steps or {}) do
            local pages, seen = {}, {}
            for _, leg in ipairs(legs or {}) do
                -- (a piece with no length is a pass through one door mark: nothing to draw there)
                local pts, long = leg.pts or {}, 0
                for k = 3, #pts - 1, 2 do
                    long = long + math.sqrt((pts[k] - pts[k - 2]) ^ 2 + (pts[k + 1] - pts[k - 1]) ^ 2)
                end
                if leg.to == stepRef.id and long >= 5 and not seen[leg.page] then seen[leg.page] = true; pages[#pages + 1] = leg.page end
            end
            for _, pageKey in ipairs(pages) do jobs[#jobs + 1] = { d = d, index = index, page = pageKey, mode = "pick" } end
            if pages[1] then jobs[#jobs + 1] = { d = d, index = index, page = pages[1], mode = "next" } end
        end
    end
    local savedProgress, savedSelected, savedViewed = ns.char.progress, unitState.selected, unitState.viewed
    local savedPage, savedManual, savedPath = unitState.page, unitState.pageManual, ns.db.showPath
    ns.db.showPath = true
    local out = { at = time(), rows = {}, clicks = 0 }
    ns.db.stepCheck = out
    local i = 0
    local function finish()
        ns.char.progress = savedProgress
        ns.db.showPath = savedPath
        if savedViewed then ns.ShowMap(savedViewed) end
        unitState.selected, unitState.page, unitState.pageManual = savedSelected, savedPage, savedManual
        for _, row in ipairs(out.rows) do ns.Print(row) end
        ns.Print(("step check: %d clicks, %d with a problem"):format(out.clicks, #out.rows))
        ns.RefreshAll()
    end
    local function step()
        i = i + 1
        local job = jobs[i]
        if not job then finish(); return end
        local d, index = job.d, job.index
        local ok, err = pcall(function()
            local progress = { key = d.key, done = {}, history = {}, lastSeen = time() }
            if job.mode == "next" then
                for before = 1, index - 1 do progress.done[d.steps[before].id] = true end
            end
            ns.char.progress = progress
            if unitState.viewed ~= d then ns.ShowMap(d) end
            unitState.page, unitState.pageManual = job.page, true
            unitState.selected = job.mode == "pick" and index or nil
            ns.RefreshMap()
            out.clicks = out.clicks + 1
            local name = translationHelper(d.name) .. " · " .. translationHelper(d.steps[index].name)
            if unitState.shownPage ~= job.page then
                out.rows[#out.rows + 1] = name .. ": area " .. tostring(job.page) .. " not shown (" .. job.mode .. ")"
            elseif not pathFlow or (pathFlow.total or 0) <= 0 then
                out.rows[#out.rows + 1] = name .. ": no bright way on " .. tostring(job.page) .. " (" .. job.mode .. ")"
            end
        end)
        if not ok then out.rows[#out.rows + 1] = d.key .. " " .. tostring(index) .. ": " .. tostring(err) end
        C_Timer.After(delay, step)
    end
    step()
end

function DungeonRouteWindow.syncPathButton(d)
    DungeonRouteWindow.syncLegend(d)
end

function DungeonRouteWindow.dismissMapLayer()
    for _, resolvedValue in ipairs(markers) do resolvedValue:Hide(); resolvedValue.leader:Hide() end
    for _, resolvedValue in ipairs(alts) do resolvedValue:Hide() end
    for _, resolvedValue in ipairs(links) do resolvedValue:Hide();resolvedValue.leader:Hide() end
    for _, resolvedValue in ipairs(portalMarks) do resolvedValue:Hide() end
    for _, resolvedValue in ipairs(questSpotPins) do resolvedValue:Hide() end
    for _, matchRef in ipairs(masks) do matchRef.outer:Hide(); matchRef.inner:Hide() end
    for _, ln in ipairs(pathLines) do ln:Hide() end
    pathFlow = nil
    for _, dot in ipairs(pathDots) do dot.back:Hide(); dot.core:Hide() end
    pathHits.n = 0
    entranceMark:Hide()
end

function DungeonRouteWindow.resolvePageIndex(d, pageKey)
    if not d or not pageKey then return nil, 0 end
    local pages = DungeonRouteWindow.resolveDungeonFloorGeometry(d).pages or {}
    if #pages < 2 then return nil, #pages end
    for entryIndex, p in ipairs(pages) do
        if p.key == pageKey then return entryIndex, #pages end
    end
    return nil, #pages
end

function DungeonRouteWindow.resolveRowTag(step, d, index)
    local base = ""
    if step.outside then base = L.OUTSIDE
    elseif step.unconfirmed and step.kind ~= "fork" then base = L.UNCONFIRMED
    elseif step.kind == "rare" then base = L.KIND_rare
    elseif step.optional then base = L.OPTIONAL
    elseif step.kind ~= "boss" then base = L["KIND_" .. step.kind] or "" end
    local spage = d and index and DungeonRouteWindow.stepGeo(d, index)
    local fIdx = DungeonRouteWindow.resolvePageIndex(d, spage)
    if fIdx then
        local fLabel = (L.AREA_SHORT or "지역 %d"):format(fIdx)
        local allKey = DungeonRouteWindow.allKey(d)
        local lit = spage == unitState.shownPage or (allKey ~= nil and unitState.shownPage == allKey)
        local fTag = lit and ("|cffea837e" .. fLabel .. "|r") or ("|cff6e7f8d" .. fLabel .. "|r")
        if base ~= "" then return fTag .. " " .. base end
        return fTag
    end
    return base
end

function DungeonRouteWindow.resolveLootBtn(entryKey)
    local buttonWidget = lootBtns[entryKey]
    if buttonWidget then return buttonWidget end
    buttonWidget = CreateFrame("Button", nil, lootBar)
    buttonWidget:SetSize(22, 22)
    buttonWidget.icon = buttonWidget:CreateTexture(nil, "ARTWORK"); buttonWidget.icon:SetAllPoints()
    buttonWidget.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    
    buttonWidget.border = buttonWidget:CreateTexture(nil, "BACKGROUND")
    buttonWidget.border:SetPoint("TOPLEFT", -1, 1); buttonWidget.border:SetPoint("BOTTOMRIGHT", 1, -1)
    buttonWidget.border:SetColorTexture(1, 1, 1, 0)
    local hlVal = buttonWidget:CreateTexture(nil, "HIGHLIGHT"); hlVal:SetAllPoints(); hlVal:SetColorTexture(1, 1, 1, 0.25)
    buttonWidget:RegisterForClicks("LeftButtonUp")
    buttonWidget:SetScript("OnEnter", DungeonRouteWindow.resolveLootOnEnter)
    buttonWidget:SetScript("OnLeave", GameTooltip_Hide)
    buttonWidget:SetScript("OnClick", DungeonRouteWindow.resolveLootOnClick)
    lootBtns[entryKey] = buttonWidget
    return buttonWidget
end

local lootFrom   

function DungeonRouteWindow.plotLoot(ids, label, from)
    lootFrom = from
    if not ids or #ids == 0 then lootBar:Hide(); return 0 end
    lootBar:Show()
    local perRow = math.floor(LIST_CONTENT_W / 24)
    local settled, grandTotal = ns.ItemProgress(ids)
    if settled < grandTotal then label = label .. (" |cff66b3ff%s|r"):format(L.ITEMS_LOADING:format(settled, grandTotal)) end
    local labelHeight = DungeonRouteWindow.resolveTextHeight(lootLabel, label, LIST_CONTENT_W - 8)
    for entryKey, entityID in ipairs(ids) do
        local buttonWidget = DungeonRouteWindow.resolveLootBtn(entryKey)
        buttonWidget.id = entityID
        buttonWidget.from = lootFrom and lootFrom[entityID]
        local _, _, priorityQueue, iconTex = ns.ItemInfo(entityID)
        buttonWidget.icon:SetTexture(iconTex or "Interface\\Icons\\INV_Misc_QuestionMark")
        DungeonRouteWindow.resolveQualityBorder(buttonWidget.border, priorityQueue)
        buttonWidget:ClearAllPoints()
        local rowWidget, columnIndex = math.floor((entryKey - 1) / perRow), (entryKey - 1) % perRow
        buttonWidget:SetPoint("TOPLEFT", lootBar, "TOPLEFT", 2 + columnIndex * 24, -labelHeight - 2 - rowWidget * 24)
        buttonWidget:EnableMouseWheel(true)
        buttonWidget:SetScript("OnMouseWheel", DungeonRouteWindow.listWheel)
        buttonWidget:Show()
    end
    for subIndex = #ids + 1, #lootBtns do lootBtns[subIndex]:Hide() end
    local height = labelHeight + 2 + math.ceil(#ids / perRow) * 24
    lootBar:SetHeight(height)
    return height + 4
end

function DungeonRouteWindow.dismissTrashBtns() for _, buttonWidget in ipairs(trashBtns) do buttonWidget:Hide() end end

function DungeonRouteWindow.plotRouteList(d, nextIndex)
    DungeonRouteWindow.beginList(d, "route")
    DungeonRouteWindow.dismissTrashBtns()
    local hideJunctions = d.key == "rfc"
    if hideJunctions and nextIndex then
        while d.steps[nextIndex] and d.steps[nextIndex].kind == "fork" do
            nextIndex = nextIndex + 1
        end
        if not d.steps[nextIndex] then nextIndex = nil end
    end
    local groups = d.trashGroups or {}
    local geo = DungeonRouteWindow.resolveDungeonFloorGeometry(d)
    local multiFloor = #(geo.pages or {}) > 1
    local coordY, entryKey = 0, 0
    -- the entrance heads the list (2026-11-27 user); a click shows it on the map
    local start = geo.start
    if start and start.pos then
        entryKey = entryKey + 1
        local rowEntry = DungeonRouteWindow.resolveRow(entryKey)
        rowEntry.index, rowEntry.group, rowEntry.entrance = nil, nil, true
        rowEntry:SetAlpha(1)
        rowEntry:ClearAllPoints()
        rowEntry:SetPoint("TOPLEFT", 0, coordY)
        rowEntry.check:Hide(); rowEntry.kicon:Hide()
        rowEntry.num:SetText("")
        local doorOk = false
        for _, name in ipairs(DOOR_ATLAS) do
            if DungeonRouteWindow.setMarkAtlas(rowEntry.mark, name) then doorOk = true; break end
        end
        local c = CAT.entrance
        rowEntry.mark:SetDesaturated(false); rowEntry.mark:SetAlpha(1)
        rowEntry.mark:SetShown(doorOk)
        rowEntry.dot:SetVertexColor(c[1], c[2], c[3], 1); rowEntry.dot:SetShown(not doorOk)
        rowEntry.name:SetTextColor(c[1], c[2], c[3])
        local fIdx = multiFloor and DungeonRouteWindow.resolvePageIndex(d, start.page)
        local tagText = ""
        if fIdx then
            local allKey = DungeonRouteWindow.allKey(d)
            local lit = start.page == unitState.shownPage or (allKey ~= nil and unitState.shownPage == allKey)
            tagText = (lit and "|cffea837e" or "|cff6e7f8d") .. (L.AREA_SHORT or "%d"):format(fIdx) .. "|r"
        end
        rowEntry.tag:SetWidth(0)
        rowEntry.tag:SetText(tagText)
        local tagWidth = tagText ~= "" and math.min(84, DungeonRouteWindow.getSafeStringWidth(rowEntry.tag, 36)) or 0
        rowEntry.tag:SetWidth(tagWidth)
        local rowH = math.max(17, DungeonRouteWindow.resolveTextHeight(rowEntry.name, L.LEG_ENTRANCE, LIST_CONTENT_W - 43 - tagWidth) + 4)
        rowEntry:SetHeight(rowH)
        coordY = coordY - rowH
        rowEntry.bg:Hide()
        rowEntry:Show()
    end
    for index, step in ipairs(d.steps) do
        if (not hideJunctions or step.kind ~= "fork") and ns.IsRouteStepVisibleOnFloor(step) then
            entryKey = entryKey + 1
            local rowEntry = DungeonRouteWindow.resolveRow(entryKey)
            rowEntry.index, rowEntry.entrance = index, nil
            rowEntry:ClearAllPoints()
            rowEntry:SetPoint("TOPLEFT", 0, coordY)
            local done = ns.IsRouteStepCompleted(d, index)
            local spage = DungeonRouteWindow.stepGeo(d, index)
            local allKey = DungeonRouteWindow.allKey(d)
            local onShownFloor = (not multiFloor) or (not spage) or (spage == unitState.shownPage)
                or (allKey ~= nil and unitState.shownPage == allKey)
            rowEntry:SetAlpha((onShownFloor or unitState.selected == index) and 1 or 0.72)
            rowEntry.check:SetShown(done)
            local themeColor = CAT[DungeonRouteWindow.resolveCategory(step)]
            local rbn, ric = ns.ResolveBossEncounterOrderIndex(d, index), ns.ResolveStepCategoryIcon(step)
            rowEntry.num:SetText(rbn and tostring(rbn) or "")
            local rowAtlas = step.kind ~= "fork" and DungeonRouteWindow.setMarkAtlas(rowEntry.mark, DungeonRouteWindow.markAtlasFor(step))
            if rowAtlas then
                rowEntry.mark:SetDesaturated(done and true or false)
                if done then rowEntry.mark:SetVertexColor(0.6, 0.6, 0.6, 1) end
                rowEntry.mark:SetAlpha(done and 0.5 or 1)
                rowEntry.mark:Show(); rowEntry.dot:Hide(); rowEntry.kicon:Hide()
            else
                rowEntry.mark:Hide()
                rowEntry.dot:SetVertexColor(themeColor[1], themeColor[2], themeColor[3], 1)
                rowEntry.dot:SetShown(not done and step.kind ~= "fork")
                if not rbn and ric then rowEntry.kicon:SetTexture(ric); rowEntry.kicon:Show() else rowEntry.kicon:Hide() end
            end
            if done then rowEntry.name:SetTextColor(0.55, 0.55, 0.55)
            elseif index == nextIndex then rowEntry.name:SetTextColor(1, 0.82, 0)
            elseif step.kind == "fork" then rowEntry.name:SetTextColor(0.7, 0.7, 0.7)
            elseif step.optional then rowEntry.name:SetTextColor(0.82, 0.7, 1)
            else rowEntry.name:SetTextColor(1, 1, 1) end
            rowEntry.group = nil
            local tagText = ns.BossMembers(d, index) or DungeonRouteWindow.resolveRowTag(step, d, index)
            rowEntry.tag:SetWidth(0)
            rowEntry.tag:SetText(tagText)
            local tagWidth = tagText ~= "" and math.min(92, math.ceil(DungeonRouteWindow.getSafeStringWidth(rowEntry.tag, 36)) + 4) or 0
            rowEntry.tag:SetWidth(tagWidth)
            local rowH = math.max(17, DungeonRouteWindow.resolveTextHeight(rowEntry.name, translationHelper(step.name), LIST_CONTENT_W - 43 - tagWidth) + 4)
            rowEntry:SetHeight(rowH)
            coordY = coordY - rowH
            rowEntry.bg:SetShown(unitState.selected == index)
            rowEntry:Show()
        end
    end
    
    for gkVal, greenVal in ipairs(groups) do
        entryKey = entryKey + 1
        local rowEntry = DungeonRouteWindow.resolveRow(entryKey)
        rowEntry.index, rowEntry.group, rowEntry.entrance = nil, gkVal, nil
        rowEntry:SetAlpha(1)
        rowEntry:ClearAllPoints()
        rowEntry:SetPoint("TOPLEFT", 0, coordY)
        rowEntry.check:Hide()
        rowEntry.mark:Hide()
        rowEntry.dot:SetVertexColor(0.6, 0.6, 0.6, 1); rowEntry.dot:Show()
        rowEntry.num:SetText("")
        rowEntry.kicon:SetTexture(TRASH_ICON); rowEntry.kicon:Show()
        rowEntry.name:SetTextColor(0.8, 0.8, 0.8)
        rowEntry.tag:SetWidth(0)
        rowEntry.tag:SetText(L.LOOT .. " " .. #greenVal.loot)
        local tagWidth = math.min(64, DungeonRouteWindow.getSafeStringWidth(rowEntry.tag, 42))
        rowEntry.tag:SetWidth(tagWidth)
        local rowH = math.max(17, DungeonRouteWindow.resolveTextHeight(rowEntry.name, translationHelper(greenVal.name), LIST_CONTENT_W - 43 - tagWidth) + 4)
        rowEntry:SetHeight(rowH)
        coordY = coordY - rowH
        rowEntry.bg:SetShown(unitState.cardTrash == gkVal)
        rowEntry:Show()
    end
    for subIndex = entryKey + 1, #rowWidgets do rowWidgets[subIndex]:Hide() end
    local tgVal = unitState.cardTrash and groups[unitState.cardTrash]
    local floorStep = (multiFloor and unitState.shownPage) and DungeonRouteWindow.resolveFirstStepOnPage(d, unitState.shownPage) or nil
    -- an area whose steps are all done shows the next target, like its bright way (2026-11-28)
    if floorStep and nextIndex and ns.IsRouteStepCompleted(d, floorStep) then floorStep = nil end
    local index = (d.steps[unitState.selected] and unitState.selected) or floorStep or nextIndex
    local step = index and d.steps[index]
    local trashName = tgVal and (translationHelper(tgVal.name) or L.TRASH_ALL)
    tipText:ClearAllPoints()
    tipText:SetPoint("TOPLEFT", 4, coordY - 6)
    local text
    if tgVal then
        text = "|cffffd100" .. trashName .. "|r\n" .. L.TRASH_TIP:format(#tgVal.loot)
    elseif step then
        text = "|cffffd100" .. ns.ResolveRouteStepDisplayTitle(d, index) .. "|r"
        local tip = translationHelper(step.tip)
        if tip and tip ~= "" then text = text .. "\n" .. tip end
        local bossArea = ns.BossAreas and ns.BossAreas.stepArea(d, step)
        if bossArea then text = text .. "\n|cff8cccff" .. L.BOSS_AREA:format(bossArea) .. "|r" end
    else
        text = "|cff55ff55" .. L.DONE_ALL .. "|r"
    end
    coordY = coordY - 6 - DungeonRouteWindow.resolveTextHeight(tipText, text, LIST_CONTENT_W - 8) - 8
    lootBar:ClearAllPoints()
    lootBar:SetPoint("TOPLEFT", 0, coordY)
    local used
    if tgVal then
        used = DungeonRouteWindow.plotLoot(tgVal.loot, L.LOOT .. " · " .. trashName, tgVal.from)
    else
        local lootName = step and translationHelper(step.name)
        used = DungeonRouteWindow.plotLoot(DungeonRouteWindow.visibleStepLoot(step), L.LOOT .. (lootName and (" · " .. lootName) or ""))
    end
    DungeonRouteWindow.finishList(-coordY + used + 8)
    tipText:Show()
    for subIndex = 1, #qrows do qrows[subIndex]:Hide() end
    questNote:Hide()
end

function DungeonRouteWindow.plotQuestList(d)
    DungeonRouteWindow.beginList(d, "quest")
    DungeonRouteWindow.dismissTrashBtns()
    for subIndex = 1, #rowWidgets do rowWidgets[subIndex]:Hide() end
    tipText:Hide()
    DungeonRouteWindow.plotLoot(nil)
    local coordY, entryKey = 0, 0
    local brooch = d.key == "barrow-deeps" and DungeonRouteWindow.barrowBroochProgress() or nil
    for _, priorityQueue in ipairs(d.quests or {}) do
        if ns.IsRouteStepVisibleOnFloor(priorityQueue) then
            entryKey = entryKey + 1
            local rowEntry = DungeonRouteWindow.resolveQuestRow(entryKey)
            rowEntry.q, rowEntry.goal = priorityQueue, nil
            if rowEntry.sel then rowEntry.sel:SetShown(unitState.selectedQuest == priorityQueue.id) end
            rowEntry:ClearAllPoints()
            rowEntry:SetPoint("TOPLEFT", 0, coordY)
            local stateEntry = DungeonRouteWindow.resolveQuestStatus(priorityQueue.id)
            if stateEntry == "done" then rowEntry.status:SetText("|cff55ff55" .. L.Q_DONE .. "|r")
            elseif stateEntry == "active" and questReady(priorityQueue.id) then
                rowEntry.status:SetText("|cff55ff55" .. L.Q_READY_TURN_IN .. "|r")
            elseif stateEntry == "active" then rowEntry.status:SetText("|cffffd100" .. L.Q_ACTIVE .. "|r")
            elseif priorityQueue.minLevel and (ns.CoerceSafeNumber(ns.UnwrapSafeValue(UnitLevel, "player")) or 0) < priorityQueue.minLevel then
                rowEntry.status:SetText("|cffff6666" .. L.Q_MINLEVEL:format(priorityQueue.minLevel) .. "|r")
            else
                local _, preDone, preTotal = DungeonRouteWindow.resolveQuestPrereqs(priorityQueue)
                if preTotal > 0 and preDone < preTotal then
                    rowEntry.status:SetText("|cffffaa44" .. (L.Q_PREREQ_SHORT or "Pre %d/%d"):format(preDone, preTotal) .. "|r")
                else
                    rowEntry.status:SetText("|cff999999" .. L.Q_MISSING .. "|r")
                end
            end
            local statusW = math.ceil(DungeonRouteWindow.getSafeStringWidth(rowEntry.status, 48))
            local nameHeight = DungeonRouteWindow.resolveTextHeight(rowEntry.name, ns.QuestTitle(priorityQueue), math.max(90, LIST_CONTENT_W - math.max(54, statusW + 10)))
            local description = translationHelper(priorityQueue.giver)
            if brooch and (priorityQueue.id == 96265 or priorityQueue.id == 96266) then
                local preparation = DungeonRouteWindow.barrowBroochText(priorityQueue, brooch)
                if preparation then description = preparation .. "\n" .. (description or "") end
            end
            local giverHeight = DungeonRouteWindow.resolveTextHeight(rowEntry.giver, description, LIST_CONTENT_W - 10)
            local rowHeight = nameHeight + 2 + giverHeight + 6
            rowEntry:SetHeight(rowHeight)
            coordY = coordY - rowHeight
            rowEntry:Show()
            if unitState.selectedQuest == priorityQueue.id then
                for _, entry in ipairs(DungeonRouteWindow.questGoalRows(d, priorityQueue, stateEntry, brooch)) do
                    entryKey = entryKey + 1
                    local goal = DungeonRouteWindow.resolveQuestRow(entryKey)
                    goal.q, goal.goal = priorityQueue, entry.spot
                    goal.sel:SetShown(DungeonRouteWindow.focusedQuestSpot(d, priorityQueue.id) == entry.spot)
                    goal:ClearAllPoints()
                    goal:SetPoint("TOPLEFT", 0, coordY)
                    if entry.state == "done" then
                        goal.status:SetText("|cff55ff55" .. L.Q_DONE .. "|r")
                    elseif entry.state == "pending" then
                        goal.status:SetText("|cffffd100" .. L.Q_GOAL_PENDING .. "|r")
                    else
                        goal.status:SetText("")
                    end
                    local width = math.ceil(DungeonRouteWindow.getSafeStringWidth(goal.status, 48))
                    local nameHeight = DungeonRouteWindow.resolveTextHeight(goal.name,
                        "    " .. (translationHelper(entry.spot.name) or ""), LIST_CONTENT_W - math.max(54, width + 12))
                    goal.giver:SetText("")
                    goal:SetHeight(nameHeight + 6)
                    coordY = coordY - nameHeight - 6
                    goal:Show()
                end
            end
        end
    end
    for subIndex = entryKey + 1, #qrows do qrows[subIndex]:Hide() end
    questNote:ClearAllPoints()
    questNote:SetPoint("TOPLEFT", 4, coordY - 6)
    local noteHeight = DungeonRouteWindow.resolveTextHeight(questNote, entryKey == 0 and L.NO_QUESTS or L.Q_NOTE, LIST_CONTENT_W - 8)
    DungeonRouteWindow.finishList(-coordY + 6 + noteHeight + 8)
    questNote:Show()
end

function DungeonRouteWindow.plotNotes(d)
    DungeonRouteWindow.beginList(d, "notes")
    for subIndex = 1, #rowWidgets do rowWidgets[subIndex]:Hide() end
    for subIndex = 1, #qrows do qrows[subIndex]:Hide() end
    questNote:Hide()
    local parts = {}
    for _, nodeEntry in ipairs(d.notes or {}) do parts[#parts + 1] = "• " .. translationHelper(nodeEntry) end
    for _,connection in ipairs(d.routeConnections or {}) do
        parts[#parts + 1] = translationHelper(connection.text)
    end
    local first, other = ns.GetDungeonEntrances(d)
    for _, e in ipairs({ first, other }) do
        local label = d.alternateEntrance and translationHelper(ns.EntranceName(d, e)) or L.LEG_ENTRANCE
        local line = ("|cff4fd96f%s|r %s (%.1f, %.1f)"):format(label, translationHelper(e.zone), e.x, e.y)
        if e.note then line = line .. "\n" .. translationHelper(e.note) end
        parts[#parts + 1] = line
    end
    DungeonRouteWindow.plotLoot(nil)

    local groups = d.trashGroups or {}
    tipText:ClearAllPoints()
    tipText:SetPoint("TOPLEFT", 4, 0)
    local height = DungeonRouteWindow.resolveTextHeight(tipText, #parts > 0 and table.concat(parts, "\n\n") or L.NO_NOTES, LIST_CONTENT_W - 8)
    local coordY = -height - 10
    for entryKey, greenVal in ipairs(groups) do
        local buttonWidget = trashBtns[entryKey]
        if not buttonWidget then
            buttonWidget = DungeonRouteWindow.createStyledButton(listContent, "", LIST_CONTENT_W, nil, function(self)
                unitState.selected = nil
                unitState.selectedQuest = nil
                unitState.cardTrash = (unitState.cardTrash == self.index) and nil or self.index
                ns.RefreshMap()
            end)
            trashBtns[entryKey] = buttonWidget
            buttonWidget:EnableMouseWheel(true)
            buttonWidget:SetScript("OnMouseWheel", DungeonRouteWindow.listWheel)
        end
        buttonWidget.index = entryKey
        buttonWidget:SetText(("%s · %s %d"):format(translationHelper(greenVal.name), L.LOOT, #greenVal.loot))
        buttonWidget:ClearAllPoints()
        buttonWidget:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, coordY)
        buttonWidget:SetAlpha(unitState.cardTrash == entryKey and 1 or 0.85)
        buttonWidget:Show()
        coordY = coordY - 22
    end
    for subIndex = #groups + 1, #trashBtns do trashBtns[subIndex]:Hide() end
    DungeonRouteWindow.finishList(-coordY + 8)
    tipText:Show()
end

-- one line under the map; a partial minimap is named in the footer and in the badge's tooltip
function DungeonRouteWindow.syncOrientationBadge(page)
    local orientation = page and not page.unavailable and page.orientation
    orientationBadge:SetShown(orientation and true or false)
    if not orientation then return end
    orientationBadge.northUp = orientation.mode == "north-up"
    orientationBadge.partial = page.partial
    orientationBadge.supplementalNative = page.supplementalNative
    orientationBadge.text:SetText(orientationBadge.northUp and L.MAP_NORTH_UP or L.MAP_GUIDE_UP)
    orientationBadge:SetWidth(math.ceil(DungeonRouteWindow.getSafeStringWidth(orientationBadge.text, 30)) + 4)
end

function ns.RefreshMap(mapOnly)
    if not containerFrame or not containerFrame:IsShown() then return end
    local d = unitState.viewed
    if not d then return end
    -- Drop a selection left over from another dungeon.
    if unitState.selected and not (d.steps and d.steps[unitState.selected]) then unitState.selected = nil end
    if unitState.cardTrash and not (d.trashGroups and d.trashGroups[unitState.cardTrash]) then unitState.cardTrash = nil end
    if unitState.selectedQuest and not DungeonRouteWindow.questById(d, unitState.selectedQuest) then unitState.selectedQuest = nil end
    local questFocus = unitState.questFocus
    if questFocus then
        if questFocus.d ~= d or questFocus.id ~= unitState.selectedQuest then
            unitState.questFocus = nil
        elseif questFocus.follow and ns.db.listTab == "quest" then
            DungeonRouteWindow.updateTrackedQuest(d, questFocus)
        end
    end
    local nextIndex = ns.ResolveNextIncompleteStep(d)
    local page = DungeonRouteWindow.resolveCurrentPage(d)
    local is3D = ns.Map3D and ns.Map3D.Active(d)

    if not is3D and page and not page.unavailable and (page.tiles or page.grid) and not DungeonRouteWindow.resolveTileSet(page) then
        blizFailed[d.key] = true
        page = DungeonRouteWindow.resolveCurrentPage(d)
    end
    view = DungeonRouteWindow.resolveNavigationView(d, page)
    unitState.shownPage = page and page.key
    -- Set the compass visibility before fitting the legend rows.
    zoomReset:SetShown(nav ~= nil and not is3D)
    if nav then zoomReset:SetText(nav.zoom > 1 and ("%.1f×"):format(nav.zoom) or L.MAP_FIT) end
    if is3D then orientationBadge:Hide() else DungeonRouteWindow.syncOrientationBadge(page) end
    local sig = tostring(d) .. (is3D and "3D" or tostring(page)) .. tostring(ns.db.mapSize) .. tostring(ns.db.showList)
    if containerFrame.layoutSig ~= sig then containerFrame.layoutSig = sig; DungeonRouteWindow.layoutWindowRegions() end
    local sc = DungeonRouteWindow.calculateCanvasScale()
    titleStr:SetText(DungeonRouteWindow.titleText(d))
    if resizeGrip then resizeGrip:SetShown(not ns.db.locked) end
    local away = unitState.current ~= nil and unitState.current ~= d
    currentBtn:SetEnabled(away)
    currentBtn:SetAlpha(away and 1 or 0.45)
    if not mapOnly and ns.db.showList then
        local done, grandTotal = ns.ComputeDungeonProgressCounts(d)
        -- the same gold skull as the map marks and the route list (2026-11-25, user: this one was another skull)
        local gold = SKULL_COLOR["skull-gold"]
        progressText:SetText(("|T%s:12:12:0:0:64:64:0:64:0:64:%d:%d:%d|t %d/%d"):format(SKULL,
            gold[1] * 255, gold[2] * 255, gold[3] * 255, done, grandTotal))
        local tab = ns.db.listTab
        if tab == "quest" then DungeonRouteWindow.plotQuestList(d) elseif tab == "notes" then DungeonRouteWindow.plotNotes(d) else DungeonRouteWindow.plotRouteList(d, nextIndex) end
        tabRoute:SetAlpha((tab ~= "quest" and tab ~= "notes") and 1 or 0.55)
        tabQuest:SetAlpha(tab == "quest" and 1 or 0.55)
        tabNotes:SetAlpha(tab == "notes" and 1 or 0.55)
        if ns.Skin then ns.Skin.Select(tabRoute, tab ~= "quest" and tab ~= "notes") end
        if ns.Skin then ns.Skin.Select(tabQuest, tab == "quest") end
        if ns.Skin then ns.Skin.Select(tabNotes, tab == "notes") end
    end
    -- Window opacity also affects the 3D background, so the 2D surface must be hidden at its parent.
    if is3D and map2DLayer:IsShown() then DungeonRouteWindow.dismissMapLayer() end
    map2DLayer:SetShown(not is3D)
    if not is3D then
        if page then
            if page.unavailable then
                mapTex:Hide()
                DungeonRouteWindow.plotTiles(nil)
                DungeonRouteWindow.dismissMapLayer()
                DungeonRouteWindow.plotFlowLines(d, nil, sc)
            elseif page.flow then
                mapTex:Hide()
                DungeonRouteWindow.plotTiles(nil)
            elseif page.tiles or page.grid or page.img then
                mapTex:Hide()
                DungeonRouteWindow.plotTiles(page, sc)
            else
                DungeonRouteWindow.plotTiles(nil)
                mapTex:SetTexture(MAP_PATH .. page.map)
                mapTex:Show()
            end
            noMapText:SetText(page.unavailable and L.UNAVAILABLE_MINIMAP or L.NO_MAP)
            noMapText:SetShown(page.unavailable or false)
            if not page.unavailable then
                DungeonRouteWindow.plotMasks(page, sc)
                DungeonRouteWindow.plotPath(d, page, sc, nextIndex)
                DungeonRouteWindow.plotMarkers(d, page, nextIndex, sc)
                DungeonRouteWindow.plotFlowLines(d, page, sc)
            end
        else
            mapTex:Hide()
            DungeonRouteWindow.plotTiles(nil)
            noMapText:Show()
            DungeonRouteWindow.dismissMapLayer()
            DungeonRouteWindow.plotFlowLines(d, nil, sc)
        end
        DungeonRouteWindow.plotBannerTitle(d, page, sc)
    end
    DungeonRouteWindow.syncPathButton(d)
    plotFloors(d, page)
    if ns.Map3D then ns.Map3D.Sync(d, nextIndex) end
    if mapOnly then return end

    local parts = {}
    if unitState.edit then parts[#parts + 1] = "|cffff5555EDIT|r" end
    if unitState.current ~= d then parts[#parts + 1] = L.BROWSE_ONLY end
    if unitState.current == d and page and #(DungeonRouteWindow.resolveDungeonFloorGeometry(d).pages or {}) > 1 then
        local floor = DungeonRouteWindow.confirmedFloor(d)
        parts[#parts + 1] = floor and (L.FLOOR_HERE .. " " .. translationHelper(floor.name or floor.key)) or L.FLOOR_UNKNOWN
        local _, target = DungeonRouteWindow.resolveFloorInfo(d)
        local goal = DungeonRouteWindow.resolvePageByKey(DungeonRouteWindow.resolveDungeonFloorGeometry(d), target)
        if goal then parts[#parts + 1] = L.FLOOR_GOAL .. " " .. translationHelper(goal.name or goal.key) end
    end
    if page and page.schematic then parts[#parts + 1] = L.SCHEMATIC end
    if page and page.flow then parts[#parts + 1] = L.FLOW_ONLY end
    if page and page.partial then parts[#parts + 1] = L.PARTIAL_MINIMAP end
    if page and page.approx then parts[#parts + 1] = L.APPROX end
    if page and page.tiles and d.bliz and d.bliz.preview then parts[#parts + 1] = L.PREVIEW_MAP end
    footerRegion:SetText(table.concat(parts, " · "))
    plotCard(d)
    DungeonRouteWindow.syncMenu()
end

function ns.ApplyAlpha()
    if not containerFrame then return end
    local a = ns.db.alpha
    if unitState.inCombat and ns.db.combatFade then a = math.min(a, ns.db.combatAlpha) end
    containerFrame:SetAlpha(a)
end

function ns.RebuildMap()
    if not containerFrame then return end
    containerFrame.layoutSig = nil
    DungeonRouteWindow.layoutWindowRegions()
    ns.RefreshMap()
end

function ns.SetMapStyle(style)
    ns.db.mapStyle = "blizzard" 
    for entryKey in pairs(blizFailed) do blizFailed[entryKey] = nil end
    for _, d in ipairs(ns.Dungeons) do
        for _, p in ipairs(d.bliz and d.bliz.pages or {}) do p.set = nil end
    end
    ns.Print(L.MAP_BLIZ)
    ns.RebuildMap()
end

local wingPicker
function ns.ShowWingPicker(candidates)
    if containerFrame then containerFrame:Hide() end
    if not wingPicker then
        wingPicker = CreateFrame("Frame", "EzWoW_DungeonRouteGuideWingPicker", UIParent, "BackdropTemplate")
        DungeonRouteWindow.applyPanelBackdrop(wingPicker, 0.97)
        wingPicker:SetPoint("CENTER")
        wingPicker:EnableMouse(true)   -- a click on the drawn box stays on it
        ns.UIKit:ElevateModal(wingPicker, 240)
        wingPicker:SetSize(330, 90 + #candidates * 28)
        wingPicker.heading = wingPicker:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        wingPicker.heading:SetPoint("TOP", 0, -14)
        wingPicker.note = wingPicker:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        wingPicker.note:SetPoint("BOTTOM", 0, 14)
        wingPicker.buttons = {}
        local close = DungeonRouteWindow.createStyledButton(wingPicker, "X", 20, nil, function() wingPicker:Hide() end)
        close:SetPoint("TOPRIGHT", -6, -6)
    end
    wingPicker.heading:SetText(L.WING_TITLE)
    wingPicker.note:SetText(L.WING_WAIT)
    wingPicker:SetHeight(90 + #candidates * 28)
    for index, d in ipairs(candidates) do
        local buttonWidget = wingPicker.buttons[index]
        if not buttonWidget then
            buttonWidget = DungeonRouteWindow.createStyledButton(wingPicker, "", 306)
            buttonWidget:SetPoint("TOPLEFT", 12, -44 - (index - 1) * 28)
            buttonWidget:SetScript("OnClick", function(self) ns.SelectDungeon(self.dungeon) end)
            wingPicker.buttons[index] = buttonWidget
        end
        buttonWidget.dungeon = d; buttonWidget:SetText(translationHelper(d.name)); buttonWidget:Show()
    end
    for index = #candidates + 1, #wingPicker.buttons do wingPicker.buttons[index]:Hide() end
    wingPicker:Show()
end

function ns.HideWingPicker()
    if wingPicker then wingPicker:Hide() end
end

function ns.ShowMap(d, auto)
    if unitState.detectionPending and not unitState.current then
        ns.ShowWingPicker(unitState.detectionPending)
        return
    end
    if not containerFrame then DungeonRouteWindow.createPrimaryWidget() end
    local target = d or unitState.viewed or unitState.current or (ns.SuggestDungeon and ns.SuggestDungeon()) or ns.Dungeons[1]
    if target ~= unitState.viewed then
        unitState.selected, unitState.cardTrash, unitState.selectedQuest = nil, nil, nil
        unitState.page, unitState.pageManual = nil, false
    end
    unitState.viewed = target
    containerFrame.autoShown = auto and true or false
    containerFrame:Show()
    ns.RefreshMap()
end

function ns.HideMapIfAuto()
    if containerFrame and containerFrame:IsShown() and containerFrame.autoShown then containerFrame:Hide() end
end

function ns.ToggleMap()
    if containerFrame and containerFrame:IsShown() then containerFrame:Hide() else ns.ShowMap(unitState.current or unitState.viewed) end
end

function ns.CycleViewedDungeonRoute(dir)
    local all = ns.Dungeons
    local entryIndex = 1
    for entryKey, d in ipairs(all) do if d == unitState.viewed then entryIndex = entryKey end end
    entryIndex = (entryIndex - 1 + dir) % #all + 1
    unitState.viewed = all[entryIndex]
    unitState.selected, unitState.cardTrash, unitState.selectedQuest = nil, nil, nil
    unitState.page, unitState.pageManual = nil, false
    ns.RefreshMap()
end

-----------------------------------------------------------------------------
-- Set Edit Mode
-----------------------------------------------------------------------------
function ns.SetEditMode(on)
    unitState.edit = on and true or false
    if on and (not containerFrame or not containerFrame:IsShown()) then ns.ShowMap(unitState.viewed or unitState.current) end
    ns.Print(unitState.edit and L.EDIT_ON or L.EDIT_OFF)
    ns.RefreshMap()
end

function ns.HandleRouteCanvasEditClick(button)
    if not unitState.edit then return end
    local d = unitState.viewed
    local index = unitState.selected or ns.ResolveNextIncompleteStep(d)
    if not d or not index then return end
    local step = d.steps[index]
    local cxVal, cyVal = GetCursorPosition()
    local stateFlag = canvasFrame:GetEffectiveScale()
    local sc = DungeonRouteWindow.calculateCanvasScale()
    local coordX = math.floor((cxVal / stateFlag - canvasFrame:GetLeft()) / sc + view[1] + 0.5)
    local coordY = math.floor((canvasFrame:GetTop() - cyVal / stateFlag) / sc + view[2] + 0.5)
    if not (d.pages and #d.pages > 0) and not DungeonRouteWindow.useBliz(d) then return end   
    local field = DungeonRouteWindow.useBliz(d) and "bpos" or "pos"
    if button == "RightButton" then
        local recordEntry = ns.GetDungeonManualRouteEdits(d, step)
        if recordEntry then recordEntry[field] = nil end
        ns.Print(L.EDIT_CLEAR:format(translationHelper(step.name)))
    else
        ns.GetDungeonManualRouteEdits(d, step, true)[field] = { coordX, coordY }
        ns.Print(L.EDIT_MARK:format(translationHelper(step.name), coordX, coordY))
    end
    ns.RefreshMap()
end

ns.ApplyFrameBackdrop = DungeonRouteWindow.applyPanelBackdrop
ns.CreateStyledButton = DungeonRouteWindow.createStyledButton
ns.SavePosition = DungeonRouteWindow.persistPosition
ns.Layout = DungeonRouteWindow.layoutWindowRegions
ns.GetMapFrame = function() return containerFrame end
ns.GetEditBtn = function() return editBtn end

-----------------------------------------------------------------------------
-- Module Class Exports
-----------------------------------------------------------------------------
DungeonRouteWindow.ResolveFloorEncounterWidgets = ns.ResolveFloorEncounterWidgets
DungeonRouteWindow.ApplyFrameBackdrop = ns.ApplyFrameBackdrop
DungeonRouteWindow.CreateStyledButton = ns.CreateStyledButton
DungeonRouteWindow.CycleViewedDungeonRoute = ns.CycleViewedDungeonRoute
DungeonRouteWindow.HandleRouteCanvasEditClick = ns.HandleRouteCanvasEditClick
DungeonRouteWindow.ProjectStepToCanvasGeometry = ns.ProjectStepToCanvasGeometry
