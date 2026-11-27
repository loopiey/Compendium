-- Right panel: the page of one item, NPC, object or quest. Rows are clickable all the way down; Back returns.
local _, ns = ...

local T, K, U, D, I, P = ns.Theme, ns.Kit, ns.Util, ns.Data, ns.Index, ns.Pages
local C = T.C
local V = {}
ns.DetailView = V

local ROW_H = 28

---------------------------------------------------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------------------------------------------------
local ENTRY_COLUMNS = {
  { key = "icon", width = 22, frame = "iconBox" },
  { key = "name", flex = 1.3, style = "medium", size = 13 },
  { key = "detail", flex = 1.2, size = 12, color = C.sub },
  { key = "tag", width = 76, frame = "tagBox" },
  { key = "num", width = 64, style = "mono", size = 12, color = C.num, justify = "RIGHT" },
}

local function makeRow(list)
  local row = CreateFrame("Button", nil, list)
  row.line = T.Edge(row, "BOTTOM", C.rowLine)
  row.hl = T.Fill(row, C.hover)
  row.hl:Hide()

  -- entry parts
  row.iconBox = K.IconBox(row, 22)
  row.tagBox = K.Tag(row)
  K.Columns(row, ENTRY_COLUMNS, 10, 20, 12)

  -- section and note parts
  row.title = T.Text(row, "medium", 11, C.dim)
  row.title:SetPoint("BOTTOMLEFT", 20, 6)
  row.count = T.Text(row, "mono", 11, C.dim)
  row.count:SetPoint("LEFT", row.title, "RIGHT", 6, 0)
  row.hint = T.Text(row, "regular", 11.5, C.dim)
  row.hint:SetPoint("LEFT", row.count, "RIGHT", 10, 0)
  row.note = T.Text(row, "regular", 12.5, C.muted)
  row.note:SetPoint("LEFT", 20, 0)
  row.note:SetPoint("RIGHT", -12, 0)

  row:RegisterForClicks("LeftButtonUp")
  row:SetScript("OnEnter", function(self)
    local it = self.item
    if not it or it.type ~= "entry" then return end
    if it.kind ~= "zone" then self.hl:Show() end
    if it.kind == "item" then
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
    if not it or it.type ~= "entry" or it.kind == "zone" then return end
    if it.kind == "item" and IsModifiedClick("CHATLINK") then
      local link = U.ItemLink(it.id)
      if link and U.InsertIntoChat(link) then return end
    end
    ns.UI.Open(it.kind, it.id)
  end)
  return row
end

local function showParts(row, entry, section, note)
  for _, key in ipairs({ "name", "detail", "num" }) do row.cols[key]:SetShown(entry) end
  row.iconBox:SetShown(entry)
  if not entry then row.tagBox:Hide() end
  row.title:SetShown(section)
  row.count:SetShown(section)
  row.hint:SetShown(section)
  row.note:SetShown(note)
end

local function updateRow(row, it, view)
  row.hl:Hide()
  if it.type == "section" then
    showParts(row, false, true, false)
    row.line:Show()
    row.title:SetText(it.text:upper())
    row.count:SetText(it.count and tostring(it.count) or "")
    row.hint:SetText(it.hint or "")
  elseif it.type == "note" then
    showParts(row, false, false, true)
    row.line:Hide()
    row.note:SetText(it.text)
  elseif it.type == "spacer" then
    showParts(row, false, false, false)
    row.line:Hide()
  else
    showParts(row, true, false, false)
    row.line:Show()
    local name = it.name
    if it.kind == "item" then
      local q = U.ItemQuality(it.id)
      local hex = q and U.QualityHex(q)
      row.iconBox:SetItem(it.id, hex)
      row.cols.name:SetText(hex and U.Color(hex, name) or name)
      T.SetColor(row.cols.name, C.text)
      if not q then U.WhenItemLoaded(it.id, function() view:QueueRefresh() end) end
    elseif it.kind == "zone" then
      row.iconBox:SetShape("square", C.iconEdge)
      row.cols.name:SetText(name)
      T.SetColor(row.cols.name, C.muted)
    else
      row.iconBox:SetShape(K.ShapeFor(it.kind, it.shapeData))
      row.cols.name:SetText(name)
      T.SetColor(row.cols.name, it.kind == "quest" and C.accentHi or C.text)
    end
    row.cols.detail:SetText(it.detail or "")
    row.cols.num:SetText(it.num or "")
    row.tagBox:Set(it.tag, it.tag == "Vendor" or it.tag == "Drop")
  end
end

---------------------------------------------------------------------------------------------------------------------
-- Long notes split into several rows so nothing is cut off
---------------------------------------------------------------------------------------------------------------------
local measure
local function wrap(text, width)
  if not measure then
    measure = UIParent:CreateFontString(nil, "BACKGROUND")
    measure:SetFontObject(T.Font("regular", 12.5))
    measure:Hide()
  end
  local lines, cur = {}, ""
  for word in text:gmatch("%S+") do
    local try = cur == "" and word or (cur .. " " .. word)
    measure:SetText(try)
    if cur ~= "" and measure:GetUnboundedStringWidth() > width then
      lines[#lines + 1] = cur
      cur = word
    else
      cur = try
    end
  end
  if cur ~= "" then lines[#lines + 1] = cur end
  return lines
end

local function expandNotes(rows, width)
  local out = {}
  for _, r in ipairs(rows) do
    if r.type == "note" and r.text then
      for _, line in ipairs(wrap(r.text, width)) do out[#out + 1] = { type = "note", text = line } end
    else
      out[#out + 1] = r
    end
  end
  return out
end

---------------------------------------------------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------------------------------------------------
function V.Create(parent)
  local f = CreateFrame("Frame", nil, parent)

  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(82)
  T.Edge(head, "BOTTOM", C.line)

  local back = K.IconButton(head, "back", 28)
  back:SetPoint("LEFT", 16, 0)
  back.tooltip = "Back"

  local icon = K.IconBox(head, 46)
  icon:SetPoint("LEFT", back, "RIGHT", 12, 0)

  local share = K.Button(head, "Share in chat", "default")
  share:SetPoint("RIGHT", -20, 0)
  share.tooltip = "Put a ready answer in your chat box. You press Enter to send it."

  local title = T.Text(head, "semibold", 19, C.text)
  title:SetPoint("BOTTOMLEFT", icon, "RIGHT", 14, 2)
  title:SetPoint("RIGHT", share, "LEFT", -16, 0)
  local subtitle = T.Text(head, "regular", 12.5, C.sub)
  subtitle:SetPoint("TOPLEFT", icon, "RIGHT", 14, -4)
  subtitle:SetPoint("RIGHT", share, "LEFT", -16, 0)

  local foot = CreateFrame("Frame", nil, f)
  foot:SetPoint("BOTTOMLEFT")
  foot:SetPoint("BOTTOMRIGHT")
  foot:SetHeight(40)
  T.Edge(foot, "TOP", C.line)
  local footText = T.Text(foot, "regular", 11.5, C.dim)
  footText:SetPoint("LEFT", 20, 0)
  footText:SetPoint("RIGHT", -20, 0)

  local list
  list = K.List(f, ROW_H, makeRow, function(row, it) updateRow(row, it, f) end)
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
  list:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", 0, 2)

  local empty = CreateFrame("Frame", nil, f)
  empty:SetAllPoints(list)
  local emptyTitle = T.Text(empty, "semibold", 16, C.text)
  emptyTitle:SetPoint("CENTER", 0, 30)
  emptyTitle:SetText("Find anything without leaving the game")
  local emptyText = T.Text(empty, "regular", 12.5, C.sub)
  emptyText:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -10)
  emptyText:SetWidth(440)
  emptyText:SetWordWrap(true)
  emptyText:SetJustifyH("CENTER")
  emptyText:SetText("Search for an item, NPC, object or quest on the left. Pages show who drops it, which object "
    .. "holds it, who sells it and which quest gives it. Click any row to keep going.")

  local history = {}
  local page

  local function paintHeader()
    if not page then
      head:Hide()
      empty:Show()
      return
    end
    head:Show()
    empty:Hide()
    title:SetText(U.Color(page.titleHex or "e6e8ec", page.title))
    subtitle:SetText(page.subtitle or "")
    if page.kind == "item" then
      icon:SetItem(page.id, page.qualityKnown and page.titleHex or nil)
    else
      icon:SetShape(K.ShapeFor(page.shape.kind, page.shape.data))
    end
    back:SetEnabled(#history > 0)
  end

  local function render(keepOffset)
    paintHeader()
    if not page then list:SetData({}) return end
    local width = math.max(200, list:GetWidth() - 44)
    list:SetData(expandNotes(page.rows, width), keepOffset)
  end

  -- reloaded: this call is the follow-up once data arrived; it never waits again
  local function load(kind, id, keepOffset, reloaded)
    page = P.Build(kind, id)
    if not page then
      page = { kind = kind, id = id, title = "Not found", titleHex = "e6e8ec", subtitle = kind .. " #" .. id,
        rows = { { type = "note", text = "QuestieDB has nothing under this ID." } }, shape = { kind = kind } }
      if kind == "item" then page.shape = nil end
    end
    render(keepOffset)
    ns.Fire("PAGE_CHANGED", kind, id)

    if reloaded then return end
    if page.kind == "item" and not page.qualityKnown then
      U.WhenItemLoaded(id, function()
        if page and page.kind == "item" and page.id == id then load(kind, id, true, true) end
      end)
    end
    if page.pending then
      I.WithReverse(function()
        if page and page.kind == kind and page.id == id then load(kind, id, true, true) end
      end)
    end
  end

  -- push: remember the current page so Back returns to it
  function f:ShowPage(kind, id, push)
    if page and page.kind == kind and page.id == id then return end
    if push and page then
      history[#history + 1] = { kind = page.kind, id = page.id, offset = list.offset }
      if #history > 50 then table.remove(history, 1) end
    end
    if ns.SharePopup then ns.SharePopup.Hide() end
    load(kind, id, false)
  end

  function f:IsCurrent(kind, id) return page ~= nil and page.kind == kind and page.id == id end

  back:SetScript("OnClick", function()
    local prev = table.remove(history)
    if not prev then return end
    load(prev.kind, prev.id, false)
    list:SetOffset(prev.offset or 0)
  end)

  share:SetScript("OnClick", function(self)
    if page then ns.SharePopup.Toggle(self, page.kind, page.id) end
  end)

  local pending = false
  function f:QueueRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0, function()
      pending = false
      list:Refresh()
    end)
  end

  f:SetScript("OnSizeChanged", function()
    if page then render(true) end
  end)

  footText:SetText("Sources: QuestieDB " .. (D.questieVersion or "") .. "  ·  Shift-click an item row to link it in chat")
  paintHeader()
  return f
end
