local _, ns = ...
local L = ns.L
local frame = CreateFrame("Frame")
local segmentStart, inWorld
local waiting = {}

-- Build matchers from the client's own strings. Numbered fields may change
-- order in translation (e.g. a stack count before the item link).
local function patternFor(format)
    local order, parts, at = {}, {}, 1
    local function literal(s)
        return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
    end
    while true do
        local first, last, index, kind = format:find("%%(%d*)%$?([sd])", at)
        if not first then
            parts[#parts + 1] = literal(format:sub(at))
            break
        end
        parts[#parts + 1] = literal(format:sub(at, first - 1))
        parts[#parts + 1] = kind == "d" and "(%d+)" or "(.-)"
        order[#order + 1] = tonumber(index) or (#order + 1)
        at = last + 1
    end
    return table.concat(parts), order
end

local function formats(keys)
    local list = {}
    local function add(format)
        -- Korean particles depend on the last sound of the inserted word.
        local first, last, a, b = format:find("|[123]([^;]*);([^;]*);")
        if first then
            local prefix, suffix = format:sub(1, first - 1), format:sub(last + 1)
            add(prefix .. a .. suffix)
            add(prefix .. b .. suffix)
            return
        end
        local pattern, order = patternFor(format)
        list[#list + 1] = { pattern = "^" .. pattern .. "$", first = order[1] }
    end
    for _, key in ipairs(keys) do
        if type(_G[key]) == "string" then add(_G[key]) end
    end
    return list
end

local itemFormats, moneyFormats, coins
local function prepareFormats()
    itemFormats = formats({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE",
        "LOOT_ITEM_SELF", "LOOT_ITEM_BONUS_ROLL_SELF" })
    moneyFormats = formats({ "YOU_LOOT_MONEY_GUILD", "LOOT_MONEY_SPLIT_GUILD", "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT" })
    coins = {}
    for key, value in pairs({ GOLD_AMOUNT = 10000, SILVER_AMOUNT = 100, COPPER_AMOUNT = 1 }) do
        local patterns = {}
        local format = _G[key]
        if format then
            local forms = format:match("|4([^;]+);")
            if forms then
                for word in forms:gmatch("[^:]+") do
                    patterns[#patterns + 1] = patternFor((format:gsub("|4[^;]+;", function() return word end)))
                end
            else
                patterns[#patterns + 1] = patternFor(format)
            end
        end
        if _G[key .. "_TEXTURE"] then patterns[#patterns + 1] = patternFor(_G[key .. "_TEXTURE"]) end
        coins[#coins + 1] = { patterns = patterns, value = value }
    end
end

local function fields(list, message)
    for _, entry in ipairs(list) do
        local a, b = message:match(entry.pattern)
        if a then
            if entry.first == 2 then return b, a end
            return a, b
        end
    end
end

local function lootMoney(run, message)
    local personal = fields(moneyFormats, message)
    if not personal then return end
    for _, coin in ipairs(coins) do
        for _, pattern in ipairs(coin.patterns) do
            local digits = personal:match(pattern)
            local amount = tonumber(digits)
            if amount then
                run.cash = run.cash + amount * coin.value
                break
            end
        end
    end
end

local function lootItem(run, message)
    local link, count = fields(itemFormats, message)
    if not link then return end
    local item = link:match("|H(item:[^|]+)|h")
    if not item then
        local name = link:match("^%[(.-)%]$")
        local id = name and ns.UnwrapSafeValue(C_Item and C_Item.GetItemInfoInstant, name)
        if not ns.CoerceSafeNumber(id) then return end
        item = "item:" .. id
    end
    run.items[item] = (run.items[item] or 0) + (tonumber(count) or 1)
    ns.RequestItem(tonumber(item:match("^item:(%d+)")))
end

local function auctionValue(id)
    local recipes = _G.EzWoW_ProfessionRecipes
    local prices = recipes and recipes.Leveling and recipes.Leveling.Prices
    local value = ns.CoerceSafeNumber(ns.UnwrapSafeValue(prices and prices.Auction, id, true))
    if value and value > 0 then return value end
    local bags = _G.EzWoW_Bags
    local row = ns.UnwrapSafeValue(bags and bags.Price, id)
    local bagPrice = row and tonumber(row.unit)
    if bagPrice and bagPrice > 0 then return bagPrice end
    local tip = _G.EzWoW_TooltipDB
    if not (tip and tip.auctionPrices) then return end
    local unit = tonumber(tip.auctionPrices[id] or tip.auctionPrices[tostring(id)])
    if not unit or unit <= 0 then return end
    local scope = tip.EzWoWBagsPriceScopes and tip.EzWoWBagsPriceScopes[id]
    if scope then
        local market = bags and bags.market or ((GetRealmName() or "") .. ":" .. (UnitFactionGroup("player") or "Unknown"))
        local stamp = tip.auctionTimes and (tip.auctionTimes[id] or tip.auctionTimes[tostring(id)])
        if scope.market ~= market and scope.unit == unit and scope.time == stamp then return end
    end
    return unit
end

local function readDetail(item, count)
    local name, _, quality, _, _, _, _, _, _, _, sell, _, _, bind =
        ns.UnwrapSafeValue((C_Item and C_Item.GetItemInfo) or GetItemInfo, item)
    quality, sell, bind = ns.CoerceSafeNumber(quality), ns.CoerceSafeNumber(sell), ns.CoerceSafeNumber(bind)
    local detail = { item = item, count = count, name = ns.CoerceSafeString(name) }
    if not quality or (quality >= 2 and (not sell or (quality >= 3 and not bind))) then return detail end
    if quality == 2 or quality == 3 or (quality > 3 and bind == 2) then
        detail.vendor = sell
        detail.boe = quality >= 3 and bind == 2
        return detail
    end
end

local function appraise(run, pendingIDs)
    local t = { vendor = 0, quotedVendor = 0, auction = 0, quoted = 0, fallback = 0, fallbackVendor = 0, unknown = 0, details = {} }
    run.exitQuotes = run.exitQuotes or {}
    for item, count in pairs(run.items) do
        local id = tonumber(item:match("^item:(%d+)"))
        local detail = readDetail(item, count)
        if detail then t.details[#t.details + 1] = detail end
        if detail and (not detail.vendor or detail.boe) and run.exitQuotes[id] == nil then
            run.exitQuotes[id] = auctionValue(id) or false
        end
        if detail and not detail.vendor then
            if pendingIDs and id then pendingIDs[id] = true end
            ns.RequestItem(id)
            t.unknown = t.unknown + count
            detail.exitQuote = run.exitQuotes[id] or nil
        elseif detail then
            local vendor = detail.vendor * count
            t.vendor = t.vendor + vendor
            if detail.boe then
                local unit = run.exitQuotes[id] or nil
                detail.auction = unit
                if unit then
                    t.quoted = t.quoted + count
                    t.auction = t.auction + unit * count
                    t.quotedVendor = t.quotedVendor + vendor
                else
                    t.fallback = t.fallback + count
                    t.fallbackVendor = t.fallbackVendor + vendor
                end
            end
        end
    end
    return t
end

local function money(copper)
    local value = math.floor(copper + 0.5)
    return ns.UnwrapSafeValue((C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString, value)
        or ("%dg %ds %dc"):format(math.floor(value / 10000), math.floor(value / 100) % 100, value % 100)
end

ns.EarningsMoney = money

local function detailOrder(a, b)
    if a.name ~= b.name then return (a.name or "") < (b.name or "") end
    return a.item < b.item
end

local missingIDs = {}
local function indexMissing()
    wipe(missingIDs)
    for _, entry in ipairs(ns.char.earningsHistory or {}) do
        if (entry.unknown or 0) > 0 then
            for _, detail in ipairs(entry.details) do
                if not detail.vendor then
                    local id = tonumber(detail.item:match("^item:(%d+)"))
                    if id then missingIDs[id] = true end
                end
            end
        end
    end
end

local function restorePrices(id)
    if not missingIDs[id] then return end
    missingIDs[id] = nil
    local changed = false
    for _, entry in ipairs(ns.char.earningsHistory or {}) do
        if (entry.unknown or 0) > 0 then
            local updated = false
            for i = #entry.details, 1, -1 do
                local old = entry.details[i]
                if not old.vendor and tonumber(old.item:match("^item:(%d+)")) == id then
                    local detail = readDetail(old.item, old.count)
                    if detail and not detail.vendor then
                        missingIDs[id] = true
                    else
                        if detail then
                            detail.auction = detail.boe and old.exitQuote or nil
                            entry.details[i] = detail
                            entry.vendor = entry.vendor + detail.vendor * detail.count
                            entry.auction = (entry.auction or 0) + (detail.auction or 0) * detail.count
                            entry.total = entry.total + (entry.useAuction and detail.auction or detail.vendor) * detail.count
                        else table.remove(entry.details, i) end
                        entry.unknown = entry.unknown - old.count
                        updated = true
                    end
                end
            end
            if updated then
                entry.hourly = entry.total * 3600 / math.max(1, entry.seconds)
                table.sort(entry.details, detailOrder)
                changed = true
            end
        end
    end
    if changed and ns.RefreshEarningsHistory then ns.RefreshEarningsHistory() end
end

local function resumeMissing()
    indexMissing()
    -- Reconcile already-cached data too. A cache hit need not produce another event.
    local ids = {}
    for id in pairs(missingIDs) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        restorePrices(id)
        if missingIDs[id] then ns.RequestItem(id) end
    end
end

local function report(run, t)
    local seconds = math.max(1, math.floor(run.elapsed))
    local total = run.cash + t.vendor
    if run.useAuction then total = total + t.auction - t.quotedVendor end
    local lines = {
        L.SETTLEMENT_TITLE:format(run.name, math.floor(seconds / 60), seconds % 60),
        L.SETTLEMENT_LOOT:format(money(run.cash), money(t.vendor)),
    }
    if t.quoted > 0 then lines[#lines + 1] = L.SETTLEMENT_QUOTES:format(money(t.auction), money(t.quotedVendor)) end
    if t.fallback > 0 then lines[#lines + 1] = L.SETTLEMENT_FALLBACK:format(t.fallback, money(t.fallbackVendor)) end
    if t.unknown > 0 then lines[#lines + 1] = L.SETTLEMENT_UNKNOWN:format(t.unknown) end
    lines[#lines + 1] = L.SETTLEMENT_TOTAL:format(money(total), money(total * 3600 / seconds),
        run.useAuction and L.SETTLEMENT_AUCTION or L.SETTLEMENT_VENDOR)
    -- Freeze unit prices and the chosen basis at settlement, even if a later scan changes.
    table.sort(t.details, detailOrder)
    local history = ns.char.earningsHistory or {}
    ns.char.earningsHistory = history
    local entry = { number = run.number or 0, ended = run.ended, name = run.name, mapID = run.mapID, seconds = seconds,
        cash = run.cash, vendor = t.vendor, auction = t.auction, total = total, hourly = total * 3600 / seconds,
        useAuction = run.useAuction, details = t.details, unknown = t.unknown }
    local index = 1
    while history[index] and history[index].number > entry.number do index = index + 1 end
    table.insert(history, index, entry)
    if #history > 10 then table.remove(history) end
    indexMissing()
    if ns.RefreshEarningsHistory then ns.RefreshEarningsHistory() end
    ns.Print(table.concat(lines, "\n"))
end

local function publish(run, t)
    local pending = ns.char.earningsPending
    if pending then
        for i, other in ipairs(pending) do
            if other == run then table.remove(pending, i); break end
        end
        if #pending == 0 then ns.char.earningsPending = nil end
    end
    waiting[run] = nil
    report(run, t)
end

local function finish(run)
    if waiting[run] then return end
    local pendingIDs = {}
    local t = appraise(run, pendingIDs)
    if t.unknown == 0 or not (C_Timer and C_Timer.After) then publish(run, t); return end
    waiting[run] = pendingIDs
    C_Timer.After(5, function()
        if waiting[run] then publish(run, appraise(run)) end
    end)
end

local function pause()
    if segmentStart and ns.char and ns.char.earningsRun then
        local run = ns.char.earningsRun
        run.elapsed = run.elapsed + math.max(0, GetTime() - segmentStart)
    end
    segmentStart = nil
end

local function location()
    if not inWorld or not ns.db or not ns.db.dungeonSettlement then return end
    local name, kind, mapID = ns.InstanceInfo()
    if not kind or (kind == "party" and (not name or not mapID)) then return end
    local run = ns.char.earningsRun
    if run and (kind ~= "party" or mapID ~= run.mapID) then
        pause()
        -- A corpse run can take the player outside the instance temporarily.
        if kind ~= "party" and ns.IsTruthySafeValue(ns.UnwrapSafeValue(UnitIsDeadOrGhost, "player")) then return end
        ns.char.earningsRun = nil
        run.useAuction = ns.db.settlementAuction
        ns.char.earningsSequence = (ns.char.earningsSequence or 0) + 1
        run.number, run.ended = ns.char.earningsSequence, time and time()
        local pending = ns.char.earningsPending or {}
        ns.char.earningsPending = pending
        pending[#pending + 1] = run
        finish(run)
        run = nil
    end
    if kind == "party" then
        if not run then
            ns.char.earningsRun = { name = name, mapID = mapID, elapsed = 0, cash = 0, items = {} }
        end
        segmentStart = segmentStart or GetTime()
    end
end

function ns.SetDungeonSettlementEnabled(enabled)
    ns.db.dungeonSettlement = enabled
    if enabled then resumeMissing(); location() else
        ns.char.earningsRun, ns.char.earningsPending = nil, nil
        segmentStart = nil
        wipe(waiting)
        wipe(missingIDs)
    end
end

for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_UNGHOST", "PLAYER_ALIVE", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED" }) do
    pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, message)
    if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
        pause()
        inWorld = false
    elseif event == "PLAYER_ENTERING_WORLD" then
        inWorld = true
        if not itemFormats then prepareFormats() end
        if ns.db then
            if ns.db.dungeonSettlement then
                resumeMissing()
                local pending = ns.char.earningsPending
                if pending then
                    for i = #pending, 1, -1 do finish(pending[i]) end
                end
            else
                ns.char.earningsRun, ns.char.earningsPending = nil, nil
            end
        end
        location()
        if C_Timer and C_Timer.After then C_Timer.After(0.5, location) end
    elseif event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_MONEY" then
        local run = ns.char and ns.char.earningsRun
        message = ns.CoerceSafeString(message)
        if segmentStart and run and message then
            if event == "CHAT_MSG_LOOT" then lootItem(run, message) else lootMoney(run, message) end
        end
    elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
        if not (ns.db and ns.db.dungeonSettlement) then return end
        local id = ns.CoerceSafeNumber(message)
        if not id then return end
        restorePrices(id)
        -- Item events are global. Only reprice a run after its missing IDs have all
        -- answered. A partial result puts the unresolved IDs back until the timeout.
        for run, pendingIDs in pairs(waiting) do
            if pendingIDs[id] then
                pendingIDs[id] = nil
                if not next(pendingIDs) then
                    local t = appraise(run, pendingIDs)
                    if t.unknown == 0 then publish(run, t) end
                end
            end
        end
    else
        location()
    end
end)
