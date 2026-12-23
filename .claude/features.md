# Feature Suggestions — LunaUITweaks_ObjectiveTracker
_Date: 2026-12-07_ (updated from 2026-12-06)

**Status:** open ideas come first, completed ones are collected at the end under "Done". Shipped so far: v1.6.0 (tooltip preview, quest menu, per-character state, progress bars, reward icons, filter chips), v1.7.0 (idle fade, sort modes and type filters, bonus-objective bars, group header menu, keybinds, quest menu extras, scroll memory) and v1.8.0 (quest arrow). v1.6.1, v1.6.2, v1.7.1 and v1.7.2 had no new features.

Open: #2, #10-17 and the new ideas #19-22.

Ease scale:
- **Easy**: 1-2h, mostly config/UI
- **Medium**: half a day, new section or data source
- **Hard**: multiple sessions, new architecture or fragile APIs

Already shipped, so not suggested again:
- search box and the All / Here / Completed / Low level / Dungeon/Raid chips
- campaign/zone grouping
- favorites (Alt+click, per character)
- right-click quest menu and group header menu
- rep, XP, distance and level suffixes
- reward icons for quests and WQs, WQ timers
- hover preview tooltip
- progress bars on all objectives with a height setting, and on bonus objectives
- auto-track and super-track restore
- Traveler's Log, scenarios, achievements
- completion sounds and muting Blizzard's
- hide in combat / M+ / raid
- idle fade, sort modes, type filters, keybinds
- quest arrow
- shared Layout Mode

All ideas follow `CLAUDE.md`:
- no Blizzard frame or map-pin patching, no CLEU
- combat work goes through `deferred`
- Blizzard APIs are read through the `Secret` facades
- "Forever" means the API needs feature-detection on the `_Camelot` (16001) build

---

## Open: Quality of Life

### 2. "Ready to Turn In" group
Show complete quests in a group pinned at the top of the Quests section. The "Completed" chip already filters for them, but a permanent group keeps them visible without filtering.
- **Ease:** Easy-Medium
- **Notes:** `C_QuestLog.IsComplete` is already called by every renderer. It fits the `displayedIDs` "first section owns it" model, like Favorites.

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
- **Notes:** `IsInInstance()` instance types; extend the existing `[combat] hide; show` driver logic without stacking manual `Hide()` calls (see CLAUDE.md). The quest arrow only follows "hide in combat" today (codereview.md), so it should read the same toggles.

### 17. Text outline / shadow per font level
An Outline option (None / Outline / Thick) next to each font on the Fonts page, for readability over bright backgrounds.
- **Ease:** Easy
- **Notes:** the font flags argument of `SetFont` is already passed in one place per level. The two-column Fonts page has room for a small dropdown beside each size slider. The arrow's distance text already takes `""` flags, so it could share the `detailFont` outline.

## Open: new ideas (2026-12-07), mostly arrow follow-ups

### 19. Arrow polish: hide on arrival and fade when close
Hide the arrow (or fade it) when you are within a set distance (say 15 yards) of the target, and optionally pulse when you arrive.
- **Ease:** Easy
- **Notes:** `yards` is already computed in `Update`. Add an "Arrival distance" slider on the Quest Arrow page; keep the frame logic in `WaypointArrow.lua`.

### 20. Arrow: click to cycle or open the quest
Left-click the arrow to super-track the next tracked quest (reuse `LunaUITweaks_SuperTrackNext`), right-click for the quest menu.
- **Ease:** Easy-Medium
- **Notes:** it needs mouse enabled while locked, so it changes the "click-through when locked" behaviour; make it an option. Out of combat only, using only C-side super-track calls.

### 21. Arrow: show the quest name or step text
An optional second line under the distance with the quest title (or its current objective), using the tracker's fonts.
- **Ease:** Easy
- **Notes:** `C_QuestLog.GetTitleForQuestID` through the `QuestModel` facades. Keep the last readable value if it comes back secret.

### 22. Arrow: point at a user waypoint and other targets
Also point at the map's user waypoint (`C_Map.GetUserWaypoint`) or a tracked POI when nothing is super-tracked.
- **Ease:** Medium
- **Notes:** the direction maths is generic in map position, so only `FindTarget` changes. Retail only; feature-detect each API.

## Open: Bigger Additions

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

## Other open work (not features)

- A CurseForge FAQ entry about reading `Logs/taint.log` and using `/lotnative on` (pairs with #1 below).
- In-game checks of the quest arrow: the flat texture (full client restart), the Forever client, and `Logs/taint.log` after a `/reload`.

---

# Done (kept as a record)

### 18. Quest arrow — ✅ Done in v1.8.0 (user-tested on Retail, flat texture not yet seen in-game)
A movable frame with an arrow pointing at the super-tracked quest's next waypoint or turn-in, plus distance. Styled from the tracker (border, background, colours, fonts), joins Layout Mode, off by default (Quest Arrow settings page).
- Falls back to distance only where there is no bearing (indoors, other continents, restricted data).
- Target lookup tries `GetNextWaypoint`, then `GetNextWaypointForMap`, then the quest's marker on the player's map, its quest map and parent maps. This was needed because the user's client returned no waypoint.
- `/lotarrow` reports its inputs for debugging.

### 1. Map-contact toggles ("Left-click opens quest details", "Show on map") — ✅ Done
Settings to turn off the two actions that call into the world map's quest panel (`QuestMapFrame_OpenToQuestDetails`, `C_Map.OpenWorldMap`).
- **Ease:** Easy
- **Why:** these are the only real contact points this addon has with the map. Map-pin addons (OpenMap, RXPGuides, HereBeDragons-based pins) cause `SetPassThroughButtons` blocked-action errors that sometimes name this addon. A player can switch the toggles off to rule the addon out in one step.
- **Done:** the left-click toggle already existed ("Click: Open Quest Log"). Added "Quest Menu: Show on Map Entry" (Behavior settings, on by default). With both off, the addon never calls into Blizzard's map or quest panel.

### 3. Bonus objective / task progress bars — ✅ Done
Show the percentage bar for bonus objectives and "fill the bar" WQs (`C_TaskQuest.GetQuestProgressBarInfo`).
- **Done:** "Progress Bars on Bonus Objectives" (Display settings, on by default). Any objective of type `progressbar` shows a bar from `C_TaskQuest.GetQuestProgressBarInfo`, falling back to the "NN%" in the objective text if the value is unreadable. It works without "Progress Bars on All Objectives" and keeps updating in combat.

### 4. Quest type filters and more sort modes — ✅ Done
- "Sort Quests" dropdown replaces the distance checkbox: Watch Order, By Distance, By Level, By Name, Quest Log Order. An old "Sort Quests by Distance" setting migrates to By Distance. Each quest's sort key is read once per sort, not per comparison.
- "Hide Quest Types": Daily / Weekly / Repeatable, Trivial (Low Level), Account / Warband. They apply to search, chips and chip counts. The account toggle does nothing on clients without `C_QuestLog.IsAccountQuest`.

### 5. Keybind: super-track the nearest or next quest — ✅ Done
Two bindings under "Luna's Objective Tracker": "Super-Track Nearest Quest" and "Super-Track Next Tracked Quest" (watch order, wraps). Out of combat only. Quests without a known distance are skipped.

### 6. "Track all in this zone" and "Untrack completed" — ✅ Done
Right-click a zone or campaign group header for a menu: Track all, Untrack completed, Untrack all (second click to confirm), each with a count. It uses the addon-owned quest menu and only calls the C-side watch APIs, out of combat.

### 7. Mouse-over fade — ✅ Done
Behavior settings: "Fade When Idle (locked, out of combat)" and an "Idle Opacity" slider (5-90%, default 35%). Only `trackerBody`'s alpha changes. A small ticker runs only while the option is on, and polls `IsMouseOver` because child rows steal `OnLeave` from the parent. It never fades while unlocked, and by default not in combat ("Full Opacity in Combat" can be turned off to stay faded). The quest-item buttons beside the tracker don't fade.

### 8. Quest menu additions — ✅ Done
"Link in chat" in the quest menu (same chat-box path as Shift+click). "Untrack all in this group" is in the group header menu. "Copy quest name" was left out because there is no safe clipboard API.

### 9. Remember the settings scroll position — ✅ Done
The settings panel is one long scrolling page, so it remembers the scroll offset (`configScroll`) and returns to it when reopened.

## Shipped in v1.6.0 (kept for reference)

- ✅ Addon-owned quest tooltip preview (now `utils/RowPreview.lua`)
- ✅ Right-click context menu (`utils/QuestMenu.lua`)
- ✅ Per-character favorites, collapsed state and zone filter (`LunaObjectiveTrackerCharDB`)
- ✅ Progress bars for every objective, with a height setting
- ✅ Reward icons for regular quests (`utils/QuestRewards.lua`)
- ✅ Simplified filter chips: All / Here / Completed / Low level
