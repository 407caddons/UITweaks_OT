# WoW Lua Code Review — 2026-11-27

(Updated from the 2026-04-28 baseline.)

Each item is marked:
- **[carryover]**: still present from the baseline
- **[new]**: found this pass
- **[fixed]**: resolved since the baseline
- **[withdrawn]**: a baseline item that no longer applies or was wrong

Items marked **[uncommitted]** exist only in the pending `ObjectiveTracker.lua` working-tree diff (Alt+click favorites). Line numbers refer to the working tree, which includes that diff.

Focus this pass: performance, readability, memory leaks.

**Later the same day (feature work, see features.md):** items resolved by that work are marked **[fixed later]** below. Line numbers in the rest of this file are from *before* that work, so they're now approximate.

## Critical (would cause errors or taint in-game)

None found this pass. Every Critical item from the baseline has been resolved (see **Fixed since baseline**).

## Warning (likely bugs or violations)

- **ObjectiveTracker.lua:2798-2800: "Click to complete quest" is unclickable in the Campaign Quests section [new]**
  - `RenderOneCampaignQuest` adds the row with `isObjective = true`. `AddLine` then calls `btn:EnableMouse(false)` for objective rows (line 1116), so the row is dead text.
  - The Quests-section copy in `RenderSingleQuest` (2163-2171) explicitly re-enables the mouse and sets an `OnClick`. The campaign copy doesn't.
  - Clicking the quest title still works, because `OnQuestClick` handles auto-complete. That's why this is easy to miss.
  - This is a concrete case of the duplicated-renderer drift flagged in the baseline (see Readability).
  - Fix: share one renderer (preferred), or mirror the `EnableMouse(true)` + `OnClick` lines.

- **ObjectiveTracker.lua:1033, 2968, 3102-3104: an empty tracker flips state twice on every content event [new]**
  - When the tracker is locked and has no content, its state is `"empty-hidden"`.
  - Each content event goes through `ScheduleUpdateContent`, which sets `trackerContentKnown = false`. When `UpdateContent` runs, `ApplyTrackerState()` re-evaluates to `"visible"`. Since that differs from the current state, it calls:
    - `trackerFrame:Show()`
    - `SyncContentTickers` (cancels and recreates the tickers)
    - `SyncTrackerEvents` (`UnregisterAllEvents` plus about 29 `RegisterEvent` calls)
  - After rendering nothing, the second `ApplyTrackerState()` flips back to `"empty-hidden"` and repeats all of that in reverse.
  - Result: with nothing tracked (common in dungeons), every `QUEST_LOG_UPDATE`, `SUPER_TRACKING_CHANGED`, etc. costs two full state transitions.
  - Fix: render without first leaving `"empty-hidden"`, for example:
    - pass a flag so the first `ApplyTrackerState` treats unknown content as "keep current state", or
    - evaluate emptiness once, after rendering into the hidden frame.

- **Core.lua:134-140: default colour tables are aliased into the DB [carryover]**
  - `ApplyDefaults` copies colour tables (those with `.r`) by reference. Until the user changes a colour, `db.sectionHeaderColor` and the others *are* the tables in `Core.DEFAULTS.tracker`.
  - The colour pickers mutate them in place (`shc.r, shc.g, shc.b, shc.a = …`, e.g. TrackerPanel.lua:964).
  - That rewrites the in-memory defaults, so "Reset to Defaults" later in the same session restores the edited colour.
  - Fix: deep-copy colour tables when seeding.

- **ObjectiveTracker.lua:3009-3064 + TrackerPanel.lua:173-200: section-order migration runs every render, and its legacy branch can never run [carryover + new]**
  - **[carryover]** The `travelersLog` / `campaignQuests` insertion and the dedupe pass still run on every `UpdateContent`, allocating `seen` and `deduped` each time. A second copy lives in `TrackerPanel.lua`.
  - **[new]** `ApplyDefaults` treats `sectionOrderList` as a nested table and always creates it at `ADDON_LOADED`. As a result:
    - the `if not orderList` branch (the `oldOrderMap` upgrade from `db.sectionOrder`) is dead;
    - the matching branch at TrackerPanel.lua:173 is dead too;
    - an old profile gets the *new* default list merged in, not its own converted order.
  - Fix: run one migration in `Core.lua` right after `ApplyDefaults`, check `sectionOrder` *before* seeding defaults, then delete both render-time copies.

- **ObjectiveTracker.lua:2246-2273 + 2889-2891: "Temporary Objectives" is still rendered inside `RenderQuests` [carryover]**
  - `sectionRenderers.tempObjectives` is still `function() end`, so moving "Temporary Objectives" in the section-order list has no visible effect.
  - Move the block into a real `RenderTempObjectives`.

- **[fixed later]** Favorites, collapsed groups and the filter now live in the per-character `LunaObjectiveTrackerCharDB`. Turned-in quests are removed from favorites.
- **ObjectiveTracker.lua:161-174, 2867-2887: favorites are never pruned [new, uncommitted]**
  - Nothing removes entries from `db.favoriteQuests` on `QUEST_TURNED_IN` or `QUEST_REMOVED`, so the SavedVariables table grows for the life of the account.
  - `LunaObjectiveTrackerDB` is account-wide (`## SavedVariables`, not `PerCharacter`), so a favorite also applies to any alt that picks up the same questID. The same is true of `collapsed` (zone and campaign keys) and `zoneFilter`.
  - Fix: on `QUEST_TURNED_IN`, clear the ID.
    - On `QUEST_REMOVED`, keep it only if abandon-then-reaccept should preserve it.
    - Consider per-character storage for favorites (see features.md).

## Performance

To measure any of these, wrap `UpdateContent` with `debugprofilestop()` deltas and `collectgarbage("count")` before and after, then trigger a burst of `QUEST_LOG_UPDATE` (e.g. loot a quest item) with 20 or more tracked quests.

- **utils/Secret.lua:71-93 (`WrapQuery`): every facade call allocates two closures and a table [new]**
  - Every `C_QuestLog.*`, `C_TaskQuest.*`, `C_SuperTrack.*` etc. call in the tracker goes through `WrapQuery`.
  - Each call creates the `capture` closure, the anonymous `function(...) return capture(func(...)) end` closure, and the result table.
  - Table results also pay for `Snapshot` (a new `seen` table plus a deep copy).
  - These calls sit in render loops and in sort comparators (below), so a single `UpdateContent` creates a large amount of short-lived garbage. The distance ticker repeats this up to once per second.
  - Fix:
    - hoist `capture` (or a `pack`) to module scope;
    - replace the inner closure with `local result = capture(pcall(func, ...))`, then treat `result[1]` as `ok` and shift.
  - That removes both per-call closures without changing the value boundary.

- **ObjectiveTracker.lua: `C_QuestLog.GetInfo(logIndex)` is deep-copied several times per quest per pass [new]**
  - Full quest-log scans that call it:
    - `BuildTrackerQuestList` (with "show untracked")
    - `RenderQuests` (the temp-objective scan)
    - `CheckCompletionSounds`
  - Per-quest calls:
    - `GetQuestTypePrefix`
    - `GetQuestLevelSuffix`
    - the auto-complete checks in `RenderSingleQuest` / `RenderOneCampaignQuest`
    - `GetQuestZoneName` (header row)
  - Each call snapshots the full info table.
  - Fix: memoise `GetInfo` by log index for the current pass (clear it in `questModel.BeginPass`, which already marks the pass boundary).

- **ObjectiveTracker.lua:752-762, 791-797: sort comparators call wrapped APIs [new]**
  - `sortByDistanceSq`, `sortByTimeLeft` and `sortWatchIndexByDistance` call `GetDistanceSqToQuest` / `GetQuestTimeLeftMinutes` on every comparison. That's O(n log n) wrapped API calls, each with the allocations above.
  - Fix: compute the key once per quest into a scratch table, then sort on it.

- **config/TrackerPanel.lua:65-74 + every slider `OnValueChanged`: slider drags are not coalesced [new]**
  - `UpdateTracker()` runs `UpdateSettings()` synchronously. That calls `SetBackdrop` with a new table, then forces `ApplyTrackerState(true)`, which recreates the tickers and re-registers all events.
  - It also schedules a separate `SafeAfter(0.05, UpdateContent)` for *each* value change.
  - Dragging Width from 300 to 600 runs about 30 settings passes and about 30 full re-renders.
  - Fix: use `RequestSettingsUpdate()` (already keyed and coalesced through `deferred`) plus `ScheduleUpdateContent()`-style throttling, or apply on `OnMouseUp`.

- **ObjectiveTracker.lua:1826-1830: the distance ticker rebuilds the whole tracker [carryover]**
  - Each tick releases and re-acquires every row, reassigns the secure item buttons, and re-queries everything, just to refresh one distance suffix per quest.
  - The metadata rows already have a `combatRefresh` closure that recomputes exactly that text.
  - A ticker that only calls `combatRefresh` on live rows would avoid the full layout pass.

- **ObjectiveTracker.lua: per-pass closure churn [carryover, broadened]**
  - Every `UpdateContent` creates new closures for:
    - every header `ToggleBtn` `OnClick` (1083, 2209, 2840)
    - every metadata, rep, achievement, scenario and Traveler's Log `combatRefresh` (1458, 1471, 2425, 2462, 2601, 2696)
    - `BuildQuestRenderers` (called twice per pass, 2307 and 2884)
    - `RenderFlatQuests` / `RenderByZone`
    - `CriteriaText` / `RenderCriteriaInfo`
  - Store the per-row data as fields (`btn.collapseKey`, `row.refreshKind`, `row.refreshArg`) and use shared file-level handlers.

- **ObjectiveTracker.lua:337-343 (`AcquireItem`): linear scan for a free row [new]**
  - `ReleaseItems` frees *all* rows at the start of a pass, so a running index (`nextFree`, reset in `ReleaseItems`) can replace the O(n) scan. As written, each pass is O(n²) in the row count.

- **ObjectiveTracker.lua:860-870: completion-sound state allocates a table per objective per pass [new]**
  - `prevObjectiveState[questID][j] = { finished = obj.finished }` runs for every objective on every `QUEST_LOG_UPDATE` while objective sounds are enabled.
  - Store the boolean directly: `prevObjectiveState[questID][j] = obj.finished`.

- **ObjectiveTracker.lua:2560-2611: achievement APIs are called twice [new]**
  - `GetAchievementInfo` runs once in the filter loop and again when rendering.
  - `GetAchievementCriteriaInfo` runs once for the "all completed" scan and again per criterion.
  - Cache the first results.

- **ObjectiveTracker.lua:1834-1856: the countdown ticker runs while there's nothing to count [new, nit]**
  - The 1s ticker runs whenever `showQuestCountdown` is on (the default), even with `activeTimerBtns` empty.
  - Start it only when the first timer row is placed.

## Memory Leaks / Unbounded Growth

- **ObjectiveTracker.lua:685-719 (`questLineCache`) [carryover]**
  - Expired entries are never pruned, and each refresh allocates a new `{ str, expiry }`.
  - Reuse the entry table and prune on `ZONE_CHANGED_NEW_AREA`, or key by quest and clear on `QUEST_REMOVED`.

- **`questXPCache` (649) and `repCache` (1391) [new, minor]**
  - Neither is ever pruned. Add both to the existing `QUEST_REMOVED` cleanup at 3268-3294.
  - **[fixed later, partly]** `repCache` and the new `rewardIconCache` are now cleared on `QUEST_REMOVED`. `questXPCache` still isn't.

- **ObjectiveTracker.lua:3246-3258 (`ZONE_CHANGED` pruning) [new]**
  - Allocates `trackedQuestIDs` on every zone/subzone change.
  - Only prunes `prevQuestComplete` entries that also exist in `prevObjectiveState`. That table is empty unless objective sounds are on (default off), so the prune does nothing for `prevQuestComplete` by default.
  - It also drops state for bonus/task quests that `CheckCompletionSounds` deliberately tracks but that aren't in the watch list. A completion in the first update after a subzone change can then miss its sound.
  - Fix: rely on `QUEST_REMOVED` (already handled) and remove this block, or prune both tables against the full set `CheckCompletionSounds` checks.

- **[fixed later, partly]** Favorites are pruned on turn-in and are per character. `collapsed` keys still accumulate, but now per character.
- **Favorites / `collapsed` keys in SavedVariables [new, uncommitted for favorites]**
  - See the Warning above. `collapsed` gains a `zone_<name>` or `campaign_<name>` key for every group the user ever toggles.

## Readability / Maintainability

- **Four copies of "render quest + objectives" [carryover, worse]**
  - The objective loop and auto-complete logic are repeated in:
    - `RenderSingleWQ` (2010)
    - `BuildQuestRenderers.RenderSingleQuest` (2124)
    - the Temporary Objectives block (2249)
    - `RenderOneCampaignQuest` (2759)
  - The campaign copy has already drifted (see Warning).
  - Extract `RenderQuestBody(questID, color, opts)`.
  - **[fixed later, partly]** The objective loop is now shared (`AddQuestObjectives`). The title and auto-complete parts are still duplicated, and the Campaign "Click to complete" bug remains.

- **Three copies of the collapsible group header [new]**
  - `RenderGroupHeader` (2180), the campaign group header (2822-2851) and the `isHeader` path in `AddLine` each acquire a row, style it and wire a toggle closure. Use one helper.

- **ObjectiveTracker.lua:2123-2226: indentation in `BuildQuestRenderers` [new]**
  - The body is indented 12 spaces (left over from being cut out of `RenderQuests`). Re-indent.

- **ObjectiveTracker.lua:1190-1370: about 175 lines of disabled tooltip code [carryover, restated]**
  - The `OnEnter` preview is behind `ENABLE_SHARED_TOOLTIP_PREVIEWS = false`, and the config checkbox is greyed out ("temporarily unavailable").
  - Move it into a file-level function (or delete it until an addon-owned tooltip replaces it) so `AddLine` reads in one screen.
  - `Secret.SafeUnitName` / `SafeUnitClass` are only used there.
  - **[fixed later]** It's now `ShowRowPreview`, a file-level function drawing into an addon-owned tooltip, and the option is enabled again.

- **utils/Secret.lua: unused helpers [carryover]**
  - `SafeUnitNameUnmodified`, `SafeUnitGUID`, `SafeConcat` and `CanAccessSecrets` have no callers.

- **ObjectiveTracker.lua:253-255: duplicated combat check [new, nit]**
  - The second `InCombatLockdown()` check in `OnAchieveClick` is unreachable.

- **ObjectiveTracker.lua:927-929: redundant nil check [new, nit]**
  - `HandleSuperTrackChanged` returns on `currentST == nil` and then tests `currentST and …` again.

- **Core.lua:15 / ObjectiveTracker.lua:3 [carryover]**
  - `addonTable.ObjectiveTracker = {}` is created twice.

- **ObjectiveTracker.lua:5-11 [carryover]**
  - The fallback `SafeAfter` is dead, because Core always loads first.

- **ObjectiveTracker.lua:455-456 [carryover]**
  - `SECTION_SPACING` / `ITEM_SPACING` constants are overwritten from the DB on every render.

- **ObjectiveTracker.lua:646 [carryover, trivial]**
  - `GetLocale()` is called twice in one expression.

- **ObjectiveTracker.lua:1697, 1943 [carryover]**
  - `SetHeight(1)` immediately before `Hide()` is redundant.

- **ObjectiveTracker.lua:3103 [new, nit]**
  - `trackerContentEmpty = ucState.yOffset == -5` depends on the starting offset. A rendered-row counter is sturdier.

- **ObjectiveTracker.lua:3309-3338 [carryover]**
  - Two startup frames (`f` and `hookFrame`) both register `PLAYER_LOGIN` and `PLAYER_ENTERING_WORLD`.
  - `UpdateSettings` (forced state, backdrop rebuild) also re-runs 1s after every loading screen.

- **ObjectiveTracker.lua:1409-1432 (`ReadQuestReputations`) [new, nit]**
  - If nothing was selected beforehand (`previous == 0` or nil), the last quest read stays selected in the quest log.
  - Restore `0` as well.

- **LayoutIntegration.lua [new, nit]**
  - Written as minified one-liners (`local _,addon=...`, chained statements), unlike every other file. Reformat for consistency.

- **config/TrackerPanel.lua [carryover]**
  - About 30 hand-written checkbox blocks and 7 hand-written colour-swatch blocks.
  - `Helpers.CreateConfigCheckbox` and `Helpers.CreateColorSwatch` would remove most of the file, and the swatch helper is the natural place to fix the colour aliasing above.
  - `panel` is still reassigned (now to each `CreatePage` body).
  - Page heights are a hand-tuned table (lines 89-93).

- **config/Helpers.lua:206 [carryover]**
  - `BuildFontList()` (a `GetFonts()` scan) runs at load. Build it on the first font dropdown open instead.

- **config/TrackerPanel.lua:21 [new, nit]**
  - Each checkbox adds its own `OnSizeChanged` hook to the same parent page. One hook per page that refits all labels would do.

- **tests/run.lua:478 [new, nit]**
  - The compile list still includes the retired `utils/MapTaintGuard.lua`. That's harmless, but it implies the file is shipped.

## Notes from the later feature work

- **[new]** `ObjectiveTracker.lua` is close to Lua's 200-local limit for a file's top level: 194 after the feature work, with HEAD at 177. New helpers went into `do` blocks and the `RewardAPI` table to fit. Any further growth needs more grouping, or splitting renderers into their own files.

## Fixed since baseline

- **[fixed]** `ObjectiveTrackerFrame:SetScale(1)` in the disable path has been removed. Native suppression now uses `SetAlpha` plus a visibility state driver with weak side tables.
- **[fixed]** `trackerFrame:Hide()` / `SetSize` / `SetFrameStrata` during combat: `UpdateSettings` now defers itself through `deferred` when in combat, and `ApplyTrackerState` only alpha-fades in combat.
- **[fixed]** `OnDragStop` / resize in combat now defers `StopMovingOrSizing`.
- **[fixed]** M+/raid `Hide()` stacked on an active state driver has been replaced by the `EvaluateTrackerState` / `ApplyTrackerState` state machine.
- **[fixed]** Secure buttons created during combat: item buttons are now a separate `SecureActionButtonTemplate` pool, preallocated (16) and grown only out of combat. Assignment is skipped in combat.
- **[fixed]** `Core.SafeAfter` now runs the callback inside `pcall` and handles secret error values.
- **[fixed]** The `DisableTrackerMouse` recursive walk and its 0.5s ticker are gone.
- **[fixed, partly]** Ticker churn: tickers now only cycle on state changes. However, `UpdateSettings` still forces a state change (see slider coalescing).
- **[fixed]** The "Tooltip Preview" option no longer silently does nothing. It's greyed out and labelled as unavailable.
- **[fixed]** The `timerType` unused-variable nit no longer applies: `timerType` is now used (scenario timers, 2538).

## Withdrawn

- **[withdrawn]** The suggestion to "defer `QuestMapFrame_OpenToQuestDetails` / achievement-frame opens with `C_Timer.After(0)`". It contradicts the project rule: timers defer execution but don't clear taint (`CLAUDE.md`, `utils/Deferred.lua`). The current code calls these directly, out of combat only, which is the documented approach.
- **[withdrawn]** The `GetChecked()` "1 vs boolean" mix. The baseline already rated it "visually fine". The remaining handlers store whatever `GetChecked()` returns and every reader only tests truthiness, so it isn't worth a change on its own. Fold it into the checkbox-helper refactor if that happens.
