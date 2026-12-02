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
local ICONS = ns.PATH .. "Media\\Icons\\"   -- the vendor's bag and its rope

-- the vendor icon: the game's (Settings, Map pins) or TOF's bag with its rope
local function gameVendor() return (ns.db and ns.db.vendorIcon or "game") == "game" end

-- a pin shape's texture: the vendor's icon, everything else from Media/Pins
local function shapeTex(shape)
  if shape == "bag" then return gameVendor() and ns.ICONS.vendor or (ICONS .. "bag") end
  return TEX .. shape
end
local PIN_SIZE = 18
local VENDOR_DISK = 19   -- px: the game's vendor icon on its disk
local MASK_ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local DOT = 0.41         -- Media/Pins/circle: the dot with its outline fills this much of the texture; halo.tga the rest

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

-- a pin on a continent map stands for one in a zone: waypoints and chat use the zone
local function where(p, uiMap)
  if p.zone then return p.zone, p.zx, p.zy end
  return uiMap, p.x, p.y
end

local function coordText(x, y)
  return ("%.1f, %.1f"):format(x * 100, y * 100)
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
  self.halo = self:CreateTexture(nil, "BORDER")   -- a light disk behind a dot, not tinted
  self.halo:SetAllPoints()
  self.halo:SetTexture(TEX .. "halo")
  -- the game's vendor icon sits on a dark disk with a gold ring, so it stands out on any map
  self.disk = self:CreateTexture(nil, "BORDER", nil, 1)
  self.disk:SetAllPoints()
  self.disk:SetColorTexture(0.07, 0.08, 0.1, 0.92)
  local mask = self:CreateMaskTexture()
  mask:SetTexture(MASK_ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(self.disk)
  self.disk:AddMaskTexture(mask)
  self.disk:Hide()
  self.ring = self:CreateTexture(nil, "OVERLAY", nil, 1)
  self.ring:SetAllPoints()
  self.ring:SetTexture(ICONS .. "ring")
  self.ring:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
  self.ring:Hide()
  self.tex = self:CreateTexture(nil, "ARTWORK")
  self.tex:SetAllPoints()
  self.over = self:CreateTexture(nil, "OVERLAY")   -- the rope on a vendor's bag, in its own color
  self.over:SetAllPoints()
  self.over:SetTexture(ICONS .. "bagTie")
  self.over:SetVertexColor(C.rope[1], C.rope[2], C.rope[3])
  self.over:Hide()
end

-- The canvas calls this when it hands out a pin; addon code may not call the real one in combat.
function Pin:SetPassThroughButtons() end

function Pin:OnAcquired(p)
  self.p = p
  self:SetPosition(p.x, p.y)
  local t = PN.TYPE[p.e.type] or PN.TYPE.object
  local c = C[t.color] or C.accent
  local area = PN.Style() == "areas" and t.shape == "circle"
  -- a vendor's bag keeps its size: there are few of them, and they are worth finding
  local size = (area and PN.AREA_SIZE or t.size or PIN_SIZE) * (t.fixed and 1 or PN.Scale())
  if not area and t.shape ~= "circle" then size = math.max(size, 12) end   -- a ! or ? stays readable
  if not area and t.shape == "circle" then size = size / DOT end           -- room for the halo
  local disk = t.shape == "bag" and gameVendor()
  if disk then size = VENDOR_DISK end
  self:SetSize(size, size)
  self.disk:SetShown(disk)
  self.ring:SetShown(disk)
  self.tex:ClearAllPoints()
  if disk then
    self.tex:SetPoint("CENTER")
    self.tex:SetSize(size * 0.66, size * 0.66)
  else
    self.tex:SetAllPoints()
  end
  local g = area and 1.2 or (t.shape == "circle" and 1.4) or (t.shape == "bag" and 1.6) or 2.2
  self.glow:SetSize(size * g, size * g)
  self.restAlpha = PN.Alpha() * (area and 0.55 or 1)
  self:SetAlpha(self.restAlpha)
  self.tex:SetTexture(area and (TEX .. "area") or shapeTex(t.shape))
  self.halo:SetShown(not area and t.shape == "circle")
  self.over:SetShown(t.shape == "bag" and not gameVendor())
  if t.shape == "bag" and gameVendor() then self.tex:SetVertexColor(1, 1, 1) else self.tex:SetVertexColor(c[1], c[2], c[3]) end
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
    if p.zone then bits[#bits + 1] = mapName(p.zone) end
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
  local m, x, y = where(p, uiMap)
  local s = p.e.name .. ", " .. mapName(m) .. " " .. coordText(x, y)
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
  local m, x, y = where(p, uiMap)
  local place = mapName(m) .. " " .. coordText(x, y)
  local can = C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
  if can and C_Map.CanSetUserWaypointOnMap then can = C_Map.CanSetUserWaypointOnMap(m) end
  if can then
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(m, x, y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    ns.Print("waypoint: " .. p.e.name .. ", " .. place)
  else
    ns.Print(p.e.name .. ": " .. place .. " (this map takes no waypoints)")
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
  r.over = r:CreateTexture(nil, "OVERLAY")
  r.over:SetAllPoints(r.shape)
  r.over:SetTexture(ICONS .. "bagTie")
  r.over:SetVertexColor(C.rope[1], C.rope[2], C.rope[3])
  r.over:Hide()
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
      r.shape:SetTexture(shapeTex(t.shape))
      r.shape:SetSize(t.shape == "circle" and 16 or 14, t.shape == "circle" and 16 or 14)
      r.over:SetShown(t.shape == "bag" and not gameVendor())
      if t.shape == "bag" and gameVendor() then r.shape:SetVertexColor(1, 1, 1) else r.shape:SetVertexColor(c[1], c[2], c[3]) end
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

  -- none of the kinds ticked on this map: say where they are (best zone first)
  local m = WorldMapFrame:GetMapID()
  local z = 0
  if not m or PN.CountOn(set, m, typeShown) == 0 then
    local zones = PN.Zones(set, typeShown)
    y = y - 6
    f.note:ClearAllPoints()
    f.note:SetPoint("TOPLEFT", 12, y)
    f.note:SetText(#zones > 0 and "None on this map. Open:" or "Tick a kind above to see its pins.")
    f.note:Show()
    y = y - 18
    for i = 1, math.min(#zones, 6) do
      z = z + 1
      local b = zoneButton(f, z)
      b.uiMap = zones[i].uiMap
      b.label:SetText(mapName(b.uiMap))
      b.count:SetText(zones[i].count)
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

-- Which map to open: the zone where the kinds ticked add up to the best chance (drop chance per spawn, or 1 for a
-- vendor or quest giver). The zone you stand in when it is at least half as good, so farming there keeps you there.
local function bestMap()
  local zones = PN.Zones(set, typeShown)
  local best = zones[1]
  if not best then return nil end
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  for _, z in ipairs(zones) do
    if z.uiMap == here and z.score >= best.score * 0.5 then return here end
  end
  return best.uiMap
end

function M.Show(kind, id, quiet)
  -- Show on map: every kind ticked again (unticking is for looking at one kind of what is shown)
  if not quiet and ns.db then ns.db.mapHidden = nil end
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
  ns.UI.BehindMap()   -- the map in front of TOF, even when it was open already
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
