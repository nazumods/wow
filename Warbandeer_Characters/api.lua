---@type Warbandeer_Characters
local ns = select(2, ...)
local insert = table.insert
local sort = table.sort
local floor = math.floor
local next = next
local GetServerTime = GetServerTime
local HUNTER = 3 -- classId; only Hunters have a stable / challenge tames

---@class WarbandeerAPI
local API = ns.api

---Wowhead URL for an entity (see wowhead.lua); nil for an unknown kind or bad id. Used by the
---share-link affordances in Warbandeer and Warbandeer_Collected (#500).
---Picks the Forever branch on a Forever client; `bonus` is the item bonus-id list from `WowheadFromLink`.
---@param kind WowheadKind
---@param id number
---@param bonus number[]?
---@return string?
function API:WowheadURL(kind, id, bonus) return ns.wowhead.URL(kind, id, ns.flavor.isForever, bonus) end

---Wowhead kind and id for a WoW hyperlink; nil when the link type has no Wowhead page.
---@param link string
---@return WowheadKind? kind, number? id, number[]? bonus
function API:WowheadFromLink(link) return ns.wowhead.FromLink(link) end

---Name of the currently logged-in character.
---@return string
function API:GetCurrentCharacter() return ns.currentPlayer end

---@param char? string
---@return Character
function API:GetCharacterData(char)
  -- todo: return a copy so it is immutable
  return ns.db.characters[char or ns.currentPlayer]
end

---This week's raid lockouts for `char` (default: current), sorted most-prestigious then
---most-progressed (see ns.RaidLocks). The Great Vault view shows [1] as the primary raid and lists
---the rest in its tooltip; empty when nothing is locked.
---@param char? string
---@return RaidLock[]
function API:GetRaidLocks(char)
  local data = self:GetCharacterData(char)
  return ns.RaidLocks(data and data.instances and data.instances.locks)
end

---Whether per-expansion profession detail has been recorded for `char` (default: current) on the
---given trade-skill line. That detail is captured only when the profession's crafting window is
---opened (TRADE_SKILL_SHOW), so a false result means the profession has never been scanned — the
---condition behind ProfsView's "Profession detail not captured" ⚠. Keyed by the parent skill line
---id (the value stamped as `frame.skillLine` on ProfessionsBook frames, and `skillID` from
---Player:GetProfessions). Note: secondary professions (Cooking/Fishing/Archaeology) never record
---expansion detail, so this is always false for them — gate callers to primary professions.
---@param char? string
---@param skillLineID integer
---@return boolean
function API:HasProfessionDetail(char, skillLineID)
  local data = self:GetCharacterData(char)
  local details = data and data.professions and data.professions.details
  local detail = details and details[skillLineID]
  return not not (detail and detail.expansions and #detail.expansions > 0)
end

---Total number of tracked characters.
---@return integer
function API:GetNumCharacters() return ns.db.numCharacters end
---Number of tracked characters at the level cap.
---@return integer
function API:GetNumMaxLevel()
  local n = 0
  for _,c in pairs(ns.db.characters) do
    if c.basic.level == ns.wow.maxLevel then n = n + 1 end
  end
  return n
end

---@class WarbandeerAPI
---@field GetAllCharacters fun(): Character[]
function API:GetAllCharacters()
  local list = {}
  for _,c in pairs(ns.db.characters) do insert(list, c) end
  return list
end

---All tracked Alliance characters (unordered).
---@return Character[]
function API:GetAllianceCharacters()
  local c = {}
  for _,t in pairs(ns.db.characters) do
    if t.isAlliance then table.insert(c, t) end
  end
  return c
end

---All tracked Horde characters (unordered).
---@return Character[]
function API:GetHordeCharacters()
  local c = {}
  for _,t in pairs(ns.db.characters) do
    if not t.isAlliance then table.insert(c, t) end
  end
  return c
end

---Warband (account) bank gold, in copper.
---@return integer
function API:GetWarbandBankGold() return (ns.db.warband and ns.db.warband.bankGold) or 0 end

---Total warband wealth (copper): warband bank + last-known gold of every character.
---@return integer
function API:GetWarbandWealth() return ns:GetWarbandWealth() end

---Gold made for the warband so far this week (copper): current wealth minus the
---week's baseline. May be negative if net wealth has dropped.
---@return integer
function API:GetWeeklyGoldMade()
  local w = ns.db.warband
  if not w or not w.week then return 0 end
  return ns:GetWarbandWealth() - w.week.baseline
end

---Closed-week wealth history (oldest first).
---@return WarbandWeekRecord[]
function API:GetWealthHistory() return (ns.db.warband and ns.db.warband.history) or {} end

---Account-wide monthly Traveler's Log snapshot: Trading Post activity-bar progress
---(`pct`, `earned`/`max`), rewards waiting to collect, current Trader's Tender, and the
---monthly reset time.  nil until the store is seeded at first login on DB v38.
---@return TravelersLogData?
function API:GetTravelersLog() return ns.db.travelersLog end

---Equippable gear a character has loose in its own bags + personal bank.  Bags
---come from the per-character `gearbag` broker; the bank list is the last scan of
---that character's personal bank (empty until they've opened it).  Both lists are
---last-seen caches and may be empty.
---@param charName string?
---@return { bags: GearCandidate[], bank: GearCandidate[] }
function API:GetCharacterGearCandidates(charName)
  local name = charName or ns.currentPlayer
  local c = ns.db.characters[name]
  local bank = ns.db.bank and ns.db.bank.characters and ns.db.bank.characters[name]
  return {
    bags = (c and c.gearbag and c.gearbag.items) or {},
    bank = (bank and bank.equip) or {},
  }
end

---Equippable gear sitting in the warband (account) bank.  Last-seen; empty until
---the warband bank has been opened.
---@return GearCandidate[]
function API:GetWarbandBankGear()
  return (ns.db.bank and ns.db.bank.warband and ns.db.bank.warband.equip) or {}
end

---Active world-quest gear rewards cached for a character that could upgrade an
---equipped slot.  Captured while that character was logged in (world-quest reward
---data isn't readable for alts), last-seen.  Expired quests are dropped here on
---read, since an alt's cache can't be refreshed live.  Each entry is a
---GearCandidate plus `questID`, `title`, `zone`, `endTime`.
---@param charName string?
---@return WorldQuestReward[]
function API:GetWorldQuestRewards(charName)
  local c = ns.db.characters[charName or ns.currentPlayer]
  local list = c and c.worldquests and c.worldquests.rewards
  if not list then return {} end
  local now = GetServerTime()
  local out = {}
  for _, r in ipairs(list) do
    if not r.endTime or r.endTime > now then insert(out, r) end
  end
  return out
end

---@class ItemCountEntry
---@field name string character name
---@field classKey string PascalCase class key (for class colouring)
---@field realm string? the character's realm, set only when it differs from the current character's realm
---@field bags integer copies in the character's bags + reagent bag
---@field bank integer copies in the character's personal bank
---@field mail integer copies attached to the character's mail
---@field total integer bags + bank + mail

---@class GuildItemCount
---@field name string guild key (name, -realm if cross-realm)
---@field count integer copies in that guild bank

---@class ItemCountReport
---@field total integer grand total across every source
---@field warband integer copies in the shared warband (account) bank, counted once
---@field characters ItemCountEntry[] per-character (bags + personal bank), sorted by total desc
---@field guilds GuildItemCount[] per-guild bank, sorted by count desc

---Account-wide counts of an item across every tracked character's bags + personal
---bank, the shared warband bank, and each known guild bank.  Bag counts are live for
---the logged-in character and last-seen for alts (a character's bag map only updates
---while it's logged in); bank/guild counts are last-seen, captured when that bank was
---last opened.  Returns nil when no copies are tracked anywhere.
---@param itemID integer
---@return ItemCountReport?
function API:GetItemCounts(itemID)
  if not itemID then return nil end
  local bankStore = ns.db.bank
  local charBanks = (bankStore and bankStore.characters) or {}
  local myRealm = ns.currentData and ns.currentData.realm
  local chars, total = {}, 0
  for name, c in pairs(ns.db.characters) do
    local bags = (c.inventory and c.inventory.counts and c.inventory.counts[itemID]) or 0
    local bankData = charBanks[name]
    local bank = (bankData and bankData.items and bankData.items[itemID]) or 0
    local mail = (c.mail and c.mail.items and c.mail.items[itemID]) or 0
    local sum = bags + bank + mail
    if sum > 0 then
      insert(chars, {
        name = c.displayName or name, -- plain name for labels; the db key can be "Name-Realm" (#1013)
        classKey = c.classKey,
        realm = (c.realm and c.realm ~= myRealm) and c.realm or nil,
        bags = bags, bank = bank, mail = mail, total = sum,
      })
      total = total + sum
    end
  end
  local warband = (bankStore and bankStore.warband and bankStore.warband.items and bankStore.warband.items[itemID]) or 0
  total = total + warband
  local guilds = {}
  for gname, g in pairs((bankStore and bankStore.guilds) or {}) do
    local n = g.items and g.items[itemID]
    if n and n > 0 then
      insert(guilds, { name = gname, count = n })
      total = total + n
    end
  end
  if total == 0 then return nil end
  sort(chars, function(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return a.name < b.name
  end)
  sort(guilds, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.name < b.name
  end)
  return { total = total, warband = warband, characters = chars, guilds = guilds }
end

---A character's last-seen mail cache (inbox count, attachment item counts, attached
---gold, and ascending absolute expiry timestamps).  Captured while that character was
---at a mailbox; nil until it has visited one.  See `MailData`.
---@param charName string?
---@return MailData?
function API:GetMail(charName)
  local c = ns.db.characters[charName or ns.currentPlayer]
  return c and c.mail or nil
end

---A character's cached faction standings, keyed by factionID (last-seen; captured each
---login + on reputation change).  nil until the character has been seen since v21.
---@param charName string?
---@return table<integer, FactionStanding>?
function API:GetReputations(charName)
  local c = ns.db.characters[charName or ns.currentPlayer]
  return c and c.reputations and c.reputations.factions or nil
end

---A character's weekly profession knowledge, keyed by parent skillLineID (each a per-source
---`{done,total}` plus an aggregate `done`/`total`).  Captured each login + on QUEST_TURNED_IN and
---cleared at the weekly reset.  nil until the character has been seen since v39, or empty when it
---has no knowledge-tracked professions.  See `ProfessionKnowledgeEntry`.
---@param charName string?
---@return table<integer, ProfessionKnowledgeEntry>?
function API:GetProfessionKnowledge(charName)
  local c = ns.db.characters[charName or ns.currentPlayer]
  return c and c.professionKnowledge and c.professionKnowledge.data or nil
end

---Every tracked character's standing with one faction, highest first.  Each entry is the
---character's `FactionStanding` plus `name`/`classKey` (for class colouring).  nil when no
---character has any standing with that faction.
---@param factionID integer
---@return { name: string, classKey: string, label: string, rank: integer, done: boolean, paragon: boolean?, accountWide: boolean? }[]?
function API:GetFactionStandings(factionID)
  if not factionID then return nil end
  local out = {}
  for name, c in pairs(ns.db.characters) do
    local f = c.reputations and c.reputations.factions and c.reputations.factions[factionID]
    if f then
      insert(out, { name = name, classKey = c.classKey, label = f.label, rank = f.rank, done = f.done, paragon = f.paragon, accountWide = f.accountWide })
    end
  end
  if #out == 0 then return nil end
  sort(out, function(a, b)
    if (a.rank or 0) ~= (b.rank or 0) then return (a.rank or 0) > (b.rank or 0) end
    return a.name < b.name
  end)
  return out
end

---A character's last-seen owned-auction cache (active auction count, absolute expiry
---stamps, gold tied up, bid count).  Captured while that character was at the auction
---house; nil until it has visited one.  See `AuctionData`.
---@param charName string?
---@return AuctionData?
function API:GetAuctions(charName)
  local c = ns.db.characters[charName or ns.currentPlayer]
  return c and c.auctions or nil
end

---Which tracked characters are on / have completed a quest.  Each list holds
---`{ name, classKey }` (sorted by name); nil when no character is on or has completed it.
---@param questID integer
---@return { active: { name: string, classKey: string }[], completed: { name: string, classKey: string }[] }?
function API:GetQuestStatus(questID)
  if not questID then return nil end
  local active, completed = {}, {}
  for name, c in pairs(ns.db.characters) do
    local q = c.questlog
    if q then
      local who = { name = name, classKey = c.classKey }
      if q.active and q.active[questID] then insert(active, who) end
      if ns.IsQuestCompleted(q.completed, questID) then insert(completed, who) end
    end
  end
  if #active == 0 and #completed == 0 then return nil end
  local byName = function(a, b) return a.name < b.name end
  sort(active, byName)
  sort(completed, byName)
  return { active = active, completed = completed }
end

-- Mean over a bucketed sample set (delve tiers or keystone levels): the requested bucket's own
-- samples if it has any, else every bucket's samples pooled.  Returns avg (rounded), count, and
-- whether the requested bucket's own samples were used (`bucketed`, so the caller can label the
-- scope).  Shared by durations and XP, delves and dungeons.
local function poolAvg(buckets, wanted)
  local list = wanted and buckets[wanted]
  local bucketed = list and #list > 0
  if not bucketed then
    list = {}
    for _, samples in pairs(buckets) do
      for _, s in ipairs(samples) do insert(list, s) end
    end
  end
  if #list == 0 then return nil end
  local total = 0
  for _, s in ipairs(list) do total = total + s end
  return floor(total / #list + 0.5), #list, bucketed
end

---Per-character delve completion-time stats for one delve, current character first then by name.
---`avg` is the rounded mean of recent run durations (seconds); `scope` is "T<tier>" when that
---tier has samples, else "all" (the all-tiers aggregate fallback).  `avgXp`/`xpCount` report the
---mean XP gained per run where recorded (leveling runs only; nil at/above max level).  nil when no
---tracked character has timed that delve.  Data comes from the per-character `delveTimes` cache
---(data/delvetimes.lua).
---@param delveName string the delve's display name (as shown on its map pin); normalized internally
---@param tier integer? preferred tier (e.g. 11); falls back to the all-tiers aggregate
---@return { name: string, classKey: string, avg: integer, count: integer, scope: string, avgXp: integer?, xpCount: integer? }[]?
function API:GetDelveStats(delveName, tier)
  local key = ns.NormalizeDelveKey(delveName)
  if not key then return nil end
  local me = ns.currentPlayer
  local out = {}
  for name, c in pairs(ns.db.characters) do
    local entry = c.delveTimes and c.delveTimes.runs and c.delveTimes.runs[key]
    if entry then
      local avg, count, bucketed = poolAvg(entry.tiers, tier)
      if avg then
        local avgXp, xpCount
        if entry.xps then avgXp, xpCount = poolAvg(entry.xps, tier) end
        insert(out, { name = name, classKey = c.classKey, avg = avg, count = count,
          scope = bucketed and ("T" .. tier) or "all", avgXp = avgXp, xpCount = xpCount })
      end
    end
  end
  if #out == 0 then return nil end
  sort(out, function(a, b)
    if (a.name == me) ~= (b.name == me) then return a.name == me end
    return a.name < b.name
  end)
  return out
end

---Per-character dungeon completion-time stats for one dungeon, current character first then by
---name.  Mirrors GetDelveStats.  Reads one of two axes: pass `difficultyID` for a non-keyed
---(normal/heroic/finder) run — scope is the difficulty label — else it reads the keyed Mythic+ axis
---for `level`, scope "+<level>".  Either axis falls back to its all-buckets aggregate (scope "all")
---when the requested bucket has no samples.  `avg` = rounded mean seconds; `avgXp`/`xpCount` cover
---per-run XP where recorded (leveling runs only).  nil when no tracked character has timed that
---dungeon on the requested axis.  Data comes from the `dungeonTimes` cache (data/dungeontimes.lua).
---@param dungeonName string the dungeon's display name; normalized internally
---@param level integer? preferred keystone level (keyed M+); ignored when difficultyID is given
---@param difficultyID integer? instance difficulty for a non-keyed run; selects the non-keyed axis
---@return { name: string, classKey: string, avg: integer, count: integer, scope: string, avgXp: integer?, xpCount: integer? }[]?
function API:GetDungeonStats(dungeonName, level, difficultyID)
  local key = ns.NormalizeDelveKey(dungeonName)
  if not key then return nil end
  local me = ns.currentPlayer
  local out = {}
  -- Non-keyed axis (difficulty) vs keyed axis (keystone level): pick the bucket set + scope label.
  local nonKeyed = difficultyID ~= nil
  local timeField, xpField, wanted = "tiers", "xps", level
  if nonKeyed then timeField, xpField, wanted = "diffs", "diffXps", difficultyID end
  for name, c in pairs(ns.db.characters) do
    local entry = c.dungeonTimes and c.dungeonTimes.runs and c.dungeonTimes.runs[key]
    if entry and entry[timeField] then
      local avg, count, bucketed = poolAvg(entry[timeField], wanted)
      if avg then
        local avgXp, xpCount
        if entry[xpField] then avgXp, xpCount = poolAvg(entry[xpField], wanted) end
        local scope = "all"
        if bucketed then scope = nonKeyed and ns.DungeonDifficultyLabel(difficultyID) or ("+" .. level) end
        insert(out, { name = name, classKey = c.classKey, avg = avg, count = count,
          scope = scope, avgXp = avgXp, xpCount = xpCount })
      end
    end
  end
  if #out == 0 then return nil end
  sort(out, function(a, b)
    if (a.name == me) ~= (b.name == me) then return a.name == me end
    return a.name < b.name
  end)
  return out
end

-- Attach the curated obtain-source hint (ns.CollectibleSources[itemID], from data/
-- collectiblesources.lua) as each entry's `source`, so the Detail appearance card can show
-- "how to obtain" beside an unowned glyph / unlock / tame. Mutates + returns the list; nil-safe.
---@param list table[]?
---@return table[]?
local function attachSources(list)
  local src = list and ns.CollectibleSources
  if src then for _, e in ipairs(list) do e.source = src[e.itemID] end end
  return list
end

---Applied cosmetic appearance glyphs for one of a character's specs: the class catalog
---(ns.AppearanceGlyphs) merged with the character's last-seen applied-glyph set for that
---spec. Per-character and per-spec; `applied` is a snapshot from when the character last
---played that spec (only the logged-in character's spellbook is readable). `specID` defaults
---to the character's active spec. Returns nil when the class has no glyph catalog (Evoker).
---The second return is false when that spec has never been scanned (its applied state is
---unknown, not confirmed-none — the caller can show "?" instead of "0").
---@param charName string?
---@param specID integer?  which spec to report (default: the character's active spec)
---@return { itemID: integer, label: string, glyph: integer, applied: boolean, source: string? }[]?, boolean scanned
function API:GetAppliedGlyphs(charName, specID)
  local c = self:GetCharacterData(charName)
  local list = c and ns.AppearanceGlyphs[c.classId]
  if not list then return nil, false end
  specID = specID or (c.basic and c.basic.specialization and c.basic.specialization.id)
  local applied = specID and c.glyphs and c.glyphs.applied and c.glyphs.applied[specID] or nil
  return attachSources(ns.MergeGlyphStatus(list, specID, applied)), applied ~= nil
end

---Account-wide appearance unlocks for a character's class (Druid Marks + travel-form glyphs,
---Warlock demon Grimoires + the green fire unlock). Unlock state is account-wide, read live via
---C_QuestLog.IsQuestFlaggedCompletedOnAccount — so it's identical for every character of the
---class and needs no per-character storage; the character only selects the class. A progressive
---row (green fire) resolves its itemID to the next step — the questline starter item until the
---account has begun the chain, then the reward item — so the cell always points at what to do
---next. Returns nil when the class has no unlock catalog (every class but Druid + Warlock).
---@param charName string?
---@return { itemID: integer, label: string, spell: integer, unlocked: boolean, source: string? }[]?
function API:GetAppearanceUnlocks(charName)
  local c = self:GetCharacterData(charName)
  local list = c and ns.AppearanceUnlocks[c.classId]
  if not list then return nil end
  local done = C_QuestLog.IsQuestFlaggedCompletedOnAccount
  local out = {}
  for _, e in ipairs(list) do
    local unlocked = done(e.quest) == true
    -- Progressive unlock (green fire): before it's earned, surface the NEXT step — the questline
    -- starter item until the account has begun the chain, then the reward item. `startItem`/
    -- `startQuest` are set only on such rows; the resolved itemID drives the cell icon, tooltip
    -- and obtain hint (attachSources keys on it). A plain unlock keeps its single item.
    local itemID = e.itemID
    if e.startItem and not unlocked and done(e.startQuest) ~= true then
      itemID = e.startItem
    end
    insert(out, { itemID = itemID, label = e.label, spell = e.spell, unlocked = unlocked })
  end
  return attachSources(out)
end

---Class mounts for a character — the class's Legion order-hall mounts + spec-gated colour tints
---(ns.ClassMounts) resolved live against the account-wide mount journal. Mount collection is
---account-wide, so owned state is identical for every character of the class and needs no
---per-character storage — the character only selects which roster to show (the GetAppearanceUnlocks
---pattern). Each entry resolves its mountID from a summon spellID or teaching itemID, then reads
---name/icon/collected from C_MountJournal.GetMountInfoByID (icon is present even for an uncollected
---mount; isCollected is the 11th return). An id that doesn't resolve still yields its row (owned =
---false) — a wrong id reads "missing", never a false owned. GetMountFromItem returns nil for an item
---whose data isn't loaded yet, so login warms the catalog items (login.lua) and this getter re-requests
---any still-cold item; a later render then resolves it. nil when the class has no roster (Evoker).
---@param charName string?
---@return { label: string, mountSpell: integer?, icon: integer?, owned: boolean, source: string? }[]?
function API:GetClassMounts(charName)
  local c = self:GetCharacterData(charName)
  local list = c and ns.ClassMounts[c.classId]
  if not list then return nil end
  local fromSpell, fromItem = C_MountJournal.GetMountFromSpell, C_MountJournal.GetMountFromItem
  local infoByID = C_MountJournal.GetMountInfoByID
  local out = {}
  for _, e in ipairs(list) do
    local mountID = (e.spellID and fromSpell(e.spellID)) or (e.itemID and fromItem(e.itemID))
    local mountSpell, icon, owned
    if mountID then
      local _, sp, ic = infoByID(mountID)
      mountSpell, icon = sp, ic
      owned = select(11, infoByID(mountID)) == true
    elseif e.itemID then
      C_Item.RequestLoadItemDataByID(e.itemID)  -- cold item → GetMountFromItem nil; warm for next render
    end
    insert(out, { label = e.label, mountSpell = mountSpell, icon = icon,
                  owned = owned == true, source = e.source })
  end
  return out
end

---The account-wide snapshot behind the two getters above: `quests[questID] = true` for every
---AppearanceUnlocks quest the account has completed (both a row's `quest` and a progressive row's
---`startQuest`, so GetAppearanceUnlocks' next-step choice reproduces exactly), and
---`mounts.spells[spellID]` / `mounts.items[itemID]` for the ClassMounts entries — `true` collected,
---`false` resolved-but-not-collected, ABSENT when the id didn't resolve to a mountID that scan
---(a cold item reads unknown, never a false negative). Account-wide, so it takes no character
---argument. In game prefer GetAppearanceUnlocks / GetClassMounts, which read the client live; this
---exists for a reader with no client. nil until any character has logged in since this shipped.
---Data from data/classcollectibles.lua.
---@return ClassCollectibles?
function API:GetClassCollectibles() return ns.db.classCollectibles end

---Learned class unlocks for a character (Druid "Tome of the Wilds", Hunter "Tomes & Tames") —
---items/skills that permanently grant an ability: the class catalog (ns.LearnedUnlocks) merged
---with the character's last-seen known set (which already folds in innate racial grants, e.g.
---Goblin/Gnome Mechanical taming). Per-character (not per-spec); last-seen. The second return is
---the per-class section title ("Tome of the Wilds" / "Tomes & Tames"). nil when the class has none.
---@param charName string?
---@return { itemID: integer, label: string, spell: integer, known: boolean, source: string? }[]?, string? title
function API:GetLearnedUnlocks(charName)
  local c = self:GetCharacterData(charName)
  local list = c and ns.LearnedUnlocks[c.classId]
  if not list then return nil end
  return attachSources(ns.MergeLearnedStatus(list, c.glyphs and c.glyphs.unlocks or nil)), ns.LearnedUnlockTitle[c.classId]
end

---A Hunter's last-seen pet roster: active Call-Pet slots + stabled pets, each a `PetRecord`
---(name, family, level, spec, family icon, and the stable creatureID/displayID). Captured while
---the character was at a stable master (the lists are only readable there); nil until it has
---visited one, and always nil for non-Hunters. Data from the per-character `pets` cache
---(data/pets.lua).
---@param charName string?
---@return PetsData?
function API:GetPets(charName)
  local c = self:GetCharacterData(charName)
  return c and c.pets or nil
end

---A Hunter's curated "Challenge Tames" checklist: the static `ns.ChallengeTames` catalog (rare/secret
---tames) merged against the character's captured pet roster (active + stable) into an owned/missing
---list, matching the locale-independent `creatureID` (and, for a recolor entry, its pinned `displayID`).
---Owned entries carry the matched pet's family `icon` + its (renameable) `petName`. Returns the full
---list for any Hunter — a roster never captured yields all-missing (the aspirational checklist still
---shows) — and nil for non-Hunters. These tames are aspirational, so they never feed `/wbc missing`.
---@param charName string?
---@return { label: string, creatureID: integer, displayID: integer?, category: string, note: string?, owned: boolean, icon: integer?, petName: string? }[]?
function API:GetChallengeTames(charName)
  local c = self:GetCharacterData(charName)
  if not c or c.classId ~= HUNTER then return nil end
  -- Owned id sets from the captured roster (active Call-Pet slots + stabled pets), plus a
  -- creatureID→displayID→pet index so an owned entry can borrow the matched pet's icon + name.
  local ownedCreatures, ownedDisplays, byPet = {}, {}, {}
  local pets = c.pets
  if pets then
    for _, list in ipairs({ pets.active, pets.stable }) do
      for _, p in ipairs(list) do
        ownedCreatures[p.creatureID] = true
        local displays = ownedDisplays[p.creatureID]
        if not displays then displays = {}; ownedDisplays[p.creatureID] = displays end
        displays[p.displayID] = true
        local pByDisplay = byPet[p.creatureID]
        if not pByDisplay then pByDisplay = {}; byPet[p.creatureID] = pByDisplay end
        pByDisplay[p.displayID] = p
      end
    end
  end
  local merged = ns.MergeChallengeTames(ns.ChallengeTames, ownedCreatures, ownedDisplays)
  for _, e in ipairs(merged) do
    if e.owned then
      local pByDisplay = byPet[e.creatureID]
      -- A pinned-display entry borrows that exact recolor's pet; a creatureID-only entry any recolor.
      local p
      if pByDisplay then
        if e.displayID then p = pByDisplay[e.displayID] else p = select(2, next(pByDisplay)) end
      end
      if p then e.icon = p.icon; e.petName = p.name end
    end
  end
  return merged
end

---A Warlock's last-seen demon roster: one `DemonRecord` (name, species, npcID) per demon family the
---character has summoned, sorted by npcID for a stable display order regardless of summon sequence.
---There's no enumeration API, so it fills in per summon (last-seen); nil until the Warlock has summoned
---any demon, and always nil for non-Warlocks. Data from the per-character `demons` cache (data/demons.lua).
---@param charName string?
---@return DemonsData?
function API:GetDemons(charName)
  local c = self:GetCharacterData(charName)
  local demons = c and c.demons
  if not demons then return nil end
  -- Return a sorted view rather than re-ordering the stored list on every read (the DB order is a
  -- set — insertion order — and shouldn't mutate under a getter). The records are shared by reference.
  local list = {}
  for i, d in ipairs(demons.list) do list[i] = d end
  table.sort(list, function(a, b) return (a.npcID or math.huge) < (b.npcID or math.huge) end)
  return { scannedAt = demons.scannedAt, list = list }
end

---A character's earned player titles: the `known` list (`{ id, name }`, sorted by name), the
---featured `current` title id, and its `currentName` display name (both nil when none is active).
---Only the logged-in character's titles are readable, so this is a last-seen snapshot; nil until the
---character has been seen since v37. Data from the per-character `titles` cache (data/titles.lua).
---@param charName string?
---@return TitlesBroker?
function API:GetTitles(charName)
  local c = self:GetCharacterData(charName)
  return c and c.titles or nil
end

---The account-wide title catalog: the whole player-title universe as `names[titleMaskID]` (earned
---AND unearned, in the client locale) plus `accountWide[titleMaskID]`. Account-wide, so it takes no
---character argument. `accountWide` is `IsTitleKnown` as seen by `scannedBy` — the character that
---last scanned — so it's one character's observation, not a proven property; cross-reference the
---other characters' `API:GetTitles(char).known` sets to tighten it. nil until any character has
---logged in since this shipped. Data from data/titlecatalog.lua.
---@return TitleCatalog?
function API:GetTitleCatalog() return ns.db.titleCatalog end

---Which neighborhood endeavor a character is actively feeding right now, for the Summary
---"Endeavors" column: `active` is the faction house its endeavor XP currently flows to, with that
---endeavor's `title`. nil when the character has no resolvable active endeavor (never seen since
---v40, below the housing level, or not currently in one). Only the logged-in character's state is
---readable, so an alt's is last-seen. The house-XP pools are account-wide (shown in the Overview),
---not per-character — only the subscription is. Faction is resolved from the account neighborhood map.
---@param charName string?
---@return { active: ("alliance"|"horde"), title: string? }?
function API:GetHousing(charName)
  local c = self:GetCharacterData(charName)
  local hb = c and c.housing
  if not (hb and ns.ShapeHousing) then return nil end   -- ns.ShapeHousing is absent where housing is unsupported (Forever)
  return ns.ShapeHousing(hb.active, ns.db.housing and ns.db.housing.neighborhoods)
end

---The account-wide house/endeavor snapshot for the Overview: each faction house's `level` + `favor`
---(the house's lifetime XP) and its current endeavor (`title`, `progress`/`required` toward this
---cycle's goal, `resetAt`). Account-wide — identical for every character — so it's keyed by faction,
---not per-character. nil until any character has captured a house (see data/housing.lua).
---@return { alliance: HouseView?, horde: HouseView? }?
function API:GetHouses()
  local hs = ns.db.housing
  if not (hs and ns.ShapeHouses) then return nil end   -- ns.ShapeHouses is absent where housing is unsupported (Forever)
  local out = ns.ShapeHouses(hs.houses, hs.neighborhoods)
  if not (out.alliance or out.horde) then return nil end
  return out
end

---The categorized tracked-achievement id catalog (checklist expansions, milestones grid,
---legion grid, and meta/alt id pairs) — the single source of truth shared by the persistence
---layer (data/achievements.lua) and Warbandeer's achievement views.
---@return table
function API:GetAchievementCatalog() return ns.AchievementCatalog end

---Persisted snapshot for one tracked achievement id: account-wide `completed`, and
---`wasEarnedByMe` captured from whichever character last triggered a snapshot (not a true
---per-character breakdown). nil until the account-wide store has been seeded (first login
---after this feature shipped), or if the id isn't in the tracked catalog.
---@param achievementId integer
---@return AchievementSnapshotEntry?
function API:GetAchievement(achievementId)
  return ns.db.achievements and ns.db.achievements.snapshot[achievementId]
end

---Whether achievementId (or its catalog-declared meta/alt id, e.g. a Heroic variant) is
---complete. false (not nil) when the snapshot hasn't been seeded yet.
---@param achievementId integer
---@return boolean
function API:IsAchievementComplete(achievementId)
  local a = ns.db.achievements
  if not a then return false end
  local e = a.snapshot[achievementId]
  if e and e.completed then return true end
  local altId = ns.AchievementCatalog.metaAlts[achievementId]
  local alt = altId and a.snapshot[altId]
  return (alt and alt.completed) or false
end

---Total achievement points (account-wide), last captured at login/ACHIEVEMENT_EARNED.
---@return integer
function API:GetTotalAchievementPoints() return (ns.db.achievements and ns.db.achievements.totalPoints) or 0 end

---Synchronously re-fetch one broker field for the current character.
---Safe to call at any time; respects the maxLevel guard.
---@param brokerName string
---@param fieldName string
function API:RefreshCurrentCharacterField(brokerName, fieldName)
  local toon = ns.currentData
  if not toon then return end
  local broker = ns.brokers[brokerName]
  if not broker then return end
  local field = broker.fields[fieldName]
  if not field then return end
  if not (field.maxLevel and toon.basic.level < ns.wow.maxLevel) then
    toon[brokerName][fieldName] = field:get(toon, toon[brokerName][fieldName])
  end
end
