-- Coin Guardian: profit footer EMBEDDED in the WoW Forever Auction House Sell tab.
-- Does not create top-level, movable, or out-of-AH windows; never touches posting APIs.
local _, CG = ...
CG.UI = {}
local UI = CG.UI
local Pricing = CG.Pricing
local Undercut = CG.Undercut
local unpack = unpack
local gold = { 1.00, 0.82, 0.40 }
local pale = { 0.96, 0.92, 0.82 }
local green = { 0.35, 0.92, 0.52 }
local red = { 1.00, 0.32, 0.31 }
local amber = { 1.00, 0.77, 0.28 }

local function label(parent, text, x, y, width, align, template)
    local f = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    f:SetSize(width, 20)
    f:SetJustifyH(align or "LEFT")
    f:SetText(text or "")
    return f
end

local function color(f, shade)
    f:SetTextColor(shade[1], shade[2], shade[3])
end

local function background(parent, x, y, width, height, shade)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetSize(width, height)
    t:SetColorTexture(unpack(shade))
    return t
end

local function canShow()
    local house = _G.AuctionHouseFrame
    if not house or not house.IsShown or not house:IsShown() then return nil end
    local item = house.ItemSellFrame
    local commodity = house.CommoditiesSellFrame
    if (item and item.IsShown and item:IsShown())
        or (commodity and commodity.IsShown and commodity:IsShown()) then
        return house
    end
    return nil
end
UI.CanShow = canShow

-- Make room INSIDE the right half of the Sell tab by reducing the native
-- results list height. Preserve every original anchor so hiding Coin Guardian
-- restores Blizzard's layout exactly.
local function saveListAnchors(list)
    local points = {}
    if list.GetNumPoints and list.GetPoint then
        for i = 1, list:GetNumPoints() do
            points[#points + 1] = { list:GetPoint(i) }
        end
    end
    return points
end

function UI.FooterHeight()
    return CG.db and CG.db.undercutExpanded and 313 or 180
end

local function restoreList()
    if not UI.dockedList then return end
    local list = UI.dockedList
    if list.ClearAllPoints and list.SetPoint then
        list:ClearAllPoints()
        for _, point in ipairs(UI.originalAnchors or {}) do
            list:SetPoint(unpack(point))
        end
    end
    if list.MarkDirty then list:MarkDirty() end
    UI.dockedList = nil
    UI.originalAnchors = nil
    UI.dockedHeight = nil
end

local function dock(house)
    local list = house.ItemSellList
    local sell = house.ItemSellFrame
    if not list or not sell or not list.GetNumPoints or not list.GetPoint then
        return false
    end
    if UI.dockedList == list and UI.dockedHeight == UI.FooterHeight() then return true end
    restoreList()
    local original = saveListAnchors(list)
    if #original == 0 then return false end
    UI.originalAnchors = original
    UI.dockedList = list
    UI.dockedHeight = UI.FooterHeight()
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", sell, "TOPRIGHT", 1, 0)
    list:SetPoint("RIGHT", house, "RIGHT", -5, 0)
    -- Adapt the results list to the expandable undercut controls.
    list:SetPoint("BOTTOMLEFT", sell, "BOTTOMRIGHT", 1, UI.FooterHeight() + 8)
    if list.MarkDirty then list:MarkDirty() end
    return true
end

local function makeFooter(house)
    if UI.panel and UI.house == house then return UI.panel end
    local panel = CreateFrame("Frame", "CoinGuardianSellFooter", house)
    panel:SetHeight(UI.FooterHeight())
    panel:SetPoint("BOTTOMLEFT", house.ItemSellFrame, "BOTTOMRIGHT", 1, 0)
    panel:SetPoint("RIGHT", house, "RIGHT", -5, 0)
    UI.panelBackground = background(panel, 0, 0, 405, UI.FooterHeight(), { 0.05, 0.05, 0.04, 0.94 })
    background(panel, 1, -1, 403, 2, { 0.68, 0.48, 0.18, 1 })

    local header = label(panel, "COIN GUARDIAN  |  SELL PROFIT", 12, -7, 235, "LEFT", "GameFontNormal")
    color(header, gold)
    UI.status = label(panel, "Choose an item and asking price", 12, -27, 389, "LEFT", "GameFontHighlightSmall")
    color(UI.status, amber)

    UI.rows = {}
    local rows = {
        { "Vendor value", "vendor", 12, -52, 75, 90 },
        { "AH asking", "gross", 211, -52, 68, 112 },
        { "AH fee (5%)", "cut", 12, -76, 75, 90 },
        { "After AH cut", "net", 211, -76, 75, 105 },
        { "Profit", "profit", 12, -100, 75, 90 },
        { "Min. AH price", "minimum", 211, -100, 82, 98 },
        { "Deposit*", "deposit", 12, -124, 75, 90 },
    }
    for _, row in ipairs(rows) do
        label(panel, row[1], row[3], row[4], row[5])
        local x = row[3] == 12 and 98 or 295
        local val = label(panel, "--", x, row[4], row[6], "RIGHT", "GameFontNormalSmall")
        UI.rows[row[2]] = val
    end

    local marginText = label(panel, "Profit target", 211, -124, 90, "LEFT", "GameFontHighlightSmall")
    color(marginText, pale)
    UI.marginValue = label(panel, "50%", 315, -124, 78, "RIGHT", "GameFontNormalSmall")
    color(UI.marginValue, gold)

    local slider = CreateFrame("Slider", "CoinGuardianInlineMarginSlider", panel, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", panel, "TOPLEFT", 19, -155)
    slider:SetSize(274, 14)
    slider:SetMinMaxValues(0, 200)
    slider:SetValueStep(5)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    local low = _G[slider:GetName() .. "Low"]
    local high = _G[slider:GetName() .. "High"]
    if low then low:SetText("0%") end
    if high then high:SetText("200%") end
    slider:SetScript("OnValueChanged", function(_, value)
        if UI.updatingSlider or not CG.db then return end
        local percent = Pricing.NormalizeMargin(value)
        if percent ~= value then
            UI.updatingSlider = true
            slider:SetValue(percent)
            UI.updatingSlider = false
        end
        UI.marginValue:SetText(percent .. "%")
        if percent ~= CG.GetMargin() then CG.SetMargin(percent) end
    end)
    UI.slider = slider

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(86, 21)
    reset:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -150)
    reset:SetText("Reset 50%")
    reset:SetScript("OnClick", function() CG.SetMargin(50) end)
    UI.reset = reset

    -- Optional expandable undercut editor. All controls stay in the AH Sell tab.
    -- In compact mode they remain hidden and the native results list stays tall.
    local toggle = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    toggle:SetSize(121, 21)
    toggle:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -11, -4)
    UI.undercutToggle = toggle
    toggle:SetScript("OnClick", function()
        CG.db.undercutExpanded = not CG.db.undercutExpanded
        UI.Refresh(true)
    end)

    local section = CreateFrame("Frame", nil, panel)
    section:SetSize(405, 130)
    section:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -180)
    background(section, 6, -1, 393, 1, { 0.55, 0.39, 0.18, 1 })
    UI.undercutSection = section

    local auto = CreateFrame("CheckButton", nil, section, "UICheckButtonTemplate")
    auto:SetPoint("TOPLEFT", section, "TOPLEFT", 9, -5)
    auto:SetSize(24, 24)
    label(section, "Auto undercut lowest matching listing", 39, -7, 341)
    auto:SetScript("OnClick", function(self)
        CG.db.autoUndercutEnabled = self:GetChecked() and true or false
        Undercut.Reset()
        UI.Refresh(true)
    end)
    UI.undercutAuto = auto

    label(section, "Undercut by:", 13, -37, 90)
    UI.undercutCoins = {}
    local fieldSpecs = {
        {"gold", 113, 4, "g"},
        {"silver", 200, 2, "s"},
        {"copper", 282, 2, "c"},
    }
    local function commitAmount()
        if UI.changingCoins or not CG.db then return end
        local boxes = UI.undercutCoins
        local value = Undercut.FromCoins(boxes.gold:GetText(), boxes.silver:GetText(), boxes.copper:GetText())
        if value == nil then
            UI.coinInputError = "Enter whole coins; silver and copper must be 0-99."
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
    for _, spec in ipairs(fieldSpecs) do
        local box = CreateFrame("EditBox", nil, section, "InputBoxTemplate")
        box:SetSize(43, 20)
        box:SetPoint("TOPLEFT", section, "TOPLEFT", spec[2], -34)
        if box.SetAutoFocus then box:SetAutoFocus(false) end
        if box.SetNumeric then box:SetNumeric(true) end
        if box.SetMaxLetters then box:SetMaxLetters(spec[3]) end
        box:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            commitAmount()
        end)
        box:SetScript("OnEditFocusLost", commitAmount)
        UI.undercutCoins[spec[1]] = box
        label(section, spec[4], spec[2] + 47, -35, 20)
    end

    label(section, "Quick adjustment: 0 to 1g in 1s steps", 14, -62, 322)
    local amountSlider = CreateFrame("Slider", "CoinGuardianUndercutSlider", section, "OptionsSliderTemplate")
    amountSlider:SetPoint("TOPLEFT", section, "TOPLEFT", 27, -92)
    amountSlider:SetSize(259, 14)
    amountSlider:SetMinMaxValues(0, 10000)
    amountSlider:SetValueStep(100)
    if amountSlider.SetObeyStepOnDrag then amountSlider:SetObeyStepOnDrag(true) end
    local lowAmt = _G[amountSlider:GetName() .. "Low"]
    local highAmt = _G[amountSlider:GetName() .. "High"]
    if lowAmt then lowAmt:SetText("0") end
    if highAmt then highAmt:SetText("1g") end
    amountSlider:SetScript("OnValueChanged", function(_, value)
        if not CG.db or UI.changingAmountSlider then return end
        local amount = math.floor(value / 100 + 0.5) * 100
        amount = Undercut.NormalizeAmount(amount)
        if CG.db.undercutAmount ~= amount then
            CG.db.undercutAmount = amount
            Undercut.Reset()
        end
        UI.Refresh(true)
    end)
    UI.undercutSlider = amountSlider

    local apply = CreateFrame("Button", nil, section, "UIPanelButtonTemplate")
    apply:SetSize(97, 22)
    apply:SetPoint("TOPRIGHT", section, "TOPRIGHT", -16, -81)
    apply:SetText("Apply Price")
    apply:SetScript("OnClick", function()
        local context = CG.Auction.GetContext()
        UI.undercutFeedback = Undercut.TryApply(context, true)
        UI.Refresh(true)
    end)
    UI.undercutApply = apply

    UI.undercutMessage = label(section, "Select an item to compare prices.", 13, -111, 378, "LEFT", "GameFontHighlightSmall")

    -- The deposit is refunded on a successful sale; there is no second deduction.
    if panel.SetScript then
        panel:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Coin Guardian", 1, 0.82, 0.4)
            GameTooltip:AddLine("Profit is compared with vendor selling, after the 5% AH cut.", 0.9, 0.9, 0.85, true)
            GameTooltip:AddLine("*Deposit is usually refunded on sale, lost on expiry.", 0.9, 0.9, 0.85, true)
            GameTooltip:Show()
        end)
        panel:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end

    panel:Hide()
    UI.panel, UI.house = panel, house
    return panel
end

local function fill(result)
    local fields = UI.rows
    local function put(key, value, prefix)
        fields[key]:SetText(value ~= nil and ((prefix or "") .. Pricing.CoinText(value)) or "--")
    end
    put("vendor", result and result.vendor)
    put("gross", result and result.gross)
    put("cut", result and result.cut, result and "-" or "")
    put("net", result and result.net)
    put("profit", result and result.profit, result and result.profit and result.profit > 0 and "+" or "")
    put("minimum", result and result.minimumGross)
    put("deposit", result and result.deposit)
    color(fields.profit, result and result.profit and (result.profit < 0 and red or green) or pale)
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

    local panel = makeFooter(house)
    local height = UI.FooterHeight()
    panel:SetHeight(height)
    UI.panelBackground:SetSize(405, height)
    if CG.db.undercutExpanded then
        UI.undercutSection:Show()
    else
        UI.undercutSection:Hide()
    end
    UI.undercutToggle:SetText(CG.db.autoUndercutEnabled and "UNDERCUT ON" or "Undercut options")
    UI.undercutAuto:SetChecked(CG.db.autoUndercutEnabled and true or false)

    -- Keep exact copper amount in the coin inputs. Never change boxes while
    -- a player is typing; commit when they leave the input or press Enter.
    local coins = UI.undercutCoins
    local locked = false
    for _, box in pairs(coins) do
        if box.HasFocus and box:HasFocus() then locked = true end
    end
    if not locked then
        local g, silver, c = Undercut.ToCoins(CG.db.undercutAmount)
        UI.changingCoins = true
        coins.gold:SetText(tostring(g))
        coins.silver:SetText(tostring(silver))
        coins.copper:SetText(tostring(c))
        UI.changingCoins = false
    end
    if UI.undercutSlider:GetValue() ~= CG.db.undercutAmount then
        UI.changingAmountSlider = true
        UI.undercutSlider:SetValue(CG.db.undercutAmount)
        UI.changingAmountSlider = false
    end

    if not dock(house) then
        -- Avoid drawing over auctions if Blizzard's list structure changed.
        panel:Hide()
        UI.lastFingerprint = nil
        return
    end
    if not panel:IsShown() then
        panel:Show()
        force = true
    end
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
            local canCopper = not C_AuctionHouse or
                type(C_AuctionHouse.SupportsCopperValues) ~= "function" or
                C_AuctionHouse.SupportsCopperValues() ~= false
            suggestion = Undercut.Suggest(market, CG.db.undercutAmount,
                context.vendorEach, context.quantity, target, canCopper and 1 or 100)
        end
        if CG.db.autoUndercutEnabled then
            autoOutcome = Undercut.TryApply(context, false)
        end
    else
        Undercut.Reset()
    end

    if UI.undercutMessage then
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
        color(UI.undercutMessage, shade or pale)
        UI.undercutFeedback = nil
    end

    local fingerprint
    if context and not context.empty then
        fingerprint = table.concat({ tostring(context.item), tostring(context.name), tostring(context.vendorEach),
            tostring(context.quantity), tostring(context.priceEach), tostring(context.deposit),
            tostring(target), tostring(market), tostring(CG.db.undercutAmount),
            tostring(CG.db.autoUndercutEnabled), tostring(CG.db.undercutExpanded) }, "|")
    else
        fingerprint = tostring(state) .. "|" .. tostring(target) .. "|" ..
            tostring(CG.db.undercutAmount) .. "|" .. tostring(CG.db.undercutExpanded)
    end
    if not force and fingerprint == UI.lastFingerprint then return end
    UI.lastFingerprint = fingerprint
    if not context or context.empty then
        UI.status:SetText("Choose an item and asking price")
        color(UI.status, amber)
        fill(nil)
        return
    end
    local outcome = Pricing.Evaluate(context.vendorEach, context.quantity, context.priceEach, target, context.deposit)
    fill(outcome)
    if outcome.state == "sell" then
        UI.status:SetText("SELL ON AH  |  +" .. string.format("%.1f%%", outcome.profitPercent))
        color(UI.status, green)
    elseif outcome.state == "loss" then
        UI.status:SetText("WARNING: VENDOR PAYS MORE")
        color(UI.status, red)
    elseif outcome.state == "below_target" then
        UI.status:SetText("BELOW YOUR " .. target .. "% TARGET")
        color(UI.status, amber)
    elseif outcome.state == "zero_vendor" then
        UI.status:SetText("NO VENDOR VALUE  |  CHECK PRICE")
        color(UI.status, amber)
    else
        UI.status:SetText(outcome.reason or "Price information unavailable")
        color(UI.status, amber)
    end
end
