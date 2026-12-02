-- Crafting with other players, on screen: a small popup to type your crafter fee or note, and the trade helper (beside
-- the game's trade window: what of your plan to hand the crafter, checked off as it goes into the trade).
local _, ns = ...

local T, K, U = ns.Theme, ns.Kit, ns.Util
local C = T.C
local R = ns.Recipes

---------------------------------------------------------------------------------------------------------------------
-- Text popup: { title, label, text, money = true (parsed as gold), onCommit(value) }
---------------------------------------------------------------------------------------------------------------------
local TP = {}
ns.TextPopup = TP
local pop

local function buildPopup(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetFrameStrata("DIALOG")
  p:SetSize(300, 110)
  p:EnableMouse(true)
  T.Fill(p, C.header)
  T.Border(p, C.iconEdge, "OVERLAY")
  p.title = T.Text(p, "medium", 11, C.dim)
  p.title:SetPoint("TOPLEFT", 14, -14)
  local close = K.IconButton(p, "close", 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() p:Hide() end)
  p.label = T.Text(p, "regular", 12.5, C.text)
  p.label:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -16)
  local box = CreateFrame("EditBox", nil, p)
  box:SetSize(170, 26)
  box:SetPoint("LEFT", p.label, "RIGHT", 10, 0)
  box:SetAutoFocus(false)
  box:SetMaxLetters(60)
  box:SetFontObject(T.Font("mono", 13))
  box:SetTextColor(C.text[1], C.text[2], C.text[3])
  box:SetTextInsets(6, 6, 0, 0)
  T.Fill(box, C.input)
  box.edges = T.Border(box, C.chip)
  box:SetScript("OnEditFocusGained", function(self) T.SetBorder(self.edges, C.accent); self:HighlightText() end)
  box:SetScript("OnEditFocusLost", function(self) T.SetBorder(self.edges, C.chip) end)
  box:SetScript("OnEscapePressed", function() p:Hide() end)
  p.box = box
  local save = K.Button(p, "Save", "primary")
  save:SetPoint("BOTTOMRIGHT", -14, 12)
  local function commit()
    local text = box:GetText() or ""
    if p.money then
      local v = text:match("^%s*$") and 0 or ns.Planner.ParseMoney(text)
      if not v then return end
      p.onCommit(v)
    else
      p.onCommit(text)
    end
    p:Hide()
  end
  save:SetScript("OnClick", commit)
  box:SetScript("OnEnterPressed", commit)
  p:Hide()
  return p
end

function TP.Toggle(anchor, opts)
  pop = pop or buildPopup(ns.UI.Window())
  if pop:IsShown() and pop.anchor == anchor and pop.title:GetText() == opts.title then pop:Hide() return end
  pop.anchor, pop.money, pop.onCommit = anchor, opts.money, opts.onCommit
  pop.title:SetText(opts.title)
  pop.label:SetText(opts.label)
  pop.box:SetMaxLetters(opts.money and 16 or 60)
  pop.box:SetJustifyH(opts.money and "CENTER" or "LEFT")
  pop.box:SetText(opts.text or "")
  pop:ClearAllPoints()
  if anchor then pop:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 12, -2) else pop:SetPoint("CENTER") end
  pop:SetFrameStrata(ns.UI.PopupStrata())
  pop:Show()
  pop.box:SetFocus()
end

function TP.Hide() if pop then pop:Hide() end end

---------------------------------------------------------------------------------------------------------------------
-- Trade helper: beside the trade window while a trade is open and your plan has something for a crafter
---------------------------------------------------------------------------------------------------------------------
local TH = {}
ns.TradeHelper = TH
local panel
local LINE_H, WIDTH, MAX_LINES = 20, 250, 16

local function buildPanel()
  local f = CreateFrame("Frame", ns.KEY .. "TradeHelp", UIParent)
  f:SetFrameStrata("HIGH")
  f:SetWidth(WIDTH)
  f:EnableMouse(true)
  T.Fill(f, C.header)
  T.Border(f, C.iconEdge, "OVERLAY")
  f.title = T.Text(f, "medium", 11, C.dim)
  f.title:SetPoint("TOPLEFT", 12, -10)
  f.title:SetText("TOF · FOR THE CRAFTER")
  f.lines = {}
  return f
end

local function line(i)
  local l = panel.lines[i]
  if not l then
    l = CreateFrame("Frame", nil, panel)
    l:SetHeight(LINE_H)
    l:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -28 - (i - 1) * LINE_H)
    l:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    l.icon = l:CreateTexture(nil, "ARTWORK")
    l.icon:SetSize(14, 14)
    l.icon:SetPoint("LEFT")
    l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    l.count = T.Text(l, "mono", 11.5, C.num)
    l.count:SetPoint("RIGHT")
    l.count:SetJustifyH("RIGHT")
    l.name = T.Text(l, "regular", 11.5, C.text)
    l.name:SetPoint("LEFT", l.icon, "RIGHT", 6, 0)
    l.name:SetPoint("RIGHT", l.count, "LEFT", -6, 0)
    l.name:SetJustifyH("LEFT")
    panel.lines[i] = l
  end
  return l
end

function TH.Refresh()
  local CR = ns.Crafting
  local t = CR.Trade()
  local list = (t and CR.TradeHelpOn()) and CR.TradeList() or {}
  if #list == 0 then
    if panel then panel:Hide() end
    return
  end
  panel = panel or buildPanel()
  local n = 0
  local function add(icon, name, count, done, depth)
    if n >= MAX_LINES then return end
    n = n + 1
    local l = line(n)
    l.icon:SetTexture(icon)
    l.icon:SetShown(icon ~= nil)
    l.name:ClearAllPoints()   -- goal lines from the edge, its reagents after their icon
    l.name:SetPoint("LEFT", l, "LEFT", depth == 0 and 0 or 20, 0)
    l.name:SetPoint("RIGHT", l.count, "LEFT", -6, 0)
    l.name:SetFontObject(T.Font(depth == 0 and "medium" or "regular", 11.5))
    l.name:SetText(name)
    l.count:SetText(count or "")
    T.SetColor(l.count, done == nil and C.num or (done and C.green or C.num))
    l.name:SetAlpha(done and 0.6 or 1)
    l:Show()
  end
  for _, e in ipairs(list) do
    add(nil, U.Color(C.accent.hex, R.ItemName(e.item) or ("#" .. e.item)), nil, nil, 0)
    for _, ln in ipairs(e.lines) do
      local name = R.ItemName(ln.id) or U.GetItemInfo(ln.id) or ("#" .. ln.id)
      add(U.ItemIcon(ln.id), name .. (ln.machine and U.Color(C.dim.hex, " (machine)") or ""),
        ("%d/%d"):format(math.min(ln.given, ln.need), ln.need), ln.given >= ln.need, 1)
    end
    if e.fee then add(nil, "Fee", R.Money(e.fee), e.feeGiven, 1) end
  end
  for i = n + 1, #panel.lines do panel.lines[i]:Hide() end
  panel:SetHeight(36 + n * LINE_H)
  panel:ClearAllPoints()
  if TradeFrame and TradeFrame:IsShown() then
    panel:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 6, 0)
  else
    panel:SetPoint("LEFT", UIParent, "CENTER", 200, 0)
  end
  panel:Show()
end

ns.Listen("TRADE_CHANGED", function() TH.Refresh() end)
