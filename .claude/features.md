# Feature Suggestions — LunaUITweaks_ObjectiveTracker
_Date: 2026-12-06_ (updated from 2026-12-05)

**Status:** items marked **✅ Done** shipped in v1.6.0 (tooltip preview, quest menu, per-character state, progress bars, reward icons, filter chips) or v1.7.0 (idle fade, sort modes and type filters, bonus-objective bars, group header menu, keybinds, quest menu extras, scroll memory). v1.6.1, v1.6.2 and v1.7.1 had no new features. Still open: #2, #10-13, and the new ideas under "New ideas (2026-12-06)".

Ease scale:
- **Easy**: 1-2h, mostly config/UI
- **Medium**: half a day, new section or data source
- **Hard**: multiple sessions, new architecture or fragile APIs

Already shipped, so not suggested again:
- search box and the All / Here / Completed / Low level chips
- campaign/zone grouping
- favorites (Alt+click, per character)
- right-click quest menu
- rep, XP, distance and level suffixes
- reward icons for quests and WQs, WQ timers
- hover preview tooltip
- progress bars on all objectives with a height setting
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

### 1. Map-contact toggles ("Left-click opens quest details", "Show on map") — ✅ Done
Settings to turn off the two actions that call into the world map's quest panel (`QuestMapFrame_OpenToQuestDetails`, `C_Map.OpenWorldMap`).
- **Ease:** Easy
- **Why:** these are the only real contact points this addon has with the map. Map-pin addons (OpenMap, RXPGuides, HereBeDragons-based pins) cause `SetPassThroughButtons` blocked-action errors that sometimes name this addon. A player can switch the toggles off to rule the addon out in one step.
- **Notes:**
  - When the left-click is off, make left-click super-track (or do nothing) rather than opening Blizzard panels.
  - Add to the Behavior page, in both TOCs' defaults (`Core.lua` `DEFAULTS`). Keep the default **on** so nothing changes.
  - Pair with a short FAQ entry on the CurseForge page about reading `Logs/taint.log` and using `/lotnative on`.
- **Done:** the left-click toggle already existed ("Click: Open Quest Log"). Added "Quest Menu: Show on Map Entry" (Behavior settings, on by default). With both off, the addon never calls into Blizzard's map or quest panel.

### 2. "Ready to Turn In" group
Show complete quests in a group pinned at the top of the Quests section. The "Completed" chip already filters for them, but a permanent group keeps them visible without filtering.
- **Ease:** Easy-Medium
- **Notes:** `C_QuestLog.IsComplete` is already called by every renderer. It fits the `displayedIDs` "first section owns it" model, like Favorites.

### 3. Bonus objective / task progress bars — ✅ Done
Show the percentage bar for bonus objectives and "fill the bar" WQs (`C_TaskQuest.GetQuestProgressBarInfo`).
- **Ease:** Easy-Medium
- **Notes:** the value can be secret in combat. Keep the last readable value (the `QuestModel` pattern) and pass it straight to `SetValue`. Feature-detect on Forever.
- **Done:** "Progress Bars on Bonus Objectives" (Display settings, on by default). Any objective of type `progressbar` (bonus objectives, fill-the-bar world quests) shows a bar from `C_TaskQuest.GetQuestProgressBarInfo`, falling back to the "NN%" in the objective text if the value is unreadable. It works without "Progress Bars on All Objectives" and keeps updating in combat.

### 4. Quest type filters and more sort modes — ✅ Done
- Toggles to hide dailies/weeklies, account/warband quests or trivial quests. Implement in `QuestPassesFilter` so search, chips and counts stay consistent.
- Sort by level, name or quest-log order, as a `questSortBy` dropdown (migrate the old `sortQuestsByDistance` key).
- **Ease:** Easy each
- **Notes:** with the settings panel now split into pages, each is a small edit to `config/pages/Sorting.lua` (and `Display.lua`).
- **Done:** (Sorting & Filtering settings)
  - "Sort Quests" dropdown replaces the distance checkbox: Watch Order, By Distance, By Level, By Name, Quest Log Order. An old "Sort Quests by Distance" setting migrates to By Distance. Each quest's sort key is read once per sort, not per comparison.
  - "Hide Quest Types": Daily / Weekly / Repeatable, Trivial (Low Level), Account / Warband. They apply to search, chips and chip counts. The account toggle does nothing on clients without `C_QuestLog.IsAccountQuest`.

## Quality of Life

### 5. Keybind: super-track the nearest or next quest — ✅ Done
Two bindings: "Super-track nearest quest" and "Super-track next tracked quest".
- **Ease:** Easy
- **Notes:** `C_SuperTrack.SetSuperTrackedQuestID` is C-side, so it's safe. Add both to `Bindings.xml` and the binding names in `Core.lua`. Do it after the sort-key decorate fix (codereview.md) so the nearest-quest lookup is cheap.
- **Done:** two bindings under "Luna's Objective Tracker": "Super-Track Nearest Quest" and "Super-Track Next Tracked Quest" (watch order, wraps). Out of combat only. Quests without a known distance are skipped.

### 6. "Track all in this zone" and "Untrack completed" — ✅ Done
Small buttons on zone group headers.
- **Ease:** Easy
- **Notes:** `C_QuestLog.AddQuestWatch` / `RemoveQuestWatch`, out of combat only. Works well with "show untracked quests".
- **Done:** right-click a zone or campaign group header for a menu: Track all, Untrack completed, Untrack all (second click to confirm), each with a count. It uses the addon-owned quest menu, so no new buttons or frames were needed, and it only calls the C-side watch APIs, out of combat.

### 7. Mouse-over fade — ✅ Done
Fade the tracker to a configurable opacity when not moused over and out of combat.
- **Ease:** Easy
- **Notes:** apply alpha to `trackerBody` (a plain addon frame), not `trackerFrame`, whose alpha is used by the combat state machine. Use `OnEnter`/`OnLeave` on `trackerBody` plus a short timer, not `OnUpdate`.
- **Done:** Behavior settings: "Fade When Idle (locked, out of combat)" and an "Idle Opacity" slider (5-90%, default 35%). The tracker eases to that opacity 0.6s after the mouse leaves, and returns when hovered. It never fades while unlocked, and by default not in combat ("Full Opacity in Combat" can be turned off to stay faded). Only `trackerBody`'s alpha changes. A small ticker runs only while the option is on, and polls `IsMouseOver` because child rows steal `OnLeave` from the parent. The quest-item buttons beside the tracker don't fade.

### 8. Quest menu additions — ✅ Done
Add "Copy quest name" / "Open on Wowhead-style link in chat" (link goes to the chat box via `ChatEdit_InsertLink`, out of combat) and "Untrack all in this group" to the right-click menu.
- **Ease:** Easy
- **Notes:** `utils/QuestMenu.lua` is data-driven (entries table), so each is a few lines. Never use `SetHyperlink`.
- **Done:** "Link in chat" in the quest menu (same chat-box path as Shift+click). "Untrack all in this group" is in the group header menu above. "Copy quest name" was left out because there is no safe clipboard API.

### 9. Remember the settings scroll position — ✅ Done
Remember collapsed config pages and scroll position between `/lot` openings.
- **Ease:** Easy
- **Notes:** the panel now builds each page from `PAGES`, so a saved last-open page key in the char DB is trivial.
- **Done:** the settings panel is one long scrolling page, so it remembers the scroll offset (`configScroll`) and returns to it when reopened.

## New ideas (2026-12-06)

### 18. Quest arrow — ✅ Done (untested in-game)
A movable frame with an arrow pointing at the super-tracked quest's next waypoint or turn-in, plus distance. Styled from the tracker (border, background, colours, fonts), joins Layout Mode, off by default (Quest Arrow settings page). Falls back to distance only where there is no bearing (indoors, other continents, restricted data). `/lotarrow` reports its inputs for debugging.

### 14. Collapse all / expand all
A small control (or a header right-click entry) that collapses every section and group at once.
- **Ease:** Easy
- **Notes:** `charDB.collapsed` is already a flat key table; set or clear the keys the current render produced, then `UpdateContent`. Reuse `OpenGroupMenu`'s addon-owned menu.

### 15. Quest count in the Quests header
Show `Quests (12/35)` (tracked or in the log, against the 35-quest cap). `C_QuestLog.GetNumQuestLogEntries` is already read.
- **Ease:** Easy
- **Notes:** a Display checkbox. Out-of-combat value is fine; keep the last readable one if it comes back secret.

### 16. Hide in more instance types
"Hide in combat / M+ / raid" exists. Add arenas, battlegrounds and delves as independent toggles.
- **Ease:** Easy
- **Notes:** `IsInInstance()` instance types; extend the existing `[combat] hide; show` driver logic without stacking manual `Hide()` calls (see CLAUDE.md).

### 17. Text outline / shadow per font level
An Outline option (None / Outline / Thick) next to each font on the Fonts page, for readability over bright backgrounds.
- **Ease:** Easy
- **Notes:** the font flags argument of `SetFont` is already passed in one place per level. The two-column Fonts page has room for a small dropdown beside each size slider.

## Bigger Additions

### 10. Mythic+ run panel
Key level, affixes, time against the +2/+3 thresholds, death count / time penalty and enemy forces under the scenario timer, when "hide in M+" is off.
- **Ease:** Medium-Hard
- **Notes:** `C_ChallengeMode.GetActiveKeystoneInfo`, `GetDeathCount`, `GetMapUIInfo`, plus the scenario criteria already rendered. The death count may be secret in combat, so keep the last readable value. Retail only.

### 11. Delve info
Show the delve tier, remaining lives and story variant in the scenario header.
- **Ease:** Medium-Hard
- **Notes:** data comes from scenario UI widgets (as the timer's "Method 3" does), which vary by patch. Retail only; widget values need `Secret` checks.

### 12. More tracked content types
Tracked recipes (`C_TradeSkillUI.GetRecipesTracked`) and tracked collectibles (`C_ContentTracking` appearance/mount types) as reorderable sections.
- **Ease:** Medium
- **Notes:** the achievements renderer is the template. It's easier if the section renderers are first moved into their own files (codereview.md, readability). Retail-first; feature-detect each API.

### 13. Profiles plus import/export
Named profiles with a copyable settings string.
- **Ease:** Medium
- **Notes:** settings are a flat table, so a simple serializer is enough. The per-character DB (shipped) already separates character state from settings. "Reset to Defaults" becomes "reset profile".

---

## Shipped in v1.6.0 (kept for reference)

- ✅ Addon-owned quest tooltip preview (now `utils/RowPreview.lua`)
- ✅ Right-click context menu (`utils/QuestMenu.lua`)
- ✅ Per-character favorites, collapsed state and zone filter (`LunaObjectiveTrackerCharDB`)
- ✅ Progress bars for every objective, with a height setting
- ✅ Reward icons for regular quests (`utils/QuestRewards.lua`)
- ✅ Simplified filter chips: All / Here / Completed / Low level
