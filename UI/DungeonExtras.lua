local _, ns = ...
local L, W = ns.L, ns.DungeonRouteWindow
local money = ns.EarningsMoney

-- The list contains at most ten runs. Details for the selected run share one scroll frame.
local history, selected
local selectedDungeonOnly = false
local columns = { { 9, 90 }, { 103, 182 }, { 289, 60 }, { 353, 112 }, { 470, 119 }, { 596, 118 } }
local function makeCells(parent, font)
    local result = {}
    for i, col in ipairs(columns) do
        local text = parent:CreateFontString(nil, "OVERLAY", font)
        text:SetPoint("LEFT", parent, "LEFT", col[1], 0)
        text:SetWidth(col[2])
        text:SetJustifyH(i <= 2 and "LEFT" or "RIGHT")
        text:SetWordWrap(false)
        result[i] = text
    end
    return result
end
local function historySummary(runs, dungeon)
    local count, seconds, cash, total = 0, 0, 0, 0
    local partial = ""
    for _, run in ipairs(runs) do
        local sameDungeon = not dungeon or (run.mapID and dungeon.mapID and run.mapID == dungeon.mapID)
            or ((not run.mapID or not dungeon.mapID) and run.name == dungeon.name)
        if sameDungeon then
            count, seconds = count + 1, seconds + run.seconds
            cash, total = cash + run.cash, total + run.total
            if (run.unknown or 0) > 0 then partial = "≈" end
        end
    end
    if count == 0 then return "" end
    return L.HISTORY_SUMMARY:format(count, math.floor(seconds / 3600), math.floor(seconds / 60) % 60,
        seconds % 60, money(cash), partial .. money(total), partial .. money(total * 3600 / math.max(1, seconds)))
end
local function refreshHistory()
    if not history or not history:IsShown() then return end
    local runs = ns.char.earningsHistory or {}
    local active = runs[1]
    for i, button in ipairs(history.rows) do
        local run = runs[i]
        button.run = run
        if run then
            if run == selected then active = run end
            local stamp = run.ended and date("%m/%d %H:%M", run.ended) or ""
            local cells = button.cells
            cells[1]:SetText(stamp)
            cells[2]:SetText(run.name)
            cells[3]:SetText(("%d:%02d"):format(math.floor(run.seconds / 60), run.seconds % 60))
            cells[4]:SetText(money(run.cash))
            local partial = (run.unknown or 0) > 0 and "≈" or ""
            cells[5]:SetText(partial .. money(run.total))
            cells[6]:SetText(partial .. money(run.hourly))
            button:Show()
        else button:Hide() end
    end
    selected = active
    history.scope:SetText(selectedDungeonOnly and L.HISTORY_DUNGEON or L.HISTORY_ALL)
    history.summary:SetText(historySummary(runs, selectedDungeonOnly and active))
    for _, button in ipairs(history.rows) do
        if active and button.run == active then button:LockHighlight() else button:UnlockHighlight() end
    end
    history.title:SetText(L.EARNINGS_HISTORY)
    local i = 1
    for label in L.HISTORY_COLUMNS:gmatch("[^|]+") do
        history.columns[i]:SetText(label)
        i = i + 1
    end
    local lines = {}
    if active then
        lines[1] = L.SETTLEMENT_TITLE:format(active.name, math.floor(active.seconds / 60), active.seconds % 60)
        lines[2] = L.SETTLEMENT_LOOT:format(money(active.cash), money(active.vendor))
        lines[3] = L.SETTLEMENT_TOTAL:format(money(active.total), money(active.hourly),
            active.useAuction and L.SETTLEMENT_AUCTION or L.SETTLEMENT_VENDOR)
        for _, item in ipairs(active.details) do
            local label = item.name or ns.CoerceSafeString(ns.UnwrapSafeValue((C_Item and C_Item.GetItemInfo) or GetItemInfo, item.item)) or item.item
            lines[#lines + 1] = "\n|cffffcf68" .. label .. " ×" .. item.count .. "|r"
            if item.vendor then
                local quote = item.auction and money(item.auction) or "—"
                local unit = active.useAuction and item.auction or item.vendor
                lines[#lines + 1] = L.HISTORY_PRICES:format(money(item.vendor), quote)
                local basis = active.useAuction and item.auction and L.SETTLEMENT_AUCTION or L.SETTLEMENT_VENDOR
                lines[#lines + 1] = basis .. " · " .. money(unit * item.count)
            else
                lines[#lines + 1] = L.SETTLEMENT_UNKNOWN:format(item.count)
            end
        end
    else lines[1] = L.HISTORY_EMPTY end
    history.body:SetText(table.concat(lines, "\n"))
    history.content:SetHeight(math.max(1, history.body:GetStringHeight() + 16))
end
ns.RefreshEarningsHistory = refreshHistory

function ns.ShowEarningsHistory()
    if not history then
        local f = CreateFrame("Frame", "EzWoWDungeonEarningsHistory", UIParent, "BackdropTemplate")
        history = f
        f:SetSize(752, 540)
        f:SetPoint("CENTER")
        f:SetClampedToScreen(true)
        if ns.GamePad then ns.GamePad.KeepOnScreen(f) end
        ns.ApplyFrameBackdrop(f, 0.97)
        ns.UIKit:ElevateModal(f, 270)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        f.title:SetPoint("TOPLEFT", 16, -14)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT")
        close:SetScript("OnClick", function() f:Hide() end)
        f.scope = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        f.scope:SetSize(188, 22)
        f.scope:SetPoint("TOPRIGHT", -36, -8)
        f.scope:SetScript("OnClick", function()
            selectedDungeonOnly = not selectedDungeonOnly
            refreshHistory()
        end)
        local header = CreateFrame("Frame", nil, f)
        header:SetPoint("TOPLEFT", 12, -38)
        header:SetSize(726, 19)
        f.columns = makeCells(header, "GameFontNormalSmall")
        f.rows = {}
        for i = 1, 10 do
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(726, 22)
            b:SetPoint("TOPLEFT", 12, -61 - (i - 1) * 24)
            b.cells = makeCells(b, "GameFontHighlightSmall")
            b:SetScript("OnClick", function(self)
                selected = self.run
                f.scroll:SetVerticalScroll(0)
                refreshHistory()
            end)
            f.rows[i] = b
        end
        f.summary = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        f.summary:SetPoint("TOPLEFT", 21, -306)
        f.summary:SetWidth(706)
        f.summary:SetJustifyH("LEFT")
        f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        f.scroll:SetPoint("TOPLEFT", 21, -342)
        f.scroll:SetPoint("BOTTOMRIGHT", -34, 14)
        f.content = CreateFrame("Frame", nil, f.scroll)
        f.content:SetSize(688, 1)
        f.body = f.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        f.body:SetPoint("TOPLEFT", 2, -3)
        f.body:SetWidth(680)
        f.body:SetJustifyH("LEFT")
        f.body:SetSpacing(3)
        f.scroll:SetScrollChild(f.content)
        if UISpecialFrames then table.insert(UISpecialFrames, "EzWoWDungeonEarningsHistory") end
    end
    selected = nil
    history:Show()
    history:Raise()
    history.scroll:SetVerticalScroll(0)
    refreshHistory()
end

local field
local function createField()
    local f = CreateFrame("Frame", nil, UIParent)
    field = f
    f:SetFrameStrata("LOW")
    f:SetClampedToScreen(true)
    local pos = ns.db.frames.fieldMap
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else f:SetPoint("RIGHT", UIParent, "RIGHT", -40, 65) end
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if ns.fieldMapEdit then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.frames.fieldMap = { p, rp, x, y }
    end)
    f:SetScript("OnMouseWheel", function(_, delta)
        if not ns.fieldMapEdit then return end
        if IsShiftKeyDown() then
            ns.db.fieldOpacity = math.max(0.2, math.min(1, (ns.db.fieldOpacity or 0.62) + delta * 0.05))
        else ns.db.fieldSize = math.max(140, math.min(420, (ns.db.fieldSize or 230) + delta * 12)) end
        ns.RefreshFieldMap()
    end)
    f:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    f.tiles, f.labels = {}, {}
    f.probe = f:CreateTexture(nil, "BACKGROUND")
    f.probe:Hide()
    f.caption = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.caption:SetPoint("BOTTOM", f, "TOP", 0, 2)
    f.objective = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.objective:SetPoint("TOP", f, "BOTTOM", 0, -2)
    f.entrance = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.goal = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    return f
end

local function onFieldMap(pos, view)
    return pos and pos[1] >= view[1] and pos[1] <= view[1] + view[3]
        and pos[2] >= view[2] and pos[2] <= view[2] + view[4]
end

local function placeFieldMark(mark, f, pos, view, scale, text)
    mark:ClearAllPoints()
    mark:SetPoint("CENTER", f, "TOPLEFT", (pos[1] - view[1]) * scale, -(pos[2] - view[2]) * scale)
    mark:SetText(text)
    mark:Show()
end

function ns.RefreshFieldMap()
    local d = ns.state.current
    if not (ns.db and ns.db.fieldMap) or not d or not d.bliz then
        if field then field:Hide() end
        return
    end
    local geo = W.resolveDungeonFloorGeometry(d)
    local here = W.confirmedFloor(d)
    local page = here or (geo.all and W.resolvePageByKey(geo, geo.all.key)) or (geo.pages and geo.pages[1])
    if not page or not (page.grid or page.img or page.tiles) then
        if field then field:Hide() end
        return
    end
    local f = field or createField()
    local v, size = W.viewOf(page), ns.db.fieldSize or 230
    local scale = size / math.max(v[3], v[4])
    f:SetSize(v[3] * scale, v[4] * scale)
    f:SetAlpha(ns.db.fieldOpacity or 0.62)
    if f.page ~= page or f.size ~= size then
        local set = W.resolveTileSet(page, f.probe)
        if not set then f:Hide(); return end
        W.drawTileLayer(page, set, v, scale, f, f, f.tiles)
        f.page, f.size = page, size
    end
    local title = ns.GetLocalizedText(d.name)
    if #geo.pages > 1 then
        title = title .. " · " .. (here and (L.FLOOR_HERE .. " " .. ns.GetLocalizedText(here.name or here.key)) or L.FLOOR_UNKNOWN)
    end
    f.caption:SetText(title)
    local entrance = geo.start and W.entranceOn(geo, page.key)
    if onFieldMap(entrance, v) then
        placeFieldMark(f.entrance, f, entrance, v, scale, "|cff80e6ad" .. L.LEG_ENTRANCE .. "|r")
    else f.entrance:Hide() end
    local nextIndex = ns.ResolveNextIncompleteStep and ns.ResolveNextIncompleteStep(d)
    local nextStep = d.steps[nextIndex]
    f.goal:Hide()
    if nextStep then
        local key, pos = W.stepOn(d, nextIndex, page.key)
        local objective = L.NEXT .. " · " .. (ns.GetLocalizedText(nextStep.name) or nextStep.id or L.TARGET)
        if key == page.key and onFieldMap(pos, v) then
            if nextStep.kind ~= "boss" then placeFieldMark(f.goal, f, pos, v, scale, "|cffffcf68→|r") end
        elseif key and key ~= page.key then
            local floor = W.resolvePageByKey(geo, key)
            if floor then objective = objective .. " (" .. ns.GetLocalizedText(floor.name or floor.key) .. ")" end
        end
        f.objective:SetWidth(math.max(140, size))
        f.objective:SetText(objective)
        f.objective:Show()
    else f.objective:Hide() end
    local n = 0
    for i, step in ipairs(d.steps) do
        if step.kind == "boss" then
            local key, pos = W.stepOn(d, i, page.key)
            if key == page.key and onFieldMap(pos, v) then
                n = n + 1
                local mark = f.labels[n] or f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                f.labels[n] = mark
                local progress = ns.BossMembers(d, i)
                local number = ns.ResolveBossEncounterOrderIndex(d, i)
                local label = ns.IsRouteStepCompleted(d, i) and "|cff80db89✓|r" or progress or tostring(number or "•")
                if i == nextIndex then label = "|cffffcf68→|r" .. label end
                placeFieldMark(mark, f, pos, v, scale, label)
            end
        end
    end
    for i = n + 1, #f.labels do f.labels[i]:Hide() end
    f:EnableMouse(ns.fieldMapEdit == true)
    f:EnableMouseWheel(ns.fieldMapEdit == true)
    f:Show()
end
