---@type Warbandeer_Characters
local ns = select(2, ...)
local GetCurrencyInfo = C_CurrencyInfo.GetCurrencyInfo
local GetMoney = GetMoney

---@class CurrencyBroker: Broker
local Currency = ns:RegisterBroker("currency")

Currency.fields = {
  RestoredCofferKey = {
    missing = false,
    id = 3028,
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    -- GetCurrencyInfo returns nil for a currency the character hasn't discovered yet,
    -- so guard the index (consumers coalesce nil → 0).
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      return info and info.quantity
    end,
  },
  gold = {
    -- 0 is valid data (a broke / freshly-tracked character); the default nil-check
    -- flags only a never-captured value.
    missing = { label = "gold", order = 10 },
    get = function() return GetMoney() end,
    event = "PLAYER_MONEY",
  },
  CofferKeyShard = {
    missing = false,
    id = 3310, -- Coffer Key Shard
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      if not info then return nil end
      local cap = info.maxWeeklyQuantity or 0
      local earned = info.quantityEarnedThisWeek or 0
      return {
        quantity  = info.quantity,
        earned    = earned,
        weeklyMax = cap,
        capped    = cap > 0 and earned >= cap,
      }
    end,
    resetOn = ns.RESET_WEEKLY,
    reset = function(_, toon)
      local c = toon.currency and toon.currency.CofferKeyShard
      if not c then return nil end
      return {
        quantity  = c.quantity,
        earned    = 0,
        weeklyMax = c.weeklyMax,
        capped    = false,
      }
    end,
  },
  Catalyst = {
    missing = { label = "catalyst charges", maxLevel = true, order = 200 },
    id = 3378, -- Dawnlight Manaflux (Catalyst charges): banks 1 per two weeks, no weekly-earn caps
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      if not info then return nil end
      local max = info.maxQuantity or 0
      return {
        quantity = info.quantity or 0,
        max      = max,
        capped   = max > 0 and (info.quantity or 0) >= max,
      }
    end,
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
  },
  -- The crest fields keep their legacy "...Dawncrest" save keys across seasons: renaming one would orphan
  -- saved data and the desktop app's field->id map. Only the currency id changes per season.
  -- SEASON UPDATE: set `id` on HeroDawncrest + MythDawncrest to the new season's Hero/Myth crest
  -- (Mistcrest 3445/3446, 12.1) and update CREST_SEASON in Warbandeer/views/summaryCol/crests.lua.
  -- Use the maxQty-100 variant of each pair in the CurrencyTypes bundle, not the maxQty-0 one.
  -- Each saved entry carries the `id` it was read from; Broker:DropStale discards entries whose id no
  -- longer matches (a character not seen since the previous season), so changing `id` here is the
  -- whole reset -- no extra per-season step. `legacy` is a one-off for saves made before entries were
  -- tagged: the addon first read the Mistcrest ids on 2026-11-29 (#1166), so an untagged entry from a
  -- character last logged in on/after that day is a Mistcrest count (tagged in place, not dropped); an
  -- older one is a Dawncrest count (dropped). It is never edited for a later season: the tagged entry
  -- then no longer matches `id` and is dropped like any other.
  HeroDawncrest = {
    missing = { label = "hero crest", maxLevel = true, order = 180 },
    id = 3445, -- Hero Mistcrest (season 2; Dawncrest was 3345)
    seasonal = true, -- saved entry is tagged with `id`; a different id (new season) is dropped, see Broker:DropStale
    legacy = { id = 3445, since = "2026-11-29" },
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      if not info then return {id = self.id, quantity = 0, earned = 0, max = 0, capped = false} end
      local earned = info.quantityEarnedThisWeek or 0
      local max    = info.maxWeeklyQuantity or 0
      return {
        id       = self.id,
        quantity = info.quantity or 0,
        earned   = earned,
        max      = max,
        capped   = max > 0 and earned >= max,
      }
    end,
    resetOn = ns.RESET_WEEKLY,
    reset = function(_, toon)
      local c = toon.currency and toon.currency.HeroDawncrest
      if not c then return nil end
      return {id = c.id, quantity = c.quantity, earned = 0, max = c.max, capped = false}
    end,
  },
  NebulousVoidcore = {
    missing = { label = "nebulous voidcores", maxLevel = true, order = 210 },
    id = 3418, -- season-total cap (totalEarned vs maxQuantity) grows by 2 each weekly reset
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      if not info then return {quantity = 0, earned = 0, max = 0, capped = false} end
      local earned = info.totalEarned or 0
      local max    = info.maxQuantity or 0
      return {
        quantity = info.quantity or 0,
        earned   = earned,
        max      = max,
        capped   = max > 0 and earned >= max,
      }
    end,
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    resetOn = ns.RESET_WEEKLY,
    reset = function(_, toon)
      local c = toon.currency and toon.currency.NebulousVoidcore
      if not c then return nil end
      -- a stale pre-table-shape entry is a bare number holding just the count
      if type(c) == "number" then
        return {quantity = c, earned = 0, max = 0, capped = false}
      end
      -- the cap grows at reset, so a previously capped character can earn again
      return {quantity = c.quantity, earned = c.earned, max = c.max, capped = false}
    end,
  },
  FieldAccolade = {
    missing = { label = "field accolade", maxLevel = true, order = 240 },
    id = 3405,
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      return info and info.quantity
    end,
  },
  UnalloyedAbundance = {
    missing = { label = "unalloyed abundance", maxLevel = true, order = 250 },
    id = 3377,
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      return info and info.quantity
    end,
  },
  MythDawncrest = {
    missing = { label = "myth crest", maxLevel = true, order = 190 },
    id = 3446, -- Myth Mistcrest (season 2; Dawncrest was 3347)
    seasonal = true, -- saved entry is tagged with `id`; a different id (new season) is dropped, see Broker:DropStale
    legacy = { id = 3446, since = "2026-11-29" },
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      if not info then return {id = self.id, quantity = 0, earned = 0, max = 0, capped = false} end
      local earned = info.quantityEarnedThisWeek or 0
      local max    = info.maxWeeklyQuantity or 0
      return {
        id       = self.id,
        quantity = info.quantity or 0,
        earned   = earned,
        max      = max,
        capped   = max > 0 and earned >= max,
      }
    end,
    resetOn = ns.RESET_WEEKLY,
    reset = function(_, toon)
      local c = toon.currency and toon.currency.MythDawncrest
      if not c then return nil end
      return {id = c.id, quantity = c.quantity, earned = 0, max = c.max, capped = false}
    end,
  },
  UntaintedManaCrystal = {
    missing = { label = "untainted mana-crystals", maxLevel = true, order = 220 },
    id = 3356, -- weekly earn cap (maxWeeklyQuantity 250); hard cap 1000
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      if not info then return {quantity = 0, earned = 0, max = 0, capped = false} end
      local earned = info.quantityEarnedThisWeek or 0
      local max    = info.maxWeeklyQuantity or 0
      return {
        quantity = info.quantity or 0,
        earned   = earned,
        max      = max,
        capped   = max > 0 and earned >= max,
      }
    end,
    resetOn = ns.RESET_WEEKLY,
    reset = function(_, toon)
      local c = toon.currency and toon.currency.UntaintedManaCrystal
      if not c then return nil end
      return {quantity = c.quantity, earned = 0, max = c.max, capped = false}
    end,
  },
  ShardOfDundun = {
    missing = { label = "shard of dundun", maxLevel = true, order = 230 },
    -- (3376) Empowers the Abundance world event. Earn up to 8 per week
    -- (maxWeeklyQuantity) and hold at most 8 (maxQuantity) — you can't earn while
    -- full. "Done this week" is therefore EITHER constraint hit: holding the cap, OR
    -- having earned the week's 8 (held < 8 after spending). Both caps are 8.
    id = 3376,
    get = function(self)
      local info = GetCurrencyInfo(self.id)
      if not info then return {quantity = 0, earned = 0, max = 0, weeklyMax = 0, capped = false} end
      local q      = info.quantity or 0
      local earned = info.quantityEarnedThisWeek or 0
      local max    = info.maxQuantity or 0
      local weekly = info.maxWeeklyQuantity or 0
      return {
        quantity  = q,
        earned    = earned,
        max       = max,
        weeklyMax = weekly,
        capped    = (max > 0 and q >= max) or (weekly > 0 and earned >= weekly),
      }
    end,
    event = "CURRENCY_DISPLAY_UPDATE",
    eventFilter = function(self, _, currencyID) return currencyID == self.id end,
    resetOn = ns.RESET_WEEKLY,
    reset = function(_, toon)
      local c = toon.currency and toon.currency.ShardOfDundun
      if not c then return nil end
      -- the week's earn allowance refreshes; held shards carry over, so re-derive
      -- capped from the hold cap alone (earned is 0 for the new week).
      return {
        quantity  = c.quantity,
        earned    = 0,
        max       = c.max,
        weeklyMax = c.weeklyMax,
        capped    = c.max > 0 and c.quantity >= c.max,
      }
    end,
  },
}

-- Midnight-only currencies (nazumods/wow#987): Forever has no Midnight content, so these fields are dropped there -- never
-- scanned, never reset, never listed by /wbc missing. Their Warbandeer summary columns are gated by the same feature.
if not ns:Supports("midnight") then
  local fields = Currency.fields
  fields.Catalyst, fields.HeroDawncrest, fields.MythDawncrest, fields.NebulousVoidcore = nil, nil, nil, nil
  fields.FieldAccolade, fields.UnalloyedAbundance, fields.UntaintedManaCrystal, fields.ShardOfDundun = nil, nil, nil, nil
end
-- RestoredCofferKey and CofferKeyShard are Delve keys (#957): dropped where Delves are unsupported, like their
-- `cofferKey` summary column. The feature table decides, not whether GetCurrencyInfo happens to return nil there.
if not ns:Supports("delves") then
  Currency.fields.RestoredCofferKey, Currency.fields.CofferKeyShard = nil, nil
end
