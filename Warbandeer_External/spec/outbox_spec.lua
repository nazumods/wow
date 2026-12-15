-- luacheck: globals describe it before_each

-- #556: the outbox model (Warbandeer_External/outbox.lua) is pure Lua over a plain db table.
describe("Warbandeer_External outbox", function()
  local outbox, db

  before_each(function()
    local ns = {}
    assert(loadfile("Warbandeer_External/outbox.lua"))("Warbandeer_External", ns)
    outbox = ns.outbox
    db = { outbox = {}, nextId = 1, cursor = 0, dropped = 0, droppedThrough = 0, instance = "a-1" }
  end)

  describe("Push", function()
    it("assigns monotonic ids and stamps the time", function()
      assert.equal(1, outbox.Push(db, "share.link", { url = "x" }, 100))
      assert.equal(2, outbox.Push(db, "share.link", nil, 101))
      assert.equal(3, db.nextId)
      assert.same({ id = 1, at = 100, kind = "share.link", payload = { url = "x" } }, db.outbox[1])
    end)

    it("refuses an empty kind and a payload that is not plain data", function()
      local id, err = outbox.Push(db, "", {}, 1)
      assert.is_nil(id)
      assert.is_string(err)
      assert.is_nil((outbox.Push(db, "k", "text", 1)))
      assert.is_nil((outbox.Push(db, "k", { f = function() end }, 1)))
      assert.equal(1, db.nextId) -- nothing consumed an id
      assert.equal(0, #db.outbox)
    end)

    it("refuses a self-referencing payload", function()
      local t = {}
      t.me = t
      assert.is_nil((outbox.Push(db, "k", t, 1)))
    end)

    it("refuses NaN and infinite numbers", function()
      assert.is_nil((outbox.Push(db, "k", { n = 0 / 0 }, 1)))
      assert.is_nil((outbox.Push(db, "k", { n = math.huge }, 1)))
      assert.is_nil((outbox.Push(db, "k", { n = -math.huge }, 1)))
    end)

    it("stores a copy, so mutating the payload afterwards does not change the entry", function()
      local payload = { url = "x", nested = { a = 1 } }
      outbox.Push(db, "k", payload, 1)
      payload.url = "changed"
      payload.nested.a = 2
      assert.same({ url = "x", nested = { a = 1 } }, db.outbox[1].payload)
    end)

    it("caps the queue, dropping the oldest and recording it", function()
      for i = 1, outbox.MAX_ENTRIES + 3 do outbox.Push(db, "k", { n = i }, i) end
      assert.equal(outbox.MAX_ENTRIES, #db.outbox)
      assert.equal(4, db.outbox[1].id)
      assert.equal(3, db.dropped)
      assert.equal(3, db.droppedThrough)
    end)
  end)

  describe("Ack", function()
    before_each(function()
      for i = 1, 5 do outbox.Push(db, "k", nil, i) end
    end)

    it("prunes everything up to the cursor", function()
      assert.equal(3, outbox.Ack(db, 3, "a-1"))
      assert.equal(3, db.cursor)
      assert.equal(2, #db.outbox)
      assert.equal(4, db.outbox[1].id)
    end)

    it("ignores a cursor from another instance, a stale one, or a non-number", function()
      assert.equal(0, outbox.Ack(db, 3, "other"))
      assert.equal(0, outbox.Ack(db, 3, nil))
      assert.equal(0, outbox.Ack(db, "3", "a-1"))
      assert.equal(5, #db.outbox)
      outbox.Ack(db, 3, "a-1")
      assert.equal(0, outbox.Ack(db, 2, "a-1"))
      assert.equal(3, db.cursor)
    end)

    it("clamps to the ids actually issued", function()
      assert.equal(5, outbox.Ack(db, 999, "a-1"))
      assert.equal(5, db.cursor)
      assert.equal(0, #db.outbox)
      assert.equal(6, outbox.Push(db, "k", nil, 9)) -- ids keep counting
    end)
  end)

  describe("AckFromInbox", function()
    before_each(function()
      for i = 1, 5 do outbox.Push(db, "k", nil, i) end
    end)

    it("uses the single instance + cursor pair", function()
      assert.equal(2, outbox.AckFromInbox(db, { instance = "a-1", cursor = 2 }))
      assert.equal(3, #db.outbox)
    end)

    it("prefers this instance's entry in a cursors map and ignores the others", function()
      assert.equal(4, outbox.AckFromInbox(db, { cursors = { ["b-2"] = 5, ["a-1"] = 4 } }))
      assert.equal(4, db.cursor)
    end)

    it("falls back to the pair when the map has no entry for this instance", function()
      assert.equal(1, outbox.AckFromInbox(db, { cursors = { ["b-2"] = 5 }, instance = "a-1", cursor = 1 }))
    end)

    it("does nothing for a missing inbox, the stub, or a wiped-file cursor", function()
      assert.equal(0, outbox.AckFromInbox(db, nil))
      assert.equal(0, outbox.AckFromInbox(db, { writtenAt = 0, cursor = 0, data = {} }))
      assert.equal(0, outbox.AckFromInbox(db, { instance = "old", cursor = 5 }))
      assert.equal(5, #db.outbox)
    end)
  end)

  describe("IsStale", function()
    it("treats a never-written inbox as stale", function()
      assert.is_true(outbox.IsStale(nil, 60, 1000))
      assert.is_true(outbox.IsStale({ writtenAt = 0 }, 60, 1000))
    end)

    it("compares age against the tolerance", function()
      assert.is_false(outbox.IsStale({ writtenAt = 950 }, 60, 1000))
      assert.is_true(outbox.IsStale({ writtenAt = 900 }, 60, 1000))
    end)
  end)

  it("NewInstance is a stable readable id", function()
    assert.equal("3e8-00002a", outbox.NewInstance(1000, 42))
  end)
end)
