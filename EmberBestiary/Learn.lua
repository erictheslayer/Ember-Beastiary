-- Ember Bestiary: works out a creature's real maximum health.
--
-- The game only gives enemy health as a percentage, but it reports the size of
-- every hit. If 300 damage takes a creature from 100% to 80%, it has about 1500.
-- The percentage is rounded, so each look gives a range, not a number: the real
-- maximum lies between lo and hi. Every new look can only make the range
-- smaller, and so can every new fight with the same creature at the same level.

EmberBestiary = {}
local EB = EmberBestiary
local HUGE = 1e9
local ROUNDING = 1   -- a shown percentage can be off by up to this much
local USABLE = 0.15  -- show a number once the range is within 15% of the middle

-- full: we know the creature was untouched when we started counting
function EB.NewFight(percent, full)
  return { start = percent, full = full, last = percent, dealt = 0, before = 0, lo = 0, hi = HUGE }
end

local function Restart(f, percent)
  f.start, f.full, f.last, f.dealt, f.before, f.healed = percent, false, percent, 0, 0, nil
end

function EB.Hit(f, amount)
  f.before = f.dealt
  f.dealt = f.dealt + amount
end

function EB.Healed(f)
  f.healed = true
end

-- Take one look. Only call this when hits and percentage have both settled.
function EB.Look(f, percent, dead)
  if f.bad then return end
  -- Count afresh from here if it got health back (a reported heal can be bigger
  -- than what it really healed), or lost health to something we didn't see.
  if not dead and (f.healed or percent > f.last + ROUNDING or f.dealt <= 0 and percent < f.start) then
    return Restart(f, percent)
  end
  f.last = percent
  if f.dealt <= 0 or f.healed then return end
  local s = f.full and 0 or ROUNDING -- how far off the starting percentage can be
  local lo, hi = 0, HUGE
  if dead then
    -- alive before the last hit, dead after it
    lo = f.before / ((f.start + s) / 100)
    if f.start > s then hi = f.dealt / ((f.start - s) / 100) end
  else
    local lost = f.start - percent
    if lost < 0 then return end
    lo = f.dealt / ((lost + s + ROUNDING) / 100)
    if lost > s + ROUNDING then hi = f.dealt / ((lost - s - ROUNDING) / 100) end
  end
  lo, hi = math.max(lo, f.lo), math.min(hi, f.hi)
  if lo > hi + 1 then
    f.bad = true -- the looks contradict each other, so learn nothing from this fight
  else
    f.lo, f.hi = math.min(lo, hi), hi
  end
end

-- Both ranges at once, or nil when they can't both be right.
local function Overlap(a, b)
  local lo, hi = math.max(a.lo, b.lo), math.min(a.hi, b.hi)
  if lo <= hi then return lo, hi end
  if lo - hi <= 1 + hi * 0.002 then return hi, lo end
end

-- Add a finished fight to what is stored. One odd fight is ignored, but two in
-- a row that disagree mean the stored range is the wrong one.
function EB.Merge(e, f)
  if f.bad or f.hi >= HUGE then return false end
  if not e.hi then
    e.lo, e.hi, e.fights, e.odd = f.lo, f.hi, 1, 0
    return true
  end
  local lo, hi = Overlap(e, f)
  if lo then
    e.lo, e.hi, e.fights, e.odd = lo, hi, (e.fights or 0) + 1, 0
    return true
  end
  e.odd = (e.odd or 0) + 1
  if e.odd >= 2 then
    e.lo, e.hi, e.fights, e.odd = f.lo, f.hi, 1, 0
    return true
  end
  return false
end

-- Best number for the maximum, and how far off it can be (0.02 = 2%).
-- e is what is stored, f the fight going on. Either can be nil.
-- e.hintLo and e.hintHi come from someone else or from an older version. They're
-- only trusted while they fit what we measured ourselves.
local function Width(lo, hi) return (hi - lo) / (hi + lo) end

function EB.Estimate(e, f)
  local lo, hi
  local hint = e and e.hintHi and { lo = e.hintLo, hi = e.hintHi }
  if f and (f.bad or f.hi >= HUGE) then f = nil end
  if e and not e.hi then e = nil end
  if e and f then
    lo, hi = Overlap(e, f)
    if not lo then lo, hi = e.lo, e.hi end
  elseif e or f then
    lo, hi = (e or f).lo, (e or f).hi
  end
  if hint and (not lo or Overlap(hint, { lo = lo, hi = hi }) and Width(hint.lo, hint.hi) < Width(lo, hi)) then
    lo, hi = hint.lo, hint.hi
  end
  if not lo then return end
  local mid = (lo + hi) / 2
  local off = (hi - lo) / 2 / mid
  if off > USABLE then return end
  if hi - lo <= 1 then return math.floor(hi), 0 end
  return math.floor(mid + 0.5), off
end

-- Health right now. The hits are finer than the percentage, but the percentage
-- wins if the two disagree.
function EB.Current(max, percent, f)
  if percent >= 100 then return max end
  if percent <= 0 then return 0 end
  local low, high = max * (percent - ROUNDING) / 100, max * (percent + ROUNDING) / 100
  if f and f.full and not f.bad and not f.healed then
    local now = max - f.dealt
    if now >= low and now <= high and now >= 1 then return math.floor(now + 0.5) end
  end
  return math.max(1, math.floor(max * percent / 100 + 0.5))
end
