-- Goals: items you want to have, per character. A goal is { kind = "item", id, count = how many in total }.
-- When bags and bank reach the count, the goal is done: it leaves the list with a line in chat.
local _, ns = ...

local R, U = ns.Recipes, ns.Util
local G = {}
ns.Goals = G

local function list()
  ns.char.goals = ns.char.goals or {}
  return ns.char.goals
end

function G.List()
  return ns.char and list() or {}
end

function G.Find(kind, id)
  for i, g in ipairs(G.List()) do
    if g.kind == kind and g.id == id then return g, i end
  end
end

-- how many you have toward a goal
function G.Have(g) return R.Have(g.id) end

function G.IsDone(g) return G.Have(g) >= (g.count or 1) end

-- Set the goal to count in total (adds it when new). Returns true when it is on the list afterwards.
function G.Set(kind, id, count)
  count = math.max(1, math.floor(count or 1))
  local g = G.Find(kind, id)
  if g then
    g.count = count
  else
    table.insert(list(), { kind = kind, id = id, count = count, added = time() })
  end
  ns.Fire("GOALS_CHANGED")
  return true
end

-- What someone asks for crafting it, per craft (copper; nil or 0: none). Counted in the Planner's totals.
function G.SetFee(kind, id, fee)
  local g = G.Find(kind, id)
  if not g then return end
  g.fee = (fee and fee > 0) and math.floor(fee) or nil
  ns.Fire("GOALS_CHANGED")
end

-- Raise the goal by count (adds it when new). For the API's AddGoal.
function G.Add(kind, id, count)
  local g = G.Find(kind, id)
  return G.Set(kind, id, (g and g.count or 0) + (count or 1))
end

function G.Remove(kind, id)
  local _, i = G.Find(kind, id)
  if i then
    table.remove(list(), i)
    ns.Fire("GOALS_CHANGED")
  end
end

function G.Clear()
  if not ns.char then return 0 end
  local n = #list()
  ns.char.goals = {}
  if n > 0 then ns.Fire("GOALS_CHANGED") end
  return n
end

-- Goals you have reached leave the list.
local function check()
  if not ns.char or not ns.char.goals then return end
  local done = {}
  for _, g in ipairs(ns.char.goals) do
    if g.kind == "item" and G.IsDone(g) then done[#done + 1] = g end
  end
  for _, g in ipairs(done) do
    G.Remove(g.kind, g.id)
    local name = U.ItemLink(g.id) or R.ItemName(g.id) or ("#" .. g.id)
    ns.Print("done: " .. name .. ((g.count or 1) > 1 and (" x" .. g.count) or "") .. " (it leaves the Planner)")
  end
end
G.Check = check

ns.Listen("LOADED", function()
  ns.On("BAG_UPDATE_DELAYED", check)
  ns.Listen("INVENTORY_CHANGED", check)
end)
