-- luacheck: globals describe it before_each

-- #500: the pure Wowhead URL helper behind the share-link affordances.
describe("wowhead", function()
  local ns

  before_each(function()
    ns = { api = {}, flavor = { isForever = false } }
    assert(loadfile("Warbandeer_Characters/wowhead.lua"))("Warbandeer_Characters", ns)
    assert(loadfile("Warbandeer_Characters/api.lua"))("Warbandeer_Characters", ns)
  end)

  it("builds a canonical URL for each supported kind", function()
    assert.equal("https://www.wowhead.com/item=19019", ns.wowhead.URL("item", 19019))
    assert.equal("https://www.wowhead.com/spell=1", ns.wowhead.URL("spell", 1))
    assert.equal("https://www.wowhead.com/transmog-set=2177", ns.wowhead.URL("transmog-set", 2177))
  end)

  it("refuses an unknown kind or a bad id instead of building a link", function()
    assert.is_nil(ns.wowhead.URL("npc", 5))
    assert.is_nil(ns.wowhead.URL("item", 0))
    assert.is_nil(ns.wowhead.URL("item", -3))
    assert.is_nil(ns.wowhead.URL("item", 1.5))
    assert.is_nil(ns.wowhead.URL("item", "19019"))
  end)

  it("reads kind and id out of a full hyperlink", function()
    local link = "|cffff8000|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
    local kind, id = ns.wowhead.FromLink(link)
    assert.equal("item", kind)
    assert.equal(19019, id)
    local k2, i2 = ns.wowhead.FromLink("|cff71d5ff|Hspell:774|h[Rejuvenation]|h|r")
    assert.equal("spell", k2)
    assert.equal(774, i2)
  end)

  it("accepts a bare payload and rejects link types with no Wowhead page", function()
    local kind, id = ns.wowhead.FromLink("quest:12345")
    assert.equal("quest", kind)
    assert.equal(12345, id)
    assert.is_nil(ns.wowhead.FromLink("|Hplayer:Foo|h[Foo]|h"))
    assert.is_nil(ns.wowhead.FromLink("not a link"))
    assert.is_nil(ns.wowhead.FromLink(nil))
  end)

  it("is reachable through the API table", function()
    assert.equal("https://www.wowhead.com/item=1", ns.api:WowheadURL("item", 1))
    assert.equal("item", (ns.api:WowheadFromLink("|Hitem:1|h[x]|h")))
  end)

  it("uses the /forever branch on a Forever client, never on Retail", function()
    assert.equal("https://www.wowhead.com/forever/item=19019", ns.wowhead.URL("item", 19019, true))
    assert.equal("https://www.wowhead.com/forever/transmog-set=1800", ns.wowhead.URL("transmog-set", 1800, true))
    ns.flavor.isForever = true
    assert.equal("https://www.wowhead.com/forever/item=1", ns.api:WowheadURL("item", 1))
    ns.flavor.isForever = false
    assert.equal("https://www.wowhead.com/item=1", ns.api:WowheadURL("item", 1))
  end)

  it("carries an item link's bonus ids into the URL", function()
    local link = "|cnIQ4:|Hitem:212345::::::::80:577::3:5:10222:10256:1:10266:1520:::|h[Foo]|h|r"
    local kind, id, bonus = ns.wowhead.FromLink(link)
    assert.equal("item", kind)
    assert.equal(212345, id)
    assert.equal(5, #bonus)
    assert.equal("https://www.wowhead.com/item=212345?bonus=10222:10256:1:10266:1520", ns.wowhead.URL(kind, id, false, bonus))
    assert.is_nil(select(3, ns.wowhead.FromLink("|Hitem:19019::::::::60:::::|h[x]|h")))
    assert.is_nil(select(3, ns.wowhead.FromLink("|Hspell:774|h[x]|h")))
    assert.equal("https://www.wowhead.com/item=5", ns.wowhead.URL("item", 5, false, { 0 }))
  end)
end)
