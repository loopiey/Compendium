-- Map pins on Blizzard's world map: a data provider on WorldMapFrame with our own pin mixin (template in
-- UI/MapPin.xml), and a legend in the map's corner. One page is shown at a time ("Show on map" on a page);
-- it stays until cleared, also across reloads. Nothing is added to the map before something is shown.
-- Click a pin: waypoint. Shift-click: share where it is in chat.
local _, ns = ...

local T, K, U, D, PN = ns.Theme, ns.Kit, ns.Util, ns.Data, ns.Pins
local C = T.C
local M = {}
ns.Map = M

local TEMPLATE = "TomeOfForeverMapPinTemplate"
local TEX = ns.PATH .. "Media\\Pins\\"
local PIN_SIZE = 18

local set            -- what is shown: a ns.Pins set, or nil
local provider       -- added to the world map the first time something is shown
local legend

local function typeShown(key)
  return not (ns.db and ns.db.mapHidden and ns.db.mapHidden[key])
end

local function mapName(uiMap)
  local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(uiMap)
  return info and info.name or ("Map " .. uiMap)
end

local function coordText(p)
  return ("%.1f, %.1f"):format(p.x * 100, p.y * 100)
end

---------------------------------------------------------------------------------------------------------------------
-- Pins
---------------------------------------------------------------------------------------------------------------------
TomeOfForeverMapPinMixin = CreateFromMixins(MapCanvasPinMixin)
local Pin = TomeOfForeverMapPinMixin

function Pin:OnLoad()
  if rawget(self, "tex") then return end   -- the template's OnLoad and the canvas may both call this
  self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
  self:SetScalingLimits(1, 1.0, 1.3)   -- grow a little as the map zooms in
  self:SetSize(PIN_SIZE, PIN_SIZE)
  self.glow = self:CreateTexture(nil, "BACKGROUND")
  self.glow:SetPoint("CENTER")
  self.glow:SetSize(PIN_SIZE * 2, PIN_SIZE * 2)
  self.glow:SetTexture(TEX .. "glow")
  self.glow:Hide()
  self.tex = self:CreateTexture(nil, "ARTWORK")
  self.tex:SetAllPoints()
end

-- The canvas calls this when it hands out a pin; addon code may not call the real one in combat.
function Pin:SetPassThroughButtons() end

function Pin:OnAcquired(p)
  self.p = p
  self:SetPosition(p.x, p.y)
  local t = PN.TYPE[p.e.type] or PN.TYPE.object
  local c = C[t.color] or C.accent
  local area = PN.Style() == "areas" and t.shape == "circle"
  local size = (area and PN.AREA_SIZE or t.size or PIN_SIZE) * PN.Scale()
  if not area and t.shape ~= "circle" then size = math.max(size, 12) end   -- a ! or ? stays readable
  self:SetSize(size, size)
  self.glow:SetSize(size * (area and 1.2 or 2.2), size * (area and 1.2 or 2.2))
  self.restAlpha = PN.Alpha() * (area and 0.55 or 1)
  self:SetAlpha(self.restAlpha)
  self.tex:SetTexture(TEX .. (area and "area" or t.shape))
  self.tex:SetVertexColor(c[1], c[2], c[3])
  self.glow:SetVertexColor(c[1], c[2], c[3], 0.9)
  self.glow:Hide()
end

function Pin:OnReleased()
  self.p = nil
  self.glow:Hide()
end

function Pin:OnMouseEnter()
  local p = self.p
  if not p then return end
  self.glow:Show()
  self:SetAlpha(1)
  local e = p.e
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(e.name, 1, 1, 1)
  local bits = {}
  if e.kind == "npc" then
    local npc = D.Npc(e.id)
    if npc then
      bits[#bits + 1] = D.LevelText(npc.minLevel, npc.maxLevel, npc.rank)
      bits[#bits + 1] = D.FactionText(npc.friendly)
    end
  else
    bits[#bits + 1] = "Object"
  end
  local m = self:GetMap() and self:GetMap():GetMapID()
  if p.dungeon then
    bits[#bits + 1] = "inside " .. p.dungeon
  else
    local n = m and e.here and e.here[m] or 1
    bits[#bits + 1] = n == 1 and "1 spawn here" or (n .. " spawns here")
  end
  GameTooltip:AddLine(table.concat(bits, " · "), 0.55, 0.58, 0.63)
  for _, line in ipairs(e.lines) do GameTooltip:AddLine(line, 0.79, 0.81, 0.85, true) end
  GameTooltip:AddLine((p.dungeon and "The entrance. " or "") .. "Click: waypoint · Shift-click: share in chat", 0.44, 0.47, 0.53)
  GameTooltip:Show()
end

function Pin:OnMouseLeave()
  self.glow:Hide()
  self:SetAlpha(self.restAlpha or PN.Alpha())
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

-- where a pin is, said in chat: "Jadefire Satyr, Felwood 41.2, 23.4: [Felcloth] 20%"
local function shareText(p, uiMap)
  local s = p.e.name .. ", " .. mapName(uiMap) .. " " .. coordText(p)
  if p.dungeon then s = s .. " (" .. p.dungeon .. " entrance)" end
  if set and set.kind == "item" then
    local link = U.ItemLink(set.id) or set.title
    local rate = p.e.type == "drop" and D.DropRate(set.id, p.e.id)
    s = s .. ": " .. link .. (rate and (" " .. ns.Pages.Pct(rate)) or "")
  elseif set and set.kind == "quest" then
    s = s .. ": " .. set.title
  end
  return s
end

local function waypoint(p, uiMap)
  local where = mapName(uiMap) .. " " .. coordText(p)
  local can = C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
  if can and C_Map.CanSetUserWaypointOnMap then can = C_Map.CanSetUserWaypointOnMap(uiMap) end
  if can then
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(uiMap, p.x, p.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    ns.Print("waypoint: " .. p.e.name .. ", " .. where)
  else
    ns.Print(p.e.name .. ": " .. where .. " (this map takes no waypoints)")
  end
end

function Pin:OnMouseUp(button)
  local p = self.p
  local m = self:GetMap() and self:GetMap():GetMapID()
  if not p or not m or button ~= "LeftButton" then return end
  if IsShiftKeyDown() then
    local text = shareText(p, m)
    if not U.InsertIntoChat(text) then U.OpenChat(text) end
  else
    waypoint(p, m)
  end
end

---------------------------------------------------------------------------------------------------------------------
-- The legend: what is shown, a checkbox per pin type, and where the pins are when this map has none
---------------------------------------------------------------------------------------------------------------------
local LEGEND_W = 212

local function makeLegend()
  local parent = WorldMapFrame.ScrollContainer or WorldMapFrame
  local f = CreateFrame("Frame", nil, parent)
  f:SetWidth(LEGEND_W)
  f:SetPoint("BOTTOMRIGHT", -14, 14)
  f:SetFrameLevel(parent:GetFrameLevel() + 1000)
  f:EnableMouse(true)
  T.Fill(f, { C.header[1], C.header[2], C.header[3], 0.94 })
  T.Border(f, C.border)

  f.head = T.Text(f, "medium", 11, C.dim)
  f.head:SetPoint("TOPLEFT", 12, -10)
  f.head:SetText("TOF PINS")
  f.close = K.IconButton(f, "close", 18)
  f.close:SetPoint("TOPRIGHT", -6, -6)
  f.close.tooltip = "Take the pins off the map"
  f.close:SetScript("OnClick", function() M.Clear() end)

  f.subject = T.Text(f, "semibold", 12.5, C.text)
  f.subject:SetPoint("TOPLEFT", 12, -28)
  f.subject:SetPoint("RIGHT", -12, 0)
  f.subject:SetJustifyH("LEFT")
  f.subject:SetWordWrap(false)
  f.subject:SetHeight(16)

  f.rows, f.zones = {}, {}
  f.note = T.Text(f, "regular", 11.5, C.sub)
  f.note:SetJustifyH("LEFT")
  f.note:SetWidth(LEGEND_W - 24)
  f.note:SetWordWrap(true)
  f.hint = T.Text(f, "regular", 11, C.dim)
  f.hint:SetText("Click: waypoint · Shift-click: share")
  return f
end

local function typeRow(f, i)
  local r = f.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, f)
  r:SetHeight(20)
  r:SetPoint("LEFT", 12, 0)
  r:SetPoint("RIGHT", -12, 0)
  r.box = CreateFrame("Frame", nil, r)
  r.box:SetSize(14, 14)
  r.box:SetPoint("LEFT")
  r.boxFill = T.Fill(r.box, C.accent)
  r.boxEdge = T.Border(r.box, C.accent)
  r.check = K.Glyph(r.box, "check", 10, C.onAccent)
  r.check:SetPoint("CENTER")
  r.shape = r:CreateTexture(nil, "ARTWORK")
  r.shape:SetSize(14, 14)
  r.shape:SetPoint("LEFT", r.box, "RIGHT", 8, 0)
  r.label = T.Text(r, "regular", 12.5, C.num)
  r.label:SetPoint("LEFT", r.shape, "RIGHT", 8, 0)
  r.count = T.Text(r, "mono", 11.5, C.dim)
  r.count:SetPoint("RIGHT")
  r:SetScript("OnClick", function(self)
    ns.db.mapHidden = ns.db.mapHidden or {}
    ns.db.mapHidden[self.key] = typeShown(self.key) or nil
    M.Refresh()
  end)
  f.rows[i] = r
  return r
end

local function zoneButton(f, i)
  local b = f.zones[i]
  if b then return b end
  b = CreateFrame("Button", nil, f)
  b:SetHeight(18)
  b:SetPoint("LEFT", 12, 0)
  b:SetPoint("RIGHT", -12, 0)
  b.label = T.Text(b, "medium", 12, C.accent)
  b.label:SetPoint("LEFT")
  b.count = T.Text(b, "mono", 11.5, C.dim)
  b.count:SetPoint("RIGHT")
  b:SetScript("OnEnter", function(self) T.SetColor(self.label, C.accentHi) end)
  b:SetScript("OnLeave", function(self) T.SetColor(self.label, C.accent) end)
  b:SetScript("OnClick", function(self) WorldMapFrame:SetMapID(self.uiMap) end)
  f.zones[i] = b
  return b
end

function M.UpdateLegend()
  if not set then
    if legend then legend:Hide() end
    return
  end
  if not legend then legend = makeLegend() end
  local f = legend
  f:Show()
  local title = set.title
  if set.kind == "item" then
    local hex = U.ItemQuality(set.id) and U.QualityHex(U.ItemQuality(set.id))
    if hex then title = U.Color(hex, title) end
  end
  f.subject:SetText(title)

  local y = -50
  local n = 0
  for _, t in ipairs(PN.TYPES) do
    local count = set.types[t.key]
    if count then
      n = n + 1
      local r = typeRow(f, n)
      r.key = t.key
      local on = typeShown(t.key)
      r.boxFill:SetShown(on)
      r.check:SetShown(on)
      T.SetBorder(r.boxEdge, on and C.accent or C.iconEdge)
      local c = C[t.color] or C.accent
      r.shape:SetTexture(TEX .. t.shape)
      r.shape:SetSize(t.shape == "circle" and 10 or 14, t.shape == "circle" and 10 or 14)
      r.shape:SetVertexColor(c[1], c[2], c[3])
      r.label:SetText(t.label)
      T.SetColor(r.label, on and C.num or C.dim)
      r.count:SetText(count)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 12, y)
      r:SetPoint("TOPRIGHT", -12, y)
      r:Show()
      y = y - 22
    end
  end
  for i = n + 1, #f.rows do f.rows[i]:Hide() end

  -- this map has none: say where they are
  local m = WorldMapFrame:GetMapID()
  local here = m and set.byMap[m]
  local z = 0
  if not here then
    y = y - 6
    f.note:ClearAllPoints()
    f.note:SetPoint("TOPLEFT", 12, y)
    f.note:SetText("None on this map. Open:")
    f.note:Show()
    y = y - 18
    for i = 1, math.min(#set.zones, 6) do
      z = z + 1
      local b = zoneButton(f, z)
      b.uiMap = set.zones[i].uiMap
      b.label:SetText(mapName(b.uiMap))
      b.count:SetText(set.zones[i].count)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 12, y)
      b:SetPoint("TOPRIGHT", -12, y)
      b:Show()
      y = y - 19
    end
  else
    f.note:Hide()
  end
  for i = z + 1, #f.zones do f.zones[i]:Hide() end
  y = y - 8
  f.hint:ClearAllPoints()
  f.hint:SetPoint("TOPLEFT", 12, y)
  f:SetHeight(-y + 22)
end

---------------------------------------------------------------------------------------------------------------------
-- The data provider
---------------------------------------------------------------------------------------------------------------------
local function ensureProvider()
  if provider or not WorldMapFrame or not WorldMapFrame.AddDataProvider then return provider end
  provider = CreateFromMixins(MapCanvasDataProviderMixin)
  function provider:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(TEMPLATE)
  end
  function provider:RefreshAllData()
    self:RemoveAllData()
    M.UpdateLegend()
    if not set then return end
    local m = self:GetMap():GetMapID()
    for _, p in ipairs(m and set.byMap[m] or {}) do
      if typeShown(p.e.type) then self:GetMap():AcquirePin(TEMPLATE, p) end
    end
  end
  WorldMapFrame:AddDataProvider(provider)
  return provider
end

function M.Refresh()
  if provider and WorldMapFrame:IsShown() then provider:RefreshAllData() else M.UpdateLegend() end
end

---------------------------------------------------------------------------------------------------------------------
-- Showing a page
---------------------------------------------------------------------------------------------------------------------
function M.IsShowing(kind, id) return set ~= nil and set.kind == kind and set.id == id end

-- which map to open: the one you stand on when it has pins, else the one with the most
local function bestMap()
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  if here and set.byMap[here] then return here end
  return set.zones[1] and set.zones[1].uiMap
end

function M.Show(kind, id, quiet)
  local s = PN.Build(kind, id)
  if not s then
    if not quiet then ns.Print("nothing to put on the map for " .. (D.Name(kind, id) or (kind .. " #" .. id)) .. ".") end
    return false
  end
  set = s
  ns.char.mapShowing = { kind = kind, id = id }
  ensureProvider()
  ns.Fire("MAP_CHANGED")
  if quiet then M.Refresh() return true end
  local m = bestMap()
  if InCombatLockdown() then
    M.Refresh()
    ns.Print(("%d pins for %s. Open your map (M) to see them."):format(set.count, set.title))
    return true
  end
  if not WorldMapFrame:IsShown() then
    if OpenWorldMap then OpenWorldMap(m) else ShowUIPanel(WorldMapFrame) end
  end
  if m then WorldMapFrame:SetMapID(m) end
  M.Refresh()
  return true
end

function M.Clear()
  if not set then return end
  set = nil
  ns.char.mapShowing = nil
  ns.Fire("MAP_CHANGED")
  M.Refresh()
end

function M.Toggle(kind, id)
  if M.IsShowing(kind, id) then M.Clear() else M.Show(kind, id) end
end

-- what was shown last session comes back the first time the map opens (built then, not at login)
ns.Listen("LOADED", function()
  if not WorldMapFrame then return end
  WorldMapFrame:HookScript("OnShow", function()
    local saved = ns.char.mapShowing
    if not set and saved and saved.kind and saved.id then M.Show(saved.kind, saved.id, true) end
  end)
end)
