-- Pure Lua 5.1: undercut math and safe price-prefill regression tests.
local CG = {db = { minimumProfit = 50 }}
assert(loadfile("addon/Pricing.lua"))("CoinGuardian", CG)
assert(loadfile("addon/Undercut.lua"))("CoinGuardian", CG)
local U = CG.Undercut
function CG.GetMargin() return CG.Pricing.NormalizeMargin(CG.db.minimumProfit) end
local function eq(actual, expected, name)
    assert(actual == expected, (name or "mismatch") .. ": expected "..tostring(expected).." got "..tostring(actual))
end

U.InitDatabase()
eq(CG.db.autoUndercutEnabled, false, "safe default off")
eq(CG.db.undercutAmount, 100, "1 silver default")
eq(CG.db.panelMode, "compact", "new compact default")
eq(CG.db.compactLayoutVersion, 1, "migration marker")
CG.db.panelMode = "undercut"
U.InitDatabase()
eq(CG.db.panelMode, "undercut", "saved mode should persist across reloads")
CG.db.compactLayoutVersion = nil
U.InitDatabase()
eq(CG.db.panelMode, "compact", "old expanded layout should migrate to compact once")
eq(U.FromCoins(1, 2, 3), 10203)
eq(U.FromCoins(0, 0, 1), 1)
eq(U.FromCoins(0, 100, 0), nil, "invalid silver")
eq(U.FromCoins(0, 0, 100), nil, "invalid copper")
local g, s, c = U.ToCoins(123456)
eq(g,12); eq(s,34); eq(c,56)
eq(U.NormalizeAmount(-5),0)
eq(U.NormalizeAmount(100000001),99999999)

-- Two normal per-unit listing cases and strict profit-floor enforcement.
local offered = U.Suggest(20000, 100, 10000, 1, 50, 1)
eq(offered.state,"ready"); eq(offered.price,19900)
eq(offered.evaluation.net, 18905)
eq(U.Suggest(20000, 10000, 10000, 1, 50, 1).state,"blocked")
eq(U.Suggest(20000, 20001, 10000, 1, 50, 1).state,"blocked")
eq(U.Suggest(20000, 100, nil, 1, 50, 1).state,"blocked")
eq(U.Suggest(20000, 100, 0, 1, 50, 1).state,"blocked")
eq(U.Suggest(20000, 100, 10000, 0, 50, 1).state,"missing")
eq(U.Suggest(nil, 100, 10000, 1, 50, 1).state,"missing")
local rounded = U.Suggest(20150, 1, 10000, 1, 50, 100)
eq(rounded.price,20100,"must round to silver on silver-only realms")

local item = { id = 1 }
local item2 = { id = 2 }
local market = 20000
local shown = 20000
local amountWrites = 0
local bidAmount = nil
local inCombat = false
local copperAllowed = true
local commodityMarketExists = true
C_Item = {
    GetItemLink = function(loc) return "item-link:" .. tostring(loc.id) end,
    GetItemID = function(loc) return 10000 + loc.id end,
}
C_AuctionHouse = {
    GetCommoditySearchResultInfo = function(id,index)
        eq(index,1)
        if commodityMarketExists then return {unitPrice = market} end
    end,
    SupportsCopperValues = function() return copperAllowed end,
}
local sell = {
    PriceInput = {
        SetAmount = function(_, value) shown = value; amountWrites = amountWrites + 1 end,
    },
    GetDefaultPrice = function() return 20000 end,
    GetPrice = function() return bidAmount, shown end,
    GetBestEntry = function() return { buyoutAmount = market } end,
}
AuctionHouseFrame = {CommoditiesSellFrame = sell, ItemSellFrame = sell}
local function context(commodity,loc)
    return { item=loc or item, name="Sample", isCommodity=commodity, vendorEach=10000,
        quantity=1, priceEach=shown }
end

eq(U.GetMarketPrice(context(true)),20000)
eq(U.GetMarketPrice(context(false)),20000)
CG.db.autoUndercutEnabled = true
local r=U.TryApply(context(true),false)
eq(r.state,"applied");eq(shown,19900);eq(amountWrites,1)
-- No repeat writes on a quarter-second refresh:
r=U.TryApply(context(true),false)
eq(r.state,"applied");eq(amountWrites,1)

-- Manual edits have priority; only a real Apply click overrides them.
shown=18000
r=U.TryApply(context(true),false)
eq(r.state,"manual");eq(shown,18000);eq(amountWrites,1)
r=U.TryApply(context(true),true)
eq(r.state,"applied");eq(shown,19900);eq(amountWrites,2)

-- A fresh selection may safely auto-fill again:
shown=20000
r=U.TryApply(context(true,item2),false)
eq(r.state,"applied");eq(shown,19900);eq(amountWrites,3)

-- Missing market never invents a price:
U.Reset();shown=20000;commodityMarketExists=false
r=U.TryApply(context(true),false)
eq(r.state,"missing");eq(shown,20000);eq(amountWrites,3)
commodityMarketExists=true

-- A higher bid than suggested buyout must block without changing the bid:
U.Reset();bidAmount=20000
r=U.TryApply(context(false),false)
eq(r.state,"blocked");eq(shown,20000);eq(amountWrites,3)
bidAmount=nil

-- When copper prices are unavailable, round DOWN to the next whole silver:
U.Reset();copperAllowed=false;market=20150
CG.db.undercutAmount=1
r=U.TryApply(context(true),false)
eq(r.state,"applied");eq(shown,20100);eq(amountWrites,4)

-- No auto-post ever; price setting is the only native call made.
U.Reset();inCombat=true
InCombatLockdown=function() return inCombat end
r=U.TryApply(context(true),true)
eq(r.state,"blocked");eq(amountWrites,4)
inCombat=false

-- With auto disabled, only clicking Apply is allowed to fill the price.
U.Reset();CG.db.autoUndercutEnabled=false;shown=20150
r=U.TryApply(context(true),false)
eq(r.state,"off");eq(amountWrites,4)
r=U.TryApply(context(true),true)
eq(r.state,"applied");eq(shown,20100);eq(amountWrites,5)

print("PASS: undercut arithmetic, live results, manual overrides, strict floor, bid/copper/combat, safe defaults")
