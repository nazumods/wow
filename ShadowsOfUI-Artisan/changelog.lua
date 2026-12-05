---@class ShadowsOfUI_Artisan
local ns = select(2, ...)

-- In-game changelog (newest first), shown via the "Changelog" button in this
-- addon's settings. Appended automatically at release by release.sh from the same
-- conventional-commit grouping used for the GitHub/CurseForge release notes.
---@type { version: string, notes: string }[]
ns.changelog = {
  { version = "12.1.7-r2", notes = [==[
### Refactoring
- share profession helpers via WarbandeerApi (#1187)

]==] },
  { version = "12.1.7-r1", notes = [==[
### Maintenance
- bump Interface to 120107 (12.1.7) (#1170)

]==] },
  { version = "12.1.5-r3", notes = [==[
### Bug Fixes
- survive the 12.1.7 ProfessionsBook rewrite (#1167)

]==] },
  { version = "12.1.5-r2", notes = [==[
### Bug Fixes
- batch of six XS audit fixes (#1055, #1056, #1062, #1065, #1081, #1095) (#1150)

]==] },
  { version = "12.1.5-r1", notes = [==[
### Maintenance
- target WoW 12.1.5 (Interface 120105) (#947)

]==] },
  { version = "12.1.0-r1", notes = [==[
### Maintenance
- target WoW 12.1.0 (Interface 120100) (#905)

]==] },
  { version = "12.0.7-r6", notes = [==[
### Maintenance
- add curse project

]==] },
  { version = "12.0.7-r5", notes = [==[
### Features
- flag uncaptured profession detail on the spellbook page (#436)

]==] },
  { version = "12.0.7-r4", notes = [==[
### Features
- roll out in-game changelog viewer to all ShadowsOfUI addons (#340) (#376)

### Bug Fixes
- gate book badge on SpellButton1 shown to avoid phantom badge in emptied slot (#320) (#366)

]==] },
  { version = "12.0.7-r3", notes = [==[
### Features
- show the Moxie badge on the Crafting Orders tab (#296)

### Bug Fixes
- place the orders badge beside the OrderView concentration, not over it (#299)
]==] },
  { version = "12.0.7-r2", notes = [==[
### Refactoring
- shared ns.Colors hex/code/wrap/className helpers (#261)
]==] },
  { version = "12.0.7-r1", notes = [==[
### Features
- badge the crafting window too, beside concentration
- add ShadowsOfUI-Artisan profession-currency badge

### Style
- size, colour, and centre the crafting-window badge by concentration
]==] },
}
