# WoW Lua Code Review — 2026-12-07

(Updated from the 2026-12-06 pass. Code is at v1.8.0.)

Each item is marked:
- **[carryover]**: still present from the previous pass
- **[new]**: found this pass
- **[fixed]**: resolved (these are collected at the end, under "Fixed / done")
- **[withdrawn]**: no longer applies or was wrong (also at the end)

Open items come first, fixed ones last, so the top of the file is what still needs work. Line numbers are for the current tree. Where an item has no new line number, it was not re-measured; `ObjectiveTracker.lua` grew by roughly 100 lines in the v1.7.x work, so older numbers are about that far off. Focus: performance, readability, memory leaks.

## What changed since the last pass

- **v1.8.0 shipped:** the quest arrow (`utils/WaypointArrow.lua`, 357 lines, plus `config/pages/Arrow.lua`, `media/arrow.tga`, `tests/arrow.lua`). It adds no top-level locals to `ObjectiveTracker.lua`, which is 3,450 lines and at 184 of 200.
- **v1.7.2 shipped:** the memory cleanups (see "Fixed / done").
- The arrow findings from this pass were fixed the same day (see "Fixed after v1.8.0"). Everything else was re-checked by search, and items not marked otherwise are still present.

## Critical (would cause errors or taint in-game)

None found. The arrow creates one plain addon frame and reads only C-side map and quest data through `pcall` + `Secret.CanAccessValue`. It never touches a Blizzard frame, and nothing runs from a Blizzard-secure path.

## Warning (likely bugs or violations)

- **ObjectiveTracker.lua:1275, 2061, 3220, 3327: an empty tracker flips state twice on every content event [carryover]**
  - `ScheduleUpdateContent` sets `trackerContentKnown = false`. The next `ApplyTrackerState()` then sees `"visible"`, reshows the frame and re-syncs tickers and events. After rendering nothing it flips back to `"empty-hidden"`.
  - With nothing tracked (common in dungeons), each `QUEST_LOG_UPDATE` costs two full transitions.
  - Fix: don't clear `trackerContentKnown` when scheduling. Only clear it when the tracker is `"visible"` and about to be recomputed, or render into the hidden frame and evaluate once.

- **Core.lua:145-153 (`ApplyDefaults`): default colour tables are aliased into the DB [carryover]**
  - `ApplyDefaults` treats tables with `.r` as leaves and assigns them by reference. Until a colour is edited, `db.<colour>` *is* the table in `DEFAULTS`.
  - The colour pickers mutate in place (`config/pages/Colors.lua`), so a later "Reset to Defaults" in the same session restores the edited colour.
  - Fix: copy colour tables when seeding (`{ r = v.r, g = v.g, b = v.b, a = v.a }`).

- **ObjectiveTracker.lua:3064-3090 (section-order migration) [carryover]**
  - The `travelersLog` / `campaignQuests` insertion and dedupe run on every `UpdateContent`. The legacy `db.sectionOrder` branch can't run, because `ApplyDefaults` always creates `sectionOrderList` first.
  - Fix: one migration in `Core.lua`, run before seeding defaults. Delete the render-time copies.

- **ObjectiveTracker.lua:2343 + 2943: "Temporary Objectives" is rendered inside `RenderQuests` [carryover]**
  - `sectionRenderers.tempObjectives` is `function() end`, so reordering it in settings does nothing. Move it into its own renderer.

- **config/TrackerPanel.lua:27: slider drags are not coalesced [carryover]**
  - `UpdateTracker()` runs `UpdateSettings()` synchronously (backdrop rebuild, forced state change, tickers and events re-registered), then `SafeAfter(0.05, UpdateContent)` per value change.
  - **[new]** `UpdateSettings` now also calls `WaypointArrow.Refresh()`, which restyles the arrow and resets its caches, so each slider tick does a bit more.
  - Dragging a slider through a wide range runs dozens of settings passes and re-renders. `RequestSettingsUpdate()` and `ScheduleUpdateContent()` already coalesce. The panel should call those. `UpdateTracker` is the single function passed to all pages (`ctx.UpdateTracker`), so this is a one-place fix.

## Performance

To measure, wrap `UpdateContent` with `debugprofilestop()` and `collectgarbage("count")`, then trigger a burst of `QUEST_LOG_UPDATE` with 20+ tracked quests.

- **utils/QuestRewards.lua:153: `GetWorldQuestIcon` still builds a closure per call [carryover]**
  - `pcall(function() return RewardAPI.NumRewards(questID) end)`. Call `pcall(RewardAPI.NumRewards, questID)` instead.

- **`C_QuestLog.GetInfo(logIndex)` is deep-copied repeatedly per pass [carryover]**
  - Callers (older numbering, about 100 lines lower than now): 205, 680, 694, 988, 1153, 1553, 1580, 2327. `IsHiddenByTypeFilter` runs for every quest on each filter pass whenever a type filter is on.
  - Memoise by log index, cleared in `questModel.BeginPass`.

- **ObjectiveTracker.lua:955-967: world-quest comparators call wrapped APIs [carryover, narrowed]**
  - Quest sorting is fixed: `SortQuestList` computes each key once. `sortByDistanceSq` / `sortByTimeLeft` still call the API on every comparison for world quests. Use the same decorate-sort-undecorate approach.

- **ObjectiveTracker.lua:1915: the distance ticker rebuilds the whole tracker [carryover]**
  - Each tick re-renders everything to refresh one suffix per quest. Metadata rows already have a `combatRefresh` closure that recomputes it. A ticker that only runs those would avoid the layout pass.

- **Per-pass closure churn [carryover]**
  - New closures per pass for header toggles, `combatRefresh` handlers, `BuildQuestRenderers` (twice), `RenderFlatQuests` / `RenderByZone`, and the completion button handler. Store data on the row (`btn.collapseKey`, `row.refreshKind`) and use shared handlers.

- **ObjectiveTracker.lua:488 (`AcquireItem`): linear scan for a free row [carryover]**
  - `ReleaseItems` frees every row each pass, so a running `nextFree` index would make acquisition O(1).

- **ObjectiveTracker.lua:1103-1111: completion-sound state allocates a table per objective per pass [carryover]**
  - Store the boolean directly, not `{ finished = ... }`.

- **Achievement APIs are called twice (filter loop and render) [carryover]**
  - Cache the first results.

- **ObjectiveTracker.lua:1923: the countdown ticker runs with nothing to count [carryover, nit]**
  - Start it when the first timer row is placed. `activeTimerBtns` is often empty.

- **config/Helpers.lua:174, 220: `BuildFontList()` runs at load [carryover]**
  - It scans every registered font even if the user never opens the font settings. Build lazily on first open (the Fonts page is its own builder, so it can ask for the list when it is built).

- **ObjectiveTracker.lua:2007 (`FadeTick`, 20 per second) keeps running while the tracker is hidden or empty [carryover, nit]**
  - It is only started with the option on and does an `IsMouseOver` call per tick, so the cost is small. It could stop itself when `trackerBody` isn't shown and restart from `UpdateSettings`.

- **The settings scroll position is written to the saved variables on every scroll event [carryover, nit]**
  - Cheap (a number assignment), but it could be saved on `OnHide` instead.

## Memory Leaks / Unbounded Growth

- **[verified] No unbounded growth found, including in the new arrow.**
  - The arrow owns one frame, one texture, one font string and one ticker (cancelled when the option or addon is turned off). `basisCache` is keyed by map ID, so it is bounded by the number of maps the player visits (a few dozen numbers each). The 20 Hz tick does allocate short-lived tables (see Performance), but nothing is retained.

- **ObjectiveTracker.lua:3349-3360 (`ZONE_CHANGED` pruning) [carryover]**
  - Allocates `trackedQuestIDs` on every zone change and only prunes `prevObjectiveState`, which is empty unless objective sounds are on. It also drops state for bonus/task quests that aren't in the watch list, which can cost a completion sound right after a subzone change.
  - Rely on `QUEST_REMOVED`, or prune against the full set `CheckCompletionSounds` checks.

- **`collapsed` keys in `LunaObjectiveTrackerCharDB` [carryover, minor]**
  - A `zone_<name>` / `campaign_<name>` key is added for every group ever toggled. Now per character, so it grows slowly. Prune keys with no matching group on login if it ever matters.

## Readability / Maintainability

- **Duplicated renderers [carryover, partly fixed]**
  - The objective loop is shared (`AddQuestObjectives`) and so is the auto-complete row (`AddAutoCompleteLine`). The title blocks are still copied in `RenderSingleQuest`, `RenderOneCampaignQuest`, `RenderSingleWQ` and the Temporary Objectives block.

- **Three copies of the collapsible group header [carryover]**
  - `RenderGroupHeader` (2274), the campaign group header and the `isHeader` path in `AddLine`.

- **ObjectiveTracker.lua `BuildQuestRenderers`: body indented 12 spaces [carryover]**

- **utils/Secret.lua: unused helpers [carryover]**
  - `SafeUnitNameUnmodified` (158), `SafeUnitGUID` (180), `SafeConcat` (190), `CanAccessSecrets` (30) have no callers. `SafeUnitName` and `SafeUnitClass` are used only by `RowPreview`.

- **utils/QuestRewards.lua:42 [carryover, nit]**
  - `WithSelectedQuest` restores the previous selection only when `previous ~= 0`. If nothing was selected before, the quest read last stays selected. Pass `0` back as well (if the API accepts it), or `C_QuestLog.SetSelectedQuest(0)`. The same applies to `RepDebug.lua:109`.

- **ObjectiveTracker.lua:3-11 [carryover]**
  - The fallback `SafeAfter` is dead, because `Core` loads first. `addonTable.ObjectiveTracker = {}` is also created in `Core.lua`.

- **ObjectiveTracker.lua:1786, 2078 [carryover]**
  - `SetHeight(1)` immediately before `Hide()` is redundant.

- **ObjectiveTracker.lua:3156 [carryover, nit]**
  - `trackerContentEmpty = ucState.yOffset == -5` depends on the starting offset. A rendered-row counter is sturdier.

- **LayoutIntegration.lua [carryover, nit]**
  - Written as minified one-liners, unlike every other file. It is now 51 lines and also registers the arrow, so it is worth reformatting the next time it is touched.

- **config/TrackerWidgets.lua:18 [carryover, nit]**
  - Each checkbox adds its own `OnSizeChanged` `HookScript` to the same parent page. One hook per page would do.

- **tests/run.lua:925 [carryover, nit]**
  - The compile list still includes the retired `utils/MapTaintGuard.lua`.

- **[new, nit] `media/arrow.tga` has no generator in the repo.**
  - It was produced by a throwaway script (64x64, 32-bit, an antialiased arrowhead). If the shape is ever changed, keep the script (for example `tools/make_arrow.py`) so it can be regenerated. There is no `.pkgmeta`, so the media file ships as-is.

- **[nit] `ObjectiveTracker.lua` is 3,450 lines and at 184 of 200 locals.** Roughly 11 locals of headroom are left, so the next feature that lives in this file should start with one of these splits. The arrow shows the cheaper route: new features can live in their own `utils/` file and add no locals here.
  - Natural next splits, in order of safety:
    1. Section renderers (Traveler's Log, achievements, scenario/WQ, campaign) into `utils/` files, each taking the shared `AddLine` / state as an injected table (as `RowPreview.New` does).
    2. The completion-sound logic (`CheckCompletionSounds`, `prev*` tables) into `utils/Sounds.lua`. It is pure state plus `PlaySoundFile`, so it can be unit tested.
    3. Native tracker suppression stays put for now. Isolating it was deferred on purpose because it is the main taint-sensitive code (add a call-order test first, then move it unchanged).

## Not verified in-game

- The flat arrow texture (a full client restart is needed to load a new texture file) and the arrow on the Forever client, where `GetNextWaypoint`, `GetNextWaypointForMap` or `GetWorldPosFromMapPos` may be missing, which gives distance only.
- Taint: check `Logs/taint.log` after a `/reload` with the arrow enabled. The mocks cannot show it.

---

# Fixed / done (kept as a record)

## Fixed after v1.8.0 (2026-12-07, unreleased)

- **[fixed]** Arrow recomputed everything 20 times a second. The quest's target (`FindTarget`, including the `GetQuestsOnMap` fallback) is now cached for one second per quest and map; only position, facing and the two world-position calls run per tick.
- **[fixed]** A failed map-axis measurement was cached forever. It is now retried after 30 seconds.
- **[fixed]** The arrow now follows "hide in M+" and "hide in raid" as well as "hide in combat". (It still ignores idle fade, on purpose: it is a small indicator.)
- **[fixed]** The ticker slows to 0.5s while the arrow is hidden (no quest, combat, instance) and returns to 0.05s when there is something to show.
- **[fixed]** The stale comment above `lastReason`, and the Interface number in `.claude/CLAUDE.md`.
- Tests: `tests/arrow.lua` covers the target cache, the tick rate and the raid rule, with a fake clock.

## Fixed in v1.7.2 / v1.8.0 (2026-12-06 and 2026-12-07)

- **[fixed]** `utils/Secret.lua` `WrapQuery` allocated two closures per call. `capture` and `callCaptured` are now module-level, and the wrapper calls `pcall(callCaptured, func, ...)`. The result table (and `Snapshot` for table results) is still allocated per call by design.
- **[fixed]** `questLineCache` entries are reused (`SetQuestLineCache`), and both it and `questXPCache` are cleared by `ForgetQuestCaches` on `QUEST_REMOVED`.
- **[fixed]** `repCache` and `rewardIconCache` now live in `QuestRewards` and are cleared by `QuestRewards.Forget(questID)` on `QUEST_REMOVED`.
- **[fixed]** The Campaign "Click to complete quest" row is clickable. All renderers share `AddAutoCompleteLine` / `IsAutoCompleteQuest`, and the duplicate blocks are gone.
  - ~~"Click to complete quest" is unclickable in the Campaign Quests section~~: `RenderOneCampaignQuest` added the row with `isObjective = true`, and `AddLine` disables the mouse for those rows. Clicking the quest title still auto-completed.
- **[fixed]** The ~175 lines of disabled tooltip code are now `utils/RowPreview.lua` (tested).
- **[fixed]** `ReadQuestReputations` and the reward readers moved to `utils/QuestRewards.lua` with tests.
- **[fixed]** `config/TrackerPanel.lua` is no longer one 1,300-line function. Each page builds itself, and a panel test covers all handlers.

## Fixed in earlier passes

- `ObjectiveTrackerFrame:SetScale(1)` removed. Native suppression uses `SetAlpha` plus a visibility state driver with weak side tables.
- Combat-unsafe `Hide` / `SetSize` / `SetFrameStrata` are deferred through the `deferred` queue.
- Secure item buttons are a preallocated `SecureActionButtonTemplate` pool, grown only out of combat.
- `Core.SafeAfter` runs callbacks in `pcall` and handles secret error values.
- The recursive mouse-disable walk and its ticker are gone.
- 2026-12-05: `ObjectiveTracker.lua` was split (3,600 → 3,239 lines, 194 → 175 locals). `tests/rewards.lua`, `tests/preview.lua` and `tests/panel.lua` were added.
- 2026-12-05 taint investigation: the `SetPassThroughButtons` blocked-action errors were blamed on this addon but come from OpenMap and other map-pin addons (see `Logs/taint.log`). Nothing in this addon needed changing.

## Withdrawn

- **[withdrawn]** "Defer `QuestMapFrame_OpenToQuestDetails` / achievement-frame opens with `C_Timer.After(0)`": timers don't clear taint (`CLAUDE.md`).
- **[withdrawn]** The `GetChecked()` "1 vs boolean" mix: every reader tests truthiness only.
- **[withdrawn]** Any attempt to shield the addon from the `SetPassThroughButtons` map errors. Those errors come from other addons (OpenMap, RXPGuides and the map-pin libraries). The old `MapTaintGuard` made it worse. The map-contact toggles (features.md #1) exist for ruling the addon out.
