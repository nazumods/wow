local wb = require("Warbandeer.spec.warbandeer")

-- A weekly-capped currency the character has spent down to 0 (e.g. Coffer Key Shards 0 held,
-- 600/600 earned this week) must render a red 0, not the muted "nothing here" em-dash: the red
-- is what tells the player the week is done. A genuine uncapped 0 keeps the em-dash.
describe("Summary currency columns at a held 0", function()
  local DASH, DASHC, RED
  local ns
  local FILES = { "views/SummaryColumns.lua", "views/summaryCol/cofferKey.lua",
                  "views/summaryCol/manacrystal.lua", "views/summaryCol/crests.lua" }

  after_each(function() wb.restoreGlobals() end)

  -- SummaryColumns.lua defines the real em-dash/red; read them back from the loaded ns
  local function column(key)
    ns = wb.loadFlavored("retail", FILES, { ns = { wow = { maxLevel = 90 } } })
    DASH, DASHC, RED = ns.ZeroDash, ns.ZeroDashC, ns.CappedColor
    for _, c in ipairs(ns.SummaryColumns) do
      if c.key == key then return c end
    end
    error("no column " .. key)
  end

  local function toon(currency, level)
    return { basic = { level = level or 90 }, currency = currency }
  end

  describe("cofferKey", function()
    local col
    before_each(function() col = column("cofferKey") end)

    it("capped at 0 shards renders a red 0 with the weekly progress tooltip", function()
      local cell = col.getData(toon({
        RestoredCofferKey = 0,
        CofferKeyShard = { quantity = 0, earned = 600, weeklyMax = 600, capped = true },
      }))
      assert.equals("0", cell.text)
      assert.same(RED, cell.color)
    end)

    it("uncapped 0 stays the muted em-dash", function()
      local cell = col.getData(toon({
        RestoredCofferKey = 0,
        CofferKeyShard = { quantity = 0, earned = 100, weeklyMax = 600, capped = false },
      }))
      assert.equals(DASH, cell)
    end)

    it("0 below max level stays empty", function()
      assert.equals("", col.getData(toon({ RestoredCofferKey = 0 }, 80)))
    end)

    it("held shards keep the fractional total", function()
      local cell = col.getData(toon({
        RestoredCofferKey = 5,
        CofferKeyShard = { quantity = 68, earned = 600, weeklyMax = 600, capped = true },
      }))
      assert.equals("5.68", cell.text)
      assert.same(RED, cell.color)
    end)
  end)

  describe("manaCrystal", function()
    local col
    before_each(function() col = column("manaCrystal") end)

    it("capped at 0 held renders a red 0", function()
      local cell = col.getData(toon({ UntaintedManaCrystal = { quantity = 0, earned = 250, max = 250, capped = true } }))
      assert.equals(0, cell.text)
      assert.same(RED, cell.color)
    end)

    it("uncapped 0 stays the em-dash", function()
      assert.equals(DASHC, col.getData(toon({ UntaintedManaCrystal = { quantity = 0, earned = 0, max = 250, capped = false } })))
    end)
  end)

  for _, key in ipairs({ "heroCrest", "mythCrest" }) do
    describe(key, function()
      local col
      before_each(function() col = column(key) end)
      local field = key == "heroCrest" and "HeroDawncrest" or "MythDawncrest"

      it("capped at 0 held renders a red 0", function()
        local cell = col.getData(toon({ [field] = { quantity = 0, earned = 100, max = 100, capped = true } }))
        assert.equals(0, cell.text)
        assert.same(RED, cell.color)
      end)

      it("uncapped 0 stays the em-dash", function()
        assert.equals(DASH, col.getData(toon({ [field] = { quantity = 0, earned = 0, max = 100, capped = false } })))
      end)
    end)
  end
end)

-- The crest columns track the CURRENT season's crests (Mistcrest, 12.1), not last season's Dawncrest.
describe("Summary crest columns season naming", function()
  after_each(function() wb.restoreGlobals() end)

  it("label and tooltip name the Mistcrest", function()
    local ns = wb.loadFlavored("retail", { "views/SummaryColumns.lua", "views/summaryCol/crests.lua" },
                               { ns = { wow = { maxLevel = 90 } } })
    local seen = {}
    for _, c in ipairs(ns.SummaryColumns) do
      if c.key == "heroCrest" or c.key == "mythCrest" then
        seen[c.key] = c
        assert.is_nil(c.label:find("Dawncrest"))
        assert.is_truthy(c.label:find("Mistcrest"))
        assert.is_truthy(c.tooltip[2]:find(c.label, 1, true))
      end
    end
    assert.equals("Hero Mistcrest", seen.heroCrest.label)
    assert.equals("Myth Mistcrest", seen.mythCrest.label)
  end)
end)
