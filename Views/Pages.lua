-- What a page shows, as plain data: a header and a list of rows (sections, entries, notes).
-- Views/Detail.lua draws it. Rows that need the reverse index set page.pending; Detail rebuilds when it is ready.
local _, ns = ...

local D, U, I = ns.Data, ns.Util, ns.Index
local P = {}
ns.Pages = P

local function section(rows, text, count, hint)
  rows[#rows + 1] = { type = "section", text = text, count = count, hint = hint }
end
local function note(rows, text)
  rows[#rows + 1] = { type = "note", text = text }
end

local function pct(r)
  if not r then return nil end
  if r >= 10 then return ("%d%%"):format(math.floor(r + 0.5)) end
  return ("%.1f%%"):format(r)
end

---------------------------------------------------------------------------------------------------------------------
-- Entry rows
---------------------------------------------------------------------------------------------------------------------
local function npcEntry(id, tag, num)
  local npc = D.Npc(id)
  if not npc or not npc.name then return nil end
  local _, zone = D.MainZone("npc", id)
  local bits = {}
  if npc.subName and npc.subName ~= "" then bits[#bits + 1] = "<" .. npc.subName .. ">" end
  bits[#bits + 1] = D.LevelText(npc.minLevel, npc.maxLevel, npc.rank)
  bits[#bits + 1] = zone
  return {
    type = "entry", kind = "npc", id = id, name = npc.name, detail = table.concat(bits, " · "),
    tag = tag or D.FactionText(npc.friendly), num = num,
    shapeData = { vendor = D.IsVendor(npc.flags), friendly = npc.friendly ~= nil },
  }
end

local function objectEntry(id, tag, num)
  local name = D.Name("object", id)
  if not name then return nil end
  local zones = D.SpawnZones(D.Get("object", id, "spawns"))
  local detail
  if zones[1] then
    detail = zones[1].name or "?"
    if #zones > 1 then detail = detail .. (" +%d zones"):format(#zones - 1) end
  end
  return { type = "entry", kind = "object", id = id, name = name, detail = detail, tag = tag or "Object", num = num }
end

local function questEntry(id, tag, num)
  local q = D.Quest(id)
  if not q or not q.name then return nil end
  local bits = { D.QuestLevelText(q) }
  if type(q.zoneOrSort) == "number" and q.zoneOrSort > 0 then bits[#bits + 1] = D.ZoneName(q.zoneOrSort) end
  return { type = "entry", kind = "quest", id = id, name = q.name, detail = table.concat(bits, " · "), tag = tag or "Quest", num = num }
end

local function itemEntry(id, tag, num)
  local name = D.Name("item", id)
  if not name then return nil end
  local _, itemType, subType = U.GetItemInfoInstant(id)
  local detail = subType and subType ~= itemType and (itemType .. " · " .. subType) or itemType
  return { type = "entry", kind = "item", id = id, name = name, detail = detail, tag = tag, num = num }
end

local function addAll(rows, ids, make, tag)
  local n = 0
  for _, id in ipairs(ids or {}) do
    local e = make(id, tag)
    if e then rows[#rows + 1] = e; n = n + 1 end
  end
  return n
end

local function addSection(rows, title, ids, make, tag, hint)
  if not ids or #ids == 0 then return 0 end
  local at = #rows + 1
  section(rows, title, nil, hint)
  local n = addAll(rows, ids, make, tag)
  if n == 0 then table.remove(rows, at) else rows[at].count = n end
  return n
end

local function zoneRows(rows, spawns)
  local zones = D.SpawnZones(spawns)
  if #zones == 0 then return end
  section(rows, "Where", #zones)
  for _, z in ipairs(zones) do
    local c = U.Coords(z.x, z.y)
    rows[#rows + 1] = {
      type = "entry", kind = "zone", id = z.area, name = z.name or ("Zone " .. z.area),
      detail = c and ("first spot " .. c) or nil,
      tag = nil, num = z.count > 0 and (z.count == 1 and "1 spot" or (z.count .. " spots")) or nil,
    }
  end
end

---------------------------------------------------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------------------------------------------------
local function itemPage(id)
  local info = D.Item(id)
  local page = { kind = "item", id = id, title = info.name or ("Item #" .. id), rows = {} }
  local q = U.ItemQuality(id)
  page.titleHex = U.QualityHex(q)
  page.qualityKnown = q ~= nil

  local _, itemType, subType, equipLoc = U.GetItemInfoInstant(id)
  local bits = {}
  if itemType then bits[#bits + 1] = itemType end
  if subType and subType ~= itemType then bits[#bits + 1] = subType end
  if equipLoc and equipLoc ~= "" and _G[equipLoc] then bits[#bits + 1] = _G[equipLoc] end
  if type(info.itemLevel) == "number" and info.itemLevel > 0 then bits[#bits + 1] = "ilvl " .. info.itemLevel end
  if type(info.requiredLevel) == "number" and info.requiredLevel > 1 then bits[#bits + 1] = "req " .. info.requiredLevel end
  bits[#bits + 1] = "#" .. id
  page.subtitle = table.concat(bits, " · ")

  local rows = page.rows
  local found = 0

  -- drops, best chance first
  local drops = {}
  for _, npc in ipairs(info.npcDrops or {}) do drops[#drops + 1] = npc end
  if #drops > 0 then
    table.sort(drops, function(a, b)
      local ra, rb = D.DropRate(id, a) or -1, D.DropRate(id, b) or -1
      if ra ~= rb then return ra > rb end
      return a < b
    end)
    local at = #rows + 1
    section(rows, "Dropped by", nil, "chance where known")
    local n = 0
    for _, npc in ipairs(drops) do
      local e = npcEntry(npc, "Drop", pct(D.DropRate(id, npc)))
      if e then rows[#rows + 1] = e; n = n + 1 end
    end
    if n == 0 then table.remove(rows, at) else rows[at].count = n end
    found = found + n
  end
  found = found + addSection(rows, "Found in", info.objectDrops, objectEntry, "Object")
  found = found + addSection(rows, "Sold by", info.vendors, npcEntry, "Vendor")
  found = found + addSection(rows, "Quest reward", info.questRewards, questEntry, "Reward")
  found = found + addSection(rows, "Inside", info.itemDrops, itemEntry, "Container")
  if type(info.startQuest) == "number" and info.startQuest > 0 then
    addSection(rows, "Starts a quest", { info.startQuest }, questEntry, "Starts")
  end
  addSection(rows, "Used in quests", info.relatedQuests, questEntry, "Quest")

  if type(info.teachesSpell) == "number" and info.teachesSpell > 0 then
    local spell = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(info.teachesSpell)
      or (GetSpellInfo and GetSpellInfo(info.teachesSpell))
    section(rows, "Teaches")
    note(rows, spell or ("Spell #" .. info.teachesSpell))
  end

  if found == 0 then
    if #rows > 0 then table.insert(rows, 1, { type = "spacer" }) end
    table.insert(rows, 1, { type = "note", text = info.known
      and "No drop, vendor or quest source in QuestieDB. It may be crafted (recipes come in the next update) or a world drop."
      or "QuestieDB doesn't know this item. It may be new in Forever." })
    table.insert(rows, 1, { type = "section", text = "Sources" })
  end
  return page
end

local function npcPage(id)
  local npc = D.Npc(id)
  if not npc then return nil end
  local page = { kind = "npc", id = id, title = npc.name or ("NPC #" .. id), titleHex = "e6e8ec", rows = {} }
  page.shape = { kind = "npc", data = { vendor = D.IsVendor(npc.flags), friendly = npc.friendly ~= nil } }
  local _, zone = D.MainZone("npc", id)
  local bits = {}
  if npc.subName and npc.subName ~= "" then bits[#bits + 1] = "<" .. npc.subName .. ">" end
  bits[#bits + 1] = D.LevelText(npc.minLevel, npc.maxLevel, npc.rank)
  bits[#bits + 1] = D.FactionText(npc.friendly)
  bits[#bits + 1] = zone
  bits[#bits + 1] = "#" .. id
  page.subtitle = table.concat(bits, " · ")

  local rows = page.rows
  zoneRows(rows, D.Get("npc", id, "spawns"))
  addSection(rows, "Starts quests", D.Get("npc", id, "questStarts"), questEntry, "Starts")
  addSection(rows, "Ends quests", D.Get("npc", id, "questEnds"), questEntry, "Ends")

  if I.reverseReady then
    local r = I.reverse
    addSection(rows, "Sells", r.npcSells[id], itemEntry, "Vendor")
    local drops = r.npcDrops[id]
    if drops and #drops > 0 then
      local list = {}
      for _, it in ipairs(drops) do list[#list + 1] = it end
      table.sort(list, function(a, b)
        local ra, rb = D.DropRate(a, id) or -1, D.DropRate(b, id) or -1
        if ra ~= rb then return ra > rb end
        return a < b
      end)
      local at = #rows + 1
      section(rows, "Drops", nil, "chance where known")
      local n = 0
      for _, it in ipairs(list) do
        local e = itemEntry(it, "Drop", pct(D.DropRate(it, id)))
        if e then rows[#rows + 1] = e; n = n + 1 end
      end
      if n == 0 then table.remove(rows, at) else rows[at].count = n end
    end
  else
    page.pending = true
    section(rows, "Drops and sells")
    note(rows, "Looking through every item…")
  end
  if #rows == 0 then note(rows, "Nothing more is known about this NPC.") end
  return page
end

local function objectPage(id)
  local name = D.Name("object", id)
  if not name then return nil end
  local page = { kind = "object", id = id, title = name, titleHex = "e6e8ec", rows = {}, shape = { kind = "object" } }
  local _, zone = D.MainZone("object", id)
  page.subtitle = zone and ("Object · " .. zone .. " · #" .. id) or ("Object · #" .. id)
  local rows = page.rows
  zoneRows(rows, D.Get("object", id, "spawns"))
  if I.reverseReady then
    addSection(rows, "Contains", I.reverse.objectHolds[id], itemEntry, "Loot")
  else
    page.pending = true
    section(rows, "Contains")
    note(rows, "Looking through every item…")
  end
  addSection(rows, "Starts quests", D.Get("object", id, "questStarts"), questEntry, "Starts")
  addSection(rows, "Ends quests", D.Get("object", id, "questEnds"), questEntry, "Ends")
  if #rows == 0 then note(rows, "Nothing more is known about this object.") end
  return page
end

local function questPage(id)
  local q = D.Quest(id)
  if not q then return nil end
  local page = { kind = "quest", id = id, title = q.name or ("Quest #" .. id), titleHex = "f2cf7a", rows = {}, shape = { kind = "quest" } }
  local bits = { "Quest", D.QuestLevelText(q) }
  if type(q.requiredLevel) == "number" and q.requiredLevel > 0 then bits[#bits + 1] = "req " .. q.requiredLevel end
  if type(q.zoneOrSort) == "number" and q.zoneOrSort > 0 then bits[#bits + 1] = D.ZoneName(q.zoneOrSort) end
  bits[#bits + 1] = "#" .. id
  page.subtitle = table.concat(bits, " · ")

  local rows = page.rows
  local sb, fb = q.startedBy or {}, q.finishedBy or {}
  local startCount = #(sb[1] or {}) + #(sb[2] or {}) + #(sb[3] or {})
  if startCount > 0 then
    section(rows, "Started by", startCount)
    addAll(rows, sb[1], npcEntry)
    addAll(rows, sb[2], objectEntry)
    addAll(rows, sb[3], itemEntry, "Item")
  end
  local endCount = #(fb[1] or {}) + #(fb[2] or {})
  if endCount > 0 then
    section(rows, "Ends at", endCount)
    addAll(rows, fb[1], npcEntry)
    addAll(rows, fb[2], objectEntry)
  end

  local text = q.objectivesText
  local obj = q.objectives or {}
  local hasObj = (type(text) == "table" and #text > 0) or obj[1] or obj[2] or obj[3]
  if hasObj then
    section(rows, "Objectives")
    if type(text) == "table" then for _, line in ipairs(text) do note(rows, line) end end
    for _, o in ipairs(obj[1] or {}) do
      local e = npcEntry(o[1], "Kill", o[3] and ("x" .. o[3]) or nil); if e then rows[#rows + 1] = e end
    end
    for _, o in ipairs(obj[2] or {}) do
      local e = objectEntry(o[1], "Use", o[3] and ("x" .. o[3]) or nil); if e then rows[#rows + 1] = e end
    end
    for _, o in ipairs(obj[3] or {}) do
      local e = itemEntry(o[1], "Collect", o[3] and ("x" .. o[3]) or nil); if e then rows[#rows + 1] = e end
    end
  end

  if I.reverseReady then
    addSection(rows, "Rewards", I.reverse.questRewards[id], itemEntry, "Reward")
  else
    page.pending = true
    section(rows, "Rewards")
    note(rows, "Looking through every item…")
  end

  local before = {}
  for _, p in ipairs(D.Get("quest", id, "preQuestSingle") or {}) do before[#before + 1] = p end
  for _, p in ipairs(D.Get("quest", id, "preQuestGroup") or {}) do before[#before + 1] = p end
  addSection(rows, "Comes after", before, questEntry, "Before")
  local nextQ = D.Get("quest", id, "nextQuestInChain")
  if type(nextQ) == "number" and nextQ > 0 then addSection(rows, "Leads to", { nextQ }, questEntry, "Next") end
  if #rows == 0 then note(rows, "Nothing more is known about this quest.") end
  return page
end

local BUILDERS = { item = itemPage, npc = npcPage, object = objectPage, quest = questPage }

function P.Build(kind, id)
  local b = BUILDERS[kind]
  return b and b(id) or nil
end

-- Second line for a search result
function P.ResultDetail(kind, id)
  if kind == "item" then
    local _, itemType, subType = U.GetItemInfoInstant(id)
    local s = "Item"
    if itemType then s = s .. " · " .. itemType end
    if subType and subType ~= itemType then s = s .. ", " .. subType end
    return s
  elseif kind == "npc" then
    local npc = D.Npc(id)
    if not npc then return "NPC" end
    local bits = { "NPC" }
    if npc.subName and npc.subName ~= "" then bits[#bits + 1] = "<" .. npc.subName .. ">" end
    bits[#bits + 1] = D.LevelText(npc.minLevel, npc.maxLevel, npc.rank)
    local _, zone = D.MainZone("npc", id)
    bits[#bits + 1] = zone
    return table.concat(bits, " · "), { vendor = D.IsVendor(npc.flags), friendly = npc.friendly ~= nil }
  elseif kind == "object" then
    local _, zone = D.MainZone("object", id)
    return zone and ("Object · " .. zone) or "Object"
  elseif kind == "quest" then
    local q = D.Quest(id)
    if not q then return "Quest" end
    local bits = { "Quest", D.QuestLevelText(q) }
    if type(q.zoneOrSort) == "number" and q.zoneOrSort > 0 then bits[#bits + 1] = D.ZoneName(q.zoneOrSort) end
    return table.concat(bits, " · ")
  end
end
