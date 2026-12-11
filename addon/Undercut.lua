-- Coin Guardian: optional safe price prefilling. NEVER posts auctions.
-- WoW Forever 1.60.1: commodity/unit-price and item/buyout are both per item.
local _, CG = ...
CG.Undercut = {}
local U = CG.Undercut
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local LIMIT = 99999999  -- max configurable offset: 9999g 99s 99c

local function copper(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge and n == floor(n)
end

function U.NormalizeAmount(n)
    n = tonumber(n) or 0
    if n ~= n or n == math.huge or n == -math.huge then n = 0 end
    return max(0, min(LIMIT, floor(n + 0.5)))
end

function U.FromCoins(g, s, c)
    local gold = tonumber(g) or 0
    local silver = tonumber(s) or 0
    local coin = tonumber(c) or 0
    if gold < 0 or silver < 0 or coin < 0 or silver >= 100 or coin >= 100
        or gold ~= floor(gold) or silver ~= floor(silver) or coin ~= floor(coin) then
        return nil
    end
    return U.NormalizeAmount(gold * 10000 + silver * 100 + coin)
end

function U.ToCoins(amount)
    local n = U.NormalizeAmount(amount)
    return floor(n / 10000), floor((n % 10000) / 100), n % 100
end

function U.InitDatabase()
    if not CG.db then return end
    if CG.db.autoUndercutEnabled == nil then CG.db.autoUndercutEnabled = false end
    if CG.db.undercutAmount == nil then CG.db.undercutAmount = 100 end -- 1 silver
    CG.db.undercutAmount = U.NormalizeAmount(CG.db.undercutAmount)
    -- One-time migration from the 313px expanded Sell footer.
    -- Old users now start compact; newer selections persist across reloads.
    if CG.db.compactLayoutVersion ~= 1 then
        CG.db.panelMode = "compact"
        CG.db.compactLayoutVersion = 1
    elseif CG.db.panelMode ~= "compact" and CG.db.panelMode ~= "details"
        and CG.db.panelMode ~= "undercut" then
        CG.db.panelMode = "compact"
    end
end

local function safe(method, ...)
    if type(method) ~= "function" then return nil end
    local ok, result = pcall(method, ...)
    if ok then return result end
    return nil
end

local function selectedForm(context)
    local house = _G.AuctionHouseFrame
    if not house or not context then return nil end
    return context.isCommodity and house.CommoditiesSellFrame or house.ItemSellFrame
end

-- Only consume the CURRENT native Sell results. No unverified cache or fabricated market prices.
function U.GetMarketPrice(context)
    local frame = selectedForm(context)
    if not frame or not context or not context.item then return nil, "Choose an item." end
    if context.isCommodity then
        local id = C_Item and safe(C_Item.GetItemID, context.item)
        if not id or not C_AuctionHouse then return nil, "Waiting for commodity data." end
        local result = safe(C_AuctionHouse.GetCommoditySearchResultInfo, id, 1)
        local price = result and result.unitPrice
        if copper(price) and price > 0 then return price, "commodity" end
        return nil, "No live commodity listing found."
    end
    local best = safe(frame.GetBestEntry, frame)
    -- Blizzard's GetBestEntry handles normal item-level matching and its
    -- special rules for uncommon gear/pets. Ignore virtual/no-buyout entries.
    local price = best and best.buyoutAmount
    if copper(price) and price > 0 then return price, "item" end
    return nil, "No comparable buyout listing found."
end

function U.Suggest(marketEach, amount, vendorEach, quantity, minimumPercent, unitStep)
    if not copper(marketEach) or marketEach <= 0 then
        return {state = "missing", message = "Waiting for a live competitor price."}
    end
    if not copper(quantity) or quantity < 1 then
        return {state = "missing", message = "Select a valid quantity."}
    end
    unitStep = (unitStep == 100) and 100 or 1
    local offset = U.NormalizeAmount(amount)
    local raw = marketEach - offset
    local proposed = floor(raw / unitStep) * unitStep
    if proposed <= 0 then
        return {state = "blocked", market = marketEach, message = "Undercut exceeds the competitor price."}
    end
    local evaluation = CG.Pricing.Evaluate(vendorEach, quantity, proposed, minimumPercent)
    if evaluation.state ~= "sell" then
        local explanation = "Price is below your vendor-profit target."
        if evaluation.state == "unavailable" or evaluation.state == "zero_vendor" then
            explanation = "Vendor comparison unavailable: price left unchanged."
        end
        return {state = "blocked", market = marketEach, price = proposed, evaluation = evaluation, message = explanation}
    end
    return {state = "ready", market = marketEach, price = proposed, evaluation = evaluation,
        message = "Safe undercut ready: " .. CG.Pricing.CoinText(proposed) .. " each."}
end

function U.Key(context)
    if not context or not context.item then return nil end
    local link
    if C_Item then link = safe(C_Item.GetItemLink, context.item) end
    return tostring(context.item) .. "|" .. tostring(link or context.name) .. "|" .. tostring(context.isCommodity)
end

function U.Reset()
    U.tracking = nil
end

-- Explicit applies on clicking a real button. Auto only initializes a new
-- selection / refreshed market, never overwrites a manually modified price.
function U.TryApply(context, explicit)
    local db = CG.db
    if not db or (not explicit and not db.autoUndercutEnabled) then
        return {state = "off", message = "Automatic undercut is off."}
    end
    local form = selectedForm(context)
    if not form or not form.PriceInput or type(form.PriceInput.SetAmount) ~= "function" then
        return {state = "missing", message = "Native sell price input unavailable."}
    end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return {state = "blocked", message = "Cannot change prices during combat."}
    end
    local key = U.Key(context)
    if key ~= (U.tracking and U.tracking.key) then
        U.tracking = {key = key, lastApplied = nil, manual = false, market = nil, amount = nil}
    end
    local track = U.tracking
    if track.lastApplied and context and context.priceEach ~= track.lastApplied then
        track.manual = true
    end
    local market, source = U.GetMarketPrice(context)
    if not market then return {state = "missing", message = source} end

    local supportsCopper = true
    if C_AuctionHouse and type(C_AuctionHouse.SupportsCopperValues) == "function" then
        local result = safe(C_AuctionHouse.SupportsCopperValues)
        if result == false then supportsCopper = false end
    end
    local suggestion = U.Suggest(market, db.undercutAmount, context.vendorEach,
        context.quantity, CG.GetMargin(), supportsCopper and 1 or 100)
    if suggestion.state ~= "ready" then return suggestion end

    local bid = nil
    if not context.isCommodity and form.GetPrice then
        local ok, result = pcall(form.GetPrice, form)
        if ok then bid = result end
    end
    if bid and bid > 0 and suggestion.price <= bid then
        return {state = "blocked", market = market,
            message = "Buyout would be below the current starting bid."}
    end

    if track.manual and not explicit then
        return {state = "manual", market = market, price = suggestion.price,
            message = "Manual price preserved. Click Apply to override."}
    end
    if not explicit then
        -- Do not steal user-entered prices that don't match Blizzard's default,
        -- the visible competitor price, or our own last auto-prefill.
        local default = safe(form.GetDefaultPrice, form)
        local current = context and context.priceEach
        local allowed = current == nil or current == 0 or current == market
            or current == default or current == track.lastApplied
            or current == suggestion.price
        if not allowed then
            track.manual = true
            return {state = "manual", market = market, price = suggestion.price,
                message = "Custom price preserved. Click Apply to override."}
        end
    end
    if not explicit and track.lastApplied == suggestion.price
        and track.market == market and track.amount == db.undercutAmount then
        return {state = "applied", market = market, price = suggestion.price,
            message = "Auto undercut: " .. CG.Pricing.CoinText(suggestion.price) .. " each."}
    end
    track.market, track.amount = market, db.undercutAmount
    if context.priceEach == suggestion.price then
        track.lastApplied, track.manual = suggestion.price, false
        return {state = "applied", market = market, price = suggestion.price,
            message = "Already matching safe undercut price."}
    end
    -- Set track state first: native PriceInput callbacks may synchronously
    -- cause CG.UI.Refresh. Never post an auction or manipulate the Post button.
    track.lastApplied, track.manual = suggestion.price, false
    local ok = pcall(form.PriceInput.SetAmount, form.PriceInput, suggestion.price)
    if not ok then
        track.lastApplied = nil
        return {state = "blocked", market = market, message = "The sell price could not be updated."}
    end
    if context then context.priceEach = suggestion.price end
    return {state = "applied", market = market, price = suggestion.price,
        message = "Buyout filled: " .. CG.Pricing.CoinText(suggestion.price) .. " per item."}
end
