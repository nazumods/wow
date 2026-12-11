---@type Warbandeer_Collected
local ns = select(2, ...)
local tinsert = tinsert
-- luacheck: no max line length
-- Generated from wago.tools weapon PTR delta (live 12.1.7.71401 vs PTR 12.2.0.71371 [wowxptr], 2026-12-10) by tools/update-sets.ps1 -Weapons -PtrDelta.
-- Weapon/off-hand APPEARANCES on the PTR but not yet on live ("upcoming"), same source x weapon
-- type shape as weaponsources.lua. VOLATILE — regenerate on demand; not part of the weekly refresh.

---@class Warbandeer_Collected
---@field WeaponPtrSources table[] PTR-only weapon-appearance source groups (same shape as ns.WeaponSources)
---@field WeaponPtrBuild { live: string, ptr: string } the builds this delta was generated from
ns.WeaponPtrSources = {}
ns.WeaponPtrBuild = { live = "12.1.7.71401", ptr = "12.2.0.71371" }

tinsert(ns.WeaponPtrSources, {
  id = 9300040,
  name = "Vendor",
  release = 0,
  category = "Vendor",
  types = {
    [13] = { 135886 },
    [14] = { 135890 },
    [15] = { 135889 },
    [16] = { 135887 },
    [17] = { 135888 },
    [20] = { 135892 },
    [21] = { 135897 },
    [22] = { 135901 },
    [24] = { 135895 },
    [23] = { 135896 },
    [28] = { 135891 },
    [25] = { 135893 },
    [27] = { 135902 },
    [26] = { 135894 },
    [12] = { 135900 },
    [18] = { 135899 },
    [19] = { 135898 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9300100,
  name = "Trading Post",
  release = 0,
  category = "Trading Post",
  types = {
    [14] = { 134737, 142239, 142243, 142244, 142245 },
    [17] = { 141408, 141409, 141410, 141411 },
    [21] = { 142238, 142240, 142241, 142242 },
    [27] = { 141412, 141413, 141414, 141415 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9300041,
  name = "Vendor",
  release = 1,
  category = "Vendor",
  types = {
    [13] = { 134739, 142211 },
    [14] = { 134745, 141972, 142205 },
    [15] = { 135296, 141920 },
    [16] = { 135302, 141907, 141928 },
    [17] = { 134663 },
    [20] = { 142037 },
    [21] = { 135355, 142025 },
    [22] = { 135439 },
    [24] = { 137934, 142199 },
    [23] = { 134646, 141999, 142225 },
    [28] = { 135324, 142013 },
    [25] = { 140504 },
    [26] = { 134757, 142193 },
    [18] = { 135334, 138554 },
    [19] = { 135308, 142019 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9201328,
  name = "The Gearhold",
  release = 12,
  category = "Raid",
  types = {
    [13] = { 142210, 142214, 142216 },
    [14] = { 142204, 142207, 142208, 142209 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9201327,
  name = "The Worldcore",
  release = 12,
  category = "Raid",
  types = {
    [13] = { 142215 },
    [14] = { 141971, 141974, 141975, 141976 },
    [15] = { 135942, 141919, 141922, 141923, 141924 },
    [16] = { 141906, 141909, 141910, 141911, 141927, 141930, 141931, 141932 },
    [20] = { 142036, 142039, 142040, 142041 },
    [21] = { 142024, 142027, 142028, 142029 },
    [22] = { 138803, 138804 },
    [24] = { 142198, 142201, 142202, 142203 },
    [23] = { 141998, 142001, 142002, 142003, 142224, 142227, 142228, 142229 },
    [28] = { 142012, 142015, 142016, 142017 },
    [25] = { 140503, 140506, 140507, 140508 },
    [26] = { 142192, 142195, 142196, 142197 },
    [18] = { 138553, 138556, 138557, 138558, 142030, 142033, 142034, 142035 },
    [19] = { 135830, 142018, 142021, 142022, 142023 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9201329,
  name = "Thraegar's Stand",
  release = 12,
  category = "Dungeon",
  types = {
    [14] = { 134748 },
    [16] = { 135305 },
    [17] = { 134666 },
    [24] = { 135934 },
    [23] = { 134649 },
    [26] = { 134760 },
    [19] = { 135311 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9300032,
  name = "Quest",
  release = 12,
  category = "Quest",
  types = {
    [13] = { 134741 },
    [14] = { 134747 },
    [15] = { 135298 },
    [16] = { 135304 },
    [21] = { 135357 },
    [24] = { 137936 },
    [23] = { 134648 },
    [28] = { 135326 },
    [25] = { 84809 },
    [26] = { 134759 },
    [18] = { 127419, 135336 },
    [19] = { 135310 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9300052,
  name = "Vendor",
  release = 12,
  category = "Vendor",
  types = {
    [13] = { 134743, 142213 },
    [14] = { 134749, 141973, 142206 },
    [15] = { 135300, 141921 },
    [16] = { 135306, 141908, 141929 },
    [17] = { 134667 },
    [20] = { 142038 },
    [21] = { 135359, 142026 },
    [22] = { 135443 },
    [24] = { 137938, 142200 },
    [23] = { 134650, 142000, 142226 },
    [28] = { 135328, 142014 },
    [25] = { 140505 },
    [26] = { 134761, 142194 },
    [18] = { 135338, 138555 },
    [19] = { 135312, 142020 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9300072,
  name = "World Drop",
  release = 12,
  category = "World Drop",
  types = {
    [13] = { 134738 },
    [14] = { 84796, 134744 },
    [15] = { 135295 },
    [16] = { 91758, 135301 },
    [17] = { 91753, 134662 },
    [20] = { 84729 },
    [21] = { 135354 },
    [22] = { 84786, 135438 },
    [24] = { 84782 },
    [23] = { 84692, 134645 },
    [28] = { 135323 },
    [25] = { 84811 },
    [26] = { 84791, 134756 },
    [18] = { 84344, 135333 },
    [19] = { 135307 },
  },
})

tinsert(ns.WeaponPtrSources, {
  id = 9300092,
  name = "Crafted",
  release = 12,
  category = "Crafted",
  types = {
    [15] = { 94399 },
    [18] = { 90622 },
  },
})
