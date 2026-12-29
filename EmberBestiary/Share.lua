-- Ember Bestiary: sharing with other players.
--
-- Copies in the same party or raid talk over the hidden addon channel:
--   Q;name;level                       who knows this creature?
--   R;name;level;lo;hi;rank;kind;zone;numbers  its health is between lo and hi
--   I;number;level                     the same as Q, by creature number (see Ids.lua)
--   H;version;ask                      hello. ask = 1 wants a hello back
--   B~record~record~...                a piece of my whole book
--   E;count                            that was all of it
-- A record is name;level;lo;hi;rank;kind;zone;numbers, with lo and hi empty if
-- unknown. Numbers are what other languages know the creature by, like 7885,7886.
-- Exported text is the same records in one long line.
--
-- Only health you measured yourself is passed on, so a mistake can't travel.
-- Kills are your own and are never sent.

local EB = EmberBestiary
local T = EB.T
EB.PREFIX = "EMBERBEAST"
local LINE = 230         -- bytes in one message
local GAP = 0.25         -- seconds between messages
local AGAIN = 120        -- seconds before the whole book is sent by itself again
local PART = 200         -- creatures in one piece of exported text
local IDS = 4            -- creature numbers in one record
local MOST = 20000       -- names the book may grow to from other players

local queue, bulk = {}, {}
local nextSend = 0
local asked, answer = {}, {}
local greeted, peers, sentTo = {}, {}, {} -- names of players
local helloAt, bookAt, lastBook, manual
local incoming = {}      -- sender -> { got, new, other, waiting }
local foreign = {}       -- players we said that about

local function Clean(s) return (string.gsub(tostring(s or ""), "[;|~\1-\31\127]", "")) end
local function Key(name, level) return Clean(name) .. ";" .. level end
local function Channel()
  if (GetNumRaidMembers() or 0) > 0 then return "RAID" end
  if (GetNumPartyMembers() or 0) > 0 then return "PARTY" end
end

local function Send(line)
  if Channel() and #queue < 20 then table.insert(queue, string.sub(line, 1, LINE)) end
end

---------------------------------------------------------------- records
local RANKS = { elite = "e", rare = "r", rareelite = "x", worldboss = "b" }
local RANK_NAMES = { e = "elite", r = "rare", x = "rareelite", b = "worldboss" }

local function Record(name, level)
  local b, e = EB.DB.beasts[name], EB.Stored(name, level)
  local lo, hi = "", ""
  if e and e.hi and EB.Estimate({ lo = e.lo, hi = e.hi }) then
    lo, hi = math.floor(e.lo), math.ceil(e.hi)
  end
  local ids = EB.IdList(b)
  return table.concat({ Clean(name), level, lo, hi, RANKS[b.rank or ""] or "", Clean(b.kind), Clean(b.zone),
    table.concat(ids, ",", 1, math.min(#ids, IDS)) }, ";"), lo ~= ""
end

-- Puts one record in the book. Returns nil if it makes no sense or can't be
-- matched, otherwise true, and true again if it told us something new. The third
-- is "waiting" for a creature we haven't met, or "other" if there was no way to
-- match a name in another language.
local function Take(record)
  local f = {}
  for part in string.gmatch(record .. ";", "([^;]*);") do table.insert(f, part) end
  local name, level, lo, hi = f[1], tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
  if not name or name == "" or string.len(name) > 60 then return end
  if not (level and level >= -1 and level <= 99) or level ~= math.floor(level) then return end
  if lo or hi then
    -- asked this way round, "nan" is refused too
    if not (lo and hi and lo >= 0 and hi >= 1 and hi <= 50000000 and lo <= hi) then return end
    if not EB.Estimate({ lo = lo, hi = hi }) then return end
  end
  local ids = {}
  for n in string.gmatch(f[8] or "", "%d+") do
    n = tonumber(n)
    if n >= 1 and n <= 16777215 and #ids < IDS then table.insert(ids, n) end
  end

  local same = EB.SameLanguage(name)
  if not same then
    if not ids[1] then return nil, nil, "other" end
    name = nil
    for _, id in ipairs(ids) do name = name or EB.NameOf(id) end
    if not name then
      local new = false
      if lo then
        for _, id in ipairs(ids) do new = EB.Wait(id, level, lo, hi) or new end
      end
      return true, new, "waiting"
    end
  end

  local fresh = false
  if not EB.DB.beasts[name] then
    local n = 0
    for _ in pairs(EB.DB.beasts) do n = n + 1 end
    if n >= MOST then return end
    fresh = true
  end
  local b = EB.Beast(name)
  b.rank = b.rank or RANK_NAMES[f[5] or ""] or nil
  if same then -- the type and zone are words too, so only take our own language's
    b.kind = b.kind or f[6] ~= "" and f[6] and string.sub(f[6], 1, 40) or nil
    b.zone = b.zone or f[7] ~= "" and f[7] and string.sub(f[7], 1, 60) or nil
    if not b.ids then
      for _, id in ipairs(ids) do if not EB.NameOf(id) then EB.AddId(name, id) end end
    end
  end
  local e = b.levels[level]
  if not e then
    e = {}
    b.levels[level] = e
    fresh = true
  end
  if lo and EB.Hint(e, lo, hi) then fresh = true end
  EB.dirty = true
  return true, fresh
end

-- Everything in the book, sorted, as records.
local function Records()
  local list, known = {}, 0
  for name, b in pairs(EB.DB.beasts) do
    for level in pairs(b.levels) do
      local r, health = Record(name, level)
      table.insert(list, r)
      if health then known = known + 1 end
    end
  end
  table.sort(list)
  return list, known
end

---------------------------------------------------------------- one creature at a time
function EB.Tell(name, level)
  local e = EB.Stored(name, level)
  if not Channel() or not e then return end
  local r, health = Record(name, level)
  if health then Send("R;" .. r) end
end

function EB.Ask(name, level)
  local _, off = EB.Estimate(EB.Stored(name, level))
  if off and off <= 0.01 or not Channel() then return end
  local key = Key(name, level)
  if asked[key] and GetTime() - asked[key] < 300 then return end
  asked[key] = GetTime()
  Send("Q;" .. key)
  local id = EB.IdList(EB.DB.beasts[name])[1]
  if id then Send("I;" .. id .. ";" .. level) end
end

---------------------------------------------------------------- the whole book
local function Pack(list)
  local t, line = {}, "B"
  for _, r in ipairs(list) do
    if string.len(r) < LINE - 2 then
      if string.len(line) + 1 + string.len(r) > LINE then
        table.insert(t, line)
        line = "B"
      end
      line = line .. "~" .. r
    end
  end
  if line ~= "B" then table.insert(t, line) end
  table.insert(t, "E;" .. #list)
  return t
end

local function SendBook(channel)
  local list = Records()
  bulk = Pack(list)
  bulk.channel = channel -- nil means the party or raid
  if not channel then
    for name in pairs(peers) do sentTo[name] = true end
    lastBook = GetTime()
  end
  return #list, math.ceil(#bulk * GAP)
end

local function Members()
  local t = {}
  local raid = GetNumRaidMembers() or 0
  local kind, n = raid > 0 and "raid" or "party", raid > 0 and raid or GetNumPartyMembers() or 0
  for i = 1, n do
    local name = UnitName(kind .. i)
    if name and name ~= UnitName("player") then t[name] = true end
  end
  return t
end

function EB.GroupHas(name) return Members()[name] end

-- Does a chat line start with somebody in our group? "Dave hits", "Dave's Fireball"
function EB.GroupIn(line)
  for name in pairs(Members()) do
    if string.find(line, name, 1, true) == 1 then return true end
  end
  return false
end

-- Someone joined or left.
function EB.Roster()
  if not EB.DB then return end
  local now = Members()
  for name in pairs(greeted) do
    if not now[name] then greeted[name], peers[name], incoming[name] = nil, nil, nil end
  end
  if not Channel() then
    queue, answer, helloAt, bookAt = {}, {}, nil, nil
    if not bulk.channel then bulk = {} end
    return
  end
  for name in pairs(now) do
    if not greeted[name] then
      greeted[name] = true
      if EB.DB.sync then helloAt = GetTime() + 2 + math.random() * 2 end
    end
  end
end

-- /beast sync: send mine now, and ask everybody for theirs.
function EB.Sync()
  if not Channel() then
    return EB.Say(T("you're not in a party or raid. Join one with somebody who has Ember Bestiary, or type /beast guild to send your book to your guild."))
  end
  manual = GetTime()
  sentTo = {}
  queue = {}
  Send("H;" .. EB.VERSION .. ";2")
  local n, seconds = SendBook()
  EB.Say(T("sending %d creatures to your group, about %d seconds. It pauses while you fight.", n, seconds))
end

function EB.SyncGuild()
  if not (IsInGuild and IsInGuild()) then return EB.Say(T("you're not in a guild.")) end
  if bulk[1] then return EB.Say(T("still sending, try again in a moment.")) end
  local n, seconds = SendBook("GUILD")
  EB.Say(T("sending %d creatures to guild members who are online and have the addon, about %d seconds.", n, seconds))
end

local function Book(line, sender)
  local t = incoming[sender]
  if not t then
    t = { got = 0, new = 0, other = 0, waiting = 0 }
    incoming[sender] = t
  end
  for r in string.gmatch(string.sub(line, 3), "[^~]+") do
    local ok, fresh, how = Take(r)
    if how == "other" then t.other = t.other + 1 end
    if ok then t.got = t.got + 1 end
    if fresh then
      if how == "waiting" then t.waiting = t.waiting + 1 else t.new = t.new + 1 end
    end
  end
end

local function BookDone(sender)
  local t = incoming[sender]
  incoming[sender] = nil
  if not t then return end
  if t.new > 0 or t.waiting > 0 then
    if t.new > 0 then EB.Say(T("got %d new creatures or levels from %s.", t.new, sender)) end
    if t.waiting > 0 then
      EB.Say(T("got health for %d creatures from %s, who plays in another language. You'll see it when you meet them.", t.waiting, sender))
    end
  elseif t.got == 0 and t.other > 0 then
    if not foreign[sender] then
      foreign[sender] = true -- once is enough
      EB.Say(T("%s plays in another language and sent creatures without an ID, so they can't be matched. An ID is added when a creature is met again.", sender))
    end
  elseif manual and GetTime() - manual < 600 then
    EB.Say(T("%s had nothing you didn't know.", sender))
  end
  if EB.Changed then EB.Changed() end
end

function EB.Hear(line, sender, channel)
  if sender == UnitName("player") then return end
  local inGroup = Members()[sender]
  local what = string.sub(line, 1, 2)
  -- the server says which channel it came through, so GUILD means a guild member
  if what == "B~" or what == "E;" then
    if inGroup or channel == "GUILD" then
      if what == "B~" then Book(line, sender) else BookDone(sender) end
    end
    return
  end
  if not inGroup then return end
  if what == "H;" then
    local _, _, ask = string.find(line, "^H;[^;]*;(%d)")
    peers[sender] = true
    if ask == "2" then sentTo[sender] = nil end -- they pressed Sync
    if not EB.DB.sync and ask ~= "2" then return end
    if ask == "1" then Send("H;" .. EB.VERSION .. ";0") end
    if not sentTo[sender] and not bookAt then
      bookAt = GetTime() + 2 + math.random() * 3
      if ask ~= "2" and lastBook then bookAt = math.max(bookAt, lastBook + AGAIN) end
    end
  elseif what == "Q;" or what == "I;" then
    -- wait a moment, so that not everybody answers at once
    local _, _, name, level = string.find(line, "^%u;([^;]+);(%-?%d+)$")
    if what == "I;" then name = EB.NameOf(tonumber(name) or 0) end
    level = tonumber(level)
    if name and EB.Stored(name, level) then
      answer[Key(name, level)] = { at = GetTime() + 0.3 + math.random() * 1.2, name = name, level = level }
    end
  elseif what == "R;" then
    local r = string.sub(line, 3)
    if Take(r) then
      local _, _, name, level = string.find(r, "^([^;]+);(%-?%d+);")
      if name then answer[name .. ";" .. level] = nil end
    end
  end
end

-- Called ten times a second: sends one message at a time.
function EB.Talk(now)
  for key, a in pairs(answer) do
    if now >= a.at then
      answer[key] = nil
      EB.Tell(a.name, a.level)
    end
  end
  if helloAt and now >= helloAt then
    helloAt = nil
    Send("H;" .. EB.VERSION .. ";1")
  end
  if bookAt and now >= bookAt and not bulk[1] then
    bookAt = nil
    SendBook()
  end
  if now < nextSend then return end
  local line, channel
  if queue[1] then
    line, channel = table.remove(queue, 1), Channel()
  elseif bulk[1] and not UnitAffectingCombat("player") then
    channel = bulk.channel or Channel()
    bulk.at = (bulk.at or 0) + 1
    line = bulk[bulk.at]
    if bulk.at >= #bulk then bulk = {} end
  end
  if line and channel then
    nextSend = now + GAP
    pcall(SendAddonMessage, EB.PREFIX, line, channel)
  end
end

---------------------------------------------------------------- text to copy and paste
-- Returns a list of texts. Each one can be imported on its own.
function EB.Export()
  local list, known = Records()
  local parts = {}
  for from = 1, #list, PART do
    local t = {}
    for i = from, math.min(#list, from + PART - 1) do table.insert(t, list[i]) end
    table.insert(parts, "EmberBestiary1~" .. table.concat(t, "~") .. "~END" .. #t .. "~")
  end
  return parts, #list, known
end

-- Returns how many were read and how many were new, or nil and what's wrong.
-- Then true if some of the text is missing, how many in another language couldn't
-- be matched, and how many are waiting to be met.
function EB.Import(text)
  text = string.gsub(text or "", "[\1-\31\127|]", "")
  if not string.find(text, "EmberBestiary1~", 1, true) then
    return nil, T("That isn't text from Ember Bestiary's Export.")
  end
  local got, new, seen, expected, others, waiting = 0, 0, 0, 0, 0, 0
  local open = 0
  for r in string.gmatch(text, "[^~]+") do
    local _, _, n = string.find(r, "^END(%d+)$")
    if n then
      expected, open = expected + tonumber(n), open - 1
    elseif string.find(r, "EmberBestiary1$") then
      open = open + 1
    else
      seen = seen + 1
      local ok, fresh, how = Take(r)
      if how == "other" then others = others + 1 end
      if how == "waiting" then waiting = waiting + 1 end
      if ok then got = got + 1 end
      if fresh then new = new + 1 end
    end
  end
  return got, new, open ~= 0 or seen < expected, others, waiting
end
