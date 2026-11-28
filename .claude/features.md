# Feature Suggestions — LunaUITweaks_ObjectiveTracker
_Date: 2026-11-27_ (first version; no earlier baseline)

**Status:** items marked **✅ Done** were implemented on 2026-11-27 (uncommitted at the time of writing).

Ease scale:
- **Easy**: 1-2h, mostly config/UI
- **Medium**: half a day, new section or data source
- **Hard**: multiple sessions, new architecture or fragile APIs

Already shipped, so not suggested again:
- search box and zone chips
- campaign/zone grouping
- favorites (Alt+click, uncommitted)
- rep, XP, distance and level suffixes
- WQ reward icons and timers
- auto-track and super-track restore
- Traveler's Log, scenarios, achievements
- completion sounds and muting Blizzard's
- hide in combat / M+ / raid
- shared Layout Mode

All ideas follow `CLAUDE.md`:
- no Blizzard frame or map-pin patching, no CLEU
- combat work goes through `deferred`
- Blizzard APIs are read through the `Secret` facades
- "Forever" means the API needs feature-detection on the `_Camelot` (16001) build

---

## High Value

### 1. Addon-owned quest tooltip preview — ✅ Done
Bring back the greyed-out "Tooltip Preview" option, using an addon-owned tooltip (`CreateFrame("GameTooltip", "LunaOTTooltip", UIParent, "GameTooltipTemplate")`) instead of `GameTooltip`. The disabled preview code (objectives, party members on quest, campaign chapters, quest-line steps) can mostly be reused.
- **Ease:** Medium
- **Notes:**
  - Use plain `SetText`/`AddLine` only, never `SetHyperlink`. Check that the template doesn't pull from the shared UI-widget pool, which is why the shared-tooltip previews were disabled.
  - Deleting the dead block in `AddLine` (see codereview.md) is the natural first step.
- **Done:** `ShowRowPreview` draws into `LunaObjectiveTrackerPreviewTooltip`, an addon-owned tooltip created on first hover. "Tooltip Preview on Hover" is enabled again in Display settings. The preview hides whenever rows are rebuilt.

### 2. Right-click context menu — ✅ Done
Today, right-click only super-tracks. Instead, offer a small menu:
- Super-track
- Favorite / Unfavorite
- Untrack
- Share
- Show on map
- Abandon (with confirmation)
- **Ease:** Medium
- **Notes:**
  - Build it on the addon's own `config/Dropdown.lua` popup rather than Blizzard's `MenuUtil`/`UIDropDownMenu`, keeping to the addon-owned-widgets approach.
  - Keep plain right-click = super-track as an option.
  - All actions return early in combat. They're C-side calls (`C_QuestLog.SetAbandonQuest` + `AbandonQuest`, `QuestLogPushQuest`).
- **Done:** `utils/QuestMenu.lua` is an addon-owned popup that opens at the cursor.
  - Entries: Super-track / Stop super-tracking, Add to / Remove from favorites, Track / Untrack, Share with party, Show on map, Abandon quest.
  - Abandon needs a second click inside the menu.
  - The menu closes on outside clicks, Escape and entering combat.
  - Right-click opens the menu by default. Turning off "Right-Click: Quest Menu" brings back the old super-track toggle.
  - The other click shortcuts are unchanged.

### 3. "Ready to Turn In" group
Show complete quests in a group pinned at the top of the Quests section (or as a reorderable section). The "done" zone mode already filters for them, but a permanent group keeps them visible without filtering.
- **Ease:** Easy-Medium
- **Notes:**
  - Uses `C_QuestLog.IsComplete`, which every renderer already calls.
  - Fits the `displayedIDs` "first section owns it" model, just like Favorites.

### 4. Per-character favorites and collapsed state — ✅ Done
`LunaObjectiveTrackerDB` is account-wide, so favorites, collapsed zone groups and the zone filter carry across alts.
- **Ease:** Easy
- **Notes:**
  - Add `## SavedVariablesPerCharacter: LunaObjectiveTrackerCharDB` to **both** TOCs, and move `favoriteQuests`, `collapsed` and `zoneFilter` there, with a one-time migration.
  - Pair it with pruning favorites on `QUEST_TURNED_IN` (codereview.md).
- **Done:** `LunaObjectiveTrackerCharDB` holds `favoriteQuests`, `collapsed` and `zoneFilter`.
  - The first character to log in after the update takes over the old account-wide values, which are then removed from the account file.
  - Turned-in quests are removed from favorites.
  - Reset to Defaults clears collapsed groups and the filter, but keeps favorites.

### 5. Progress bars for every objective — ✅ Done
Optionally show the thin progress bar on all countable objectives, not just the super-tracked quest's.
- **Ease:** Easy
- **Notes:**
  - The bar already exists on every pooled row, and `RefreshCombatObjectives` already updates it from `numFulfilled`/`numRequired`.
  - This mostly means relaxing the `isSuperTrackedObjective` gate behind a setting.
- **Done:** a "Progress Bars on All Objectives" setting.
  - Bars now skip single-step (x/1) objectives.
  - A shown bar reserves its own space under the objective text.

### 6. Bonus objective / task progress bars
Show the percentage bar for bonus objectives and "fill the bar" WQs (`C_TaskQuest.GetQuestProgressBarInfo`).
- **Ease:** Easy-Medium
- **Notes:**
  - The value can be secret in combat. Keep the last readable value (the `QuestModel` pattern) and pass it straight to `SetValue`.
  - Forever: feature-detect.

## Quality of Life

### 7. Keybind: cycle super-track to the next or nearest quest
Two bindings: "Super-track nearest quest" and "Super-track next tracked quest".
- **Ease:** Easy
- **Notes:**
  - `C_SuperTrack.SetSuperTrackedQuestID` is C-side, so it's safe.
  - Add both to `Bindings.xml` and the binding names in `Core.lua`. Reuse the `sortByDistanceSq` logic (after the decorate-sort fix).

### 8. "Track all in this zone" and "Untrack completed" buttons
Small buttons on zone group headers or the zone chip strip.
- **Ease:** Easy
- **Notes:**
  - `C_QuestLog.AddQuestWatch` / `RemoveQuestWatch`, out of combat only.
  - This is useful together with "show untracked quests".

### 9. Mouse-over fade
Fade the tracker to a configurable opacity when not moused over and out of combat.
- **Ease:** Easy
- **Notes:**
  - Apply the alpha to `trackerBody` (a plain addon frame), not `trackerFrame`, whose alpha is used by the combat state machine.
  - Use `OnUpdate`-free hover detection through `trackerBody`'s `OnEnter`/`OnLeave`, plus a short timer.

### 10. Quest type filters
Toggles to hide dailies/weeklies, account/warband quests, or trivial (grey) quests from the list.
- **Ease:** Easy
- **Notes:**
  - Data is already read for the `[D]`/`[W]` prefix and the level colour.
  - Implement it in `QuestPassesFilter` so search, chips and counts stay consistent.

### 11. More quest sort modes
Add sort by level, name, or quest-log order, alongside the existing sort by distance.
- **Ease:** Easy
- **Notes:** Replace the `sortQuestsByDistance` boolean with a `questSortBy` dropdown (migrate the old key). The world-quest sort already uses this shape.

### 12. Reward icons for regular quests — ✅ Done
Extend the WQ reward icons (item, currency, gold) to normal quests, optionally with the item-level/quality colour.
- **Ease:** Easy
- **Notes:**
  - `GetWQRewardIcon` already works by questID.
  - Cache results per quest, since rewards don't change (like `repCache`).
- **Done:** "Show Quest Reward Icons" (Display settings).
  - Shows the first reward item's own icon, then a choice item, then currency, then gold.
  - Uses the same select-briefly, out-of-combat, cached approach as reputation (`WithSelectedQuest`), so it works on Forever.

## Bigger Additions

### 13. Mythic+ run panel
When "hide in M+" is off, show the key level, affixes, time against the +2/+3 thresholds, death count / time penalty, and enemy forces percentage under the scenario timer.
- **Ease:** Medium-Hard
- **Notes:**
  - `C_ChallengeMode.GetActiveKeystoneInfo`, `GetDeathCount`, `GetMapUIInfo`, plus the scenario criteria already rendered for forces.
  - The death count may be secret in combat, so keep the last readable value.
  - Retail only: guard with feature-detection, because Forever has no M+.

### 14. Delve info
Show the delve tier, remaining lives and story variant in the scenario header.
- **Ease:** Medium-Hard
- **Notes:**
  - The data comes from scenario UI widgets (as the timer's "Method 3" does), which vary by patch.
  - Retail only; widget values need `Secret` checks.

### 15. More tracked content types
Show tracked recipes (`C_TradeSkillUI.GetRecipesTracked`) and tracked collectibles (`C_ContentTracking` appearance/mount types) as reorderable sections.
- **Ease:** Medium
- **Notes:**
  - The achievements renderer is the template.
  - Needs new `CONTENT_EVENTS` entries (`TRACKED_RECIPE_UPDATE`, `CONTENT_TRACKING_UPDATE` is already registered).
  - Retail-first; feature-detect each API for Forever.

### 16. Profiles plus import/export
Named profiles (per character or shared), with a copyable settings string.
- **Ease:** Medium
- **Notes:**
  - Settings are a flat table, so a simple serializer (no external libs) is enough.
  - Do this after #4 so per-character data and profile data are clearly separate.
  - "Reset to Defaults" becomes "reset profile".

---

## Added on request (2026-11-27)

### 17. Progress bar height setting — ✅ Done
A "Progress Bar Height" slider (2-12px, default 3) in Display settings.
- **Ease:** Easy
- **Notes:** In combat, bars can't change layout. A bar that first appears in combat on a row with no reserved space only shows if it's the thin default height. Otherwise it appears after combat.

### 18. Simplified filter chips — ✅ Done
The chip row is now **All / Here / Completed / Low level**. The per-zone chips are gone.
- **Ease:** Easy
- **Notes:**
  - "Low level" uses the same rule as the grey level colour: the quest is further below the player than the client's green range. It falls back to `C_QuestLog.IsQuestTrivial` when the level can't be read.
  - A zone name saved by an older version falls back to All.
