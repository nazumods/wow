-- Season-change reset for the Hero/Myth crest fields: a saved count is tagged with the currency id it
-- was read under, and Broker:DropStale discards counts from another season so a character not seen
-- since then doesn't show the old season's crests under the new crest's column.

-- luacheck: globals GetServerTime C_DateAndTime C_CurrencyInfo GetMoney

local libn = require("LibNAddOn.spec.libn")

local STUBBED = { "GetServerTime", "C_DateAndTime", "C_CurrencyInfo", "GetMoney" }
local saved
local function saveGlobals()
  saved = {}
  for _, k in ipairs(STUBBED) do saved[k] = { _G[k] } end
end
local function restoreGlobals()
  for _, k in ipairs(STUBBED) do _G[k] = saved[k][1] end
end

describe("crest season change", function()
  local ns, currency, info

  before_each(function()
    saveGlobals()
    _G.GetServerTime = function() return 1700000000 end
    _G.C_DateAndTime = {
      GetSecondsUntilDailyReset = function() return 3600 end,
      GetSecondsUntilWeeklyReset = function() return 86400 end,
    }
    info = {}
    _G.C_CurrencyInfo = { GetCurrencyInfo = function(id) return info[id] end }
    _G.GetMoney = function() return 0 end
    ns = { lua = { Class = libn.load().lua.Class }, Supports = function() return true end,
           registerEvent = function() end }
    assert(loadfile("Warbandeer_Characters/broker.lua"))("Warbandeer_Characters", ns)
    assert(loadfile("Warbandeer_Characters/data/currency.lua"))("Warbandeer_Characters", ns)
    currency = ns.brokers.currency
  end)

  after_each(restoreGlobals)

  local function toon(c)
    local t = { currency = c }
    currency:Init(t)
    return t
  end

  it("get() tags the saved entry with the field's current currency id", function()
    local f = currency.fields.HeroDawncrest
    info[f.id] = { quantity = 12, quantityEarnedThisWeek = 12, maxWeeklyQuantity = 100 }
    assert.equal(f.id, f:get().id)
    local m = currency.fields.MythDawncrest
    assert.equal(m.id, m:get().id) -- also on the no-info fallback
  end)

  it("keeps an entry saved under the current id", function()
    local f = currency.fields.HeroDawncrest
    local t = toon({ HeroDawncrest = { id = f.id, quantity = 50 } })
    currency:DropStale(t)
    assert.equal(50, t.currency.HeroDawncrest.quantity)
  end)

  it("drops an entry from another season's id", function()
    local t = toon({ HeroDawncrest = { id = 3345, quantity = 50 }, MythDawncrest = { id = 3347, quantity = 9 } })
    currency:DropStale(t)
    assert.is_nil(t.currency.HeroDawncrest)
    assert.is_nil(t.currency.MythDawncrest)
  end)

  it("drops untagged legacy entries, table or bare number, with no played-time record", function()
    local t = toon({ HeroDawncrest = { quantity = 50 }, MythDawncrest = 7 })
    currency:DropStale(t)
    assert.is_nil(t.currency.HeroDawncrest)
    assert.is_nil(t.currency.MythDawncrest)
  end)

  describe("untagged saves from before tagging (legacy)", function()
    local function played(day) return { playtime = { byDay = { ["2026-11-01"] = 60, [day] = 60 } } } end
    local function legacyToon(day)
      local t = played(day)
      t.currency = { HeroDawncrest = { quantity = 50 }, MythDawncrest = { quantity = 9 } }
      currency:Init(t)
      return t
    end

    it("keeps and tags an entry from a character last played on/after the Mistcrest switch", function()
      local t = legacyToon("2026-11-29")
      currency:DropStale(t)
      assert.equal(50, t.currency.HeroDawncrest.quantity)
      assert.equal(currency.fields.HeroDawncrest.id, t.currency.HeroDawncrest.id)
      assert.equal(currency.fields.MythDawncrest.id, t.currency.MythDawncrest.id)
    end)

    it("takes the most recent played day, not the first key it meets", function()
      local t = legacyToon("2026-12-02")
      t.playtime.byDay["2026-08-19"] = 60
      currency:DropStale(t)
      assert.equal(50, t.currency.HeroDawncrest.quantity)
    end)

    it("drops an entry from a character last played before the switch (Dawncrest counts)", function()
      local t = legacyToon("2026-11-28")
      currency:DropStale(t)
      assert.is_nil(t.currency.HeroDawncrest)
      assert.is_nil(t.currency.MythDawncrest)
    end)

    it("drops an untagged entry when the character has no played-time record", function()
      for _, p in ipairs({ {}, { playtime = {} }, { playtime = { byDay = {} } } }) do
        p.currency = { HeroDawncrest = { quantity = 50 } }
        currency:Init(p)
        currency:DropStale(p)
        assert.is_nil(p.currency.HeroDawncrest)
      end
    end)

    it("still drops a bare number, whenever the character was played", function()
      local t = played("2026-11-29")
      t.currency = { HeroDawncrest = 7 }
      currency:Init(t)
      currency:DropStale(t)
      assert.is_nil(t.currency.HeroDawncrest)
    end)

    it("still drops a tagged entry from another season, however recently played", function()
      local t = played("2026-11-29")
      t.currency = { HeroDawncrest = { id = 3345, quantity = 50 } }
      currency:Init(t)
      currency:DropStale(t)
      assert.is_nil(t.currency.HeroDawncrest)
    end)

    it("a later season drops the tagged legacy entry with no edit to `legacy`", function()
      local t = legacyToon("2026-11-29")
      currency:DropStale(t) -- tagged with the Mistcrest id
      currency.fields.HeroDawncrest.id = 9001 -- 12.2
      currency:DropStale(t)
      assert.is_nil(t.currency.HeroDawncrest)
    end)

    it("an untagged entry is not carried into a later season either", function()
      local t = legacyToon("2026-11-29")
      currency.fields.HeroDawncrest.id = 9001 -- 12.2 ships before this character is ever scanned
      currency:DropStale(t)
      assert.is_nil(t.currency.HeroDawncrest)
    end)

    it("InitBrokers keeps the current-season entries of a character played since, drops older ones", function()
      ns.ApplyResets = function() end
      ns.ScheduleResets = function() end
      ns.brokerOrder = { "currency" }
      local me = { currency = {}, playtime = { byDay = { ["2026-11-29"] = 1 } } }
      local recent = legacyToon("2026-11-29")
      local old = legacyToon("2026-11-20")
      ns.currentData, ns.db = me, { characters = { me = me, recent = recent, old = old } }
      ns:InitBrokers()
      assert.equal(50, recent.currency.HeroDawncrest.quantity)
      assert.is_nil(old.currency.HeroDawncrest)
    end)
  end)

  it("leaves non-seasonal currencies and a toon with no currency table alone", function()
    local t = toon({ UntaintedManaCrystal = { quantity = 5 }, gold = 100 })
    currency:DropStale(t)
    assert.equal(5, t.currency.UntaintedManaCrystal.quantity)
    assert.equal(100, t.currency.gold)
    assert.has_no.errors(function() currency:DropStale({ name = "never-logged-in" }) end)
  end)

  it("a future season change (new field id) invalidates counts with no other edit", function()
    local f = currency.fields.HeroDawncrest
    local t = toon({ HeroDawncrest = { id = f.id, quantity = 50 } })
    f.id = f.id + 100 -- what a season update does
    currency:DropStale(t)
    assert.is_nil(t.currency.HeroDawncrest)
  end)

  it("weekly reset keeps the id and the capped state resets", function()
    local f = currency.fields.HeroDawncrest
    local t = { currency = { HeroDawncrest = { id = f.id, quantity = 0, earned = 100, max = 100, capped = true } } }
    local r = f:reset(t)
    assert.equal(f.id, r.id)
    assert.is_false(r.capped)
  end)

  it("InitBrokers drops stale entries on every saved character, current one included, and a scan restores it", function()
    ns.ApplyResets = function() end
    ns.ScheduleResets = function() end
    ns.brokerOrder = { "currency" }
    local f = currency.fields.HeroDawncrest
    local me = { currency = { HeroDawncrest = { quantity = 40 } } }
    local alt = { currency = { HeroDawncrest = { id = 3345, quantity = 50 }, MythDawncrest = { id = 3446, quantity = 7 } } }
    ns.currentData, ns.db = me, { characters = { me = me, alt = alt } }
    ns:InitBrokers()
    assert.is_nil(me.currency.HeroDawncrest)
    assert.is_nil(alt.currency.HeroDawncrest)
    assert.equal(7, alt.currency.MythDawncrest.quantity) -- current-season entry survives
    info[f.id] = { quantity = 12, quantityEarnedThisWeek = 0, maxWeeklyQuantity = 100 }
    me.currency.HeroDawncrest = f:get() -- the login refresh
    assert.equal(12, me.currency.HeroDawncrest.quantity)
    assert.equal(f.id, me.currency.HeroDawncrest.id)
  end)
end)
