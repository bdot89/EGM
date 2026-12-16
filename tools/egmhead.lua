-- EGM headless (bank bot B3, 15 Dec 2026): EGM's own rules without the game, for the guild bank bot on the server.
-- The bank character has no game client, so the bot runs this with lua5.1 and gets the same answer every member's addon
-- gets: which orders the bank owes (EGM's own Orders / Bank / Autopilot code, nothing re-written), and each buyer's
-- order-list letter. Usage:
--   lua5.1 egmhead.lua <EGM folder> <bank char> <guild> <journal> <firsthand ids> <roster> [own ids] [ship file]
--     [list file] [buy file] [pay file]     ("-" for any one not given before a later one)
--     journal        one event per line in EGM's wire form (the chat bot's logs/egm-journal.txt); several files joined by "|"
--     firsthand ids  one event id per line: the chat bot heard it from the event's own char (else it counts as relayed)
--     roster         name<TAB>rank index<TAB>rank name, one member per line
--     own ids        events the bank bot itself created; with the first-hand ids (the bank char sent them itself, e.g.
--                    listed from its own client) these are its own entries: any other in its name is "suspect"
-- Output, one line each (tabs; text fields with \t \n escaped as \\t \\n):
--   STAT  events  orders  listings  members
--   DUE   oid  buyer  item  name  open  price  stack  created
--   LIST  buyer  letter body
--   ERR   text
-- Lua 5.0 code on 5.1: table.setn is gone (a no-op is enough: 5.1 counts by itself); the rest exists in 5.1's compat.
table.setn = function() end

local dir, bank, guild, journalFile, firstFile, rosterFile, ownFile = arg[1], arg[2], arg[3], arg[4], arg[5], arg[6], arg[7]
-- arg[8], optional: ship file (B4, see the end)
local function out(...)
  local parts = {}
  for i = 1, select("#", ...) do
    local v = tostring((select(i, ...)))
    v = string.gsub(v, "\\", "\\\\"); v = string.gsub(v, "\t", "\\t"); v = string.gsub(v, "\n", "\\n"); v = string.gsub(v, "\r", "")
    parts[i] = v
  end
  io.write(table.concat(parts, "\t"), "\n")
end
if not (dir and bank and guild and journalFile and firstFile and rosterFile) then out("ERR", "usage: egmhead.lua dir bank guild journal firsthand roster [own]"); os.exit(2) end
local function lines(path)
  local t, f = {}, path and io.open(path, "r")
  if not f then return t end
  for l in f:lines() do l = string.gsub(l, "\r$", ""); if l ~= "" then table.insert(t, l) end end
  f:close()
  return t
end

-- ---------------------------------------------------------------- the game, as far as these files need it
local clock0 = os.time()
function GetTime() return os.time() - clock0 + 1000 end
time = os.time
date = os.date
function UnitName(u) if u == "player" then return bank end end
function GetRealmName() return "OctoWoW" end
function IsInGuild() return true end
function GetGuildInfo(u) if u == "player" then return guild, "?", 0 end end
function GetMoney() return 0 end
function GetItemInfo() return nil end
function GuildRoster() end
-- the bank char counts as a named guild bank character (EGM.Bank.listed); in the game an officer names it in the Guild Information
function GetGuildInfoText() return "EGM bank: " .. bank end
function SendAddonMessage() end
function SendChatMessage() end
local roster = {}
for _, l in ipairs(lines(rosterFile)) do
  local name, rank, rname = string.match(l, "^([^\t]+)\t(%d+)\t?(.*)$")
  if name then table.insert(roster, { name = name, rank = tonumber(rank), rname = rname ~= "" and rname or ("Rank " .. rank) }) end
end
function GetNumGuildMembers() return table.getn(roster) end
function GetGuildRosterInfo(i)
  local m = roster[i]
  if m then return m.name, m.rname, m.rank, 60, "Warrior", "", "", "", 0 end
end
local frameMeta = {}
frameMeta.__index = function() return function() end end
function CreateFrame() return setmetatable({}, frameMeta) end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
UIParent = CreateFrame()

local files = { "core/util.lua", "core/db.lua", "core/journal.lua", "core/orders.lua", "core/bank.lua", "comm/roster.lua",
  "comm/comm.lua", "mail/autopilot.lua", "mail/inbox.lua" }
for _, f in ipairs(files) do
  local chunk, err = loadfile(dir .. "/" .. f)
  if not chunk then out("ERR", "load " .. f .. ": " .. tostring(err)); os.exit(1) end
  local ok, e = pcall(chunk)
  if not ok then out("ERR", "run " .. f .. ": " .. tostring(e)); os.exit(1) end
end
EGM.Fire = EGM.Fire or function() end
-- ids made here (EGM.Util.newId: char, second, a counter that starts at random) must differ from another run in the same
-- second: the counter's start comes from the system's random source, not Lua's fixed default sequence
do
  local seed = os.time()
  local f = io.open("/dev/urandom", "rb")
  if f then local b = f:read(4) or ""; f:close(); for i = 1, string.len(b) do seed = seed * 256 + string.byte(b, i) end end
  math.randomseed(math.mod and math.mod(seed, 2147483647) or seed % 2147483647); math.random(); math.random()
end

-- ---------------------------------------------------------------- state
EGM.DB.init()
EGM.Roster.refresh()
local own = {}
for _, id in ipairs(lines(ownFile)) do own[id] = true end
EGM.DB.char.own = own
EGM.DB.char.ownSince = 0 -- every event in the bank's name that it did not create itself is suspect
local first = {}
for _, id in ipairs(lines(firstFile)) do first[id] = true end
-- one line per event id and kind: a later line is the origin's own copy replacing a relayed one (the chat bot appends it)
local EXTT = { SHIP_GOLD = 1, OFFER_MADE = 1, OFFER_ANSWER = 1, OFFER_WITHDRAW = 1, LIST_CREATED = 1, LIST_CANCEL = 1, MATS_SENT = 1 }
local wires, order = {}, {}
-- journal: one file, or several joined by "|" (B4: the bank bot's own record of the SHIP_SENTs it broadcast, egm-sent.txt, so a
-- mail is never sent twice when the chat bot did not hear the announcement)
local journalLines = {}
for jf in string.gmatch(journalFile, "[^|]+") do for _, l in ipairs(lines(jf)) do table.insert(journalLines, l) end end
for _, w in ipairs(journalLines) do
  local id, t = string.match(w, "^([^~]+)~([^~]+)~")
  if id then
    local k = (EXTT[t] and "x" or "l") .. id
    if not wires[k] then table.insert(order, k) end
    wires[k] = w
  end
end
local added = 0
for _, k in ipairs(order) do
  local w = wires[k]
  local ev = EGM.Comm.deserialize(w)
  if ev then
    -- first-hand: heard from its own char; the bank's own entries also when it created them itself (own ids)
    local from = ev.o
    if ev.o == bank then from = (own[ev.id] or first[ev.id]) and ev.o or "?relay"
    elseif not first[ev.id] then from = "?relay" end
    if EGM.Journal.add(ev, from, true) then added = added + 1 end
  end
end

-- ---------------------------------------------------------------- answer
-- the rank discounts count only once the roster is known (unknown: EGM is lenient, every listed discount would pass)
if table.getn(roster) == 0 then out("ERR", "no guild roster: nothing is due until it is known"); os.exit(3) end
local list = EGM.Orders.list()
local nl = 0
nl = EGM.Listings and table.getn(EGM.Listings.list()) or 0
out("STAT", added, table.getn(list), nl, table.getn(roster))
local due = EGM.Autopilot.due()
local buyers = {}
for _, o in ipairs(due) do
  out("DUE", o.oid, o.buyer, o.item, o.name or "?", o.open, o.price, o.stack or 1, o.created or 0)
  buyers[o.buyer] = true
end
for b in pairs(buyers) do
  local body = EGM.Autopilot.orderList(b)
  if body then out("LIST", b, body) end
end

-- ---------------------------------------------------------------- B4: announcements for the C.O.D.s the bot is about to send
-- ship file (8th argument): one line per mail, "oid<TAB>qty<TAB>cod". For each mail that fits a due order of this bank char
-- (EGM's own Orders rules: the order's buyer, a whole amount up to what is still open, C.O.D. = amount x price), the
-- SHIP_SENT event as the bank char's EGM would emit it, made here so its ids and wire form are EGM's own:
--   SHIP  oid  qty  cod  sid  event id  wire
-- The bot sends the mail with subject "EGM <oid>/<sid> ...", then, only when the server took it, broadcasts the wire and
-- records the event id as its own. A mail that does not fit: SKIP oid qty cod why.
local shipFile = arg[8]
if shipFile == "-" then shipFile = nil end
if shipFile then
  local left = {}
  for _, o in ipairs(due) do left[o.oid] = o.open end
  for _, l in ipairs(lines(shipFile)) do
    local oid, qty, cod = string.match(l, "^([^\t]+)\t(%d+)\t(%d+)$")
    qty, cod = tonumber(qty), tonumber(cod)
    local o = oid and EGM.Orders.get(oid)
    local why
    if not o then why = "no such order"
    elseif not left[oid] then why = "not due from " .. bank
    elseif qty < 1 or qty > left[oid] then why = "only " .. left[oid] .. " open"
    elseif EGM.Util.stackCOD(qty, o.price) ~= cod then why = "C.O.D. is not amount x price"
    end
    if why then out("SKIP", oid or "?", qty or "?", cod or "?", why)
    else
      left[oid] = left[oid] - qty
      local ev = { id = EGM.Util.newId("E"), t = "SHIP_SENT", o = bank, at = EGM.Util.now(),
        d = { sid = EGM.Util.newId(), oid = oid, seller = bank, buyer = o.buyer, item = o.item, qty = qty, cod = cod } }
      local wire = EGM.Comm.serialize(ev)
      if wire then out("SHIP", oid, qty, cod, ev.d.sid, ev.id, wire) else out("SKIP", oid, qty, cod, "could not serialize") end
    end
  end
end

-- ---------------------------------------------------------------- B5: the bank character's listings, kept to its stock
-- list file (9th argument; give "-" as the 8th when there is no ship file): what this character should have listed,
--   DISC<TAB>rank:pct,...                         the bank's rank discounts (shared by all bank characters)
--   item<TAB>qty<TAB>price<TAB>stack<TAB>name     one line per item: unbound stock it holds, minus what open Discord
--                                                 orders still wait for; price = AH median each (copper)
-- EGM orders this character still owes are taken off here (they were sold already). Then, with EGM's own listing code
-- (L.create / L.edit / L.cancel, as /egm bank list does in game): an item without a listing is listed for 7 days; a
-- listing whose amount, price or discounts differ, or that ends within 2 days, is replaced (edit = cancel + new); a
-- listing of an item no longer held (or a second one of the same item, or one forged in its name) is cancelled.
-- At most LIST_MAX changes a run, the rest next run. Output: EVL <event id> <wire> per event to broadcast, in order,
-- then LSUM <new> <changed> <cancelled> <kept> <left for next run>, and LERR <item> <why> for refusals.
local listFile = arg[9]
if listFile == "-" then listFile = nil end
if listFile then
  local LIST_MAX = 60
  local want, disc = {}, nil
  for _, l in ipairs(lines(listFile)) do
    local d = string.match(l, "^DISC\t(.*)$")
    if d then disc = d
    else
      local item, qty, price, stack, name = string.match(l, "^(%d+)\t(%d+)\t(%d+)\t(%d+)\t(.+)$")
      if item then want[tonumber(item)] = { qty = tonumber(qty), price = tonumber(price), stack = tonumber(stack), name = name } end
    end
  end
  EGM.DB.char.bankOn = true
  local dt = EGM.Bank.discounts()
  for k in pairs(dt) do dt[k] = nil end
  if disc and disc ~= "" then
    local t = EGM.Bank.parse(disc)
    if not t then out("ERR", "bad discounts: " .. disc); os.exit(4) end
    for r, p in pairs(t) do dt[r] = p end
  end
  if not EGM.Bank.isBank() then out("ERR", bank .. " is not a guild bank character (Guild Information line)"); os.exit(4) end
  local discText = EGM.Bank.listingDisc() or ""
  local events = {}
  EGM.Comm.broadcast = function(ev)
    local w = EGM.Comm.serialize(ev)
    if w then table.insert(events, { id = ev.id, wire = w }) end
  end
  -- what the bank still owes from earlier sales comes off the stock
  for _, o in ipairs(due) do
    local w = want[tonumber(o.item)]
    if w then w.qty = math.max(0, w.qty - (o.open or 0)) end
  end
  local now = EGM.Util.now()
  local have, items = {}, {}
  for _, l in ipairs(EGM.Listings.list()) do
    if l.seller == bank and (l.state == "open" or l.state == "soldout") then
      local it = tonumber(l.item)
      if not have[it] then have[it] = {}; table.insert(items, it) end
      table.insert(have[it], l)
    end
  end
  for it in pairs(want) do if not have[it] then table.insert(items, it) end end
  table.sort(items)
  local made, changed, cancelled, kept, left = 0, 0, 0, 0, 0
  local function room() return made + changed + cancelled < LIST_MAX end
  local function try(it, ok, err) if not ok then out("LERR", it, err or "?") end return ok end
  for _, it in ipairs(items) do
    local w, ls = want[it], have[it] or {}
    -- newest own (not suspect) first; the rest are cancelled
    table.sort(ls, function(a, b)
      if (a.suspect and true or false) ~= (b.suspect and true or false) then return not a.suspect end
      return (a.created or 0) > (b.created or 0)
    end)
    local keep = nil
    if w and w.qty > 0 and ls[1] and not ls[1].suspect then keep = ls[1] end
    for i = 1, table.getn(ls) do
      if ls[i] ~= keep then
        if room() then if try(it, EGM.Listings.cancel(ls[i].lid)) then cancelled = cancelled + 1 end else left = left + 1 end
      end
    end
    if w and w.qty > 0 then
      if not keep then
        if room() then
          if try(it, EGM.Listings.create(it, w.name, nil, w.stack, w.price, math.min(w.qty, 10000), 168)) then made = made + 1 end
        else left = left + 1 end
      else
        local diff = keep.avail ~= math.min(w.qty, 10000) or keep.price ~= w.price or (keep.discText or "") ~= discText
          or (keep.exp or 0) - now < 2 * 86400
        if not diff then kept = kept + 1
        elseif room() then
          if try(it, EGM.Listings.edit(keep.lid, w.price, math.min(w.qty, 10000), 168)) then changed = changed + 1 end
        else left = left + 1 end
      end
    end
  end
  for _, e in ipairs(events) do out("EVL", e.id, e.wire) end
  out("LSUM", made, changed, cancelled, kept, left)
end

-- ---------------------------------------------------------------- B7: the bank's buy orders (16 Dec 2026)
-- buy file (10th argument): what the buyer character (the first bank character) should be buying,
--   GOLD<TAB>copper                               what all its open buy orders together may cost (gold above what it
--                                                 keeps, and at most the day's buying budget)
--   item<TAB>need<TAB>price<TAB>stack<TAB>name    the officers' item: how many the bank characters lack (target minus
--                                                 held), the unit price (pct of the AH median)
-- What is already on its way (sent to the bank, not yet paid) comes off the need. Then with EGM's own order code
-- (O.create / O.edit / O.cancel, as a member's Buy tab does): an item without an open order gets one for 7 days; an order
-- whose open amount or price differs, or that ends within 2 days, is replaced; an order no longer wanted (or a second
-- one, or one forged in the bank's name) is cancelled. Orders only, never purchases from a listing (no seller).
-- Output: EVB <event id> <wire> per event to broadcast, in order; BLIVE <item> <open> <price> <name> per open order
-- after it; BSUM <new> <changed> <cancelled> <kept> <left>; BERR <item> <why>.
local buyFile = arg[10]
if buyFile == "-" then buyFile = nil end
if buyFile then
  local BUY_MAX = 40
  local want, gold = {}, 0
  for _, l in ipairs(lines(buyFile)) do
    local g = string.match(l, "^GOLD\t(%d+)$")
    if g then gold = tonumber(g)
    else
      local item, need, price, stack, name = string.match(l, "^(%d+)\t(%d+)\t(%d+)\t(%d+)\t(.+)$")
      if item then want[tonumber(item)] = { need = tonumber(need), price = tonumber(price), stack = tonumber(stack), name = name } end
    end
  end
  GetMoney = function() return gold end
  local events = {}
  EGM.Comm.broadcast = function(ev)
    local w = EGM.Comm.serialize(ev)
    if w then table.insert(events, { id = ev.id, wire = w }) end
  end
  local now = EGM.Util.now()
  -- the bank's own buy orders (no seller) by item; what is on its way to it on any of them
  local have, items, transit = {}, {}, {}
  for _, o in ipairs(EGM.Orders.list()) do
    if o.buyer == bank and not o.seller and not o.mats then
      local it = tonumber(o.item)
      transit[it] = (transit[it] or 0) + (o.transit or 0)
      if o.state == "open" or o.state == "transit" then
        if not have[it] then have[it] = {}; table.insert(items, it) end
        table.insert(have[it], o)
      end
    end
  end
  for it in pairs(want) do if not have[it] then table.insert(items, it) end end
  table.sort(items)
  local made, changed, cancelled, kept, left = 0, 0, 0, 0, 0
  local function room() return made + changed + cancelled < BUY_MAX end
  local function try(it, ok, err) if not ok then out("BERR", it, err or "?") end return ok end
  -- cancels first, so their gold is free for the new and changed orders
  local plan = {}
  for _, it in ipairs(items) do
    local w, os_ = want[it], have[it] or {}
    table.sort(os_, function(a, b)
      if (a.suspect and true or false) ~= (b.suspect and true or false) then return not a.suspect end
      return (a.created or 0) > (b.created or 0)
    end)
    local open = w and math.max(0, w.need - (transit[it] or 0)) or 0
    local keep = (open > 0 and os_[1] and not os_[1].suspect) and os_[1] or nil
    for i = 1, table.getn(os_) do
      if os_[i] ~= keep then
        if room() then if try(it, EGM.Orders.cancel(os_[i].oid)) then cancelled = cancelled + 1 end else left = left + 1 end
      end
    end
    if open > 0 then table.insert(plan, { it = it, w = w, open = math.min(open, 10000), keep = keep }) end
  end
  -- as many as the gold still covers (the officers' budget may be smaller than all the item targets together)
  local function fits(p, freed)
    local q = math.min(p.open, math.floor(((EGM.Budget.available() or 0) + (freed or 0)) / p.w.price))
    if q < p.open then out("BERR", p.it, "only " .. math.max(q, 0) .. " of " .. p.open .. " ordered: not enough gold left for buying") end
    return math.max(q, 0)
  end
  for _, p in ipairs(plan) do
    local k = p.keep
    if not k then
      p.open = fits(p)
      if p.open < 1 then left = left + 1
      elseif room() then
        if try(p.it, EGM.Orders.create(p.it, p.w.name, nil, p.w.stack, p.w.price, p.open, 168)) then made = made + 1 end
      else left = left + 1 end
    else
      local q = fits(p, k.price * k.open)
      if k.open == q and k.price == p.w.price and (k.exp or 0) - now >= 2 * 86400 then kept = kept + 1
      elseif q < 1 then
        if room() then if try(p.it, EGM.Orders.cancel(k.oid)) then cancelled = cancelled + 1 end else left = left + 1 end
      elseif room() then
        if try(p.it, EGM.Orders.edit(k.oid, p.w.price, q, 168)) then changed = changed + 1 end
      else left = left + 1 end
    end
  end
  for _, e in ipairs(events) do out("EVB", e.id, e.wire) end
  for _, o in ipairs(EGM.Orders.list()) do
    if o.buyer == bank and not o.seller and not o.mats and (o.state == "open" or o.state == "transit") then
      out("BLIVE", o.item, o.open, o.price, o.name or "?")
    end
  end
  out("BSUM", made, changed, cancelled, kept, left)
end

-- ---------------------------------------------------------------- B7: is this C.O.D. a delivery to the bank? (16 Dec 2026)
-- pay file (11th argument): one line per C.O.D. mail in the bank character's mailbox,
--   mail id<TAB>sender<TAB>subject<TAB>item name<TAB>count<TAB>cod
-- Checked with EGM's own rule for a delivery (Mail.validate, what a member's mailbox shows as Verified):
--   PAYV <mail id> <status> <why> <oid> <sid>      status Verified / Mismatch / Unknown / Paid / Returned / NotEGM
-- and for each Verified one the SHIP_PAID the bank's EGM would emit once it is paid (broadcast only after the server took
-- the payment):  PAYEV <mail id> <event id> <wire>
local payFile = arg[11]
if payFile == "-" then payFile = nil end
if payFile then
  for _, l in ipairs(lines(payFile)) do
    local id, sender, subject, name, count, cod = string.match(l, "^(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(%d+)\t(%d+)$")
    if id then
      local oid, sid, sq = EGM.Mail.parseSubject(subject)
      local o = oid and EGM.Orders.get(oid)
      if not oid then out("PAYV", id, "NotEGM", "not an EGM subject", "", "")
      elseif not o or o.buyer ~= bank then out("PAYV", id, "NotEGM", o and "order of " .. tostring(o.buyer) or "unknown order", oid, sid)
      else
        local e = { oid = oid, sid = sid, cod = tonumber(cod), sender = sender, name = name, qty = tonumber(count), subjQty = sq, hasItem = true }
        local status, why = EGM.Mail.validate(e)
        out("PAYV", id, status, why or "", oid, sid)
        if status == "Verified" then
          local ev = { id = EGM.Util.newId("E"), t = "SHIP_PAID", o = bank, at = EGM.Util.now(),
            d = { sid = sid, oid = oid, from = sender, qty = e.qty, cod = e.cod } }
          local wire = EGM.Comm.serialize(ev)
          if wire then out("PAYEV", id, ev.id, wire) end
        end
      end
    end
  end
end
