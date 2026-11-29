-- EGM mail: incoming C.O.D. validation and pay. Reads headers/items only, never the mail text.
EGM = EGM or {}
EGM.Mail = EGM.Mail or {}
local M = EGM.Mail

local list = {}        -- current EGM entries
local seenSent = {}    -- sid -> true, SHIP_SEEN emitted
local scanHeaders = {} -- first 20 headers already read by build(), for diagnostics
local scanCount = 0

local function fire(n) if EGM.Fire then EGM.Fire(n) end end
local function char() return (EGM.DB and EGM.DB.char) or {} end
local function player() return (EGM.Util and EGM.Util.player and EGM.Util.player()) or UnitName("player") end

-- Payments under way, saved per char: sid -> {oid, qty, cod, at, from, till (when the mail goes back), n (click order), money (gold
-- before the click, nil once it changed while this was open), proved}. A payment is proven by the gold that leaves (PLAYER_MONEY), else by the mail's item being gone
-- from the loaded inbox. Until then it stays saved: before 0.2.0 a closed mailbox or a logout right after the click lost it
-- (three paid deliveries of one order stayed "in transit", 2026-11-29).
local MAIL_DAYS = 2      -- lifetime assumed when the client does not tell it (a C.O.D. goes back after 3 days)
local memory = {}        -- before the saved variables are there (tests)
local fresh, clicks, lastMoney, loggedIn = {}, 0, nil, false -- fresh: sid -> mailbox visit of the click (this session only)
local visit = 0
-- Every gold amount that leaves belongs to one payment, whichever of gold and inbox tells first:
local drops = {}         -- left, but fits several equal payments: amount -> { n = how often, sids = which payments }
local ghosts = {}        -- proven by the inbox, their gold was not seen leaving yet: { sid, cod, at }
local goldSaid = {}      -- sid -> true: this char already told that the gold of that delivery arrived
local function paying()
  local c = EGM.DB and EGM.DB.char
  if not c then return memory end
  c.paying = c.paying or {}
  return c.paying
end
local function stamp() if EGM.Util and EGM.Util.now then return EGM.Util.now() end return time() end
local function begin(sid, oid, qty, cod, from, days)
  clicks = clicks + 1
  if not next(fresh) then
    if not ghosts[1] then lastMoney = GetMoney() end
    drops = {}
  end
  fresh[sid] = visit
  days = tonumber(days)
  if not days or days - days ~= 0 or days < 0 or days > 31 then days = MAIL_DAYS end
  paying()[sid] = { oid = oid, qty = qty, cod = cod, at = stamp(), from = from, till = stamp() + math.floor(days * 86400), n = clicks,
    money = not ghosts[1] and GetMoney() or nil }
end
local function drop(sid)
  local p = paying()[sid]
  if p and p.cod and drops[p.cod] and not p.proved then drops[p.cod] = nil end
  paying()[sid] = nil; fresh[sid] = nil
end
-- the gold changed or another payment was proven: what this gold was before the click says nothing any more
local function forgetMoney() for _, p in pairs(paying()) do p.money = nil end end
-- proven: told to the guild. While the guild is not known yet (right after login) nothing can be stored, so it waits.
local function settle(sid)
  local p = paying()[sid]
  if not p then return end
  p.proved = 1
  M._forgetOwed(sid)
  -- told already (by this char, for that sender; what others say in its name does not keep it from telling)
  if EGM.Orders and EGM.Orders.paidIt and EGM.Orders.paidIt(sid, p.from) then drop(sid); return end
  if EGM.DB and EGM.DB.hasGuild and not EGM.DB.hasGuild() then return end
  if not (EGM.Journal and EGM.Journal.emit) then return end
  drop(sid) -- before: telling it fires STATE, which comes back here
  -- who was paid and what: the mail's sender is authentic, an announcement of the same shipment by someone else is not
  local d = { sid = sid, oid = p.oid }
  local q, c = EGM.Util.validAmounts(p.qty, p.cod)
  if type(p.from) == "string" and p.from ~= "" and q then d.from, d.qty, d.cod = p.from, q, c end
  if not EGM.Journal.emit("SHIP_PAID", d) then paying()[sid] = p
  elseif M._rescan then M._rescan() end -- the mail's status changes with it
end
-- the item is gone from the loaded inbox. Its gold left too, or is about to: that amount must not prove another one as well.
local function settleByInbox(sid)
  local p = paying()[sid]
  if not p then return end
  if p.cod and stamp() - (p.at or 0) <= 60 then
    local d = drops[p.cod]
    if d and d.n > 0 and d.sids[sid] then
      d.n = d.n - 1
      d.sids[sid] = nil
    else table.insert(ghosts, { sid = sid, cod = p.cod, at = p.at }) end
  end
  forgetMoney()
  settle(sid)
end
local settling = false
local function settleProved()
  if settling or not next(paying()) then return end
  settling = true
  local l = {}
  for sid, p in pairs(paying()) do if p.proved then table.insert(l, sid) end end
  table.sort(l)
  for i = 1, table.getn(l) do settle(l[i]) end
  settling = false
end
M._settleProved = settleProved
if EGM.On then
  EGM.On("STATE", settleProved) -- the guild journal was loaded
  -- the guild list came after the mails were read
  EGM.On("ROSTER", function() if M._rescan and EGM.Mail.isOpen and EGM.Mail.isOpen() then M._rescan() end end)
end

-- "EGM <oid>/<sid> <qty>x <name>" -> oid, sid, qty, name (or nil)
function M.parseSubject(subject)
  if not subject then return nil end
  -- the client shows C.O.D. mails as "(COD) <subject>" (measured on the test realm 2026-11-05)
  subject = string.gsub(subject, "^%(COD%) ", "")
  local _, _, oid, sid, qty, name = string.find(subject, "^EGM (%S+)/(%S+) (%d+)x (.+)$")
  if not oid then return nil end
  return oid, sid, tonumber(qty), name
end

-- pure validation: returns status, why, needsSync
function M.validate(e)
  local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(e.oid)
  if not o then return "Unknown", "Needs Sync: order unknown", true end
  if o.buyer ~= player() then return "Mismatch", "Not your order" end
  -- a reserved order only takes mail from its seller; other sellers' announcements are not even counted (Orders)
  if o.seller and e.sender ~= o.seller then return "Mismatch", "Order is reserved for " .. o.seller end
  local sh = EGM.Orders.shipment and EGM.Orders.shipment(e.sid)
  if not sh then return "Unknown", "Needs Sync: shipment not announced", true end
  if sh.oid and sh.oid ~= e.oid then return "Mismatch", "Shipment belongs to another order" end
  -- the seller's word alone never closes a mail that is still here
  if sh.paid and not sh.paidBySeller then return "Paid", "Already paid" end
  local other = (o.paid or 0) - (sh.paidBySeller and sh.qty or 0)
  if sh.returned then return "Returned", "Returned" end
  if o.cancelled and (not o.cancelAt or not sh.at or sh.at > o.cancelAt) then return "Mismatch", "Order was cancelled" end
  if EGM.Roster and EGM.Roster.isMember and not EGM.Roster.isMember(e.sender) then
    return "Mismatch", "Sender is not in the guild"
  end
  if o.seller and e.sender ~= o.seller then return "Mismatch", "Order is reserved for " .. o.seller end
  -- the mail's sender is authentic: when someone else announced the same shipment too, the sender's own announcement counts
  if e.sender ~= sh.seller then
    local claim = sh.claims and sh.claims[e.sender]
    if not claim then return "Mismatch", "Sender is not the announced seller" end
    sh = { qty = claim.d.qty, cod = claim.d.cod }
  end
  if not e.hasItem then return "Mismatch", "No item attached" end
  if not e.name or string.lower(e.name) ~= string.lower(o.name or "") then return "Mismatch", "Wrong item" end
  if e.qty ~= sh.qty or e.qty ~= e.subjQty then return "Mismatch", "Quantity does not match" end
  if other + e.qty > o.qty then return "Mismatch", "Overdelivery" end
  if e.cod ~= e.qty * o.price then return "Mismatch", "C.O.D. does not match price" end
  if sh.cod and sh.cod ~= e.cod then return "Mismatch", "C.O.D. differs from announced" end
  -- an order in this char's name that others brought: whoever forged it could deliver junk at any price
  if o.suspect then return "Unknown", "Order was not created by this character on this PC: check the price" end
  return "Verified", "OK"
end

-- the Verified mails in the box bind the buyer until they are paid or gone (EGM.Budget.blocks); what surely is none does not.
-- Not from the list that is on screen when the mailbox opens (it may be the old one), and nothing is dropped only because the guild,
-- the sender or the item is not known yet.
local oldList = false
local function noteOwed()
  local c = EGM.DB and EGM.DB.char
  if not c or oldList then return end
  c.owed = c.owed or {}
  local now, good, here = stamp(), {}, {}
  for i = 1, table.getn(list) do
    local e = list[i]
    if e.hasItem then here[e.sid] = true end
    if e.status == "Verified" and e.cod > 0 then
      local days = tonumber(e.days)
      if not days or days - days ~= 0 or days > 3 then days = 3 elseif days < 0 then days = 0 end
      good[e.sid] = true
      local w = c.owed[e.sid]
      local till = now + math.floor(days * 86400) + 3600
      if w and w.till and w.till < till then till = w.till end -- it only gets older
      c.owed[e.sid] = { oid = e.oid, from = e.sender, qty = e.qty, cod = e.cod, at = math.min(w and w.at or now, now), till = till }
    end
  end
  local known = not EGM.Roster or not EGM.Roster.known or EGM.Roster.known()
  for i = 1, table.getn(list) do
    local e = list[i]
    local sure = e.status == "Paid" or e.status == "Returned" or (e.status == "Mismatch" and known and e.sender and e.name)
    if sure and not good[e.sid] then c.owed[e.sid] = nil end
  end
  for sid, w in pairs(c.owed) do
    if now > (w.till or 0) then c.owed[sid] = nil
    else w.gone = not here[sid] and scanCount < 50 or nil end -- taken, sent back or run out: the block stays, the way out is another
  end
  if EGM.Budget and EGM.Budget.changed then EGM.Budget.changed() end
end
function M._forgetOwed(sid)
  local c = EGM.DB and EGM.DB.char
  if c and c.owed and c.owed[sid] then c.owed[sid] = nil; if EGM.Budget and EGM.Budget.changed then EGM.Budget.changed() end end
end

local function build(noAuto)
  list = {}
  scanHeaders = {}
  scanCount = 0
  local n = GetInboxNumItems() or 0
  scanCount = n
  local golds
  for i = 1, n do
    local _, _, sender, subject, money, cod, days, hasItem, _, wasReturned = GetInboxHeaderInfo(i)
    if i <= 20 and cod and cod > 0 then
      table.insert(scanHeaders, { index = i, sender = sender, subject = subject, cod = cod, hasItem = hasItem })
    end
    if money and money > 0 and M.paymentSubject(subject) then
      golds = golds or {}
      table.insert(golds, { sender, subject, money })
    end
    local oid, sid, sq = M.parseSubject(subject)
    if oid then
      local name, _, count = nil, nil, nil
      if hasItem then name, _, count = GetInboxItem(i) end
      local e = { index = i, sender = sender, name = name, qty = count or 0, cod = cod or 0,
        oid = oid, sid = sid, subjQty = sq, hasItem = hasItem and true or false, days = days }
      local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(oid)
      e.item = o and o.item
      local st, why, sync = M.validate(e)
      if wasReturned and st ~= "Paid" then st, why = "Returned", "Returned to sender" end
      e.status, e.why, e.needsSync = st, why, sync
      table.insert(list, e)
    end
  end
  if golds then for i = 1, table.getn(golds) do M.noteGold(golds[i][1], golds[i][2], golds[i][3]) end end
  noteOwed()
  -- SHIP_SEEN once per own C.O.D.
  for i = 1, table.getn(list) do
    local e = list[i]
    local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(e.oid)
    -- only for the ordered item: anyone can write an order id into a mail's subject
    local right = o and e.hasItem and e.qty > 0 and e.name and string.lower(e.name) == string.lower(o.name or "") and true or false
    -- once per mail, and once more for the Verified mail itself when the first sighting was not of it (its name was not loaded, or
    -- a copy of its subject came first)
    if o and o.buyer == player() and e.cod > 0 then
      local tell = false
      if not seenSent[e.sid] then
        seenSent[e.sid] = true
        tell = not (EGM.Orders.sawIt and EGM.Orders.sawIt(e.sid))
      end
      if right and e.status == "Verified" and not seenSent[e.sid .. "+"] then
        seenSent[e.sid .. "+"] = true
        if EGM.Orders.sawGoods and not EGM.Orders.sawGoods(e.sid, e.qty, e.cod, e.sender) then tell = true end
      end
      if tell and EGM.Journal and EGM.Journal.emit then
        -- qty/cod as they arrived: the order still counts the mail when the seller's SHIP_SENT is missing
        local d = { sid = e.sid, oid = e.oid, from = e.sender }
        if right then d.qty, d.cod = e.qty, e.cod end
        EGM.Journal.emit("SHIP_SEEN", d)
      end
    end
  end
  fire("INBOX")
end

function M.incoming() return list end

-- does the order still need this mail, counting the payments that are under way? (two sellers may each deliver the rest)
local function needed(e)
  local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(e.oid)
  if not o then return true end
  local sum = o.paid or 0
  local sh = EGM.Orders.shipment and EGM.Orders.shipment(e.sid)
  if sh and sh.paidBySeller then sum = sum - sh.qty end
  for sid, p in pairs(paying()) do if p.oid == e.oid and sid ~= e.sid then sum = sum + (p.qty or 0) end end
  return sum + e.qty <= o.qty
end

-- a payment by EGM itself: already noted, the hook below leaves it alone
local own = false
local function takeOwn(index)
  own = true
  local ok, err = pcall(TakeInboxItem, index)
  own = false
  if not ok then error(err) end
end

local RETRY = 3 -- seconds: a payment that is not proven by then was refused (bags full); it may be clicked again
local function payOne(e)
  local p = paying()[e.sid]
  if p and (p.proved or stamp() - (p.at or 0) < RETRY) then return nil, "Already paying" end
  if not needed(e) then return nil, "Not payable: Overdelivery" end
  if GetMoney() < e.cod then return nil, "Not enough gold" end
  begin(e.sid, e.oid, e.qty, e.cod, e.sender, e.days)
  if p then paying()[e.sid].money = nil; drops[e.cod] = nil end
  takeOwn(e.index)
  return true
end

-- explicit click: Verified, or Unknown (after the user's click)
function M.pay(index)
  build(true)
  local e
  for i = 1, table.getn(list) do if list[i].index == index then e = list[i] end end
  if not e then return nil, "Mail not found" end
  if e.status ~= "Verified" and e.status ~= "Unknown" then return nil, "Not payable: " .. tostring(e.status) end
  return payOne(e)
end
-- pay the mail a popup asked about: the same sender, item, amount and C.O.D., wherever it is in the inbox now. Sender and
-- subject are the sender's choice, so two mails that look the same are not told apart: then nothing is paid.
function M.payAsked(a)
  build(true)
  local found, n
  n = 0
  for i = 1, table.getn(list) do
    local e = list[i]
    if e.sid == a.sid and e.oid == a.oid and e.cod == a.cod and e.sender == a.sender and e.name == a.name and e.qty == a.qty then
      found = e; n = n + 1
    end
  end
  if n == 0 then return nil, "The mail is no longer there as asked." end
  if n > 1 then return nil, "Two mails look the same: open the right one in the mailbox instead." end
  return M.pay(found.index)
end

-- The client takes one mail at a time (measured 2026-11-29: of four at once it paid one), so they are paid one after the other:
-- the next when the gold (or the inbox) proved the last one.
local queue = nil -- { list = entries to pay, sid = the one under way, at, done, total }
local WAIT = 4    -- seconds until a payment counts as refused
local refused = {} -- sid -> true: not taken this session; paid last the next time, so it never stands in the way of the others
function M.payState() if queue then return queue.done, queue.total end return nil end
local function stopQueue(why)
  queue = nil
  if why and EGM.Util and EGM.Util.print then EGM.Util.print("Paying stopped: " .. why) end
  fire("INBOX")
end
function M._payStep()
  local q = queue
  if not q or (q.wait and GetTime() < q.wait) then return end
  q.wait = nil
  if q.sid then
    local p = paying()[q.sid]
    if p and not p.proved then
      if GetTime() - q.at <= WAIT then return end
      refused[q.sid] = true
      q.failed, q.row, q.sid = q.failed + 1, q.row + 1, nil
      if q.row >= 2 then return stopQueue("mails could not be taken (bags full?).") end
    else
      refused[q.sid] = nil
      q.done, q.row, q.sid = q.done + 1, 0, nil
    end
  end
  build(true)
  while q.list[1] do
    local a = table.remove(q.list, 1)
    for i = 1, table.getn(list) do
      local e = list[i]
      if e.sid == a.sid and e.sender == a.sender and e.cod == a.cod and e.status == "Verified" and e.hasItem then
        -- clicked by hand meanwhile (the client ignored that): wait until it may be clicked again
        local w = paying()[e.sid]
        if w and not w.proved and stamp() - (w.at or 0) < RETRY then
          table.insert(q.list, 1, a)
          q.wait = GetTime() + RETRY - (stamp() - (w.at or 0))
          return
        end
        local ok, err = payOne(e)
        if not ok then return stopQueue(tostring(err)) end
        q.sid, q.at = e.sid, GetTime()
        fire("INBOX")
        return
      end
    end
  end
  local failed = q.failed
  queue = nil
  if failed > 0 and EGM.Util and EGM.Util.print then EGM.Util.print(failed == 1 and "One mail could not be taken (bags full, or an item you can only have once?)." or failed .. " mails could not be taken.") end
  fire("INBOX")
end
-- pays every verified mail (the price, the amount and the seller fit the order); returns how many it set out to pay
function M.payVerified()
  if queue then return 0 end
  build(true)
  local todo, spent = {}, 0
  local left = {} -- per order: what may still come, so two sellers are never both paid for the rest
  for i = 1, table.getn(list) do
    local e = list[i]
    local p = paying()[e.sid]
    if e.status == "Verified" and not (p and (p.proved or stamp() - (p.at or 0) < RETRY)) and GetMoney() - spent >= e.cod and needed(e) then
      local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(e.oid)
      local taken = left[e.oid] or 0
      local sum = o and o.paid or 0
      local sh = EGM.Orders and EGM.Orders.shipment and EGM.Orders.shipment(e.sid)
      if sh and sh.paidBySeller then sum = sum - sh.qty end -- the seller's word never closes a mail that is still here
      if not o or sum + taken + e.qty <= o.qty then
        left[e.oid] = taken + e.qty
        spent = spent + e.cod
        table.insert(todo, { sid = e.sid, sender = e.sender, cod = e.cod, n = i })
      end
    end
  end
  local n = table.getn(todo)
  if n == 0 then return 0 end
  table.sort(todo, function(x, y)
    local rx, ry = refused[x.sid] and 1 or 0, refused[y.sid] and 1 or 0
    if rx ~= ry then return rx < ry end
    return x.n < y.n
  end)
  queue = { list = todo, done = 0, total = n, failed = 0, row = 0 }
  M._payStep()
  return n
end

-- loaded = the server's mail list arrived since the mailbox was opened (before that the list on screen may be an old one:
-- it neither proves nor disproves anything)
local function checkPending(loaded)
  if not next(paying()) then return end
  settleProved()
  if not loaded then return end
  local here, any = {}, {}
  for i = 1, table.getn(list) do
    local e = list[i]
    if e.hasItem then here[e.sid .. "|" .. tostring(e.sender) .. "|" .. e.cod] = true; any[e.sid] = true end
  end
  local done = {}
  for sid, p in pairs(paying()) do
    local age = stamp() - (p.at or 0)
    local still
    if p.from and p.cod then
      -- right after opening the client may not know the sender's name yet
      still = here[sid .. "|" .. p.from .. "|" .. p.cod] or here[sid .. "|nil|" .. p.cod]
    else still = any[sid] end
    if p.proved then -- waits for the guild
    elseif still then
      if age > 30 then table.insert(done, { sid, false }) end -- not taken (bags full): nothing was paid
    -- a mail that may have gone back by itself proves nothing by being away
    elseif stamp() >= (p.till or ((p.at or 0) + MAIL_DAYS * 86400)) - 3600 or age < -86400 then table.insert(done, { sid, false })
    -- the client shows at most 50 mails: in a full inbox a payment of an earlier session may just be out of sight
    elseif scanCount < 50 or (fresh[sid] == visit and age <= 60) then table.insert(done, { sid, true }) end
  end
  table.sort(done, function(x, y) return x[1] < y[1] end)
  for i = 1, table.getn(done) do if done[i][2] then settleByInbox(done[i][1]) else drop(done[i][1]) end end
end

-- gold left: settles the payment(s) whose C.O.D. is exactly that amount. Nothing is guessed: when several combinations fit
-- (two mails of the same price, one of them refused), they count once all of that price are paid, else the inbox decides.
local function goldLeft(amount)
  local l = {}
  for i = table.getn(ghosts), 1, -1 do
    local g = ghosts[i]
    if stamp() - g.at > 60 then table.remove(ghosts, i)
    else table.insert(l, { sid = g.sid, cod = g.cod, n = 0, ghost = true }) end
  end
  for sid, p in pairs(paying()) do
    if not p.proved and p.cod and p.cod > 0 and stamp() - p.at <= 60 then table.insert(l, { sid = sid, cod = p.cod, n = p.n }) end
  end
  local n = table.getn(l)
  if n == 0 then return end
  local pick, ways, singles = nil, 0, {}
  if n <= 8 then
    for mask = 1, 2 ^ n - 1 do
      local sum, m, set = 0, mask, {}
      for i = 1, n do
        if math.mod(m, 2) == 1 then sum = sum + l[i].cod; table.insert(set, l[i]) end
        m = math.floor(m / 2)
      end
      if sum == amount then
        ways = ways + 1; pick = set
        if table.getn(set) == 1 then table.insert(singles, set[1]) end
      end
    end
  else
    local sum = 0
    for i = 1, n do sum = sum + l[i].cod end
    if sum == amount then ways, pick = 1, l end
  end
  if ways > 1 and table.getn(singles) == ways then
    -- only equal prices fit: paid are all of them once that amount left as often
    local d, same = drops[amount], true
    for i = 1, ways do if d and not d.sids[singles[i].sid] then same = false end end
    if not d or not same then
      d = { n = 0, sids = {} }
      for i = 1, ways do d.sids[singles[i].sid] = true end
      drops[amount] = d
    end
    d.n = d.n + 1
    if d.n < ways then return end
    drops[amount] = nil
    pick, ways = singles, 1
  end
  if ways ~= 1 then return end
  table.sort(pick, function(x, y) return x.n < y.n end)
  for i = 1, table.getn(pick) do
    local e = pick[i]
    if e.ghost then
      for k = table.getn(ghosts), 1, -1 do if ghosts[k].sid == e.sid then table.remove(ghosts, k) end end
    else settle(e.sid) end
  end
end
function M._onMoney()
  local before, now = lastMoney, GetMoney() or 0
  lastMoney = now
  if before and now < before then goldLeft(before - now) end
  if before and now ~= before then forgetMoney() end
end
-- login: a payment of the last session left open. The gold tells in the plain cases; otherwise the next mailbox visit does.
function M._onLogin()
  lastMoney = GetMoney() or 0
  if loggedIn then return end
  loggedIn = true
  local open, sum, money, known = {}, 0, nil, true
  for sid, p in pairs(paying()) do
    table.insert(open, sid)
    sum = sum + (p.cod or 0)
    if not p.money then known = false elseif not money or p.money > money then money = p.money end
  end
  forgetMoney() -- asked once: what happens to the gold from now on is something else
  if table.getn(open) == 0 or not money or not known then return end
  table.sort(open)
  for i = 1, table.getn(open) do
    if sum > 0 and lastMoney == money - sum then settle(open[i]) end -- else the inbox decides (the gold may still be on its way)
  end
end

-- early: the mailbox was just opened, its mail list may still be the old one
function M._onInboxUpdate(early)
  oldList = early and true or false
  build(true)
  oldList = false
  checkPending(not early)
  if char().autopay == true and not early and not (EGM.Mail.isOpen and not EGM.Mail.isOpen()) then
    local any = false
    for i = 1, table.getn(list) do
      local e = list[i]
      if e.status == "Verified" and not e.needsSync and not paying()[e.sid] and needed(e) then any = true end
    end
    if any then M.payVerified() end
  end
end

-- Paying or returning through the normal mailbox (Blizzard's C.O.D. popup, the Mail addon, a click on the attachment)
-- must count too (2026-11-05: a buyer paid the C.O.D. in the mailbox, the order stayed "in transit"). Both calls go
-- through these globals; EGM loads before "Mail" (shirsig), so its hooks wrap these wrappers.
local function ownEgmCod(index)
  local _, _, _, subject, _, cod, _, hasItem = GetInboxHeaderInfo(index)
  local oid, sid = M.parseSubject(subject)
  if not oid or not hasItem or not cod or cod <= 0 then return nil end
  local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(oid)
  if not o or o.buyer ~= player() then return nil end
  return oid, sid, cod
end

-- is the mail that is being taken really this delivery? Subject and sender name of a mail are its sender's choice: whoever
-- copies the subject of another seller's delivery must not make it "paid" or "returned" (release review 2026-11-29). Known
-- delivery: sender and C.O.D. as announced (its gold is what counts, not the item); unknown one: it fits the order.
local function isDelivery(e, o)
  local sh = EGM.Orders.shipment and EGM.Orders.shipment(e.sid)
  if sh then
    if sh.oid ~= e.oid then return false end
    if not e.sender then return false end
    if e.sender == sh.seller then return e.cod == sh.cod end
    local claim = sh.claims and sh.claims[e.sender]
    return claim and claim.d.cod == e.cod and true or false
  end
  if o.seller and e.sender ~= o.seller then return false end
  if not e.name or string.lower(e.name) ~= string.lower(o.name or "") then return false end
  return e.qty >= 1 and e.qty <= o.qty and e.cod == EGM.Util.stackCOD(e.qty, o.price)
end

-- sent back is the delivery of its sender, also when its C.O.D. or item is not what was announced (that is a reason to send it
-- back); another sender's copy of the subject says nothing about it
local function isReturn(e, o)
  local sh = EGM.Orders.shipment and EGM.Orders.shipment(e.sid)
  if sh then
    if sh.oid ~= e.oid then return false end
    if not e.sender then return e.cod == sh.cod end
    if e.sender == sh.seller then return true end
    -- announced by someone else too: only when the mail of the one that counts is not here
    if not (sh.claims and sh.claims[e.sender]) then return false end
    for i = 1, table.getn(list) do if list[i].sid == e.sid and list[i].sender == sh.seller then return false end end
    return true
  end
  return not (o.seller and e.sender and e.sender ~= o.seller)
end

local function mailAt(index)
  local oid, sid, cod = ownEgmCod(index)
  if not oid then return nil end
  local _, _, sender, subject, _, _, days = GetInboxHeaderInfo(index)
  local name, _, count = GetInboxItem(index)
  local _, _, sq = M.parseSubject(subject)
  return { index = index, oid = oid, sid = sid, cod = cod, sender = sender, name = name, qty = count or 0, subjQty = sq, hasItem = true, days = days }
end

local origTake = TakeInboxItem
if origTake then
  TakeInboxItem = function(index)
    local e = mailAt(index)
    local p = e and paying()[e.sid]
    if e and not own and not (p and p.proved) and GetMoney() >= e.cod and isDelivery(e, EGM.Orders.get(e.oid)) then
      begin(e.sid, e.oid, e.qty, e.cod, e.sender, e.days)
      if p then -- clicked again after a refusal: counts from now, the gold before the first click says nothing
        paying()[e.sid].money = nil
        drops[e.cod] = nil
      end
    end
    return origTake(index)
  end
end

local origReturn = ReturnInboxItem
if origReturn then
  ReturnInboxItem = function(index)
    -- whatever it is: a mail that is sent back was not paid (also while the order is not known yet, right after login)
    local _, _, from, subject, _, cod = GetInboxHeaderInfo(index)
    local _, psid = M.parseSubject(subject)
    local p = psid and paying()[psid]
    if p and not p.proved and (p.cod == nil or p.cod == cod) and (not p.from or not from or p.from == from) then drop(psid) end
    local e = mailAt(index)
    local right = e and M.validate(e) == "Verified"
    if right then
      -- who and how much, for the block it causes (kept as long as that)
      local c = char()
      c.sentBack = c.sentBack or {}
      for sid, r in pairs(c.sentBack) do if stamp() - (r.at or 0) > 8 * 86400 then c.sentBack[sid] = nil end end
      c.sentBack[e.sid] = { from = e.sender, qty = e.qty, at = stamp() }
    end
    if e then M._forgetOwed(e.sid) end
    if e and isReturn(e, EGM.Orders.get(e.oid)) then
      local verified = right
      -- only an active return of a verified mail counts against the buyer (2026-11-05)
      if EGM.Journal and EGM.Journal.emit then EGM.Journal.emit("SHIP_RETURNED", { sid = e.sid, oid = e.oid, active = verified and 1 or 0 }) end
      -- said at once, with the way out
      local l = verified and EGM.Budget and EGM.Budget.blocks and EGM.Budget.blocks() or {}
      for i = 1, table.getn(l) do
        if l[i].sid == e.sid then
          EGM.Util.print("You sent back a delivery that was right (" .. (l[i].qty or "?") .. "x " .. (l[i].name or "?") .. " from " .. tostring(l[i].seller) .. "): new orders are blocked for " .. EGM.Budget.RETURN_DAYS .. " days. \"Blocked: What Now?\" in Buy tells more.")
        end
      end
    end
    return origReturn(index)
  end
end

-- The seller's side: when a C.O.D. is paid, its sender gets a mail "COD Payment: <subject>" with the gold (GlobalStrings
-- COD_PAYMENT; not yet seen on OctoWoW). The gold in it is the proof: the subject is free text.
function M.paymentSubject(subject)
  if type(subject) ~= "string" then return nil end
  local fmt = type(COD_PAYMENT) == "string" and COD_PAYMENT or "COD Payment: %s"
  local at = string.find(fmt, "%s", 1, true)
  if not at then return nil end
  local pre, post = string.sub(fmt, 1, at - 1), string.sub(fmt, at + 2)
  if pre == "" or string.sub(subject, 1, string.len(pre)) ~= pre then return nil end
  local rest = string.sub(subject, string.len(pre) + 1)
  if post ~= "" then
    if string.sub(rest, -string.len(post)) ~= post then return nil end
    rest = string.sub(rest, 1, -string.len(post) - 1)
  end
  return M.parseSubject(rest)
end
function M.noteGold(sender, subject, money)
  if not (money and money > 0 and sender) then return end
  local oid, sid = M.paymentSubject(subject)
  local sh = sid and EGM.Orders and EGM.Orders.shipment and EGM.Orders.shipment(sid)
  if sh and sh.oid == oid and sh.seller == player() and sh.buyer == sender and sh.cod == money and not sh.gold and not goldSaid[sid]
    and not (sh.paid and not sh.paidBySeller) and EGM.Journal and EGM.Journal.emit then
    -- already told (a forged one must not make this client tell it again and again)
    local mine = sh.golds and sh.golds[player()]
    for i = 1, mine and table.getn(mine) or 0 do if not mine[i].relay then goldSaid[sid] = true; return end end
    if EGM.Journal.emit("SHIP_GOLD", { sid = sid, oid = oid, cod = money }) then goldSaid[sid] = true end
  end
end
-- another mail addon may take the gold before the next scan
local origMoney = TakeInboxMoney
if origMoney then
  TakeInboxMoney = function(index)
    local _, _, sender, subject, money = GetInboxHeaderInfo(index)
    pcall(M.noteGold, sender, subject, money)
    return origMoney(index)
  end
end

-- diagnostics: a failing inbox scan must not vanish silently (2026-11-05: a buyer never recognized an EGM C.O.D.).
-- Errors go to EGM.DB.char.lastError and once into the chat; with SuperWoW's ExportFile a short trace of the last scan
-- lands in Interface/../imports (guild members without it simply get no file).
local errShown = false
local function trace(err)
  local c = char()
  local n = scanCount
  local lines = { "at=" .. tostring(time()) .. " player=" .. tostring(player()) .. " inbox=" .. n .. " egm=" .. table.getn(list) .. " err=" .. tostring(err) }
  for i = 1, table.getn(scanHeaders) do
    local h = scanHeaders[i]
    table.insert(lines, h.index .. " from=" .. tostring(h.sender) .. " cod=" .. tostring(h.cod) .. " item=" .. tostring(h.hasItem) .. " subj=" .. tostring(h.subject))
  end
  for i = 1, table.getn(list) do
    local e = list[i]
    table.insert(lines, "egm " .. tostring(e.oid) .. "/" .. tostring(e.sid) .. " " .. tostring(e.status) .. " " .. tostring(e.why))
  end
  -- keep the last 30 diagnostic scans (errors, or scans with debug enabled)
  c.inboxLog = c.inboxLog or {}
  table.insert(c.inboxLog, table.concat(lines, " || "))
  while table.getn(c.inboxLog) > 30 do table.remove(c.inboxLog, 1) end
  c.inboxTrace = lines
  if EGM.debug and ExportFile then pcall(ExportFile, "egm_inbox_trace", table.concat(c.inboxLog, string.char(10))) end -- /egm debug
end

if CreateFrame then
  local dirty = false
  local lastScan = 0
  M._rescan = function() if EGM.Mail.isOpen and EGM.Mail.isOpen() then dirty = true end end
  local function scan(early)
    -- Clear before reading: header reads can themselves queue more inbox events.
    dirty = false
    lastScan = GetTime()
    local ok, err = pcall(EGM.Mail._onInboxUpdate, early)
    if not ok then
      char().lastError = { at = time(), where = "inbox", err = tostring(err) }
      if not errShown and DEFAULT_CHAT_FRAME then errShown = true; DEFAULT_CHAT_FRAME:AddMessage("|cffff2020ErrorGuildMarket inbox error:|r " .. tostring(err)) end
    end
    if not ok or EGM.debug then pcall(trace, not ok and err or nil) end
  end
  local f = CreateFrame("Frame", "EGMMailInboxFrame")
  f:RegisterEvent("MAIL_SHOW")
  f:RegisterEvent("MAIL_INBOX_UPDATE")
  f:RegisterEvent("MAIL_CLOSED")
  f:RegisterEvent("PLAYER_MONEY")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:SetScript("OnEvent", function()
    if event == "PLAYER_MONEY" then EGM.Mail._onMoney()
    elseif event == "PLAYER_ENTERING_WORLD" then EGM.Mail._onLogin()
    elseif event == "MAIL_CLOSED" then
      dirty = false
      visit = visit + 1
      queue = nil
      list = {}; fire("INBOX")
    elseif event == "MAIL_SHOW" then
      scan(true)
    else
      dirty = true
    end
  end)
  f:SetScript("OnUpdate", function()
    if M.payState() then
      local ok, err = pcall(M._payStep)
      if not ok then stopQueue(tostring(err)) end
    end
    if dirty and GetTime() - lastScan >= 1.0 then scan() end
  end)
end
