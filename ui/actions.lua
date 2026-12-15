-- EGM actions shared by the tabs. Everything that binds gold, goods or a promise asks first and says exactly what happens;
-- when the facts change while the question is open, nothing is done.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local A = {}
EGM.UI.A = A
local K = EGM.UI.K
local function mp(c) return EGM.Util.moneyPlain(c) end
local function say(err) if err then EGM.Util.print(err) end end

-- delivering ------------------------------------------------------------------------------------------------------
-- why this char cannot deliver the order at all (nil = nothing in the way); bags, mailbox and quantity are checked apart
function A.deliverBlock(o)
  local me = EGM.Util.player()
  if not o then return "Unknown order." end
  if o.buyer == me then return "Own orders cannot be delivered." end
  if o.seller and o.seller ~= me then return "Reserved for " .. tostring(o.seller) .. "." end
  if o.mats and not o.seller then return "Claim this order first." end
  if o.state ~= "open" or (o.open or 0) < 1 then return "The order is not open." end
  local sp = EGM.Mail and EGM.Mail.spoofed and EGM.Mail.spoofed(o)
  if sp then return sp end
  return nil
end
-- units this char can deliver now: the open amount, capped by the bags
function A.deliverable(o, have) -- have = units in the bags when the caller counted them
  if not o or A.deliverBlock(o) then return 0 end
  local n = have or (EGM.Bags and EGM.Bags.count and EGM.Bags.count(o.item)) or 0
  return math.max(0, math.min(o.open or 0, n))
end
-- why Deliver is grey for this amount (nil = it can go)
function A.deliverWhy(o, qty)
  if not o then return "Select an order first." end
  local why = A.deliverBlock(o)
  if why then return why end
  local can = A.deliverable(o)
  if can < 1 then return "Not in your bags." end
  if not qty or qty < 1 then return "Enter a quantity of at least 1." end
  if qty > can then return "You can deliver at most " .. can .. "." end
  if not (EGM.Mail and EGM.Mail.isOpen and EGM.Mail.isOpen()) then return "Open a mailbox first." end
  if EGM.Mail.busy and EGM.Mail.busy() then return "A mail series is already running." end
  return nil
end

function A.deliverText(name, buyer, price, qty, mails)
  local s = string.format("Send %dx %s to %s as C.O.D. for %s", qty, tostring(name), tostring(buyer), mp(qty * price))
  if qty > 1 then s = s .. string.format(" (%d x %s)", qty, mp(price)) end
  if mails > 1 then s = s .. string.format(" in %d mails", mails) end
  return s .. string.format("? You need a free bag slot to split the stack. %s pays when taking the mail; the gold comes to you by mail.", tostring(buyer))
end
-- the mails a delivery makes, as tooltip lines: at most 4, then how many more
A.PLAN_LINES = 4
function A.planLines(o, qty)
  local out = {}
  local amount = o and EGM.Util.validAmounts(qty, o.price)
  if not amount or not (EGM.Mail and EGM.Mail.plan) then return out, 0 end
  local plan, total = EGM.Mail.plan(o.oid, amount)
  local n = type(plan) == "table" and table.getn(plan) or 0
  if n == 0 then return out, 0 end
  total = total or n
  for i = 1, math.min(A.PLAN_LINES, n) do table.insert(out, { plan[i].qty .. "x " .. tostring(o.name or "?"), "C.O.D. " .. mp(plan[i].cod) }) end
  if total > A.PLAN_LINES then table.insert(out, "and " .. string.format("%.0f", total - A.PLAN_LINES) .. " more mails") end
  return out, total
end
-- Deliver / Retry: ask first (option "Confirm before delivering", default on), then send. e = { oid, name, buyer, price }
function A.confirmSend(e, qty, isRetry, done)
  if not e or not qty or qty < 1 then return end
  local function run()
    local ok, err
    if isRetry then ok, err = EGM.Mail.retry(e.oid) else ok, err = EGM.Mail.deliver(e.oid, qty) end
    if not ok then say(err) end
    if done then done() end
  end
  local c = EGM.DB and EGM.DB.char
  if c and c.confirmDeliver == false then run(); return end
  local mails = 1
  if EGM.Mail and EGM.Mail.plan then
    local plan, total, err = EGM.Mail.plan(e.oid, qty)
    if err then say(err); return end
    if table.getn(plan) == 0 then return end
    mails = math.max(1, total or table.getn(plan))
  end
  local text = A.deliverText(e.name, e.buyer, e.price, qty, mails)
  K.ask("CONFIRM_DELIVER", text, "Send", run, function()
    local o = EGM.Orders.get(e.oid)
    if not o or o.price ~= e.price or o.buyer ~= e.buyer or (e.item and o.item ~= e.item) then return nil end
    return text
  end)
end
EGM.UI.confirmSend, EGM.UI.deliverText = A.confirmSend, A.deliverText

-- the unsent rest of a stopped delivery (units), 0 = none
function A.draftQty(oid)
  local d = oid and EGM.Mail and EGM.Mail.draft and EGM.Mail.draft(oid)
  if type(d) ~= "table" then return 0 end
  if d.totalQty then return d.totalQty end
  local n = 0
  for i = 1, table.getn(d) do n = n + (d[i].qty or 0) end
  return n
end
-- delivery status of an order as text (nil = nothing to say)
function A.sendStatus(oid)
  local st = EGM.Mail and EGM.Mail.status and EGM.Mail.status()
  if type(st) ~= "table" or st.kind == "mats" or st.oid ~= oid then return nil end
  if st.err and st.err ~= "" then return K.RED .. string.format("%s (%d/%d sent)", tostring(st.err), st.sent or 0, st.total or 0) .. "|r" end
  if (st.total or 0) > 0 and (st.sent or 0) >= st.total then return K.GREEN .. "Sent: " .. st.total .. (st.total == 1 and " mail." or " mails.") .. "|r" end
  if (st.total or 0) > 0 then return K.GREEN .. string.format("Sending: %d / %d mails", st.sent or 0, st.total) .. "|r" end
  return nil
end
-- a delivery of this order is under way or unfinished
function A.delivering(oid)
  if A.draftQty(oid) > 0 then return true end
  local st = EGM.Mail and EGM.Mail.status and EGM.Mail.status()
  return type(st) == "table" and st.oid == oid and (st.err or (st.sent or 0) < (st.total or 0)) and true or false
end

-- buying from a listing ----------------------------------------------------------------------------------------------
function A.buyWhy(l, qty)
  if not l then return "Select a listing first." end
  if l.seller == EGM.Util.player() then return "This is your own listing." end
  if l.state == "soldout" or (l.avail or 0) < 1 then return "Nothing is left for sale." end
  if l.state ~= "open" then return "This listing is " .. l.state .. "." end
  if not qty or qty < 1 then return "Enter a quantity of at least 1." end
  if qty > l.avail then return "Only " .. l.avail .. " still for sale." end
  local why = EGM.Budget and EGM.Budget.blocked()
  if why then return why end
  if l.disc and not EGM.Bank.pctFor(l, EGM.Util.player()) then return "The guild roster is still loading: try again in a moment." end
  local total = EGM.Util.stackCOD(qty, EGM.Bank.priceFor(l, EGM.Util.player()))
  if not total then return EGM.Util.MONEY_LIMIT_ERROR end
  if total > EGM.Budget.available() then return "Not enough free budget: " .. mp(math.max(0, EGM.Budget.available())) .. " left after your open orders." end
  return nil
end
local function buyText(lid, qty)
  local l = EGM.Listings.get(lid)
  if not l or A.buyWhy(l, qty) then return nil end
  local price = EGM.Bank.priceFor(l, EGM.Util.player())
  local pct = EGM.Bank.pctFor(l, EGM.Util.player()) or 0
  return "Buy " .. qty .. "x " .. (l.name or "?") .. " from " .. l.seller .. " for " .. mp(qty * price) ..
    (qty > 1 and (" (" .. mp(price) .. " each)") or "") .. "?" ..
    (pct > 0 and ("\nGuild bank price: " .. pct .. "% off " .. mp(l.price) .. " for your rank.") or "") ..
    "\n\nIt is reserved for you. " .. l.seller .. " delivers it by C.O.D.; you pay when you take the mail."
end
function A.buy(lid, qty, done)
  local l = EGM.Listings.get(lid)
  local why = A.buyWhy(l, qty)
  if why then return nil, why end
  K.ask("BUY_LISTING", buyText(lid, qty), "Buy", function()
    local oid, err = EGM.Listings.buy(lid, qty)
    if not oid then say(err)
    else
      if PlaySound then PlaySound("LOOTWINDOWCOINSOUND") end
      EGM.Util.print("You bought " .. qty .. " x " .. (l.name or "?") .. " from " .. l.seller .. ". The seller was asked to deliver by C.O.D.; the order waits in the Buy tab.")
    end
    if done then done(oid, err) end
  end, function() return buyText(lid, qty) end)
  return true
end

-- answering an offer ---------------------------------------------------------------------------------------------------
-- "-25%" compared to the own price
function A.versus(price, own)
  if not own or own <= 0 or price == own then return "same as your price" end
  local pct = math.max(1, math.floor(math.abs(price - own) * 100 / own + 0.5))
  return (price < own and "-" or "+") .. pct .. "% to your price"
end
function A.matsText(list, qtyFactor)
  local per = EGM.Journal.parseMats(list) or {}
  local out = {}
  for i = 1, table.getn(per) do
    local info = EGM.Util.itemInfo(per[i].item)
    table.insert(out, (per[i].count * (qtyFactor or 1)) .. "x " .. ((info and info.name) or ("Item " .. per[i].item)))
  end
  return table.concat(out, ", ")
end
function A.acceptText(bid)
  local of = EGM.Orders.offer(bid)
  local h = of and EGM.Orders.head(of.oid)
  if not of or of.state ~= "pending" or not h or h.open < 1 then return nil end
  local q = math.min(of.qty, h.open)
  local s = "Accept the offer of " .. of.seller .. "?\n\n" .. q .. "x " .. (h.name or "?") .. " at " .. mp(of.price) .. (h.mats and " crafting fee" or "") ..
    " each = " .. mp(q * of.price) .. "\nYour price: " .. mp(h.price) .. " (" .. A.versus(of.price, h.price) .. ")"
  if q < of.qty then s = s .. "\n(" .. of.qty .. " were offered, " .. q .. " are still open)" end
  if h.open > q then s = s .. "\nThe other " .. (h.open - q) .. " stay open at your price." end
  if h.mats and of.mats then
    s = s .. "\n\nYou send the materials: " .. A.matsText(of.mats, math.ceil(q / (of.made or 1))) .. "."
  end
  return s .. "\n\nThis is reserved for " .. of.seller .. ", who delivers it by C.O.D.; you pay when you take the mail."
end
function A.accept(bid, done)
  local text = A.acceptText(bid)
  if not text then return nil, "This offer is no longer open." end
  local noid, err
  K.ask("ACCEPT_OFFER", text, "Accept", function()
    noid, err = EGM.Orders.acceptOffer(bid)
    if not noid then say(err) end
    if done then done(noid, err) end
  end, function() return A.acceptText(bid) end)
  return noid, err
end

-- own orders --------------------------------------------------------------------------------------------------------
-- cancelling breaks no promise while the order is open to all; a reserved one is an agreement, and sent materials are gone
function A.cancel(oid, done)
  local o = EGM.Orders.get(oid)
  if not o then return nil, "Unknown order." end
  local function run()
    local ok, err = EGM.Orders.cancel(oid)
    if not ok then say(err) end
    if done then done(ok, err) end
  end
  if o.matsSent then
    K.ask("CANCEL_MATS", "You already sent the materials for this order to " .. (o.seller or o.matsSent.to or "the crafter") ..
      ". Cancelling does not bring them back; agree on that first. Cancel anyway?", "Cancel Order", run, nil, "Keep Order")
  elseif o.seller and not o.suspect then
    K.ask("CANCEL_RESERVED", "This order is agreed with " .. o.seller .. " (" .. o.open .. "x " .. (o.name or "?") .. " at " .. mp(o.price) ..
      "), who may already be on it. Cancel what is not delivered yet?", "Cancel Order", run, nil, "Keep Order")
  else run() end
  return true
end

-- Got Paid: the seller confirms the gold of one delivery, the oldest first
local function goldText(sid)
  local x = EGM.Orders.shipment(sid)
  local o = x and EGM.Orders.get(x.oid)
  if not o or x.paid or x.returned then return nil end
  return "Did you get the gold for this?\n\n" .. x.qty .. "x " .. (o.name or "?") .. " to " .. o.buyer .. ": " .. mp(x.cod) ..
    "\n\nConfirm only what came in your mail. It counts as paid for everyone; this cannot be undone." ..
    (EGM.Orders.fromOthers(sid) and "\n\nYour own record of this delivery is missing, others told it. Make sure you really sent it." or "")
end
A.GOT_PAID = "Confirms that you got the gold of a delivery, oldest first. Only needed when ErrorGuildMarket did not notice the payment; the buyer is waiting for it. Asks first."
function A.gotPaidWhy(oid)
  local x, why = EGM.Orders.unconfirmed(oid)
  return not x and why or nil
end
function A.gotPaid(oid, done)
  local x, why = EGM.Orders.unconfirmed(oid)
  if not x then return nil, why end
  local sid = x.sid
  K.ask("GOT_PAID", goldText(sid), "I Got It", function()
    local ok, err = EGM.Orders.confirmGold(sid)
    if not ok then say(err) end
    if done then done(ok, err) end
  end, function() return goldText(sid) end)
  return true
end

-- Send Materials
function A.needsMats(o) return o and o.mats and o.seller and not o.matsSent and (o.state == "open" or o.state == "transit") and true or false end
function A.matsWhy(o)
  if not A.needsMats(o) then return "Select an accepted crafting request where you send the materials." end
  if not (EGM.Mail and EGM.Mail.isOpen and EGM.Mail.isOpen()) then return "Open a mailbox first." end
  if EGM.Mail.busy and EGM.Mail.busy() then return "A mail series is already running." end
  local _, err = EGM.Mail.matsPlan(o.oid)
  if err then return err end
  return nil
end
local function matsText(oid)
  local o = EGM.Orders.get(oid)
  if not A.needsMats(o) then return nil end
  local plan = EGM.Mail.matsPlan(oid)
  if not plan then return nil end
  local lines, mails = {}, 0
  for i = 1, table.getn(plan) do table.insert(lines, plan[i].count .. "x " .. plan[i].name); mails = mails + plan[i].mails end
  return "Send the materials for " .. o.qty .. "x " .. (o.name or "?") .. " to " .. o.seller .. " (" .. mails .. " mail" .. (mails == 1 and "" or "s") ..
    ", no C.O.D.)?\n\n" .. table.concat(lines, "\n") .. "\n\nThe materials are " .. o.seller .. "'s to craft with until the item comes back to you."
end
function A.sendMats(oid, done)
  local o = EGM.Orders.get(oid)
  local why = A.matsWhy(o)
  if why then return nil, why end
  K.ask("SEND_MATS", matsText(oid), "Send", function()
    local ok, err = EGM.Mail.sendMats(oid)
    if not ok then say(err) end
    if done then done(ok, err) end
  end, function() return matsText(oid) end)
  return true
end

-- Claim: "I make it" at the buyer's price (another price: Offer Price in Browse)
function A.claimWhy(o)
  if not o then return "Select a request first." end
  if o.buyer == EGM.Util.player() then return "This is your own request." end
  if o.seller then return "This request already has a crafter." end
  if o.state ~= "open" or o.open < 1 then return "The request is not open." end
  if not EGM.Recipes.canCraft(o.item) then return EGM.Orders.NEED_RECIPE end
  local all = EGM.Orders.offersBy(EGM.Util.player())
  for i = 1, table.getn(all) do if all[i].state == "pending" and not all[i].suspect and (all[i].head == o.oid or all[i].oid == o.oid) then return "You already claimed it." end end
  return nil
end
local function claimText(oid)
  local o = EGM.Orders.get(oid)
  if A.claimWhy(o) then return nil end
  local r = EGM.Recipes.get(o.item)
  return "Claim " .. o.open .. "x " .. (o.name or "?") .. " for " .. o.buyer .. "?\n\nYou get " .. mp(o.price) .. (o.mats and " crafting fee" or "") .. " each = " .. mp(o.open * o.price) .. ".\n" ..
    (o.mats and r and (o.buyer .. " sends you: " .. A.matsText(r.mats, math.ceil(o.open / (r.made or 1))) .. ".") or "You bring the materials.") ..
    "\n\nWhen " .. o.buyer .. " accepts, you make it and deliver it by C.O.D."
end
function A.claim(oid, done)
  local o = EGM.Orders.get(oid)
  local why = A.claimWhy(o)
  if why then return nil, why end
  K.ask("CLAIM", claimText(oid), "Claim", function()
    local x = EGM.Orders.get(oid)
    local r = EGM.Recipes.get(x.item)
    local bid, err = EGM.Orders.makeOffer(oid, x.price, x.open, x.mats and r and r.mats or nil, x.mats and r and r.made or nil)
    if not bid then say(err) end
    if done then done(bid, err) end
  end, function() return claimText(oid) end)
  return true
end

-- paying C.O.D. mails ---------------------------------------------------------------------------------------------------
-- pays exactly the mail the question named (the inbox may shift while it is open)
function A.pay(d, done)
  if not d then return end
  local text = "Pay " .. mp(d.cod or 0) .. " to " .. tostring(d.sender or "?") .. " for " .. (d.qty or 0) .. "x " .. tostring(d.name or "?") .. "?"
  if d.status ~= "Verified" then text = text .. "\n\nNot verified: " .. tostring(d.why or "?") .. ". Pay only if you ordered this at this price." end
  local asked = { sid = d.sid, oid = d.oid, cod = d.cod, sender = d.sender, name = d.name, qty = d.qty }
  K.ask(d.status == "Verified" and "PAY" or "PAY_UNKNOWN", text, "Pay", function()
    local ok, err = EGM.Mail.payAsked(asked)
    if not ok then say(err) end
    if done then done() end
  end)
end
local function verifiedText()
  local l, n, sum = EGM.Mail and EGM.Mail.incoming and EGM.Mail.incoming() or {}, 0, 0
  for i = 1, table.getn(l) do if l[i].status == "Verified" then n = n + 1; sum = sum + (l[i].cod or 0) end end
  if n == 0 then return nil end
  return "Pay " .. (n == 1 and "1 verified C.O.D. mail" or (n .. " verified C.O.D. mails")) .. ", " .. mp(sum) .. " in total?"
end
function A.payVerified(done)
  local text = verifiedText()
  if not text then return nil, "No verified C.O.D. mail." end
  K.ask("PAY_VERIFIED", text, "Pay", function()
    EGM.Mail.payVerified()
    if done then done() end
  end, verifiedText)
  return true
end

-- rows of an order's deliveries for tooltips
function A.shipLines(o, out, max)
  local ships = o and EGM.Orders.shipments(o.oid) or {}
  local n = table.getn(ships)
  for i = math.max(1, n - (max or 4) + 1), n do
    local s = ships[i]
    local st
    if s.paid then st = s.paidBySeller and "|cff20ff20gold arrived|r" or "|cff20ff20paid|r"
    elseif s.returned then st = "|cffff2020returned|r"
    elseif s.seen then st = "|cffffd100seen, unpaid|r"
    else st = "on its way" end
    table.insert(out, { s.qty .. "x from " .. tostring(s.seller) .. ", C.O.D. " .. mp(s.cod), st })
  end
  if n > (max or 4) then table.insert(out, "(" .. (n - (max or 4)) .. " older deliveries)") end
  return out
end
