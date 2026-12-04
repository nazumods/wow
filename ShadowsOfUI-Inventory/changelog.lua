---@class ShadowsOfUI_Inventory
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
- ShadowsOfUI-Inventory, -Quests and -Reputations load on Forever (16001) (#960; merge after the core-TOCs PR) (#981)

]==] },
  { version = "12.1.5-r1", notes = [==[
### Bug Fixes
- replace item/coin globals removed in WoW 12.1.5 (#946)

### Maintenance
- target WoW 12.1.5 (Interface 120105) (#947)

]==] },
  { version = "12.1.0-r1", notes = [==[
### Maintenance
- target WoW 12.1.0 (Interface 120100) (#905)

]==] },
  { version = "12.0.7-r6", notes = [==[
### Refactoring
- match the .toc and references to the renamed folder (#725)

]==] },
  { version = "12.0.7-r5", notes = [==[
### Other Changes
- rename to Inventory, fix logo, add curse project id

]==] },
  { version = "12.0.7-r4", notes = [==[
### Features
- roll out in-game changelog viewer to all ShadowsOfUI addons (#340) (#376)

]==] },
  { version = "12.0.7-r3", notes = [==[
### Features
- add logo + reusable Tooling/ logo generator (#346)
]==] },
  { version = "12.0.7-r2", notes = [==[
### Refactoring
- shared ns:OnItemTooltip item-tooltip hook helper (#262)
- shared ns.Colors hex/code/wrap/className helpers (#261)
]==] },
  { version = "12.0.7-r1", notes = [==[
### Features
- rename tooltip header to "Warband Inventory" (#174)
- cross-alt mail tracking + expiry warnings (#167)
- cross-alt item-count tooltip (ShadowsOfUI-WarbandInventory) (#165)
]==] },
}
