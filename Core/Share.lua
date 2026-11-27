-- Share in chat: build a ready line (with real item links) and put it in the chat box. On Forever addons can't
-- send chat lines, so the player presses Enter. The line always fits the chat box, links included.
local _, ns = ...

local D, U = ns.Data, ns.Util
local S = {}
ns.Share = S

S.TARGETS = {
  { key = "WHISPER", label = "Whisper" },
  { key = "PARTY", label = "Party", slash = function() return SLASH_PARTY1 or "/p" end },
  { key = "RAID", label = "Raid", slash = function() return SLASH_RAID1 or "/ra" end },
  { key = "GUILD", label = "Guild", slash = function() return SLASH_GUILD1 or "/g" end },
  { key = "SAY", label = "Say", slash = function() return SLASH_SAY1 or "/s" end },
}

-- whisper target picked by "Answer with Compendium", else the last player who whispered you
S.answerTo = nil
function S.WhisperTarget() return S.answerTo or U.LastTellTarget() end

function S.Available(key)
  if key == "WHISPER" then return S.WhisperTarget() ~= nil end
  if key == "PARTY" then return IsInGroup() end
  if key == "RAID" then return IsInRaid() end
  if key == "GUILD" then return IsInGuild() end
  return true
end

local function prefixFor(key)
  if key == "WHISPER" then
    local who = S.WhisperTarget()
    if not who then return nil end
    return (SLASH_WHISPER1 or "/w") .. " " .. who .. " "
  end
  for _, t in ipairs(S.TARGETS) do
    if t.key == key and t.slash then return t.slash() .. " " end
  end
  return ""
end

-- Bytes the message may use once a channel prefix is in front of it.
local function budget(key)
  local p = prefixFor(key or "SAY") or ""
  return U.ChatMaxBytes() - #p
end

-- Put text in the chat box for target key. When a chat box is already open (and no target asked),
-- the text goes in at the cursor instead.
function S.Send(text, key)
  if not text or text == "" then return end
  if not key then
    if U.ActiveChatBox() and U.InsertIntoChat(text) then return end
    U.OpenChat(text)
    return
  end
  local prefix = prefixFor(key)
  if not prefix then return end
  U.OpenChat(prefix .. text)
end

---------------------------------------------------------------------------------------------------------------------
-- Building lines
---------------------------------------------------------------------------------------------------------------------
local function itemRef(id)
  return U.ItemLink(id) or ("[" .. (D.Name("item", id) or ("#" .. id)) .. "]")
end

-- unique names, keeping order
local function uniq(list)
  local seen, out = {}, {}
  for _, s in ipairs(list) do
    if s and not seen[s] then seen[s] = true; out[#out + 1] = s end
  end
  return out
end

-- npc ids -> "A, B (Felwood); C (Winterspring)" grouped by main zone, biggest groups first, fitted to room
local function npcsByZone(ids, prefix, suffix, room)
  local groups, order = {}, {}
  for _, id in ipairs(ids) do
    local name = D.Name("npc", id)
    if name then
      local _, zone = D.MainZone("npc", id)
      zone = zone or "?"
      if not groups[zone] then groups[zone] = {}; order[#order + 1] = zone end
      table.insert(groups[zone], name)
    end
  end
  table.sort(order, function(a, b) return #groups[a] > #groups[b] end)
  local parts = {}
  for _, zone in ipairs(order) do
    local names = uniq(groups[zone])
    local shown = table.concat(names, ", ", 1, math.min(#names, 3))
    if #names > 3 then shown = shown .. (" +%d"):format(#names - 3) end
    parts[#parts + 1] = shown .. (zone ~= "?" and (" (" .. zone .. ")") or "")
  end
  return U.FitList(prefix, parts, suffix, room, "; ")
end

local function questNames(ids)
  local out = {}
  for _, q in ipairs(ids or {}) do
    local name = D.Name("quest", q)
    if name then out[#out + 1] = "\"" .. name .. "\"" end
  end
  return uniq(out)
end

-- Append clauses while they fit. Each clause is a function(room) -> text or nil.
local function assemble(head, clauses, room)
  local text = head
  for _, clause in ipairs(clauses) do
    local left = room - #text
    if left <= 8 then break end
    local s = clause(left)
    if s and #text + #s <= room then text = text .. s end
  end
  return text
end

local function sortedDrops(itemId, ids)
  local list = {}
  for _, npc in ipairs(ids or {}) do list[#list + 1] = npc end
  table.sort(list, function(a, b)
    local ra, rb = D.DropRate(itemId, a) or 0, D.DropRate(itemId, b) or 0
    if ra ~= rb then return ra > rb end
    return a < b
  end)
  return list
end

local function itemLine(id, room)
  local info = D.Item(id)
  local clauses = {}
  local drops = sortedDrops(id, info.npcDrops)
  if #drops > 0 then
    clauses[#clauses + 1] = function(left) return npcsByZone(drops, " drops from ", ".", left) end
  end
  if info.objectDrops and #info.objectDrops > 0 then
    clauses[#clauses + 1] = function(left)
      local names = {}
      for _, o in ipairs(info.objectDrops) do
        local n = D.Name("object", o)
        if n then
          local _, zone = D.MainZone("object", o)
          names[#names + 1] = zone and (n .. " (" .. zone .. ")") or n
        end
      end
      return U.FitList(" Found in ", uniq(names), ".", left)
    end
  end
  if info.vendors and #info.vendors > 0 then
    clauses[#clauses + 1] = function(left) return npcsByZone(info.vendors, " Sold by ", ".", left) end
  end
  local rewards = questNames(info.questRewards)
  if #rewards > 0 then
    clauses[#clauses + 1] = function(left) return U.FitList(" Reward from ", rewards, ".", left) end
  end
  if info.itemDrops and #info.itemDrops > 0 then
    clauses[#clauses + 1] = function(left)
      local names = {}
      for _, it in ipairs(info.itemDrops) do names[#names + 1] = "[" .. (D.Name("item", it) or it) .. "]" end
      return U.FitList(" Inside ", uniq(names), ".", left)
    end
  end
  if #clauses == 0 then
    clauses[1] = function() return ": no drop, vendor or quest source known." end
  end
  return assemble(itemRef(id), clauses, room)
end

local function npcLine(id, room)
  local npc = D.Npc(id)
  if not npc then return nil end
  local head = npc.name
  if npc.subName and npc.subName ~= "" then head = head .. " <" .. npc.subName .. ">" end
  local lvl = D.LevelText(npc.minLevel, npc.maxLevel, npc.rank)
  if lvl then head = head .. " (" .. lvl .. ")" end
  local zones = D.SpawnZones(D.Get("npc", id, "spawns"))
  local clauses = {}
  if zones[1] then
    clauses[#clauses + 1] = function()
      local z = zones[1]
      local s = " is in " .. (z.name or "?")
      local c = U.Coords(z.x, z.y)
      if c then s = s .. " at " .. c end
      local more = (z.count - 1)
      for k = 2, #zones do more = more + zones[k].count end
      if more > 0 then s = s .. (more == 1 and " (+1 more spot)" or (" (+%d more spots)"):format(more)) end
      return s .. "."
    end
  else
    local _, zone = D.MainZone("npc", id)
    if zone then clauses[#clauses + 1] = function() return " is in " .. zone .. "." end end
  end
  local starts = questNames(D.Get("npc", id, "questStarts"))
  if #starts > 0 then
    clauses[#clauses + 1] = function(left) return U.FitList(" Starts ", starts, ".", left) end
  end
  return assemble(head, clauses, room)
end

local function objectLine(id, room)
  local name = D.Name("object", id)
  if not name then return nil end
  local zones = D.SpawnZones(D.Get("object", id, "spawns"))
  local parts = {}
  for _, z in ipairs(zones) do
    if z.name then parts[#parts + 1] = z.name .. (z.count > 1 and (" (" .. z.count .. ")") or "") end
  end
  return assemble(name, { function(left) return U.FitList(": ", parts, ".", left) end }, room)
end

local function whereText(kind, id)
  local name = D.Name(kind, id)
  if not name then return nil end
  local zones = D.SpawnZones(D.Get(kind, id, "spawns"))
  local z = zones[1]
  if not z or not z.name then return name end
  local c = U.Coords(z.x, z.y)
  return name .. " (" .. z.name .. (c and (" " .. c) or "") .. ")"
end

local function questLine(id, room)
  local q = D.Quest(id)
  if not q then return nil end
  local head = "Quest \"" .. q.name .. "\""
  local lvl = D.QuestLevelText(q)
  if lvl then head = head .. " (" .. lvl .. ")" end
  local clauses = {}
  local sb = q.startedBy or {}
  local starts = {}
  for _, n in ipairs(sb[1] or {}) do starts[#starts + 1] = whereText("npc", n) end
  for _, o in ipairs(sb[2] or {}) do starts[#starts + 1] = whereText("object", o) end
  for _, it in ipairs(sb[3] or {}) do starts[#starts + 1] = "[" .. (D.Name("item", it) or it) .. "]" end
  starts = uniq(starts)
  if #starts > 0 then
    clauses[#clauses + 1] = function(left) return U.FitList(": starts at ", starts, ".", left, " or ") end
  end
  local fb = q.finishedBy or {}
  local ends = {}
  for _, n in ipairs(fb[1] or {}) do ends[#ends + 1] = whereText("npc", n) end
  for _, o in ipairs(fb[2] or {}) do ends[#ends + 1] = whereText("object", o) end
  ends = uniq(ends)
  if #ends > 0 then
    clauses[#clauses + 1] = function(left) return U.FitList(" Ends at ", ends, ".", left, " or ") end
  end
  return assemble(head, clauses, room)
end

-- The line for an entry, fitted to target key's room. Items: callback once the link is known.
function S.Build(kind, id, key, callback)
  local room = budget(key)
  if kind == "item" then
    if U.ItemLink(id) or not U.CanLoadItem(id) then
      callback(itemLine(id, room))   -- known now, or never: a plain [name] then
    else
      U.WhenItemLoaded(id, function() callback(itemLine(id, room)) end)
    end
  elseif kind == "npc" then
    callback(npcLine(id, room))
  elseif kind == "object" then
    callback(objectLine(id, room))
  elseif kind == "quest" then
    callback(questLine(id, room))
  end
end
