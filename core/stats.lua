-- EGM core: statistics. Pure calculation from the derived orders, deliveries, listings and offers (nothing is stored or sent).
-- Two sides with the same figures: g = the whole guild, y = "You" (this character). Runs in steps (C.start / C.step), so the
-- window stays smooth; C.item(id) are cheap per-item figures for tooltips.
-- A "case" is one wish of a buyer: an order with everything it was changed into (edits, accepted offers, relists). So a changed
-- order is never counted as cancelled, and goods wanted once are counted once.
EGM = EGM or {}
local C = {}
EGM.StatCalc = C

C.MIN = 3                   -- below this many cases a share or a time says nothing ("too few trades yet")
C.TOO_FEW = "too few trades yet"
C.SETTLE = 3 * 86400        -- an unpaid C.O.D. goes back after 3 days: later without any word = "unknown"
C.WITHIN = { 3600, 6 * 3600, 24 * 3600, 48 * 3600, 168 * 3600 }
C.BUCKET = 300              -- waiting times of goods are counted in steps of 5 minutes

-- groups of goods ---------------------------------------------------------------------------------------------
C.GROUPS = { { "cons", "Consumables" }, { "trade", "Trade Goods" }, { "recipe", "Recipes" }, { "weapon", "Weapons" },
  { "armor", "Armor" }, { "bag", "Containers & Ammo" }, { "misc", "Misc" } }
local BY_CLASS = { [0] = "cons", [1] = "bag", [2] = "weapon", [4] = "armor", [6] = "bag", [7] = "trade", [9] = "recipe", [11] = "bag" }
local GNAME = {}
for i = 1, table.getn(C.GROUPS) do GNAME[C.GROUPS[i][1]] = C.GROUPS[i][2] end
function C.groupName(k) return GNAME[k] or "Misc" end

local profOf, clsOf
local function prepGroups()
  if profOf then return end
  profOf, clsOf = {}, {}
  for prof, ids in pairs(EGM.ItemProf or {}) do
    for i = 1, table.getn(ids) do
      local t = profOf[ids[i]]
      if not t then t = {}; profOf[ids[i]] = t end
      t[prof] = true
    end
  end
  local db = EGM.ItemDB
  if db and db.cls then for i = 1, db.n do clsOf[db.id[i]] = db.cls[i] end end
end
-- professions that have trade goods, sorted by name
function C.professions()
  local out = {}
  for prof in pairs(EGM.ItemProf or {}) do table.insert(out, prof) end
  table.sort(out)
  return out
end
function C.groupOf(item)
  prepGroups()
  local c = clsOf[item]
  -- reagents and odds and ends that a profession uses (elemental earth, scales, oil) are trade goods
  if (c == 3 or c == 5 or c == 15 or c == nil) and profOf[item] then return "trade" end
  return c and BY_CLASS[c] or "misc"
end
function C.usedBy(item, prof)
  prepGroups()
  local t = profOf[item]
  return t and t[prof] and true or false
end
function C.matches(filter, item)
  if not filter or not filter.group then return true end
  if C.groupOf(item) ~= filter.group then return false end
  return not (filter.group == "trade" and filter.prof) or C.usedBy(item, filter.prof)
end

-- text helpers ------------------------------------------------------------------------------------------------
function C.timeText(s)
  if not s then return "-" end
  if s < 60 then return "<1m" end
  if s < 3600 then return math.floor(s / 60 + 0.5) .. "m" end
  if s < 48 * 3600 then return string.format("%.1fh", s / 3600) end
  return string.format("%.1fd", s / 86400)
end
-- short money for an axis: "12.5g", "40s", "5c"
function C.coins(c)
  if c >= 10000 then
    local g = c / 10000
    if g >= 100 then return math.floor(g + 0.5) .. "g" end
    return (string.gsub(string.format("%.1f", g), "%.0$", "")) .. "g"
  end
  if c >= 100 then return math.floor(c / 100 + 0.5) .. "s" end
  return math.floor(c + 0.5) .. "c"
end
local function pct(x) return math.floor(x * 100 + 0.5) .. "%" end

-- cases -------------------------------------------------------------------------------------------------------
local function parentOf(o)
  if o.prevOrder then return EGM.Orders.get(o.prevOrder) end
  if o.bid then
    local of = EGM.Orders.offer(o.bid)
    -- only a real accept: the buyer's own answer names exactly this order
    if of and of.state == "accepted" and of.noid == o.oid and of.buyer == o.buyer then return EGM.Orders.get(of.oid) end
  end
  return nil
end
function C.rootOf(o)
  local n = 0
  local p = parentOf(o)
  while p and p.buyer == o.buyer and p ~= o and n < 50 do o = p; n = n + 1; p = parentOf(o) end
  return o
end
-- the amount an order adds to what was wanted: a replaced one only what was sent on it (the rest is in its successor)
local function wantedOf(o)
  local sent = o.paid + o.transit
  if o.replacedBy then return sent end
  return math.max(o.qty, sent)
end
local function addOrder(cases, caseList, o)
  if o.suspect then return end
  local r = C.rootOf(o)
  if r.suspect then r = o end
  local c = cases[r.oid]
  if not c then
    c = { root = r, oid = r.oid, buyer = r.buyer, item = r.item, name = r.name, created = r.created, wanted = 0, sent = 0, paid = 0,
      value = 0, open = 0, openVal = 0, live = false, ships = {}, lid = r.lid, craft = r.craft and true or false, mats = r.mats and true or false,
      last = r }
    cases[r.oid] = c
    table.insert(caseList, c)
  end
  local w = wantedOf(o)
  c.wanted = c.wanted + w
  c.sent = c.sent + o.paid + o.transit
  c.paid = c.paid + o.paid
  c.value = c.value + w * o.price
  if o.open > 0 then c.open = c.open + o.open; c.openVal = c.openVal + o.open * o.price end
  if o.state == "open" or o.state == "transit" then c.live = true end
  if o.created >= c.last.created and not o.replacedBy then c.last = o end
  for i = 1, table.getn(o.ships) do table.insert(c.ships, { s = o.ships[i], o = o }) end
end
-- outcome: open | fulfilled | partly | expired | cancelled; first delivery; waiting time of the goods
local function closeCase(c, now)
  if c.sent >= c.wanted and c.wanted > 0 then c.outcome = "fulfilled"
  elseif c.live then c.outcome = "open"
  elseif c.sent > 0 then c.outcome = "partly"
  elseif c.last.state == "cancelled" then c.outcome = "cancelled"
  else c.outcome = "expired" end
  for i = 1, table.getn(c.ships) do
    local s = c.ships[i].s
    if not s.returned and (not c.first or s.at < c.first) then c.first = s.at end
  end
  if c.first then c.wait = math.max(0, c.first - c.created) end
  c.finished = c.outcome ~= "open"
  c.share = c.wanted > 0 and math.min(1, c.sent / c.wanted) or 0
  c.age = math.max(0, now - c.created)
  -- plain buy orders (with their accepted offers) are what the efficiency figures are about
  c.kind = c.lid and "purchase" or c.craft and "craft" or "order"
end

-- one side's sums
local function newAcc()
  local a = { within = {}, hist = {}, histCases = 0, histMax = 0 }
  for i = 1, table.getn(C.WITHIN) do a.within[i] = { n = 0, sum = 0 } end
  local lists = { "firsts", "pays", "opens", "purWait", "listFirst", "answers", "deltas", "crWait", "fees" }
  for i = 1, table.getn(lists) do a[lists[i]] = {} end
  local sums = { "cases", "casesVal", "finished", "share", "fulfilled", "partly", "expired", "cancelled", "open", "openVal", "orders", "deliveries",
    "paidN", "paidVal", "boughtN", "boughtVal", "soldN", "soldVal", "settled", "recorded", "returned", "unknown", "onway", "ahX", "ahY", "ahPaid",
    "ahWorth", "purN", "purFin", "purShare", "listN", "listEnd", "listShare", "listHit", "listVal", "offN", "offAcc", "offDec", "offNone",
    "offWait", "offGot", "crN", "crFin", "crShare", "feeVal", "feeN", "jobN", "jobVal", "demandN", "demandVal", "saleN", "saleVal" }
  for i = 1, table.getn(sums) do a[sums[i]] = 0 end
  return a
end

local function addCase(a, c)
  a.cases = a.cases + 1
  a.casesVal = a.casesVal + c.value
  if c.outcome == "open" then a.open = a.open + 1; a.openVal = a.openVal + c.openVal end
  if c.kind == "purchase" then
    a.purN = a.purN + 1
    if c.finished then a.purFin = a.purFin + 1; a.purShare = a.purShare + c.share end
    if c.wait then table.insert(a.purWait, c.wait) end
    return
  end
  if c.kind == "craft" then
    a.crN = a.crN + 1
    if c.finished then a.crFin = a.crFin + 1; a.crShare = a.crShare + c.share end
    if c.wait then table.insert(a.crWait, c.wait) end
    return
  end
  a.orders = a.orders + 1
  if c.finished then
    a.finished = a.finished + 1
    a.share = a.share + c.share
    a[c.outcome] = a[c.outcome] + 1
  end
  if c.wait then table.insert(a.firsts, c.wait) end
  -- "x % of the goods within y hours": every order weighs the same, whatever its size; an open order counts once it is old enough
  if c.wanted > 0 then
    for k = 1, table.getn(C.WITHIN) do
      local w = a.within[k]
      if c.finished or c.age >= C.WITHIN[k] then
        local q = 0
        for i = 1, table.getn(c.ships) do
          local s = c.ships[i].s
          if not s.returned and s.at - c.created <= C.WITHIN[k] then q = q + s.qty end
        end
        w.n = w.n + 1
        w.sum = w.sum + math.min(1, q / c.wanted)
      end
    end
    if c.finished then
      a.histCases = a.histCases + 1
      for i = 1, table.getn(c.ships) do
        local s = c.ships[i].s
        if not s.returned then
          local b = math.floor(math.max(0, s.at - c.created) / C.BUCKET)
          a.hist[b] = (a.hist[b] or 0) + s.qty / c.wanted
          if b > a.histMax then a.histMax = b end
        end
      end
    end
  end
end

-- an AH price noted with the order that can be compared: sane, and not a crafting fee
local function ahOf(o)
  local ah = o.ah
  if not ah or o.mats or o.price < 1 or ah < o.price / 20 or ah > o.price * 20 then return nil end
  return ah
end
C.ahOf = ahOf

-- one delivery; buyer = this side bought it, seller = this side sold it (guild: both)
local function addShip(a, s, o, buyer, seller, now)
  if buyer then
    a.deliveries = a.deliveries + 1
    if s.paid then
      a.recorded = a.recorded + 1; a.settled = a.settled + 1
      if s.seen and not s.paidBySeller then table.insert(a.pays, math.max(0, s.paid - s.seen)) end
      if not o.mats then
        a.ahY = a.ahY + 1
        local ah = ahOf(o)
        if ah then a.ahX = a.ahX + 1; a.ahPaid = a.ahPaid + o.price * s.qty; a.ahWorth = a.ahWorth + ah * s.qty end
      end
    elseif s.returned then a.returned = a.returned + 1; a.settled = a.settled + 1
    elseif now - s.at >= C.SETTLE then a.unknown = a.unknown + 1; a.settled = a.settled + 1
    else a.onway = a.onway + 1 end
    if s.seen then table.insert(a.opens, math.max(0, s.seen - s.at)) end
  end
  if s.paid then
    local v = s.cod or 0
    a.paidN = a.paidN + 1; a.paidVal = a.paidVal + v
    if buyer then a.boughtN = a.boughtN + 1; a.boughtVal = a.boughtVal + v end
    if seller then
      a.soldN = a.soldN + 1; a.soldVal = a.soldVal + v
      if o.craft then
        a.jobN = a.jobN + 1; a.jobVal = a.jobVal + v
        if o.mats then a.feeN = a.feeN + 1; a.feeVal = a.feeVal + v; table.insert(a.fees, o.price) end
      end
    end
  end
end

local function newItem(id, name)
  local function side() return { n = 0, qty = 0, value = 0, cases = 0, fin = 0, share = 0, ahX = 0, ahPaid = 0, ahWorth = 0 } end
  return { id = id, name = name, group = C.groupOf(id), g = side(), y = side(), trades = {} }
end
local function itemTrade(t, s, o)
  t.n = t.n + 1; t.qty = t.qty + s.qty; t.value = t.value + o.price * s.qty
  if not t.min or o.price < t.min then t.min = o.price end
  if not t.max or o.price > t.max then t.max = o.price end
  if not t.lastAt or s.at > t.lastAt then t.lastAt, t.last = s.at, o.price end
  local ah = ahOf(o)
  if ah then t.ahX = t.ahX + 1; t.ahPaid = t.ahPaid + o.price * s.qty; t.ahWorth = t.ahWorth + ah * s.qty end
end

-- job ---------------------------------------------------------------------------------------------------------
-- filter = { days = 7 | 30 | nil (all), group = key | nil, prof = name | nil }
function C.start(filter)
  filter = filter or {}
  local now = EGM.Util.now()
  local job = { filter = filter, now = now, since = filter.days and now - filter.days * 86400 or 0, me = EGM.Util.player(), phase = 1, i = 1,
    orders = EGM.Orders.list(), listings = EGM.Listings.list(), offers = EGM.Orders.offers(),
    cases = {}, caseList = {}, items = {}, g = newAcc(), y = newAcc(), turn = {}, mine = {}, sells = {}, done = false }
  job.total = 2 * table.getn(job.orders) + table.getn(job.listings) + table.getn(job.offers) + 20
  job.count = 0
  return job
end
local function itemOf(job, id, name)
  local it = job.items[id]
  if not it then it = newItem(id, name); job.items[id] = it end
  return it
end

local function stepCase(job, c)
  if c.wanted < 1 then return end -- everything went into a successor that is not shown
  closeCase(c, job.now)
  local mineB = c.buyer == job.me
  local inTime = c.created >= job.since
  if inTime then
    addCase(job.g, c)
    if mineB then addCase(job.y, c); table.insert(job.mine, c) end
    local it = itemOf(job, c.item, c.name)
    local function add(t)
      t.cases = t.cases + 1
      if c.finished then t.fin = t.fin + 1; t.share = t.share + c.share end
    end
    add(it.g)
    if mineB then add(it.y) end
  end
  for k = 1, table.getn(c.ships) do
    local s, o = c.ships[k].s, c.ships[k].o
    if s.at >= job.since then
      local mineS = s.seller == job.me
      addShip(job.g, s, o, true, true, job.now)
      if mineB or mineS then addShip(job.y, s, o, mineB, mineS, job.now) end
      if mineS then table.insert(job.sells, { s = s, o = o, c = c }) end
      if s.paid then
        local v = s.cod or 0
        job.turn[c.buyer] = (job.turn[c.buyer] or 0) + v
        if s.seller then job.turn[s.seller] = (job.turn[s.seller] or 0) + v end
        if not o.mats then
          local it = itemOf(job, o.item, o.name)
          itemTrade(it.g, s, o)
          if mineB or mineS then itemTrade(it.y, s, o) end
          table.insert(it.trades, { at = s.at, price = o.price, qty = s.qty, mine = mineB or mineS })
        end
      end
    end
  end
end

local function stepListing(job, l)
  if l.suspect or not C.matches(job.filter, l.item) then return end
  local mine = l.seller == job.me
  if l.state == "open" then
    job.g.saleN = job.g.saleN + 1; job.g.saleVal = job.g.saleVal + l.avail * l.price
    if mine then job.y.saleN = job.y.saleN + 1; job.y.saleVal = job.y.saleVal + l.avail * l.price end
  end
  -- a changed listing: what was bought from it is counted, the rest is in its successor
  if l.created < job.since or (l.replacedBy and not l.orders[1]) then return end
  local function add(a)
    a.listN = a.listN + 1
    a.listVal = a.listVal + (l.replacedBy and l.reserved or l.qty) * l.price
    if l.orders[1] then
      a.listHit = a.listHit + 1
      table.insert(a.listFirst, math.max(0, l.orders[1].created - l.created))
    end
    if l.state ~= "open" then
      a.listEnd = a.listEnd + 1
      a.listShare = a.listShare + ((l.replacedBy and 1) or math.min(1, l.reserved / l.qty))
    end
  end
  add(job.g)
  if mine then add(job.y) end
end

local function stepOffer(job, of)
  if not of.item or not C.matches(job.filter, of.item) or of.at < job.since or of.state == "superseded" then return end
  local o = EGM.Orders.get(of.oid)
  if not o or o.suspect then return end
  local function add(a)
    a.offN = a.offN + 1
    if of.state == "accepted" then a.offAcc = a.offAcc + 1
    elseif of.state == "declined" then a.offDec = a.offDec + 1
    elseif of.state == "pending" then a.offWait = a.offWait + 1
    else a.offNone = a.offNone + 1 end
    if of.answered and (of.state == "accepted" or of.state == "declined") then table.insert(a.answers, math.max(0, of.answered - of.at)) end
    if not o.craft and o.price > 0 then table.insert(a.deltas, (of.price - o.price) / o.price) end
  end
  add(job.g)
  if of.seller == job.me then add(job.y) end
  if of.buyer == job.me then job.y.offGot = job.y.offGot + 1 end
  job.g.offGot = job.g.offGot + 1
end

local function stepOrder(job, o)
  if not C.matches(job.filter, o.item) then return end
  -- what is wanted right now, whatever the period
  if o.state == "open" and o.open > 0 and not o.seller and not o.suspect then
    job.g.demandN = job.g.demandN + 1; job.g.demandVal = job.g.demandVal + o.open * o.price
    if o.buyer == job.me then job.y.demandN = job.y.demandN + 1; job.y.demandVal = job.y.demandVal + o.open * o.price end
  end
  addOrder(job.cases, job.caseList, o)
end

-- sorting is split up: one list per step
local SORTED = { "firsts", "pays", "opens", "purWait", "listFirst", "answers", "deltas", "crWait", "fees" }
local function finishItems(job)
  job.itemList, job.groups = {}, {}
  for id, it in pairs(job.items) do
    table.insert(job.itemList, it)
    local grp = job.groups[it.group]
    if not grp then grp = newItem(0, C.groupName(it.group)); grp.group = it.group; job.groups[it.group] = grp end
    local sides = { "g", "y" }
    for k = 1, 2 do
      local a, b = grp[sides[k]], it[sides[k]]
      a.n = a.n + b.n; a.qty = a.qty + b.qty; a.value = a.value + b.value
      a.cases = a.cases + b.cases; a.fin = a.fin + b.fin; a.share = a.share + b.share
      a.ahX = a.ahX + b.ahX; a.ahPaid = a.ahPaid + b.ahPaid; a.ahWorth = a.ahWorth + b.ahWorth
    end
  end
  table.sort(job.itemList, function(a, b)
    if a.g.value ~= b.g.value then return a.g.value > b.g.value end
    if a.g.cases ~= b.g.cases then return a.g.cases > b.g.cases end
    return a.id < b.id
  end)
  job.active = {}
  for name, v in pairs(job.turn) do table.insert(job.active, { name = name, value = v }) end
  table.sort(job.active, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.name < b.name end)
end

-- at most n units of work; returns true when the job is finished
function C.step(job, n)
  while n > 0 and not job.done do
    n = n - 1
    job.count = job.count + 1
    local list = (job.phase == 1 and job.orders) or (job.phase == 2 and job.caseList) or (job.phase == 3 and job.listings) or
      (job.phase == 4 and job.offers) or nil
    if list then
      local e = list[job.i]
      job.i = job.i + 1
      if not e then job.phase, job.i = job.phase + 1, 1
      elseif job.phase == 1 then stepOrder(job, e)
      elseif job.phase == 2 then stepCase(job, e)
      elseif job.phase == 3 then stepListing(job, e)
      else stepOffer(job, e) end
    elseif job.phase == 5 then
      local k = SORTED[math.floor((job.i + 1) / 2)]
      if not k then job.phase, job.i = 6, 1
      else
        table.sort(math.mod(job.i, 2) == 1 and job.g[k] or job.y[k])
        job.i = job.i + 1
        n = 0 -- a sort is a step of its own
      end
    elseif job.phase == 6 then
      table.sort(job.mine, function(a, b) if a.created ~= b.created then return a.created > b.created end return a.oid < b.oid end)
      table.sort(job.sells, function(a, b) if a.s.at ~= b.s.at then return a.s.at > b.s.at end return a.s.sid < b.s.sid end)
      job.phase = 7
      n = 0
    else
      finishItems(job)
      job.done = true
    end
  end
  return job.done
end
function C.progress(job) if job.done then return 1 end return math.min(0.99, job.count / job.total) end
function C.run(filter)
  local job = C.start(filter)
  while not C.step(job, 100000) do end
  return job
end

-- value of the p-th share (0..1) of a sorted list, interpolated between its neighbours; nil when empty
function C.quantile(list, p)
  local n = table.getn(list)
  if n == 0 then return nil end
  local x = 1 + (n - 1) * p
  local lo = math.floor(x)
  if lo >= n then return list[n] end
  return list[lo] + (list[lo + 1] - list[lo]) * (x - lo)
end
-- seconds until the share p of the goods of the finished orders was sent; nil + the share that was ever reached
function C.goodsTime(a, p)
  if a.histCases == 0 then return nil, 0 end
  local sum, need = 0, p * a.histCases
  for b = 0, a.histMax do
    sum = sum + (a.hist[b] or 0)
    if sum >= need - 0.000001 then return (b + 1) * C.BUCKET, p end
  end
  return nil, sum / a.histCases
end

-- rows: what the window shows ---------------------------------------------------------------------------------
-- cell: { text, n (case text), frac (0..1 = bar) }; row: { label, g, y, tip = {lines}, head = section title, key, item }
local function cases(n, one, many) return n .. " " .. (n == 1 and (one or "case") or (many or "cases")) end
local function few(n, one, many) return { text = C.TOO_FEW, few = true, n = cases(n, one, many) } end
local function shareCell(sum, n, one, many)
  if n < C.MIN then return few(n, one, many) end
  local f = sum / n
  return { text = pct(f), frac = math.max(0, math.min(1, f)), n = cases(n, one, many) }
end
local function partCell(x, n, one, many)
  if n < C.MIN then return few(n, one, many) end
  return { text = pct(x / n), frac = x / n, n = x .. " of " .. n }
end
local function timeCell(list, p, one, many)
  local n = table.getn(list)
  if n < C.MIN then return few(n, one, many) end
  return { text = C.timeText(C.quantile(list, p)), n = cases(n, one, many) }
end
local function moneyCell(v, n, one, many) return { text = EGM.Util.money(v), n = cases(n, one, many) } end
local function countCell(n, text) return { text = tostring(n), n = text or "" } end
local function goodsCell(a, p)
  if a.histCases < C.MIN then return few(a.histCases, "order", "orders") end
  local t, reached = C.goodsTime(a, p)
  if t then return { text = "within " .. C.timeText(t), n = cases(a.histCases, "order", "orders"), frac = p } end
  return { text = "not reached", n = pct(reached) .. " of " .. a.histCases, frac = reached }
end
local function ahCell(x, y, paid, worth)
  if x < C.MIN or worth <= 0 then return { text = C.TOO_FEW, few = true, n = x .. " of " .. y } end
  local d = (worth - paid) / worth
  local txt = d >= 0 and ("|cff20ff20" .. pct(d) .. " below|r") or ("|cffff8040" .. pct(-d) .. " above|r")
  return { text = txt, n = x .. " of " .. y }
end
local function savedCell(x, y, paid, worth)
  if x < C.MIN then return { text = C.TOO_FEW, few = true, n = x .. " of " .. y } end
  local d = worth - paid
  return { text = (d < 0 and "|cffff8040-|r" or "") .. EGM.Util.money(math.abs(d)), n = x .. " of " .. y }
end

-- builds one row from both sides
local function both(job, label, fn, tip) return { label = label, g = fn(job.g), y = fn(job.y, true), tip = tip } end

local CASE_TIP = "One order is one case, with everything it was changed into."
function C.rows(job, view)
  local out = {}
  local function add(label, fn, tip) table.insert(out, both(job, label, fn, tip)) end
  local function head(t) table.insert(out, { head = t }) end
  if view == "overview" then
    head("Trade")
    add("Orders placed", function(a) return countCell(a.cases, EGM.Util.moneyPlain(a.casesVal)) end, { "Orders, purchases and crafting requests made in this period, with their value.", CASE_TIP, "You: what you ordered." })
    add("Deliveries", function(a, y) return countCell(a.deliveries, y and "received" or "sent") end, { "C.O.D. mails that fit their order.", "You: those sent to you." })
    add("Turnover paid", function(a) return moneyCell(a.paidVal, a.paidN, "trade", "trades") end, { "Gold of the C.O.D. mails that were paid.", "You: what you bought and sold together." })
    add("Bought", function(a) return moneyCell(a.boughtVal, a.boughtN, "trade", "trades") end, { "Paid deliveries, the buyer's side." })
    add("Sold", function(a) return moneyCell(a.soldVal, a.soldN, "trade", "trades") end, { "Paid deliveries, the seller's side." })
    head("How well it works")
    add("Goods delivered", function(a) return shareCell(a.share, a.finished, "order", "orders") end, { "Share of the ordered goods that was sent, over all finished buy orders.", "Every order weighs the same, whatever its size.", "Finished: filled, expired or cancelled." })
    add("Orders fulfilled", function(a) return partCell(a.fulfilled, a.finished, "order", "orders") end, { "Finished buy orders that were delivered completely.", CASE_TIP })
    add("First delivery after", function(a) return timeCell(a.firsts, 0.5, "order", "orders") end, { "From placing the order to the first mail sent.", "Half of the orders were faster, half slower (median)." })
    add("Paid after", function(a) return timeCell(a.pays, 0.5, "payment", "payments") end, { "From the buyer seeing the mail to the payment (median).", "You: how fast you pay." })
    add("Payment recorded", function(a) return partCell(a.recorded, a.settled, "delivery", "deliveries") end, { "Deliveries with a recorded payment.", "The rest came back or is unknown: the payment may have", "happened while ErrorGuildMarket could not see it." })
    add("Price against the AH", function(a) return ahCell(a.ahX, a.ahY, a.ahPaid, a.ahWorth) end, { "Paid goods compared to the Auction House price the buyer's", "aux-addon knew when the order was made.", "x of y: only so many trades carry such a price.", "Crafting fees are left out." })
    add("Saved against the AH", function(a) return savedCell(a.ahX, a.ahY, a.ahPaid, a.ahWorth) end, { "The difference in gold, only for paid goods that carry an AH price." })
    head("Right now")
    add("Wanted", function(a) return moneyCell(a.demandVal, a.demandN, "order", "orders") end, { "Open buy orders, whatever the period." })
    add("For sale", function(a) return moneyCell(a.saleVal, a.saleN, "offer", "offers") end, { "Open sell offers, whatever the period." })
  elseif view == "efficiency" then
    head("How fast goods come")
    local lab = { "Within 1 hour", "Within 6 hours", "Within 24 hours", "Within 48 hours", "Within 7 days" }
    for k = 1, table.getn(C.WITHIN) do
      local i = k
      add(lab[i], function(a) return shareCell(a.within[i].sum, a.within[i].n, "order", "orders") end, { "Share of the ordered goods that was sent in that time.", "Every buy order weighs the same.", "An open order counts once it is that old." })
    end
    local shares = { 0.5, 0.7, 0.9 }
    for k = 1, 3 do
      local p = shares[k]
      add(pct(p) .. " of the goods", function(a) return goodsCell(a, p) end, { "How long it took until that share of the goods of all", "finished buy orders was sent.", "\"not reached\": less than that was ever delivered; the share is named." })
    end
    head("How orders end")
    add("Fulfilled", function(a) return partCell(a.fulfilled, a.finished, "order", "orders") end, { "Delivered completely.", CASE_TIP })
    add("Partly delivered", function(a) return partCell(a.partly, a.finished, "order", "orders") end, { "Ended with a part delivered." })
    add("Expired, nothing sent", function(a) return partCell(a.expired, a.finished, "order", "orders") end, { "Ran out without any delivery." })
    add("Cancelled, nothing sent", function(a) return partCell(a.cancelled, a.finished, "order", "orders") end, { "Cancelled by the buyer without any delivery.", "Changed orders are not cancelled orders." })
    add("Goods not delivered", function(a) return shareCell(a.finished - a.share, a.finished, "order", "orders") end, { "The share of the ordered goods nobody sent.", "Every order weighs the same." })
    head("Waiting and paying")
    add("First delivery, median", function(a) return timeCell(a.firsts, 0.5, "order", "orders") end, { "From placing the order to the first mail sent." })
    add("First delivery, slowest 10%", function(a) return timeCell(a.firsts, 0.9, "order", "orders") end, { "Nine of ten delivered orders were faster than this." })
    add("Mail opened after", function(a) return timeCell(a.opens, 0.5, "mail", "mails") end, { "From sending to the buyer seeing the mail (median)." })
    add("Paid after, median", function(a) return timeCell(a.pays, 0.5, "payment", "payments") end, { "From seeing the mail to paying it." })
    add("Paid after, slowest 10%", function(a) return timeCell(a.pays, 0.9, "payment", "payments") end, { "Nine of ten payments were faster than this." })
    add("Returned", function(a) return partCell(a.returned, a.settled, "delivery", "deliveries") end, { "C.O.D. mails that went back." })
    add("Payment unknown", function(a) return partCell(a.unknown, a.settled, "delivery", "deliveries") end, { "Older than three days, not returned, no payment recorded.", "That does not mean it was not paid: ErrorGuildMarket only", "records what it can see." })
  elseif view == "goods" or view == "prices" then
    -- filled by C.goodsRows / C.priceRows
  elseif view == "sales" then
    head("Sell offers")
    add("Offers listed", function(a) return countCell(a.listN, EGM.Util.moneyPlain(a.listVal)) end, { "Items put up for sale in this period, with their value." })
    add("With a buyer", function(a) return partCell(a.listHit, a.listN, "offer", "offers") end, { "Sell offers somebody bought from." })
    add("Amount sold", function(a) return shareCell(a.listShare, a.listEnd, "offer", "offers") end, { "Share of the listed amount that was bought, over all", "sell offers that ended." })
    add("First buyer after", function(a) return timeCell(a.listFirst, 0.5, "offer", "offers") end, { "From listing to the first purchase (median)." })
    add("Purchases delivered", function(a) return shareCell(a.purShare, a.purFin, "purchase", "purchases") end, { "Share of the bought goods that was sent, over all", "finished purchases.", "You: what you bought." })
    add("Purchase sent after", function(a) return timeCell(a.purWait, 0.5, "purchase", "purchases") end, { "From buying to the seller's mail (median)." })
    head("Counter-offers")
    add("Offers made", function(a) return countCell(a.offN, a.offWait > 0 and (a.offWait .. " waiting") or "") end, { "Other prices or amounts offered on an order.", "You: offers you made." })
    table.insert(out, { label = "Offers received", g = { text = "", n = "" }, y = countCell(job.y.offGot), tip = { "Offers made on your orders." } })
    add("Accepted", function(a) return partCell(a.offAcc, a.offAcc + a.offDec + a.offNone, "offer", "offers") end, { "Of the offers that are no longer waiting." })
    add("Declined", function(a) return partCell(a.offDec, a.offAcc + a.offDec + a.offNone, "offer", "offers") end, { "Of the offers that are no longer waiting." })
    add("Lapsed or withdrawn", function(a) return partCell(a.offNone, a.offAcc + a.offDec + a.offNone, "offer", "offers") end, { "No answer within three days, the order ended, or withdrawn." })
    add("Answered after", function(a) return timeCell(a.answers, 0.5, "answer", "answers") end, { "From the offer to the buyer's answer (median)." })
    add("Offered price", function(a)
      local n = table.getn(a.deltas)
      if n < C.MIN then return few(n, "offer", "offers") end
      local d = C.quantile(a.deltas, 0.5)
      return { text = (d >= 0 and "+" or "-") .. pct(math.abs(d)), n = cases(n, "offer", "offers") }
    end, { "Against the order's price (median)." })
    head("Crafting")
    add("Crafting requests", function(a) return countCell(a.crN) end, { "You: what you asked for." })
    add("Crafted and sent", function(a) return shareCell(a.crShare, a.crFin, "request", "requests") end, { "Share of the requested goods that was sent, over all finished requests." })
    add("Crafted after", function(a) return timeCell(a.crWait, 0.5, "request", "requests") end, { "From the request to the first mail (median)." })
    add("Crafts paid", function(a) return moneyCell(a.jobVal, a.jobN, "craft", "crafts") end, { "Paid crafting deliveries.", "You: what you crafted for others." })
    add("Crafting fee", function(a)
      local n = table.getn(a.fees)
      if n < C.MIN then return few(n, "fee", "fees") end
      return { text = EGM.Util.money(math.floor(C.quantile(a.fees, 0.5) + 0.5)), n = cases(n, "fee", "fees") }
    end, { "Per piece, when the buyer sends the materials (median)." })
  elseif view == "market" then
    head("Right now")
    add("Wanted", function(a) return moneyCell(a.demandVal, a.demandN, "order", "orders") end, { "Open buy orders, whatever the period." })
    add("For sale", function(a) return moneyCell(a.saleVal, a.saleN, "offer", "offers") end, { "Open sell offers, whatever the period." })
    head("In this period")
    add("Turnover paid", function(a) return moneyCell(a.paidVal, a.paidN, "trade", "trades") end, { "Gold of the C.O.D. mails that were paid." })
    add("Share of the market", function(a, y)
      if not y then return { text = "", n = "" } end
      local n = job.g.paidN
      if n < C.MIN or job.g.paidVal <= 0 then return few(n, "trade", "trades") end
      -- bought + sold of one trade belong to two players, so the guild's turnover counts twice
      local f = (job.y.boughtVal + job.y.soldVal) / (2 * job.g.paidVal)
      return { text = pct(f), frac = f, n = cases(job.y.paidN, "trade", "trades") }
    end, { "Your part of all that was bought and sold." })
    local paidItems = 0
    for i = 1, table.getn(job.itemList) do if job.itemList[i].g.n > 0 then paidItems = paidItems + 1 end end
    local yi = 0
    for i = 1, table.getn(job.itemList) do if job.itemList[i].y.n > 0 then yi = yi + 1 end end
    table.insert(out, { label = "Different items traded", g = countCell(paidItems), y = countCell(yi), tip = { "Items with at least one paid trade." } })
    head("Most active")
    local best = job.active[1] and job.active[1].value or 0
    for i = 1, math.min(10, table.getn(job.active)) do
      local a = job.active[i]
      local mine = a.name == job.me
      table.insert(out, { label = a.name, player = a.name, g = { text = EGM.Util.money(a.value), frac = best > 0 and a.value / best or 0, n = "" },
        y = mine and { text = "this is you", n = "" } or { text = "", n = "" }, tip = { "Gold paid and received in this period (turnover)." } })
    end
    if not job.active[1] then table.insert(out, { label = "Nobody yet", g = { text = "", n = "" }, y = { text = "", n = "" } }) end
  end
  return out
end

local function goodsSide(t, best)
  if t.cases == 0 and t.n == 0 then return { text = "", n = "" } end
  return { text = EGM.Util.money(t.value), frac = best > 0 and t.value / best or 0,
    n = t.fin >= C.MIN and (pct(t.share / t.fin) .. " of " .. t.fin) or cases(t.cases, "order", "orders") }
end
local GOODS_TIP = { "Gold: paid trades. Bar: compared to the largest row.", "Grey: share of the goods delivered, of so many finished orders", "(under three: the number of orders).", "Click to look inside." }
-- groups; with groupKey the items of that group
function C.goodsRows(job, groupKey)
  local out = {}
  local bestG, bestY = 0, 0
  local function seen(it)
    if it.g.value > bestG then bestG = it.g.value end
    if it.y.value > bestY then bestY = it.y.value end
  end
  if groupKey then
    for i = 1, table.getn(job.itemList) do if job.itemList[i].group == groupKey then seen(job.itemList[i]) end end
    for i = 1, table.getn(job.itemList) do
      local it = job.itemList[i]
      if it.group == groupKey then
        table.insert(out, { label = it.name or ("Item " .. it.id), item = it.id, g = goodsSide(it.g, bestG), y = goodsSide(it.y, bestY), val = { it.g.value, it.y.value }, tip = GOODS_TIP })
      end
    end
  else
    for k, grp in pairs(job.groups) do seen(grp) end
    for i = 1, table.getn(C.GROUPS) do
      local grp = job.groups[C.GROUPS[i][1]]
      if grp then table.insert(out, { label = C.GROUPS[i][2], key = C.GROUPS[i][1], g = goodsSide(grp.g, bestG), y = goodsSide(grp.y, bestY), val = { grp.g.value, grp.y.value }, tip = GOODS_TIP }) end
    end
  end
  return out
end
local function priceSide(t)
  if t.n == 0 then return { text = "", n = "" } end
  if t.n < C.MIN then return few(t.n, "trade", "trades") end
  local avg = math.floor(t.value / t.qty + 0.5)
  local n = cases(t.n, "trade", "trades")
  if t.ahX >= C.MIN and t.ahWorth > 0 then
    local d = (t.ahWorth - t.ahPaid) / t.ahWorth
    n = (d >= 0 and "-" or "+") .. pct(math.abs(d)) .. " AH, " .. t.n
  end
  return { text = EGM.Util.money(avg), n = n }
end
-- average paid unit price per item, most traded first
function C.priceRows(job)
  local l = {}
  for i = 1, table.getn(job.itemList) do if job.itemList[i].g.n > 0 then table.insert(l, job.itemList[i]) end end
  table.sort(l, function(a, b) if a.g.n ~= b.g.n then return a.g.n > b.g.n end if a.g.value ~= b.g.value then return a.g.value > b.g.value end return a.id < b.id end)
  local out = {}
  for i = 1, table.getn(l) do
    local it = l[i]
    table.insert(out, { label = it.name or ("Item " .. it.id), item = it.id, g = priceSide(it.g), y = priceSide(it.y),
      val = { it.g.n >= C.MIN and it.g.value / it.g.qty or 0, it.y.n >= C.MIN and it.y.value / it.y.qty or 0 },
      tip = { "Average paid price per unit.", "Grey: number of paid trades; \"-12% AH, 8\" = 12% below the Auction", "House in 8 trades, where enough of them carry an AH price.", "Click for the price history." } })
  end
  return out
end

-- price history of one item: bars of equal time spans, oldest first. Each bar { label, g = avg|nil, gn, y = avg|nil, yn }
function C.history(job, item, maxBars)
  local it = job.items[item]
  if not it or not it.trades[1] then return {}, 0 end
  maxBars = maxBars or 10
  local first, last = nil, job.now
  for i = 1, table.getn(it.trades) do local at = it.trades[i].at; if not first or at < first then first = at end; if at > last then last = at end end
  local days = math.max(1, math.ceil((last - first + 1) / 86400))
  local span = math.ceil(days / maxBars)
  local n = math.ceil(days / span)
  local bars, top = {}, 0
  for i = 1, n do
    local from = last - (n - i + 1) * span * 86400
    bars[i] = { from = from, to = from + span * 86400, gv = 0, gq = 0, gn = 0, yv = 0, yq = 0, yn = 0, span = span }
  end
  for i = 1, table.getn(it.trades) do
    local t = it.trades[i]
    local k = n - math.floor((last - t.at) / (span * 86400))
    local b = bars[math.max(1, math.min(n, k))]
    b.gv = b.gv + t.price * t.qty; b.gq = b.gq + t.qty; b.gn = b.gn + 1
    if t.mine then b.yv = b.yv + t.price * t.qty; b.yq = b.yq + t.qty; b.yn = b.yn + 1 end
  end
  for i = 1, n do
    local b = bars[i]
    b.g = b.gq > 0 and b.gv / b.gq or nil
    b.y = b.yq > 0 and b.yv / b.yq or nil
    if b.g and b.g > top then top = b.g end
    if b.y and b.y > top then top = b.y end
  end
  return bars, top
end
-- a round number at or above v, for the top of an axis
function C.axisTop(v)
  if not v or v < 1 then return 1 end
  local p = 1
  while p * 10 < v do p = p * 10 end
  local steps = { 1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10 }
  for i = 1, table.getn(steps) do if steps[i] * p >= v then return math.ceil(steps[i] * p) end end
  return p * 10
end

local OUTCOME = { open = "open", fulfilled = "fulfilled", partly = "partly", expired = "expired", cancelled = "cancelled" }
local KIND = { order = "bought", purchase = "purchase", craft = "craft request" }
-- own cases, newest first; order numbers only, no names. { no, role, item, name, ordered, sent, paid, first, payAfter, result, at }
function C.caseRows(job)
  local out = {}
  for i = 1, table.getn(job.mine) do
    local c = job.mine[i]
    local pay
    for k = 1, table.getn(c.ships) do
      local s = c.ships[k].s
      if s.paid and s.seen and not s.paidBySeller then local d = math.max(0, s.paid - s.seen); if not pay or d > pay then pay = d end end
    end
    table.insert(out, { no = EGM.Util.shortId(c.oid), oid = c.oid, role = KIND[c.kind], item = c.item, name = c.name, ordered = c.wanted, sent = c.sent,
      paid = c.paid, first = c.wait, payAfter = pay, result = OUTCOME[c.outcome], at = c.created })
  end
  for i = 1, table.getn(job.sells) do
    local x = job.sells[i]
    local s, o = x.s, x.o
    local result = (s.paid and "paid") or (s.returned and "returned") or (job.now - s.at >= C.SETTLE and "unknown") or "on the way"
    table.insert(out, { no = EGM.Util.shortId(o.oid), oid = o.oid, role = o.craft and "crafted" or "sold", item = o.item, name = o.name, ordered = o.qty,
      sent = s.qty, paid = s.paid and s.qty or 0, first = math.max(0, s.at - x.c.created), payAfter = (s.paid and s.seen and not s.paidBySeller) and math.max(0, s.paid - s.seen) or nil,
      result = result, at = s.at })
  end
  table.sort(out, function(a, b)
    if a.at ~= b.at then return a.at > b.at end
    if a.oid ~= b.oid then return a.oid < b.oid end
    return a.role < b.role
  end)
  return out
end

-- per item, for tooltips --------------------------------------------------------------------------------------
-- The order list is indexed by item once per rebuild of the orders (its table changes then); the figures of an item are
-- calculated when asked for the first time.
local idxList, byItem, saleBy, cache = nil, {}, {}, {}
function C.invalidateItems() idxList = nil end
local function index()
  local list, sales = EGM.Orders.list(), EGM.Listings.list()
  if idxList == list then return end
  idxList, byItem, saleBy, cache = list, {}, {}, {}
  for i = 1, table.getn(list) do
    local o = list[i]
    local t = byItem[o.item]
    if not t then t = {}; byItem[o.item] = t end
    table.insert(t, o)
  end
  for i = 1, table.getn(sales) do
    local l = sales[i]
    if l.state == "open" and not l.suspect then saleBy[l.item] = (saleBy[l.item] or 0) + l.avail end
  end
end
function C.item(id)
  id = tonumber(id)
  if not id or not (EGM.Orders and EGM.Orders.list and EGM.Listings) then return nil end
  index()
  local r = cache[id]
  if r then return r end
  r = { n = 0, paidQty = 0, waitN = 0, fulfilledN = 0, feeN = 0, demandOpen = 0, offeredOpen = saleBy[id] or 0 }
  cache[id] = r
  local l = byItem[id]
  if not l then return r end
  local now, cs, list, value, share, waits = EGM.Util.now(), {}, {}, 0, 0, {}
  for i = 1, table.getn(l) do
    local o = l[i]
    if o.state == "open" and o.open > 0 and not o.seller and not o.suspect then r.demandOpen = r.demandOpen + o.open end
    addOrder(cs, list, o)
  end
  local feeAt
  for i = 1, table.getn(list) do
    local c = list[i]
    closeCase(c, now)
    if c.kind == "order" and c.wanted > 0 then
      if c.wait then table.insert(waits, c.wait) end
      if c.finished then r.fulfilledN = r.fulfilledN + 1; share = share + c.share end
    end
    for k = 1, table.getn(c.ships) do
      local s, o = c.ships[k].s, c.ships[k].o
      if s.paid and o.mats then
        r.feeN = r.feeN + 1
        if not feeAt or s.at > feeAt then feeAt, r.lastFee = s.at, o.price end
      elseif s.paid then
        r.n = r.n + 1; r.paidQty = r.paidQty + s.qty; value = value + o.price * s.qty
        if not r.minPrice or o.price < r.minPrice then r.minPrice = o.price end
        if not r.maxPrice or o.price > r.maxPrice then r.maxPrice = o.price end
        if not r.lastAt or s.at > r.lastAt then r.lastAt, r.lastPrice = s.at, o.price end
      end
    end
  end
  if r.paidQty > 0 then r.avgPrice = math.floor(value / r.paidQty + 0.5) end
  r.waitN = table.getn(waits)
  table.sort(waits)
  r.waitMedian = C.quantile(waits, 0.5)
  if r.fulfilledN > 0 then r.fulfilled = share / r.fulfilledN end
  return r
end
