---@class ShadowsOfUI_DMF
local ns = select(2, ...)

-- In-game changelog (newest first), shown via the "Changelog" button in this
-- addon's settings. Appended automatically at release by release.sh from the same
-- conventional-commit grouping used for the GitHub/CurseForge release notes.
---@type { version: string, notes: string }[]
ns.changelog = {
  { version = "12.1.7-r1", notes = [==[
### Maintenance
- bump Interface to 120107 (12.1.7) (#1170)

]==] },
  { version = "12.1.5-r1", notes = [==[
### Maintenance
- target WoW 12.1.5 (Interface 120105) (#947)

]==] },
  { version = "12.1.0-r1", notes = [==[
### Maintenance
- target WoW 12.1.0 (Interface 120100) (#905)

]==] },
  { version = "12.0.7-r4", notes = [==[
### Features
- query map waypoint support and honour the new wasSet return (#785)

]==] },
  { version = "12.0.7-r3", notes = [==[
### Features
- roll out in-game changelog viewer to all ShadowsOfUI addons (#340) (#376)

]==] },
  { version = "12.0.7-r2", notes = [==[
### Bug Fixes
- DMF pin pooling, Ilvl stale-paint guard, Alias live name, HideBagBar ipairs (#320) (#363)
- guard auto-buy against a 0/nil maxStack hang and extended-cost items (#353)
]==] },
  { version = "12.0.7-r1", notes = [==[
### Other Changes
- Support 12.0.7 + flag uncaptured secondary stats in /wbc missing (#145)
]==] },
}
