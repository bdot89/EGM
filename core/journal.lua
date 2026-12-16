-- EGM core: append-only event journal (idempotent by id). First-hand rules: an event about a char only counts when that char sent it.
EGM = EGM or {}
local J = {}
EGM.Journal = J

local index = {}
local orderIds = {}
local listIds = {}

-- LEGACY: the types every client since 0.1.0 stores; their count/newest is what HI/PING report, so older clients stay in sync.
-- EXT (0.2.0): counter-offers, sell listings, crafting materials, the seller's word that the gold arrived. Older clients drop them; new clients sync them separately (XS/XW).
local LEGACY = { ORDER_CREATED = 1, ORDER_CANCEL = 1, SHIP_SENT = 1, SHIP_FAILED = 1, SHIP_SEEN = 1, SHIP_PAID = 1, SHIP_RETURNED = 1 }
local EXT = { SHIP_GOLD = 1, OFFER_MADE = 1, OFFER_ANSWER = 1, OFFER_WITHDRAW = 1, LIST_CREATED = 1, LIST_CANCEL = 1, MATS_SENT = 1 }
local TYPES = {}
for k in pairs(LEGACY) do TYPES[k] = 1 end
for k in pairs(EXT) do TYPES[k] = 1 end
J.LEGACY, J.EXT = LEGACY, EXT
function J.isExt(t) return EXT[t] and true or false end
-- old and new types are counted apart by the sync, so an id counts once per kind: one kind must not use up the other's id
local function key(id, t) if EXT[t] then return "x" .. id end return "l" .. id end
local function held(id) return index["l" .. id] or index["x" .. id] end

local function events() return EGM.DB.events() end
local valid

-- Limits (2026-11-29: 3000 events of one sender, and dates in the far future, were believed). As long as a relayed entry
-- is believed on its origin field, refusing to store by origin can be turned against the origin (forged relays use up the
-- allowance of the real ones), and 0.1.x clients and the guild chat bot keep what we refuse, so the sync counts part for
-- good. Therefore everything valid is stored; only how fast one sending client may bring new entries is limited (the rest
-- comes with a later sync), and orders.lua bounds what counts and is shown.
J.FUTURE = 86400             -- seconds an event may lie ahead of this PC's clock (wrong clocks)
J.FLOOR = 1793400000         -- 2026-10-31: no event is older than the addon
J.MAX_TTL = 168 * 3600       -- longest duration the addon offers
J.RATE_BURST, J.RATE_HOUR = 5000, 5000 -- new events accepted from one sending client (its relays included)
local rates = {}
local clockOrigins, clockCount, clockWarned = {}, 0, false

function J.plausible(at) return at >= J.FLOOR and at <= EGM.Util.now() + J.FUTURE end
local function refill(from)
  local now = GetTime()
  local r = rates[from]
  if not r then r = { left = J.RATE_BURST, at = now }; rates[from] = r end
  r.left = math.min(J.RATE_BURST, r.left + (now - r.at) * J.RATE_HOUR / 3600)
  r.at = now
  return r
end
local function takeRate(from)
  local r = refill(from)
  if r.left < 1 then return false end
  r.left = r.left - 1
  return true
end
-- true = this client's allowance is used up: asking it for its data now brings little
function J.throttled(from) return refill(from).left < 100 end
-- new events of three chars (from themselves) lie in the future: it is this PC's clock
local function checkClock(ev, from)
  if clockWarned or from ~= ev.o or ev.at <= EGM.Util.now() + J.FUTURE or clockOrigins[ev.o] then return end
  clockOrigins[ev.o] = true
  clockCount = clockCount + 1
  if clockCount < 3 then return end
  clockWarned = true
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff2020[ErrorGuildMarket]|r The clock of this PC seems to be wrong (more than a day behind your guildmates). Their new orders show up once it is set right.")
  end
end

function J.load()
  J.version = (J.version or 0) + 1
  index, orderIds, listIds = {}, {}, {}
  clockOrigins, clockCount = {}, 0
  J.resetWitness()
  local list = events()
  local kept = 0
  for i = 1, table.getn(list) do
    local ev = list[i]
    list[i] = nil
    if valid(ev) then
      kept = kept + 1; list[kept] = ev
      ev.wc, ev.wd, ev.rx = nil, nil, nil -- marks of test builds of 2026-11-29
      index[key(ev.id, ev.t)] = ev
      if ev.t == "ORDER_CREATED" then orderIds[ev.d.oid] = true end
      if ev.t == "LIST_CREATED" then listIds[ev.d.lid] = true end
    end
  end
  table.setn(list, kept) -- Lua 5.0: without it getn keeps the old length and later inserts leave holes
  if EGM.Orders and EGM.Orders.invalidate then EGM.Orders.invalidate() end
  if J.importLocal then J.importLocal() end
end

-- shape check + who may say what (the origin must be the char the event is about)
local function shortStr(v, max) return type(v) == "string" and v ~= "" and string.len(v) <= max end
-- item names are shown as they are: no "|" (colors, links) and no control characters
local NUMERIC = { "item", "price", "qty", "hours", "exp", "stack", "cod", "active" } -- numeric fields (one table, not one per check)
local NUMERIC_N = 8
local function plainName(v) return shortStr(v, 64) and not string.find(v, "[|%c]") end
local IDS = { "oid", "sid", "buyer", "seller", "lid", "bid", "prev", "noid", "to", "from" }
valid = function(ev)
  if type(ev) ~= "table" or type(ev.id) ~= "string" or not TYPES[ev.t] or type(ev.o) ~= "string" or type(ev.d) ~= "table" then return nil end
  ev.at = tonumber(ev.at)
  if not EGM.Util.finite(ev.at) then return nil end
  local d = ev.d
  -- ids are text; one sent as a number (wire type n) made every later sort of the orders fail, also after a reload.
  -- 0.1.x stores such an event, so it is kept (sync counts) with the id as text.
  for i = 1, table.getn(IDS) do
    local k = IDS[i]
    if type(d[k]) == "number" then d[k] = tostring(d[k]) end
  end
  -- No oversized strings (security review 2026-11-29: a 60 KB item name was stored, relayed and exported). Legacy events
  -- must still be stored whenever a 0.1.x client stores them, or the HI/PING counts never match again: those are cut,
  -- 0.2.0 events are refused.
  for k, v in pairs(d) do
    if type(v) == "string" and string.len(v) > 300 then
      if EXT[ev.t] then return nil end
      d[k] = string.sub(v, 1, 300)
    end
  end
  -- Keep 0.1.8 acceptance, excluding only non-finite numeric fields (also wire strings).
  for i = 1, NUMERIC_N do
    local n = tonumber(d[NUMERIC[i]])
    if n and not EGM.Util.finite(n) then return nil end
  end
  if ev.t == "ORDER_CREATED" then
    d.item = tonumber(d.item); d.price = tonumber(d.price); d.qty = tonumber(d.qty); d.hours = tonumber(d.hours); d.exp = tonumber(d.exp); d.stack = tonumber(d.stack) or 1
    if not (d.oid and d.buyer == ev.o and d.item and d.price and d.price > 0 and d.qty and d.qty > 0 and d.exp) then return nil end
    if d.name ~= nil and not plainName(d.name) then d.name = nil end
    if d.tex ~= nil and not shortStr(d.tex, 128) then d.tex = nil end
    J.cleanOptional(d)
  elseif ev.t == "SHIP_SENT" then
    d.qty = tonumber(d.qty); d.cod = tonumber(d.cod); d.item = tonumber(d.item)
    if not (d.sid and d.oid and d.seller == ev.o and d.qty and d.cod) then return nil end
  elseif EXT[ev.t] then
    return J.validExt(ev)
  else
    if not d.oid then return nil end
    if ev.t ~= "ORDER_CANCEL" and not d.sid then return nil end
    -- 0.2.0: who the mail came from (kept on every shipment event: what is dropped here is passed on without it)
    if d.from ~= nil and (ev.t == "ORDER_CANCEL" or not shortStr(d.from, 24)) then d.from = nil end
  end
  return true
end

local function str(v, max) return type(v) == "string" and v ~= "" and string.len(v) <= (max or 64) end
local function int(v, lo, hi)
  v = tonumber(v)
  if not (v and EGM.Util.finite(v) and v == math.floor(v) and v >= lo and v <= hi) then return nil end
  return v
end
J.MATS_MAX = 200
-- "id:n,id:n" (reagent item id : count per craft), at most 8 entries
function J.parseMats(s)
  if not str(s, J.MATS_MAX) then return nil end
  local out = {}
  for id, n in string.gfind(s, "(%d+):(%d+)") do
    id, n = tonumber(id), tonumber(n)
    if id and n and n >= 1 and n <= 1000 then table.insert(out, { item = id, count = n }) end
  end
  if table.getn(out) == 0 or table.getn(out) > 8 then return nil end
  return out
end

-- optional 0.2.0 fields of ORDER_CREATED (older clients ignore them): invalid ones are dropped, never the order
--   seller = reserved for this char only (bought from a listing or an accepted offer), lid = listing, bid = accepted offer,
--   prev = this order replaces the buyer's order prev (edit), craft = 1 crafting order, mats = 1 the buyer sends the materials
--   (price is the crafting fee), made/matlist = materials per craft for a mats order,
--   ah/aha = the creator's own note of the AH unit price (aux) and its age in seconds (see cleanAH)
function J.cleanOptional(d)
  J.cleanAH(d)
  if d.seller ~= nil and not (str(d.seller, 24) and d.seller ~= d.buyer) then d.seller = nil end
  if d.lid ~= nil and not str(d.lid, 24) then d.lid = nil end
  if d.bid ~= nil and not str(d.bid, 24) then d.bid = nil end
  if d.prev ~= nil and not (str(d.prev, 24) and d.prev ~= d.oid) then d.prev = nil end
  if d.craft ~= nil then d.craft = int(d.craft, 1, 1) end
  if d.mats ~= nil then d.mats = int(d.mats, 1, 1) end
  if d.made ~= nil then d.made = int(d.made, 1, 1000) end
  if d.matlist ~= nil and not J.parseMats(d.matlist) then d.matlist = nil end
end

-- the AH price the creator's aux knew when the entry was made: a note of their own, only used for "compared to the AH" in
-- the statistics. Anything odd is dropped, never the entry.
J.AH_MAX_AGE = 7 * 86400
function J.cleanAH(d)
  if d.ah == nil and d.aha == nil then return end
  d.ah = int(d.ah, 1, EGM.Util.MAX_MONEY)
  if d.aha ~= nil then
    d.aha = int(d.aha, 0, J.AH_MAX_AGE)
    if not d.aha then d.ah = nil end -- an age that makes no sense: the price is not trusted either
  end
  if not d.ah then d.aha = nil end
end

-- 0.2.0 event types; who may say it is checked against the order/listing when orders are derived (like ORDER_CANCEL)
function J.validExt(ev)
  local d, t = ev.d, ev.t
  if t == "OFFER_MADE" then
    d.price = int(d.price, 1, EGM.Util.MAX_MONEY); d.qty = int(d.qty, 1, 10000)
    if not (str(d.bid, 24) and str(d.oid, 24) and d.seller == ev.o and d.price and d.qty) then return nil end
    if d.made ~= nil then d.made = int(d.made, 1, 1000) end
    if d.mats ~= nil and not J.parseMats(d.mats) then d.mats = nil end
  elseif t == "OFFER_ANSWER" then
    if not (str(d.bid, 24) and str(d.oid, 24) and (d.ans == "accept" or d.ans == "decline")) then return nil end
    if d.noid ~= nil and not str(d.noid, 24) then d.noid = nil end
  elseif t == "OFFER_WITHDRAW" then
    if not (str(d.bid, 24) and str(d.oid, 24)) then return nil end
  elseif t == "LIST_CREATED" then
    d.item = tonumber(d.item); d.price = int(d.price, 1, EGM.Util.MAX_MONEY); d.qty = int(d.qty, 1, 10000)
    d.hours = tonumber(d.hours); d.exp = tonumber(d.exp); d.stack = tonumber(d.stack) or 1
    if not (str(d.lid, 24) and d.seller == ev.o and d.item and d.price and d.qty and d.exp and EGM.Util.finite(d.exp)) then return nil end
    if d.name ~= nil and not plainName(d.name) then d.name = nil end
    if d.tex ~= nil and not str(d.tex, 128) then d.tex = nil end
    if d.prev ~= nil and not (str(d.prev, 24) and d.prev ~= d.lid) then d.prev = nil end
    -- 0.3.0 guild bank: discount per guild rank, "rank:pct,..." (stays text: the wire carries no tables)
    if d.disc ~= nil and not (EGM.Bank and EGM.Bank.parse(d.disc)) then d.disc = nil end
    J.cleanAH(d)
  elseif t == "SHIP_GOLD" then
    d.cod = int(d.cod, 1, EGM.Util.MAX_MONEY)
    if not (str(d.sid, 24) and str(d.oid, 24) and d.cod) then return nil end
  elseif t == "LIST_CANCEL" then
    if not str(d.lid, 24) then return nil end
  elseif t == "MATS_SENT" then
    d.n = int(d.n, 1, 1000)
    if not (str(d.oid, 24) and str(d.to, 24) and d.n) then return nil end
  end
  return true
end

-- Storage/relay rule: a member's events always count; events of a non-member only for an order the bucket already
-- holds (shipments/payments of an ex-member's order keep syncing), never a new order. Roster unknown: store everything.
function J.allowed(ev)
  local c = EGM.Roster and EGM.Roster.counts
  if not c or c(ev.o) then return true end
  if ev.t == "ORDER_CREATED" or ev.t == "LIST_CREATED" then return false end
  if type(ev.d) ~= "table" then return false end
  if ev.d.oid and orderIds[ev.d.oid] then return true end
  return ev.d.lid and listIds[ev.d.lid] and true or false
end
-- relay only once the roster is known, and only what is allowed
function J.relayable(ev)
  if not (EGM.Roster and EGM.Roster.known and EGM.Roster.known()) then return false end
  return J.allowed(ev)
end

-- from = sender of the addon message (nil = this client)
-- An event under this char's name that this char never created arrived from someone else: say so once (security review
-- 2026-11-29: a relayed event is believed on its origin field, which the relaying client writes itself).
local warnedForged = {}
local function checkForged(ev, from)
  local me = EGM.Util.player()
  if ev.o ~= me or not from or from == me or warnedForged[ev.id] then return end
  local c = EGM.DB.char
  if not c.ownSince or ev.at < c.ownSince or (c.own and c.own[ev.id]) then return end
  warnedForged[ev.id] = true
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff2020[ErrorGuildMarket]|r An entry in your name that this character did not create came in via " ..
      tostring(from) .. ": " .. tostring(ev.t) .. (ev.d and ev.d.oid and (" (Order #" .. EGM.Util.shortId(ev.d.oid) .. ")") or "") ..
      ". That is normal after a game crash or when you play on another PC; otherwise someone may have forged it: tell an officer.")
  end
end
J.checkForged = checkForged

-- true = in this char's name but brought by someone else: perhaps forged (or this char's own from another PC / lost in a
-- crash). Such an order is never "Verified" for payment (mail/inbox.lua) and cannot be changed or accepted on, only
-- cancelled. What this char created itself is stored without relay mark; a known event id proves nothing, ids are public.
function J.suspect(ev) return ev.relay ~= nil and ev.o == EGM.Util.player() end

-- another origin under an id that is held: only its real creator (by the hash in the id) may take it back
local function takesBack(ev, have)
  return ev.o ~= have.o and EGM.Util.idFits(ev.id, ev.o) and not EGM.Util.idFits(have.id, have.o)
end
local function remember(ev)
  if ev.t == "ORDER_CREATED" then orderIds[ev.d.oid] = true; J.cacheItem(ev.d) end
  if ev.t == "LIST_CREATED" then listIds[ev.d.lid] = true; J.cacheItem(ev.d) end
end
local function changed()
  if EGM.Orders and EGM.Orders.invalidate then EGM.Orders.invalidate() end
  EGM.Fire("STATE") -- no event: a chat notice for it was given when it first came in
end

-- Witness (optional, comm.lua): a char that is nearly always online (the guild chat bot) says what it heard from an entry's
-- origin itself (copies), or that the origin did not send it (disputed). Never needed: without a witness, or while it says
-- nothing, every entry counts as it always did. Both are kept apart from the journal, for this session only: when the
-- witness is wrong, gone or replaced, nothing of it remains. First-hand entries and entries in this char's own name are
-- never touched, payment never relies on it.
local copies, disputed = {}, {} -- id -> { by, ev } / id -> name of the witness
local witnessLive = false      -- heard within the last half hour
function J.witness()
  local m = EGM.DB.syncMeta and EGM.DB.syncMeta()
  return m and m.witness or nil
end
function J.resetWitness() copies, disputed = {}, {} end
function J.setWitnessLive(on)
  on = on and true or false
  if on == witnessLive then return end
  witnessLive = on
  if next(disputed) then changed() end
end
function J.denied(ev)
  return witnessLive and ev.relay ~= nil and ev.o ~= EGM.Util.player() and disputed[ev.id] ~= nil and disputed[ev.id] == J.witness()
end
function J.confirmed(ev)
  if not ev.relay or not next(copies) then return nil end -- speed: the order rebuild asks for every event
  local x = copies[key(ev.id, ev.t)]
  return x and x.by == J.witness() and x.ev or nil
end
-- what counts for a stored entry: the witness's copy if there is one, else the entry itself
function J.view(ev) return J.confirmed(ev) or ev end
-- nil = first-hand, 1 = the witness heard it first-hand, 2 = relayed
function J.rank(ev)
  if not ev.relay then return nil end
  return J.confirmed(ev) and 1 or 2
end
-- the witness sends an entry exactly as it heard it from its origin
function J.attest(ev, from)
  local me = EGM.Util.player()
  if not EGM.DB.hasGuild() or type(ev) ~= "table" or ev.o == me or not valid(ev) or not J.allowed(ev) then return false end
  local have = index[key(ev.id, ev.t)]
  if have and (not have.relay or have.o == me) then return false end
  if have and not (have.o == ev.o and have.t == ev.t) and not takesBack(ev, have) then return false end
  local was = copies[key(ev.id, ev.t)]
  copies[key(ev.id, ev.t)] = { by = from, ev = { id = ev.id, t = ev.t, o = ev.o, at = ev.at, d = ev.d, relay = 1 } }
  disputed[ev.id] = nil
  if not have then
    if not J.add(ev, from) then copies[key(ev.id, ev.t)] = was; return false end
    return true
  end
  remember(ev)
  changed()
  return true
end
-- the witness says the origin did not send this. Returns the entry if this char itself created it: then it is sent again,
-- which settles it for everyone.
function J.deny(id, from)
  local have = held(id)
  if not have then return nil end
  if have.o == EGM.Util.player() then return not have.relay and have or nil end
  if have.relay and disputed[id] ~= from then
    disputed[id] = from
    copies["l" .. id], copies["x" .. id] = nil, nil
    changed()
  end
  return nil
end
function J.disputedBy(id) return disputed[id] end
function J.get(id) return held(id) end

-- from = sender of the addon message (nil = this client); trusted = from this PC's share file, no rate limit
function J.add(ev, from, trusted)
  if not EGM.DB.hasGuild() then return false end -- no guild, no market
  if type(ev) == "table" and type(ev.id) == "string" and type(ev.t) == "string" and index[key(ev.id, ev.t)] then
    -- the origin itself sends an event we only had relayed: its own copy is what counts (the relayed one may have carried
    -- another content). Under another origin only the id's real creator gets it: event ids are public, so anyone could
    -- otherwise overwrite someone else's entry with "his" copy of the same id.
    local have = index[key(ev.id, ev.t)]
    if type(have) == "table" and from and from == ev.o and have ~= ev and
      ((have.relay and ev.o == have.o and ev.t == have.t) or (ev.o ~= have.o and valid(ev) and takesBack(ev, have))) and
      valid(ev) and J.allowed(ev) then
      have.o, have.t, have.at, have.d = ev.o, ev.t, ev.at, ev.d
      J.forgetWire(have)
      J.version = J.version + 1
      have.relay = nil
      copies[key(ev.id, ev.t)], disputed[ev.id] = nil, nil
      remember(ev)
      J.shareDirty = true
      changed()
    end
    return false
  end
  if not valid(ev) then return false end
  if from and not J.allowed(ev) then return false end
  if from and from ~= ev.o then ev.relay = 1 end
  if from and not trusted then
    if not takeRate(from) then return false end -- a later sync brings it
    checkClock(ev, from)
  end
  if ev.relay then checkForged(ev, from) end
  table.insert(events(), ev)
  index[key(ev.id, ev.t)] = ev
  J.shareDirty = true
  if ev.t == "ORDER_CREATED" then
    local d = ev.d
    orderIds[d.oid] = true
    J.cacheItem(d)
  elseif ev.t == "LIST_CREATED" then
    local d = ev.d
    listIds[d.lid] = true
    J.cacheItem(d)
  end
  if EGM.Orders and EGM.Orders.invalidate then EGM.Orders.invalidate() end
  EGM.Fire("STATE", ev)
  return true
end

-- item cache for names/icons of items the client has not seen: never a name that contradicts the client's own
function J.cacheItem(d)
  local items = EGM.DB.realm.items
  if items[d.item] or not d.name then return end
  local real = GetItemInfo and GetItemInfo(d.item)
  if type(real) == "string" and real ~= "" and string.lower(real) ~= string.lower(d.name) then return end
  items[d.item] = { name = d.name, tex = d.tex, stack = d.stack }
end

function J.emit(t, d)
  local ev = { id = EGM.Util.newId("E"), t = t, o = EGM.Util.player(), at = EGM.Util.now(), d = d }
  -- remember what this char created (forgery check, see checkForged)
  local c = EGM.DB.char
  c.own = c.own or {}
  c.own[ev.id] = true
  if not J.add(ev) then return nil end
  if EGM.Comm and EGM.Comm.broadcast then EGM.Comm.broadcast(ev) end
  return ev
end

function J.all() return events() end
-- count and newest time of the legacy (ext = false) or the 0.2.0 (ext = true) events: what HI/PING resp. XS report
-- 0.3.2 speed: the sync status asks twice a second and every peer's HI/PING asks too. The answer is kept until the journal
-- changes (another list, another length, an event replaced) or an event that was too far ahead of the clock becomes plausible.
local sumMemo = {}
J.version = 0
function J.summary(ext)
  local list, k = events(), ext and true or false
  local len, nowT = table.getn(list), EGM.Util.now()
  local m = sumMemo[k]
  if m and m.list == list and m.len == len and m.ver == J.version and nowT + J.FUTURE < m.nextFuture and nowT >= m.at then
    return m.n, m.newest
  end
  local n, newest, nextFuture = 0, 0, 1e308
  local hi = nowT + J.FUTURE
  for i = 1, len do
    local ev = list[i]
    if (EXT[ev.t] and true or false) == k then
      n = n + 1
      local at = ev.at
      if at > hi then
        if at < nextFuture then nextFuture = at end
      elseif at > newest and at >= J.FLOOR then newest = at end
    end
  end
  sumMemo[k] = { list = list, len = len, ver = J.version, nextFuture = nextFuture, at = nowT, n = n, newest = newest }
  return n, newest
end
function J.has(id) return held(id) and true or false end
function J.since(at)
  local out, list = {}, events()
  for i = 1, table.getn(list) do if list[i].at >= (at or 0) then table.insert(out, list[i]) end end
  return out
end

-- Local share (SuperWoW ImportFile/ExportFile). Chars on different accounts of one PC are never online together, so the
-- guild sync cannot carry one alt's events to the other unless a third member happens to relay them (2026-11-29: one
-- char still showed an order open that another one had delivered hours before, "Alone - synced 29h ago").
-- Each client writes its guild journal to imports/egm_journal_<realm>_<guild>.txt and merges that file whenever its guild
-- journal loads; it exports only after merging, so the file stays the union of all local accounts.
-- Line format: "F" (first-hand) or "R" (relayed) + the comm wire form of the event. Other lines are ignored.
J.SHARE_EVERY = 5 -- seconds between exports while the journal changes
local shareName, shareClock = nil, 0
J.shareDirty = false

local function hexName(s)
  return (string.gsub(s or "", "[^%w]", function(c) return string.format("-%02x", string.byte(c)) end))
end
function J.shareFile()
  local g = EGM.DB.guildName and EGM.DB.guildName()
  if not g then return nil end
  return "egm_journal_" .. hexName(GetRealmName and GetRealmName() or "") .. "_" .. hexName(g)
end

-- merge the local share file into the current guild journal; returns the number of new events
function J.importLocal()
  shareName = nil
  if not (ImportFile and EGM.DB.hasGuild()) then return 0 end
  local name = J.shareFile()
  if not name then return 0 end
  shareName = name
  J.shareDirty = true -- this account's own events go into the file soon, even if the file brings nothing new
  local de = EGM.Comm and EGM.Comm.deserialize
  local ok, text = pcall(ImportFile, name)
  if not (de and ok and type(text) == "string") then return 0 end
  local new, start, len = 0, 1, string.len(text)
  while start <= len do
    local stop = string.find(text, "\n", start, true) or (len + 1)
    local line = string.sub(text, start, stop - 1)
    start = stop + 1
    if string.sub(line, -1) == "\r" then line = string.sub(line, 1, -2) end
    local kind = string.sub(line, 1, 1)
    if kind == "F" or kind == "R" then
      local ev = de(string.sub(line, 2))
      -- first-hand lines count as sent by their origin; relayed ones keep the relay mark and pass the roster rule
      if ev and (kind == "F" or not index[key(ev.id, ev.t)]) and J.add(ev, kind == "F" and ev.o or "?local", true) then new = new + 1 end
    end
  end
  return new
end

-- each event's wire form, kept for the export (0.3.2 speed: the export every 5 s used to re-encode the whole journal). Stored
-- events change only where an origin's own copy replaces a relayed one (J.add): that drops the cached form.
local wireOf = setmetatable({}, { __mode = "k" })
function J.forgetWire(ev) if ev then wireOf[ev] = nil else wireOf = setmetatable({}, { __mode = "k" }) end end

-- write the current guild journal to the local share file
function J.exportLocal()
  J.shareDirty = false
  local ser = EGM.Comm and EGM.Comm.serialize
  if not (ExportFile and ser and shareName and EGM.DB.hasGuild()) then return false end
  local out, list = { "EGM-JOURNAL 1" }, events()
  for i = 1, table.getn(list) do
    local ev = list[i]
    local w = wireOf[ev]
    if not w then w = ser(ev); if w then wireOf[ev] = w end end
    if w then table.insert(out, (ev.relay and "R" or "F") .. w) end
  end
  local ok = pcall(ExportFile, shareName, table.concat(out, "\n"))
  return ok and true or false
end

function J.shareTick(dt)
  if not J.shareDirty then shareClock = 0; return end
  shareClock = shareClock + (dt or 0)
  if shareClock >= J.SHARE_EVERY then shareClock = 0; J.exportLocal() end
end

if CreateFrame then
  local sf = CreateFrame("Frame", "EGMFrameLocalShare")
  sf:RegisterEvent("PLAYER_LOGOUT")
  sf:SetScript("OnEvent", function() if J.shareDirty then J.exportLocal() end end)
  sf:SetScript("OnUpdate", function() J.shareTick(arg1) end)
end
