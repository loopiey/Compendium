-- The goal tracker on screen: a small icon, then one line per goal (have / want). Crafted goals list the reagents
-- you still lack under them. A goal you reach leaves the list. Drag the title to move it; click a line to open
-- it in the window; right-click a goal to remove it. Built only when there is a goal.
local _, ns = ...

local T, K, U, R, G = ns.Theme, ns.Kit, ns.Util, ns.Recipes, ns.Goals
local C = T.C

local WIDTH, LINE_H, MAX_REAGENTS = 240, 18, 4
local tracker

local function settings()
  ns.db.tracker = ns.db.tracker or {}
  return ns.db.tracker
end

local function makeLine(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(LINE_H)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(14, 14)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.name = T.Text(b, "medium", 12, C.text)
  b.count = T.Text(b, "mono", 11.5, C.num)
  b.count:SetJustifyH("RIGHT")
  b.count:SetPoint("RIGHT", -8, 0)
  b.name:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
  b.hl = T.Fill(b, C.hover)
  b.hl:Hide()
  b:SetScript("OnEnter", function(self)
    self.hl:Show()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:AddLine(self.isGoal and "Click: open  ·  Right-click: remove goal" or "Click: open", 0.6, 0.64, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    self.hl:Hide()
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      if self.isGoal then G.Remove("item", self.itemID) end
      return
    end
    if IsModifiedClick("CHATLINK") then
      local link = U.ItemLink(self.itemID)
      if link and U.InsertIntoChat(link) then return end
    end
    ns.UI.Open("item", self.itemID)
  end)
  return b
end

local function build()
  local f = CreateFrame("Frame", ns.NAME .. "Tracker", UIParent)
  f:SetSize(WIDTH, 30)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(false)
  local bg = T.Fill(f, { C.page[1], C.page[2], C.page[3], 0.82 })
  f.edges = T.Border(f, { C.border[1], C.border[2], C.border[3], 0.9 })
  f.bg = bg

  local head = CreateFrame("Button", nil, f)
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(24)
  head:RegisterForDrag("LeftButton")
  head:RegisterForClicks("LeftButtonUp")
  local icon = head:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("LEFT", 6, 0)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local title = T.Text(head, "semibold", 12, C.accent)
  title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  title:SetText("Goals")
  local count = T.Text(head, "mono", 11, C.dim)
  count:SetPoint("LEFT", title, "RIGHT", 6, 0)
  local fold = K.Glyph(head, "down", 10, C.muted)
  fold:SetPoint("RIGHT", -8, 0)
  local unfold = K.Glyph(head, "right", 10, C.muted)
  unfold:SetPoint("RIGHT", -8, 0)
  head:SetScript("OnDragStart", function() f:StartMoving() end)
  head:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    local s = settings()
    local point, _, rel, x, y = f:GetPoint(1)
    s.point, s.rel, s.x, s.y = point, rel, x, y
  end)
  head:SetScript("OnClick", function()
    local s = settings()
    s.collapsed = not s.collapsed
    f:Refresh()
  end)
  head:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.NAME .. " goals", 1, 1, 1)
    GameTooltip:AddLine("Click: fold  ·  Drag: move", 0.6, 0.64, 0.7)
    GameTooltip:AddLine("Add goals with Add goal on an item's page.", 0.6, 0.64, 0.7, true)
    GameTooltip:Show()
  end)
  head:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)

  local s = settings()
  if s.point then
    f:SetPoint(s.point, UIParent, s.rel or s.point, s.x or 0, s.y or 0)
  else
    f:SetPoint("RIGHT", UIParent, "RIGHT", -60, 120)
  end

  local lines = {}
  local function line(i)
    local b = lines[i]
    if not b then
      b = makeLine(f)
      b:SetPoint("TOPLEFT", 0, -24 - (i - 1) * LINE_H)
      b:SetPoint("RIGHT", f, "RIGHT", 0, 0)
      lines[i] = b
    end
    return b
  end

  local function fill(b, itemID, have, want, depth, isGoal)
    b.itemID, b.isGoal = itemID, isGoal
    local indent = 8 + depth * 14
    b.icon:ClearAllPoints()
    b.icon:SetPoint("LEFT", indent, 0)
    b.icon:SetSize(depth == 0 and 14 or 12, depth == 0 and 14 or 12)
    b.icon:SetTexture(U.ItemIcon(itemID))
    b.name:ClearAllPoints()
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.name:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
    local name = R.ItemName(itemID) or ("#" .. itemID)
    local q = U.ItemQuality(itemID)
    if depth == 0 then
      b.name:SetFontObject(T.Font("medium", 12))
      b.name:SetText(q and U.Color(U.QualityHex(q), name) or name)
      if not q then U.WhenItemLoaded(itemID, function() f:Refresh() end) end
    else
      b.name:SetFontObject(T.Font("regular", 11.5))
      b.name:SetText(U.Color(C.muted.hex, name))
    end
    b.count:SetText(("%d/%d"):format(math.min(have, want), want))
    T.SetColor(b.count, have >= want and C.green or (have > 0 and C.num or C.dim))
    b:Show()
  end

  function f:Refresh()
    local goals = G.List()
    if #goals == 0 then self:Hide() return end
    local st = settings()
    if st.hidden then self:Hide() return end
    count:SetText(#goals)
    fold:SetShown(not st.collapsed)
    unfold:SetShown(st.collapsed)
    local n = 0
    if not st.collapsed then
      for _, g in ipairs(goals) do
        if g.kind == "item" then
          n = n + 1
          fill(line(n), g.id, G.Have(g), g.count or 1, 0, true)
          -- crafted: what you still lack for it, biggest gaps first
          if R.For(g.id) then
            local _, totals = R.Tree(g.id, math.max((g.count or 1) - G.Have(g), 1))
            local short = {}
            for item, t in pairs(totals) do if t.lack > 0 then short[#short + 1] = { item = item, t = t } end end
            table.sort(short, function(a, b) return a.t.lack > b.t.lack end)
            for k = 1, math.min(#short, MAX_REAGENTS) do
              n = n + 1
              fill(line(n), short[k].item, short[k].t.have, short[k].t.need, 1, false)
            end
          end
        end
      end
    end
    for i = n + 1, #lines do lines[i]:Hide() end
    self:SetHeight(24 + n * LINE_H + (n > 0 and 4 or 0))
    self:Show()
  end

  return f
end

local function refresh()
  if not ns.char or ns.disabled then return end
  if #G.List() == 0 and not tracker then return end
  tracker = tracker or build()
  tracker:Refresh()
end

ns.Listen("LOADED", function()
  ns.On("PLAYER_ENTERING_WORLD", refresh)
  ns.On("BAG_UPDATE_DELAYED", refresh)
end)
ns.Listen("GOALS_CHANGED", refresh)

-- /db goals show|hide
function ns.SetTrackerShown(shown)
  settings().hidden = not shown
  refresh()
  if tracker and not shown then tracker:Hide() end
end

---------------------------------------------------------------------------------------------------------------------
-- "Add goal" popup: how many to have in total
---------------------------------------------------------------------------------------------------------------------
local GP = {}
ns.GoalPopup = GP
local pop

local function buildPopup(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetFrameStrata("DIALOG")
  p:SetSize(280, 134)
  p:EnableMouse(true)
  T.Fill(p, C.header)
  T.Border(p, C.iconEdge, "OVERLAY")
  local title = T.Text(p, "medium", 11, C.dim)
  title:SetPoint("TOPLEFT", 14, -14)
  title:SetText("ADD GOAL")
  local close = K.IconButton(p, "close", 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() p:Hide() end)
  local label = T.Text(p, "regular", 12.5, C.text)
  label:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
  label:SetText("Have in total")
  local box = CreateFrame("EditBox", nil, p)
  box:SetSize(64, 26)
  box:SetPoint("LEFT", label, "RIGHT", 10, 0)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(5)
  box:SetJustifyH("CENTER")
  box:SetFontObject(T.Font("mono", 13))
  box:SetTextColor(C.text[1], C.text[2], C.text[3])
  T.Fill(box, C.input)
  box.edges = T.Border(box, C.chip)
  box:SetScript("OnEditFocusGained", function(self) T.SetBorder(self.edges, C.accent); self:HighlightText() end)
  box:SetScript("OnEditFocusLost", function(self) T.SetBorder(self.edges, C.chip) end)
  box:SetScript("OnEscapePressed", function() p:Hide() end)
  local hint = T.Text(p, "regular", 11.5, C.sub)
  hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -14)
  hint:SetPoint("RIGHT", -14, 0)
  hint:SetWordWrap(true)
  hint:SetJustifyV("TOP")
  hint:SetHeight(30)
  local add = K.Button(p, "Add", "primary")
  add:SetPoint("BOTTOMRIGHT", -14, 12)
  p.box, p.hint, p.add = box, hint, add

  local function commit()
    local n = tonumber(box:GetText() or "")
    if not n or n < 1 then return end
    local have = R.Have(p.itemID)
    if have >= n then
      hint:SetText(U.Color(C.accent.hex, ("You already have %d."):format(have)))
      return
    end
    G.Set("item", p.itemID, n)
    p:Hide()
  end
  add:SetScript("OnClick", commit)
  box:SetScript("OnEnterPressed", commit)
  p:Hide()
  return p
end

function GP.Toggle(anchor, itemID)
  pop = pop or buildPopup(ns.UI.Window())
  if pop:IsShown() and pop.itemID == itemID then pop:Hide() return end
  pop.itemID = itemID
  local have = R.Have(itemID)
  local g = G.Find("item", itemID)
  pop.box:SetText(tostring(g and g.count or (have + 1)))
  pop.hint:SetText(("You have %d now. The goal leaves your list when you reach it."):format(have))
  pop.add:SetLabel(g and "Update" or "Add")
  pop:ClearAllPoints()
  pop:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
  pop:Show()
  pop.box:SetFocus()
end

function GP.Hide() if pop then pop:Hide() end end
