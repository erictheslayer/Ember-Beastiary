-- Ember Bestiary: watches your target, feeds Learn.lua and shows the health.

local EB = EmberBestiary
local T = EB.T
local WHITE = "Interface\\Buttons\\WHITE8X8"
local SETTLE = 0.4 -- seconds without a change before a look counts
local DB
local fight             -- the fight with the current target, or nil
local target            -- { name, level } of the target, if it belongs in the book
local previous          -- the last fight and its target, for a death reported late
local seen = { hits = 0, empty = 0, looks = 0, message = 0, log = 0, target = 0, xp = 0 } -- for /beast check
local useLog = false    -- "chat" or "events": where to read damage if hits come without a number
EB.VERSION = "0.5.4"

function EB.Say(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffff9a3cEmber Bestiary:|r " .. text)
end

local failed
local function Guard(f, ...)
  local ok, err = pcall(f, ...)
  if not ok and not failed then
    failed = true -- say it once, not every frame
    EB.Say("|cffff6060" .. T("something went wrong:") .. "|r " .. tostring(err))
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
-- DB.beasts[name] = { kind, rank, zone, kills, seen, ids, levels = { [level] = { lo, hi, fights, odd, hintLo, hintHi } } }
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
  if learned then EB.dirty = true end
  if learned then EB.Tell(target.name, target.level) end
end

local function Percent()
  local max = UnitHealthMax("target") or 0
  if max <= 0 then return nil end
  return (UnitHealth("target") or 0) / max * 100
end

---------------------------------------------------------------- kills
-- One death can be reported in up to four ways, and none of them always comes:
--   message  "You have slain Wolf!", only for your own last hit
--   log      PARTY_KILL in the combat log, for anyone in your group or a pet
--   target   the creature you were fighting is dead
--   xp       "Wolf dies, you gain 90 experience.", not for low level creatures
-- Each death gives at most one of each. So within a few seconds the number of
-- kills is the highest of the four, and never their sum.
local TOGETHER = 3
local deaths, logged, loggedCount, said = {}, {}, 0, {}

local function Kill(name)
  local b = Beast(name)
  b.kills = b.kills + 1
  EB.dirty = true -- the open book redraws itself
end

local function Death(name, how)
  local now = GetTime()
  local d = deaths[name]
  if not d or now - d.at > TOGETHER then
    d = { count = 0 }
    deaths[name] = d
  end
  d.at = now
  d[how] = (d[how] or 0) + 1
  seen[how] = seen[how] + 1
  if d[how] > d.count then
    d.count = d[how]
    Kill(name)
  end
end

local function FightDied(f, name)
  f.over = true
  if f.counted or not f.hitAt then return end
  if f.stranger and not f.helped then return end -- somebody outside the group did it all
  f.counted = true
  Death(name, "target")
end

-- The combat log names the exact creature, by its code.
local function LogDied(guid)
  if not guid then return end
  if fight and fight.guid == guid then
    fight.died = true
    FightDied(fight, target.name)
  elseif previous and previous.fight.guid == guid and GetTime() - previous.at < 2 then
    FightDied(previous.fight, previous.name)
  end
end

local function Mine(name)
  if not name then return false end
  return name == UnitName("player") or name == UnitName("pet") or EB.GroupHas(name)
end

local function LogKill(killer, guid, name)
  if not name or not Mine(killer) then return end
  if guid then
    if logged[guid] then return end
    if loggedCount >= 200 then logged, loggedCount = {}, 0 end
    logged[guid], loggedCount = true, loggedCount + 1
  end
  Death(name, "log")
end

local function DeathLine(line)
  local name = EB.Slain(line)
  if name then return Death(name, "message") end
  name = EB.Dies(line)
  if not name then return end
  said[name] = GetTime()
  if fight and target.name == name then
    if UnitIsDead("target") then FightDied(fight, name) end
  elseif previous and previous.name == name and GetTime() - previous.at < 1
      and previous.fight.hitAt and previous.at - previous.fight.hitAt < 1 then
    FightDied(previous.fight, name)
  end
end

-- The hit event doesn't say who did it, but the chat lines do. If they only ever
-- name strangers, it isn't our kill. Without any lines it counts, as before.
local STRANGERS = { CHAT_MSG_COMBAT_FRIENDLYPLAYER_HITS = true, CHAT_MSG_SPELL_FRIENDLYPLAYER_DAMAGE = true }
local OURS = {
  CHAT_MSG_COMBAT_SELF_HITS = true, CHAT_MSG_SPELL_SELF_DAMAGE = true, CHAT_MSG_SPELL_DAMAGESHIELDS_ON_SELF = true,
  CHAT_MSG_COMBAT_PET_HITS = true, CHAT_MSG_SPELL_PET_DAMAGE = true,
  CHAT_MSG_COMBAT_PARTY_HITS = true, CHAT_MSG_SPELL_PARTY_DAMAGE = true,
}
local function WhoHit(event, line)
  local f, name = fight, target and target.name
  if not (f and string.find(line, name, 1, true)) then
    if not previous or GetTime() - previous.at > 2 then return end
    f, name = previous.fight, previous.name
    if not string.find(line, name, 1, true) then return end
  end
  if f.helped then return end
  local ours = OURS[event]
  if not ours and STRANGERS[event] then
    ours = EB.GroupIn(line) -- raid members can come through here too
    if not ours then f.stranger = true end
  end
  if ours then
    f.helped = true
    if f.over then FightDied(f, name) end
  end
end

local changed, lookedAt, lastPercent = 0, nil, nil
-- The game often drops your target the moment it dies, before we get to look.
local function LeaveTarget()
  if not fight or not target then return end
  local now = GetTime()
  if fight.hitAt and now - fight.hitAt < 1 then
    if fight.died then EB.Look(fight, 0, true) end
    if fight.died or now - (said[target.name] or -9) < 1 then FightDied(fight, target.name) end
  end
  previous = { fight = fight, name = target.name, at = now }
end

local function NewTarget()
  LeaveTarget()
  Finish()
  target = nil
  if not IsBeast("target") then return end
  local name, level = UnitName("target"), UnitLevel("target")
  local percent = Percent()
  if not name or not percent then return end
  target = { name = name, level = level }
  local b = Beast(name)
  EB.Meet("target")
  b.kind = UnitCreatureType("target") or b.kind
  b.rank = UnitClassification("target") or b.rank
  local zone = GetRealZoneText and GetRealZoneText()
  if zone and zone ~= "" then b.zone = zone end
  b.seen = time and time() or 0
  if not b.levels[level] then b.levels[level] = {} end
  EB.dirty = true
  EB.Ask(name, level)
  if UnitIsDead("target") or percent <= 0 then return end
  fight = EB.NewFight(percent, percent >= 100 and not UnitAffectingCombat("target"))
  fight.guid = UnitGUID and UnitGUID("target")
  changed, lastPercent, lookedAt = GetTime(), percent, nil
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
  return tonumber(n) or EB.ReadChinese(line, p)
end

local function Combat(unit, action, amount)
  if unit ~= "target" or not fight then return end
  amount = tonumber(amount)
  if action == "WOUND" then
    fight.hitAt = GetTime()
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
  local _, what, _, from, _, guid, name = ...
  if what == "UNIT_DIED" then return LogDied(guid) end
  if what == "PARTY_KILL" then return LogKill(from, guid, name) end
  if not useLog or not target then return end
  local n = AMOUNT[what] and name == target.name and tonumber((select(AMOUNT[what], ...)))
  if not n then return end
  if useLog ~= "events" then
    useLog = "events" -- better than reading chat lines, so switch over
    if fight then fight.bad = true end
  end
  Damage(n)
end

local function Watch()
  if not fight then return end
  local percent = Percent()
  if not percent then return end
  local now = GetTime()
  local dead = percent <= 0 or UnitIsDead("target")
  if dead then FightDied(fight, target.name) end
  if percent ~= lastPercent then
    lastPercent, changed, lookedAt = percent, now, nil
  end
  if lookedAt or now - changed < SETTLE then return end
  lookedAt = now
  seen.looks = seen.looks + 1
  EB.Look(fight, dead and 0 or percent, dead)
  if not dead then
    -- untouched and out of combat: count from here
    if percent >= 100 and fight.dealt <= 0 and not UnitAffectingCombat("target") then
      fight.full, fight.start, fight.dealt, fight.before = true, 100, 0, 0
    end
    return
  end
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
  if not IsBeast("mouseover") then return end
  EB.Meet("mouseover")
  if not DB.tip then return end
  local name = UnitName("mouseover")
  local b = name and DB.beasts[name]
  if not b then return end
  local max = EB.MaxText(b.levels[UnitLevel("mouseover")])
  if not max and b.kills == 0 then return end
  if max then GameTooltip:AddDoubleLine(T("Health"), max, 1, 0.60, 0.24, 1, 1, 1) end
  if b.kills > 0 then GameTooltip:AddDoubleLine(T("Killed"), EB.Number(b.kills), 1, 0.60, 0.24, 1, 1, 1) end
  GameTooltip:Show()
end

function EB.ResetPlaces()
  DB.barX, DB.barY = nil, nil
  PlaceBar()
end

function EB.Forget(name)
  if target and target.name == name then fight, target = nil, nil end
  EB.ForgetIds(name)
  DB.beasts[name] = nil
end

function EB.Check()
  local line = T("version %s. Hits with a number: %d, without: %d, looks: %d", EB.VERSION, seen.hits, seen.empty, seen.looks)
  if seen.last then line = line .. ", " .. T("last hit %s", seen.last) end
  if useLog then line = line .. ", " .. T("reading the combat log (%s)", useLog) end
  EB.Say(line .. ", " .. T("client language: %s", EB.CLIENT))
  EB.Say(T("deaths noticed: %d by message, %d by combat log, %d by target, %d by experience", seen.message, seen.log, seen.target, seen.xp))
  if not target then return EB.Say(T("no creature targeted.")) end
  local e = Stored(target.name, target.level)
  line = T("%s, level %s, %d%%", target.name, tostring(target.level), Percent() or 0)
  if fight then
    line = line .. ", " .. T("damage seen: %d", fight.dealt)
    if fight.full then line = line .. ", " .. T("from full health") end
    if fight.bad then line = line .. ", " .. T("skipped") end
  end
  local guid = UnitGUID and UnitGUID("target")
  EB.Say(line .. ", " .. T("creature ID: %s", tostring(EB.ReadGuid(guid) or T("none"))) .. " (" .. tostring(guid) .. ")")
  if e and e.hi then
    EB.Say(T("known: between %s and %s after %d fights", EB.Number(e.lo), EB.Number(e.hi), e.fights or 0))
  end
  EB.Say(GameBar() and T("game's own target bar: found") or T("game's own target bar: not found, using my own bar"))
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
  EB.StartIds()
  PlaceBar()
end

local ev = CreateFrame("Frame", "EmberBestiaryEvents")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "UNIT_COMBAT",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH", "CHAT_MSG_COMBAT_XP_GAIN", "UPDATE_MOUSEOVER_UNIT", "PLAYER_LOGOUT",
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
    Guard(DeathLine, a)
  elseif e == "CHAT_MSG_COMBAT_XP_GAIN" then
    local name = EB.Gains(a)
    if name then Guard(Death, name, "xp") end
  elseif e == "UPDATE_MOUSEOVER_UNIT" then
    Guard(Hover)
  elseif e == "PLAYER_LOGOUT" then
    Guard(LeaveTarget)
    Guard(Finish)
  elseif e == "CHAT_MSG_ADDON" then
    if a == EB.PREFIX and b and d then Guard(EB.Hear, b, d, c) end
  elseif e == "PARTY_MEMBERS_CHANGED" or e == "RAID_ROSTER_UPDATE" then
    Guard(EB.Roster)
  elseif e == "COMBAT_LOG_EVENT_UNFILTERED" then
    if select("#", ...) > 0 then Guard(LogEvent, a, b, c, d, ...)
    else Guard(LogEvent, a, b, c, d, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12) end
  elseif isLog[e] and a then
    Guard(WhoHit, e, a)
    if useLog == "chat" and target then
      Guard(function() Damage(EB.ReadLog(a, target.name) or 0) end)
    end
  end
end)

local nextTick, nextDraw = 0, 0
ev:SetScript("OnUpdate", function()
  if not DB or GetTime() < nextTick then return end
  nextTick = GetTime() + 0.1
  Guard(Watch)
  Guard(Draw)
  Guard(EB.Talk, GetTime())
  -- Right after a change, and once a second anyway, so an open book is never old.
  if EB.dirty or GetTime() >= nextDraw then
    EB.dirty, nextDraw = nil, GetTime() + 1
    Guard(EB.Changed)
  end
end)
