-- Share popup: pick where the answer goes (whisper, party, raid, guild, say, or the open chat box), see the line
-- with its real links, click to put it in the chat box. The player presses Enter.
local _, ns = ...

local T, K, S, U = ns.Theme, ns.Kit, ns.Share, ns.Util
local C = T.C
local SP = {}
ns.SharePopup = SP

local pop, current
local NOTE = "Addons can't send chat lines on Forever. Pick a channel: the line goes in your chat box with real "
  .. "item links, and you press Enter."

local function build()
  local win = ns.UI.Window()
  pop = CreateFrame("Frame", nil, win)
  pop:SetFrameStrata("DIALOG")
  pop:SetWidth(400)
  pop:EnableMouse(true)
  T.Fill(pop, C.header)
  T.Border(pop, C.iconEdge, "OVERLAY")

  local title = T.Text(pop, "medium", 11, C.dim)
  title:SetPoint("TOPLEFT", 14, -14)
  title:SetText("SHARE IN CHAT")

  local close = K.IconButton(pop, "close", 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() pop:Hide() end)

  local chipHolder = CreateFrame("Frame", nil, pop)
  chipHolder:SetPoint("TOPLEFT", pop, "TOPLEFT", 14, -34)     -- fixed offsets: nothing hangs from a font string
  chipHolder:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -14, -34)
  chipHolder:SetHeight(24)
  pop.chips = {}
  local targets = { { key = false, label = "Chat box" } }
  for _, t in ipairs(S.TARGETS) do targets[#targets + 1] = t end
  for _, t in ipairs(targets) do
    local chip = K.Chip(chipHolder, t.label)
    chip.key = t.key
    pop.chips[#pop.chips + 1] = chip
  end
  pop.chipHolder = chipHolder

  local box = CreateFrame("Frame", nil, pop)
  box:SetPoint("TOPLEFT", chipHolder, "BOTTOMLEFT", 0, -10)
  box:SetPoint("TOPRIGHT", chipHolder, "BOTTOMRIGHT", 0, -10)
  T.Fill(box, C.input)
  box.edges = T.Border(box, C.accent)
  local preview = T.Text(box, "regular", 13, C.text)
  preview:SetPoint("TOPLEFT", 10, -9)
  preview:SetPoint("TOPRIGHT", -10, -9)
  preview:SetWordWrap(true)
  preview:SetSpacing(3)
  pop.box, pop.preview = box, preview

  local noteText = T.Text(pop, "regular", 11.5, C.sub)
  noteText:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -10)
  noteText:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -10)
  noteText:SetWordWrap(true)
  noteText:SetText(NOTE)
  pop.noteText = noteText

  pop:SetScript("OnHide", function() current = nil end)
  pop:Hide()
end

local function layout()
  local h = K.FlowLayout(pop.chips, pop.chipHolder, pop.chipHolder:GetWidth() > 10 and pop.chipHolder:GetWidth() or 372, 6)
  pop.chipHolder:SetHeight(math.max(24, h))
  pop.box:SetHeight(pop.preview:GetStringHeight() + 18)
  pop:SetHeight(34 + pop.chipHolder:GetHeight() + 10 + pop.box:GetHeight() + 10
    + pop.noteText:GetStringHeight() + 14)
end

-- the default target: whisper when there is someone to answer, else the open chat box
local function defaultKey()
  if S.answerTo then return "WHISPER" end
  return false
end

local function refresh()
  if not current then return end
  for _, chip in ipairs(pop.chips) do
    if chip.key == "WHISPER" then
      local who = S.WhisperTarget()
      chip:SetLabel(who and ("Whisper " .. Ambiguate(who, "short")) or "Whisper")
      chip.tooltip = who and nil or "Nobody has whispered you yet. Right-click a name in chat: Answer with " .. ns.SHORT .. "."
    end
    local available = chip.key == false or S.Available(chip.key)
    chip:SetEnabled(available)
    chip:SetActive(chip.key == current.key)
  end
  local kind, id, key = current.kind, current.id, current.key
  S.Build(kind, id, key or nil, function(lines)
    if not current or current.kind ~= kind or current.id ~= id then return end
    current.lines = lines
    pop.preview:SetText(table.concat(lines or {}, "\n\n"))
    pop.noteText:SetText((lines and #lines > 1) and (("%d lines. Press Enter on each: the next one opens by itself. "):format(#lines) .. NOTE) or NOTE)
    layout()
  end)
  layout()
end

local function onChip(chip)
  if not current then return end
  local key = chip.key
  current.key = key
  local kind, id = current.kind, current.id
  S.Build(kind, id, key or nil, function(lines)
    if not lines or not lines[1] then return end
    S.Send(lines, key or nil)
    pop:Hide()
  end)
end

function SP.Toggle(anchor, kind, id)
  if not pop then build() end
  if pop:IsShown() and current and current.kind == kind and current.id == id then
    pop:Hide()
    return
  end
  current = { kind = kind, id = id, key = defaultKey() }
  for _, chip in ipairs(pop.chips) do chip:SetScript("OnClick", onChip) end
  pop:ClearAllPoints()
  pop:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
  pop:SetFrameStrata(ns.UI.PopupStrata())   -- above the window, whichever layer it is on (it shares the map's)
  pop:Show()
  refresh()
end

function SP.Hide()
  if pop then pop:Hide() end
end
