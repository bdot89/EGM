-- EGM core: orders, offers and listings derived from the journal, budget, payment block (statistics: core/stats.lua)
EGM = EGM or {}
local O, B, L = {}, {}, {}
EGM.Orders, EGM.Budget, EGM.Listings = O, B, L

local orders, ships, list, built = {}, {}, {}, false
local offers, offerList, listings, listingList = {}, {}, {}, {}
O.OFFER_TTL = 72 * 3600     -- an unanswered counter-offer lapses after 3 days
O.RESERVE_HOURS = 48        -- a purchase from a listing / an accepted offer waits this long for the seller's delivery
-- optional 0.2.0 order fields an edit carries over (see Journal.cleanOptional)
local CARRY = { "seller", "lid", "bid", "craft", "mats", "made", "matlist" }

function O.invalidate() built = false end
EGM.On("ROSTER", function(structural) if structural ~= false then built = false end end) -- not for logins/logouts

-- within the same second a creation comes before what refers to it (an edit or accept stores several events at once)
local FIRST = { ORDER_CREATED = 0, LIST_CREATED = 0 }
local function byTime(a, b)
  if a.at ~= b.at then return a.at < b.at end
  local ra, rb = FIRST[a.t] or 1, FIRST[b.t] or 1
  if ra ~= rb then return ra < rb end
  return a.id < b.id
end

-- the client's own item name (nil while the item is not in its cache). Never the journal's item cache: anyone can fill it.
local function realName(id)
  local n = GetItemInfo and GetItemInfo(id)
  if type(n) == "string" and n ~= "" then return n end
  return nil
end
O.realName = realName

-- Shipments are resolved after all orders are known (sellers' clocks may run behind the buyer's) and checked against
-- their order. A SHIP_SENT counts only when it fits: the order's buyer, a whole amount up to the ordered one, C.O.D. =
-- amount x price, the reserved seller. Every other shipment event must name the same order and come from the one who may
-- say it: seen/paid from the buyer, failed from the announcing seller, returned from buyer or seller, gold from the seller.
-- (Security review 2026-11-29: forged or backdated SHIP_SENT, events of one order applied to another one's shipment,
-- SHIP_FAILED / SHIP_RETURNED from anyone. All shipments in the guild's journals of that day pass these rules.)
local function plausible(o, d)
  if not o or d.buyer ~= o.buyer or d.seller == o.buyer then return false end
  if o.seller and o.seller ~= d.seller then return false end
  local q = tonumber(d.qty)
  if not q or q ~= math.floor(q) or q < 1 or q > o.qty then return false end
  return EGM.Util.stackCOD(q, o.price) == d.cod
end

local DUE = 4 * 86400 -- a C.O.D. goes back after 3 days, and nobody reports that; one more for the clock and the way

-- the announcement of the mail the buyer paid: his payment names the mail's sender and what was in it. What others say in his name
-- counts only when there is no payment straight from him (also one that names nobody, from before 0.2.0), and no sighting straight
-- from him that names an announced seller. Of several the largest (two mails under one shipment id, both paid, count once), then the
-- earliest.
local function paidClaim(s, evl, o, claims)
  local n = s.pays and table.getn(s.pays) or 0
  if n == 0 then return nil end
  local hand = false
  for i = 1, n do if not s.pays[i].relay then hand = true end end
  if not hand and s.handFrom then return nil end
  local sent = {} -- seller, amount, C.O.D. -> announcement, straight from the seller before relayed ones
  for i = 1, table.getn(evl) do
    local ev = evl[i]
    if ev.t == "SHIP_SENT" and ev.d.oid == s.oid and plausible(o, ev.d) then
      local k = ev.d.seller .. "|" .. ev.d.qty .. "|" .. ev.d.cod
      if not sent[k] or (sent[k].relay and not ev.relay) then sent[k] = ev end
    end
  end
  local best
  for i = 1, n do
    local p = s.pays[i]
    if p.from and not (hand and p.relay) then
      local c = sent[p.from .. "|" .. p.qty .. "|" .. p.cod]
      if c and (not best or c.d.qty > best.d.qty) then best = c end
    end
  end
  if best then claims[best.d.seller] = best end
  return best
end

local function resolveShip(sid, evl)
  -- the order: from a fitting announcement, else from the buyer's own sighting or payment (announcement missing)
  local claims, oid = {}, nil
  -- what this char itself did with that mail (paid, sent or returned it) fixes the order: someone else's announcement of the same
  -- shipment for another order cannot move it there. Not what it saw: anyone can write any order and shipment into a subject (2026-11-29).
  local me = EGM.Util.player()
  local function announced(id)
    for i = 1, table.getn(evl) do
      local ev = evl[i]
      if ev.t == "SHIP_SENT" and ev.d.oid == id and plausible(orders[id], ev.d) then return true end
    end
    return false
  end
  local function did(t)
    for i = 1, table.getn(evl) do
      local ev = evl[i]
      local o = orders[ev.d.oid]
      if not oid and o and ev.t == t and ev.o == me and not ev.relay then
        if t == "SHIP_SENT" then if ev.d.seller == me and plausible(o, ev.d) then oid = ev.d.oid end
        elseif o.buyer == me then
          -- sent back: only a mail that was right, else it may be junk under another order, returned before the real one was announced
          if t ~= "SHIP_RETURNED" or (tonumber(ev.d.active) == 1 and announced(ev.d.oid)) then oid = ev.d.oid end
        end
      end
    end
  end
  did("SHIP_PAID"); did("SHIP_SENT"); did("SHIP_RETURNED")
  for i = 1, table.getn(evl) do
    local ev = evl[i]
    if ev.t == "SHIP_SENT" and plausible(orders[ev.d.oid], ev.d) then
      oid = oid or ev.d.oid
      -- straight from the seller before what others brought in his name (a backdated copy must not stand in its way)
      local c = claims[ev.d.seller]
      if ev.d.oid == oid and (not c or (c.relay and not ev.relay)) then claims[ev.d.seller] = ev end
    end
  end
  if not oid then
    for i = 1, table.getn(evl) do
      local ev = evl[i]
      local o = orders[ev.d.oid]
      if not oid and o and ev.o == o.buyer and (ev.t == "SHIP_SEEN" or ev.t == "SHIP_PAID") then oid = ev.d.oid end
    end
  end
  local o = oid and orders[oid]
  if not o then return end
  local s = { sid = sid, oid = oid, claims = claims }
  ships[sid] = s
  local n, first = 0, nil
  for _, ev in pairs(claims) do
    n = n + 1
    if not first or ev.at < first.at or (ev.at == first.at and ev.id < first.id) then first = ev end
  end
  if n > 1 then s.contested = true end
  for i = 1, table.getn(evl) do
    local ev = evl[i]
    local d = ev.d
    if d.oid == oid and ev.o == o.buyer then
      if ev.t == "SHIP_SEEN" then
        s.seen = s.seen or ev.at; s.seenFirstHand = s.seenFirstHand or not ev.relay
        -- what this char itself saw, and when: others cannot move that
        if not ev.relay then s.seenAt = s.seenAt or ev.at end
        -- what actually arrived (since 0.1.12) and from whom (0.2.0): counts when the seller's SHIP_SENT is missing
        local q, c = EGM.Util.validAmounts(d.qty, d.cod)
        if q and q <= 10000 and not s.seenQty then s.seenQty, s.seenCod = q, c end
        if q then s.sights = s.sights or {}; table.insert(s.sights, { qty = q, cod = c, from = d.from, own = not ev.relay }) end
        if d.from and d.from ~= o.buyer and not s.seenFrom then s.seenFrom = d.from end
        if d.from and claims[d.from] and not ev.relay then s.handFrom = d.from end
      elseif ev.t == "SHIP_PAID" then
        s.paid = s.paid or ev.at
        if not ev.relay then s.paidAt = s.paidAt or ev.at end
        -- 0.2.0: whom the buyer paid and what for
        local q, c = EGM.Util.validAmounts(d.qty, d.cod)
        s.pays = s.pays or {}
        table.insert(s.pays, { from = q and d.from ~= o.buyer and d.from or nil, qty = q, cod = c, at = ev.at, relay = ev.relay, own = ev.o == me and not ev.relay })
      end
    end
  end
  -- the seller: the one the buyer paid, else the one the buyer saw the mail from, else the earliest fitting announcement
  local pick = paidClaim(s, evl, o, claims) or (s.seenFrom and claims[s.seenFrom]) or first
  if pick then
    local d = pick.d
    s.at = pick.at; s.seller = d.seller; s.buyer = d.buyer; s.item = d.item; s.qty = d.qty; s.cod = d.cod
  end
  -- what this char itself saw of it: the sighting that fits the announcement before any other (a copied subject may have come first)
  local own
  for i = 1, s.sights and table.getn(s.sights) or 0 do
    local x = s.sights[i]
    if x.own and x.qty <= 10000 then
      if not own then own = x end
      if x.qty == s.qty and x.cod == s.cod and (not x.from or x.from == s.seller) then own = x; break end
    end
  end
  if own then s.ownQty = own.qty; s.ownFrom = own.from ~= o.buyer and own.from or nil end
  for i = 1, table.getn(evl) do
    local ev = evl[i]
    local d = ev.d
    if d.oid == oid then
      if ev.t == "SHIP_FAILED" then
        if (s.seller and ev.o == s.seller) or (not s.seller and ev.o ~= o.buyer) then
          s.failed = s.failed or ev.at; s.failedBy = s.failedBy or ev.o
        end
      elseif ev.t == "SHIP_RETURNED" and (ev.o == o.buyer or (s.seller and ev.o == s.seller)) then
        s.returned = s.returned or ev.at
        -- only an active return of a verified mail, said by the buyer himself, counts against him (2026-11-05)
        if ev.o == o.buyer and not ev.relay and tonumber(d.active) == 1 then s.activeReturn = true; s.returnAt = s.returnAt or ev.at end
      elseif ev.t == "SHIP_GOLD" and ev.o ~= o.buyer then
        s.golds = s.golds or {}
        s.golds[ev.o] = s.golds[ev.o] or {}
        table.insert(s.golds[ev.o], ev)
      end
    end
  end
end

-- did the buyer see just these goods: the same sender, amount and C.O.D. (a sighting of anything else carries no amount)? Any sighting
-- that fits will do; others beside it (a copied subject, a forged one) take nothing away.
local function sighted(s)
  for i = 1, s.sights and table.getn(s.sights) or 0 do
    local x = s.sights[i]
    if x.qty == s.qty and x.cod == s.cod and (not x.from or x.from == s.seller) then return true end
  end
  return false
end
-- the seller says the C.O.D. gold arrived (their own "COD Payment" mail). It counts as paid only when the buyer saw that
-- mail (the buyer's client could not report the payment: closed mailbox, logout, addon off) and the amount is the C.O.D.
-- The buyer's own word always stays above it: paidBySeller tells them apart (no time to pay, the mail stays payable).
local function applyGold(s)
  local said = s.at and s.seller and s.golds and s.golds[s.seller]
  -- the one that fits: straight from the seller before relayed ones (a forged one must not stand in its way)
  local g
  for i = 1, said and table.getn(said) or 0 do
    local ev = said[i]
    if ev.d.cod == s.cod and (not g or (g.relay and not ev.relay)) then g = ev end
  end
  if g then
    s.gold = g.at
    if s.seen and sighted(s) and not s.paid and not s.returned then s.paid = math.max(g.at, s.seen); s.paidBySeller = true end
  end
end

-- an unannounced mail (what the buyer saw, sent by who) against its order
local function fits(o, s, who)
  if not plausible(o, { buyer = o.buyer, seller = who, qty = s.seenQty, cod = s.seenCod }) then return false end
  local counts = EGM.Roster and EGM.Roster.counts
  return s.paid or not s.seenFrom or not counts or counts(who)
end

-- the order that replaced o by an edit (follows the chain); o itself when it was not replaced
local function headOf(o)
  local n = 0
  while o and o.replacedBy and orders[o.replacedBy] and n < 50 do o = orders[o.replacedBy]; n = n + 1 end
  return o
end

-- ext events (offers, listings, materials) in journal order; split out of build (Lua 5.0: 32 upvalues per function).
-- Offers and answers are only collected here: they refer to orders/offers of other chars, whose clocks may run behind or
-- ahead, so they are applied after all orders are known (applyOffers), not in time order.
-- one id, two creations: this char's own entry always; of one char the one straight from it; else the one received first
-- (an id copied with another price or buyer and an earlier date replaced the real order)
local function better(ev, pos, have, who)
  local me = EGM.Util.player()
  local w = ev.d[who]
  local mineNew, mineOld = w == me and not ev.relay, have[who] == me and not have.relay
  if mineNew ~= mineOld then return mineNew end
  if w == have[who] then
    local a, b = EGM.Journal.rank(ev) or 0, have.relay or 0
    if a ~= b then return a < b end
  end
  return pos < have.pos
end
local function extEvent(ev, coll)
  local d = ev.d
  if ev.t == "OFFER_MADE" then
    table.insert(coll.made, ev)
  elseif ev.t == "OFFER_ANSWER" or ev.t == "OFFER_WITHDRAW" then
    table.insert(coll.answers, ev)
  elseif ev.t == "LIST_CREATED" then
    local have = listings[d.lid]
    if not have or better(ev, coll.pos[ev], have, "seller") then
      local l = have or {}
      l.suspect = EGM.Journal.suspect(ev)
      l.relay, l.pos, l.lid, l.seller, l.item, l.name, l.tex, l.stack = EGM.Journal.rank(ev), coll.pos[ev], d.lid, d.seller, d.item, d.name, d.tex, d.stack or 1
      l.price, l.qty, l.hours, l.created, l.exp = d.price, d.qty, d.hours, ev.at, math.min(d.exp, ev.at + EGM.Journal.MAX_TTL)
      l.cancelled, l.prev, l.orders = false, d.prev, {}
      l.ah, l.aha = d.ah, d.aha
      -- guild bank: discount per rank (text as it came, parsed table for the prices)
      l.discText = d.disc
      l.disc = d.disc and EGM.Bank and EGM.Bank.parse(d.disc) or nil
      listings[d.lid] = l
      if not have then table.insert(listingList, l) end
    end
  elseif ev.t == "LIST_CANCEL" then
    table.insert(coll.cancels, ev)
  elseif ev.t == "MATS_SENT" then
    table.insert(coll.mats, ev)
  end
end

local function applyOffers(coll)
  for i = 1, table.getn(coll.made) do
    local ev = coll.made[i]
    local d = ev.d
    local o = orders[d.oid]
    -- a copied bid never replaces an offer (see better)
    local have = offers[d.bid]
    if o and d.seller ~= o.buyer and (not have or better(ev, coll.pos[ev], have, "seller")) then
      local of = have or {}
      of.bid, of.oid, of.seller, of.price, of.qty, of.mats, of.made, of.at, of.state = d.bid, d.oid, d.seller, d.price, d.qty, d.mats, d.made, ev.at, "pending"
      of.suspect, of.relay, of.pos = EGM.Journal.suspect(ev), EGM.Journal.rank(ev), coll.pos[ev]
      if not have then
        offers[d.bid] = of
        table.insert(offerList, of)
      end
    end
  end
  -- the first answer counts (accept/decline by the buyer, withdraw by the seller)
  for i = 1, table.getn(coll.answers) do
    local ev = coll.answers[i]
    local d = ev.d
    local of = offers[d.bid]
    if of and of.state == "pending" then
      local o = orders[of.oid]
      if ev.t == "OFFER_ANSWER" and o and ev.o == o.buyer then
        if d.ans == "accept" then of.state = "accepted" else of.state = "declined" end
        of.answered = ev.at; of.noid = d.noid
      elseif ev.t == "OFFER_WITHDRAW" and ev.o == of.seller then
        of.state = "withdrawn"; of.answered = ev.at
      end
    end
  end
  -- an accept that took the whole open amount left no rest order: the cancelled order points to the reserved one
  for i = 1, table.getn(offerList) do
    local of = offerList[i]
    if of.state == "accepted" and of.noid and orders[of.noid] then
      local h = headOf(orders[of.oid])
      if h and h.cancelled and not h.replacedBy and h.oid ~= of.noid then h.replacedBy = of.noid end
    end
  end
  -- a newer offer of the same seller on the same order replaces his older pending one
  local newest = {}
  for i = 1, table.getn(offerList) do
    local of = offerList[i]
    local h = headOf(orders[of.oid])
    local key = (h and h.oid or of.oid) .. "|" .. of.seller
    of.key = key
    local n = newest[key]
    if not n or of.at > n.at or (of.at == n.at and of.bid > n.bid) then newest[key] = of end
  end
  for i = 1, table.getn(offerList) do
    local of = offerList[i]
    if of.state == "pending" and newest[of.key] ~= of then of.state = "superseded" end
  end
end

-- counter-offers lapse when their order is no longer open or after OFFER_TTL
local function finishOffers(now)
  for i = 1, table.getn(offerList) do
    local of = offerList[i]
    local h = headOf(orders[of.oid])
    of.head = h and h.oid or of.oid
    of.item, of.name, of.buyer, of.orderPrice = h and h.item, h and h.name, h and h.buyer, h and h.price
    if of.state == "pending" and (not h or h.open < 1 or h.seller or now - of.at >= O.OFFER_TTL) then of.state = "expired" end
  end
  table.sort(offerList, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.bid > b.bid end)
end

-- At most this many open entries of one char (plain orders, reserved orders, listings: each on its own) count and are shown,
-- so a flood hides no one else's. Entries straight from the char come first, then those this client received first (the
-- position in the journal: a later forgery cannot push in front by its date). Entries with a delivery, purchase or
-- materials under way always stay and take no place from others (they can be forged too); this char's own always stay.
O.MAX_OPEN = 200
local function dropFlood(entries, whoKey, isUsed)
  local per = {}
  local me = EGM.Util.player()
  for i = 1, table.getn(entries) do
    local e = entries[i]
    if e.state == "open" and e[whoKey] ~= me and not isUsed(e) then
      local k = e[whoKey] .. (e.seller and whoKey == "buyer" and "\nR" or "")
      local t = per[k]
      if not t then t = {}; per[k] = t end
      table.insert(t, e)
    end
  end
  local drop
  for _, t in pairs(per) do
    if table.getn(t) > O.MAX_OPEN then
      table.sort(t, function(a, b)
        local ra, rb = a.relay or 0, b.relay or 0
        if ra ~= rb then return ra < rb end
        return a.pos < b.pos
      end)
      drop = drop or {}
      for i = O.MAX_OPEN + 1, table.getn(t) do drop[t[i]] = true end
    end
  end
  return drop
end
-- listings: purchases (orders reserved for the seller with lid) take from the listed amount in the order they were made;
-- a cancelled or expired purchase keeps only what was sent; a purchase beyond the amount is marked overbooked
-- only a purchase of that item at the listed price made while the listing ran (an hour of clock skew allowed) is one
-- (security review 2026-11-29: 1c purchases squatted a listing, backdated ones overbooked earlier buyers)
-- early = also one dated before the listing (the buyer's clock may be slow): an agreement, but it takes nothing from the stock
-- price: the listed one, or on a guild bank listing the discounted one of the buyer's rank (EGM.Bank.fits)
local function purchaseOf(o, l, early)
  return l and o.seller == l.seller and o.item == l.item and EGM.Bank.fits(l, o.price, o.buyer) and (early or o.created >= l.created - 3600) and
    o.created <= (l.exp or 0) + 3600
end
local function finishListings(now)
  for i = 1, table.getn(list) do
    local o = list[i]
    local l = o.lid and listings[o.lid]
    if purchaseOf(o, l) then
      table.insert(l.orders, o)
    end
  end
  for i = 1, table.getn(listingList) do
    local l = listingList[i]
    table.sort(l.orders, function(a, b) if a.created ~= b.created then return a.created < b.created end return a.oid < b.oid end)
    local used, sold = 0, 0
    for k = 1, table.getn(l.orders) do
      local o = l.orders[k]
      local take = o.qty
      if o.cancelled or o.expired then take = o.paid + o.transit end
      if o.state ~= "filled" and not o.cancelled and not o.expired and used + take > l.qty then o.overbooked = true end
      used = used + take
      sold = sold + o.paid
    end
    l.reserved, l.sold = used, sold
    l.expired = now >= (l.exp or 0)
    if l.cancelled or l.expired then l.avail = 0 else l.avail = math.max(0, l.qty - used) end
    if l.cancelled then l.state = "cancelled"
    elseif l.expired then l.state = "expired"
    elseif l.avail == 0 then l.state = "soldout"
    else l.state = "open" end
  end
  -- chainOrders: the purchases of this listing and of the versions it replaced (an edit keeps them on the old lid)
  for i = 1, table.getn(listingList) do
    local l = listingList[i]
    l.chainOrders = l.chainOrders or {}
    for k = 1, table.getn(l.orders) do table.insert(l.chainOrders, l.orders[k]) end
    local h, n = l, 0
    while h.replacedBy and listings[h.replacedBy] and n < 50 do h = listings[h.replacedBy]; n = n + 1 end
    if h ~= l then
      h.chainOrders = h.chainOrders or {}
      for k = 1, table.getn(l.orders) do table.insert(h.chainOrders, l.orders[k]) end
    end
  end
  local drop = dropFlood(listingList, "seller", function(l) return l.orders[1] ~= nil end)
  if drop then
    local keep = {}
    for i = 1, table.getn(listingList) do
      if drop[listingList[i]] then listings[listingList[i].lid] = nil else table.insert(keep, listingList[i]) end
    end
    listingList = keep
  end
  table.sort(listingList, function(a, b) if a.created ~= b.created then return a.created > b.created end return a.lid > b.lid end)
end

local futureAt = nil
local function build()
  EGM.Budget.changed()
  orders, ships, list = {}, {}, {}
  offers, offerList, listings, listingList = {}, {}, {}, {}
  local pos = {}
  local coll = { made = {}, answers = {}, mats = {}, cancels = {}, pos = pos }
  local shipEvs = {}
  local evs = {}
  local all = EGM.Journal.all()
  -- implausible dates stay in the journal and are not shown; a future one counts once its time has come
  local now = EGM.Util.now()
  local me = EGM.Util.player()
  futureAt = nil
  for i = 1, table.getn(all) do
    local ev = EGM.Journal.view(all[i])
    pos[ev] = i
    -- own entries always count (this PC's clock was ahead and has been set right)
    if EGM.Journal.denied(ev) then -- the witness says its origin never sent it
    elseif EGM.Journal.plausible(ev.at) or (ev.o == me and not ev.relay) then table.insert(evs, ev)
    elseif ev.at > now then
      local t = ev.at - EGM.Journal.FUTURE
      if not futureAt or t < futureAt then futureAt = t end
    end
  end
  table.sort(evs, byTime)
  -- orders/listings of chars who are not (or no longer) guild members stay in the data but are hidden everywhere
  -- (only that char's own copy of an id: whoever copies an order's id and leaves the guild must not hide the real order)
  local hidden, hiddenL, skip = {}, {}, {}
  local counts = EGM.Roster and EGM.Roster.counts
  if counts then
    local seen, seenL = {}, {}
    for i = 1, table.getn(evs) do
      local ev = evs[i]
      if ev.t == "ORDER_CREATED" then
        if counts(ev.d.buyer) then seen[ev.d.oid] = true else skip[ev] = true; hidden[ev.d.oid] = true end
      elseif ev.t == "LIST_CREATED" then
        if counts(ev.d.seller) then seenL[ev.d.lid] = true else skip[ev] = true; hiddenL[ev.d.lid] = true end
      end
    end
    for oid in pairs(seen) do hidden[oid] = nil end
    for lid in pairs(seenL) do hiddenL[lid] = nil end
  end
  for i = 1, table.getn(evs) do
    local ev = evs[i]
    local d = ev.d
    if skip[ev] or (d.oid and hidden[d.oid]) or (ev.t ~= "ORDER_CREATED" and d.lid and hiddenL[d.lid]) then
      -- not shown
    elseif ev.t == "ORDER_CREATED" then
      -- the journal keeps what 0.1.x keeps (sync counts), but an order with a fractional or absurd amount or price comes
      -- only from a crafted message and is not shown (security review 2026-11-29)
      if d.qty ~= math.floor(d.qty) or d.price ~= math.floor(d.price) or d.qty > 100000 then
        -- not shown
      elseif not orders[d.oid] or better(ev, pos[ev], orders[d.oid], "buyer") then
        local o = { relay = EGM.Journal.rank(ev), suspect = EGM.Journal.suspect(ev), pos = pos[ev], oid = d.oid, buyer = d.buyer, item = d.item, name = d.name, tex = d.tex, stack = d.stack or 1, price = d.price, qty = d.qty,
          hours = d.hours, created = ev.at, exp = math.min(d.exp, ev.at + EGM.Journal.MAX_TTL), cancelled = false, prev = d.prev, ah = d.ah, aha = d.aha }
        for k = 1, table.getn(CARRY) do o[CARRY[k]] = d[CARRY[k]] end
        -- the name comes from the buyer's client: an order for an expensive item named like a cheap one must not fool
        -- the seller (security review 2026-11-29). The own client's name wins; Mail refuses to deliver such orders.
        local real = realName(d.item)
        if real and string.lower(real) ~= string.lower(d.name or "") then o.spoofedName = d.name; o.name = real end
        orders[d.oid] = o
      end
    elseif ev.t == "ORDER_CANCEL" then
      table.insert(coll.cancels, ev)
    elseif ev.t ~= "SHIP_GOLD" and EGM.Journal.isExt(ev.t) then
      extEvent(ev, coll)
    elseif d.sid then
      local evl = shipEvs[d.sid]
      if not evl then evl = {}; shipEvs[d.sid] = evl end
      table.insert(evl, ev)
    end
  end
  for i = 1, table.getn(listingList) do
    local l = listingList[i]
    local p = l.prev and listings[l.prev]
    if p and p.seller == l.seller and not p.replacedBy and (p.suspect or not l.suspect) then p.replacedBy = l.lid end
  end
  -- cancels after all orders and listings: one may carry an earlier date than its order (the clock was set back)
  for i = 1, table.getn(coll.cancels) do
    local ev = coll.cancels[i]
    local e, who
    if ev.t == "ORDER_CANCEL" then e = orders[ev.d.oid]; who = e and e.buyer
    else e = listings[ev.d.lid]; who = e and e.seller end
    if e and ev.o == who then e.cancelled = true; e.cancelAt = e.cancelAt or ev.at end
  end
  for sid, evl in pairs(shipEvs) do resolveShip(sid, evl) end
  -- a mail that the buyer saw or paid did arrive, even when its announcement is missing (guild report 2026-11-27: an
  -- unrelated client error marked it failed, the order stayed open and was delivered twice; also a seller's client that
  -- timed out and never announced). With the quantity the buyer reported it counts as sent, by the sender the buyer saw
  -- (0.2.0), else by the seller who reported the failed send.
  for sid, s in pairs(ships) do
    local o = orders[s.oid]
    if not s.at and o and (s.seen or s.paid) then
      s.unannounced = true
      -- only a mail that fits the order counts: anyone can write an order id into a C.O.D. subject, and an unfitting one
      -- closed the order and blocked the buyer. Unpaid, its sender must also be in the guild (release review 2026-11-29).
      local who = s.seenFrom or s.failedBy
      if who and fits(o, s, who) then
        s.at = s.seen or s.paid; s.seller = who; s.buyer = o.buyer; s.item = o.item
        s.qty = s.seenQty; s.cod = s.seenCod
      end
    end
    applyGold(s)
  end
  -- edits: the buyer cancelled prev and created this order in its place; relists: prev had expired when this order was made
  for oid, o in pairs(orders) do
    local p = o.prev and orders[o.prev]
    if p and p.buyer == o.buyer and not p.replacedBy and (p.suspect or not o.suspect) then
      if p.cancelled then p.replacedBy = oid; o.prevOrder = p.oid
      elseif p.exp and o.created >= p.exp then p.replacedBy = oid; p.relisted = true; o.prevOrder = p.oid end
    end
  end
  applyOffers(coll)
  for i = 1, table.getn(coll.mats) do
    local ev = coll.mats[i]
    local o = orders[ev.d.oid]
    if o and ev.o == o.buyer and not o.matsSent then
      o.matsSent = { n = ev.d.n, at = ev.at, to = ev.d.to }
      -- the crafter holds the buyer's materials now: they get the full reservation time from here
      if ev.at < (o.exp or 0) then o.exp = math.max(o.exp, ev.at + O.RESERVE_HOURS * 3600) end
    end
  end
  for oid, o in pairs(orders) do o.paid, o.transit, o.ships = 0, 0, {} end
  for sid, s in pairs(ships) do
    local o = s.at and orders[s.oid]
    if o then
      table.insert(o.ships, s)
      if s.paid then o.paid = o.paid + s.qty
      elseif not s.returned then o.transit = o.transit + s.qty end
    end
  end
  for oid, o in pairs(orders) do
    table.sort(o.ships, function(a, b) return a.at < b.at end)
    o.expired = now >= (o.exp or 0)
    if o.cancelled or o.expired then o.open = 0 else o.open = math.max(0, o.qty - o.paid - o.transit) end
    if o.paid >= o.qty then o.state = "filled"
    elseif o.cancelled then o.state = "cancelled"
    elseif o.expired then o.state = "expired"
    elseif o.open == 0 and o.transit > 0 then o.state = "transit" -- everything is on its way, waiting for the C.O.D. payment
    else o.state = "open" end
    table.insert(list, o)
  end
  local drop = dropFlood(list, "buyer", function(o) return o.ships[1] ~= nil or o.matsSent ~= nil end)
  if drop then
    local keep = {}
    for i = 1, table.getn(list) do
      if drop[list[i]] then orders[list[i].oid] = nil else table.insert(keep, list[i]) end
    end
    list = keep
  end
  table.sort(list, function(a, b) if a.created ~= b.created then return a.created > b.created end return a.oid > b.oid end)
  finishOffers(now)
  finishListings(now)
  built = true
end

-- the next moment an order, listing or offer runs out: the derived state is rebuilt then, not only on the next event
local nextAt = nil
local function noteNext(now)
  nextAt = nil
  local function at(t) if t and t > now and (not nextAt or t < nextAt) then nextAt = t end end
  for i = 1, table.getn(list) do at(list[i].exp) end
  for i = 1, table.getn(listingList) do at(listingList[i].exp) end
  for i = 1, table.getn(offerList) do at(offerList[i].at + O.OFFER_TTL) end
  at(futureAt)
end
local function ensure()
  if built and (not nextAt or EGM.Util.now() < nextAt) then return end
  build()
  noteNext(EGM.Util.now())
end

function O.get(oid) ensure(); return orders[oid] end
function O.list() ensure(); return list end
function O.shipments(oid) ensure(); local o = orders[oid]; return o and o.ships or {} end
function O.shipment(sid) ensure(); local s = ships[sid]; return s and s.at and s or nil end
-- the buyer's SHIP_SEEN is known for this mail, also when the shipment itself is not (yet) announced
function O.wasSeen(sid) ensure(); local s = ships[sid]; return s and s.seen and true or false end
-- ... by this char itself (a forged one that came first must not keep the own sighting from being told)
function O.sawIt(sid) ensure(); local s = ships[sid]; return s and s.seenAt and true or false end
-- did this char itself tell that it paid that sender's mail? (a payment noted before 0.2.0 names no sender)
function O.paidIt(sid, from)
  ensure()
  local s = ships[sid]
  for i = 1, s and s.pays and table.getn(s.pays) or 0 do
    local p = s.pays[i]
    if p.own and (not p.from or not from or p.from == from) then return true end
  end
  return false
end
-- ... just these goods (a sighting before the item's name was known, or of a copied subject, is none of them)
function O.sawGoods(sid, qty, cod, from)
  ensure()
  local s = ships[sid]
  for i = 1, s and s.sights and table.getn(s.sights) or 0 do
    local x = s.sights[i]
    if x.own and x.qty == qty and x.cod == cod and (not x.from or x.from == from) then return true end
  end
  return false
end
-- the current version of an order (after edits); nil when unknown
function O.head(oid) ensure(); return headOf(orders[oid]) end

-- a reserved order (bought from a listing / accepted offer) is only for its seller and its buyer
function O.visibleTo(o, name)
  if not o then return false end
  if not o.seller then return true end
  name = name or EGM.Util.player()
  return name == o.seller or name == o.buyer
end

-- an order reserved for name is an agreement: a purchase from a listing of that char, or their accepted offer (the claim is
-- checked, not just the field; anyone can write a name into an order)
local function agreed(o, name)
  if not o or not o.seller or o.seller ~= name then return false end
  -- at what was agreed: the listed price, or the own offer (anything else is only what the buyer wrote)
  local l = o.lid and listings[o.lid]
  if l and l.seller == name and not l.suspect and purchaseOf(o, l, true) then return true end
  local of = o.bid and offers[o.bid]
  local from = of and orders[of.oid]
  return of and from and of.seller == name and not of.suspect and of.state == "accepted" and of.noid == o.oid and from.buyer == o.buyer and
    from.item == o.item and of.price == o.price and o.qty <= of.qty and true or false
end
function O.agreed(o, name) ensure(); return agreed(o, name or EGM.Util.player()) end

-- what waits for this char, for the counters on the tabs: buy = offers on own orders, sell = purchases to deliver, craft =
-- claims on own requests + materials to send + jobs to deliver (offers, deliver, mats: the same by kind). Entries in this char's name that only others brought do not count.
-- units on their way whose mail can still be paid: a C.O.D. goes back after 3 days (nobody reports that), a filled order takes no
-- more, a cancelled one only what was sent before
-- The age counts from the announcement, or from when this buyer saw the mail: a relayed copy with an older date hides nothing.
-- any = whatever its age (the buyer may have got it and say so)
-- C.O.D. mails this char's own check found Verified, kept until they are paid or gone (mail/inbox.lua): sid -> { oid, from, qty, cod, at,
-- till }. Only these bind the buyer: nothing anyone else says can add one, and a mail that EGM would not pay is none.
local function owed(sid)
  local c = EGM.DB and EGM.DB.char
  local w = c and c.owed and c.owed[sid]
  local now = EGM.Util.now()
  if not w or now > w.till or w.till - now > DUE or (w.at or 0) > now + 3600 then return nil end
  return w
end
local blocksMemo
local function due(o, any)
  if not o or o.state == "filled" or o.transit < 1 then return 0 end
  local n, now = 0, EGM.Util.now()
  for i = 1, table.getn(o.ships) do
    local s = o.ships[i]
    local from = s.at and math.max(s.at, o.created or 0, s.seenAt or 0)
    if from and not s.paid and not s.returned and (any or now - from <= DUE or owed(s.sid)) and not (o.cancelled and o.cancelAt and s.at > o.cancelAt) then n = n + s.qty end
  end
  return n
end
function O.due(o) ensure(); return due(o) end
function O.receivable(o) ensure(); return due(o, true) > 0 end
function O.todo()
  ensure()
  local me = EGM.Util.player()
  local t = { buy = 0, sell = 0, craft = 0, offers = 0, deliver = 0, mats = 0 }
  local asked = {} -- crafting requests that wait for the buyer: counted once, as the Craft tab shows them
  for i = 1, table.getn(offerList) do
    local of = offerList[i]
    local h = orders[of.head]
    if of.state == "pending" and of.buyer == me and h and not h.suspect then
      t.offers = t.offers + 1
      if not h.craft then t.buy = t.buy + 1
      elseif not asked[h.oid] then asked[h.oid] = true; t.craft = t.craft + 1 end
    end
  end
  for i = 1, table.getn(list) do
    local o = list[i]
    if o.seller == me and o.state == "open" and o.open > 0 and agreed(o, me) then
      if not o.craft then t.sell = t.sell + 1; t.deliver = t.deliver + 1
      elseif not o.mats or o.matsSent then t.craft = t.craft + 1; t.deliver = t.deliver + 1 end
    elseif o.buyer == me and o.craft and not o.suspect and due(o) > 0 then
      if not asked[o.oid] then t.craft = t.craft + 1 end -- a mail to pay
    elseif o.buyer == me and o.mats and o.seller and not o.matsSent and not o.suspect and o.state == "open" then
      t.craft = t.craft + 1; t.mats = t.mats + 1
    end
  end
  return t
end

-- offers: all (newest first), one, of one order (incl. its earlier versions), made by one seller, waiting for one buyer
function O.offers() ensure(); return offerList end
function O.offer(bid) ensure(); return offers[bid] end
function O.offersFor(oid)
  ensure()
  local out = {}
  for i = 1, table.getn(offerList) do
    local of = offerList[i]
    if of.oid == oid or of.head == oid then table.insert(out, of) end
  end
  return out
end
function O.offersBy(name)
  ensure()
  name = name or EGM.Util.player()
  local out = {}
  for i = 1, table.getn(offerList) do if offerList[i].seller == name then table.insert(out, offerList[i]) end end
  return out
end
function O.pendingOffers(name)
  ensure()
  name = name or EGM.Util.player()
  local out = {}
  for i = 1, table.getn(offerList) do
    local of = offerList[i]
    if of.state == "pending" and of.buyer == name then table.insert(out, of) end
  end
  return out
end

function O.lastFor(item)
  local l = EGM.DB.char.last and EGM.DB.char.last[tonumber(item)]
  if l then return l.price, l.qty end
  return nil
end

-- budget: real gold minus what own orders may still cost (open rest + sent and still payable) ----------------------
-- 0.3.2 speed: Browse asks for every row of a repaint. The sum is kept for the frame it was made in (the same order book,
-- the same second, no inbox change in between), so every answer is what a fresh count gives.
local commitMemo = nil
function B.committed()
  ensure()
  local t, nowT = GetTime and GetTime() or 0, EGM.Util.now()
  local m = commitMemo
  if m and m.list == list and m.t == t and m.now == nowT then return m.sum end
  local me, sum = EGM.Util.player(), 0
  for i = 1, table.getn(list) do
    local o = list[i]
    -- an order someone else brought in this char's name (perhaps forged) must not lock the budget
    if o.buyer == me and not o.suspect then sum = sum + o.price * (o.open + due(o)) end
  end
  commitMemo = { list = list, t = t, now = nowT, sum = sum }
  return sum
end
function B.available() return (GetMoney() or 0) - B.committed() end

-- a return is no refusal when, before it, other paid shipments already covered the order, or the buyer had paid a mail of
-- that order that a seller tried to send and the buyer saw (a delivery marked failed that arrived: the return is its duplicate)
local function duplicateReturn(s, o)
  local by, paidBefore = s.returnAt or s.returned or 0, 0
  for sid, x in pairs(ships) do
    if x ~= s and x.oid == s.oid and x.paid and x.paid <= by then
      if x.at and x.qty then paidBefore = paidBefore + x.qty
      elseif x.unannounced and x.seen and (x.failedBy or x.seenFrom) then return true end
    end
  end
  return paidBefore >= o.qty
end

-- a return is made good when goods that came later from the same seller are paid, and it is forgotten after a week (until
-- 2026-11-29 it blocked for good). What this char itself saw and paid counts; others' words cannot take it back.
B.RETURN_DAYS = 7
-- who sent it, as this char saw it; a sender who never announced it was only a copy of the subject
local function fromWhom(x) return x.ownFrom and x.claims and x.claims[x.ownFrom] and x.ownFrom or x.seller end
-- whom this char paid for it, and how many; nil when that was not noted (before 0.2.0)
local function ownPay(x)
  local best
  for i = 1, x.pays and table.getn(x.pays) or 0 do
    local p = x.pays[i]
    if p.own and p.from and (not best or p.qty > best.qty) then best = p end
  end
  return best
end
-- deliveries this char paid, to set against returns (each unit once)
local function paidGoods(me)
  local l = {}
  for _, x in pairs(ships) do
    local o = orders[x.oid]
    if o and o.buyer == me and x.paid and x.at then
      local p = ownPay(x)
      table.insert(l, { sid = x.sid, seller = p and p.from or fromWhom(x), item = o.item, at = x.paidAt or x.paid, came = x.seenAt or x.at, left = p and p.qty or x.ownQty or x.qty or 0 })
    end
  end
  table.sort(l, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.sid < b.sid end)
  return l
end
local function madeGood(s, seller, qty, item, goods)
  for i = 1, table.getn(goods) do
    local g = goods[i]
    if g.sid ~= s.sid and g.seller == seller and g.item == item and g.at > s.returnAt and g.came > s.returnAt and g.left > 0 and qty > 0 then
      local n = math.min(g.left, qty)
      g.left = g.left - n; qty = qty - n
    end
  end
  return qty
end
-- can that seller still deliver qty of this item to own open orders? (while blocked no new one can be made, no claim accepted)
local function canRedeliver(seller, item, qty, me)
  local n = 0
  for i = 1, table.getn(list) do
    local o = list[i]
    if o.buyer == me and o.item == item and not o.suspect and o.state == "open" and (not o.seller or o.seller == seller) and
      not (o.craft and o.mats and not o.seller) then n = n + o.open end
  end
  return n >= qty
end
-- what keeps this char from creating orders: { { kind = "unpaid" | "returned", sid, oid, name, item, qty, cod, seller, ends } }.
-- Unpaid ends when it is paid or has gone back, returned when a later delivery of that seller was paid or a week has passed.
function B.blocks()
  ensure()
  local me, now = EGM.Util.player(), EGM.Util.now()
  if blocksMemo and blocksMemo.at == now and blocksMemo.me == me then return blocksMemo.list end
  local out, back = {}, {}
  for sid in pairs(EGM.DB and EGM.DB.char and EGM.DB.char.owed or {}) do
    local w, x = owed(sid), ships[sid]
    local o = w and orders[w.oid]
    if o and o.buyer == me and not o.suspect and o.state ~= "filled" and o.paid + w.qty <= o.qty and not (x and (x.paid or x.returned)) then
      table.insert(out, { kind = "unpaid", sid = sid, oid = w.oid, name = o.name, item = o.item, qty = w.qty, cod = w.cod, seller = w.from, ends = w.till, gone = w.gone })
    end
  end
  for sid, s in pairs(ships) do
    local o = s.activeReturn and orders[s.oid]
    -- (a clock that ran ahead then must not keep it for that long)
    if o and o.buyer == me and s.at and not o.suspect and s.returnAt <= now + 3600 and now - s.returnAt <= B.RETURN_DAYS * 86400 and not duplicateReturn(s, o) then
      table.insert(back, s)
    end
  end
  table.sort(back, function(a, b) if a.returnAt ~= b.returnAt then return a.returnAt < b.returnAt end return a.sid < b.sid end)
  local goods = back[1] and paidGoods(me)
  for i = 1, table.getn(back) do
    local s = back[i]
    local o = orders[s.oid]
    -- as it was in the mail that went back (the first sighting may have been a copy of its subject)
    local r = EGM.DB.char.sentBack and EGM.DB.char.sentBack[s.sid]
    local seller = r and r.from or fromWhom(s)
    local left = madeGood(s, seller, r and r.qty or s.ownQty or s.qty or 1, o.item, goods)
    if left > 0 then
      table.insert(out, { kind = "returned", sid = s.sid, oid = s.oid, name = o.name, item = o.item, qty = left, cod = s.cod, seller = seller,
        ends = s.returnAt + B.RETURN_DAYS * 86400, again = canRedeliver(seller, o.item, left, me) })
    end
  end
  table.sort(out, function(a, b)
    if a.kind ~= b.kind then return a.kind == "unpaid" end
    if a.ends ~= b.ends then return a.ends < b.ends end
    return a.sid < b.sid
  end)
  blocksMemo = { at = now, me = me, list = out }
  return out
end
-- what the inbox found changed
function B.changed() blocksMemo = nil; commitMemo = nil end
-- nil, or why this char may not create orders now, in one line
function B.blocked()
  local l = B.blocks()
  local b, n, ends = l[1], table.getn(l), 0
  if not b then return nil end
  for i = 1, n do ends = math.max(ends, l[i].ends) end
  local what = (b.qty or "?") .. "x " .. (b.name or "?") .. " from " .. tostring(b.seller) .. (n > 1 and (" (and " .. (n - 1) .. " more)") or "")
  if b.kind == "unpaid" and b.gone then return "Blocked: " .. what .. " is not marked as paid. Ends by itself in " .. EGM.Util.left(ends) .. "." end
  if b.kind == "unpaid" then return "Blocked: pay the C.O.D. mail with " .. what .. ". Ends by itself in " .. EGM.Util.left(ends) .. "." end
  return "Blocked: you sent back " .. what .. ". Ends by itself in " .. EGM.Util.left(ends) .. "."
end

-- own open entries of one kind; entries in this char's name that only others brought do not count (they may be forged)
local function openCount(whoKey, reserved)
  ensure()
  local entries = whoKey == "buyer" and list or listingList
  local n, me = 0, EGM.Util.player()
  for i = 1, table.getn(entries) do
    local e = entries[i]
    if e[whoKey] == me and e.state == "open" and not e.relay and (whoKey == "seller" or (e.seller ~= nil) == reserved) then n = n + 1 end
  end
  return n
end

-- the AH unit price aux knows right now, as a note on the new entry (none on a crafting fee: the price is not the item's)
local function noteAH(d)
  local r = not d.mats and EGM.Util.ahLookup(d.item)
  local p = r and EGM.Util.finite(r.price)
  if not p then return d end
  p = math.floor(p + 0.5)
  local age = r.kind == "last" and math.floor(EGM.Util.finite(r.age) or (EGM.Journal.AH_MAX_AGE + 1)) or nil
  if p >= 1 and p <= EGM.Util.MAX_MONEY and (not age or age <= EGM.Journal.AH_MAX_AGE) then d.ah, d.aha = p, age end
  return d
end

-- checks and stores one order. f = {item, name, tex, stack, price, qty, hours, exp?, prev?, extraCost?, + CARRY fields}
-- freed = copper of own open orders this action cancels (edit / accept); extraCost = copper of a second order stored with it;
-- before = called after all checks, right before the order is stored (emits the cancel of the replaced order)
local function store(f, freed, before)
  local item, hours = tonumber(f.item), tonumber(f.hours)
  if not item then return nil, "Choose an item." end
  local qty, price = EGM.Util.validAmounts(f.qty, f.price)
  if not qty then return nil, "Quantity must be a finite whole number of at least 1; price must be finite and nonnegative." end
  price = math.floor(price)
  if price < 1 then return nil, "Set a unit price." end
  if hours ~= 24 and hours ~= 48 and hours ~= 168 then return nil, "Duration must be 24 hours, 48 hours or 7 days." end
  if not EGM.DB.hasGuild() then return nil, EGM.NO_GUILD end
  -- an edit replaces an open order (before); all other orders, accepted offers included, add one
  if (not before or f.seller) and openCount("buyer", f.seller ~= nil) >= O.MAX_OPEN then return nil, "You already have " .. O.MAX_OPEN .. " open " .. (f.seller and "purchases." or "orders.") end
  if f.seller and f.seller == EGM.Util.player() then return nil, "You cannot buy from yourself." end
  local why = B.blocked()
  if why then return nil, why end
  local total = EGM.Util.stackCOD(qty, price)
  if not total then return nil, EGM.Util.MONEY_LIMIT_ERROR end
  local extra = f.extraCost or 0
  if total + extra > (GetMoney() or 0) then return nil, "Not enough gold: the order costs " .. EGM.Util.moneyPlain(total + extra) .. "." end
  local avail = B.available() + (freed or 0)
  if total + extra > avail then return nil, "Not enough free budget: " .. EGM.Util.moneyPlain(avail) .. " left after your open orders." end
  local info = EGM.Util.itemInfo(item)
  if before then before() end
  local oid = EGM.Util.newId()
  local d = { oid = oid, buyer = EGM.Util.player(), item = item, name = f.name or (info and info.name) or ("Item " .. item),
    tex = f.tex or (info and info.tex), stack = f.stack or (info and info.stack) or 1, price = price, qty = qty, hours = hours,
    exp = f.exp or (EGM.Util.now() + hours * 3600), prev = f.prev }
  for k = 1, table.getn(CARRY) do d[CARRY[k]] = f[CARRY[k]] end
  local ev = EGM.Journal.emit("ORDER_CREATED", noteAH(d))
  if not ev then return nil, "Could not store the order." end
  -- the price to start from next time; a crafting fee is none (Restock would have ordered the item at the fee)
  if not f.seller and not f.mats then EGM.DB.char.last[item] = { price = price, qty = qty } end
  return oid
end

-- extra (optional): { craft = true } crafting order; { craft = true, mats = true } you send the materials, price = crafting fee
function O.create(item, name, tex, stack, price, qty, hours, extra)
  local f = { item = item, name = name, tex = tex, stack = stack, price = price, qty = qty, hours = hours }
  if type(extra) == "table" and extra.craft then
    f.craft = 1
    if extra.mats then f.mats = 1 end
  end
  return store(f)
end

function O.cancel(oid)
  local o = O.get(oid)
  if not o then return nil, "Unknown order." end
  if o.buyer ~= EGM.Util.player() then return nil, "Only the buyer can cancel an order." end
  -- open and in-transit orders can be cancelled; deliveries sent before the cancel stay valid (Mail.validate)
  if o.state ~= "open" and o.state ~= "transit" then return nil, "The order is " .. o.state .. "." end
  EGM.Journal.emit("ORDER_CANCEL", { oid = oid })
  return true
end

local NOT_YOURS = "This character did not create this order on this PC (it may be forged). You can only cancel it."
-- edit an open order: unit price, the quantity still wanted, duration (nil = keep the expiry). Stored as cancel + a new order
-- that names the old one (older clients see exactly that); deliveries already sent stay valid on the old order.
function O.edit(oid, price, qty, hours)
  local o = O.get(oid)
  if not o then return nil, "Unknown order." end
  if o.buyer ~= EGM.Util.player() then return nil, "Only the buyer can change an order." end
  if o.state ~= "open" and o.state ~= "transit" then return nil, "The order is " .. o.state .. "." end
  if o.suspect then return nil, NOT_YOURS end
  -- a purchase / accepted offer is an agreement with one seller (and may carry sent materials): cancel it, never change it
  if o.seller then return nil, "A reserved order can only be cancelled, not changed." end
  hours = tonumber(hours)
  if tonumber(price) == o.price and tonumber(qty) == o.open and not hours then return nil, "Nothing changed." end
  local f = { item = o.item, name = o.name, tex = o.tex, stack = o.stack, price = price, qty = qty, prev = o.oid }
  for k = 1, table.getn(CARRY) do f[CARRY[k]] = o[CARRY[k]] end
  if hours then f.hours = hours else f.hours = o.hours or 48; f.exp = o.exp end
  return store(f, o.price * o.open, function() EGM.Journal.emit("ORDER_CANCEL", { oid = o.oid }) end)
end

-- relist an expired order: a new order, by default for the part that was never delivered (sent but unpaid deliveries
-- stay valid on the old order and are not ordered again). The new order names the old one, which then shows as relisted.
-- Returns the quantity a relist would order, or nil + why not.
function O.relistable(o)
  if type(o) == "string" then o = O.get(o) end
  if not o then return nil, "Unknown order." end
  if o.buyer ~= EGM.Util.player() then return nil, "Only the buyer can relist an order." end
  if o.suspect then return nil, NOT_YOURS end
  if o.state ~= "expired" or o.replacedBy then return nil, "Only an expired order can be relisted." end
  if o.seller then return nil, "A reserved order cannot be relisted. Create a new order instead." end
  local rest = o.qty - o.paid - o.transit
  if rest < 1 then return nil, "Everything was delivered: nothing to relist." end
  return rest
end

function O.relist(oid, price, qty, hours)
  local rest, why = O.relistable(oid)
  if not rest then return nil, why end
  local o = O.get(oid)
  local f = { item = o.item, name = o.name, tex = o.tex, stack = o.stack, price = price or o.price, qty = qty or rest,
    hours = tonumber(hours) or o.hours or 48, prev = o.oid }
  for k = 1, table.getn(CARRY) do f[CARRY[k]] = o[CARRY[k]] end
  return store(f)
end

-- a payment nobody noticed is confirmed by the one who got the gold (2026-11-29; until then the buyer could say it himself).
-- It counts like the gold mail that the seller's client finds by itself (SHIP_GOLD). -> the oldest delivery to confirm, or nil, why
local function arrived(x) return x.seen and sighted(x) end
local function fromOthers(x, me) local c = x.claims and x.claims[me]; return (not c or c.relay) and true or false end
function O.fromOthers(sid) local x = O.shipment(sid); return x and fromOthers(x, EGM.Util.player()) or false end
function O.unconfirmed(oid)
  local o = O.get(oid)
  local me, best, sent, unseen = EGM.Util.player(), nil, false, false
  for i = 1, o and table.getn(o.ships) or 0 do
    local x = o.ships[i]
    if x.seller == me and o.buyer ~= me then
      sent = true
      if not x.paid and not x.returned then
        if not arrived(x) then unseen = true
        else
          -- what only others say this char sent comes last (it may be forged)
          local r, br = fromOthers(x, me), best and fromOthers(best, me)
          if not best or (br and not r) or (br == r and (x.at < best.at or (x.at == best.at and x.sid < best.sid))) then best = x end
        end
      end
    end
  end
  if best then return best end
  if not sent then return nil, "You have not delivered anything of this." end
  if unseen then return nil, "The buyer has not seen your mail yet." end
  return nil, "Nothing is unpaid here."
end
function O.confirmGold(sid)
  local x = O.shipment(sid)
  local o = x and O.get(x.oid)
  if not o or x.seller ~= EGM.Util.player() or o.buyer == x.seller then return nil, "Only the one who delivered it can confirm the gold." end
  if not arrived(x) then return nil, "The buyer has not seen your mail yet." end
  if x.paid or x.returned then return nil, "Nothing is unpaid here." end
  if not EGM.Journal.emit("SHIP_GOLD", { sid = sid, oid = x.oid, cod = x.cod }) then return nil, EGM.NO_GUILD end
  return true
end

O.NEED_RECIPE = "Open your profession window once: a claim needs your recipe for this item."
-- counter-offers -------------------------------------------------------------------------------------------
-- a seller offers qty at his price on someone's open order; on a crafting order this is the crafter's claim, with the
-- materials per craft (mats "id:n,..", made = items per craft) when the buyer sends the materials
function O.makeOffer(oid, price, qty, mats, made)
  local o = O.head(oid)
  if not o then return nil, "Unknown order." end
  local me = EGM.Util.player()
  if o.buyer == me then return nil, "This is your own order." end
  if o.seller then return nil, "This order is reserved for " .. o.seller .. "." end
  if o.state ~= "open" or o.open < 1 then return nil, "The order is not open." end
  if not EGM.DB.hasGuild() then return nil, EGM.NO_GUILD end
  qty, price = EGM.Util.validAmounts(qty, price)
  if not qty or qty > 10000 then return nil, "Enter a quantity of at least 1." end
  price = math.floor(price)
  if price < 1 then return nil, "Set a unit price." end
  if qty > o.open then return nil, "Only " .. o.open .. " still open." end
  if not EGM.Util.stackCOD(qty, price) then return nil, EGM.Util.MONEY_LIMIT_ERROR end
  if mats and not EGM.Journal.parseMats(mats) then mats = nil end
  if o.mats and not mats then return nil, O.NEED_RECIPE end
  -- a claim is the promise to craft it; who has the finished item delivers it (when the buyer does not send the materials)
  if o.craft and not (EGM.Recipes and EGM.Recipes.canCraft and EGM.Recipes.canCraft(o.item)) then return nil, O.NEED_RECIPE end
  local bid = EGM.Util.newId("B")
  local ev = EGM.Journal.emit("OFFER_MADE", { bid = bid, oid = o.oid, seller = me, price = price, qty = qty, mats = mats,
    made = mats and tonumber(made) or nil })
  if not ev then return nil, "Could not store the offer." end
  return bid
end

function O.withdrawOffer(bid)
  local of = O.offer(bid)
  if not of then return nil, "Unknown offer." end
  if of.seller ~= EGM.Util.player() then return nil, "Only the seller can withdraw an offer." end
  if of.state ~= "pending" then return nil, "The offer is " .. of.state .. "." end
  EGM.Journal.emit("OFFER_WITHDRAW", { bid = bid, oid = of.oid })
  return true
end

function O.declineOffer(bid)
  local of = O.offer(bid)
  if not of then return nil, "Unknown offer." end
  if of.buyer ~= EGM.Util.player() then return nil, "Only the buyer can answer an offer." end
  if of.state ~= "pending" then return nil, "The offer is " .. of.state .. "." end
  EGM.Journal.emit("OFFER_ANSWER", { bid = bid, oid = of.oid, ans = "decline" })
  return true
end

-- accept: the offered amount becomes an order reserved for the seller at his price; the rest of the order stays open at the
-- old price (cancel + new order, as an edit). Returns the reserved order's id.
function O.acceptOffer(bid)
  local of = O.offer(bid)
  if not of then return nil, "Unknown offer." end
  if of.buyer ~= EGM.Util.player() then return nil, "Only the buyer can answer an offer." end
  if of.state ~= "pending" then return nil, "The offer is " .. of.state .. "." end
  local h = O.head(of.oid)
  if not h or h.open < 1 then return nil, "The order is not open." end
  if h.suspect then return nil, NOT_YOURS end
  if h.mats and not EGM.Journal.parseMats(of.mats) then return nil, "This claim has no material list; the crafter has to claim again." end
  if h.mats and not of.made then return nil, "This claim does not say how many pieces one craft makes; the crafter has to claim again." end
  local q = math.min(of.qty, h.open)
  local rest = h.open - q
  local f = { item = h.item, name = h.name, tex = h.tex, stack = h.stack, price = of.price, qty = q, hours = O.RESERVE_HOURS,
    seller = of.seller, bid = bid, craft = h.craft, mats = h.mats, made = of.made, matlist = of.mats }
  if rest > 0 then f.extraCost = h.price * rest end
  local noid, err = store(f, h.price * h.open, function()
    EGM.Journal.emit("ORDER_CANCEL", { oid = h.oid })
    if rest > 0 then
      EGM.Journal.emit("ORDER_CREATED", noteAH({ oid = EGM.Util.newId(), buyer = h.buyer, item = h.item, name = h.name, tex = h.tex,
        stack = h.stack, price = h.price, qty = rest, hours = h.hours, exp = h.exp, prev = h.oid, craft = h.craft, mats = h.mats }))
    end
  end)
  if not noid then return nil, err end
  EGM.Journal.emit("OFFER_ANSWER", { bid = bid, oid = of.oid, ans = "accept", noid = noid })
  return noid
end

-- the materials of a mats order: array {item, count} for its whole quantity (crafts rounded up), or nil
function O.materials(o)
  if not o or not o.matlist then return nil end
  local per = EGM.Journal.parseMats(o.matlist)
  if not per then return nil end
  local crafts = math.ceil(o.qty / (o.made or 1))
  local out = {}
  for i = 1, table.getn(per) do table.insert(out, { item = per[i].item, count = per[i].count * crafts }) end
  return out
end

-- sell listings ---------------------------------------------------------------------------------------------
function L.list() ensure(); return listingList end
function L.get(lid) ensure(); return listings[lid] end

local function listStore(f, before)
  local item, hours = tonumber(f.item), tonumber(f.hours)
  if not item then return nil, "Choose an item." end
  local qty, price = EGM.Util.validAmounts(f.qty, f.price)
  if not qty or qty > 10000 then return nil, "Quantity must be a whole number from 1 to 10000." end
  price = math.floor(price)
  if price < 1 then return nil, "Set a unit price." end
  if hours ~= 24 and hours ~= 48 and hours ~= 168 then return nil, "Duration must be 24 hours, 48 hours or 7 days." end
  if not EGM.DB.hasGuild() then return nil, EGM.NO_GUILD end
  if not before and openCount("seller") >= O.MAX_OPEN then return nil, "You already have " .. O.MAX_OPEN .. " open listings." end
  local info = EGM.Util.itemInfo(item)
  local stack = f.stack or (info and info.stack) or 1
  if not EGM.Util.stackCOD(math.min(qty, stack), price) then return nil, EGM.Util.MONEY_LIMIT_ERROR end
  if before then before() end
  local lid = EGM.Util.newId("L")
  local ev = EGM.Journal.emit("LIST_CREATED", noteAH({ lid = lid, seller = EGM.Util.player(), item = item,
    name = f.name or (info and info.name) or ("Item " .. item), tex = f.tex or (info and info.tex), stack = stack,
    price = price, qty = qty, hours = hours, exp = f.exp or (EGM.Util.now() + hours * 3600), prev = f.prev, disc = f.disc }))
  if not ev then return nil, "Could not store the listing." end
  return lid
end

-- on the guild bank character every listing carries the bank's discounts per rank
function L.create(item, name, tex, stack, price, qty, hours)
  return listStore({ item = item, name = name, tex = tex, stack = stack, price = price, qty = qty, hours = hours,
    disc = EGM.Bank.listingDisc() })
end

function L.cancel(lid)
  local l = L.get(lid)
  if not l then return nil, "Unknown listing." end
  if l.seller ~= EGM.Util.player() then return nil, "Only the seller can cancel a listing." end
  if l.cancelled then return nil, "The listing is cancelled." end
  EGM.Journal.emit("LIST_CANCEL", { lid = lid })
  return true
end

-- price, the amount still for sale, duration (nil = keep the expiry). Purchases made so far stay with the old listing.
function L.edit(lid, price, qty, hours)
  local l = L.get(lid)
  if not l then return nil, "Unknown listing." end
  if l.seller ~= EGM.Util.player() then return nil, "Only the seller can change a listing." end
  if l.suspect then return nil, "This character did not create this listing on this PC (it may be forged). You can only cancel it." end
  if l.state ~= "open" and l.state ~= "soldout" then return nil, "The listing is " .. l.state .. "." end
  -- the guild bank's change takes its current discounts; any other keeps what the listing had
  local f = { item = l.item, name = l.name, tex = l.tex, stack = l.stack, price = price, qty = qty, prev = l.lid,
    disc = EGM.Bank.isBank() and EGM.Bank.listingDisc() or l.discText }
  hours = tonumber(hours)
  if hours then f.hours = hours else f.hours = l.hours or 48; f.exp = l.exp end
  return listStore(f, function() EGM.Journal.emit("LIST_CANCEL", { lid = l.lid }) end)
end

-- buy from a listing: an order reserved for the seller at the listed price; the seller delivers it by C.O.D. as usual
function L.buy(lid, qty)
  local l = L.get(lid)
  if not l then return nil, "Unknown listing." end
  if l.seller == EGM.Util.player() then return nil, "This is your own listing." end
  if l.state ~= "open" then return nil, "The listing is " .. l.state .. "." end
  qty = EGM.Util.validAmounts(qty, l.price)
  if not qty then return nil, "Enter a quantity of at least 1." end
  if qty > l.avail then return nil, "Only " .. l.avail .. " still for sale." end
  -- guild bank listing: the price of this char's rank, never guessed while the roster still loads
  if l.disc and not EGM.Bank.pctFor(l, EGM.Util.player()) then return nil, "The guild roster is still loading: try again in a moment." end
  return store({ item = l.item, name = l.name, tex = l.tex, stack = l.stack, price = EGM.Bank.priceFor(l, EGM.Util.player()), qty = qty, hours = O.RESERVE_HOURS,
    seller = l.seller, lid = lid })
end
