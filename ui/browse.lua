-- EGM tab 1: Browse, the whole guild market: buy orders, items for sale, crafting requests (own ones greyed out), and the
-- incoming C.O.D. mails. Laid out in Blizzard AuctionFrame "Browse" coordinates: kinds on the left, filters on top, sortable
-- list, the actions for the selected row left of Close. Deliver and Buy never share a spot; no double click acts.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local A = EGM.UI.A
local P = {}                 -- public API
EGM.UI.Browse = P

local ROWS, ROW_H = 16, 17   -- the status line has its own row under the list
local B = {
  frame = nil, w = {}, list = nil,
  filter = { item = "", buyer = "", onlineOnly = false, deliverableOnly = false, hideOwn = false, view = "all" },
  oid = nil, lid = nil,      -- the selected order or listing
  pinned = nil,              -- opened from another tab: stays selected even when the filter hides it
  incoming = nil,            -- selected mail (inbox index)
  qty = 0, orders = {}, mails = {}, note = nil, status = "",
  sorts = {},
}
local W = B.w
local VIEWS = { { "all", "All" }, { "buy", "Buy Orders" }, { "sale", "For Sale" }, { "craft", "Crafting" }, { "incoming", "Incoming C.O.D." } }
local COLS = { { "kind", "Type", 56 }, { "name", "Item", 152 }, { "buyer", "Player", 80 }, { "online", "Status", 58 }, { "price", "Unit Price", 78 },
  { "open", "Qty", 40 }, { "can", "You can", 90 }, { "exp", "Expires", 56 } }
local KIND = { buy = { "Wanted", "|cffffd100" }, sale = { "For Sale", "|cff20ff20" }, craft = { "Crafting", "|cffffb03f" } }
local KIND_RANK = { buy = 1, sale = 2, craft = 3 }
local STATUS_COLOR = { Verified = K.GREEN, Mismatch = K.RED, Unknown = K.GOLD }

local function me() return EGM.Util.player() end
local function mp(c) return EGM.Util.moneyPlain(c) end
local function num(v, d) if type(v) == "number" then return v end return d end

local function online(name)
  if not name or name == "" then return false end
  if name == me() then return true end
  return EGM.Roster and EGM.Roster.isOnline and EGM.Roster.isOnline(name) and true or false
end
-- counted once per item and refresh: a count walks through all bags
local memo = { bags = {}, offers = nil }
local function fresh() memo = { bags = {}, offers = nil } end
local function bags(id)
  if not id then return 0 end
  local n = memo.bags[id]
  if not n then
    n = EGM.Bags and EGM.Bags.count and num(EGM.Bags.count(id), 0) or 0
    memo.bags[id] = n
  end
  return n
end
local function expText(exp)
  local rem = num(exp, 0) - EGM.Util.now()
  if rem <= 0 then return "0m" end
  if rem >= 48 * 3600 then return string.format("%dd %dh", math.floor(rem / 86400), math.floor(math.mod(rem, 86400) / 3600)) end
  if rem >= 3600 then return math.floor(rem / 3600) .. "h" end
  return math.max(1, math.floor(rem / 60)) .. "m"
end
local function meta(e)
  local name, tex, stack = e.name, e.tex, e.stack
  local info = e.item and EGM.Util.itemInfo(e.item)
  if info then
    if not name or name == "" then name = info.name end
    if not tex or tex == "" then tex = info.tex end
    if not stack or stack < 1 then stack = info.stack end
  end
  return name or ("Item #" .. tostring(e.item or "?")), tex or K.NOTEX, stack or 1
end
local function canCraft(id) return EGM.Recipes and EGM.Recipes.canCraft and EGM.Recipes.canCraft(id) and true or false end

-- entries ------------------------------------------------------------------------------------------------------------
-- this char's counter-offer on the order: the pending one, else the newest declined / expired one
local function myOfferOn(o)
  if not o or not (EGM.Orders and EGM.Orders.offersBy) then return nil end
  if not memo.offers then memo.offers = EGM.Orders.offersBy(me()) end
  local list, other = memo.offers, nil
  for i = 1, table.getn(list) do
    local of = list[i]
    if of.head == o.oid or of.oid == o.oid then
      if of.state == "pending" then return of end
      if not other and (of.state == "declined" or of.state == "expired") then other = of end
    end
  end
  return other
end

-- what this char can do with the row now: text, color, sort value
local function can(e)
  if e.own then return "-", K.GREY, 0 end
  if e.kind == "sale" then
    local n = e.open
    if EGM.Budget and EGM.Budget.blocked() then return "blocked", K.GREY, 1 end
    local left = EGM.Budget and EGM.Budget.available() or 0
    if e.price > 0 then n = math.min(n, math.floor(math.max(0, left) / e.price)) end
    if n < 1 then return "no gold", K.GREY, 1 end
    return "Buy " .. n, K.GREEN, 200 + n / 100000
  end
  if e.deliverable > 0 then return "Deliver " .. e.deliverable, K.GREEN, 400 + e.deliverable / 100000 end
  if e.offer and e.offer.state == "pending" then return e.craft and "claimed" or "offer sent", K.GOLD, 5 end
  if e.forMe and e.mats and not e.order.matsSent then return "await mats", K.GOLD, 120 end
  if e.forMe then return e.craft and "Craft it" or "get it", K.GOLD, 300 end
  if e.canCraft then return "Claim", K.GREEN, 150 end
  return "-", K.GREY, 2
end

local function orderEntry(o)
  local name, tex, stack = meta(o)
  local own = o.buyer == me()
  local e = { kind = o.craft and "craft" or "buy", id = o.oid, order = o, oid = o.oid, item = o.item, name = name, tex = tex, stack = stack, buyer = o.buyer or "",
    online = online(o.buyer), price = num(o.price, 0), open = num(o.open, 0), bags = bags(o.item), own = own, exp = num(o.exp, 0), created = o.created,
    reserved = o.seller and true or false, forMe = o.seller ~= nil and o.seller == me(), craft = o.craft and true or false, mats = o.mats and true or false }
  e.deliverable = A.deliverable(o, e.bags)
  e.payout = e.deliverable * e.price
  e.total = e.open * e.price
  e.canCraft = e.craft and not o.seller and not own and canCraft(o.item)
  e.offer = not own and myOfferOn(o) or nil
  e.canText, e.canColor, e.canRank = can(e)
  return e
end
local function saleEntry(l)
  local name, tex, stack = meta(l)
  local e = { kind = "sale", id = l.lid, listing = l, lid = l.lid, item = l.item, name = name, tex = tex, stack = stack, buyer = l.seller, online = online(l.seller),
    price = EGM.Bank.priceFor(l, me()), open = l.avail, bags = bags(l.item), own = l.seller == me(), exp = num(l.exp, 0), created = l.created, deliverable = 0 }
  e.total = l.avail * e.price
  if l.disc then e.bankPct, e.basePrice = EGM.Bank.pctFor(l, me()) or 0, l.price end
  e.canText, e.canColor, e.canRank = can(e)
  return e
end

local function passes(name, player, isOnline)
  local f = B.filter
  if f.item ~= "" and not string.find(string.lower(name or ""), string.lower(f.item), 1, true) then return false end
  if f.buyer ~= "" and not string.find(string.lower(player or ""), string.lower(f.buyer), 1, true) then return false end
  if f.onlineOnly and not isOnline then return false end
  return true
end
local function keep(e)
  local f = B.filter
  if f.view ~= "all" and f.view ~= e.kind then return false end
  if not passes(e.name, e.buyer, e.online) then return false end
  if f.hideOwn and e.own then return false end
  -- something for this char to do: deliver, craft or buy
  if f.deliverableOnly and e.canRank < 10 then return false end
  return true
end
local function collect()
  fresh()
  local out = {}
  local list = EGM.Orders and EGM.Orders.list() or {}
  for i = 1, table.getn(list) do
    local o = list[i]
    -- an order reserved for someone else is only for its seller and its buyer
    if o.state == "open" and num(o.open, 0) > 0 and EGM.Orders.visibleTo(o, me()) then
      local e = orderEntry(o)
      if keep(e) then table.insert(out, e) end
    end
  end
  if EGM.Listings and (B.filter.view == "all" or B.filter.view == "sale") then
    local ls = EGM.Listings.list()
    for i = 1, table.getn(ls) do
      if ls[i].state == "open" then
        local e = saleEntry(ls[i])
        if keep(e) then table.insert(out, e) end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.exp ~= b.exp then return a.exp < b.exp end
    return a.id < b.id
  end)
  return out
end
local function collectMails()
  local out, l = {}, EGM.Mail and EGM.Mail.incoming and EGM.Mail.incoming() or {}
  if type(l) ~= "table" then l = {} end
  for i = 1, table.getn(l) do
    local d = l[i]
    -- an emptied mail stays in the box while it has a text: nothing is left to pay
    if d.hasItem ~= false and passes(d.name, d.sender, online(d.sender)) then
      local info = d.item and EGM.Util.itemInfo(d.item)
      table.insert(out, { mail = d, id = d.index or i, item = d.item, name = d.name, tex = info and info.tex, buyer = d.sender, price = num(d.cod, 0), open = num(d.qty, 0), status = d.status or "Unknown" })
    end
  end
  return out
end

local function isIncoming() return B.filter.view == "incoming" end
local function selectedEntry()
  fresh()
  if B.lid then
    local l = EGM.Listings and EGM.Listings.get(B.lid)
    return l and saleEntry(l) or nil
  end
  local o = B.oid and EGM.Orders.get(B.oid)
  return o and orderEntry(o) or nil
end
local function selectedMail()
  for i = 1, table.getn(B.mails) do if B.mails[i].id == B.incoming then return B.mails[i].mail end end
  return nil
end

-- tooltips -------------------------------------------------------------------------------------------------------------
local function offerLine(of)
  local color = of.state == "pending" and K.GOLD or of.state == "declined" and "|cffff6060" or K.GREY
  return string.format("%sYour %s: %dx at %s (%s)|r", color, "offer", num(of.qty, 0), mp(of.price), tostring(of.state))
end
-- what makes the order special, as plain lines { text, r, g, b }
local function tradeLines(e)
  local out, o = {}, e.order or {}
  local function add(t, r, g, b) table.insert(out, { t, r, g, b }) end
  if o.seller then
    if e.forMe then
      local why = o.lid and "bought from your listing" or (o.bid and "your offer was accepted")
      add("Reserved for you" .. (why and (": " .. why) or ""), 1, 0.82, 0)
    elseif e.own then add("Reserved for " .. o.seller .. ": only they can deliver this", 0.41, 0.8, 0.94)
    else add("Reserved for " .. o.seller, 0.41, 0.8, 0.94) end
  end
  if e.craft then
    add("Crafting order", 1, 0.69, 0.25)
    if e.mats then
      add("The buyer sends the materials; the price is the crafting fee", 0.85, 0.85, 0.85)
      if type(o.matsSent) == "table" then add("The materials were sent to the crafter", 0.8, 0.9, 0.8)
      elseif not o.seller and not e.own then add("Claim it with an offer; deliver after the buyer accepts", 0.7, 0.7, 0.7) end
    end
    if e.canCraft then add("You can craft this", 0.1, 1, 0.1) end
  end
  local of = myOfferOn(o)
  if of and not o.seller then add(offerLine(of), 1, 1, 1) end
  return out
end
local function witnessLine(e, lines)
  local w = EGM.Journal and EGM.Journal.witness and EGM.Journal.witness()
  local x = e.order or e.listing
  if w and x and x.relay then
    if x.relay == 1 then table.insert(lines, { "Confirmed by the witness " .. w .. ".", 0.5, 0.8, 0.5 })
    else table.insert(lines, { "Came in via another player; not confirmed by the witness " .. w .. ".", 0.6, 0.6, 0.6 }) end
  end
end
local function rowTip(row, e)
  if e.mail then
    local d = e.mail
    local good = d.status == "Verified" or d.status == "Paid"
    K.itemTip(row, d.item, d.name, { title = "C.O.D. from " .. tostring(d.sender or "?"), lines = { { "Order", d.oid and K.short(d.oid) or "-" },
      { "Pay", mp(num(d.cod, 0)) .. " for " .. num(d.qty, 0) .. "x" }, { "Status", tostring(d.status or "Unknown") } },
      why = not good and d.why or nil })
    return
  end
  local lines = {}
  local who = e.kind == "sale" and "Seller" or "Buyer"
  table.insert(lines, { who, e.buyer .. (e.own and " (you)" or e.online and " (online)" or " (offline)"), e.online and 0.2 or 0.7, e.online and 1 or 0.7, e.online and 0.2 or 0.7 })
  table.insert(lines, { "Unit price", mp(e.price) .. (e.mats and " (crafting fee)" or "") })
  if e.basePrice then
    table.insert(lines, { "Guild bank", (e.bankPct > 0 and (e.bankPct .. "% off " .. mp(e.basePrice) .. " for your rank") or ("AH median " .. mp(e.basePrice) .. ", no discount for your rank")) })
  end
  if e.order then
    local o = e.order
    table.insert(lines, { "Ordered / paid / on its way / open", o.qty .. " / " .. o.paid .. " / " .. o.transit .. " / " .. e.open })
    -- the type column and the help say the rest (a tooltip stays readable)
    local tl = tradeLines(e)
    for i = 1, table.getn(tl) do
      if tl[i][1] ~= "Crafting order" and not string.find(tl[i][1], "^Claim it") then table.insert(lines, tl[i]) end
    end
    if not e.own then
      table.insert(lines, { "In your bags", tostring(e.bags) })
      if e.deliverable > 0 then table.insert(lines, { "You get for " .. e.deliverable, mp(e.payout), 0.4, 1, 0.4 }) end
    end
  else
    table.insert(lines, { "For sale", e.open .. " of " .. e.listing.qty })
    table.insert(lines, { "Expires", expText(e.exp) })
  end
  witnessLine(e, lines)
  local x = e.order or e.listing
  local help = e.own and "Your own entry. Manage it in " .. (e.kind == "sale" and "Sell" or e.kind == "craft" and "Craft" or "Buy") .. "."
    or (e.kind == "sale" and "Buy reserves it for you; the seller delivers by C.O.D.")
    or (e.kind == "craft" and "Claim it when you know the recipe, or deliver the finished item.")
    or "Deliver from your bags at a mailbox, or offer another price."
  K.itemTip(row, e.item, e.name, { title = (KIND[e.kind][1]) .. "  " .. K.short(e.id), help = help, lines = lines,
    warn = x.spoofedName and ("The order names it \"" .. x.spoofedName .. "\"; it is not delivered.") or
      (x.suspect and "In your name, but this character did not create it on this PC.") or nil,
    stats = function(add) EGM.UI.statLines("browse", e.item, add, e) end, statHint = true })
end

-- list -------------------------------------------------------------------------------------------------------------------
local function statusCell(e)
  if e.reserved then
    if e.forMe then return K.GOLD .. "For you|r" end
    return "|cff69ccf0Reserved|r"
  end
  if e.own then return "|cff69ccf0Yours|r" end
  if e.online then return K.GREEN .. "Online|r" end
  return "|cff888888Offline|r"
end
local function nameCell(e)
  local s = K.item(e.item, e.name)
  if e.mats then s = s .. " |cffffb03f+M|r" end
  return s
end
local function fill(e, cells)
  if e.mail then
    cells[1]:SetText((STATUS_COLOR[e.status] or "|cff888888") .. e.status .. "|r")
    cells[2]:SetText(K.item(e.item, e.name))
    cells[3]:SetText(e.buyer or "?")
    cells[4]:SetText(online(e.buyer) and (K.GREEN .. "Online|r") or "|cff888888Offline|r")
    cells[5]:SetText(K.cell(e.price))
    cells[6]:SetText(e.open)
    cells[7]:SetText(e.status == "Verified" and (K.GREEN .. "Pay|r") or e.status == "Unknown" and (K.GOLD .. "Pay (check)|r") or "-")
    cells[8]:SetText(e.mail.oid and EGM.Util.shortId(e.mail.oid) or "-")
    return
  end
  local k = KIND[e.kind]
  local g = e.own and K.GREY or ""
  local close = e.own and "|r" or ""
  cells[1]:SetText((e.own and K.GREY or k[2]) .. k[1] .. "|r")
  cells[2]:SetText(e.own and (K.GREY .. e.name .. (e.mats and " +M" or "") .. "|r") or nameCell(e))
  cells[3]:SetText(g .. e.buyer .. close)
  cells[4]:SetText(statusCell(e))
  cells[5]:SetText(e.own and (K.GREY .. mp(e.price) .. "|r") or K.cell(e.price))
  cells[6]:SetText(g .. e.open .. close)
  cells[7]:SetText(e.canColor .. e.canText .. "|r")
  cells[8]:SetText(g .. expText(e.exp) .. close)
end

-- what stands in the field at the click (the client tells a change one frame later)
local function readQty()
  if W.qty then B.qty = math.max(0, math.floor(tonumber(W.qty:GetText()) or 0)) end
end
local function setQty(q)
  q = math.max(0, math.floor(tonumber(q) or 0))
  B.qty = q
  if W.qty then
    W.qty._updating = true
    W.qty:SetText(tostring(q))
    W.qty._updating = false
  end
end
local closeOffer -- the dialog below; selecting another row closes it
-- remember = keep the typed quantity (a refresh), else the row's own default
local function take(e, pin)
  B.oid, B.lid, B.pinned, B.note = e and e.oid, e and e.lid, nil, nil
  if e and pin then B.pinned = e.id end
  if closeOffer then closeOffer() end
  if not e then setQty(0)
  elseif e.kind == "sale" then setQty(1)
  else
    local rest = A.draftQty(e.oid)
    setQty((rest > 0 and rest <= e.deliverable) and rest or e.deliverable)
  end
end

local update
local function offerBlock(e)
  local o = e.order
  if not o then return "Select an order first." end
  if e.own then return "This is your own order." end
  if o.seller then return "This order is reserved." end
  if o.state ~= "open" or e.open < 1 then return "The order is not open." end
  if e.craft and not e.canCraft then return EGM.Orders.NEED_RECIPE end
  return nil
end
local function updateBar()
  local inc = isIncoming()
  local e = not inc and selectedEntry() or nil
  local sale = e and e.kind == "sale"
  -- incoming C.O.D.
  K.showBtn(W.pay, inc); K.showBtn(W.payAll, inc)
  K.showBtn(W.deliver, not inc); K.showBtn(W.buy, not inc); K.showBtn(W.offer, not inc)
  if inc then W.qtyLabel:Hide(); W.qty:Hide() else W.qtyLabel:Show(); W.qty:Show() end
  K.showBtn(W.max, not inc)
  local d, pw = selectedMail(), nil
  if not d then pw = "Select a mail first."
  elseif d.status == "Paid" or d.status == "Returned" then pw = "Nothing to pay."
  elseif d.status ~= "Verified" and d.status ~= "Unknown" then pw = d.why or "This mail does not fit your order." end
  K.setBtn(W.pay, pw == nil, pw)
  local n, l = 0, EGM.Mail and EGM.Mail.incoming and EGM.Mail.incoming() or {}
  for i = 1, table.getn(l) do if l[i].status == "Verified" then n = n + 1 end end
  K.setBtn(W.payAll, n > 0, "No verified C.O.D. mail.")
  if inc then
    K.showBtn(W.retry, false)
    if d then
      B.status = string.format("%s x%d from %s - %s (%s)", tostring(d.name or "Item"), num(d.qty, 0), tostring(d.sender or "?"), EGM.Util.money(num(d.cod, 0)), tostring(d.status or "Unknown"))
    else B.status = K.GREY .. (EGM.Mail and EGM.Mail.isOpen and EGM.Mail.isOpen() and "No incoming C.O.D. mails." or "Open a mailbox to see your incoming C.O.D. mails.") .. "|r" end
    local pd, pt = nil, nil
    if EGM.Mail and EGM.Mail.payState then pd, pt = EGM.Mail.payState() end
    if pt then B.status = K.GOLD .. "Paying mail " .. math.min(pd + 1, pt) .. " of " .. pt .. "...|r" end
    W.status:SetText(B.note or B.status)
    return
  end
  -- Deliver, Retry
  local o = e and e.order
  local dw = (not e and "Select an order first.") or (sale and "This is for sale: press Buy.") or A.deliverWhy(o, B.qty)
  K.setBtn(W.deliver, dw == nil, dw)
  local rest = o and A.draftQty(o.oid) or 0
  K.showBtn(W.retry, rest > 0)
  if rest > 0 then
    local rw = A.deliverBlock(o) or (not EGM.Mail.isOpen() and "Open a mailbox first.") or (EGM.Mail.busy() and "A mail series is already running.") or nil
    K.setBtn(W.retry, rw == nil, rw)
  end
  -- Buy
  local bw = (not e and "Select something for sale first.") or (not sale and "This is an order: press Deliver.") or A.buyWhy(e.listing, B.qty)
  K.setBtn(W.buy, bw == nil, bw)
  K.blockBtn(W.buy, "Buy", sale and not e.own and EGM.Budget and EGM.Budget.blocked(), "Blocked")
  -- Offer Price / Claim / Withdraw
  local of = e and e.offer
  local mode, label = "offer", (e and e.craft) and "Claim" or "Offer Price"
  if of and of.state == "pending" then mode, label = "withdraw", "Withdraw" end
  W.offer._mode = mode
  if W.offer._text ~= label then W.offer._text = label; W.offer:SetText(label) end
  local ow = (not e and "Select an order first.") or (sale and "The seller set a price; buy it or ask in chat.") or nil
  if not ow and mode == "offer" then ow = offerBlock(e) end
  K.setBtn(W.offer, ow == nil, ow)
  -- quantity
  W.qtyLabel:SetText(sale and "Buy:" or "Deliver:")
  local maxQty = 0
  if e and not e.own then maxQty = sale and e.open or e.deliverable end
  K.setBtn(W.max, maxQty > 0, (not e and "Select an entry first.") or (e.own and "This is your own.") or A.deliverBlock(o) or "Not in your bags.")
  B.maxQty = maxQty
  -- status line
  local s
  if not e then
    s = EGM.DB and EGM.DB.hasGuild and not EGM.DB.hasGuild() and ("|cffff8040" .. EGM.NO_GUILD .. "|r") or (K.GREY .. "Select an entry: deliver, buy, offer a price or claim a crafting request.|r")
  elseif sale then
    if bw and not e.own then s = "|cffff6060" .. bw .. "|r"
    elseif e.own then s = K.GREY .. "Your listing. Manage it in Sell.|r"
    else s = "Buy " .. B.qty .. " x " .. e.name .. " from " .. e.buyer .. " = " .. K.total(B.qty, e.price) end
  else
    local block = A.deliverBlock(o)
    if block then s = (e.own and K.GREY or "|cffff6060") .. block .. "|r"
    elseif e.deliverable < 1 then s = K.GREY .. (e.canCraft and "You know this recipe." or "Nothing of this in your bags.") .. "|r"
    elseif dw then s = "|cffaaaaaa" .. dw .. "|r"
    else s = "Deliver " .. B.qty .. " x " .. e.name .. " to " .. e.buyer .. " = " .. EGM.Util.money(B.qty * e.price) end
    s = A.sendStatus(e.oid) or s
    -- own counter-offer (pending / declined / expired) beats the delivery hint; an error note beats everything
    if of and not o.seller then s = offerLine(of) end
  end
  B.status = B.note or s
  W.status:SetText(B.status)
end

-- A click selects, nothing else: a row that is gone or hidden by a filter must not stay selected (Deliver would act on what
-- nobody sees), and no other one takes its place (a click in that moment would go to another buyer). Kept is what was opened
-- from another tab, and an order while its delivery is under way (its items may be gone from the bags).
local function keepSelection()
  local id = B.lid or B.oid
  if id then
    for i = 1, table.getn(B.orders) do if B.orders[i].id == id then return end end
    if B.oid and EGM.Orders.get(B.oid) and (B.pinned == B.oid or A.delivering(B.oid)) then return end
  end
  if id then take(nil) end
end

update = function()
  if not (B.frame and W.reset) then return end -- still being built
  local inc = isIncoming()
  local n = 0
  do
    local l = EGM.Mail and EGM.Mail.incoming and EGM.Mail.incoming() or {}
    for i = 1, table.getn(l) do if l[i].hasItem ~= false then n = n + 1 end end
  end
  for i = 1, table.getn(VIEWS) do
    local b = W.views[i]
    K.markFilter(b, B.filter.view == VIEWS[i][1])
    if VIEWS[i][1] == "incoming" then b._label:SetText("Incoming C.O.D. (" .. n .. ")") end
  end
  W.online.sync(); W.only.sync(); W.own.sync()
  B.orders = collect()
  B.mails = collectMails()
  if inc then
    if not selectedMail() then B.incoming = B.mails[1] and B.mails[1].id or nil end
    B.list.setHeads({ { nil, "Status" }, { nil, "Item" }, { nil, "From" }, { nil, "Online" }, { nil, "C.O.D." }, { nil, "Qty" }, { nil, "You can" }, { nil, "Order" } })
    B.list.sel = B.incoming
    local keepKey = B.list.sortKey
    B.list.sortKey = nil
    B.list.setData(B.mails)
    B.list.sortKey = keepKey
    B.list.empty:SetText("")
  else
    keepSelection()
    B.list.setHeads(nil)
    B.list.sel = B.lid or B.oid
    B.list.setData(B.orders)
    local any = B.filter.item ~= "" or B.filter.buyer ~= "" or B.filter.onlineOnly or B.filter.deliverableOnly or B.filter.hideOwn
    B.list.empty:SetText(table.getn(B.orders) == 0 and (K.GREY .. (any and "Nothing matches your filters. Reset shows everything." or "Nothing here right now.") .. "|r") or "")
    B.orders = B.list.shown
  end
  updateBar()
end

local function setView(v)
  B.filter.view = v
  B.note = nil
  if closeOffer then closeOffer() end
  local c = EGM.DB and EGM.DB.char
  if c then c.ui = c.ui or {}; c.ui.browseView = v end
  if B.list then B.list.top() end
  update()
end

-- widgets ----------------------------------------------------------------------------------------------------------------
local function buildTop(f)
  K.label(f, "GameFontHighlightSmall", 80, -41, "Item Name")
  W.item = K.box("EGMFrameBrowseFilterItem", f, 140, 84, -56, false, function() B.filter.item = W.item:GetText() or ""; update() end)
  K.label(f, "GameFontHighlightSmall", 235, -41, "Player")
  W.buyer = K.box("EGMFrameBrowseFilterBuyer", f, 130, 239, -56, false, function() B.filter.buyer = W.buyer:GetText() or ""; update() end)
  local function toggle(key) return function() return B.filter[key] end, function(v) B.filter[key] = v; update() end end
  local g, s = toggle("onlineOnly")
  W.online = K.check("EGMFrameBrowseCheckOnline", f, "Online only", 390, -40, g, s)
  g, s = toggle("hideOwn")
  W.own = K.check("EGMFrameBrowseCheckHideOwn", f, "Hide own", 390, -58, g, s)
  g, s = toggle("deliverableOnly")
  W.only = K.check("EGMFrameBrowseCheckDeliverable", f, "Only what I can do", 490, -40, g, s, { title = "Only what I can do",
    help = "Orders you can deliver from your bags, crafting requests you know the recipe for, and items for sale you can pay." })
  W.search = CreateFrame("Button", "EGMFrameBrowseSearchBtn", f, "UIPanelButtonTemplate")
  W.search:SetWidth(80); W.search:SetHeight(22)
  W.search:SetPoint("TOPLEFT", f, "TOPLEFT", 662, -52)
  W.search:SetText("Search")
  W.search:SetScript("OnClick", function() update() end)
  W.reset = CreateFrame("Button", "EGMFrameBrowseResetBtn", f, "UIPanelButtonTemplate")
  W.reset:SetWidth(80); W.reset:SetHeight(22)
  W.reset:SetPoint("LEFT", W.search, "RIGHT", 4, 0)
  W.reset:SetText("Reset")
  W.reset:SetScript("OnClick", function()
    local fl = B.filter
    fl.item, fl.buyer, fl.onlineOnly, fl.deliverableOnly, fl.hideOwn = "", "", false, false, false
    W.item:SetText(""); W.buyer:SetText("")
    B.list.sortKey = nil
    setView("all")
  end)
end

local VIEW_TIP = { all = "Everything on the guild market: buy orders, items for sale and crafting requests.", buy = "What guild members want to buy. Deliver it by C.O.D. or offer another price.",
  sale = "What guild members sell. Buy reserves it for you.", craft = "What guild members want crafted. Claim it when you know the recipe, or deliver the finished item.",
  incoming = "C.O.D. mails in your mailbox that belong to your orders, checked against them." }
local function buildLeft(f)
  W.views = {}
  local prev
  for i = 1, table.getn(VIEWS) do
    local v, title = VIEWS[i][1], VIEWS[i][2]
    local b = EGM.UI.filterButton(f, "EGMFrameBrowseView" .. i, title, prev, prev and 0 or 23, prev and -2 or -105, function() setView(v) end)
    b:SetScript("OnEnter", function() K.tip(b, "ANCHOR_RIGHT", { title = title, help = VIEW_TIP[v] }) end)
    b:SetScript("OnLeave", K.hideTip)
    W.views[i] = b
    prev = b
  end
end

local function buildList(f)
  B.list = K.list({ name = "EGMFrameBrowse", parent = f, x = 186, headY = -82, rowY = -106, cols = COLS, rows = ROWS, rowH = ROW_H, scrollRight = 797, iconCol = 2,
    key = function(e) return e.id end,
    sort = { kind = function(e) return KIND_RANK[e.kind] or 0 end, name = function(e) return string.lower(e.name or "") end,
      buyer = function(e) return string.lower(e.buyer or "") end, online = function(e) return e.online and 1 or 0 end,
      price = function(e) return e.price end, open = function(e) return e.open end, can = function(e) return e.canRank or 0 end, exp = function(e) return e.exp or 0 end },
    desc = { online = true, price = true, open = true, can = true },
    fill = fill,
    onSelect = function(id, e)
      if e and e.mail then B.incoming = id; B.note = nil
      elseif e then take(e) end
      update()
    end,
    tip = rowTip })
end

local function buildBar(f)
  W.close = K.close("EGMFrameBrowseCloseBtn", f)
  W.deliver = K.bar("EGMFrameBrowseDeliverBtn", f, 80, "Deliver", W.close, 0, { title = "Deliver",
    help = "Mails the quantity to the buyer by C.O.D., one stack per mail. Needs an open mailbox; asks first.", extra = function(spec)
      local e = not isIncoming() and selectedEntry()
      if e and e.order and B.qty >= 1 then spec.lines = A.planLines(e.order, B.qty) end
    end }, function()
      readQty()
      local e = selectedEntry()
      if not e or not e.order or A.deliverWhy(e.order, B.qty) then updateBar() return end
      A.confirmSend(e, B.qty, false, update)
    end)
  W.buy = K.bar("EGMFrameBrowseBuyBtn", f, 80, "Buy", W.deliver, 0, { title = "Buy",
    help = "Reserves the quantity at the seller's price; they deliver it by C.O.D. Asks first." }, function()
      if K.blockClick(W.buy, update) then return end
      readQty()
      local ok, err = A.buy(B.lid, B.qty, function(oid) if oid then setQty(1) end update() end)
      if not ok then B.note = K.RED .. tostring(err) .. "|r"; update() end
    end)
  W.offer = K.bar("EGMFrameBrowseOfferBtn", f, 80, "Offer Price", W.buy, 0, { title = "Offer Price / Claim",
    help = "On an order: offer another price or amount. On a crafting request: claim it. The buyer accepts or declines." }, function()
      if W.offer._mode == "withdraw" then P.withdrawOffer() else P.openOffer() end
    end)
  W.offer._text = "Offer Price"
  W.retry = K.bar("EGMFrameBrowseRetryBtn", f, 80, "Retry", W.offer, 0, { title = "Retry",
    help = "Sends what a stopped delivery left unsent. Asks first." }, function()
      local e = selectedEntry()
      if e and e.order then A.confirmSend(e, A.draftQty(e.oid), true, update) end
    end)
  K.showBtn(W.retry, false)
  W.payAll = K.bar("EGMFrameBrowsePayVerifiedBtn", f, 80, "Pay Verified", W.close, 0, { title = "Pay Verified",
    help = "Pays every mail that fits its order exactly. Asks first." }, function() A.payVerified(update) end)
  W.pay = K.bar("EGMFrameBrowsePayBtn", f, 80, "Pay", W.payAll, 0, { title = "Pay", help = "Pays the selected mail. Asks first; the reason is shown when it is not verified." },
    function() local d = selectedMail(); if d then P.payClick(d) end end)
  -- left: quantity
  W.qtyLabel = f:CreateFontString("EGMFrameBrowseQtyLabel", "OVERLAY", "GameFontNormalSmall")
  W.qtyLabel:SetPoint("LEFT", f, "BOTTOMLEFT", 188, 25) -- on the centre line of the bar's buttons
  W.qtyLabel:SetWidth(46); W.qtyLabel:SetJustifyH("LEFT")
  W.qtyLabel:SetText("Deliver:")
  W.qty = CreateFrame("EditBox", "EGMFrameBrowseDeliverQty", f, "InputBoxTemplate")
  W.qty:SetWidth(54); W.qty:SetHeight(18)
  -- on the window, not on the label: a box whose place is not known at its first SetText shows its text one character too far
  -- left from then on (seen in the client 2026-11-29: the field looked empty)
  W.qty:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 242, 16)
  W.qty:SetAutoFocus(false); W.qty:SetNumeric(true)
  W.qty:SetScript("OnTextChanged", function()
    if W.qty._updating then return end
    B.qty = math.max(0, math.floor(tonumber(W.qty:GetText()) or 0))
    updateBar()
  end)
  -- clicking into the field selects the number, so typing "3" replaces the prefilled maximum instead of making "63"
  W.qty:SetScript("OnEditFocusGained", function() W.qty:HighlightText() end)
  W.qty:SetScript("OnEnterPressed", function() W.qty:ClearFocus() end)
  W.qty:SetScript("OnEscapePressed", function() W.qty:ClearFocus() end)
  W.max = K.button("EGMFrameBrowseMaxBtn", f, 40, "Max", { title = "Max", help = "As many as you can deliver, or as are for sale." },
    function() setQty(B.maxQty or 0); updateBar() end)
  W.max:SetPoint("LEFT", W.qty, "RIGHT", 4, 0)
  W.status = f:CreateFontString("EGMFrameBrowseDeliveryStatus", "OVERLAY", "GameFontHighlightSmall")
  W.status:SetPoint("TOPLEFT", f, "TOPLEFT", 192, -384)
  W.status:SetWidth(600); W.status:SetHeight(14); W.status:SetJustifyH("LEFT")
  W.status:SetText("")
end

function P.build(parent)
  B.frame = parent
  local c = EGM.DB and EGM.DB.char
  local v = c and c.ui and c.ui.browseView
  for i = 1, table.getn(VIEWS) do if VIEWS[i][1] == v then B.filter.view = v end end
  -- children first: the filter boxes refresh the list when their text is set
  K.caption("EGMBrowseCaption", parent, "Show", 85, -85)
  buildList(parent)
  buildLeft(parent)
  buildBar(parent)
  buildTop(parent)
  parent:SetScript("OnHide", function() if closeOffer then closeOffer() end end)
  update()
end

-- counter-offer dialog (Offer Price / Claim) --------------------------------------------------------------------------------
local OFFER = { open = false, oid = nil, price = 0, qty = 1, err = "", hint = "", claim = false }
local D = {}
local function offerEntry()
  fresh()
  local o = OFFER.oid and EGM.Orders.get(OFFER.oid)
  return o and orderEntry(o) or nil
end
local function updateOffer()
  if not D.frame then return end
  local e = offerEntry()
  D.title:SetText(OFFER.claim and "Claim Crafting Request" or "Offer Price")
  if e then
    D.info:SetText(string.format("%s\n%s: %s %s, %d open", e.name, e.buyer, mp(e.price), e.mats and "crafting fee" or "each", e.open))
  end
  D.total:SetText("Total: " .. K.total(OFFER.qty, OFFER.price))
  D.hint:SetText(OFFER.hint)
  D.err:SetText(OFFER.err ~= "" and (K.RED .. OFFER.err .. "|r") or "")
  local ok = OFFER.qty >= 1 and OFFER.price >= 1
  K.setBtn(D.send, ok, "Set a price and a quantity of at least 1.")
end
local function syncOffer()
  if not D.frame then return end
  D.quiet = true
  D.money.set(OFFER.price)
  D.qty:SetText(tostring(OFFER.qty))
  D.quiet = false
  updateOffer()
end
local function buildOffer()
  if D.frame or not B.frame then return end
  local f = CreateFrame("Frame", "EGMBrowseOfferFrame", B.frame)
  D.frame = f
  f:SetWidth(330); f:SetHeight(250)
  f:SetPoint("CENTER", B.frame, "CENTER", 0, 0)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
  K.solid(f)
  f:SetScript("OnHide", function() OFFER.open = false end)
  D.title = K.label(f, "GameFontNormal", 24, -18, "Offer Price", 282, "EGMBrowseOfferTitle")
  D.info = K.label(f, "GameFontHighlightSmall", 24, -42, "", 282, "EGMBrowseOfferInfo")
  D.info:SetHeight(28)
  K.label(f, "GameFontNormalSmall", 24, -80, "Unit price")
  D.money = K.money("EGMBrowseOffer", f, 24, -94, function()
    if D.quiet then return end
    OFFER.price, OFFER.err = D.money.get(), ""
    updateOffer()
  end)
  K.label(f, "GameFontNormalSmall", 24, -122, "Quantity")
  D.qty = K.box("EGMBrowseOfferQty", f, 50, 30, -136, true, function()
    if D.quiet then return end
    OFFER.qty, OFFER.err = K.num(D.qty), ""
    updateOffer()
  end)
  D.total = K.label(f, "GameFontHighlightSmall", 92, -139, "", 210, "EGMBrowseOfferTotal")
  D.hint = K.label(f, "GameFontNormalSmall", 24, -160, "", 282, "EGMBrowseOfferHint")
  D.hint:SetHeight(28); D.hint:SetTextColor(1, 0.5, 0.25)
  D.err = K.label(f, "GameFontHighlightSmall", 24, -192, "", 282, "EGMBrowseOfferError")
  D.err:SetHeight(14)
  D.send = K.button("EGMBrowseOfferSendBtn", f, 110, "Send Offer", { title = "Send Offer",
    help = "The buyer accepts or declines. When they accept, this amount is reserved for you at your price and you deliver it by C.O.D." }, function() P.sendOffer() end)
  D.send:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 20)
  D.cancel = CreateFrame("Button", "EGMBrowseOfferCancelBtn", f, "UIPanelButtonTemplate")
  D.cancel:SetWidth(110); D.cancel:SetHeight(22)
  D.cancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 20)
  D.cancel:SetText("Cancel")
  D.cancel:SetScript("OnClick", function() closeOffer() end)
  f:Hide()
end
closeOffer = function()
  OFFER.open = false
  if D.frame then D.frame:Hide() end
end
local function setNote(text) B.note = text and (K.RED .. text .. "|r") or nil end

-- price = the order's, quantity = the open amount (or the bag count when lower and > 0)
function P.openOffer()
  local e = not B.lid and selectedEntry() or nil
  if not e then return nil, "Select an order first." end
  local why = offerBlock(e)
  if not why and e.offer and e.offer.state == "pending" then why = "You already have an offer on this order." end
  if why then setNote(why); updateBar(); return nil, why end
  buildOffer()
  local qty = e.open
  if not e.craft and e.bags > 0 and e.bags < qty then qty = e.bags end
  OFFER.open, OFFER.oid, OFFER.price, OFFER.qty, OFFER.err, OFFER.hint = true, e.oid, e.price, qty, "", ""
  OFFER.claim = e.craft
  if e.mats then
    local r = EGM.Recipes.get(e.item)
    OFFER.hint = r and ("The buyer sends per craft: " .. A.matsText(r.mats)) or EGM.Orders.NEED_RECIPE
  end
  B.note = nil
  if D.frame then D.frame:Show() end
  OFFER.open = true
  syncOffer()
  updateBar()
  return true
end
function P.sendOffer()
  if not OFFER.open then return nil, "No offer is open." end
  local e = offerEntry()
  local bid, err
  if not e then err = "Unknown order."
  else
    local mats, made = nil, nil
    if e.mats then
      local r = EGM.Recipes and EGM.Recipes.get(e.item)
      if r then mats, made = r.mats, r.made end
    end
    bid, err = EGM.Orders.makeOffer(e.oid, OFFER.price, OFFER.qty, mats, made)
  end
  if not bid then
    err = tostring(err or "Could not send the offer.")
    OFFER.err = err
    setNote(err)
    updateOffer(); updateBar()
    return nil, err
  end
  closeOffer()
  B.note = nil
  update()
  return bid
end
function P.withdrawOffer()
  local e = not B.lid and selectedEntry() or nil
  local of = e and myOfferOn(e.order)
  if not of or of.state ~= "pending" then return nil, "You have no pending offer on this order." end
  local ok, err = EGM.Orders.withdrawOffer(of.bid)
  if not ok then setNote(tostring(err)); updateBar(); return nil, err end
  B.note = nil
  update()
  return true
end

-- for other tabs and tests ---------------------------------------------------------------------------------------------------
function P.refresh() update() end
function P.payClick(d) A.pay(d, update) end
function P.selectOrder(oid)
  local o = EGM.Orders.get(oid)
  if not o then return nil end
  if isIncoming() then B.filter.view = "all" end
  fresh()
  take(orderEntry(o), true)
  update()
  return true
end
function P.selectListing(lid)
  local l = EGM.Listings.get(lid)
  if not l then return nil end
  if isIncoming() then B.filter.view = "all" end
  take(saleEntry(l))
  update()
  return true
end
function P.getSelectedOid() return B.oid end
function P.getSelectedLid() return B.lid end
function P.getVisibleOrders() return B.orders end
function P.getVisibleIncoming() local o = {}; for i = 1, table.getn(B.mails) do o[i] = B.mails[i].mail end return o end
function P.selectIncoming(index) B.incoming = index; update() end
function P.setFilter(field, value)
  if B.filter[field] == nil then return end
  if field == "view" then setView(value) return end
  B.filter[field] = value
  update()
end
function P.setSort(key, ascending)
  B.list.sortKey = key
  B.list.asc = ascending ~= false
  update()
end
function P.setDeliverQuantity(q) setQty(q); if B.frame then updateBar() end end
function P.cancelOffer() closeOffer() end
function P.setOfferPrice(c)
  if not OFFER.open then return nil end
  OFFER.price, OFFER.err = math.max(0, math.floor(tonumber(c) or 0)), ""
  syncOffer()
  return true
end
function P.setOfferQty(n)
  if not OFFER.open then return nil end
  OFFER.qty, OFFER.err = math.max(0, math.floor(tonumber(n) or 0)), ""
  syncOffer()
  return true
end
function P.getOfferState() return { open = OFFER.open, oid = OFFER.oid, price = OFFER.price, qty = OFFER.qty, claim = OFFER.claim, hint = OFFER.hint, err = OFFER.err } end
function P.getStatusText() return B.status or "" end
function P.getTradeLines(oid)
  local o, out = EGM.Orders.get(oid), {}
  if not o then return out end
  fresh()
  local tl = tradeLines(orderEntry(o))
  for i = 1, table.getn(tl) do table.insert(out, tl[i][1]) end
  return out
end
P.widgets, P.state = W, B

EGM.UI.registerTab(1, P.build, update, "Browse")
