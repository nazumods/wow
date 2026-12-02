---@class ShadowsOfUI_XP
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
  { version = "12.1.5-r2", notes = [==[
### Features
- 12 TOC-only addons load on Forever (16001); HideBagBar skips a missing frame and hides the key ring (#956, merge after #955) (#973)

]==] },
  { version = "12.1.5-r1", notes = [==[
### Maintenance
- target WoW 12.1.5 (Interface 120105) (#947)

]==] },
  { version = "12.1.0-r1", notes = [==[
### Maintenance
- target WoW 12.1.0 (Interface 120100) (#905)

]==] },
  { version = "12.0.7-r5", notes = [==[
### Features
- roll out in-game changelog viewer to all ShadowsOfUI addons (#340) (#376)

]==] },
  { version = "12.0.7-r4", notes = [==[
### Bug Fixes
- restore corrupt ShadowsOfUI logo PNGs from CurseForge (#347)
]==] },
  { version = "12.0.7-r3", notes = [==[
### Bug Fixes
- batch confident Medium-severity fixes from the suite review (#285)
]==] },
  { version = "12.0.7-r2", notes = [==[
### Documentation
- document that hiding Blizzard's tracking bar at max level is intentional (#198)
]==] },
  { version = "12.0.7-r1", notes = [==[
### Other Changes
- Support 12.0.7 + flag uncaptured secondary stats in /wbc missing (#145)
]==] },
}
