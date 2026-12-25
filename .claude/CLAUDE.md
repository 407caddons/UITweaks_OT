# LunaUITweaks — Objective Tracker

Custom objective tracker addon with quest/WQ/achievement tracking, super-track restore, and more.
Runs standalone; when the main LunaUITweaks addon is present, registers its config panel as a tab in the main config window via `LunaUITweaksAPI.RegisterConfigPanel` and joins its shared Layout Mode via `LunaUITweaksAPI.RegisterLayoutParticipant` (`LayoutIntegration.lua`). Settings are always stored in `LunaObjectiveTrackerDB` (no shared DB with the main addon).

## Target Environment

- **Two TOCs, one source tree:**
  - `LunaUITweaks_ObjectiveTracker.toc`: Retail, `## Interface: 120107`
  - `LunaUITweaks_ObjectiveTracker_Camelot.toc`: WoW Forever build, `## Interface: 16001`
  - The file lists in both TOCs must stay identical. Version bumps and new files go in **both**.
- `.codex/link-addons.sh` symlinks this folder into another install (e.g. `_forever_`) so both clients share the same source. WTF settings stay separate.
- APIs differ between the two clients. Feature-detect (`if C_Foo and C_Foo.Bar then`) instead of assuming an API exists. `/lotrep` exists to probe the quest-reputation APIs on each client.
- **Language:** Lua 5.1 (WoW's embedded interpreter)
- **200-local limit:** Lua allows at most 200 locals in a file's top level. `ObjectiveTracker.lua` is close to it. Put new helpers in `do ... end` blocks (exposing only what's needed) or group related values in a table (or move self-contained code to its own `utils/` file, as with `QuestRewards`). The compile test fails with "too many local variables" if this is exceeded.
- **No build step.** Pure Lua, loaded directly by the WoW client on `/reload`.

## File Map (TOC load order)

| File | Role |
|---|---|
| `utils/Secret.lua` | Secret-value helpers and read-only API facades. Loads first. |
| `Core.lua` | Ellesmere stand-down check, defaults, `ApplyDefaults`, `SafeAfter`, binding names, `ADDON_LOADED` → `addonTable.db`, config-panel registration with the main addon |
| `utils/Deferred.lua` | Keyed, coalescing work queue that waits out combat lockdown |
| `utils/QuestModel.lua` | Per-pass cached quest objectives. Keeps the last readable values. |
| `utils/QuestFilter.lua` | Search terms and filter-mode logic (pure, no frames). Modes are whitelisted: `all`, `here`, `done`, `low`, `instance`. |
| `utils/FilterBar.lua` | Search box and the All / Here / Completed / Low level / Dungeon/Raid chips above the list (addon-owned frames) |
| `utils/QuestMenu.lua` | Addon-owned right-click quest menu (no Blizzard menu/dropdown/StaticPopup APIs). Opens at the cursor out of combat; destructive entries need a second click. |
| `utils/QuestRewards.lua` | Quest reward readers with their own caches: reputation text, reward icons for regular quests, world-quest reward icon, and `WithSelectedQuest`. Pure data, no frames. |
| `utils/QuestIcons.lua` | Quest title icon (atlas or texture) from C APIs only. Replaces `QuestUtil.GetQuestIconActiveForQuestID`, which taints the map. |
| `utils/RowPreview.lua` | Hover tooltip for tracker rows (`RowPreview.New(getObjectives)` returns `Show`/`Hide`), drawn into the addon-owned `LunaObjectiveTrackerPreviewTooltip`. |
| `config/Theme.lua`, `Dropdown.lua`, `Helpers.lua`, `TrackerWidgets.lua`, `pages/*.lua`, `TrackerPanel.lua`, `ConfigWindow.lua` | Standalone config window and the Tracker panel. `TrackerPanel.lua` builds the scroll container and calls one builder per page from `pages/` (General, Sorting, Display, Behavior, Sounds, Layout, Fonts, Colors) with a `{ tab, UpdateTracker }` context; shared widgets are in `TrackerWidgets.lua`. A new page needs a file, a TOC line in both TOCs, and an entry in `PAGES` and the `heights` table. The panel is reused as a tab when the main addon is present. |
| `ObjectiveTracker.lua` | The tracker: rendering, section renderers, secure item buttons, native tracker suppression, events, tickers |
| `LayoutIntegration.lua` | Optional shared Layout Mode participant. No-op without the main addon. Its preview has its own resize grip, above the main addon's drag overlay (`TOOLTIP` strata, level 100). The grip on the tracker itself shows only while unlocked and not in Layout Mode. Both save through `ObjectiveTracker.CommitResize`, which stores size **and** position (sizing re-anchors the frame). |
| `utils/WaypointArrow.lua` | Optional quest arrow: an addon-owned frame that points at the super-tracked quest's next waypoint (`C_QuestLog.GetNextWaypoint`) with the distance, styled from the tracker's border/background/colours/fonts. Plain frame plus a ticker that exists only while `arrowEnabled`. Joins Layout Mode as the "Quest Arrow" target (`LayoutIntegration.lua`); `/lotarrow` prints what it is working from. All Blizzard data is read through `pcall` + `Secret.CanAccessValue`; the world-axis orientation is measured from the map, not assumed. |
| `utils/RepDebug.lua` | `/lotrep` debug dump of quest-reputation APIs |
| `utils/MapTaintGuard.lua` | **Retired no-op stub, not in either TOC.** Do not re-add it (see below). |

### Saved variables
- **`LunaObjectiveTrackerDB`** (account-wide): all settings, defaults in `Core.lua` `DEFAULTS`.
- **`LunaObjectiveTrackerCharDB`** (`SavedVariablesPerCharacter`, in both TOCs): `favoriteQuests`, `collapsed`, `zoneFilter`. Read them through `addonTable.charDB`, never `addonTable.db`.
- `MigrateCharacterState` moved those keys out of the account DB once (the first character to log in takes them over).
- Reset to Defaults clears `collapsed` and `zoneFilter` but keeps favorites.

### Ellesmere stand-down
`OptionalDeps` loads `EllesmereUIQuestTracker` first if it is enabled. `Core.lua` sets `addonTable.disabledByEllesmere` and returns early (leaving only a stub `LunaUITweaks_ToggleTracker`). **Every module loaded after `Core.lua` starts with `if addonTable.disabledByEllesmere then return end`. Any new file must do the same.** (`Secret.lua` loads before the flag exists, so it is the only file without the guard.) When standing down, do not change the saved `enabled` preference or touch Blizzard's tracker.

## Commands, Bindings, Tests, Release

- **Slash commands:**
  - `/lot` or `/luitracker`: toggle the config window
  - `/lotnative on|off`: sets `db.debugNativeTracker`, which leaves Blizzard's tracker untouched after `/reload` (taint diagnosis)
  - `/lotrep [questID] [select]`: reputation API dump
  - `/lotarrow`: prints the quest arrow's current target, distance and rotation
- **Bindings (`Bindings.xml`):**
  - `CLICK LunaQuestItemButton:LeftButton`: use the item of the super-tracked quest (global `SecureActionButtonTemplate`)
  - `LUNAUITWEAKS_TOGGLE_TRACKER`: calls `LunaUITweaks_ToggleTracker()`
  - `LUNAUITWEAKS_SUPERTRACK_NEAREST` / `LUNAUITWEAKS_SUPERTRACK_NEXT`: call `LunaUITweaks_SuperTrackNearest()` / `LunaUITweaks_SuperTrackNext()` (out of combat only; each has a stub in the Ellesmere stand-down branch of `Core.lua`)
  - Binding names are shared with the main addon for keybind compatibility.
- **Tests:** `python3 tests/run.py` (this machine has no `lua` binary; `lua tests/run.lua` works where one exists).
  - The suite mocks WoW APIs. Run it after changes and add a test when changing combat/deferred/secure-button behaviour.
  - New shipped Lua files must be added to the compile list at the bottom of `tests/run.lua`.
  - `tests/panel.lua` (own Lua state) builds the whole settings panel against a recording mock, fires every control handler, and checks both TOCs list the same files and every `config/` file is in the TOC.
  - The mocks **cannot** reproduce taint, real secret values, or protected-frame propagation, so in-game `/reload` testing is still required.
- **Release:** pushing a `v*` tag runs `.github/workflows/release.yml` (BigWigs packager → CurseForge).

## Lua 5.1 Constraints

- No `\xNN` hex escape sequences. Use decimal escapes `\ddd` instead (e.g. `\226\153\165` for ♥).
- No bitwise operators (`&`, `|`, `~`, `>>`, `<<`). Use `bit.band()` etc.
- No integer division `//`. Use `math.floor(a/b)`.
- No `goto`, no `<const>`, no `<close>`.

## WoW Font Constraints

- WoW only loads fonts from within the WoW installation directory. Absolute system paths (e.g. `C:\Windows\Fonts`) are silently ignored.
- Bundled addon fonts must be referenced by their addon-relative path: `Interface\\AddOns\\AddonName\\fonts\\font.ttf`

## Taint Rules

WoW's secure execution model taints addon code that touches Blizzard's protected functions or frames. Taint causes `ADDON_ACTION_BLOCKED` errors and can silently corrupt UI behaviour.

### General Rules
- **Never write fields onto Blizzard frames** (`frame.myField = x`). It taints the entire frame table.
- **Never call `GetText()` on Blizzard FontStrings.** The returned string is tainted by the addon.
- **Never read Blizzard frame table fields** set by Blizzard's secure code. They are secret and taint addon context when read.
- **Never call positioning methods on Blizzard frames** (`SetPoint`, `SetSize`, `ClearAllPoints`, `SetAllPoints`, `SetScale`). They taint frame layout context.
- **Visual-only calls on Blizzard frames are safe:** `SetAlpha`, `SetHeight`, `EnableMouse`.
- **Reads from Blizzard frames** (`GetWidth()`, `GetHeight()`, `GetAlpha()`, `GetLeft()`, `IsShown()` …) do not taint, but numbers can come back secret. Check `Secret.CanAccessValue(v)` and `type(v) == "number"` before comparing or storing them (see `SafeTextMeasurement` and the native-suppression alpha read).
- **Safe hooks:** `hooksecurefunc("GlobalFunctionName", cb)`. Only the global-function form avoids taint.
- **Unsafe hooks on Blizzard frames:** `hooksecurefunc(frame, "Method", cb)` and `frame:HookScript(...)` both taint the frame. `HookScript` on **addon-owned** frames is fine and is used throughout.
- Track addon state about Blizzard frames in side tables keyed by frame ref (weak-keyed, e.g. `setmetatable({}, { __mode = "k" })`), never on the frame itself.
- **Never patch, replace or wrap Blizzard globals, mixin methods or pooled frames.** Local facades only (see Secret Values).
- **Never call Blizzard's Lua quest helpers** (`QuestUtil.*`, `QuestUtils_*`, `QuestCache`, `QuestEventListener`). They store addon-tainted entries in shared caches; the map reads them and its pins then fail in combat with `SetPassThroughButtons()` blocked, without the user touching the addon. `pcall` and `Secret` facades do **not** prevent this: facades are only taint-safe around C APIs (`C_*`). Use `utils/QuestIcons.lua` for quest icons. A test enforces this.
- **Timers do not clear taint.** `C_Timer.After` defers execution; it does not make addon code secure or remove taint from anything that code set. Never use a timer as a "taint fix".
- **Never add frames to `UISpecialFrames`.** `CloseAllWindows` (Escape and every loading screen) would read an addon-written entry and taint the chain, breaking the native tracker. The config window closes on Escape through its own `OnKeyDown`. A test enforces this.
- **Tooltips:**
  - Row previews (`utils/RowPreview.lua`) draw into the addon-owned `LunaObjectiveTrackerPreviewTooltip`, never `GameTooltip`, because `GameTooltip`'s widget pools are shared with Area-POI tooltips.
  - Use `SetOwner` + `SetText`/`AddLine` only. Never `SetHyperlink` or other data setters, on either tooltip.
  - `ReleaseItems` hides the preview because rows are reused.
- **Menus and confirmations:** use addon-owned frames (`QuestMenu`, `config/Dropdown.lua`). Don't add new `StaticPopupDialogs` entries or use `MenuUtil`/`UIDropDownMenu`. Confirm destructive actions inside the menu.
- **Quest-log selection:** reward and reputation APIs read the selected quest on Forever. Use `QuestRewards.WithSelectedQuest(questID, reader)` (`utils/QuestRewards.lua`), which selects briefly, restores the previous selection, runs out of combat only and must be cached (empty and failed reads included), so nothing re-selects on every render.
- `C_SuperTrack.SetSuperTrackedQuestID`, `C_QuestLog.AddQuestWatch`/`RemoveQuestWatch` etc. are C-side state and do not carry taint, so auto-track and super-track restore are safe.

### Native Tracker Suppression
Blizzard's `ObjectiveTrackerFrame` is hidden without touching its children, pins or methods (`ApplyNativeTrackerSuppression` in `ObjectiveTracker.lua`):
- **Hide:** save the original alpha in a weak-keyed side table (only if it is readable), `SetAlpha(0)` to cover Blizzard's own `Show()` calls between driver ticks, then `RegisterStateDriver(frame, "visibility", "hide")`.
- **Restore:** restore the alpha, then `RegisterStateDriver(frame, "visibility", "show")` followed by `UnregisterStateDriver(frame, "visibility")`. This clears statehidden and hands visibility back to Blizzard. Never call its `Show()` or layout from Lua.
- **Alpha guard:** while the driver is registered, a small addon-owned frame's `OnUpdate` re-asserts `SetAlpha(0)` only if Blizzard has changed the alpha (stops brief flashes in raids). It is hidden when suppression is off.
- **In combat:** queue the change on the Deferred queue (`"native-visibility"`). Do not repeat Blizzard-frame writes from combat progress events.
- `db.debugNativeTracker` (`/lotnative on`) bypasses suppression entirely. Use it to check whether a taint error comes from this code.

### Map / Quest Log Taint
- **Forever:** clicking a quest and "Show on map" only call the C function `C_Map.OpenWorldMap(mapID)`, out of combat. It fires `WORLD_MAP_OPEN`, so Blizzard opens the map itself. Do not call `QuestMapFrame_*`, `OpenWorldMap` or `OpenQuestLog` there; the details page is deliberately not opened.
- **Retail:** opening quest details uses `QuestMapFrame_OpenToQuestDetails(questID)` directly, **out of combat only**. It focuses the quest in the map's details frame, which Blizzard re-reads when refreshing map pins.
- **Do not** replace `WorldMapFrame.AcquirePin`, shadow pin methods (`SetPassThroughButtons`, `SetPropagateMouseClicks` …) or re-set pin scripts to compensate. That approach (the old `MapTaintGuard`) widened the insecure surface, tainted Area-POI tooltip widgets, and poisoned secret text measurements. `utils/MapTaintGuard.lua` remains only as a no-op stub with a "do not restore" note.
- If a new map or tooltip taint error appears, diagnose it on the exact client build first: use `/lotnative on`, reproduce, and narrow down the originating addon interaction before patching anything.

### Secret Values
Blizzard APIs can return secret values (e.g. in combat). `Secret.CanAccessValue(v)` (in `utils/Secret.lua`) wraps the client globals: it prefers `canaccessvalue`, falls back to `not issecretvalue`, and assumes the value is safe on classic/older clients that have neither.

- **FAILS:** using a secret as a table key; comparison operators (`<`, `>`, `<=`, `>=`); concatenation (`..`)
- **WORKS:** `type(secret)`, `string.format`, and passing straight to widgets (`SetText`, `SetValue`, `SetMinMaxValues`, `SetStatusBarColor`)
- Arithmetic on a secret doesn't error, but **the result is still secret**, so it can't be compared or used as a key. Check accessibility *before* doing maths you later compare (`SafeTextMeasurement`).
- **FAILS after table copy:** `myTable.x = secretVal` makes later arithmetic on `myTable.x` fail. Never store raw secret values in tables; keep them as direct locals (this is also why `Snapshot` rejects them).
- A secret number is still truthy, so `value or fallback` does **not** make it safe
- **House pattern (keep using it):**
  - At the top of `ObjectiveTracker.lua`, API namespaces are shadowed with local facades. `local C_QuestLog = Secret.QueryAPI(C_QuestLog, fallbacks)` wraps every `Get*`/`Is*` function so its results are snapshotted into addon-owned tables, or replaced by the fallback if any part is inaccessible. Use `Secret.WrapQuery` for single global functions and `Secret.QueryRows` for row arrays where only some fields may be secret. The real globals are never modified.
  - `Secret.Snapshot` is the value boundary: it deep-copies data and rejects the whole copy if any key or value is inaccessible. Never treat a secret flag as `false`/"completed".
  - `QuestModel` keeps each objective's last readable values across passes instead of inventing defaults.
  - Error messages may themselves be secret: print `"inaccessible error value"` instead of `tostring(err)` (see `Core.SafeAfter`).

## Combat Lockdown Rules

Always check `InCombatLockdown()` before calling any of the following on **Blizzard-owned or secure** frames:
`SetPoint`, `ClearAllPoints`, `SetParent`, `SetSize`, `SetFrameStrata`, `Show`, `Hide`, `RegisterStateDriver`, `UnregisterStateDriver`, `CreateFrame` with a secure template.

- **Addon frames are not automatically exempt.** `UIThingsTrackerFrame` and the quest-item container use `SecureHandlerStateTemplate`, and the item buttons use `SecureActionButtonTemplate`. Treat their layout, visibility and attributes as combat-restricted. Only plain, non-secure, non-protected addon frames can be positioned at any time.
- **Use the Deferred queue for combat-blocked work:** `deferred.Put(key, func, validFn)`. It coalesces by key, waits for `PLAYER_REGEN_ENABLED`, runs in small batches, and rechecks lockdown before every job. Tracker setup/shutdown, settings application, native suppression, auto-track/restore replays and quest-item binding/positioning all go through it.
- **Secure quest-item buttons:** a separate pool, preallocated out of combat (`ReserveQuestItemButtons`). It only grows out of combat; in combat, assignment is simply skipped until the next full update. They live outside the scroll child; `SyncQuestItemControls` repositions them. Their container is hidden in combat by a `[combat] hide; show` driver so stale buttons can't be clicked.
- **In combat, only refresh addon-owned text and unprotected progress bars** (`RefreshCombatObjectives`). No row acquisition, re-layout or secure attribute changes. A full update runs after combat.
- **Progress bars:** `ShowObjectiveProgress` sets the bar height and anchor and reserves row space at render time only. In combat, a bar may appear only on a row with reserved space, or as the thin default overlay.
- **Idle fade:** `ApplyIdleFade` changes only `trackerBody`'s alpha (never `trackerFrame`, whose alpha belongs to the combat state machine), from a ticker that exists only while `fadeWhenIdle` is on.
- **Group header menu:** right-click on a zone/campaign header opens an addon-owned `QuestMenu` (`OpenGroupMenu`) with bulk track/untrack. It may only use `C_QuestLog` watch calls, out of combat.
- **Click handlers:** chat links and favorites (Alt+click) are allowed in combat. Right-click opens `QuestMenu` (or toggles super-track when `rightClickMenu` is off). Opening Blizzard panels, changing watches, sharing or completing quests return early while `InCombatLockdown()` is true.
- **`COMBAT_LOG_EVENT_UNFILTERED` is restricted.** It is reserved for Blizzard UI; using it in a third-party addon produces a blocking Lua error. Do not use it.

## Showing/Hiding Frames in Combat

Use `RegisterStateDriver` / `UnregisterStateDriver`, not `Show()` / `Hide()` directly. The registration call itself must happen outside combat (defer it otherwise).

```lua
-- Show:  RegisterStateDriver(frame, "visibility", "show")
-- Hide:  RegisterStateDriver(frame, "visibility", "hide")
-- Reset: UnregisterStateDriver(frame, "visibility"); frame:Show()   -- addon frames
-- Reset (Blizzard frame): RegisterStateDriver(frame, "visibility", "show"); UnregisterStateDriver(frame, "visibility")
```

A visibility driver re-evaluates on its own, so don't stack a manual `Hide()` on top of an active driver. Put every condition into the macro string instead.

## Daily Prompts (2)

Each of these prompts may have been done already today — use existing files as a baseline and mark changes. Move all fixed or completed items to the end so there is a record but it becomes more readable.

1. In-depth code review: performance, readability, memory leaks. Write to `.claude/codereview.md`.
2. Suggest possible future features with ease estimates. Write to `.claude/features.md`.
