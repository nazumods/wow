-- Unit tests for the Auction House row glow in ShadowsOfUI-Collectibles/surfaces.lua: the tint must
-- live on our own overlay texture and never touch Blizzard's `SelectedHighlight` (#1067). Path is
-- relative to the AddOns root, where busted runs.

local function fakeTexture(log)
  local t = { shown = false }
  for _, m in ipairs({ "SetAllPoints", "SetTexture", "SetBlendMode", "SetVertexColor", "SetAlpha" }) do
    t[m] = function(_, ...) log[#log + 1] = { m, ... } end
  end
  t.Show = function(self) self.shown = true end
  t.Hide = function(self) self.shown = false end
  return t
end

-- A row whose Blizzard SelectedHighlight records every call made to it.
local function fakeRow(itemID)
  local calls, created = {}, {}
  local row = {
    rowData = { itemKey = { itemID = itemID } },
    cells = { {}, { Icon = fakeTexture({}) } },
    SelectedHighlight = {},
    created = created,
    highlightCalls = calls,
  }
  for _, m in ipairs({ "Show", "Hide", "SetVertexColor", "SetAlpha", "SetShown" }) do
    row.SelectedHighlight[m] = function() calls[#calls + 1] = m end
  end
  row.cells[2].Icon.SetDesaturated = function() end
  row.CreateTexture = function()
    local t = fakeTexture({})
    created[#created + 1] = t
    return t
  end
  return row
end

local function load()
  local rows, onLoad, updateHook = {}, nil, nil
  _G.EventUtil = { ContinueOnAddOnLoaded = function(_, fn) onLoad = fn end }
  _G.hooksecurefunc = function(target, name, fn)
    if type(target) == "table" and name == "Update" then updateHook = fn end
  end
  _G.AuctionHouseFrame = {
    IsShown = function() return true end,
    BrowseResultsFrame = { ItemList = { ScrollBox = {
      ScrollTarget = { GetChildren = function() return unpack(rows) end },
    } } },
  }
  local ns = {
    db = { auctionHouse = true },
    AddRefresher = function() end,
    IsKnown = function(link) return link == "item:100" end,
    IsCollectible = function() return false end,
    KnownColor = function() return 0.25, 0.45, 1 end,
    UncollectedColor = { 0, 1, 0 },
  }
  assert(loadfile("ShadowsOfUI-Collectibles/surfaces.lua"))("ShadowsOfUI-Collectibles", ns)
  onLoad()
  return ns, rows, function() updateHook() end
end

describe("ShadowsOfUI-Collectibles surfaces — Auction House row glow", function()
  it("tints a known row on our own overlay and leaves SelectedHighlight alone", function()
    local _, rows, update = load()
    rows[1] = fakeRow(100)
    update()
    assert.equals(1, #rows[1].created)
    assert.is_true(rows[1].created[1].shown)
    assert.same({}, rows[1].highlightCalls)
  end)

  it("never touches SelectedHighlight or creates an overlay for an untinted row", function()
    local _, rows, update = load()
    rows[1] = fakeRow(200)
    update()
    assert.equals(0, #rows[1].created)
    assert.same({}, rows[1].highlightCalls)
  end)

  it("reuses the overlay on repaint and hides it when the row is no longer tinted", function()
    local ns, rows, update = load()
    rows[1] = fakeRow(100)
    update()
    update()
    assert.equals(1, #rows[1].created)
    ns.db.auctionHouse = false
    update()
    assert.is_false(rows[1].created[1].shown)
    assert.same({}, rows[1].highlightCalls)
  end)

  it("hides the overlay when a recycled row now shows an untinted item", function()
    local _, rows, update = load()
    rows[1] = fakeRow(100)
    update()
    rows[1].rowData.itemKey.itemID = 200
    update()
    assert.is_false(rows[1].created[1].shown)
  end)
end)
