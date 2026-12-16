local wb = require("Warbandeer.spec.warbandeer")

-- `/wb next` engine: bucketing, ordering and the pin/mute rules. Pure Lua.
describe("NextEngine", function()
  local Engine, Collections

  before_each(function()
    local ns = wb.load()
    Engine, Collections = ns.NextEngine, ns.NextCollections
  end)

  local function goal(id, extra)
    local g = { id = id, category = "test", title = id }
    for k, v in pairs(extra or {}) do g[k] = v end
    return g
  end
  local function ids(rows)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r.goal.id end
    return out
  end

  describe("Bucket", function()
    it("splits at one and two hours", function()
      assert.equal("short", Engine.Bucket(goal("a", { minutes = 59 })))
      assert.equal("medium", Engine.Bucket(goal("a", { minutes = 60 })))
      assert.equal("medium", Engine.Bucket(goal("a", { minutes = 120 })))
      assert.equal("long", Engine.Bucket(goal("a", { minutes = 121 })))
    end)

    it("puts an unsized goal in open", function()
      assert.equal("open", Engine.Bucket(goal("a")))
    end)

    it("caps a luck-driven goal's effort", function()
      local g = goal("a", { minutes = 5000, rng = true })
      assert.equal(Engine.RNG_EFFORT_CAP_MINUTES, Engine.Effort(g))
      assert.equal(5000, Engine.Effort(goal("b", { minutes = 5000 })))
      assert.equal(30, Engine.Effort(goal("c", { minutes = 30, rng = true })))
    end)
  end)

  describe("config", function()
    it("creates an empty config on first use and keeps it", function()
      local db = {}
      local cfg = Engine.Config(db)
      assert.same({ pins = {}, mutes = {} }, cfg)
      assert.equal(cfg, Engine.Config(db))
    end)

    it("repairs a config missing a table", function()
      local cfg = Engine.Config({ nextGoals = { pins = { a = true } } })
      assert.same({}, cfg.mutes)
      assert.is_true(cfg.pins.a)
    end)

    it("pinning clears a mute and muting clears a pin", function()
      local cfg = Engine.Config({})
      Engine.Mute(cfg, "a")
      Engine.Pin(cfg, "a")
      assert.is_true(cfg.pins.a)
      assert.is_nil(cfg.mutes.a)
      Engine.Mute(cfg, "a")
      assert.is_true(cfg.mutes.a)
      assert.is_nil(cfg.pins.a)
    end)

    it("toggles leave no false values behind", function()
      local cfg = Engine.Config({})
      Engine.TogglePin(cfg, "a")
      Engine.TogglePin(cfg, "a")
      Engine.ToggleMute(cfg, "a")
      Engine.ToggleMute(cfg, "a")
      assert.is_nil(next(cfg.pins))
      assert.is_nil(next(cfg.mutes))
    end)
  end)

  describe("Build", function()
    it("starts empty: nothing visible, everything offered in the picker", function()
      local built = Engine.Build({ goal("b"), goal("a") }, Engine.Config({}))
      assert.is_true(built.empty)
      assert.same({}, built.sections)
      assert.same({ "a", "b" }, { built.picker[1].id, built.picker[2].id })
    end)

    it("shows a pinned goal in its bucket", function()
      local cfg = Engine.Config({})
      Engine.Pin(cfg, "a")
      local built = Engine.Build({ goal("a", { minutes = 30 }), goal("b") }, cfg)
      assert.is_false(built.empty)
      assert.equal(1, #built.sections)
      assert.equal("short", built.sections[1].key)
      assert.equal("pinned", built.sections[1].rows[1].state)
      assert.equal(1, #built.picker)
    end)

    it("shows a suggested goal, and a mute hides it", function()
      local goals = { goal("a", { suggested = true }) }
      local cfg = Engine.Config({})
      local built = Engine.Build(goals, cfg)
      assert.equal("suggested", built.sections[1].rows[1].state)
      Engine.Mute(cfg, "a")
      built = Engine.Build(goals, cfg)
      assert.is_true(built.empty)
      assert.equal("a", built.muted[1].id)
      assert.same({}, built.picker)
    end)

    it("emits only non-empty buckets, in display order", function()
      local cfg = Engine.Config({})
      local goals = {
        goal("l", { minutes = 300, suggested = true }),
        goal("o", { suggested = true }),
        goal("s", { minutes = 10, suggested = true }),
      }
      local keys = {}
      for i, s in ipairs(Engine.Build(goals, cfg).sections) do keys[i] = s.key end
      assert.same({ "short", "long", "open" }, keys)
    end)

    it("orders a bucket: pinned, then strength, then effort, then title", function()
      local cfg = Engine.Config({})
      Engine.Pin(cfg, "weak")
      local goals = {
        goal("z", { suggested = true, strength = 1 }),
        goal("strong", { suggested = true, strength = 9 }),
        goal("weak"),
        goal("a", { suggested = true, strength = 1 }),
      }
      local rows = Engine.Build(goals, cfg).sections[1].rows
      assert.same({ "weak", "strong", "a", "z" }, ids(rows))
    end)
  end)

  describe("Collections.Goals", function()
    local function interest(over)
      local i = {
        sets = { S = 0, A = 0, B = 0 },
        weapons = { S = 0, A = 0, B = 0 },
        wanted = { sets = 0, weapons = 0, cosmetics = 0, illusions = 0 },
      }
      for k, v in pairs(over or {}) do i[k] = v end
      return i
    end
    local function find(goals, id)
      for _, g in ipairs(goals) do if g.id == id then return g end end
    end

    it("offers every domain unsuggested when Collected is absent", function()
      local goals = Collections.Goals(nil)
      assert.equal(4, #goals)
      for _, g in ipairs(goals) do assert.is_falsy(g.suggested) end
    end)

    it("suggests from S and A ratings but not B", function()
      local goals = Collections.Goals(interest({
        sets = { S = 1, A = 2, B = 0 }, weapons = { S = 0, A = 0, B = 7 },
      }))
      local sets = find(goals, "collect:sets")
      assert.is_true(sets.suggested)
      assert.equal("1 S, 2 A", sets.detail)
      assert.equal(4, sets.strength)
      assert.is_falsy(find(goals, "collect:weapons").suggested)
    end)

    it("counts wishlists for weapons, cosmetics and illusions", function()
      local goals = Collections.Goals(interest({
        wanted = { sets = 0, weapons = 3, cosmetics = 1, illusions = 2 },
      }))
      assert.is_true(find(goals, "collect:weapons").suggested)
      assert.equal("3 wishlisted", find(goals, "collect:weapons").detail)
      assert.is_true(find(goals, "collect:cosmetics").suggested)
      assert.is_true(find(goals, "collect:illusions").suggested)
      assert.is_falsy(find(goals, "collect:sets").suggested)
    end)
  end)
end)
