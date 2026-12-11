# Coin Guardian: Initial Feature Specification

## Player goal

Provide a trustworthy recommendation before posting an Auction House listing in WoW Forever. It is a decision aid, not an automated posting tool and not a guarantee an auction will sell.

## Inputs

- Vendor sell price *per item* in copper.
- Quantity/stack count being evaluated.
- Expected **total** Auction House listing price in copper.
- Minimum profit setting (default **50%**, proposed slider from **0% to 200%**, in 5% steps).
- AH deposit amount, when the client can supply it for this listing.
- AH market data only when the supported client API exposes it; never fabricate a current market price.

## Mathematics

Calculate using **integer copper**, not formatted strings.

- `V = vendor_unit_value * quantity`
- `P = AH total asking price`
- `fee = floor(P * 0.05)` (verify the server's exact rounding behavior in-game)
- `net = P - fee`
- `profit = net - V`
- `profit_pct = (profit / V) * 100`, only when `V > 0`
- `required_net = V * (1 + configured_pct / 100)`

The margin compares **net proceeds against selling to an NPC vendor**, not against the gross AH listing.

## Recommendation rules

1. No valid price or price source: show **No reliable price**, not a profit recommendation.
2. `V > 0` and `net < V`: show **Loss versus vendor: sell to vendor**.
3. `V > 0` and `net >= required_net`: show **AH recommended**.
4. `V > 0`, `net >= V`, but below threshold: show **Below profit target: vendor recommended**.
5. `V == 0`: do not divide by zero or show an infinite percentage; display net proceeds and a neutral/explicit zero-vendor status until policy is confirmed.

The deposit is shown separately. Deposits are generally returned when an auction succeeds but can be lost on expiry or cancellation; don't subtract deposits twice from expected proceeds on a successful sale.

## UI

- Compact, native-feeling panel beside the Auction House posting interface.
- Gross price, 5% cut, net, vendor equivalent, difference, percentage, and available deposit.
- Prominent green recommendation or red loss warning, with text as well as color.
- Configurable minimum-profit slider, instantly recomputed, saved across sessions.
- Settings reset to the 50% default.
- No automatic protected actions and no implied support for unsupported Forever APIs.

## Acceptance scenarios

| Vendor total | Auction ask | Cut | Net | Above vendor | Threshold | Recommendation |
| --- | --- | --- | --- | --- | --- | --- |
| 1g | 2g | 10s | 1g 90s | +90% | 50% | AH |
| 1g | 2g | 10s | 1g 90s | +90% | 100% | Vendor / below target |
| 1g | 90s | 4s 50c | 85s 50c | -14.5% | 50% | Warning / vendor |

Also test varying quantities, 0-vendor-value items, no price, rounding, UI slider persistence, expiration deposits, and client compatibility.

## First local QA implementation (0.1.0-alpha)

The Forever client is using the **modern** `C_AuctionHouse` API, `AuctionHouseFrame.CommoditiesSellFrame` and `AuctionHouseFrame.ItemSellFrame` (not Classic `GetAuctionSellItemInfo`). The addon uses `GetUnitPrice()` for commodities and the buyout from `GetPrice()` for items, then applies `GetQuantity()` in both cases. The native `GetDepositAmount()` is displayed separately. Item vendor values are read via `C_Item.GetItemInfo`, when cached. If a listing has only a bid and no buyout, the addon asks for a buyout; it will not assume a winning bid amount.

Implemented for local QA: read-only native AH panel, safe price math, 5% deduction, adjustable saved 50% threshold, warning states, and slash commands. Final visual and API behavior must be checked in-game before public release.

## Minimap navigation enhancement (0.1.1-alpha)

When the addon loads, it creates a 32x32 coin-and-shield button anchored to the minimap center at a radial distance of (minimap radius + 7 UI units). For the standard round minimap, the icon's center straddles the rim rather than drifting inside it. Square maps use a ray-to-edge intersection. Dragging stores an angle in `CoinGuardianDB.minimapAngle`, and a 0.25-second low-cost geometry check updates positions when minimap sizes change.

The button opens the existing profit panel and slider; it does not post auctions or make protected UI changes. `CoinGuardianDB.minimapVisible` controls visibility, with slash commands to show/hide/reset the icon.

## Integrated AH Sell-tab footer (0.1.2-alpha)

The first standalone floating panel did not meet the intended UX. The revised design creates a 180px footer as a direct child of `AuctionHouseFrame`, anchored to the bottom-right space beside the native Sell form. It saves all original `ItemSellList` anchor points, shortens the results list to make room, then restores those anchors when the footer hides, the player changes tabs, or the Auction House closes. The commodity list follows the resized item list's anchors. The original Blizzard Post button is untouched.

The profit breakdown and slider are never shown in a separate window, including when a player clicks the minimap icon away from an auctioneer. In-game QA should confirm the footer has adequate room at different UI scales and does not obscure the item/commodity search list or buttons.

## EllesmereUI addon flyout compatibility (0.1.3-alpha)

EllesmereUIMinimap collects named button children of `Minimap`, hides grouped buttons, and reparents the buttons into its flyout. It also positions ungrouped buttons on a managed row. Coin Guardian must yield ownership when the active Ellesmere minimap module is detected. Position only once when first creating the icon, then never force its anchor or call `SetShown` repeatedly. Do not call the minimap drag updater if a flyout has changed the button's parent or Ellesmere is active. Respect explicit Coin Guardian show/hide preferences, but only on preference transitions. Verify that button collectors can identify `button.icon`.

Native rim dragging remains supported only when no competing manager owns the minimap button. In-game UI verification with EllesmereUI remains required before considering this compatibility issue closed.

## Configurable buyout undercut (0.1.4-alpha)

An **optional** undercut tool is embedded in the AH Sell tab. The initial setting is **off**; default offset is 1 silver per unit. Configure with an exact gold/silver/copper input (up to 9999g 99s 99c) or a convenience slider covering 0–1g in 1s steps. Save `autoUndercutEnabled`, `undercutAmount`, and `undercutExpanded` in `CoinGuardianDB`. All existing vendor-profit settings and minimap behaviors are preserved.

**Data source:** For commodities, `C_AuctionHouse.GetCommoditySearchResultInfo(itemID, 1).unitPrice` from the current native Sell results; for ordinary items, the native `ItemSellFrame:GetBestEntry().buyoutAmount` (uses Blizzard's own matching rules). Use no stale caches. Absent data, a virtual row, or missing buyout means no auto-fill.

**Rules:** Candidate unit buyout = market unit buyout - exact undercut amount; round **down to whole silver** if `C_AuctionHouse.SupportsCopperValues()` is false. Reject nonpositive prices; evaluate the total quantity with `Pricing.Evaluate`, and apply only if the net after AH commission meets the vendor-profit threshold. Reject buyout prices less than/equal to the player's existing nonzero starting bid. Change only the native `sell.PriceInput:SetAmount(candidate)`, not the Post button. Preserve manually changed prices after any automatic fill. Only an explicit Apply Price click is allowed to override a manual price.

**QA:** Test live current market data, no results, bid-only auctions, item level and suffix selection, commodities, unit-price rounding, manual overrides, saved input settings, slider / direct inputs, exact-vendor-profits, and changes to the 50% default threshold. In-game verification remains required.

## Premium compact Sell-tab layout (0.1.5-alpha)

**Complaint addressed:** the Sell tab lost too much native listing space when the footer occupied 180px to 313px. The standard footer is now 76px and provides meaningful net-profit information even while collapsed. The two inline detail views are exclusive: `details` (200px) and `undercut` (206px). Toggle either button to collapse, or switch directly between them. All original economic computations and exact undercut controls remain available without extra pop-out windows.

The mode is stored in `CoinGuardianDB.panelMode`, and a one-time `compactLayoutVersion=1` migration resets the previous `undercutExpanded` layout to compact. Editing the native sell UI never alters protected posting calls. Persist and restore Blizzard's original result-list anchors on mode changes, closing the auctioneer, switching away from Sell, or disabling Coin Guardian.

**QA:** Verify small/large UI scales, no native Sell button obstruction, result list behavior, 76/200/206px heights, ability to enter 1 copper, saved mode, and cross-addon compatibility.
