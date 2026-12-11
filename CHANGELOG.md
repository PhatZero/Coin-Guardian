# Coin Guardian changelog

## Unreleased

- Initialized the Coin Guardian GitHub repository.
- Added packaging validation and continuous integration scaffolding.
- Added gated GitHub release and CurseForge upload workflows.
- Documented the intended 5% AH commission, vendor comparison, and adjustable profit target.

No in-game addon has been released.

## 0.1.0-alpha (local QA only)

- Added a WoW Forever 1.60.1 addon with read-only Auction House Sell-tab integration.
- Supports both commodities and item listings using the modern sell controls.
- Shows price, 5% cut, net proceeds, vendor comparison, profit, minimum asking price, and deposit.
- Warns when a vendor pays more, and only recommends AH when the net profit threshold is met.
- Added a saved 0–200% minimum-profit slider, default 50%, and a reset button.
- Added slash commands `/cg`, `/cg margin`, `/cg reset`, `/cg show`, `/cg hide`, and `/cg status`.
- Added Lua mock tests and Python packaging tests.

This is not a public release. In-game QA is still required.

## 0.1.1-alpha (local QA only)

- Added a gold coin and shield button on the round minimap's outer rim.
- Added edge-constrained dragging and saved position across `/reload`.
- Preserves the ring position during minimap resizes and handles square minimap layouts.
- Left-click opens or closes Coin Guardian; right-click opens the profit settings.
- Added a tooltip with the current minimum profit requirement.
- Added `/cg minimap show`, `hide`, and `reset` commands.
- Added Lua 5.1 regression tests for minimap positioning, dragging, and persistence.

This build is for local in-game QA only.

## 0.1.2-alpha (local QA only)

- Moved Coin Guardian's profit breakdown into the **existing Auction House Sell tab** instead of a separate floating window.
- Reserves space in the native results list for a compact footer while preserving the original posting controls.
- Restores the original Auction House layout when leaving the Sell tab or hiding Coin Guardian.
- Keeps vendor comparison, the 5% AH fee, net proceeds, profit warning, deposit, and adjustable saved 0–200% target inside the Sell tab.
- Minimap button and slash commands open or hide the inline section. Outside the AH, they explain where to find it instead of creating a window.
- Expanded mock QA to test tab transitions, normal and commodity selling, and original list-anchor restoration.

No public GitHub release or CurseForge publication.

## 0.1.3-alpha (local QA only)

- Fixed compatibility with EllesmereUI's minimap addon-button flyout.
- Coin Guardian no longer calls `SetShown` every refresh, preventing the flyout from repeatedly losing ownership of the icon.
- Once EllesmereUI takes control of Coin Guardian's button, Coin Guardian stops overriding the flyout's position, size and drag behavior.
- Normal round-minimap edge positioning and dragging are retained when EllesmereUI is not managing the button.
- Added a consistent coin icon reference for addon button collectors, and a tooltip that explains which UI controls the position.
- Added regression tests for flyout reparenting, ungrouped buttons, manager activation, repeat visibility calls, explicit hide/show, and minimap resizing.

**Local testing only.** No GitHub release or CurseForge upload.

## 0.1.4-alpha (local QA only)

- Added an expandable **Undercut options** section inside the existing Auction House Sell tab.
- Optionally auto-fills the native buyout/unit price from the **lowest matching visible competitor listing**, minus a configurable amount.
- Added **0–1g quick slider in 1s increments** and precise **gold/silver/copper input** (including 1c).
- Added **Apply Price** for one-click manual prefilling even when automatic mode is off.
- Added a safety check against the configured post-cut vendor-profit target; prices that would fall below the target are **not applied**.
- Preserves manually entered prices, respects auction bid constraints, and never posts auctions automatically.
- Handles absent live results and servers that do not support copper listing prices; settings persist across /reload.
- Expanded UI and copper-math mocks for price selection, safe posting limits, manual overrides and controls.

Not published to CurseForge or GitHub Releases; **local QA only**.

## 0.1.5-alpha (local QA only)

- Redesigned the Auction House Sell-tab addon to use a **76px compact summary** by default, rather than a 180px permanent block.
- The main strip retains the recommendation, net proceeds, profit/loss versus vendor, 50% target, and auto-undercut on/off indicator.
- Added exclusive inline **Breakdown** and **Undercut** views instead of stacking both sections.
- Breakdown is 200px and includes every original profit metric, deposit and saved margin slider.
- Undercut is 206px and keeps auto-toggle, precise gold/silver/copper entry, quick slider, and Apply Price.
- Results list is resized only for the selected mode and returns to its original layout when the addon hides or the Auction House closes.
- Existing users' previous expanded footer settings are migrated once to the new compact view; subsequent view choice is preserved after /reload.
- Added mock tests for heights, default mode, exclusive panels, warnings, migration and restored anchors.

Local QA only; no GitHub release or CurseForge publication.
