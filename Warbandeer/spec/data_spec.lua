-- ns.data pure helpers: crafter/prof-toon ordering tie-breaks and the DST-safe day keys
-- behind the Playtime view's Today / 7-day sums (#1060). data.lua only fills `ns.data`
-- at load, so it loads standalone into a bare ns.
-- WoW exposes date/time as globals; stand them in from the Lua stdlib.
_G.date, _G.time = os.date, os.time -- luacheck: globals os

local function load(intents)
  local ns = { db = { profIntent = intents or {} }, api = {} }
  -- ns.data.FindProf delegates to WarbandeerApi:FindProfession (Warbandeer_Characters)
  assert(loadfile("Warbandeer_Characters/profhelpers.lua"))("Warbandeer_Characters", ns)
  assert(loadfile("Warbandeer/data.lua"))("Warbandeer", ns)
  return ns
end

local function toon(name, skillID, skill)
  return { name = name, basic = { professions = { primary = { skillID = skillID, skillLevel = skill } } } }
end

describe("Warbandeer ns.data crafter ordering", function()
  it("GetMainCrafter breaks a skill tie on name, whatever the input order", function()
    local ns = load()
    local a, b = toon("Alpha", 1, 100), toon("Bravo", 1, 100)
    assert.equal(a, (ns.data.GetMainCrafter(1, { a, b })))
    assert.equal(a, (ns.data.GetMainCrafter(1, { b, a })))
  end)

  it("GetMainCrafter still prefers the higher skill, then the flagged main", function()
    local ns = load()
    local a, b = toon("Alpha", 1, 100), toon("Bravo", 1, 120)
    assert.equal(b, (ns.data.GetMainCrafter(1, { a, b })))
    ns = load({ Alpha = { [1] = "main" } })
    local t, flagged = ns.data.GetMainCrafter(1, { b, a })
    assert.equal(a, t)
    assert.is_true(flagged)
  end)

  it("GetProfToons orders intent, then skill, then name", function()
    local ns = load()
    local a, b, c = toon("Cara", 1, 100), toon("Abel", 1, 100), toon("Zed", 1, 150)
    local list = ns.data.GetProfToons(1, { a, b, c })
    assert.same({ "Zed", "Abel", "Cara" }, { list[1].toon.name, list[2].toon.name, list[3].toon.name })
    list = ns.data.GetProfToons(1, { c, b, a })
    assert.same({ "Zed", "Abel", "Cara" }, { list[1].toon.name, list[2].toon.name, list[3].toon.name })
  end)
end)

describe("Warbandeer ns.data.RecentDayKeys", function()
  it("starts at today's local key", function()
    local ns = load()
    local now = 1700000000
    assert.equal(date("%Y-%m-%d", now), ns.data.RecentDayKeys(now, 1)[1])
  end)

  -- A fixed `now - i*86400` walk skips or doubles a key across a DST change in a DST zone
  -- (run with TZ=America/New_York to exercise it); every stride must be 7 distinct days.
  it("returns distinct consecutive days across a whole year of start times", function()
    local ns = load()
    for now = 1700000000, 1700000000 + 366 * 86400, 3 * 3600 do
      local keys = ns.data.RecentDayKeys(now, 7)
      local seen = {}
      for _, k in ipairs(keys) do
        assert.is_nil(seen[k], "duplicate " .. k .. " from " .. now)
        seen[k] = true
      end
      for i = 1, 6 do
        local y, m, d = keys[i]:match("(%d+)-(%d+)-(%d+)")
        local prev = time({ year = y, month = m, day = d - 1, hour = 12 })
        assert.equal(date("%Y-%m-%d", prev), keys[i + 1])
      end
    end
  end)
end)
