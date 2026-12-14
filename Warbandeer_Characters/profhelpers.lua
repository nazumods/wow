---@type Warbandeer_Characters
local ns = select(2, ...)

-- Profession helpers shared across the suite through WarbandeerApi (nazumods/wow#1085): ShadowsOfUI-Known,
-- ShadowsOfUI-Artisan and Warbandeer each carried their own copy of the slot list, the profession lookup
-- and the intent rank. Pure data/functions, so nothing here is client-gated (Forever just never asks for
-- the Midnight artisan currencies).

local PROF_SLOTS = { "primary", "secondary", "fishing", "cooking" }

-- The current-expansion artisan crafting currency, keyed by PARENT skill line ID. In Midnight this is the
-- per-profession "Artisan's ... Moxie" family, and unlike the older Mettle/Acuity model EVERY profession
-- has one, including the gathering professions (Herbalism/Mining/Skinning). Update this whole table each
-- expansion (data/artisancurrency.lua captures it, ShadowsOfUI-Artisan reads it).
ns.ARTISAN_CURRENCIES = {
  [171] = 3256, -- Alchemy        — Artisan Alchemist's Moxie
  [164] = 3257, -- Blacksmithing  — Artisan Blacksmith's Moxie
  [333] = 3258, -- Enchanting     — Artisan Enchanter's Moxie
  [202] = 3259, -- Engineering    — Artisan Engineer's Moxie
  [182] = 3260, -- Herbalism      — Artisan Herbalist's Moxie
  [773] = 3261, -- Inscription    — Artisan Scribe's Moxie
  [755] = 3262, -- Jewelcrafting  — Artisan Jewelcrafter's Moxie
  [165] = 3263, -- Leatherworking — Artisan Leatherworker's Moxie
  [186] = 3264, -- Mining         — Artisan Miner's Moxie
  [393] = 3265, -- Skinning       — Artisan Skinner's Moxie
  [197] = 3266, -- Tailoring      — Artisan Tailor's Moxie
}

---@class WarbandeerAPI
local API = ns.api

---A character's profession object (carries skillID / skillLevel) for a PARENT skill line ID, or nil.
---@param toon Character
---@param skillLineID integer
---@return table?
function API:FindProfession(toon, skillLineID)
  local profs = toon.basic and toon.basic.professions
  if not profs then return nil end
  for _, slot in ipairs(PROF_SLOTS) do
    local p = profs[slot]
    if p and p.skillID == skillLineID then return p end
  end
  return nil
end

local INTENT_RANK = { main = 1, secondary = 2 }

---Ordering rank of a character's profession intent (set in Warbandeer's profession view, stored in
---WarbandeerDB.profIntent): main = 1, secondary = 2, everything else (gatherer / unset / Warbandeer not
---installed, so no WarbandeerDB) = 3.
---@param charName string
---@param skillLineID integer
---@return integer
function API:GetProfIntentRank(charName, skillLineID)
  local forChar = WarbandeerDB and WarbandeerDB.profIntent and WarbandeerDB.profIntent[charName]
  return INTENT_RANK[forChar and forChar[skillLineID]] or 3
end

---The Midnight artisan currency ID for a PARENT skill line ID, or nil when the profession has none.
---@param skillLineID integer
---@return integer?
function API:GetArtisanCurrencyID(skillLineID) return ns.ARTISAN_CURRENCIES[skillLineID] end

---The whole skill line ID -> artisan currency ID table (do not mutate).
---@return table<integer, integer>
function API:GetArtisanCurrencies() return ns.ARTISAN_CURRENCIES end

---The names of the specialization tabs a character has unlocked in a profession (e.g. { "Transmutation",
---"Potion Mastery" } for Alchemy), from the last trade-skill scan; nil until that profession was scanned
---with a client that has C_ProfSpecs (so never on Forever), an empty list when none is unlocked.
---@param toon Character
---@param skillLineID integer  PARENT skill line ID
---@return string[]?
function API:GetProfSpecs(toon, skillLineID)
  local details = toon.professions and toon.professions.details
  local detail = details and details[skillLineID]
  return detail and detail.specs
end
