-- Look: flat dark panels, 1px borders, one gold accent. Colors and fonts in one place for the whole kit.
local _, ns = ...

local T = {}
ns.Theme = T

local function rgb(hex)
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, hex = hex }
end

T.C = {
  page      = rgb("12151b"),   -- window body
  header    = rgb("0f1216"),   -- title bar, table heads
  panel     = rgb("13161c"),   -- sub rows
  raised    = rgb("171b22"),   -- buttons
  input     = rgb("0d1014"),
  hover     = rgb("161a21"),
  selected  = rgb("1a1f27"),
  tabOn     = rgb("1f242d"),
  border    = rgb("2a303a"),   -- outer border
  line      = rgb("232933"),   -- dividers
  rowLine   = rgb("1d2229"),
  chip      = rgb("2c333e"),
  iconEdge  = rgb("3a4250"),
  text      = rgb("e6e8ec"),
  muted     = rgb("9aa3b2"),
  sub       = rgb("8b93a1"),
  dim       = rgb("6f7888"),
  num       = rgb("c9ced8"),
  accent    = rgb("e0b44c"),
  accentHi  = rgb("f2cf7a"),
  accentBg  = rgb("2b2414"),
  accentDim = rgb("5b4a1e"),
  onAccent  = rgb("17130a"),
  red       = rgb("e2564a"),
  blue      = rgb("4f8ff7"),
  purple    = rgb("a982f2"),
  teal      = rgb("3ec4b5"),
  green     = rgb("62d26f"),
  orange    = rgb("f08a3c"),
  rope      = rgb("dba85c"),   -- the rope on a vendor's bag
}

---------------------------------------------------------------------------------------------------------------------
-- Fonts: Inter and JetBrains Mono (OFL, in Fonts/). Locales outside Latin/Cyrillic/Greek use the game font.
---------------------------------------------------------------------------------------------------------------------
local dir = ns.PATH .. "Fonts\\"
local FILES = {
  regular = dir .. "Inter-Regular.ttf",
  medium = dir .. "Inter-Medium.ttf",
  semibold = dir .. "Inter-SemiBold.ttf",
  mono = dir .. "JetBrainsMono-Regular.ttf",
}
local NO_LATIN = { koKR = true, zhCN = true, zhTW = true }
if NO_LATIN[GetLocale()] then
  for k in pairs(FILES) do FILES[k] = STANDARD_TEXT_FONT end
end
T.FONTS = FILES

-- Load the font files at login. A font first used when the window opens is still loading on that frame: text
-- then measures 0 wide and the layout comes out wrong until something redraws it (resizing did).
do
  local warm = CreateFrame("Frame", nil, UIParent)
  warm:SetSize(1, 1)
  warm:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100)
  warm:SetAlpha(0)
  for _, file in pairs(FILES) do
    local fs = warm:CreateFontString(nil, "BACKGROUND")
    fs:SetFont(file, 12, "")
    fs:SetText("Tome of Forever 0123")
  end
end

local fontObjects = {}
-- A shared font object, e.g. T.Font("semibold", 15)
function T.Font(style, size)
  local key = style .. size
  local obj = fontObjects[key]
  if not obj then
    obj = CreateFont(ns.KEY .. "Font_" .. key)
    -- SetFont returns nothing on some clients, so ask which file took instead of trusting its return value
    local file = FILES[style] or FILES.regular
    obj:SetFont(file, size, "")
    if not obj:GetFont() then obj:SetFont(STANDARD_TEXT_FONT, size, "") end
    obj:SetShadowOffset(0, 0)
    obj:SetTextColor(T.C.text[1], T.C.text[2], T.C.text[3])
    fontObjects[key] = obj
  end
  return obj
end

-- A one-line font string. color is a T.C entry.
function T.Text(parent, style, size, color, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFontObject(T.Font(style or "regular", size or 13))
  local c = color or T.C.text
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

function T.SetColor(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

---------------------------------------------------------------------------------------------------------------------
-- Surfaces
---------------------------------------------------------------------------------------------------------------------
function T.Fill(frame, c, layer, sub)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
  t:SetAllPoints()
  t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  return t
end

local function onePixel(region, horizontal)
  if PixelUtil then
    if horizontal then PixelUtil.SetHeight(region, 1, 1) else PixelUtil.SetWidth(region, 1, 1) end
  elseif horizontal then
    region:SetHeight(1)
  else
    region:SetWidth(1)
  end
end

-- A 1px line along one side of frame: "TOP", "BOTTOM", "LEFT" or "RIGHT".
function T.Edge(frame, side, c, layer)
  local t = frame:CreateTexture(nil, layer or "BORDER")
  t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
  if side == "TOP" or side == "BOTTOM" then
    t:SetPoint(side .. "LEFT")
    t:SetPoint(side .. "RIGHT")
    onePixel(t, true)
  else
    t:SetPoint("TOP" .. side)
    t:SetPoint("BOTTOM" .. side)
    onePixel(t, false)
  end
  return t
end

-- A 1px border on all four sides. Returns the edges so their color can change (T.SetBorder).
function T.Border(frame, c, layer)
  local edges = {}
  for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    edges[#edges + 1] = T.Edge(frame, side, c, layer)
  end
  return edges
end

function T.SetBorder(edges, c)
  for _, t in ipairs(edges) do t:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
end
