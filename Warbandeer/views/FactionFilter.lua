---@type Warbandeer
local ns = select(2, ...)
local ui = ns.ui
local theme = ns.theme
local Texture, Button, Label = ui.Texture, ui.Button, ui.Label

-- The Alliance / Horde / Both titlebar control and cold-session font heal shared by the Summary
-- and Vault views (#1060). A host view supplies `_faction` (the active mode), `_healed` (a table
-- of factions already healed), `_segments` (filled here), `setFaction(mode)` and one table per
-- faction keyed by mode; its BuildFilter / updateFilter / _healFaction delegate here.

-- Faction accent colours (Alliance blue / Horde red / Both gold), matching the ns.factionIcon
-- tints; the neutral "both" state borrows the theme gold.
local FACTION_COLOR = {
  alliance = { 0.40, 0.733, 1.0, 1 },
  horde    = { 1.0,  0.125, 0.125, 1 },
  both     = theme.colors.gold,
}

-- Segment order, left to right, for both build + update.
local FACTION_SEGS = {
  { mode = "alliance", label = "ALLIANCE", icons = { true },        w = 82 },
  { mode = "horde",    label = "HORDE",    icons = { false },       w = 62 },
  { mode = "both",     label = "BOTH",     icons = { true, false }, w = 74 },
}

---@class FactionFilterHost
---@field _faction "alliance"|"horde"|"both"
---@field _healed table<string, boolean>
---@field _segments table<string, Frame>?
---@field _filter Frame?
---@field setFaction fun(self: FactionFilterHost, mode: string)
---@field updateFilter fun(self: FactionFilterHost)

---@class FactionFilter
local FactionFilter = { COLOR = FACTION_COLOR, SEGMENTS = FACTION_SEGS }

---@class Warbandeer
---@field FactionFilter FactionFilter
ns.FactionFilter = FactionFilter

-- A joined 3-segment control, one active at a time. Each segment is a bordered box (butted
-- together so the borders read as dividers) carrying its faction crest(s) + a mono-caps label;
-- the "both" segment shows both crests. The active segment is tinted its faction accent on border
-- + label, inactive ones muted + dimmed. Clicking a segment calls host:setFaction.
---@param host FactionFilterHost
---@param parent Frame
---@return Frame
function FactionFilter.Build(host, parent)
  local BH, PAD, ICON, GAP, IGAP = 20, 6, 13, 4, 2
  local totalW = 0
  for _, s in ipairs(FACTION_SEGS) do totalW = totalW + s.w end
  local box = ui.Frame:new{
    parent = parent,
    position = { Width = totalW, Height = BH },
  }

  host._segments = {}
  local x = 0
  for _, seg in ipairs(FACTION_SEGS) do
    local b = ui.Frame:new{
      parent = box,
      position = { Left = { box, ui.edge.Left, x, 0 }, Width = seg.w, Height = BH },
    }
    -- faction-accent 1px border with a dark interior
    b.border = Texture:new{
      parent = b, layer = ui.layer.Background,
      position = { All = true },
    }
    Texture:new{
      parent = b, layer = ui.layer.Border, color = { 0.05, 0.05, 0.06, 0.92 },
      position = { TopLeft = { 1, -1 }, BottomRight = { -1, 1 } },
    }
    b.button = Button:new{
      parent = b,
      position = { All = true },
      glow = false,
      OnClick = function() host:setFaction(seg.mode) end,
    }
    -- faction crest(s), laid out left→right so they never collide; the "both"
    -- segment shows two slightly-smaller crests side by side.
    local isz = #seg.icons > 1 and 11 or ICON
    local ix = PAD
    for _, isAlliance in ipairs(seg.icons) do
      local ico = ns.factionIcon[isAlliance]
      local t = Texture:new{
        parent = b.button, layer = ui.layer.Artwork,
        position = { Left = { ix, 0 }, Size = { isz, isz } },
      }
      t:Texture(ico.path)
      t:Coords(unpack(ico.coords))
      t:SetVertexColor(unpack(ico.vertexColor))
      ix = ix + isz + IGAP
    end
    local iconRight = ix - IGAP
    b.label = Label:new{
      parent = b.button,
      -- mono caps (like the column headers) — crisper than the soft Hanken display
      -- font at this size, and consistent with the rest of the chrome
      fontInfo = { theme.fonts.caps[1], 10 },
      position = { Left = { iconRight + GAP, 0 } },
      text = seg.label,
    }
    host._segments[seg.mode] = b
    x = x + seg.w
  end

  host._filter = box
  host:updateFilter()
  return box
end

-- Tint each segment to reflect the active faction (accent border + label + full opacity vs.
-- muted + dimmed).
---@param host FactionFilterHost
function FactionFilter.Update(host)
  if not host._segments then return end
  for _, seg in ipairs(FACTION_SEGS) do
    local b = host._segments[seg.mode]
    if b then
      local active = host._faction == seg.mode
      local col = active and FACTION_COLOR[seg.mode] or theme.colors.muted
      b.label:Color(col)
      local bc = active and FACTION_COLOR[seg.mode] or theme.colors.border
      b.border:Color(bc[1], bc[2], bc[3], active and 0.9 or 0.4)
      b.button:Alpha(active and 1 or 0.7)
    end
  end
end

-- Apply the cold-session cell-font heal to a faction's table one tick after it first becomes
-- visible, once per faction. The rasterization glitch (ns.HealCellFonts) only re-rasterizes a
-- string that is actually being drawn, so a table healed while hidden keeps its blank cells; the
-- login character's side is healed at build, the other two the first time they're switched to.
-- Marked healed only once the heal actually runs on the still-visible table — so switching away
-- inside the 50ms window before it fires re-heals on the next switch-to instead of being lost.
-- No-op after the first successful heal (the glitch never recurs within a session).
---@param host FactionFilterHost
---@param faction "alliance"|"horde"|"both"
function FactionFilter.Heal(host, faction)
  if host._healed[faction] then return end
  ns:after(50, function()
    if host._faction ~= faction then return end  -- switched away before firing; retry next time
    host._healed[faction] = true
    ns.HealCellFonts(host[faction])
  end)
end
