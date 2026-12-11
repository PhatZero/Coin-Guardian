-- Coin Guardian: compact, in-place profit summary for WoW Forever's AH Sell tab.
-- The native sell form, results and Post button remain Blizzard-owned.
local _, CG = ...
CG.UI = {}
local UI = CG.UI
local Pricing, Undercut = CG.Pricing, CG.Undercut
local unpack, floor = unpack, math.floor

local gold  = {1.00, 0.82, 0.40}
local pale  = {0.96, 0.92, 0.82}
local green = {0.35, 0.92, 0.52}
local red   = {1.00, 0.32, 0.31}
local amber = {1.00, 0.77, 0.28}

local HEIGHTS = {compact = 76, details = 200, undercut = 206}

local function label(parent, text, x, y, width, align, template)
    local f = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    f:SetSize(width, 20)
    f:SetJustifyH(align or "LEFT")
    f:SetText(text or "")
    return f
end

local function tint(field, shade)
    field:SetTextColor(shade[1], shade[2], shade[3])
end

local function stripe(parent, x, y, width, height, rgba)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    texture:SetSize(width, height)
    texture:SetColorTexture(unpack(rgba))
    return texture
end

local function currentMode()
    local mode = CG.db and CG.db.panelMode
    return HEIGHTS[mode] and mode or "compact"
end

function UI.FooterHeight()
    return HEIGHTS[currentMode()]
end

local function canShow()
    local house = _G.AuctionHouseFrame
    if not house or not house.IsShown or not house:IsShown() then return nil end
    local item, commodity = house.ItemSellFrame, house.CommoditiesSellFrame
    if (item and item.IsShown and item:IsShown())
        or (commodity and commodity.IsShown and commodity:IsShown()) then
        return house
    end
end
UI.CanShow = canShow

local function saveAnchors(list)
    local points = {}
    if list.GetNumPoints and list.GetPoint then
        for i = 1, list:GetNumPoints() do
            points[#points + 1] = {list:GetPoint(i)}
        end
    end
    return points
end

local function restoreList()
    if not UI.dockedList then return end
    local list = UI.dockedList
    list:ClearAllPoints()
    for _, p in ipairs(UI.originalAnchors or {}) do
        list:SetPoint(unpack(p))
    end
    if list.MarkDirty then list:MarkDirty() end
    UI.dockedList, UI.originalAnchors, UI.dockedHeight = nil, nil, nil
end

local function dock(house)
    local list, sell = house.ItemSellList, house.ItemSellFrame
    if not list or not sell or not list.GetPoint or not list.GetNumPoints then
        restoreList()
        return false
    end

    local height = UI.FooterHeight()
    if UI.dockedList == list and UI.dockedHeight == height then return true end

    -- When changing Compact <-> Details <-> Undercut, do not mistake our
    -- shortened list anchors for Blizzard's originals.
    if UI.dockedList ~= list then
        restoreList()
        local original = saveAnchors(list)
        if #original == 0 then return false end
        UI.originalAnchors = original
        UI.dockedList = list
    end

    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", sell, "TOPRIGHT", 1, 0)
    list:SetPoint("RIGHT", house, "RIGHT", -5, 0)
    list:SetPoint("BOTTOMLEFT", sell, "BOTTOMRIGHT", 1, height + 8)
    UI.dockedHeight = height
    if list.MarkDirty then list:MarkDirty() end
    return true
end

local function switchMode(mode)
    if not CG.db then return end
    CG.db.panelMode = currentMode() == mode and "compact" or mode
    UI.Refresh(true)
end

local function build(house)
    if UI.panel and UI.house == house then return UI.panel end
    local panel = CreateFrame("Frame", "CoinGuardianSellFooter", house)
    panel:SetPoint("BOTTOMLEFT", house.ItemSellFrame, "BOTTOMRIGHT", 1, 0)
    panel:SetPoint("RIGHT", house, "RIGHT", -5, 0)
    panel:SetHeight(UI.FooterHeight())
    UI.panelBackground = stripe(panel, 0, 0, 405, UI.FooterHeight(), {0.05, 0.05, 0.04, 0.96})
    stripe(panel, 1, -1, 403, 2, {0.68, 0.48, 0.18, 1})

    local title = label(panel, "COIN GUARDIAN", 11, -6, 129, "LEFT", "GameFontNormal")
    tint(title, gold)
    UI.status = label(panel, "Choose an item", 144, -6, 248, "RIGHT", "GameFontHighlightSmall")
    tint(UI.status, amber)
    UI.summary = label(panel, "Net --   |   Vendor comparison --", 11, -28, 387)
    tint(UI.summary, pale)
    UI.quickInfo = label(panel, "Target 50%  |  Auto OFF", 11, -51, 188)
    tint(UI.quickInfo, pale)

    local detailsButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    detailsButton:SetSize(91, 20)
    detailsButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -107, -49)
    detailsButton:SetText("Breakdown")
    detailsButton:SetScript("OnClick", function() switchMode("details") end)
    UI.detailsToggle = detailsButton

    local undercutButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    undercutButton:SetSize(95, 20)
    undercutButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -49)
    undercutButton:SetText("Undercut")
    undercutButton:SetScript("OnClick", function() switchMode("undercut") end)
    UI.undercutToggle = undercutButton

    -- Breakdown only displays when requested; it never stacks on top of
    -- undercut controls. Expanded height remains below 210 UI units.
    local details = CreateFrame("Frame", nil, panel)
    details:SetSize(405, 124)
    details:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -76)
    stripe(details, 8, -1, 389, 1, {0.45, 0.33, 0.15, 1})
    UI.detailsSection = details
    UI.rows = {}
    local rows = {
        {"Vendor total", "vendor", 11, -8, 77},
        {"AH asking", "gross", 209, -8, 82},
        {"AH cut (5%)", "cut", 11, -31, 80},
        {"Net proceeds", "net", 209, -31, 86},
        {"Profit", "profit", 11, -54, 77},
        {"Min. AH price", "minimum", 209, -54, 91},
        {"Deposit*", "deposit", 11, -77, 77},
    }
    for _, row in ipairs(rows) do
        label(details, row[1], row[3], row[4], row[5])
        local valueX = row[3] == 11 and 94 or 304
        local valueWidth = row[3] == 11 and 99 or 89
        UI.rows[row[2]] = label(details, "--", valueX, row[4], valueWidth, "RIGHT", "GameFontNormalSmall")
    end
    label(details, "Profit target", 209, -77, 85)
    UI.marginValue = label(details, "50%", 327, -77, 65, "RIGHT", "GameFontNormalSmall")
    tint(UI.marginValue, gold)

    local slider = CreateFrame("Slider", "CoinGuardianInlineMarginSlider", details, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", details, "TOPLEFT", 25, -109)
    slider:SetSize(257, 14)
    slider:SetMinMaxValues(0, 200)
    slider:SetValueStep(5)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    local low, high = _G[slider:GetName() .. "Low"], _G[slider:GetName() .. "High"]
    if low then low:SetText("0%") end
    if high then high:SetText("200%") end
    slider:SetScript("OnValueChanged", function(_, value)
        if UI.updatingSlider or not CG.db then return end
        local normalized = Pricing.NormalizeMargin(value)
        if normalized ~= value then
            UI.updatingSlider = true
            slider:SetValue(normalized)
            UI.updatingSlider = false
        end
        UI.marginValue:SetText(normalized .. "%")
        if normalized ~= CG.GetMargin() then CG.SetMargin(normalized) end
    end)
    UI.slider = slider

    local reset = CreateFrame("Button", nil, details, "UIPanelButtonTemplate")
    reset:SetSize(92, 20)
    reset:SetPoint("TOPRIGHT", details, "TOPRIGHT", -14, -101)
    reset:SetText("Reset 50%")
    reset:SetScript("OnClick", function() CG.SetMargin(50) end)
    UI.reset = reset

    -- An alternate IN-TAB undercut view. Always use native AH price fields.
    local undercut = CreateFrame("Frame", nil, panel)
    undercut:SetSize(405, 130)
    undercut:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -76)
    stripe(undercut, 8, -1, 389, 1, {0.45, 0.33, 0.15, 1})
    UI.undercutSection = undercut

    local enabled = CreateFrame("CheckButton", nil, undercut, "UICheckButtonTemplate")
    enabled:SetPoint("TOPLEFT", undercut, "TOPLEFT", 9, -3)
    enabled:SetSize(24, 24)
    label(undercut, "Auto undercut lowest matching listing", 39, -5, 340)
    enabled:SetScript("OnClick", function(self)
        CG.db.autoUndercutEnabled = self:GetChecked() and true or false
        Undercut.Reset()
        UI.Refresh(true)
    end)
    UI.undercutAuto = enabled

    label(undercut, "Undercut by:", 12, -37, 90)
    UI.undercutCoins = {}
    local inputs = {{"gold", 112, 4, "g"}, {"silver", 200, 2, "s"}, {"copper", 282, 2, "c"}}
    local function commitAmount()
        if UI.changingCoins or not CG.db then return end
        local coins = UI.undercutCoins
        local value = Undercut.FromCoins(coins.gold:GetText(), coins.silver:GetText(), coins.copper:GetText())
        if value == nil then
            UI.coinInputError = "Use whole gold/silver/copper (0-99 for s/c)."
            UI.Refresh(true)
            return
        end
        UI.coinInputError = nil
        if value ~= CG.db.undercutAmount then
            CG.db.undercutAmount = value
            Undercut.Reset()
        end
        UI.Refresh(true)
    end

    for _, cfg in ipairs(inputs) do
        local box = CreateFrame("EditBox", nil, undercut, "InputBoxTemplate")
        box:SetSize(43, 20)
        box:SetPoint("TOPLEFT", undercut, "TOPLEFT", cfg[2], -34)
        if box.SetAutoFocus then box:SetAutoFocus(false) end
        if box.SetNumeric then box:SetNumeric(true) end
        if box.SetMaxLetters then box:SetMaxLetters(cfg[3]) end
        box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); commitAmount() end)
        box:SetScript("OnEditFocusLost", commitAmount)
        UI.undercutCoins[cfg[1]] = box
        label(undercut, cfg[4], cfg[2] + 47, -35, 18)
    end

    label(undercut, "Quick slider: 0 to 1g (1s steps)", 13, -62, 315)
    local amountSlider = CreateFrame("Slider", "CoinGuardianUndercutSlider", undercut, "OptionsSliderTemplate")
    amountSlider:SetPoint("TOPLEFT", undercut, "TOPLEFT", 27, -91)
    amountSlider:SetSize(255, 14)
    amountSlider:SetMinMaxValues(0, 10000)
    amountSlider:SetValueStep(100)
    if amountSlider.SetObeyStepOnDrag then amountSlider:SetObeyStepOnDrag(true) end
    local lowAmt, highAmt = _G[amountSlider:GetName() .. "Low"], _G[amountSlider:GetName() .. "High"]
    if lowAmt then lowAmt:SetText("0") end
    if highAmt then highAmt:SetText("1g") end
    amountSlider:SetScript("OnValueChanged", function(_, amount)
        if not CG.db or UI.changingAmountSlider then return end
        local value = Undercut.NormalizeAmount(floor(amount / 100 + 0.5) * 100)
        if CG.db.undercutAmount ~= value then
            CG.db.undercutAmount = value
            Undercut.Reset()
        end
        UI.Refresh(true)
    end)
    UI.undercutSlider = amountSlider

    local apply = CreateFrame("Button", nil, undercut, "UIPanelButtonTemplate")
    apply:SetSize(96, 21)
    apply:SetPoint("TOPRIGHT", undercut, "TOPRIGHT", -13, -83)
    apply:SetText("Apply Price")
    apply:SetScript("OnClick", function()
        local context = CG.Auction.GetContext()
        UI.undercutFeedback = Undercut.TryApply(context, true)
        UI.Refresh(true)
    end)
    UI.undercutApply = apply
    UI.undercutMessage = label(undercut, "Select an item to see market prices.", 12, -112, 384)

    panel:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Coin Guardian", 1, 0.82, 0.40)
        GameTooltip:AddLine("Net is after the 5% AH cut; comparison uses vendor value.", 0.9, 0.9, 0.85, true)
        GameTooltip:AddLine("Deposit is usually refunded when the auction sells.", 0.9, 0.9, 0.85, true)
        GameTooltip:Show()
    end)
    panel:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    panel:Hide()
    UI.panel, UI.house = panel, house
    return panel
end

local function fill(result)
    local function put(key, value, prefix)
        UI.rows[key]:SetText(value ~= nil and ((prefix or "") .. Pricing.CoinText(value)) or "--")
    end
    put("vendor", result and result.vendor)
    put("gross", result and result.gross)
    put("cut", result and result.cut, result and "-" or "")
    put("net", result and result.net)
    put("profit", result and result.profit, result and result.profit and result.profit > 0 and "+" or "")
    put("minimum", result and result.minimumGross)
    put("deposit", result and result.deposit)
    tint(UI.rows.profit, result and result.profit and (result.profit < 0 and red or green) or pale)
    if result and result.net and result.profit then
        UI.summary:SetText("Net " .. Pricing.CoinText(result.net) ..
            "   |   " .. (result.profit >= 0 and "+" or "") ..
            Pricing.CoinText(result.profit) .. " vs vendor")
        tint(UI.summary, result.profit < 0 and red or green)
    elseif result and result.net then
        UI.summary:SetText("Net " .. Pricing.CoinText(result.net) .. "   |   Vendor unknown")
        tint(UI.summary, amber)
    else
        UI.summary:SetText("Net --   |   Choose an item and asking price")
        tint(UI.summary, pale)
    end
end

function UI.Refresh(force)
    if not CG.db then return end
    local house = canShow()
    if not house or not CG.db.enabled then
        if UI.panel then UI.panel:Hide() end
        restoreList()
        UI.lastFingerprint = nil
        return
    end
    local panel = build(house)
    local mode = currentMode()
    local height = UI.FooterHeight()
    panel:SetHeight(height)
    UI.panelBackground:SetSize(405, height)
    UI.detailsSection:SetShown(mode == "details")
    UI.undercutSection:SetShown(mode == "undercut")
    UI.detailsToggle:SetText(mode == "details" and "Close" or "Breakdown")
    UI.undercutToggle:SetText(mode == "undercut" and "Close" or "Undercut")
    UI.quickInfo:SetText("Target " .. CG.GetMargin() .. "%   |   Auto " ..
        (CG.db.autoUndercutEnabled and "ON" or "OFF"))
    UI.undercutAuto:SetChecked(CG.db.autoUndercutEnabled and true or false)

    -- Exact money input remains authoritative. Keep edit boxes untouched while
    -- user typing; synchronize when not focused.
    local locked = false
    for _, box in pairs(UI.undercutCoins) do
        if box.HasFocus and box:HasFocus() then locked = true end
    end
    if not locked then
        local g, silver, copper = Undercut.ToCoins(CG.db.undercutAmount)
        UI.changingCoins = true
        UI.undercutCoins.gold:SetText(tostring(g))
        UI.undercutCoins.silver:SetText(tostring(silver))
        UI.undercutCoins.copper:SetText(tostring(copper))
        UI.changingCoins = false
    end
    -- A direct amount over 1g is preserved; the slider reaches its max only.
    local sliderAmount = math.min(CG.db.undercutAmount, 10000)
    if UI.undercutSlider:GetValue() ~= sliderAmount then
        UI.changingAmountSlider = true
        UI.undercutSlider:SetValue(sliderAmount)
        UI.changingAmountSlider = false
    end

    if not dock(house) then
        panel:Hide()
        UI.lastFingerprint = nil
        return
    end
    if not panel:IsShown() then panel:Show(); force = true end

    local target = CG.GetMargin()
    if force or UI.slider:GetValue() ~= target then
        UI.updatingSlider = true
        UI.slider:SetValue(target)
        UI.updatingSlider = false
        UI.marginValue:SetText(target .. "%")
    end

    local context, state = CG.Auction.GetContext()
    local market, marketReason, suggestion, autoOutcome
    if context and not context.empty then
        market, marketReason = Undercut.GetMarketPrice(context)
        if market then
            local copperEnabled = true
            if C_AuctionHouse and type(C_AuctionHouse.SupportsCopperValues) == "function" then
                local ok, supported = pcall(C_AuctionHouse.SupportsCopperValues)
                copperEnabled = not ok or supported ~= false
            end
            suggestion = Undercut.Suggest(market, CG.db.undercutAmount,
                context.vendorEach, context.quantity, target, copperEnabled and 1 or 100)
        end
        if CG.db.autoUndercutEnabled then
            autoOutcome = Undercut.TryApply(context, false)
        end
    else
        Undercut.Reset()
    end

    local message, shade
    if UI.coinInputError then
        message, shade = UI.coinInputError, red
    elseif UI.undercutFeedback then
        message = UI.undercutFeedback.message
        shade = UI.undercutFeedback.state == "applied" and green or amber
    elseif autoOutcome then
        message = autoOutcome.message
        shade = autoOutcome.state == "applied" and green or amber
    elseif suggestion and suggestion.state == "ready" then
        message = "Lowest: " .. Pricing.CoinText(market) ..
            "  |  Target: " .. Pricing.CoinText(suggestion.price) .. " each"
        shade = pale
    elseif suggestion then
        message, shade = suggestion.message, amber
    else
        message, shade = marketReason or "Choose an item to see market prices.", amber
    end
    UI.undercutMessage:SetText(message or "")
    tint(UI.undercutMessage, shade or pale)
    UI.undercutFeedback = nil

    local fingerprint
    if context and not context.empty then
        fingerprint = table.concat({tostring(context.item), tostring(context.name),
            tostring(context.vendorEach), tostring(context.quantity), tostring(context.priceEach),
            tostring(context.deposit), tostring(target), tostring(market), tostring(mode),
            tostring(CG.db.undercutAmount), tostring(CG.db.autoUndercutEnabled)}, "|")
    else
        fingerprint = tostring(state) .. "|" .. tostring(mode) .. "|" ..
            tostring(target) .. "|" .. tostring(CG.db.undercutAmount)
    end
    if not force and fingerprint == UI.lastFingerprint then return end
    UI.lastFingerprint = fingerprint

    if not context or context.empty then
        UI.status:SetText("Choose an item")
        tint(UI.status, amber)
        fill(nil)
        return
    end

    local outcome = Pricing.Evaluate(context.vendorEach, context.quantity, context.priceEach,
        target, context.deposit)
    fill(outcome)
    if outcome.state == "sell" then
        UI.status:SetText("AH OK  |  +" .. string.format("%.1f%%", outcome.profitPercent))
        tint(UI.status, green)
    elseif outcome.state == "loss" then
        UI.status:SetText("VENDOR PAYS MORE!")
        tint(UI.status, red)
    elseif outcome.state == "below_target" then
        UI.status:SetText("BELOW " .. target .. "% TARGET")
        tint(UI.status, amber)
    elseif outcome.state == "zero_vendor" then
        UI.status:SetText("NO VENDOR VALUE")
        tint(UI.status, amber)
    else
        UI.status:SetText(outcome.reason or "Price unavailable")
        tint(UI.status, amber)
    end
end
