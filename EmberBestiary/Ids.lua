-- Ember Bestiary: creature numbers, the same in every language.
--
-- UnitGUID gives something like 0xF13000001E1A00B2C3. F130 means creature, the
-- next six digits are the kind of creature and the last six are this one animal.
-- The middle part is what an English and a Chinese client have in common.
--
-- beasts[name].ids = { [number] = true }. Several numbers can share one name.
-- DB.waiting[number] = { [level] = { lo, hi } } is health for creatures we were
-- told about in another language and haven't met, so we don't know their name.

local EB = EmberBestiary
local MOST = 20000
local names = {} -- number -> name in our own language
local waitingCount = 0

function EB.ReadGuid(guid)
  local _, _, hex = string.find(guid or "", "^0[xX][fF]13%x(%x%x%x%x%x%x)%x%x%x%x%x%x$")
  local n = hex and tonumber(hex, 16)
  if n and n > 0 then return n end
end

function EB.Id(unit) return UnitGUID and EB.ReadGuid(UnitGUID(unit)) end

function EB.StartIds()
  if type(EB.DB.waiting) ~= "table" then EB.DB.waiting = {} end
  for name, b in pairs(EB.DB.beasts) do
    for id in pairs(b.ids or {}) do names[id] = name end
  end
  for _ in pairs(EB.DB.waiting) do waitingCount = waitingCount + 1 end
end

function EB.NameOf(id) return names[id] end

function EB.ForgetIds(name)
  local b = EB.DB.beasts[name]
  for id in pairs(b and b.ids or {}) do names[id] = nil end
end

function EB.IdList(b)
  local t = {}
  for id in pairs(b.ids or {}) do table.insert(t, id) end
  table.sort(t)
  return t
end

-- Keeps the tightest range that others have told us.
function EB.Hint(e, lo, hi)
  if e.hintHi and hi - lo >= e.hintHi - e.hintLo then return false end
  local fresh = not EB.Estimate(e)
  e.hintLo, e.hintHi = lo, hi
  return fresh
end

function EB.AddId(name, id)
  local b = EB.Beast(name)
  b.ids = b.ids or {}
  b.ids[id] = true
  names[id] = name
  EB.dirty = true
  local w = EB.DB.waiting[id]
  if not w then return end
  for level, r in pairs(w) do
    b.levels[level] = b.levels[level] or {}
    EB.Hint(b.levels[level], r.lo, r.hi)
  end
  EB.DB.waiting[id] = nil
  waitingCount = waitingCount - 1
end

-- We see a creature ourselves. Pointing at it is enough to give waiting health a name.
function EB.Meet(unit)
  local id, name = EB.Id(unit), UnitName(unit)
  if not id or not name or names[id] == name then return end
  if EB.DB.beasts[name] or EB.DB.waiting[id] then EB.AddId(name, id) end
end

-- Returns true if it was new.
function EB.Wait(id, level, lo, hi)
  local w = EB.DB.waiting[id]
  if not w then
    if waitingCount >= MOST then return false end
    w = {}
    EB.DB.waiting[id] = w
    waitingCount = waitingCount + 1
  end
  local r = w[level]
  if r and hi - lo >= r.hi - r.lo then return false end
  w[level] = { lo = lo, hi = hi }
  return not r
end
