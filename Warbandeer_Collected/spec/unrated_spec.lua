local collected = require("Warbandeer_Collected.spec.collected")

-- unrated.lua: which new (current-release) sets and weapon looks nobody has rated yet, and the
-- one-shot rating of a listed row. Plain tables throughout, so it runs without the client.

describe("unrated", function()
  local ns
  local REL2 = { release = 2 }   -- the fallback scope: the whole current release

  before_each(function()
    ns = collected.loadRatings(collected.load())
    ns.db.rank, ns.db.raceRank, ns.db.weaponRank = {}, {}, {}
    ns.Releases = { "Old", "Current" }
    assert(loadfile("Warbandeer_Collected/unrated.lua"))("Warbandeer_Collected", ns)
  end)

  local function groups()
    return {
      { id = 1, name = "Old raid", release = 1, category = "Raid", sets = { { id = 10 } } },
      { id = 2, name = "New raid", release = 2, category = "Raid", sets = { { id = 20 }, { id = 21 }, { id = 22 } } },
      { id = 3, name = "New dungeon", release = 2, category = "Dungeon", sets = { { id = 30 } } },
    }
  end

  it("reads the current release from the release list", function()
    assert.equal(2, ns.CurrentRelease())
    ns.Releases[3] = "Next"
    assert.equal(3, ns.CurrentRelease())
  end)

  describe("UnratedSets", function()
    it("lists only current-release groups with unrated sets", function()
      ns:SetBaselineRank(30, "B")
      local rows = ns.UnratedSets(groups(), REL2, ns.db)
      assert.equal(1, #rows)
      assert.equal(2, rows[1].id)
      assert.same({ 20, 21, 22 }, rows[1].ids)
      assert.equal(3, rows[1].total)
      assert.equal("set", rows[1].kind)
    end)

    it("counts a per-race override as rated", function()
      ns:SetRaceRank(21, 1, "A")
      assert.same({ 20, 22 }, ns.UnratedSets(groups(), REL2, ns.db)[1].ids)
    end)

    it("drops a group once all its sets are rated", function()
      for _, id in ipairs({ 20, 21, 22, 30 }) do ns:SetBaselineRank(id, "C") end
      assert.same({}, ns.UnratedSets(groups(), REL2, ns.db))
    end)

    it("reports a set shared with an earlier list once, and tags upcoming", function()
      local seen = {}
      local live = ns.UnratedSets(groups(), REL2, ns.db, seen, false)
      local ptr = ns.UnratedSets({ { id = 2, name = "New raid", release = 2, sets = { { id = 21 }, { id = 23 } } } },
        REL2, ns.db, seen, true)
      assert.equal(2, #live)
      assert.same({ 23 }, ptr[1].ids)
      assert.is_true(ptr[1].upcoming)
      assert.is_false(live[1].upcoming)
    end)

    it("skips set entries without an id", function()
      local rows = ns.UnratedSets({ { id = 5, name = "x", release = 2, sets = { {}, { id = 50 } } } }, REL2, ns.db)
      assert.same({ 50 }, rows[1].ids)
    end)
  end)

  describe("UnratedWeapons", function()
    local function sources()
      return {
        { id = 900, name = "Old", release = 1, types = { [13] = { 1, 2 } } },
        { id = 901, name = "New", release = 2, types = { [14] = { 7, 8 }, [13] = { 5, 7 } } },
      }
    end

    it("lists current-release looks once each, in stable type order", function()
      local rows = ns.UnratedWeapons(sources(), REL2, ns.db)
      assert.equal(1, #rows)
      assert.same({ 5, 7, 8 }, rows[1].ids)
      assert.equal(3, rows[1].total)
    end)

    it("excludes looks that already have a tier", function()
      ns:SetWeaponRank(7, "S")
      local row = ns.UnratedWeapons(sources(), REL2, ns.db)[1]
      assert.same({ 5, 8 }, row.ids)
      assert.equal(3, row.total)
    end)

    it("is empty when every look is rated", function()
      for _, v in ipairs({ 5, 7, 8 }) do ns:SetWeaponRank(v, "A") end
      assert.same({}, ns.UnratedWeapons(sources(), REL2, ns.db))
    end)
  end)

  describe("filter predicates", function()
    it("SetRated is true for a baseline tier or a race override only", function()
      assert.is_false(ns.SetRated(ns.db, 20))
      ns:SetBaselineRank(20, "C")
      ns:SetRaceRank(21, 4, "B")
      assert.is_true(ns.SetRated(ns.db, 20))
      assert.is_true(ns.SetRated(ns.db, 21))
    end)

    it("GroupHasUnratedSet flips once every set has a tier, ignoring blank slots", function()
      local grp = { release = 0, sets = { {}, { id = 20 }, { id = 21 } } }
      assert.is_true(ns.GroupHasUnratedSet(ns.db, grp, { release = 0 }))
      ns:SetBaselineRank(20, "A")
      assert.is_true(ns.GroupHasUnratedSet(ns.db, grp, { release = 0 }))
      ns:SetBaselineRank(21, "A")
      assert.is_false(ns.GroupHasUnratedSet(ns.db, grp, { release = 0 }))
    end)

    it("WeaponCellUnrated is true while any look in the bucket lacks a tier", function()
      ns:SetWeaponRank(5, "S")
      assert.is_true(ns.WeaponCellUnrated(ns.db, { 5, 6 }, { release = 0 }, 0))
      ns:SetWeaponRank(6, "F")
      assert.is_false(ns.WeaponCellUnrated(ns.db, { 5, 6 }, { release = 0 }, 0))
    end)

    it("GroupHasUnratedWeapon looks across every type of the source", function()
      local grp = { release = 0, types = { [13] = { 5 }, [14] = { 6 } } }
      ns:SetWeaponRank(5, "S")
      assert.is_true(ns.GroupHasUnratedWeapon(ns.db, grp, { release = 0 }))
      ns:SetWeaponRank(6, "S")
      assert.is_false(ns.GroupHasUnratedWeapon(ns.db, grp, { release = 0 }))
    end)
  end)

  describe("scope", function()
    after_each(function() ns.NewSetIds, ns.NewLookIds = nil, nil end)

    it("falls back to the whole current release when there is no new-id data", function()
      ns.NewSetIds = { patch = nil, ids = {} }
      local scope = ns.UnratedScope("set")
      assert.is_nil(scope.ids)
      assert.is_nil(scope.patch)
      assert.equal(2, scope.release)
    end)

    it("falls back when the data table is missing entirely", function()
      assert.is_nil(ns.UnratedScope("weapon").ids)
    end)

    it("uses the new ids, and their patch, when present", function()
      ns.NewSetIds = { patch = "12.2.0", ids = { [20] = true } }
      local scope = ns.UnratedScope("set")
      assert.same({ [20] = true }, scope.ids)
      assert.equal("12.2.0", scope.patch)
      assert.is_nil(ns.UnratedScope("weapon").ids)   -- the two kinds are independent
    end)

    it("selects only new ids, from ANY release, once data exists", function()
      local scope = { release = 2, ids = { [10] = true, [21] = true } }
      local rows = ns.UnratedSets(groups(), scope, ns.db)
      assert.equal(2, #rows)
      assert.equal(1, rows[1].id)         -- an old-release group still qualifies by id
      assert.same({ 21 }, rows[2].ids)
      assert.equal(1, rows[2].total)      -- total counts new sets only
    end)

    it("does not fall back to release once ids exist", function()
      local scope = { release = 2, ids = { [999] = true } }
      assert.same({}, ns.UnratedSets(groups(), scope, ns.db))
    end)

    it("selects new weapon looks by id regardless of the source's release", function()
      local srcs = { { id = 1, name = "Vendor", release = 0, types = { [13] = { 5, 6 } } } }
      local rows = ns.UnratedWeapons(srcs, { release = 2, ids = { [6] = true } }, ns.db)
      assert.same({ 6 }, rows[1].ids)
      assert.equal(1, rows[1].total)
    end)

    it("drives the filter predicates the same way", function()
      local scope = { release = 2, ids = { [21] = true } }
      assert.is_true(ns.SetNeedsRating(ns.db, 21, scope, 0))
      assert.is_false(ns.SetNeedsRating(ns.db, 20, scope, 2))   -- not new, even in the current release
      ns:SetBaselineRank(21, "S")
      assert.is_false(ns.SetNeedsRating(ns.db, 21, scope, 0))
      assert.is_true(ns.GroupHasUnratedSet(ns.db, { release = 2, sets = { { id = 20 }, { id = 22 } } }, { release = 2 }))
      assert.is_false(ns.GroupHasUnratedSet(ns.db, { release = 2, sets = { { id = 20 }, { id = 22 } } }, scope))
      assert.is_true(ns.WeaponCellUnrated(ns.db, { 5, 6 }, { release = 2, ids = { [6] = true } }, 0))
      assert.is_false(ns.WeaponCellUnrated(ns.db, { 5, 6 }, { release = 2, ids = { [7] = true } }, 2))
    end)
  end)

  describe("RateUnrated", function()
    it("ranks every unrated set and reports the count", function()
      local row = ns.UnratedSets(groups(), REL2, ns.db)[1]
      assert.equal(3, ns:RateUnrated(row, "S"))
      assert.equal("S", ns:BaselineRank(21))
      local left = ns.UnratedSets(groups(), REL2, ns.db)
      assert.equal(1, #left)
      assert.equal(3, left[1].id)   -- the other group is untouched
    end)

    it("never overwrites a rating made after the list was built", function()
      local row = ns.UnratedSets(groups(), REL2, ns.db)[1]
      ns:SetBaselineRank(20, "F")
      assert.equal(2, ns:RateUnrated(row, "A"))
      assert.equal("F", ns:BaselineRank(20))
    end)

    it("ranks weapon looks into weaponRank", function()
      local row = ns.UnratedWeapons({ { id = 1, name = "w", release = 2, types = { [13] = { 5, 6 } } } }, REL2, ns.db)[1]
      assert.equal(2, ns:RateUnrated(row, "B"))
      assert.equal("B", ns:WeaponRank(6))
    end)
  end)

  describe("ParseUnratedArgs", function()
    local parse
    before_each(function() parse = ns.ParseUnratedArgs end)

    it("lists with no arguments, and lifts the cap on `all`", function()
      assert.same({ action = "list" }, parse(nil))
      assert.same({ action = "list" }, parse("   "))
      assert.same({ action = "list", all = true }, parse("ALL"))
    end)

    it("parses a rate command, case-insensitively", function()
      assert.same({ action = "rate", kind = "set", id = 2, rank = "S" }, parse("rate set 2 s"))
      assert.same({ action = "rate", kind = "weapon", id = 9300040, rank = "F" }, parse("  Rate  WEAPON 9300040 f "))
    end)

    it("parses undo", function()
      assert.same({ action = "undo" }, parse("undo"))
    end)

    it("shows usage for any rate that does not parse, never the list", function()
      for _, bad in ipairs({ "rate", "rate set", "rate set 2", "rate set 2 Z", "rate gizmo 2 S", "rate set x S",
                             "rate set 2 S extra", "rate set -2 S", "rate set 2 SS" }) do
        assert.same({ action = "usage" }, parse(bad), bad)
      end
    end)

    it("shows usage for unknown words and for verbs with stray arguments", function()
      assert.same({ action = "usage" }, parse("ratee set 2 S"))
      assert.same({ action = "usage" }, parse("undo now"))
      assert.same({ action = "usage" }, parse("all set"))
    end)
  end)

  describe("ClearRated", function()
    it("clears set tiers that still match and leaves re-rated ones", function()
      ns:SetBaselineRank(20, "S"); ns:SetBaselineRank(21, "A")
      assert.equal(1, ns:ClearRated("set", { 20, 21 }, "S"))
      assert.is_nil(ns:BaselineRank(20))
      assert.equal("A", ns:BaselineRank(21))
    end)

    it("clears weapon tiers the same way", function()
      ns:SetWeaponRank(5, "B"); ns:SetWeaponRank(6, "C")
      assert.equal(1, ns:ClearRated("weapon", { 5, 6 }, "B"))
      assert.is_nil(ns:WeaponRank(5))
      assert.equal("C", ns:WeaponRank(6))
    end)

    it("round-trips with RateUnrated", function()
      local row = ns.UnratedSets(groups(), REL2, ns.db)[1]
      local n, ids = ns:RateUnrated(row, "A")
      assert.equal(n, ns:ClearRated("set", ids, "A"))
      assert.equal(3, #ns.UnratedSets(groups(), REL2, ns.db)[1].ids)
    end)
  end)
end)
