---@class ShadowsOfUI_HousingVendor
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
  { version = "12.0.7-r5", notes = [==[
### Features
- surface Wanted at decor vendors (#895)

]==] },
  { version = "12.0.7-r4", notes = [==[
### Bug Fixes
- five low-severity behavior nits (tames panel, buyback overlay, decor login-race, collectibles AH race, /wbb forget) (#592)

]==] },
  { version = "12.0.7-r3", notes = [==[
### Bug Fixes
- refresh overlays when a decor is learned from bags (#481)

### Refactoring
- centralize overlay indicators in a hide-on-create helper (#480)

]==] },
  { version = "12.0.7-r2", notes = [==[
### Features
- decor overlays in bags/bank/Bagnon + shared HousingDecorApi (#477)

]==] },
  { version = "12.0.7-r1", notes = [==[
### Features
- housing decor owned-count + first-acquisition overlay at vendors (#465)

]==] },
  { version = "12.0.7-r0", notes = [==[
### Features
- add ShadowsOfUI-HousingVendor addon (#463)
]==] },
}
