-- Ember Bestiary: watches your target, feeds Learn.lua and shows the health.

local EB = EmberBestiary
local WHITE = "Interface\\Buttons\\WHITE8X8"
local SETTLE = 0.4 -- seconds without a change before a look counts
local DB
local fight             -- the fight with the current target, or nil
local target            -- { name, level } of the target, if it belongs in the book
local slain = {}        -- name -> when "You have slain" was last seen
local seen = { hits = 0, empty = 0, looks = 0 } -- for /beast check
local useLog = false    -- "chat" or "events": where to read damage if hits come without a number
EB.VERSION = "0.3.0"

function EB.Say(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffff9a3cEmber Bestiary:|r " .. text)
end

local failed
local function Guard(f, ...)
  local ok, err = pcall(f, ...)
  if not ok and not failed then
    failed = true -- say it once, not every frame
    EB.Say("|cffff6060something went wrong:|r " .. tostring(err))
  end
end
EB.Guard = Guard

function EB.Number(n)
  local s = tostring(math.floor(n + 0.5))
  local k
  repeat s, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end

---------------------------------------------------------------- the book's data
-- DB.beasts[name] = { kind, rank, zone, kills, seen, levels = { [level] = { lo, hi, fights, odd, hintLo, hintHi } } }
-- Level -1 is a skull: too high to see.
local function IsBeast(unit)
  return UnitExists(unit) and not UnitIsPlayer(unit) and not UnitPlayerControlled(unit)
    and UnitCanAttack("player", unit)
end

local function Beast(name)
  local b = DB.beasts[name]
  if not b then
    b = { kills = 0, levels = {} }
    DB.beasts[name] = b
  end
  return b
end

local function Stored(name, level)
  local b = DB.beasts[name]
  return b and b.levels[level]
end
EB.Beast, EB.Stored = Beast, Stored

---------------------------------------------------------------- the target
local function Finish()
  local e = fight and target and Stored(target.name, target.level)
  local learned = e and EB.Merge(e, fight)
  fight = nil
  if learned then EB.Tell(target.name, target.level) end
end

local function Percent()
  local max = UnitHealthMax("target") or 0
  if max <= 0 then return nil end
  return (UnitHealth("target") or 0) / max * 100
end

local changed, lookedAt, lastPercent = 0, nil, nil
local function NewTarget()
  Finish()
  target = nil
  if not IsBeast("target") then return end
  local name, level = UnitName("target"), UnitLevel("target")
  local percent = Percent()
  if not name or not percent then return end
  target = { name = name, level = level }
  local b = Beast(name)
  b.kind = UnitCreatureType("target") or b.kind
  b.rank = UnitClassification("target") or b.rank
  local zone = GetRealZoneText and GetRealZoneText()
  if zone and zone ~= "" then b.zone = zone end
  b.seen = time and time() or 0
  if not b.levels[level] then b.levels[level] = {} end
  EB.Ask(name, level)
  if UnitIsDead("target") or percent <= 0 then return end
  fight = EB.NewFight(percent, percent >= 100 and not UnitAffectingCombat("target"))
  changed, lastPercent, lookedAt = GetTime(), percent, nil
end

local function Kill(name)
  local b = Beast(name)
  b.kills = b.kills + 1
end

local function Damage(amount)
  if not fight or amount <= 0 then return end
  EB.Hit(fight, amount)
  seen.hits, seen.last = seen.hits + 1, amount
  changed, lookedAt = GetTime(), nil
end

-- Only used when the game's own hit event has no number in it.
local LOG_EVENTS = {
  "CHAT_MSG_COMBAT_SELF_HITS", "CHAT_MSG_COMBAT_PET_HITS", "CHAT_MSG_COMBAT_PARTY_HITS",
  "CHAT_MSG_COMBAT_FRIENDLYPLAYER_HITS", "CHAT_MSG_SPELL_SELF_DAMAGE", "CHAT_MSG_SPELL_PET_DAMAGE",
  "CHAT_MSG_SPELL_PARTY_DAMAGE", "CHAT_MSG_SPELL_FRIENDLYPLAYER_DAMAGE",
  "CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE", "CHAT_MSG_SPELL_DAMAGESHIELDS_ON_SELF",
}
local isLog = {}
for _, e in ipairs(LOG_EVENTS) do isLog[e] = true end

-- "You hit Boar for 12.", "Your Smite crits Boar for 90 Holy damage.",
-- "Boar suffers 14 Shadow damage from your ..."
function EB.ReadLog(line, name)
  local p = string.gsub(name, "(%W)", "%%%1")
  local _, _, n = string.find(line, "[hc]r?its " .. p .. " for (%d+)")
  if not n then _, _, n = string.find(line, "^You [hc]r?it " .. p .. " for (%d+)") end
  if not n then _, _, n = string.find(line, "^" .. p .. " suffers (%d+)") end
  if not n then _, _, n = string.find(line, "^You reflect (%d+) %a+ damage to " .. p) end
  return tonumber(n)
end

local function Combat(unit, action, amount)
  if unit ~= "target" or not fight then return end
  amount = tonumber(amount)
  if action == "WOUND" then
    if amount and amount > 0 then
      if useLog then useLog = false end -- numbers do come, so use them
      Damage(amount)
    elseif seen.hits == 0 then
      -- a fully absorbed hit has no number either, so wait for a few
      seen.empty = seen.empty + 1
      if seen.empty >= 3 then
        useLog = "chat"
        fight.bad = true -- hits were missed, start clean on the next target
      end
    end
  elseif action == "HEAL" then
    EB.Healed(fight)
    changed, lookedAt = GetTime(), nil
  end
end

-- The combat log of later game versions, in case this client sends it.
local AMOUNT = { SWING_DAMAGE = 9, SPELL_DAMAGE = 12, SPELL_PERIODIC_DAMAGE = 12, RANGE_DAMAGE = 12, DAMAGE_SHIELD = 12 }
local function LogEvent(...)
  local what, name = select(2, ...), (select(7, ...))
  local n = AMOUNT[what] and name == target.name and tonumber((select(AMOUNT[what], ...)))
  if not n then return end
  if useLog ~= "events" then
    useLog = "events" -- better than reading chat lines, so switch over
    if fight then fight.bad = true end
  end
  Damage(n)
end

local function Death(line)
  local _, _, name = string.find(line or "", "^You have slain (.+)!$")
  if name then
    slain[name] = GetTime()
    Kill(name)
  end
end

local function Watch()
  if not fight then return end
  local percent = Percent()
  if not percent then return end
  local now = GetTime()
  if percent ~= lastPercent then
    lastPercent, changed, lookedAt = percent, now, nil
  end
  if lookedAt or now - changed < SETTLE then return end
  lookedAt = now
  seen.looks = seen.looks + 1
  local dead = percent <= 0 or UnitIsDead("target")
  local helped = fight.dealt > 0
  EB.Look(fight, dead and 0 or percent, dead)
  if not dead then
    -- untouched and out of combat: count from here
    if percent >= 100 and fight.dealt <= 0 and not UnitAffectingCombat("target") then
      fight.full, fight.start, fight.dealt, fight.before = true, 100, 0, 0
    end
    return
  end
  -- someone else landed the last hit, so there was no "You have slain"
  if helped and now - (slain[target.name] or -9) > 3 then Kill(target.name) end
  Finish()
end

---------------------------------------------------------------- what is shown
-- "1,204 / 1,500", with ~ in front while it can be more than 1% off, or "84%".
function EB.TargetText()
  if not target then return end
  local percent = Percent()
  if not percent or percent <= 0 then return end
  local max, off = EB.Estimate(Stored(target.name, target.level), fight)
  if not max then return string.format("%d%%", percent + 0.5), percent end
  return (off > 0.01 and "~" or "") .. EB.Number(EB.Current(max, percent, fight)) .. " / " .. EB.Number(max), percent
end

function EB.MaxText(e)
  local max, off = EB.Estimate(e)
  if not max then return end
  return (off > 0.01 and "~" or "") .. EB.Number(max), off
end

-- Text on the game's own target frame.
local over = CreateFrame("Frame", "EmberBestiaryOverlay", UIParent)
over:SetWidth(120)
over:SetHeight(14)
over:EnableMouse(false)
over:Hide()
local overText = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
overText:SetPoint("CENTER", over, "CENTER", 0, 0)

-- Our own bar, for other target frames or with /beast bar.
local bar = CreateFrame("Button", "EmberBestiaryBar", UIParent)
bar:SetWidth(180)
bar:SetHeight(20)
bar:SetPoint("TOP", UIParent, "TOP", 0, -150)
bar:SetMovable(true)
bar:EnableMouse(true)
bar:RegisterForDrag("LeftButton")
if bar.SetClampedToScreen then bar:SetClampedToScreen(true) end
bar:Hide()
local back = bar:CreateTexture(nil, "BACKGROUND")
back:SetTexture(WHITE)
back:SetVertexColor(0.05, 0.04, 0.03, 0.85)
back:SetAllPoints(bar)
local fill = bar:CreateTexture(nil, "BORDER")
fill:SetTexture(WHITE)
fill:SetVertexColor(0.62, 0.20, 0.10)
fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
fill:SetHeight(18)
local barText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
barText:SetPoint("CENTER", bar, "CENTER", 0, 0)

local function PlaceBar()
  bar:ClearAllPoints()
  if DB.barX and DB.barY then
    bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", DB.barX, DB.barY)
  else
    bar:SetPoint("TOP", UIParent, "TOP", 0, -150)
  end
end
bar:SetScript("OnDragStart", function()
  bar:StartMoving() -- one warm-up, or this client can jump the frame
  bar:StopMovingOrSizing()
  bar:StartMoving()
end)
bar:SetScript("OnDragStop", function()
  bar:StopMovingOrSizing()
  local x, y = bar:GetLeft(), bar:GetTop()
  if x and y then
    DB.barX, DB.barY = math.floor(x + 0.5), math.floor(y - UIParent:GetHeight() + 0.5)
    PlaceBar()
  end
end)

local function GameBar()
  local g = TargetFrameHealthBar
  if g and g.IsVisible and g:IsVisible() then return g end
end

-- The game's own "84 / 100" would sit under ours, so it's made see-through.
local dimmed
local function DimGameText(on)
  local t = TargetFrameHealthBarText
  if not t or not t.SetAlpha or dimmed == on then return end
  dimmed = on
  t:SetAlpha(on and 0 or 1)
end

local placedOn
local function Draw()
  local text, percent
  if DB.show then text, percent = EB.TargetText() end
  local game = not DB.bar and GameBar()
  if text and game then
    if placedOn ~= game then
      placedOn = game
      over:SetParent(game)
      over:ClearAllPoints()
      over:SetPoint("CENTER", game, "CENTER", 0, 0)
    end
    over:SetFrameLevel(game:GetFrameLevel() + 5)
    overText:SetText(text)
    over:Show()
  else
    over:Hide()
  end
  DimGameText(text ~= nil and game and true or false)
  if text and not game then
    barText:SetText(text)
    fill:SetWidth(math.max(1, 178 * math.min(100, percent) / 100))
    bar:Show()
  else
    bar:Hide()
  end
end

local function Hover()
  if not DB.tip or not IsBeast("mouseover") then return end
  local name = UnitName("mouseover")
  local b = name and DB.beasts[name]
  if not b then return end
  local max = EB.MaxText(b.levels[UnitLevel("mouseover")])
  if not max and b.kills == 0 then return end
  if max then GameTooltip:AddDoubleLine("Health", max, 1, 0.60, 0.24, 1, 1, 1) end
  if b.kills > 0 then GameTooltip:AddDoubleLine("Killed", EB.Number(b.kills), 1, 0.60, 0.24, 1, 1, 1) end
  GameTooltip:Show()
end

function EB.ResetPlaces()
  DB.barX, DB.barY = nil, nil
  PlaceBar()
end

function EB.Forget(name)
  if target and target.name == name then fight, target = nil, nil end
  DB.beasts[name] = nil
end

function EB.Check()
  EB.Say("version " .. EB.VERSION .. ". Hits with a number: " .. seen.hits .. (seen.last and " (last one " .. seen.last .. ")" or "")
    .. ", without: " .. seen.empty .. ", looks: " .. seen.looks .. (useLog and ", reading the combat log (" .. useLog .. ")" or ""))
  if not target then return EB.Say("no creature targeted.") end
  local e = Stored(target.name, target.level)
  local line = target.name .. ", level " .. target.level .. ", " .. string.format("%d", Percent() or 0) .. "%"
  if fight then
    line = line .. ", damage seen " .. fight.dealt .. (fight.full and " from full health" or "") .. (fight.bad and " (skipped)" or "")
  end
  EB.Say(line)
  if e and e.hi then
    EB.Say("known: between " .. EB.Number(e.lo) .. " and " .. EB.Number(e.hi) .. " after " .. e.fights .. " fights")
  end
  EB.Say("game's own target bar: " .. (GameBar() and "found" or "not found, using my own bar"))
end

---------------------------------------------------------------- the first version's book
-- It kept one record per "name;level" with an average, not a range. The averages
-- are kept as hints with a margin, until you've measured the creature again.
local function Convert()
  local old = {}
  for key, r in pairs(DB.beasts) do
    if type(r) ~= "table" or type(r.levels) ~= "table" then old[key] = r end
  end
  for key, r in pairs(old) do
    DB.beasts[key] = nil
    if type(r) == "table" and type(r.n) == "string" and tonumber(r.l) then
      local b, e = Beast(r.n), {}
      b.kind, b.rank, b.zone = b.kind or r.t, b.rank or r.c, b.zone or r.z
      b.kills = b.kills + (tonumber(r.k) or 0)
      b.seen = math.max(b.seen or 0, tonumber(r.s) or 0)
      local health, margin
      if tonumber(r.hp) then health, margin = r.hp, 0
      elseif (tonumber(r.p) or 0) >= 100 then health, margin = r.d / r.p * 100, 0.05
      elseif (tonumber(r.p) or 0) >= 40 then health, margin = r.d / r.p * 100, 0.12
      elseif (tonumber(r.sw) or 0) >= 100 then health, margin = r.sh, 0.05 end
      if health and health > 0 then e.hintLo, e.hintHi = health * (1 - margin), health * (1 + margin) end
      if not b.levels[r.l] then b.levels[r.l] = e end
    end
  end
  if DB.hide then DB.show = false end
  if DB.tooltip == false then DB.tip = false end
  DB.hide, DB.tooltip, DB.count, DB.number, DB.book = nil, nil, nil, nil, nil
end

---------------------------------------------------------------- events
local function Start()
  if DB then return end
  if type(EmberBestiaryDB) ~= "table" then EmberBestiaryDB = {} end
  DB = EmberBestiaryDB
  if type(DB.beasts) ~= "table" then DB.beasts = {} end
  Convert()
  if DB.show == nil then DB.show = true end
  if DB.tip == nil then DB.tip = true end
  if DB.sync == nil then DB.sync = true end
  EB.DB = DB
  PlaceBar()
end

local ev = CreateFrame("Frame", "EmberBestiaryEvents")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "UNIT_COMBAT",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH", "UPDATE_MOUSEOVER_UNIT", "PLAYER_LOGOUT",
    "CHAT_MSG_ADDON", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "COMBAT_LOG_EVENT_UNFILTERED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
for _, e in ipairs(LOG_EVENTS) do pcall(ev.RegisterEvent, ev, e) end

ev:SetScript("OnEvent", function(_, e, a, b, c, d, ...)
  e = e or event
  if a == nil then a, b, c, d = arg1, arg2, arg3, arg4 end
  if e == "PLAYER_ENTERING_WORLD" then
    Guard(Start)
    Guard(NewTarget)
    Guard(EB.Roster)
  elseif not DB then
    return
  elseif e == "PLAYER_TARGET_CHANGED" then
    Guard(NewTarget)
  elseif e == "UNIT_COMBAT" then
    Guard(Combat, a, b, d)
  elseif e == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
    Guard(Death, a)
  elseif e == "UPDATE_MOUSEOVER_UNIT" then
    Guard(Hover)
  elseif e == "PLAYER_LOGOUT" then
    Guard(Finish)
  elseif e == "CHAT_MSG_ADDON" then
    if a == EB.PREFIX and b and d then Guard(EB.Hear, b, d, c) end
  elseif e == "PARTY_MEMBERS_CHANGED" or e == "RAID_ROSTER_UPDATE" then
    Guard(EB.Roster)
  elseif e == "COMBAT_LOG_EVENT_UNFILTERED" then
    if useLog and target then
      if select("#", ...) > 0 then Guard(LogEvent, a, b, c, d, ...)
      else Guard(LogEvent, a, b, c, d, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12) end
    end
  elseif isLog[e] and useLog == "chat" and target and a then
    Guard(function() Damage(EB.ReadLog(a, target.name) or 0) end)
  end
end)

local nextTick = 0
ev:SetScript("OnUpdate", function()
  if not DB or GetTime() < nextTick then return end
  nextTick = GetTime() + 0.1
  Guard(Watch)
  Guard(Draw)
  Guard(EB.Talk, GetTime())
end)
