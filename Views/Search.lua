-- Left panel: search box, filter chips, results.
local _, ns = ...

local T, K, U, D, I, P = ns.Theme, ns.Kit, ns.Util, ns.Data, ns.Index, ns.Pages
local C = T.C
local V = {}
ns.SearchView = V

local FILTERS = {
  { key = "all", label = "All" },
  { key = "item", label = "Items" },
  { key = "npc", label = "NPCs" },
  { key = "object", label = "Objects" },
  { key = "quest", label = "Quests" },
}

local MOD_NAMES = { SHIFT = "Shift", ALT = "Alt", CTRL = "Ctrl" }

local function makeRow(list)
  local row = CreateFrame("Button", nil, list)
  row.bg = T.Fill(row, C.selected)
  row.bg:Hide()
  row.bar = row:CreateTexture(nil, "ARTWORK")
  row.bar:SetColorTexture(C.accent[1], C.accent[2], C.accent[3])
  row.bar:SetPoint("TOPLEFT")
  row.bar:SetPoint("BOTTOMLEFT")
  row.bar:SetWidth(2)
  row.bar:Hide()
  row.hl = T.Fill(row, C.hover, "BACKGROUND", 1)
  row.hl:Hide()
  row.icon = K.IconBox(row, 26)
  row.icon:SetPoint("LEFT", 14, 0)
  row.name = T.Text(row, "medium", 13.5, C.text)
  row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, 1)
  row.name:SetPoint("RIGHT", -8, 0)
  row.detail = T.Text(row, "regular", 11.5, { 0.49, 0.525, 0.588 })
  row.detail:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, -1)
  row.detail:SetPoint("RIGHT", -8, 0)
  row:RegisterForClicks("LeftButtonUp")
  row:SetScript("OnEnter", function(self)
    self.hl:Show()
    local it = self.item
    if it and it.kind == "item" then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(it.id)
      GameTooltip:Show()
    end
  end)
  row:SetScript("OnLeave", function(self)
    self.hl:Hide()
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  row:SetScript("OnClick", function(self)
    local it = self.item
    if not it then return end
    if IsModifiedClick("CHATLINK") and it.kind == "item" then
      local link = U.ItemLink(it.id)
      if link and U.InsertIntoChat(link) then return end
    end
    ns.UI.Open(it.kind, it.id)
  end)
  return row
end

function V.Create(parent)
  local f = CreateFrame("Frame", nil, parent)
  T.Edge(f, "RIGHT", C.line)

  local top = CreateFrame("Frame", nil, f)
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT", -1, 0)
  T.Edge(top, "BOTTOM", C.line)

  local label = T.Text(top, "medium", 11, C.dim)
  label:SetPoint("TOPLEFT", 14, -14)
  label:SetText("SEARCH EVERYTHING")

  local input = K.Input(top, "Item, NPC, object or quest")
  input:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -8)
  input:SetPoint("RIGHT", -14, 0)
  f.input = input

  local chipHolder = CreateFrame("Frame", nil, top)
  chipHolder:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -10)
  chipHolder:SetPoint("RIGHT", -14, 0)
  chipHolder:SetHeight(24)
  local chips = {}
  for _, flt in ipairs(FILTERS) do
    local chip = K.Chip(chipHolder, flt.label)
    chip.key = flt.key
    chips[#chips + 1] = chip
  end
  f.chips = chips

  local function layoutTop()
    local w = chipHolder:GetWidth()
    local h = K.FlowLayout(chips, chipHolder, w > 10 and w or nil, 6)   -- no width yet: one line
    chipHolder:SetHeight(math.max(24, h))
    top:SetHeight(14 + math.max(label:GetStringHeight(), 13) + 8 + 34 + 10 + chipHolder:GetHeight() + 14)
  end
  top:SetScript("OnSizeChanged", layoutTop)

  local status = T.Text(f, "regular", 11, C.dim)
  status:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 14, -10)
  status:SetPoint("RIGHT", -14, 0)

  local answering = CreateFrame("Button", nil, f)
  answering:SetHeight(16)
  answering:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -4)
  answering:SetPoint("RIGHT", -14, 0)
  answering.text = T.Text(answering, "medium", 11.5, C.accent)
  answering.text:SetPoint("LEFT")
  answering:SetScript("OnClick", function() f:SetAnswering(nil) end)
  answering:Hide()

  local tip = T.Text(f, "regular", 11.5, C.dim)
  local foot = CreateFrame("Frame", nil, f)
  foot:SetPoint("BOTTOMLEFT")
  foot:SetPoint("BOTTOMRIGHT", -1, 0)
  foot:SetHeight(40)
  T.Edge(foot, "TOP", C.line)
  tip:SetParent(foot)
  tip:SetPoint("LEFT", 14, 0)
  tip:SetPoint("RIGHT", -14, 0)

  local list = K.List(f, 46, makeRow, function(row, it)
    local selected = ns.UI.Window() and ns.UI.Window().detail:IsCurrent(it.kind, it.id)
    row.bg:SetShown(selected)
    row.bar:SetShown(selected)
    local name = D.Name(it.kind, it.id) or ("#" .. it.id)
    row.name:SetText(name)
    if it.kind == "item" then
      local q = U.ItemQuality(it.id)
      row.name:SetTextColor(T.C.text[1], T.C.text[2], T.C.text[3])
      if q then
        local hex = U.QualityHex(q)
        row.name:SetText(U.Color(hex, name))
        row.icon:SetItem(it.id, hex)
      else
        row.icon:SetItem(it.id)
        U.WhenItemLoaded(it.id, function() f:QueueRefresh() end)
      end
      row.detail:SetText(P.ResultDetail("item", it.id))
    else
      local detail, shapeData = P.ResultDetail(it.kind, it.id)
      row.detail:SetText(detail)
      row.icon:SetShape(K.ShapeFor(it.kind, shapeData))
      T.SetColor(row.name, it.kind == "quest" and C.accentHi or C.text)
    end
  end)
  list:SetPoint("TOPLEFT", status, "BOTTOMLEFT", -14, -8)
  list:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", 0, 0)
  f.list = list

  ---------------------------------------------------------------------------------------------------------------
  local filter = (ns.char and ns.char.lastFilter) or "all"
  local query = ""
  local counts

  local function paintChips()
    for _, chip in ipairs(chips) do
      chip:SetActive(chip.key == filter)
      chip:SetCount(counts and query ~= "" and counts[chip.key] or nil)
    end
    layoutTop()
  end

  local function setStatus(n)
    if not D.ready then status:SetText("QuestieDB is missing.") return end
    local bits = {}
    if not I.ready then bits[#bits + 1] = ("Indexing %d%%"):format(math.floor((I.progress or 0) * 100)) end
    if query ~= "" then
      if n then bits[#bits + 1] = (n == 1 and "1 result" or (n .. " results")) end
    elseif I.ready then
      bits[#bits + 1] = "Type a name, or #id"
    end
    status:SetText(table.concat(bits, " · "))
  end

  local function run(keepOffset)
    local results
    results, counts = I.Search(query, filter)
    list:SetData(results, keepOffset)
    local total = counts[filter] or 0
    setStatus(total > #results and (#results .. " of " .. total) or #results)
    paintChips()
  end
  f.Run = run

  input.onChange = function(text)
    query = text or ""
    if ns.char then ns.char.lastQuery = query end
    run(false)
  end
  input.onEnter = function()
    local first = list.data[1]
    if first then ns.UI.Open(first.kind, first.id) end
  end

  for _, chip in ipairs(chips) do
    chip:SetScript("OnClick", function(self)
      filter = self.key
      if ns.char then ns.char.lastFilter = filter end
      run(false)
    end)
  end

  local pending = false
  function f:QueueRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0, function()
      pending = false
      list:Refresh()
    end)
  end

  ns.Listen("INDEX_PROGRESS", function()
    if not f:IsVisible() then return end
    if query ~= "" then run(true) else setStatus() end
  end)
  ns.Listen("INDEX_READY", function()
    if query ~= "" then run(true) else setStatus() end
  end)
  ns.Listen("PAGE_CHANGED", function() if f:IsVisible() then list:Refresh() end end)
  ns.Listen("RELAYOUT", function()
    layoutTop()
    list:Refresh()
  end)

  function f:SetQuery(text)
    text = text or ""
    if input:GetText() ~= text then
      input:SetText(text)   -- fires onChange, which searches
    else
      query = text
      run(false)
    end
  end
  function f:Focus() input:Focus() end

  function f:SetAnswering(name)
    ns.Share.answerTo = name
    if name then
      answering.text:SetText("Answering " .. name .. "  ·  Share whispers them  (click to stop)")
      answering:Show()
      list:SetPoint("TOPLEFT", answering, "BOTTOMLEFT", -14, -8)
    else
      answering:Hide()
      list:SetPoint("TOPLEFT", status, "BOTTOMLEFT", -14, -8)
    end
  end

  function f:OnWindowShown()
    local mod = MOD_NAMES[ns.db.openModifier]
    tip:SetText(mod and ("Tip: " .. mod .. "-click an item link in chat to open it here.")
      or "Tip: /db mod shift turns on opening chat links here.")
    if query == "" and ns.char and ns.char.lastQuery and ns.char.lastQuery ~= "" then
      self:SetQuery(ns.char.lastQuery)
    else
      run(true)
    end
  end

  layoutTop()
  return f
end
