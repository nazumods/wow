---@class Warbandeer
local ns = select(2, ...)

-- In-game changelog (newest first), shown via the "Changelog" button in
-- Warbandeer settings. Appended automatically at release by release.sh from the
-- same conventional-commit grouping used for the GitHub/CurseForge release notes.
---@type { version: string, notes: string }[]
ns.changelog = {
  { version = "12.1.7-r6", notes = [==[
### Features
- /wb next goal tracker, slice 1 (Refs #693) (#1207)

]==] },
  { version = "12.1.7-r5", notes = [==[
### Features
- share Wowhead links via Ctrl-click and /wb share (#1202)
- show unlocked profession specializations (closes #1146) (#1200)

### Bug Fixes
- truncate long profession names beside skill value (#1206)
- pass real frame to spec tooltip SetOwner (#1205)
- show profession specs on their own line in Detail (#1204)
- trim Summary rows after a character is removed (closes #1145) (#1199)

]==] },
  { version = "12.1.7-r4", notes = [==[
### Bug Fixes
- swap columns in place on toggle (closes #1111) (#1196)
- refresh tames panel on pet change (Refs #1111) (#1193)

### Refactoring
- share faction filter and recent-days sum (closes #1060) (#1194)
- shared row decorator and MidnightProfs sort (Refs #1060) (#1192)
- share profession helpers via WarbandeerApi (#1187)

]==] },
  { version = "12.1.7-r3", notes = [==[
### Bug Fixes
- negative gold week, DST-safe playtime days, crafter tie-breaks (#1176)

]==] },
  { version = "12.1.7-r2", notes = [==[
### Bug Fixes
- refresh Roles and DMF views, guard alt profession click (#1173)

]==] },
  { version = "12.1.7-r1", notes = [==[
### Maintenance
- bump Interface to 120107 (12.1.7) (#1170)

]==] },
  { version = "12.1.5-r10", notes = [==[
### Bug Fixes
- track Midnight season 2 Mistcrests instead of Dawncrests (#1166)
- show a red 0 for weekly-capped currencies held at 0 (#1163)

]==] },
  { version = "12.1.5-r9", notes = [==[
### Bug Fixes
- widen Summary columns on Forever so headers fit (#1161)

]==] },
  { version = "12.1.5-r8", notes = [==[
### Bug Fixes
- mail warnings, /played mute, empty reads, broker filters, house pruning (#1040, #1051) (#1157)

]==] },
  { version = "12.1.5-r7", notes = [==[
### Bug Fixes
- Upgrades cache TTL, fewer view rebuilds per show, shared achievement grid (#1028, #1054, #1100) (#1152)
- batch of six XS audit fixes (#1055, #1056, #1062, #1065, #1081, #1095) (#1150)
- do not dereference C_MajorFactions/C_WeeklyRewards at load in Characters (#1149)
- do not dereference C_MajorFactions at load (#1148)

]==] },
  { version = "12.1.5-r6", notes = [==[
### Bug Fixes
- batch of XS audit fixes (#1089, #1098, #1082, #1074, #1030, #1047, #1032) (#1132)
- refresh Overview stat cards, rep bars, claim badge on each open (#1059, #1099) (#1125)

]==] },
  { version = "12.1.5-r5", notes = [==[
### Bug Fixes
- open on first view when saved default is unregistered; keep bag slots hidden (#1053, #1061) (#1119)

]==] },
  { version = "12.1.5-r4", notes = [==[
### Features
- gate Midnight-only views and data behind a midnight feature on Forever (#987) (#992)

### Bug Fixes
- the Races tab lists Forever's races and classes on Forever (#958) (#1000)

]==] },
  { version = "12.1.5-r3", notes = [==[
### Features
- Warbandeer_Characters, Warbandeer and Warbandeer_Bars load on Forever (16001) (Epic #951) (#980)
- views and columns Forever lacks never register; class-id gaps skipped (Part of #958; merge after #978) (#979)

### Bug Fixes
- the Races tab handles races the race tables don't know (#958; merge before #980) (#990)

]==] },
  { version = "12.1.5-r2", notes = [==[
### Bug Fixes
- call the C_ APIs behind the deprecated shims, drop dead _G fallbacks (#949, PR 1 of 2) (#970)

]==] },
  { version = "12.1.5-r1", notes = [==[
### Bug Fixes
- replace item/coin globals removed in WoW 12.1.5 (#946)

### Maintenance
- target WoW 12.1.5 (Interface 120105) (#947)

]==] },
  { version = "12.1.0-r2", notes = [==[
### Bug Fixes
- match expansion skill by continent name, not marketing label (#914)
- show Horde BFA profession skills in the grid (#913)

]==] },
  { version = "12.1.0-r1", notes = [==[
### Maintenance
- shift gear-tier ilvl thresholds to the 12.1 season (#524) (#907)
- target WoW 12.1.0 (Interface 120100) (#905)

]==] },
  { version = "12.0.7-r38", notes = [==[
### Features
- credit Epithet in the Titles view tooltip (#901)

### Bug Fixes
- wrap long text in the Titles view tooltip (#902)

]==] },
  { version = "12.0.7-r37", notes = [==[
### Features
- click the Traveler's Log bar to open the Adventure Guide (#880)

]==] },
  { version = "12.0.7-r36", notes = [==[
### Bug Fixes
- keep the counter and wanted tally inside the window (#858)

### Refactoring
- extract the collection panel so both hosts render one implementation (#860)

]==] },
  { version = "12.0.7-r35", notes = [==[
### Features
- profile the grid build, and stop rebuilding a grid that was just built (#844)

### Bug Fixes
- dock the Overview set preview onto Warbandeer's own window (#852)
- nine view, command and rendering fixes from the 07-24 review (#846)
- re-measure the segmented toggle when its captions were unmeasurable at construction (#837)

### Refactoring
- promote the segmented Armor|Weapons toggle into LibNUI (#833)

]==] },
  { version = "12.0.7-r34", notes = [==[
### Performance
- scope a ratings refresh to the grid that can have changed (#828)
- build the Weapons grid on first use, not with the window (#825)

### Refactoring
- share the Armor|Weapons toggle with the embedded view (#815)

]==] },
  { version = "12.0.7-r33", notes = [==[
### Bug Fixes
- duplicate spec, dropdown refresh/leak, write-only counts, rename leftovers (#801)
- refit the host's width, show an empty state for any filter miss, clip the lockout arrow (#799)
- broadcast grid Shift-click wanted changes and let the room subscribe (#788)

### Refactoring
- share the upcoming tally and the scroll-into-view clamp (#813)

### Documentation
- reconcile DB version, optional deps, view count, and curse-id drift (#797)

]==] },
  { version = "12.0.7-r32", notes = [==[
### Features
- snapshot battle-pet species and names for offline readers (#726)
- persist display metadata for offline readers (#722)
- weapon tier ranks and Wanted in the Weapons grid (#719)
- PTR preview for the Weapons grid (#714)

]==] },
  { version = "12.0.7-r31", notes = [==[
### Features
- persist achievement snapshot (checklist completion + total points) (#704)

]==] },
  { version = "12.0.7-r30", notes = [==[
### Bug Fixes
- open PetsPanel hover tooltips leftward (#679)

]==] },
  { version = "12.0.7-r29", notes = [==[
### Features
- Weapons view — Armor/Weapons grid toggle, drill-in, difficulty labels (#626)

]==] },
  { version = "12.0.7-r28", notes = [==[
### Bug Fixes
- SetPropagateKeyboardInput combat guard, three widget nits, action-bar doc drift (#582, #583, #586) (#594)

### Maintenance
- finish renaming

]==] },
  { version = "12.0.7-r27", notes = [==[
### Features
- render the docked Bars preview at reduced scale to fit (#606)
- /wb debug on|off toggle for column-boundary guides (#603)
- empty state, pip legend, and autosizing Raid Lockouts column (#601)
- Great Vault view polish (#599)

### Bug Fixes
- resolve DB-version and doc/signature drift (#585, #586 items 2-5) (#593)
- five low-severity behavior nits (tames panel, buyback overlay, decor login-race, collectibles AH race, /wbb forget) (#592)

]==] },
  { version = "12.0.7-r26", notes = [==[
### Features
- track M+ keystone dungeon per character (#578)
- neighborhood endeavor + house-XP tracking (#577)
- switch Warbandeer logo generator to stag crest style (#576)

]==] },
  { version = "12.0.7-r25", notes = [==[
### Features
- Great Vault + weekly-lockout view (#568)

]==] },
  { version = "12.0.7-r24", notes = [==[
### Features
- Titles view — earned + earnable browser with optional Epithet enrichment (#562)
- per-character weekly profession knowledge tracking (#561)
- hover tooltips on Pets panel rows (pets + demons) (#558)
- show a white "--" for characters with "No Title" set (#557)

### Bug Fixes
- restore the gap between Traveler's Log and the section grid (#559)
- heal cell fonts when each faction table first becomes visible (#554)

]==] },
  { version = "12.0.7-r23", notes = [==[
### Features
- Traveler's Log progress + rewards-waiting tracker (#553)
- housing decor collection tracker (Warbandeer_Decor sibling) (#551)
- spread the Detail view across three columns (#547)
- track class mounts + spec tints in the appearance card (#545)
- per-character current-title column backed by a titles broker (#537)

### Refactoring
- autosize the Gold column via a new minWidth floor (#540) (#544)
- decouple the totals footer from column widths (#541)

]==] },
  { version = "12.0.7-r22", notes = [==[
### Features
- track Warlock green fire (The Codex of Xerrath) as a collectible (#523)
- add how-to-obtain hints to the Challenge Tames checklist (#520)
- match Hunter pets against a curated Challenge Tames checklist (#517)
- track Hunter ability tomes and fill missing skill tames (#512)
- show how-to-obtain hint for unowned appearance collectibles (#511)
- track Warlock demons (name + species) in the Demons panel (#505)
- track hunter pets (active + stable) in a docked roster panel (#502)

### Bug Fixes
- gate the scrollbar gutter on the same range the bar shows on (#519)

]==] },
  { version = "12.0.7-r21", notes = [==[
### Features
- track learned class unlocks — Druid Tome of the Wilds + Hunter Skill Tames (#497)
- track class appearance glyphs on the Detail view (#494)

### Bug Fixes
- renown bars fill by within-rank progress, not rank count (#493)

]==] },
  { version = "12.0.7-r20", notes = [==[
### Features
- add shared ui.BarsPreview widget; migrate Warbandeer onto it (#467)

]==] },
  { version = "12.0.7-r19", notes = [==[
### Features
- add a Dragonflight tab and group seasonal reps to the bottom (#457)
- flag claimable paragon rewards with a pulsing bag + picker badge (#456)

### Bug Fixes
- view/data consistency fixes + QuestXP sub-1% display (#448) (#458)

]==] },
  { version = "12.0.7-r18", notes = [==[
### Features
- flag characters with uncaptured profession detail (#434)
- opt-in sortable columns (clickable header + sort arrow) (#432)
- mark logged-in character with the shared gold row wash (#431)
- add a Both-factions view via a 3-way faction control (#430)
- consolidate Warbandeer gold display onto shared coin formatters (#429)
- drag the window by the preview's heading strip (#423)
- real-layout Bars preview (addon-aware) (#419) (#421)

### Refactoring
- adopt VirtualList for the faction-row list (#437)

]==] },
  { version = "12.0.7-r17", notes = [==[
### Features
- overhaul Bars Apply panel UX (#365) (#418)
- highlight the grid cell of the set shown in the dressing room (#416)

]==] },
  { version = "12.0.7-r16", notes = [==[
### Features
- show guild name in the character summary tooltip (#390)

]==] },
  { version = "12.0.7-r15", notes = [==[
### Features
- in-game changelog viewer, wired for Warbandeer (#340) (#375)
- add settings for default bar-apply toggle states (#336) (#374)

### Bug Fixes
- heal Summary cell fonts on cold-session first open (#357) (#373)

]==] },
  { version = "12.0.7-r14", notes = [==[
### Features
- Unalloyed Abundance summary column + throttle delves rescan (#320) (#361)

### Bug Fixes
- four view edge cases (ilvl tooltip order, faction-color mutation, achievement refresh, soonest-expiry) (#356)

### Documentation
- #320 safe doc/dead-code batch (partial) (#351)
]==] },
  { version = "12.0.7-r13", notes = [==[
### Features
- recommended consumables box from ClassCodex (#269)
- right-click the rail logo for the Settings + views menu (#270)
- daily playtime tracking
- Alt+W keybinding — tap to toggle, hold for a radial view selector (#212)

### Bug Fixes
- auto-load Bindings.xml + group under a Warbandeer category
- restore the 1px border on the titlebar filter pickers (#260)

### Refactoring
- shared ns.Colors hex/code/wrap/className helpers (#261)
- split summaryCol/profs.lua craft hints into profsCraft.lua (#258)
- split ReputationsView into reps/ data + render files (#256)
]==] },
  { version = "12.0.7-r12", notes = [==[
### Features
- track weekly Delver's Bounty per character (#249)

### Bug Fixes
- scroll range should match the filtered row count (#248)
- say "appearances" instead of "cells" in user-facing text (#247)

### Refactoring
- extract ProfsView data/helpers to profs/ProfsData.lua (#255)
- split Overview.lua into views/overview/ files (#254)
]==] },
  { version = "12.0.7-r11", notes = [==[
### Features
- Tier C — 100% coverage + Trading Post (#222) (#240)
]==] },
  { version = "12.0.7-r10", notes = [==[
### Features
- expansion + category filters in a shared strip; FilterDropdown → LibNUI (#234)
- PTR set preview — live/PTR toggle for upcoming sets (#225)

### Bug Fixes
- PTR preview crash + show only upcoming sets when toggled (#228)
- survive 12.1.0 rename of OpenAchievementFrameToAchievement (#227)

### Refactoring
- reuse the standalone DataView in Warbandeer's collected view (#230)
]==] },
  { version = "12.0.7-r9", notes = [==[
### Features
- add a settings toggle for the minimap button (#218)
]==] },
  { version = "12.0.7-r8", notes = [==[
### Features
- show the view menu on compartment right-click (#217)
- flag pending mail with an envelope that trumps the count (#210)
- add a minimap button (#215)
]==] },
  { version = "12.0.7-r7", notes = [==[
### Features
- per-character Catalyst Unbound indicator (#209)
- track Shard of Dundun (weekly Abundance currency) (#208)
- this-patch playtime + equal-thirds section layout (#207)

### Refactoring
- rename the 'Midnight' view to 'Milestones' (#211)
]==] },
  { version = "12.0.7-r6", notes = [==[
### Features
- add wanted/tier icons to overview tier sets
- swap arrow-key pairs (Up/Down select, Left/Right page) (#192)
- tooltips on Top Characters ilvl + set cells (#185)
- wanted flag + S/A/B/C/F tier ranking for transmog sets

### Bug Fixes
- sync the embedded view header with the /collected window (#204)
- honor a column's own click action instead of always opening Detail (#197)
- guard missing weeklies table in the DMF column (#196)
- correct the Catch-up column tooltip text (#194)
- compute gear-upgrade column off the render frame (#191)
- show cloaks in set tooltip and live-refresh counts (#181)
- update grid view when set rating changes
- ensure Summary columns backing table; namespace setting variables

### Maintenance
- rename /wb repsdebug to /wb reps0 (#201)

### Documentation
- annotate ShowGemTooltip on the Warbandeer class (#195)
- clarify debug message for uncategorized factions
]==] },
  { version = "12.0.7-r5", notes = [==[
### Features
- warband-wide reputations view on the Warbandeer nav bar (#177)
- owned-auction tracking + expiry Summary column (#171)
- cross-alt mail tracking + expiry warnings (#167)
- green Up count when an upgrade is equippable now (#161)
- hover enchant/socket notes for what they grant (#159)
- confirm before accepting a wrong enchant on right-click
- add /wb enchants list + clear for accepted wrong-enchants
- flag wrong (non-recommended) enchants with a per-item accept list

### Bug Fixes
- handle secret combat-rating values in the stat grid (#168)
- keep adequate spacing between columns after hides (#160)
]==] },
  { version = "12.0.7-r4", notes = [==[
### Features
- include the active spec in the header subtitle
- name the mastery tooltip after the character's spec
- explain each secondary stat on its percentage hover
- let over-target stat vertices overshoot the guide up to 1.2x
- add secondary-stat radar chart to the stat grid

### Bug Fixes
- resolve spec data from the played spec, not the loot spec
- plot the stat radar as target fulfilment, not rating balance
]==] },
  { version = "12.0.7-r3", notes = [==[
### Features
- clear warband-bank upgrade markers when the item is withdrawn (#156)
- click a suggested upgrade to flash it in open bags/bank (#152)
- add per-column show/hide settings (#151)
- track Untainted Mana-Crystals currency column (#150)
]==] },
  { version = "12.0.7-r2", notes = [==[
### Features
- ilvl addon
- prefix suggested upgrade line with red [UP] -> tag (#147)

### Other Changes
- Merge branch 'main' of https://github.com/nazumods/wow
]==] },
  { version = "12.0.7-r1", notes = [==[
### Features
- hover tooltip on a stat cell showing target status (#146)
- secondary-stat panel with top-stat highlight (#144)
- detect empty gem sockets + recommend a gem (#140)
- recommend which enchant to apply to a missing slot (#138)
- surface missing-enchant gaps in tooltip + Warbandeer views (#136)

### Bug Fixes
- recommend the unique diamond on one socket, fill the rest (#143)
- stack gear sub-line notes (upgrade / enchant / socket) on separate lines (#142)

### Other Changes
- Support 12.0.7 + flag uncaptured secondary stats in /wbc missing (#145)
]==] },
}
