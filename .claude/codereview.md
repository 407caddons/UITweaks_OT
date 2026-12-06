# WoW Lua Code Review — 2026-12-06

(Updated from the 2026-12-05 pass. Code is at v1.7.1 plus uncommitted memory fixes.)

Each item is marked:
- **[carryover]**: still present from the previous pass
- **[new]**: found this pass
- **[fixed]**: resolved since the previous pass
- **[withdrawn]**: no longer applies or was wrong

Line numbers are for the current tree. Focus: performance, readability, memory leaks.

## What changed since the last pass

- **2026-12-06:** v1.7.0 (idle fade, sort modes, type filters, bonus bars, group menu, keybinds) and v1.7.1 (two-column settings, guards for optional Blizzard globals) shipped. `ObjectiveTracker.lua` is 3,448 lines, 184 of 200 top-level locals.
- Memory pass (after a 15 MB reading in the addon list): `Secret.WrapQuery` no longer allocates closures per call, and the XP and quest-line caches are cleared on `QUEST_REMOVED` (see Performance and Leaks). No unbounded growth was found. Most of the reading is short-lived garbage from snapshotting API results.
- Everything below the 2026-12-05 pass was re-checked against the tree. Items not marked otherwise are still present.

### Earlier (2026-12-05)

- `ObjectiveTracker.lua` was split. It went from ~3,600 lines to 3,239, and top-level locals went from 194 to 175.
  - `utils/QuestRewards.lua` holds reputation text, reward icons, the WQ icon and `WithSelectedQuest`.
  - `utils/RowPreview.lua` holds the hover tooltip.
  - `config/TrackerPanel.lua` shrank from ~1,300 to 86 lines. The settings live in `config/pages/*.lua` (one per page) plus `config/TrackerWidgets.lua`.
- Tests: `tests/rewards.lua`, `tests/preview.lua` and `tests/panel.lua` (own Lua state, fires all 208 control handlers, checks both TOCs list identical files).
- Taint investigation: the `SetPassThroughButtons` blocked-action errors were blamed on this addon but come from OpenMap and other map-pin addons (see `Logs/taint.log`). Nothing in this addon needed changing.

## Critical (would cause errors or taint in-game)

None found.

## Warning (likely bugs or violations)

- **[fixed]** The Campaign "Click to complete quest" row is now clickable: all renderers share `AddAutoCompleteLine` / `IsAutoCompleteQuest`, and the duplicate blocks are gone.
- ~~**ObjectiveTracker.lua:2691: "Click to complete quest" is unclickable in the Campaign Quests section [carryover]**~~ (fixed, see above)
  - `RenderOneCampaignQuest` adds the row with `isObjective = true`, and `AddLine` disables the mouse for those rows. The Quests copy (2076-2084) re-enables it and sets `OnClick`. The campaign copy doesn't.
  - Clicking the quest title still auto-completes, so it is easy to miss.
  - Fix: extract the auto-complete block (identical in both places, 2065-2087 and 2678-2693) into one `AddAutoCompleteLine(questID)` helper. That fixes the bug and removes the duplicate.

- **ObjectiveTracker.lua:1739, 2993-2994: an empty tracker flips state twice on every content event [carryover]**
  - `ScheduleUpdateContent` sets `trackerContentKnown = false` (1168, 1860, 3010). The next `ApplyTrackerState()` then sees `"visible"`, reshows the frame and re-syncs tickers and events. After rendering nothing it flips back to `"empty-hidden"`.
  - With nothing tracked (common in dungeons), each `QUEST_LOG_UPDATE` costs two full transitions.
  - Fix: don't clear `trackerContentKnown` when scheduling. Only clear it when the tracker is `"visible"` and about to be recomputed, or render into the hidden frame and evaluate once.

- **Core.lua:145-153: default colour tables are aliased into the DB [carryover]**
  - `ApplyDefaults` treats tables with `.r` as leaves and assigns them by reference. Until a colour is edited, `db.<colour>` *is* the table in `DEFAULTS`.
  - The colour pickers mutate in place (`config/pages/Colors.lua`), so a later "Reset to Defaults" in the same session restores the edited colour.
  - Fix: copy colour tables when seeding (`{ r = v.r, g = v.g, b = v.b, a = v.a }`).

- **ObjectiveTracker.lua:2905-2935 (section-order migration) [carryover]**
  - The `travelersLog` / `campaignQuests` insertion and dedupe run on every `UpdateContent`. The legacy `db.sectionOrder` branch can't run, because `ApplyDefaults` always creates `sectionOrderList` first.
  - Fix: one migration in `Core.lua`, run before seeding defaults. Delete the render-time copies.

- **ObjectiveTracker.lua:2160-2190 + 2783: "Temporary Objectives" is rendered inside `RenderQuests` [carryover]**
  - `sectionRenderers.tempObjectives` is `function() end`, so reordering it in settings does nothing. Move it into its own renderer.

- **config/TrackerPanel.lua:26-35: slider drags are not coalesced [carryover]**
  - `UpdateTracker()` runs `UpdateSettings()` synchronously (backdrop rebuild, forced state change, tickers and events re-registered), then `SafeAfter(0.05, UpdateContent)` per value change.
  - Dragging a slider through a wide range runs dozens of settings passes and re-renders. `RequestSettingsUpdate()` and `ScheduleUpdateContent()` already coalesce. The panel should call those.
  - Since the config split, `UpdateTracker` is the single function passed to all pages (`ctx.UpdateTracker`), so this is now a one-place fix.

## Performance

To measure, wrap `UpdateContent` with `debugprofilestop()` and `collectgarbage("count")`, then trigger a burst of `QUEST_LOG_UPDATE` with 20+ tracked quests.

- **[fixed] `utils/Secret.lua` `WrapQuery`: two closures per call.** `capture` and a `callCaptured` helper are now module-level, and the wrapper calls `pcall(callCaptured, func, ...)`. The result table (and `Snapshot` for table results) is still allocated per call by design.
- **utils/QuestRewards.lua:153 [carryover]**
  - `GetWorldQuestIcon` still builds a closure per call (`pcall(function() return RewardAPI.NumRewards(questID) end)`). Call `pcall(RewardAPI.NumRewards, questID)` instead.

- **`C_QuestLog.GetInfo(logIndex)` is deep-copied repeatedly per pass [carryover]**
  - Callers now: 205, 680, 694, 988, 1153, 1553, 1580, 2327. **[new]** 1580 is `IsHiddenByTypeFilter`, which runs for every quest on each filter pass whenever a type filter is on, so the repeated copies got a bit worse.
  - Memoise by log index, cleared in `questModel.BeginPass`.

- **ObjectiveTracker.lua:955-961, 2214-2216: world-quest comparators call wrapped APIs [carryover, narrowed]**
  - Quest sorting is now fixed: `SortQuestList` computes each key once. `sortByDistanceSq` / `sortByTimeLeft` still call the API on every comparison for world quests. Use the same decorate-sort-undecorate approach.

- **ObjectiveTracker.lua:1760: the distance ticker rebuilds the whole tracker [carryover]**
  - Each tick re-renders everything to refresh one suffix per quest. Metadata rows already have a `combatRefresh` closure that recomputes it. A ticker that only runs those would avoid the layout pass.

- **Per-pass closure churn [carryover]**
  - New closures per pass for header toggles, `combatRefresh` handlers, `BuildQuestRenderers` (twice), `RenderFlatQuests` / `RenderByZone`, and the completion button handler (2079). Store data on the row (`btn.collapseKey`, `row.refreshKind`) and use shared handlers.

- **ObjectiveTracker.lua:488-494 (`AcquireItem`): linear scan for a free row [carryover]**
  - `ReleaseItems` frees every row each pass, so a running `nextFree` index would make acquisition O(1).

- **ObjectiveTracker.lua:1102-1111: completion-sound state allocates a table per objective per pass [carryover]**
  - Store the boolean directly, not `{ finished = ... }`.

- **Achievement APIs are called twice (filter loop and render) [carryover]**
  - Cache the first results.

- **ObjectiveTracker.lua:1768: the countdown ticker runs with nothing to count [carryover, nit]**
  - Start it when the first timer row is placed. `activeTimerBtns` is often empty.

- **config/Helpers.lua:174, 220: `BuildFontList()` runs at load [carryover]**
  - It scans every registered font even if the user never opens the font settings. Build lazily on first open (the Fonts page now exists as its own builder, so it can ask for the list when it is built).

- **[new, nit] The idle-fade ticker (`FadeTick`, 20 per second) keeps running while the tracker is hidden or empty.**
  - It is only started with the option on and does an `IsMouseOver` call per tick, so the cost is small. It could stop itself when `trackerBody` isn't shown and restart from `UpdateSettings`.

- **[new, nit] The settings scroll position is written to the saved variables on every scroll event.**
  - Cheap (a number assignment), but it could be saved on `OnHide` instead.

## Memory Leaks / Unbounded Growth

- **[fixed]** `questLineCache` entries are reused (`SetQuestLineCache`) and both it and `questXPCache` are cleared by `ForgetQuestCaches` on `QUEST_REMOVED`.

- **[verified] No other unbounded growth.** The new code retains nothing between passes: group-menu data on rows (`groupLabel`, `groupQuests`) is cleared in `ReleaseItems`, the sort key table is wiped after each sort, and the tickers are cancelled when their option or state turns off.

- **[fixed]** `repCache` and `rewardIconCache` now live in `QuestRewards` and are cleared by `QuestRewards.Forget(questID)` on `QUEST_REMOVED`.

- **ObjectiveTracker.lua:3347-3358 (`ZONE_CHANGED` pruning) [carryover]**
  - Allocates `trackedQuestIDs` on every zone change and only prunes `prevObjectiveState`, which is empty unless objective sounds are on. It also drops state for bonus/task quests that aren't in the watch list, which can cost a completion sound right after a subzone change.
  - Rely on `QUEST_REMOVED`, or prune against the full set `CheckCompletionSounds` checks.

- **`collapsed` keys in `LunaObjectiveTrackerCharDB` [carryover, minor]**
  - A `zone_<name>` / `campaign_<name>` key is added for every group ever toggled. Now per character, so it grows slowly. Prune keys with no matching group on login if it ever matters.

## Readability / Maintainability

- **Duplicated renderers [carryover, partly fixed]**
  - The objective loop is shared (`AddQuestObjectives`). The title and auto-complete blocks are still copied in `RenderSingleQuest`, `RenderOneCampaignQuest`, `RenderSingleWQ` and the Temporary Objectives block. See the Campaign bug above.

- **Three copies of the collapsible group header [carryover]**
  - `RenderGroupHeader`, the campaign group header and the `isHeader` path in `AddLine`.

- **ObjectiveTracker.lua `BuildQuestRenderers`: body indented 12 spaces [carryover]**

- **[fixed]** The ~175 lines of disabled tooltip code are now `utils/RowPreview.lua` (tested).
- **[fixed]** `ReadQuestReputations` and the reward readers moved to `utils/QuestRewards.lua` with tests.
- **[fixed]** `config/TrackerPanel.lua` is no longer one 1,300-line function. Each page builds itself, and a panel test covers all handlers.

- **utils/Secret.lua: unused helpers [carryover]**
  - `SafeUnitNameUnmodified` (153), `SafeUnitGUID` (175), `SafeConcat` (185), `CanAccessSecrets` (30) have no callers. `SafeUnitName` and `SafeUnitClass` are used only by `RowPreview`.

- **utils/QuestRewards.lua:42 [carryover, nit]**
  - `WithSelectedQuest` restores the previous selection only when `previous ~= 0`. If nothing was selected before, the quest read last stays selected. Pass `0` back as well (if the API accepts it), or `C_QuestLog.SetSelectedQuest(0)`. The same applies to `RepDebug.lua:109`.

- **ObjectiveTracker.lua:3-11 [carryover]**
  - The fallback `SafeAfter` is dead, because `Core` loads first. `addonTable.ObjectiveTracker = {}` is also created in `Core.lua`.

- **ObjectiveTracker.lua:1631, 1877 [carryover]**
  - `SetHeight(1)` immediately before `Hide()` is redundant.

- **ObjectiveTracker.lua:2994 [carryover, nit]**
  - `trackerContentEmpty = ucState.yOffset == -5` depends on the starting offset. A rendered-row counter is sturdier.

- **LayoutIntegration.lua [carryover, nit]**
  - Written as minified one-liners, unlike every other file.

- **config/TrackerWidgets.lua:18 [carryover, nit]**
  - Each checkbox adds its own `OnSizeChanged` `HookScript` to the same parent page. One hook per page would do.

- **tests/run.lua:924 [carryover, nit]**
  - The compile list still includes the retired `utils/MapTaintGuard.lua`.

- **[nit] `ObjectiveTracker.lua` is 3,448 lines and at 184 of 200 locals (it was 3,239 and 175 on 2026-12-05).** Roughly 11 locals of headroom are left, so the next feature should start with one of these splits.
  - Natural next splits, in order of safety:
    1. Section renderers (Traveler's Log, achievements, scenario/WQ, campaign) into `utils/` files, each taking the shared `AddLine` / state as an injected table (as `RowPreview.New` does).
    2. The completion-sound logic (`CheckCompletionSounds`, `prev*` tables) into `utils/Sounds.lua`. It is pure state plus `PlaySoundFile`, so it can be unit tested.
    3. Native tracker suppression stays put for now. Isolating it was deferred on purpose because it is the main taint-sensitive code (add a call-order test first, then move it unchanged).

## Fixed since the baseline (earlier passes)

- `ObjectiveTrackerFrame:SetScale(1)` removed. Native suppression uses `SetAlpha` plus a visibility state driver with weak side tables.
- Combat-unsafe `Hide` / `SetSize` / `SetFrameStrata` are deferred through the `deferred` queue.
- Secure item buttons are a preallocated `SecureActionButtonTemplate` pool, grown only out of combat.
- `Core.SafeAfter` runs callbacks in `pcall` and handles secret error values.
- The recursive mouse-disable walk and its ticker are gone.

## Withdrawn

- **[withdrawn]** "Defer `QuestMapFrame_OpenToQuestDetails` / achievement-frame opens with `C_Timer.After(0)`": timers don't clear taint (`CLAUDE.md`).
- **[withdrawn]** The `GetChecked()` "1 vs boolean" mix: every reader tests truthiness only.
- **[withdrawn]** Any attempt to shield the addon from the `SetPassThroughButtons` map errors. Those errors come from other addons (OpenMap, RXPGuides and the map-pin libraries). The old `MapTaintGuard` made it worse. Offer a setting to turn off left-click "open quest details" and "Show on map" instead (see features.md).
