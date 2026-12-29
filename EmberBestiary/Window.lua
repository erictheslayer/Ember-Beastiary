-- Ember Bestiary: the book, the minimap button and /beast.

local EB = EmberBestiary
local T = EB.T
local WHITE = "Interface\\Buttons\\WHITE8X8"
local W, PAD, ROWS, ROW_H, TOP = 400, 10, 12, 22, -84
local ORANGE, DIM = { 1, 0.60, 0.24 }, { 0.70, 0.62, 0.54 }
local page, sort = 1, "seen"
local Refresh

local function Solid(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer)
  t:SetTexture(WHITE)
  t:SetVertexColor(r, g, b, a or 1)
  return t
end

local function Label(parent, c, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetJustifyH("LEFT")
  c = c or { 1, 1, 1 }
  fs:SetTextColor(c[1], c[2], c[3])
  return fs
end

local function Btn(parent, w, h, text, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(w)
  b:SetHeight(h)
  b:SetFrameLevel(parent:GetFrameLevel() + 5)
  b:EnableMouse(true)
  b.bg = Solid(b, "BACKGROUND", 0.24, 0.15, 0.10)
  b.bg:SetAllPoints(b)
  b.label = Label(b)
  b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.label:SetText(text)
  b:SetScript("OnEnter", function() b.bg:SetVertexColor(0.42, 0.25, 0.14) end)
  b:SetScript("OnLeave", function() b.bg:SetVertexColor(0.24, 0.15, 0.10) end)
  b:SetScript("OnClick", onClick)
  return b
end

---------------------------------------------------------------- the window
local win = CreateFrame("Frame", "EmberBestiaryWindow", UIParent)
win:SetWidth(W)
win:SetHeight(-TOP + ROWS * ROW_H + 60)
win:SetFrameStrata("HIGH")
win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
win:EnableMouse(true)
win:SetMovable(true)
if win.SetClampedToScreen then win:SetClampedToScreen(true) end
win:Hide()
Solid(win, "BACKGROUND", 0.07, 0.05, 0.04, 0.94):SetAllPoints(win)
local header = Solid(win, "BORDER", 0.24, 0.13, 0.07)
header:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
header:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
header:SetHeight(24)
local title = Label(win, ORANGE, "GameFontNormal")
title:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -5)
title:SetText("Ember Bestiary " .. EB.VERSION)

local function StopDrag()
  if not win.dragging then return end
  win.dragging = false
  win:StopMovingOrSizing()
end
local grip = CreateFrame("Button", nil, win)
grip:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
grip:SetPoint("TOPRIGHT", win, "TOPRIGHT", -30, 0)
grip:SetHeight(24)
grip:SetFrameLevel(win:GetFrameLevel() + 3)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
grip:SetScript("OnDragStart", function()
  win:StartMoving() -- one warm-up, or this client can jump the window
  win:StopMovingOrSizing()
  win:StartMoving()
  win.dragging = true
end)
grip:SetScript("OnDragStop", StopDrag)
grip:SetScript("OnMouseUp", StopDrag)
local close = Btn(win, 18, 18, "x", function() win:Hide() end)
close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -3, -3)

local search = CreateFrame("EditBox", "EmberBestiarySearch", win)
search:SetWidth(170)
search:SetHeight(20)
search:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -32)
search:SetFrameLevel(win:GetFrameLevel() + 5)
search:SetAutoFocus(false)
search:SetMaxLetters(40)
search:EnableMouse(true)
search:SetFontObject(GameFontHighlightSmall)
if search.SetTextInsets then search:SetTextInsets(6, 6, 0, 0) end
Solid(search, "BACKGROUND", 0.16, 0.11, 0.08):SetAllPoints(search)
local hint = Label(search, DIM)
hint:SetPoint("LEFT", search, "LEFT", 6, 0)
hint:SetText(T("Search name, type or zone"))
search:SetScript("OnMouseDown", function() search:SetFocus() end)
search:SetScript("OnEscapePressed", function() search:ClearFocus() end)
search:SetScript("OnEnterPressed", function() search:ClearFocus() end)
search:SetScript("OnTextChanged", function()
  page = 1
  if EB.DB and win:IsShown() then EB.Guard(Refresh) end
end)

local sorts = {}
for i, d in ipairs({ { "seen", T("Newest") }, { "name", T("Name") }, { "kills", T("Kills") } }) do
  local b = Btn(win, 62, 20, d[2], function() sort, page = d[1], 1; Refresh() end)
  b:SetPoint("TOPLEFT", win, "TOPLEFT", W - PAD - 194 + (i - 1) * 66, -32)
  local line = Solid(b, "OVERLAY", ORANGE[1], ORANGE[2], ORANGE[3])
  line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  line:SetHeight(2)
  sorts[d[1]] = line
end

-- where each column starts, and how wide it is
local COLUMNS = { { T("Creature"), 6, 176 }, { T("Level"), 186, 50 }, { T("Health"), 240, 90 }, { T("Killed"), 334, 44 } }
local function Columns(parent, c)
  local t = {}
  for i, d in ipairs(COLUMNS) do
    t[i] = Label(parent, c)
    t[i]:SetPoint("LEFT", parent, "LEFT", d[2], 0)
    t[i]:SetWidth(d[3])
    t[i]:SetHeight(14)
  end
  return t
end
local heads = CreateFrame("Frame", nil, win)
heads:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, TOP + 20)
heads:SetWidth(W - PAD * 2)
heads:SetHeight(18)
for i, fs in ipairs(Columns(heads, DIM)) do fs:SetText(COLUMNS[i][1]) end

---------------------------------------------------------------- the list
local RANKS = { elite = T("Elite"), rareelite = T("Rare elite"), rare = T("Rare"), worldboss = T("Boss") }

local function LevelName(l) return l == -1 and "??" or tostring(l) end

local function Levels(b)
  local t = {}
  for l in pairs(b.levels) do table.insert(t, l) end
  table.sort(t)
  return t
end

-- Health in one cell: a single number, or lowest to highest level we know.
local function HealthCell(b)
  local first, last
  for _, l in ipairs(Levels(b)) do
    local text = EB.MaxText(b.levels[l])
    if text then
      first = first or text
      last = text
    end
  end
  if not first then return T("learning") end
  return first == last and first or first .. " - " .. last
end

local function LevelCell(b)
  local t = Levels(b)
  if #t == 0 then return "" end
  local a, z = LevelName(t[1]), LevelName(t[#t])
  if t[1] == -1 and #t > 1 then a, z = LevelName(t[2]), "??" end
  return a == z and a or a .. "-" .. z
end

function EB.List(text, by)
  local list = {}
  text = string.lower(text or "")
  for name, b in pairs(EB.DB.beasts) do
    local all = string.lower(name .. " " .. (b.kind or "") .. " " .. (b.zone or ""))
    if text == "" or string.find(all, text, 1, true) then table.insert(list, { name = name, b = b }) end
  end
  table.sort(list, function(x, y)
    if by ~= "name" then
      local p, q = x.b[by] or 0, y.b[by] or 0
      if p ~= q then return p > q end
    end
    return x.name < y.name
  end)
  return list
end

local function RowTip(r)
  local name, b = r.name, r.beast
  if not b then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  GameTooltip:SetText(name)
  local about = {}
  if RANKS[b.rank or ""] then table.insert(about, RANKS[b.rank]) end
  if b.kind then table.insert(about, b.kind) end
  if #about > 0 then GameTooltip:AddLine(table.concat(about, " "), 1, 1, 1) end
  if not b.seen and b.kills == 0 then GameTooltip:AddLine(T("Learned from another player"), DIM[1], DIM[2], DIM[3]) end
  local ids = EB.IdList(b)
  if ids[1] then GameTooltip:AddLine("ID " .. table.concat(ids, ", "), DIM[1], DIM[2], DIM[3]) end
  if b.zone then GameTooltip:AddLine(T("Last seen in %s", b.zone), DIM[1], DIM[2], DIM[3]) end
  for _, l in ipairs(Levels(b)) do
    local e = b.levels[l]
    local max, off = EB.MaxText(e)
    local right = T("not known yet")
    if max then
      right = T("%s health", max)
      if off > 0.01 then right = right .. T(" (give or take %d%%)", math.ceil(off * 100)) end
    end
    GameTooltip:AddDoubleLine(T("Level %s", LevelName(l)), right, ORANGE[1], ORANGE[2], ORANGE[3], 1, 1, 1)
  end
  GameTooltip:Show()
end

local rows = {}
for i = 1, ROWS do
  local r = CreateFrame("Button", nil, win)
  r:SetWidth(W - PAD * 2)
  r:SetHeight(ROW_H - 2)
  r:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, TOP - (i - 1) * ROW_H)
  r:SetFrameLevel(win:GetFrameLevel() + 2)
  r:EnableMouse(true)
  r.bg = Solid(r, "BACKGROUND", 0.13, 0.09, 0.07)
  r.bg:SetAllPoints(r)
  r.cells = Columns(r)
  r:SetScript("OnEnter", function() r.bg:SetVertexColor(0.24, 0.15, 0.10); EB.Guard(RowTip, r) end)
  r:SetScript("OnLeave", function() r.bg:SetVertexColor(0.13, 0.09, 0.07); GameTooltip:Hide() end)
  rows[i] = r
end

local foot = Label(win, DIM)
foot:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", PAD, 36)
local after = Btn(win, 30, 20, ">", function() page = page + 1; Refresh() end)
after:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD, 32)
local before = Btn(win, 30, 20, "<", function() page = page - 1; Refresh() end)
before:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD - 34, 32)

function Refresh()
  local text = search:GetText() or ""
  if text == "" then hint:Show() else hint:Hide() end
  local list = EB.List(text, sort)
  local pages = math.max(1, math.ceil(#list / ROWS))
  page = math.max(1, math.min(page, pages))
  for k, line in pairs(sorts) do if k == sort then line:Show() else line:Hide() end end
  for i, r in ipairs(rows) do
    local d = list[(page - 1) * ROWS + i]
    if d then
      r.name, r.beast = d.name, d.b
      local rank = d.b.rank
      r.cells[1]:SetText(EB.Cut(d.name, 28))
      if RANKS[rank or ""] then r.cells[1]:SetTextColor(1, 0.82, 0.30) else r.cells[1]:SetTextColor(1, 1, 1) end
      r.cells[2]:SetText(LevelCell(d.b))
      local health = HealthCell(d.b)
      r.cells[3]:SetText(health)
      if health == T("learning") then r.cells[3]:SetTextColor(DIM[1], DIM[2], DIM[3]) else r.cells[3]:SetTextColor(1, 1, 1) end
      -- a creature you only know from others has no kills to show
      r.cells[4]:SetText((d.b.seen or d.b.kills > 0) and EB.Number(d.b.kills) or "-")
      r:Show()
    else
      r:Hide()
    end
  end
  if #list == 0 then
    foot:SetText(text == "" and T("Empty so far. Target and fight something.") or T("Nothing found."))
  else
    foot:SetText(T("Creatures: %d, page %d of %d", #list, page, pages))
  end
end

function EB.Changed() if win:IsShown() then Refresh() end end

---------------------------------------------------------------- export and import
-- One long line, because a one-line box keeps its text inside its own edges.
local paper = CreateFrame("Frame", "EmberBestiaryText", UIParent)
paper:SetWidth(W)
paper:SetHeight(164)
paper:SetFrameStrata("DIALOG")
paper:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
paper:EnableMouse(true)
paper:Hide()
Solid(paper, "BACKGROUND", 0.10, 0.07, 0.05, 0.98):SetAllPoints(paper)
local paperTitle = Label(paper, ORANGE, "GameFontNormal")
paperTitle:SetPoint("TOPLEFT", paper, "TOPLEFT", PAD, -8)
local paperHelp = Label(paper)
paperHelp:SetPoint("TOPLEFT", paper, "TOPLEFT", PAD, -30)
paperHelp:SetWidth(W - PAD * 2)
local box = CreateFrame("EditBox", "EmberBestiaryTextBox", paper)
box:SetWidth(W - PAD * 2)
box:SetHeight(24)
box:SetPoint("TOPLEFT", paper, "TOPLEFT", PAD, -88)
box:SetFrameLevel(paper:GetFrameLevel() + 5)
box:SetAutoFocus(false)
box:SetMaxLetters(0)
box:EnableMouse(true)
box:SetFontObject(GameFontHighlightSmall)
if box.SetTextInsets then box:SetTextInsets(6, 6, 0, 0) end
Solid(box, "BACKGROUND", 0.22, 0.15, 0.11):SetAllPoints(box)
box:SetScript("OnEscapePressed", function() box:ClearFocus(); paper:Hide() end)

local parts, part = {}, 1
local exporting = false
local function Select()
  box:SetFocus()
  if box.HighlightText then box:HighlightText() end
end
local go = Btn(paper, 90, 22, "", function() end)
go:SetPoint("BOTTOMLEFT", paper, "BOTTOMLEFT", PAD, 10)
local paperClose = Btn(paper, 70, 22, T("Close"), function() paper:Hide() end)
paperClose:SetPoint("BOTTOMRIGHT", paper, "BOTTOMRIGHT", -PAD, 10)
box:SetScript("OnMouseDown", function() if exporting then Select() else box:SetFocus() end end)

local function ShowPart()
  box:SetText(parts[part])
  local which = #parts > 1 and T(" (part %d of %d)", part, #parts) or ""
  paperTitle:SetText(T("Export") .. which)
  go.label:SetText(T("Next part"))
  if #parts > 1 then go:Show() else go:Hide() end
  Select()
end

local function OpenExport()
  local n, known
  parts, n, known = EB.Export()
  if n == 0 then return EB.Say(T("the book is empty, so there's nothing to export.")) end
  part, exporting = 1, true
  paperHelp:SetText(T("Press Ctrl+C to copy, then paste it to a friend or in a text file. %d creatures and levels, %d with health you measured.", n, known))
  paper:Show()
  ShowPart()
end

local function OpenImport()
  exporting = false
  paperTitle:SetText(T("Import"))
  paperHelp:SetText(T("Click the box, press Ctrl+V to paste the exported text, then click Import. Your own numbers and kills are kept."))
  box:SetText("")
  go.label:SetText(T("Import"))
  go:Show()
  paper:Show()
  box:SetFocus()
end

go:SetScript("OnClick", function()
  if exporting then
    part = part < #parts and part + 1 or 1
    return ShowPart()
  end
  EB.Guard(function()
    local got, new, missing, others, waiting = EB.Import(box:GetText())
    if not got then return paperHelp:SetText(new) end
    box:SetText("")
    paperHelp:SetText(T("Read %d, and %d of them were new to you.", got, new)
      .. (missing and T(" Some of the text was missing, so copy it again to get the rest.") or "")
      .. (others > 0 and T(" %d were skipped, because they're in another language and have no ID.", others) or "")
      .. (waiting > 0 and T(" %d are in another language and show up when you meet them.", waiting) or "")
      .. T(" You can paste another part."))
    EB.Changed()
  end)
end)
paper:SetScript("OnHide", function() box:ClearFocus() end)

for i, d in ipairs({
  { T("Sync group"), function() EB.Guard(EB.Sync) end }, { T("Send to guild"), function() EB.Guard(EB.SyncGuild) end },
  { T("Export"), function() EB.Guard(OpenExport) end }, { T("Import"), function() EB.Guard(OpenImport) end },
}) do
  local b = Btn(win, 92, 20, d[1], d[2])
  b:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", PAD + (i - 1) * 96, 6)
end

local function Toggle()
  if win:IsShown() then return win:Hide() end
  win:Show()
  Refresh()
end
win:SetScript("OnHide", function() search:ClearFocus(); StopDrag() end)

---------------------------------------------------------------- minimap button
-- An ordinary named button on the minimap, so Minimap Button Bag collects it.
local mini = CreateFrame("Button", "EmberBestiaryMinimapButton", Minimap)
mini:SetWidth(31)
mini:SetHeight(31)
mini:SetFrameStrata("MEDIUM")
mini:SetFrameLevel(8)
mini:EnableMouse(true)
local icon = mini:CreateTexture(nil, "BACKGROUND")
icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
icon:SetWidth(20)
icon:SetHeight(20)
icon:SetPoint("CENTER", mini, "TOPLEFT", 16, -16)
local ring = mini:CreateTexture(nil, "OVERLAY")
ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
ring:SetWidth(53)
ring:SetHeight(53)
ring:SetPoint("TOPLEFT", mini, "TOPLEFT", 0, 0)
mini:SetPoint("CENTER", Minimap, "CENTER", -66, -48)
mini:SetScript("OnClick", function() if EB.DB then EB.Guard(Toggle) end end)
mini:SetScript("OnEnter", function()
  GameTooltip:SetOwner(mini, "ANCHOR_LEFT")
  GameTooltip:SetText("Ember Bestiary")
  GameTooltip:AddLine(T("Click to open the book"), 0.7, 0.7, 0.7)
  GameTooltip:Show()
end)
mini:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------- /beast
local function OnOff(key, what)
  EB.DB[key] = not EB.DB[key]
  EB.Say(T(what .. (EB.DB[key] and " on." or " off.")))
end

SLASH_EMBERBESTIARY1 = "/beast"
SLASH_EMBERBESTIARY2 = "/beasts"
SLASH_EMBERBESTIARY3 = "/bestiary"
SlashCmdList["EMBERBESTIARY"] = function(msg)
  if not EB.DB then return end
  local _, _, cmd, rest = string.find(msg or "", "^ *([^ ]*) *(.-) *$")
  cmd = string.lower(cmd or "")
  if cmd == "" then
    EB.Guard(Toggle)
  elseif cmd == "show" then
    OnOff("show", "health on your target:")
  elseif cmd == "tip" then
    OnOff("tip", "health when you point at a creature:")
  elseif cmd == "bar" then
    OnOff("bar", "my own movable bar:")
  elseif cmd == "sync" then
    EB.Guard(EB.Sync)
  elseif cmd == "auto" then
    OnOff("sync", "syncing by itself when you join a group:")
  elseif cmd == "guild" then
    EB.Guard(EB.SyncGuild)
  elseif cmd == "export" then
    EB.Guard(OpenExport)
  elseif cmd == "import" then
    EB.Guard(OpenImport)
  elseif cmd == "check" then
    EB.Guard(EB.Check)
  elseif cmd == "forget" then
    local name = rest ~= "" and rest or UnitName("target")
    if name and EB.DB.beasts[name] then
      EB.Forget(name)
      EB.Say(T("forgot %s.", name))
      Refresh()
    else
      EB.Say(T("target a creature first, or type its exact name after /beast forget."))
    end
  elseif cmd == "reset" then
    EB.ResetPlaces()
    win:ClearAllPoints()
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    EB.Say(T("window and bar are back in place. The book is untouched."))
  elseif cmd ~= "help" then
    win:Show()
    search:SetText(cmd .. (rest ~= "" and " " .. rest or ""))
    EB.Guard(Refresh)
  else
    EB.Say(T("/beast opens or closes the book"))
    EB.Say(T("/beast wolf finds every creature with wolf in its name"))
    EB.Say(T("/beast sync swaps books with your group. /beast auto turns doing that by itself on or off"))
    EB.Say(T("/beast guild sends your book to your guild"))
    EB.Say(T("/beast export and /beast import share the book as text"))
    EB.Say(T("/beast show turns the health on your target on or off"))
    EB.Say(T("/beast tip turns the health in the mouse-over box on or off"))
    EB.Say(T("/beast bar uses my own movable bar instead of the target frame"))
    EB.Say(T("/beast forget removes your target from the book"))
    EB.Say(T("/beast check shows what the addon sees, if something looks wrong"))
    EB.Say(T("/beast reset puts the window and bar back in place"))
  end
end
