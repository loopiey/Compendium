-- The bell on your screen: a round button beside the minimap that counts the notifications (a red number on its
-- edge) and opens the Notifications tab. Drag to move unless locked (Settings). Also the reagent popup: how many to
-- keep with you, and below how many to be told.
local _, ns = ...

local T, K, U = ns.Theme, ns.Kit, ns.Util
local C = T.C

local B = {}
ns.Bell = B

local SIZE, BADGE = 34, 16
local MASK_ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local ICONS = ns.PATH .. "Media\\Icons\\"
local BELL_ICON = "Interface\\Icons\\INV_Misc_Bell_01"
local BELL_LIT = { 1, 0.78, 0.35 }   -- the grey bell tinted gold when there is something

local bell

local function settings()
  ns.db.bell = ns.db.bell or {}
  return ns.db.bell
end

function B.Shown() return not settings().hidden end
function B.Locked() return settings().locked == true end

-- a round patch of color (the vendor pins' disk on the map)
local function disk(parent, size, color, layer, sub)
  local t = parent:CreateTexture(nil, layer, nil, sub or 0)
  t:SetSize(size, size)
  t:SetPoint("CENTER")
  t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
  local m = parent:CreateMaskTexture()
  m:SetTexture(MASK_ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  m:SetAllPoints(t)
  t:AddMaskTexture(m)
  return t
end

-- where it was left, else just left of the minimap
local function place(f)
  local s = settings()
  f:ClearAllPoints()
  if s.left and s.top then
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.left, s.top)
  elseif Minimap then
    f:SetPoint("TOPRIGHT", Minimap, "TOPLEFT", -10, 0)
  else
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -20)
  end
end

local function tooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetText("Notifications", 1, 1, 1)
  local list = ns.Notify.List()
  if #list == 0 then GameTooltip:AddLine("Nothing now.", 0.6, 0.64, 0.7) end
  for i = 1, math.min(#list, 8) do GameTooltip:AddLine(list[i].text, 0.85, 0.87, 0.9, true) end
  if #list > 8 then GameTooltip:AddLine(("+%d more"):format(#list - 8), 0.6, 0.64, 0.7) end
  GameTooltip:AddLine(B.Locked() and "Click: open  ·  Locked (Settings)" or "Click: open  ·  Drag: move", 0.6, 0.64, 0.7)
  GameTooltip:Show()
end

local function build()
  local f = CreateFrame("Button", ns.KEY .. "Bell", UIParent)
  f:SetSize(SIZE, SIZE)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:RegisterForClicks("LeftButtonUp")
  f:RegisterForDrag("LeftButton")

  f.disk = disk(f, SIZE, { 0.07, 0.08, 0.1, 0.92 }, "BACKGROUND")
  f.ring = f:CreateTexture(nil, "BORDER")
  f.ring:SetAllPoints()
  f.ring:SetTexture(ICONS .. "ring")
  f.ring:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(SIZE - 6, SIZE - 6)
  f.icon:SetPoint("CENTER", 0, 0)
  f.icon:SetTexture(BELL_ICON)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local im = f:CreateMaskTexture()
  im:SetTexture(MASK_ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  im:SetAllPoints(f.icon)
  f.icon:AddMaskTexture(im)

  -- the count: a red disk on the edge, with a dark rim so it reads on any background
  local badge = CreateFrame("Frame", nil, f)
  badge:SetSize(BADGE + 2, BADGE + 2)
  badge:SetPoint("CENTER", f, "TOPRIGHT", -5, -5)
  badge:SetFrameLevel(f:GetFrameLevel() + 2)
  badge.rim = disk(badge, BADGE + 2, { 0.07, 0.08, 0.1, 1 }, "BACKGROUND")
  badge.dot = disk(badge, BADGE, { 0.86, 0.24, 0.2, 1 }, "BORDER")
  badge.text = T.Text(badge, "semibold", 10, { 1, 1, 1 })
  badge.text:SetPoint("CENTER", 0, 0)
  f.badge = badge

  f:SetScript("OnClick", function()
    local win = ns.UI.Window()
    if win and win:IsShown() and win.tabs.selected == "notifs" then win:Hide() return end
    ns.UI.ShowNotifications()
  end)
  f:SetScript("OnDragStart", function(self) if not B.Locked() then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left, top = self:GetLeft(), self:GetTop()
    if left and top then
      local s = settings()
      s.left, s.top = left, top
      self:ClearAllPoints()
      self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
  end)
  f:SetScript("OnEnter", function(self)
    self.ring:SetVertexColor(C.accentHi[1], C.accentHi[2], C.accentHi[3])
    tooltip(self)
  end)
  f:SetScript("OnLeave", function(self)
    self.ring:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  place(f)
  return f
end

function B.Refresh()
  if not B.Shown() then
    if bell then bell:Hide() end
    return
  end
  bell = bell or build()
  local n = ns.Notify.Count()
  bell.badge:SetShown(n > 0)
  if n > 0 then
    local text = n > 99 and "99+" or tostring(n)
    bell.badge.text:SetText(text)
    local w = BADGE + (#text - 1) * 6
    bell.badge:SetSize(w + 2, BADGE + 2)
    bell.badge.rim:SetSize(w + 2, BADGE + 2)
    bell.badge.dot:SetSize(w, BADGE)
  end
  -- the icon is grey: left grey when there is nothing, warmed to gold when there is
  if n == 0 then
    bell.icon:SetVertexColor(1, 1, 1)
    bell.icon:SetAlpha(0.75)
  else
    bell.icon:SetVertexColor(BELL_LIT[1], BELL_LIT[2], BELL_LIT[3])
    bell.icon:SetAlpha(1)
  end
  bell:Show()
  if GameTooltip:IsOwned(bell) then tooltip(bell) end
end

function B.SetShown(shown)
  settings().hidden = not shown or nil
  B.Refresh()
end

function B.SetLocked(locked) settings().locked = locked or nil end

-- put it back beside the minimap (/db bell reset)
function B.Reset()
  local s = settings()
  s.left, s.top = nil, nil
  if bell then place(bell) end
end

ns.Listen("LOADED", function()
  ns.On("PLAYER_LOGIN", B.Refresh)   -- the minimap exists by then
end)
ns.Listen("NOTIFY_CHANGED", function() if bell or B.Shown() then B.Refresh() end end)

---------------------------------------------------------------------------------------------------------------------
-- Reagent popup: keep how many, tell me under how many
---------------------------------------------------------------------------------------------------------------------
local RP = {}
ns.ReagentPopup = RP
local pop

local function numberBox(p, label, anchor, dy)
  local l = T.Text(p, "regular", 12.5, C.text)
  l:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, dy)
  l:SetText(label)
  local box = CreateFrame("EditBox", nil, p)
  box:SetSize(64, 26)
  box:SetPoint("LEFT", p, "TOPLEFT", 170, 0)
  box:SetPoint("TOP", l, "TOP", 0, 6)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(4)
  box:SetJustifyH("CENTER")
  box:SetFontObject(T.Font("mono", 13))
  box:SetTextColor(C.text[1], C.text[2], C.text[3])
  T.Fill(box, C.input)
  box.edges = T.Border(box, C.chip)
  box:SetScript("OnEditFocusGained", function(self) T.SetBorder(self.edges, C.accent); self:HighlightText() end)
  box:SetScript("OnEditFocusLost", function(self) T.SetBorder(self.edges, C.chip) end)
  box:SetScript("OnEscapePressed", function() p:Hide() end)
  return l, box
end

local function buildPopup(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(300, 172)
  p:EnableMouse(true)
  T.Fill(p, C.header)
  T.Border(p, C.iconEdge, "OVERLAY")
  local title = T.Text(p, "medium", 11, C.dim)
  title:SetPoint("TOPLEFT", 14, -14)
  title:SetPoint("RIGHT", -36, 0)
  title:SetJustifyH("LEFT")
  local close = K.IconButton(p, "close", 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() p:Hide() end)
  local keepLabel, keep = numberBox(p, "Keep with me", title, -16)
  local _, below = numberBox(p, "Tell me under", keepLabel, -20)
  keep:SetScript("OnTabPressed", function() below:SetFocus() end)
  below:SetScript("OnTabPressed", function() keep:SetFocus() end)
  local hint = T.Text(p, "regular", 11.5, C.sub)
  hint:SetPoint("BOTTOMLEFT", 14, 46)
  hint:SetPoint("RIGHT", -14, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  local save = K.Button(p, "Save", "primary")
  save:SetPoint("BOTTOMRIGHT", -14, 12)
  local off = K.Button(p, "Turn off", "ghost")
  off:SetPoint("RIGHT", save, "LEFT", -8, 0)
  off:SetScript("OnClick", function()
    ns.Notify.SetReagent(p.itemID, nil, nil)
    p:Hide()
  end)

  local function commit()
    local k, b = tonumber(keep:GetText() or ""), tonumber(below:GetText() or "")
    if not b or b < 1 then
      hint:SetText(U.Color(C.accent.hex, "Tell me under: 1 or more."))
      below:SetFocus()
      return
    end
    if k and k > 0 and k < b then
      hint:SetText(U.Color(C.accent.hex, "Keep at least as many as you want to be told under."))
      keep:SetFocus()
      return
    end
    ns.Notify.SetReagent(p.itemID, k, b)
    p:Hide()
  end
  save:SetScript("OnClick", commit)
  keep:SetScript("OnEnterPressed", commit)
  below:SetScript("OnEnterPressed", commit)
  p.title, p.keep, p.below, p.hint, p.off = title, keep, below, hint, off
  p:Hide()
  return p
end

function RP.Toggle(anchor, itemID)
  pop = pop or buildPopup(ns.UI.Window())
  if pop:IsShown() and pop.itemID == itemID then pop:Hide() return end
  pop.itemID = itemID
  local s = ns.char.reagents and ns.char.reagents[itemID]
  local have = ns.Recipes.BagCount(itemID)
  pop.title:SetText(((ns.Recipes.ItemName(itemID) or ("Item " .. itemID)):upper()))
  pop.keep:SetText(s and s.keep and tostring(s.keep) or "")
  pop.below:SetText(s and tostring(s.below) or "")
  pop.hint:SetText(("%d in your bags now. Under \"Tell me under\": a notification, and a vendor that sells it "
    .. "sells you enough to have \"Keep with me\"."):format(have))
  pop.off:SetShown(s ~= nil)
  pop:ClearAllPoints()
  if anchor then pop:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", -12, -2) else pop:SetPoint("CENTER") end
  pop:SetFrameStrata(ns.UI.PopupStrata())
  pop:Show()
  pop.keep:SetFocus()
end

function RP.Hide()
  if pop then pop:Hide() end
  if ns.AddItemPopup then ns.AddItemPopup.Hide() end
end

---------------------------------------------------------------------------------------------------------------------
-- Add an item: type a name (or shift-click an item while the box has the cursor), pick it, then set its numbers
---------------------------------------------------------------------------------------------------------------------
local AP = {}
ns.AddItemPopup = AP
local add
local MATCHES = 6

local function results(query)
  local out = {}
  if not ns.Index.ready then return out, false end
  for _, r in ipairs((ns.Index.Search(query, "item"))) do
    if r.kind == "item" then out[#out + 1] = r.id end
    if #out >= MATCHES then break end
  end
  return out, true
end

local function buildAdd(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(320, 112 + MATCHES * 24)
  p:EnableMouse(true)
  T.Fill(p, C.header)
  T.Border(p, C.iconEdge, "OVERLAY")
  local title = T.Text(p, "medium", 11, C.dim)
  title:SetPoint("TOPLEFT", 14, -14)
  title:SetText("ADD AN ITEM")
  local close = K.IconButton(p, "close", 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() p:Hide() end)

  local box = CreateFrame("EditBox", nil, p)
  box:SetHeight(26)
  box:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
  box:SetPoint("RIGHT", -14, 0)
  box:SetAutoFocus(false)
  box:SetMaxLetters(60)
  box:SetTextInsets(8, 8, 0, 0)
  box:SetFontObject(T.Font("regular", 13))
  box:SetTextColor(C.text[1], C.text[2], C.text[3])
  T.Fill(box, C.input)
  box.edges = T.Border(box, C.chip)
  box:SetScript("OnEditFocusGained", function(self) T.SetBorder(self.edges, C.accent) end)
  box:SetScript("OnEditFocusLost", function(self) T.SetBorder(self.edges, C.chip) end)
  box:SetScript("OnEscapePressed", function() p:Hide() end)

  local hint = T.Text(p, "regular", 11.5, C.sub)
  hint:SetPoint("BOTTOMLEFT", 14, 12)
  hint:SetPoint("RIGHT", -14, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)

  local function pick(id)
    p:Hide()
    RP.Toggle(p.anchor, id)
  end
  p.Pick = pick

  local rowsOut = {}
  for i = 1, MATCHES do
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(22)
    b:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -6 - (i - 1) * 24)
    b:SetPoint("RIGHT", -14, 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.text[1], C.text[2], C.text[3], 0.08)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 2, 0)
    b.text = T.Text(b, "regular", 12.5, C.text)
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
    b.text:SetPoint("RIGHT", -4, 0)
    b.text:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self) if self.id then pick(self.id) end end)
    b:Hide()
    rowsOut[i] = b
  end

  local function refresh()
    local q = box:GetText() or ""
    local ids, ready = results(q)
    for i, b in ipairs(rowsOut) do
      local id = ids[i]
      b.id = id
      if id then
        b.icon:SetTexture(U.ItemIcon(id))
        b.text:SetText(ns.Notify.ItemName(id))
        b:Show()
      else
        b:Hide()
      end
    end
    if not ready then hint:SetText("Still reading the item names…")
    elseif #q < 2 then hint:SetText("Type its name, or shift-click it in your bags.")
    elseif #ids == 0 then hint:SetText("No item by that name.")
    else hint:SetText("Click the one you keep.") end
  end
  box:SetScript("OnTextChanged", refresh)
  box:SetScript("OnEnterPressed", function() if rowsOut[1].id then pick(rowsOut[1].id) end end)
  ns.Listen("INDEX_READY", function() if p:IsShown() then refresh() end end)
  p.box, p.refresh = box, refresh
  p:Hide()
  return p
end

-- a shift-clicked item while the box has the cursor: that item
local function onInsertLink(link)
  if not (add and add:IsShown() and add.box:HasFocus()) then return end
  if type(link) ~= "string" or not U.Readable(link) then return end
  local id = tonumber(link:match("item:(%d+)"))
  if id then add.Pick(id) end
end

local hooked = false
local function hookLinks()
  if hooked or not hooksecurefunc then return end
  hooked = true
  if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", onInsertLink) end
  if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", onInsertLink) end
end

function AP.Toggle(anchor)
  add = add or buildAdd(ns.UI.Window())
  if add:IsShown() then add:Hide() return end
  if pop then pop:Hide() end
  hookLinks()
  ns.Index.Build()
  add.anchor = anchor
  add.box:SetText("")
  add.refresh()
  add:ClearAllPoints()
  if anchor then add:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 12, -2) else add:SetPoint("CENTER") end
  add:SetFrameStrata(ns.UI.PopupStrata())
  add:Show()
  add.box:SetFocus()
end

function AP.Hide() if add then add:Hide() end end
