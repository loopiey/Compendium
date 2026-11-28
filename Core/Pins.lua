-- What the map shows for a page: pins per map for an item (who drops it, sells it, holds it, the quest that gives
-- it), an NPC, an object or a quest (where it starts, ends, and its objectives). Plain data; Views/Map.lua draws it.
-- Spawns inside a dungeon become one pin at the dungeon's entrance.
local _, ns = ...

local D, R = ns.Data, ns.Recipes
local PN = {}
ns.Pins = PN

-- legend order; shape names are the textures in Media/Pins. size: pixels at medium pin size. Shapes that fill their
-- square (leaf, circle, square) are drawn smaller than the diamond so they look the same weight; herbs and ore,
-- which come in hundreds, smallest.
PN.TYPES = {
  { key = "drop", label = "Drops it", shape = "diamond", color = "red", size = 18 },
  { key = "enemy", label = "Enemy", shape = "diamond", color = "red", size = 18 },
  { key = "npc", label = "NPC", shape = "diamond", color = "green", size = 18 },
  { key = "vendor", label = "Vendor", shape = "circle", color = "blue", size = 14 },
  { key = "object", label = "Object / chest", shape = "square", color = "teal", size = 14 },
  { key = "herb", label = "Herb", shape = "leaf", color = "green", size = 12 },
  { key = "ore", label = "Ore", shape = "hex", color = "orange", size = 13 },
  { key = "quest", label = "Quest giver", shape = "quest", color = "accent", size = 18 },
  { key = "turnin", label = "Turn in", shape = "questEnd", color = "accent", size = 18 },
}

-- settings: pin size and opacity
PN.SIZES = { small = 0.8, medium = 1, large = 1.25 }
PN.OPACITY = { [60] = 0.6, [80] = 0.8, [100] = 1 }
function PN.Scale() return PN.SIZES[ns.db and ns.db.pinSize or "medium"] or 1 end
function PN.Alpha() return PN.OPACITY[ns.db and ns.db.pinOpacity or 80] or 0.8 end
PN.TYPE = {}
for i, t in ipairs(PN.TYPES) do t.order = i; PN.TYPE[t.key] = t end

PN.MAX_PER_MAP = 300        -- the best pins first (highest drop chance); more only clutters the map

---------------------------------------------------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------------------------------------------------
local function newSet(kind, id, title)
  return { kind = kind, id = id, title = title, byMap = {}, entities = {}, count = 0 }
end

-- one entity (an NPC or object) of the set: its pins share this record (the tooltip lines)
local function entity(set, kind, id, ptype, rank)
  local key = kind .. ":" .. id
  local e = set.entities[key]
  if not e then
    e = { kind = kind, id = id, type = ptype, name = D.Name(kind, id) or ("#" .. id), lines = {}, rank = rank or 0 }
    set.entities[key] = e
  elseif (rank or 0) > e.rank then
    e.rank = rank
  end
  return e
end

local function addPin(set, e, uiMap, x, y, dungeon)
  local list = set.byMap[uiMap]
  if not list then list = {}; set.byMap[uiMap] = list end
  list[#list + 1] = { e = e, x = x / 100, y = y / 100, dungeon = dungeon }
  e.here = e.here or {}
  e.here[uiMap] = (e.here[uiMap] or 0) + 1
end

-- every spawn of an entity, as pins; dungeon spawns once, at the entrance
local function addSpawns(set, e)
  if e.placed then return end   -- an NPC can be here for two reasons (sells it and gives its quest): pins once
  e.placed = true
  local spawns = D.Get(e.kind, e.id, "spawns")
  if type(spawns) ~= "table" then return end
  for area, coords in pairs(spawns) do
    local dname, dzone, dx, dy = D.Dungeon(area)
    if dname then
      local m = dx and D.UiMap(dzone)
      if m then addPin(set, e, m, dx, dy, dname) end
    elseif type(coords) == "table" then
      local m = D.UiMap(area)
      if m then
        for _, c in ipairs(coords) do
          if type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and c[1] >= 0 and c[2] >= 0 then
            addPin(set, e, m, c[1], c[2])
          end
        end
      end
    end
  end
end

local function npcType(id, hostileType)
  local npc = D.Npc(id)
  if npc and D.IsVendor(npc.flags) then return "vendor" end
  if npc and npc.friendly then return "npc" end
  return hostileType or "enemy"
end

local function pct(r)
  return ns.Pages and ns.Pages.Pct and ns.Pages.Pct(r) or (r and ("%.1f%%"):format(r))
end

-- keep the best pins of each map: entities ranked (drop chance), the rest dropped; then count and list zones
local function finish(set)
  local zones = {}
  for m, list in pairs(set.byMap) do
    table.sort(list, function(a, b)
      if a.e.rank ~= b.e.rank then return a.e.rank > b.e.rank end
      if a.e.id ~= b.e.id then return a.e.id < b.e.id end
      return a.x < b.x
    end)
    for i = #list, PN.MAX_PER_MAP + 1, -1 do list[i] = nil end
    set.count = set.count + #list
    zones[#zones + 1] = { uiMap = m, count = #list }
  end
  table.sort(zones, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.uiMap < b.uiMap
  end)
  set.zones = zones
  set.types = {}
  for _, list in pairs(set.byMap) do
    for _, p in ipairs(list) do set.types[p.e.type] = (set.types[p.e.type] or 0) + 1 end
  end
  return set
end

local function itemSet(id)
  local info = D.Item(id)
  local name = D.Name("item", id) or ("#" .. id)
  local set = newSet("item", id, name)
  for _, npc in ipairs(info.npcDrops or {}) do
    local rate = D.DropRate(id, npc)
    local e = entity(set, "npc", npc, "drop", rate or 0)
    e.lines[#e.lines + 1] = "Drops " .. name .. (rate and (" · " .. pct(rate)) or "")
    addSpawns(set, e)
  end
  local price = R.Money and R.Money(R.VendorPrice(id))
  for _, npc in ipairs(info.vendors or {}) do
    local e = entity(set, "npc", npc, "vendor", 100)
    e.lines[#e.lines + 1] = "Sells " .. name .. (price and (" · " .. price) or "")
    addSpawns(set, e)
  end
  local gather = R.Gather and R.Gather(id)
  local otype = (gather == "herb" and "herb") or (gather == "ore" and "ore") or "object"
  for _, obj in ipairs(info.objectDrops or {}) do
    local rate = D.ObjectDropRate(id, obj)
    local e = entity(set, "object", obj, otype, rate or 50)
    e.lines[#e.lines + 1] = (otype == "object" and "Holds " or "Gives ") .. name .. (rate and (" · " .. pct(rate)) or "")
    addSpawns(set, e)
  end
  for _, q in ipairs(info.questRewards or {}) do
    local quest = D.Quest(q)
    local sb = quest and quest.startedBy or {}
    for i, kind in ipairs({ "npc", "object" }) do
      for _, sid in ipairs(sb[i] or {}) do
        local e = entity(set, kind, sid, "quest", 100)
        e.lines[#e.lines + 1] = "Starts " .. (quest.name or "a quest") .. ", which rewards " .. name
        addSpawns(set, e)
      end
    end
  end
  return finish(set)
end

local function npcSet(id)
  local set = newSet("npc", id, D.Name("npc", id) or ("#" .. id))
  local e = entity(set, "npc", id, npcType(id), 1)
  addSpawns(set, e)
  return finish(set)
end

local function objectSet(id)
  local set = newSet("object", id, D.Name("object", id) or ("#" .. id))
  local e = entity(set, "object", id, "object", 1)
  addSpawns(set, e)
  return finish(set)
end

local function questSet(id)
  local q = D.Quest(id)
  if not q then return nil end
  local set = newSet("quest", id, q.name or ("Quest #" .. id))
  local sb, fb = q.startedBy or {}, q.finishedBy or {}
  for i, kind in ipairs({ "npc", "object" }) do
    for _, sid in ipairs(sb[i] or {}) do
      local e = entity(set, kind, sid, "quest", 100)
      e.lines[#e.lines + 1] = "Starts the quest"
      addSpawns(set, e)
    end
    for _, fid in ipairs(fb[i] or {}) do
      local e = entity(set, kind, fid, "turnin", 100)
      e.lines[#e.lines + 1] = "Ends the quest"
      addSpawns(set, e)
    end
  end
  local obj = q.objectives or {}
  for _, o in ipairs(obj[1] or {}) do
    local e = entity(set, "npc", o[1], npcType(o[1]), 60)
    e.lines[#e.lines + 1] = "Objective" .. (o[3] and (": x" .. o[3]) or "")
    addSpawns(set, e)
  end
  for _, o in ipairs(obj[2] or {}) do
    local e = entity(set, "object", o[1], "object", 60)
    e.lines[#e.lines + 1] = "Objective" .. (o[3] and (": use x" .. o[3]) or "")
    addSpawns(set, e)
  end
  for _, o in ipairs(obj[3] or {}) do   -- items to collect: where they drop
    local item = D.Item(o[1])
    local iname = D.Name("item", o[1]) or "the item"
    for _, npc in ipairs(item.npcDrops or {}) do
      local rate = D.DropRate(o[1], npc)
      local e = entity(set, "npc", npc, "drop", rate or 0)
      e.lines[#e.lines + 1] = "Drops " .. iname .. (rate and (" · " .. pct(rate)) or "")
      addSpawns(set, e)
    end
    for _, ob in ipairs(item.objectDrops or {}) do
      local e = entity(set, "object", ob, "object", 50)
      e.lines[#e.lines + 1] = "Holds " .. iname
      addSpawns(set, e)
    end
  end
  return finish(set)
end

local BUILD = { item = itemSet, npc = npcSet, object = objectSet, quest = questSet }

-- pins for a page: { kind, id, title, byMap = { [uiMap] = { {e, x, y, dungeon} } }, zones = { {uiMap, count} },
-- types = { [type] = count }, count }, or nil when the page has nothing to place
function PN.Build(kind, id)
  local f = BUILD[kind]
  local set = f and f(id)
  if not set or set.count == 0 then return nil end
  return set
end
