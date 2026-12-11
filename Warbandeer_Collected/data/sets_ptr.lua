---@type Warbandeer_Collected
local ns = select(2, ...)
local tinsert = tinsert
-- Generated from wago.tools TransmogSet PTR delta (live 12.1.7.71401 vs PTR 12.2.0.71371 [wowxptr], 2026-12-10) by tools/update-sets.ps1 -PtrDelta.
-- Sets present on the PTR but not yet on live ("upcoming"). VOLATILE — regenerate
-- on demand; not part of the weekly live refresh. release tags the newest expansion;
-- instance/difficulty are omitted (no lockouts for unreleased content).

---@class Warbandeer_Collected
---@field PtrSets table[] PTR-only set groups (same shape as ns.Sets)
---@field PtrBuild { live: string, ptr: string } the builds this delta was generated from
ns.PtrSets = {}
ns.PtrBuild = { live = "12.1.7.71401", ptr = "12.2.0.71371" }

tinsert(ns.PtrSets, {
  id = 404,
  name = "The Venomous Abyss (Heroic)",
  release = 12,
  sets = {
    {},
    {},
    {},
    {},
    { id = 6388, name = "Wings of Dawn", classId = 5 },
  },
})

tinsert(ns.PtrSets, {
  id = 404,
  name = "The Venomous Abyss (Mythic)",
  release = 12,
  sets = {
    {},
    {},
    {},
    {},
    {},
    {},
    { id = 6361, name = "Echoes of the Radiant Song", classId = 7 },
  },
})

tinsert(ns.PtrSets, {
  id = 414,
  name = "[DNT] Expansion Season X (Aspirant and War Mode)",
  release = 12,
  sets = {
    { id = 5952, name = "[DNT] Season Skirmisher's Plate Armor", classId = 1 },
    { id = 5952, name = "[DNT] Season Skirmisher's Plate Armor", classId = 2 },
    { id = 5953, name = "[DNT] Season Skirmisher's Chain Armor", classId = 3 },
    { id = 5954, name = "[DNT] Season Skirmisher's Leather Armor", classId = 4 },
    { id = 5955, name = "[DNT] Season Skirmisher's Silk Armor", classId = 5 },
    { id = 5952, name = "[DNT] Season Skirmisher's Plate Armor", classId = 6 },
    { id = 5953, name = "[DNT] Season Skirmisher's Chain Armor", classId = 7 },
    { id = 5955, name = "[DNT] Season Skirmisher's Silk Armor", classId = 8 },
    { id = 5955, name = "[DNT] Season Skirmisher's Silk Armor", classId = 9 },
    { id = 5954, name = "[DNT] Season Skirmisher's Leather Armor", classId = 10 },
    { id = 5954, name = "[DNT] Season Skirmisher's Leather Armor", classId = 11 },
    { id = 5954, name = "[DNT] Season Skirmisher's Leather Armor", classId = 12 },
    { id = 5953, name = "[DNT] Season Skirmisher's Chain Armor", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 414,
  name = "[DNT] Expansion Season X (Gladiator)",
  release = 12,
  sets = {
    { id = 5956, name = "[DNT] Season Gladiator's Plate Armor", classId = 1 },
    { id = 5991, name = "[DNT] Season Gladiator's Plate Armor", classId = 2 },
    { id = 6012, name = "[DNT] Season Gladiator's Chain Armor", classId = 3 },
    { id = 5977, name = "[DNT] Season Gladiator's Leather Armor", classId = 4 },
    { id = 5984, name = "[DNT] Season Gladiator's Silk Armor", classId = 5 },
    { id = 6042, name = "[DNT] Season Gladiator's Plate Armor", classId = 6 },
    { id = 5970, name = "[DNT] Season Gladiator's Chain Armor", classId = 7 },
    { id = 6005, name = "[DNT] Season Gladiator's Silk Armor", classId = 8 },
    { id = 5963, name = "[DNT] Season Gladiator's Silk Armor", classId = 9 },
    { id = 5998, name = "[DNT] Season Gladiator's Leather Armor", classId = 10 },
    { id = 6028, name = "[DNT] Season Gladiator's Leather Armor", classId = 11 },
    { id = 6035, name = "[DNT] Season Gladiator's Leather Armor", classId = 12 },
    { id = 6019, name = "[DNT] Season Gladiator's Chain Armor", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 414,
  name = "[DNT] Expansion Season X (Elite)",
  release = 12,
  sets = {
    { id = 5962, name = "[DNT] Season Gladiator's Plate Armor", classId = 1 },
    { id = 5997, name = "[DNT] Season Gladiator's Plate Armor", classId = 2 },
    { id = 6018, name = "[DNT] Season Gladiator's Chain Armor", classId = 3 },
    { id = 5983, name = "[DNT] Season Gladiator's Leather Armor", classId = 4 },
    { id = 5990, name = "[DNT] Season Gladiator's Silk Armor", classId = 5 },
    { id = 6048, name = "[DNT] Season Gladiator's Plate Armor", classId = 6 },
    { id = 5976, name = "[DNT] Season Gladiator's Chain Armor", classId = 7 },
    { id = 6011, name = "[DNT] Season Gladiator's Silk Armor", classId = 8 },
    { id = 5969, name = "[DNT] Season Gladiator's Silk Armor", classId = 9 },
    { id = 6004, name = "[DNT] Season Gladiator's Leather Armor", classId = 10 },
    { id = 6034, name = "[DNT] Season Gladiator's Leather Armor", classId = 11 },
    { id = 6041, name = "[DNT] Season Gladiator's Leather Armor", classId = 12 },
    { id = 6025, name = "[DNT] Season Gladiator's Chain Armor", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 416,
  name = "Midnight Season 3 (Aspirant and War Mode)",
  release = 12,
  sets = {
    { id = 6167, name = "Twilight Skirmisher's Plate Armor", classId = 1 },
    { id = 6167, name = "Twilight Skirmisher's Plate Armor", classId = 2 },
    { id = 6169, name = "Twilight Skirmisher's Chain Armor", classId = 3 },
    { id = 6168, name = "Twilight Skirmisher's Leather Armor", classId = 4 },
    { id = 6166, name = "Twilight Skirmisher's Silk Armor", classId = 5 },
    { id = 6167, name = "Twilight Skirmisher's Plate Armor", classId = 6 },
    { id = 6169, name = "Twilight Skirmisher's Chain Armor", classId = 7 },
    { id = 6166, name = "Twilight Skirmisher's Silk Armor", classId = 8 },
    { id = 6166, name = "Twilight Skirmisher's Silk Armor", classId = 9 },
    { id = 6168, name = "Twilight Skirmisher's Leather Armor", classId = 10 },
    { id = 6168, name = "Twilight Skirmisher's Leather Armor", classId = 11 },
    { id = 6168, name = "Twilight Skirmisher's Leather Armor", classId = 12 },
    { id = 6169, name = "Twilight Skirmisher's Chain Armor", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 416,
  name = "Midnight Season 3 (Elite)",
  release = 12,
  sets = {
    { id = 6198, name = "Twilight Gladiator's Plate Armor", classId = 1 },
    { id = 6195, name = "Twilight Gladiator's Plate Armor", classId = 2 },
    { id = 6242, name = "Twilight Gladiator's Chain Armor", classId = 3 },
    { id = 6232, name = "Twilight Gladiator's Leather Armor", classId = 4 },
    { id = 6171, name = "Twilight Gladiator's Silk Armor", classId = 5 },
    { id = 6203, name = "Twilight Gladiator's Plate Armor", classId = 6 },
    { id = 6245, name = "Twilight Gladiator's Chain Armor", classId = 7 },
    { id = 6190, name = "Twilight Gladiator's Silk Armor", classId = 8 },
    { id = 6188, name = "Twilight Gladiator's Silk Armor", classId = 9 },
    { id = 6240, name = "Twilight Gladiator's Leather Armor", classId = 10 },
    { id = 6239, name = "Twilight Gladiator's Leather Armor", classId = 11 },
    { id = 6221, name = "Twilight Gladiator's Leather Armor", classId = 12 },
    { id = 6251, name = "Twilight Gladiator's Chain Armor", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 416,
  name = "Midnight Season 3 (Gladiator)",
  release = 12,
  sets = {
    { id = 6207, name = "Twilight Gladiator's Plate Armor", classId = 1 },
    { id = 6193, name = "Twilight Gladiator's Plate Armor", classId = 2 },
    { id = 6249, name = "Twilight Gladiator's Chain Armor", classId = 3 },
    { id = 6236, name = "Twilight Gladiator's Leather Armor", classId = 4 },
    { id = 6175, name = "Twilight Gladiator's Silk Armor", classId = 5 },
    { id = 6206, name = "Twilight Gladiator's Plate Armor", classId = 6 },
    { id = 6260, name = "Twilight Gladiator's Chain Armor", classId = 7 },
    { id = 6185, name = "Twilight Gladiator's Silk Armor", classId = 8 },
    { id = 6177, name = "Twilight Gladiator's Silk Armor", classId = 9 },
    { id = 6228, name = "Twilight Gladiator's Leather Armor", classId = 10 },
    { id = 6233, name = "Twilight Gladiator's Leather Armor", classId = 11 },
    { id = 6229, name = "Twilight Gladiator's Leather Armor", classId = 12 },
    { id = 6259, name = "Twilight Gladiator's Chain Armor", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 417,
  name = "Radiant Raiment",
  release = 12,
  sets = {
    { id = 6273, name = "Plate of the Radiant Core", classId = 1 },
    { id = 6273, name = "Plate of the Radiant Core", classId = 2 },
    { id = 6272, name = "Chains of the Radiant Core", classId = 3 },
    { id = 6271, name = "Garb of the Radiant Core", classId = 4 },
    { id = 6270, name = "Regalia of the Radiant Core", classId = 5 },
    { id = 6273, name = "Plate of the Radiant Core", classId = 6 },
    { id = 6272, name = "Chains of the Radiant Core", classId = 7 },
    { id = 6270, name = "Regalia of the Radiant Core", classId = 8 },
    { id = 6270, name = "Regalia of the Radiant Core", classId = 9 },
    { id = 6271, name = "Garb of the Radiant Core", classId = 10 },
    { id = 6271, name = "Garb of the Radiant Core", classId = 11 },
    { id = 6271, name = "Garb of the Radiant Core", classId = 12 },
    { id = 6272, name = "Chains of the Radiant Core", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 420,
  name = "Azerite Gear",
  release = 12,
  sets = {
    { id = 6332, name = "Faceted Prismguard's War Regalia", classId = 1 },
    { id = 6332, name = "Faceted Prismguard's War Regalia", classId = 2 },
    { id = 6333, name = "Resonant Crystalwarden's Array", classId = 3 },
    { id = 6334, name = "Prismatic Gemkeeper's Trappings", classId = 4 },
    { id = 6335, name = "Crystalline Shardwatcher's Raiment", classId = 5 },
    { id = 6332, name = "Faceted Prismguard's War Regalia", classId = 6 },
    { id = 6333, name = "Resonant Crystalwarden's Array", classId = 7 },
    { id = 6335, name = "Crystalline Shardwatcher's Raiment", classId = 8 },
    { id = 6335, name = "Crystalline Shardwatcher's Raiment", classId = 9 },
    { id = 6334, name = "Prismatic Gemkeeper's Trappings", classId = 10 },
    { id = 6334, name = "Prismatic Gemkeeper's Trappings", classId = 11 },
    { id = 6334, name = "Prismatic Gemkeeper's Trappings", classId = 12 },
    { id = 6333, name = "Resonant Crystalwarden's Array", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 423,
  name = "The Worldcore (Raid Finder)",
  release = 12,
  sets = {
    { id = 6339, name = "Apex of Slaughter", classId = 1 },
    { id = 6347, name = "Stand of the Wrathful Judicator", classId = 2 },
    { id = 6355, name = "Trappings of the Lightless Tracker", classId = 3 },
    { id = 6363, name = "Blacktalon Enforcer's Attire", classId = 4 },
    { id = 6387, name = "Wings of Dawn", classId = 5 },
    { id = 6343, name = "Plaguefiend's Undying Grasp", classId = 6 },
    { id = 6359, name = "Echoes of the Radiant Song", classId = 7 },
    { id = 6383, name = "Fury of the Flights", classId = 8 },
    { id = 6379, name = "Chains of the Fel Dominator", classId = 9 },
    { id = 6367, name = "Burden of the Ox's Chosen", classId = 10 },
    { id = 6375, name = "Raiment of Elune's Chosen", classId = 11 },
    { id = 6371, name = "Dance of the Shivarra", classId = 12 },
    { id = 6351, name = "Visage of the Dread Aspect", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 423,
  name = "The Worldcore (Normal)",
  release = 12,
  sets = {
    { id = 6338, name = "Apex of Slaughter", classId = 1 },
    { id = 6346, name = "Stand of the Wrathful Judicator", classId = 2 },
    { id = 6354, name = "Trappings of the Lightless Tracker", classId = 3 },
    { id = 6362, name = "Blacktalon Enforcer's Attire", classId = 4 },
    { id = 6386, name = "Wings of Dawn", classId = 5 },
    { id = 6342, name = "Plaguefiend's Undying Grasp", classId = 6 },
    { id = 6358, name = "Echoes of the Radiant Song", classId = 7 },
    { id = 6382, name = "Fury of the Flights", classId = 8 },
    { id = 6378, name = "Chains of the Fel Dominator", classId = 9 },
    { id = 6366, name = "Burden of the Ox's Chosen", classId = 10 },
    { id = 6374, name = "Raiment of Elune's Chosen", classId = 11 },
    { id = 6370, name = "Dance of the Shivarra", classId = 12 },
    { id = 6350, name = "Visage of the Dread Aspect", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 423,
  name = "The Worldcore (Heroic)",
  release = 12,
  sets = {
    { id = 6340, name = "Apex of Slaughter", classId = 1 },
    { id = 6348, name = "Stand of the Wrathful Judicator", classId = 2 },
    { id = 6356, name = "Trappings of the Lightless Tracker", classId = 3 },
    { id = 6364, name = "Blacktalon Enforcer's Attire", classId = 4 },
    {},
    { id = 6344, name = "Plaguefiend's Undying Grasp", classId = 6 },
    { id = 6360, name = "Echoes of the Radiant Song", classId = 7 },
    { id = 6384, name = "Fury of the Flights", classId = 8 },
    { id = 6380, name = "Chains of the Fel Dominator", classId = 9 },
    { id = 6368, name = "Burden of the Ox's Chosen", classId = 10 },
    { id = 6376, name = "Raiment of Elune's Chosen", classId = 11 },
    { id = 6372, name = "Dance of the Shivarra", classId = 12 },
    { id = 6352, name = "Visage of the Dread Aspect", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 423,
  name = "The Worldcore (Mythic)",
  release = 12,
  sets = {
    { id = 6341, name = "Apex of Slaughter", classId = 1 },
    { id = 6349, name = "Stand of the Wrathful Judicator", classId = 2 },
    { id = 6357, name = "Trappings of the Lightless Tracker", classId = 3 },
    { id = 6365, name = "Blacktalon Enforcer's Attire", classId = 4 },
    { id = 6389, name = "Wings of Dawn", classId = 5 },
    { id = 6345, name = "Plaguefiend's Undying Grasp", classId = 6 },
    {},
    { id = 6385, name = "Fury of the Flights", classId = 8 },
    { id = 6381, name = "Chains of the Fel Dominator", classId = 9 },
    { id = 6369, name = "Burden of the Ox's Chosen", classId = 10 },
    { id = 6377, name = "Raiment of Elune's Chosen", classId = 11 },
    { id = 6373, name = "Dance of the Shivarra", classId = 12 },
    { id = 6353, name = "Visage of the Dread Aspect", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 426,
  name = "Mantle Vault Armor",
  release = 12,
  sets = {
    { id = 6401, name = "Mantle Vault Armor", classId = 1 },
    { id = 6401, name = "Mantle Vault Armor", classId = 2 },
    { id = 6400, name = "Mantle Vault Chains", classId = 3 },
    { id = 6399, name = "Mantle Vault Garb", classId = 4 },
    { id = 6398, name = "Mantle Vault Vestments", classId = 5 },
    { id = 6401, name = "Mantle Vault Armor", classId = 6 },
    { id = 6400, name = "Mantle Vault Chains", classId = 7 },
    { id = 6398, name = "Mantle Vault Vestments", classId = 8 },
    { id = 6398, name = "Mantle Vault Vestments", classId = 9 },
    { id = 6399, name = "Mantle Vault Garb", classId = 10 },
    { id = 6399, name = "Mantle Vault Garb", classId = 11 },
    { id = 6399, name = "Mantle Vault Garb", classId = 12 },
    { id = 6400, name = "Mantle Vault Chains", classId = 13 },
  },
})

tinsert(ns.PtrSets, {
  id = 429,
  name = "Preystalker's Armor",
  release = 12,
  sets = {
    { id = 6410, name = "Preystalker's Polished Armor", classId = 1 },
    { id = 6410, name = "Preystalker's Polished Armor", classId = 2 },
    { id = 6409, name = "Preystalker's Rugged Armor", classId = 3 },
    { id = 6408, name = "Preystalker's Sleek Armor", classId = 4 },
    { id = 6407, name = "Preystalker's Refined Armor", classId = 5 },
    { id = 6410, name = "Preystalker's Polished Armor", classId = 6 },
    { id = 6409, name = "Preystalker's Rugged Armor", classId = 7 },
    { id = 6407, name = "Preystalker's Refined Armor", classId = 8 },
    { id = 6407, name = "Preystalker's Refined Armor", classId = 9 },
    { id = 6408, name = "Preystalker's Sleek Armor", classId = 10 },
    { id = 6408, name = "Preystalker's Sleek Armor", classId = 11 },
    { id = 6408, name = "Preystalker's Sleek Armor", classId = 12 },
    { id = 6409, name = "Preystalker's Rugged Armor", classId = 13 },
  },
})
