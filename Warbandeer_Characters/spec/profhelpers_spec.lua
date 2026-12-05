-- WarbandeerApi profession helpers shared by Known, Artisan and Warbandeer (#1085): FindProfession,
-- GetProfIntentRank and the artisan currency table. profhelpers.lua only reads ns.api at load and
-- WarbandeerDB at call time, so it loads standalone into a bare ns.

local function load()
  local ns = { api = {} }
  assert(loadfile("Warbandeer_Characters/profhelpers.lua"))("Warbandeer_Characters", ns)
  return ns
end

describe("WarbandeerApi profession helpers", function()
  local saved
  before_each(function() saved = _G.WarbandeerDB end)
  after_each(function() _G.WarbandeerDB = saved end)

  describe("FindProfession", function()
    local function toon(slots)
      local profs = {}
      for slot, skillID in pairs(slots) do profs[slot] = { skillID = skillID, skillLevel = 77 } end
      return { basic = { professions = profs } }
    end

    it("finds the profession in each of the four slots", function()
      local ns = load()
      for _, slot in ipairs({ "primary", "secondary", "fishing", "cooking" }) do
        local p = ns.api:FindProfession(toon({ [slot] = 197 }), 197)
        assert.is_table(p, slot)
        assert.equal(77, p.skillLevel)
      end
    end)

    it("returns nil for a profession the character lacks", function()
      local ns = load()
      assert.is_nil(ns.api:FindProfession(toon({ primary = 197 }), 186))
    end)

    it("returns nil without error when the character has no basic/professions data", function()
      local ns = load()
      assert.is_nil(ns.api:FindProfession({}, 197))
      assert.is_nil(ns.api:FindProfession({ basic = {} }, 197))
    end)
  end)

  describe("GetProfIntentRank", function()
    it("ranks main 1, secondary 2, anything else 3", function()
      _G.WarbandeerDB = { profIntent = { Alt = { [197] = "main", [186] = "secondary", [165] = "gatherer" } } }
      local ns = load()
      assert.equal(1, ns.api:GetProfIntentRank("Alt", 197))
      assert.equal(2, ns.api:GetProfIntentRank("Alt", 186))
      assert.equal(3, ns.api:GetProfIntentRank("Alt", 165))
      assert.equal(3, ns.api:GetProfIntentRank("Alt", 171))      -- unset skill line
      assert.equal(3, ns.api:GetProfIntentRank("Stranger", 197)) -- unknown character
    end)

    it("is 3 for everyone when Warbandeer (WarbandeerDB) is not installed", function()
      _G.WarbandeerDB = nil
      local ns = load()
      assert.equal(3, ns.api:GetProfIntentRank("Alt", 197))
    end)

    it("is 3 when WarbandeerDB has no profIntent yet", function()
      _G.WarbandeerDB = {}
      local ns = load()
      assert.equal(3, ns.api:GetProfIntentRank("Alt", 197))
    end)
  end)

  describe("artisan currencies", function()
    it("maps every Midnight profession skill line to its own Moxie currency", function()
      local ns = load()
      local seen, n = {}, 0
      for skillLineID, currencyId in pairs(ns.api:GetArtisanCurrencies()) do
        n = n + 1
        assert.is_nil(seen[currencyId], "duplicate currency " .. currencyId)
        seen[currencyId] = true
        assert.equal(currencyId, ns.api:GetArtisanCurrencyID(skillLineID))
      end
      assert.equal(11, n)
    end)

    it("answers nil for a skill line with no artisan currency (Cooking)", function()
      local ns = load()
      assert.is_nil(ns.api:GetArtisanCurrencyID(185))
    end)
  end)
end)
