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

-- whisper target picked by "Answer with TOF", else the last player who whispered you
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

-- What the message may use once a channel prefix is in front of it: visible and raw bytes.
local function budget(key)
  local p = #(prefixFor(key or "SAY") or "")
  local vis, raw = U.ChatLimits()
  return { vis = vis - p, raw = raw - p }
end

local function fits(room, s)
  return #s <= room.raw and U.VisibleLen(s) <= room.vis
end

-- bytes still free after text, for plain words (where visible and raw are the same)
local function left(room, text)
  return math.min(room.vis - U.VisibleLen(text), room.raw - #text)
end

-- Put one line in the chat box for target key. When a chat box is already open (and no target asked),
-- the line goes in at the cursor instead.
local function put(text, key)
  if not key then
    if U.ActiveChatBox() and U.InsertIntoChat(text) then return end
    U.OpenChat(text)
    return
  end
  local prefix = prefixFor(key)
  if not prefix then return end
  U.OpenChat(prefix .. text)
end

local MAX_LINES = 3

-- Lines still to go: after the player sends line i (exactly that text), line i + 1 opens. Esc cancels the
-- rest, since nothing is sent then.
local pending

-- Put lines (a string or a list of up to 3) in the chat box, one after the other as the player sends them.
function S.Send(lines, key)
  if type(lines) == "string" then lines = { lines } end
  if not lines or not lines[1] or lines[1] == "" then return end
  pending = (#lines > 1) and { lines = lines, i = 1, key = key } or nil
  put(lines[1], key)
end

local function onSent(msg)
  if not pending or type(msg) ~= "string" or not U.Readable(msg) then return end
  if msg ~= pending.lines[pending.i] then return end
  pending.i = pending.i + 1
  local nextLine, key = pending.lines[pending.i], pending.key
  if pending.i >= #pending.lines then pending = nil end
  if nextLine then
    -- the chat box closes after this send: open the next line once it has
    C_Timer.After(0, function() put(nextLine, key) end)
  end
end

ns.Listen("LOADED", function()
  if C_ChatInfo and C_ChatInfo.SendChatMessage then
    hooksecurefunc(C_ChatInfo, "SendChatMessage", onSent)
  elseif SendChatMessage then
    hooksecurefunc("SendChatMessage", onSent)
  end
end)

---------------------------------------------------------------------------------------------------------------------
-- Building lines
---------------------------------------------------------------------------------------------------------------------
local function itemRef(id)
  return U.ItemLink(id) or ("[" .. (ns.Recipes.ItemName(id) or ("#" .. id)) .. "]")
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
    local free = left(room, text)
    if free <= 8 then break end
    local s = clause(free)
    if s and fits(room, text .. s) then text = text .. s end
  end
  return text
end

-- Pack parts (each " 2 [link],") after head over up to MAX_LINES lines, every one with real links; later lines
-- start with "...". What doesn't fit the last line falls back to plain[i], then stops; tail goes last if it fits.
-- Returns the lines and how many parts made it.
local function pack(head, parts, plain, tail, room)
  local lines, cur, used = {}, head, 0
  for i = 1, #parts do
    local part = parts[i]
    if fits(room, cur .. part) then
      cur = cur .. part
    elseif #lines < MAX_LINES - 1 then
      lines[#lines + 1] = cur          -- this line is full: the part starts the next one
      cur = "..." .. part
    elseif plain and fits(room, cur .. plain[i]) then
      cur = cur .. plain[i]            -- last line: a plain name still fits
    else
      break
    end
    used = i
  end
  if tail and tail ~= "" and fits(room, cur .. tail) then cur = cur .. tail end
  lines[#lines + 1] = cur
  return lines, used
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

-- The recipe to share, or nil when an essence's only recipe is a transmute: that shares where it drops.
-- (A bar still shares its smelting: one ore per bar is the useful answer.)
local function shareRecipe(id)
  local R = ns.Recipes
  if R.CraftIsSecondary(id) and not R.Gather(id) then return nil end
  return R.Pick(id)
end

local function itemLine(id, room)
  local info = D.Item(id)
  local clauses = {}
  local rid = shareRecipe(id)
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
  if rid then
    -- crafted: the recipe first, "[Item] Tailoring 295: 12 [A], 8 [B]", real links while they fit
    local rec = ns.Recipes.Get(rid)
    local skill = (ns.Recipes.SkillName(rec.skill) or "Crafted") .. (rec.rank and (" " .. rec.rank) or "")
    local head = itemRef(id) .. " " .. skill .. ":"
    local parts, plain = {}, {}
    local n = #rec.reagents
    for i, r in ipairs(rec.reagents) do
      local comma = i < n and "," or ""
      parts[i] = " " .. r[2] .. " " .. itemRef(r[1]) .. comma
      plain[i] = " " .. r[2] .. " [" .. (ns.Recipes.ItemName(r[1]) or r[1]) .. "]" .. comma
    end
    local makes = rec.out[2] > 1 and (" (makes %d)"):format(rec.out[2]) or ""
    local all = table.concat(parts)
    -- a crafted item is answered by its reagents; drops and quests would only cost another line.
    -- One line when it fits: with every link, else without the link on the item itself (they know what they
    -- asked about), so the reagents keep theirs.
    if fits(room, head .. all .. makes) then return { head .. all .. makes } end
    local plainHead = (ns.Recipes.ItemName(id) or ("#" .. id)) .. " (" .. skill .. "):"
    if fits(room, plainHead .. all .. makes) then return { plainHead .. all .. makes } end
    -- too long for one line: the reagents go over a few lines, with real links
    return (pack(head, parts, plain, makes, room))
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
  local zones = D.SpawnZones(D.Get("npc", id, "spawns"), id)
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
  local zones = D.SpawnZones(D.Get("object", id, "spawns"), id, "object")
  local parts = {}
  for _, z in ipairs(zones) do
    if z.name then parts[#parts + 1] = z.name .. (z.count > 1 and (" (" .. z.count .. ")") or "") end
  end
  return assemble(name, { function(left) return U.FitList(": ", parts, ".", left) end }, room)
end

local function whereText(kind, id)
  local name = D.Name(kind, id)
  if not name then return nil end
  local zones = D.SpawnZones(D.Get(kind, id, "spawns"), id, kind)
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

-- The Planner's shopping list: what is still open to buy, farm or get from a vendor. "Still need: 9 [A], 2 [B]"
local function planLines(room)
  local PL = ns.Planner
  local open = PL.Open(PL.Build(), { "buy", "farm", "vendor" })
  if #open == 0 then return { "Shopping list: nothing left to get." } end
  local head = "Still need:"
  local parts, plain = {}, {}
  for i, r in ipairs(open) do
    local comma = i < #open and "," or ""
    parts[i] = " " .. r.lack .. " " .. itemRef(r.item) .. comma
    plain[i] = " " .. r.lack .. " [" .. (ns.Recipes.ItemName(r.item) or r.item) .. "]" .. comma
  end
  local lines, used = pack(head, parts, plain, nil, room)
  if used < #open then
    local more = (" +%d more"):format(#open - used)
    if fits(room, lines[#lines] .. more) then lines[#lines] = lines[#lines] .. more end
  end
  return lines
end

-- every item link the shopping list will use
local function planItems()
  local PL = ns.Planner
  local ids = {}
  for _, r in ipairs(PL.Open(PL.Build(), { "buy", "farm", "vendor" })) do ids[#ids + 1] = r.item end
  return ids
end

local function asLines(x)
  if type(x) == "string" then return { x } end
  return x
end

-- The lines for an entry (a list, usually one), each fitted to target key's room. Items: callback once the
-- links are known.
function S.Build(kind, id, key, callback)
  local room = budget(key)
  local cb = callback
  callback = function(x) cb(asLines(x)) end
  -- items: wait for every link the client can give, then build
  local function withLinks(ids, make)
    local waiting = 0
    for _, it in ipairs(ids) do
      if not U.ItemLink(it) and U.CanLoadItem(it) then waiting = waiting + 1 end
    end
    if waiting == 0 then callback(make()) return end
    local done = false
    for _, it in ipairs(ids) do
      if not U.ItemLink(it) and U.CanLoadItem(it) then
        U.WhenItemLoaded(it, function()
          waiting = waiting - 1
          if waiting == 0 and not done then done = true; callback(make()) end
        end)
      end
    end
  end
  if kind == "item" then
    -- the item and, when crafted, its reagents
    local ids = { id }
    local rid = shareRecipe(id)
    if rid then for _, r in ipairs(ns.Recipes.Get(rid).reagents) do ids[#ids + 1] = r[1] end end
    withLinks(ids, function() return itemLine(id, room) end)
  elseif kind == "plan" then
    withLinks(planItems(), function() return planLines(room) end)
  elseif kind == "npc" then
    callback(npcLine(id, room))
  elseif kind == "object" then
    callback(objectLine(id, room))
  elseif kind == "quest" then
    callback(questLine(id, room))
  end
end
