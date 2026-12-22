---@type Warbandeer_Bars
local ns = select(2, ...)

-- The one spellbook walk capture.lua (override map) and restore.lua (override + flyout maps,
-- by-index/by-name pickup) share. Calls fn(spellIndex, spellType, id, spellId) for every
-- player spellbook item; fn returning truthy stops the walk early. Returns true if it was
-- stopped, false otherwise (also false when the spellbook API is absent on this client).
function ns.WalkSpellbook(fn)
  if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines) then return false end
  for idx = 1, C_SpellBook.GetNumSpellBookSkillLines() do
    local info = C_SpellBook.GetSpellBookSkillLineInfo(idx)  -- MayReturnNothing
    if info then
      for i = 1, info.numSpellBookItems do
        local si = info.itemIndexOffset + i
        local spellType, id, spellId = C_SpellBook.GetSpellBookItemType(si, Enum.SpellBookSpellBank.Player)
        if fn(si, spellType, id, spellId) then return true end
      end
    end
  end
  return false
end
