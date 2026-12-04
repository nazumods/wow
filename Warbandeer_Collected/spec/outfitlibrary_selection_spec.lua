-- #1101: the library window's filter must not leave a hidden look selected, or Delete/Push/Rename
-- would act on a look the user can't see. OutfitLibraryList.lua is widget code, so it is loaded
-- against a stub ns whose window object records what `_apply` does; the filter rule itself is the
-- real one (outfitfilter_spec.lua).
describe("OutfitLibraryWindow:_apply selection", function()
  local function load(all, shown)
    local Window = { _k = { LEFTW = 1, ROW_H = 1, ANY = "any", EMPTY_LIBRARY = "e1", EMPTY_MATCH = "e2" } }
    local ns = {
      ui = { Frame = {}, Label = {} },
      OutfitLibraryWindow = Window,
      LibraryOutfits = function() return all end,
      FilterOutfits = function() return shown end,
    }
    assert(loadfile("Warbandeer_Collected/controls/OutfitLibraryList.lua"))("Warbandeer_Collected", ns)
    local win = setmetatable({
      _filter = {},
      _list = { EmptyText = function() end, SetItems = function() end },
      Title = function() end,
      _showPreview = function(self, name) self.previewed = { name } end,
    }, { __index = Window })
    return win
  end

  it("clears the selection and preview when the filter hides it", function()
    local a, b = { name = "A" }, { name = "B" }
    local win = load({ a, b }, { b })
    win._selected = "A"
    win:_apply()
    assert.is_nil(win._selected)
    assert.is_table(win.previewed)   -- _showPreview(nil) was called
  end)

  it("keeps a selection that is still shown", function()
    local a, b = { name = "A" }, { name = "B" }
    local win = load({ a, b }, { a, b })
    win._selected = "A"
    win:_apply()
    assert.equal("A", win._selected)
    assert.is_nil(win.previewed)
  end)
end)
