-- EGM tab 1: Browse, the whole guild market: buy orders, items for sale, crafting requests (own ones greyed out), and the
-- incoming C.O.D. mails. Laid out in Blizzard AuctionFrame "Browse" coordinates: kinds on the left, filters on top, sortable
-- list, the actions for the selected row left of Close. Deliver and Buy never share a spot; no double click acts.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local A = EGM.UI.A
local P = {}                 -- public API
EGM.UI.Browse = P

local ROWS, ROW_H = 13, 17   -- under the list: the detail panel of the selected row, then the status line
local TALLER = 34            -- Browse makes the window this much taller (frame.lua): two more rows
local B = {
  frame = nil, w = {}, list = nil,
  filter = { item = "", buyer = "", onlineOnly = false, deliverableOnly = false, hideOwn = false, view = "all", cat = nil, sub = nil },
  cats = { list = {}, open = {}, top = 0 }, -- AH categories in the left column: counted rows, expanded ones, scroll offset
  oid = nil, lid = nil,      -- the selected order or listing
  pinned = nil,              -- opened from another tab: stays selected even when the filter hides it
  incoming = nil,            -- selected mail (inbox index)
  qty = 0, orders = {}, mails = {}, note = nil, status = "",
  sorts = {},
}
local W = B.w
local VIEWS = { { "all", "All" }, { "buy", "Sell to Orders" }, { "sale", "For Sale" }, { "bank", "Guild Bank" }, { "craft", "Crafting" }, { "incoming", "Incoming C.O.D." } }
-- Unit Price is wider than the rest: a guild bank row adds the rank discount ("-15%") after the price
local COLS = { { "kind", "Type", 56 }, { "name", "Item", 163 }, { "buyer", "Player", 80 }, { "online", "Status", 58 }, { "price", "Price Each", 100 },
  { "open", "Qty", 40 }, { "can", "Action", 68 }, { "exp", "Expires", 56 } }
-- the price column says whose side it is: in Sell to Orders and Crafting you get it, in For Sale and Guild Bank you pay it
local PRICE_HEAD = { buy = "You Get", craft = "You Get", sale = "You Pay", bank = "You Pay" }
local function priceHeads()
  local label = PRICE_HEAD[B.filter.view]
  if not label then return nil end
  local out = {}
  for i = 1, table.getn(COLS) do out[i] = { COLS[i][1], i == 5 and label or COLS[i][2], COLS[i][3] } end
  return out
end
-- Sell to Orders (user: "add the AH price % next to you get ... a total price for all 200"): every row is Wanted, so Type
-- goes; the price is set against the AH, Qty becomes Wanted, the total for all of them; Expires is in the row's tooltip
local BUY_COLS = { { "name", "Item", 171 }, { "buyer", "Player", 74 }, { "online", "Status", 50 }, { "price", "You Get", 84 },
  { "pct", "AH %", 40, "RIGHT" }, { "open", "Wanted", 46, "RIGHT" }, { "total", "Total", 74, "RIGHT" }, { "can", "Action", 82 } }
local BUY_TIP = {
  { "Item", "The item they want. Hover a row for the item's tooltip and the details. Hold Shift for guild market numbers." },
  { "Player", "Who wants it." },
  { "Status", "Online / Offline: whether that player is in game now. Bank = a guild bank character: it pays on its next run, logged in or not." },
  { "You Get", "What you are paid for each one you deliver." },
  { "AH %", "You Get set against the Auction House price (aux). Green: 90% or more, about what the AH pays. Grey: under 60%. Empty: no AH price known." },
  { "Wanted", "How many they still want." },
  { "Total", "What you get for all of them: You Get x Wanted." },
  { "Action", "Deliver n: you have n in your bags and can mail them now by C.O.D. You have 0: you carry none." },
}
-- what each column means (header tooltips)
local COL_TIP = {
  { "Type", "Wanted = a buy order (someone wants it). For Sale = a player sells it. Bank = the Guild Bank sells it at the AH median, with your rank's discount. Crafting = someone wants it made." },
  { "Item", "The item. Hover a row for the item's tooltip and the details. Hold Shift for guild market numbers." },
  { "Player", "Who wants it, or who sells it. Guild Bank = one of the bank characters; they all share one stock." },
  { "Status", "Online / Offline: whether that player is in game now. Bank = a guild bank character: it buys and sells on its next run, logged in or not." },
  { "Price Each", "The price per item. On Wanted rows it is what you get for each one you deliver; on For Sale rows what you pay. On Guild Bank rows it already includes your rank's discount (the green -%)." },
  { "Qty", "How many are still wanted, or still for sale." },
  { "Action", "What you can do with the row: Buy, Deliver (you have it in your bags) or Craft." },
  { "Expires", "Time left before the order or listing ends. The Guild Bank renews its listings before they run out." },
}
-- one color per type, so a glance tells them apart; a guild bank listing is a "sale" with its own tag
local KIND = { buy = { "Wanted", "|cffffd100" }, sale = { "For Sale", "|cffffffff" }, bank = { "Bank", "|cff20ff20" }, craft = { "Crafting", "|cff69ccf0" } }
local KIND_RANK = { buy = 1, sale = 2, bank = 3, craft = 4 }
local BANK_NAME = "Guild Bank"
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
-- the type tag of a row: a guild bank listing (it carries rank discounts) is "bank", else its kind
local function tag(e) return e.bank and "bank" or e.kind end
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
    if memo.blocked == nil then   -- once per refresh, not per listing
      memo.blocked = EGM.Budget and EGM.Budget.blocked() and true or false
      memo.left = EGM.Budget and EGM.Budget.available() or 0
    end
    if memo.blocked then return "blocked", K.GREY, 1 end
    local left = memo.left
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
  -- a guild bank character's order: it pays on its next run, logged in or not ("Online only" keeps it)
  if EGM.Bank and EGM.Bank.listed and EGM.Bank.listed(o.buyer) then e.bankBuyer, e.online = true, true end
  e.canText, e.canColor, e.canRank = can(e)
  return e
end
local function saleEntry(l)
  local name, tex, stack = meta(l)
  local e = { kind = "sale", id = l.lid, listing = l, lid = l.lid, item = l.item, name = name, tex = tex, stack = stack, buyer = l.seller, online = online(l.seller),
    price = EGM.Bank.priceFor(l, me()), open = l.avail, bags = bags(l.item), own = l.seller == me(), exp = num(l.exp, 0), created = l.created, deliverable = 0 }
  e.total = l.avail * e.price
  -- only a character named in the Guild Information counts as the bank (EGM.Bank.official)
  if EGM.Bank.official(l) then
    e.bank, e.bankPct, e.basePrice = true, EGM.Bank.pctFor(l, me()) or 0, l.price
    -- the bank serves orders on its next run, logged in or not: "Online only" keeps it
    e.online = true
  end
  e.canText, e.canColor, e.canRank = can(e)
  return e
end

-- the filter texts in lower case, made again only when they change
local low = { item = "", itemL = "", buyer = "", buyerL = "" }
local function passes(name, player, isOnline)
  local f = B.filter
  if f.item ~= low.item then low.item, low.itemL = f.item, string.lower(f.item) end
  if f.buyer ~= low.buyer then low.buyer, low.buyerL = f.buyer, string.lower(f.buyer) end
  if f.item ~= "" and not string.find(string.lower(name or ""), low.itemL, 1, true) then return false end
  if f.buyer ~= "" and not string.find(string.lower(player or ""), low.buyerL, 1, true) then return false end
  if f.onlineOnly and not isOnline then return false end
  return true
end
local function keep(e)
  local f = B.filter
  if f.view == "bank" then
    if not e.bank then return false end
  elseif f.view ~= "all" and f.view ~= e.kind then return false end
  -- "Guild Bank" in the Player field finds the bank's listings too
  if not passes(e.name, e.buyer, e.online) and not (e.bank and passes(e.name, BANK_NAME, e.online)) then return false end
  if f.hideOwn and e.own then return false end
  -- something for this char to do: deliver, craft or buy
  if f.deliverableOnly and e.canRank < 10 then return false end
  return true
end
-- AH categories ----------------------------------------------------------------------------------------------------------
-- the Auction House order; other types follow alphabetically, items the client does not know yet go to "Other"
local CAT_ORDER = { "Weapon", "Armor", "Container", "Consumable", "Trade Goods", "Projectile", "Quiver", "Recipe", "Reagent", "Miscellaneous", "Quest" }
local CAT_RANK = {}
for i = 1, table.getn(CAT_ORDER) do CAT_RANK[CAT_ORDER[i]] = i end
local OTHER = "Other"
local function catOf(e)
  if e.cat == nil then
    local t, st = EGM.Util.itemClass(e.item)
    e.cat, e.sub = t or OTHER, st or false
  end
  return e.cat, e.sub
end
local function inCategory(e)
  local f = B.filter
  if not f.cat then return true end
  local c, s = catOf(e)
  if c ~= f.cat then return false end
  return not f.sub or s == f.sub
end
-- rows for the category list from the entries the other filters keep: { key, text, level, n }
local function countCats(pool)
  local tops, subs = {}, {}
  for i = 1, table.getn(pool) do
    local c, s = catOf(pool[i])
    tops[c] = (tops[c] or 0) + 1
    if s then subs[c] = subs[c] or {}; subs[c][s] = (subs[c][s] or 0) + 1 end
  end
  local names = {}
  for c in pairs(tops) do table.insert(names, c) end
  table.sort(names, function(a, b)
    local ra, rb = CAT_RANK[a] or (a == OTHER and 999 or 100), CAT_RANK[b] or (b == OTHER and 999 or 100)
    if ra ~= rb then return ra < rb end
    return a < b
  end)
  local rows = { { key = "", text = "All categories", level = 0, n = table.getn(pool) } }
  for i = 1, table.getn(names) do
    local c = names[i]
    table.insert(rows, { key = c, cat = c, text = c, level = 0, n = tops[c], hasSubs = subs[c] ~= nil })
    if B.cats.open[c] and subs[c] then
      local sn = {}
      for s in pairs(subs[c]) do table.insert(sn, s) end
      table.sort(sn)
      for j = 1, table.getn(sn) do table.insert(rows, { key = c .. "\1" .. sn[j], cat = c, sub = sn[j], text = sn[j], level = 1, n = subs[c][sn[j]] }) end
    end
  end
  return rows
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
  local v = B.filter.view
  if EGM.Listings and (v == "all" or v == "sale" or v == "bank") then
    local ls = EGM.Listings.list()
    for i = 1, table.getn(ls) do
      if ls[i].state == "open" then
        local e = saleEntry(ls[i])
        if keep(e) then table.insert(out, e) end
      end
    end
  end
  -- the category counts come from what the other filters keep; then the chosen category narrows the list
  B.cats.list = countCats(out)
  local shown = {}
  for i = 1, table.getn(out) do if inCategory(out[i]) then table.insert(shown, out[i]) end end
  out = shown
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
  if e.bank then
    table.insert(lines, { who, BANK_NAME .. " (" .. e.buyer .. (e.own and ", you" or "") .. ")", 0.2, 1, 0.2 })
  else
    table.insert(lines, { who, e.buyer .. (e.own and " (you)" or e.online and " (online)" or " (offline)"), e.online and 0.2 or 0.7, e.online and 1 or 0.7, e.online and 0.2 or 0.7 })
  end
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
    or (e.bank and "Buy reserves it for you at your rank's price; the guild bank sends it by C.O.D. on its next run.")
    or (e.kind == "sale" and "Buy reserves it for you; the seller delivers by C.O.D.")
    or (e.kind == "craft" and "Claim it when you know the recipe, or deliver the finished item.")
    or "Deliver from your bags at a mailbox, or offer another price."
  K.itemTip(row, e.item, e.name, { title = (KIND[tag(e)][1]) .. "  " .. K.short(e.id), help = help, lines = lines,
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
  if e.bank or e.bankBuyer then return K.GREEN .. "Bank|r" end
  if e.online then return K.GREEN .. "Online|r" end
  return "|cff888888Offline|r"
end
local function nameCell(e)
  local s = K.item(e.item, e.name)
  if e.mats then s = s .. " |cffffb03f+M|r" end
  return s
end
-- the row's price as a share of the AH price (aux, looked up once per item and refresh); nil without an AH price
local function ahPct(e)
  if not (e and e.item and e.price) then return nil end
  memo.ah = memo.ah or {}
  local v = memo.ah[e.item]
  if v == nil then
    local r = EGM.Util.ahLookup and EGM.Util.ahLookup(e.item)
    v = r and tonumber(r.price) or false
    memo.ah[e.item] = v
  end
  if not v or v <= 0 then return nil end
  return math.floor(e.price * 100 / v + 0.5)
end
-- Sell to Orders: Item | Player | Status | You Get | AH % | Wanted | Total | Action (BUY_COLS)
local function fillBuy(e, cells)
  local g = e.own and K.GREY or ""
  local close = e.own and "|r" or ""
  cells[1]:SetText(e.own and (K.GREY .. e.name .. (e.mats and " +M" or "") .. "|r") or nameCell(e))
  cells[2]:SetText(g .. e.buyer .. close)
  cells[3]:SetText(statusCell(e))
  cells[4]:SetText(e.own and (K.GREY .. mp(e.price) .. "|r") or K.cell(e.price))
  local pct = ahPct(e)
  local pc = (not pct and "") or (e.own and K.GREY) or (pct >= 90 and K.GREEN) or (pct >= 60 and K.WHITE) or K.GREY
  cells[5]:SetText(pct and (pc .. pct .. "%|r") or "")
  cells[6]:SetText(g .. e.open .. close)
  cells[7]:SetText(e.own and (K.GREY .. mp(e.price * e.open) .. "|r") or K.cell(e.price * e.open))
  if e.own then cells[8]:SetText(K.GREY .. "yours|r")
  elseif e.canText == "-" then cells[8]:SetText(K.GREY .. "You have " .. (e.bags or 0) .. "|r")
  else cells[8]:SetText(e.canColor .. e.canText .. "|r") end
end
local function fill(e, cells)
  if not e.mail and B.filter.view == "buy" then fillBuy(e, cells); return end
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
  local k = KIND[tag(e)]
  local g = e.own and K.GREY or ""
  local close = e.own and "|r" or ""
  cells[1]:SetText((e.own and K.GREY or k[2]) .. k[1] .. "|r")
  cells[2]:SetText(e.own and (K.GREY .. e.name .. (e.mats and " +M" or "") .. "|r") or nameCell(e))
  cells[3]:SetText(e.bank and ((e.own and K.GREY or K.GREEN) .. BANK_NAME .. "|r") or (g .. e.buyer .. close))
  cells[4]:SetText(statusCell(e))
  local price = e.own and (K.GREY .. mp(e.price) .. "|r") or K.cell(e.price)
  if e.bank and e.bankPct > 0 and not e.own then price = price .. " " .. K.GREEN .. "-" .. e.bankPct .. "%|r" end
  cells[5]:SetText(price)
  cells[6]:SetText(g .. e.open .. close)
  -- nothing to do stays empty: a column of dashes only hides the rows that matter
  cells[7]:SetText(e.canText == "-" and "" or (e.canColor .. e.canText .. "|r"))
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
local updatePanel -- the detail panel, built further down
local function updateBar()
  local inc = isIncoming()
  local e = not inc and selectedEntry() or nil
  local sale = e and e.kind == "sale"
  -- incoming C.O.D.
  K.showBtn(W.pay, inc); K.showBtn(W.payAll, inc)
  K.showBtn(W.deliver, not inc); K.showBtn(W.buy, not inc); K.showBtn(W.offer, not inc)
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
    updatePanel(nil, false, true)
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
  -- quantity (the panel shows it)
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
    elseif e.bank then
      s = "Press Buy: the " .. BANK_NAME .. " mails " .. B.qty .. " x " .. e.name .. " to you by C.O.D. on its next run (within about 30 minutes)."
    else s = "Press Buy: " .. e.buyer .. " mails " .. B.qty .. " x " .. e.name .. " to you by C.O.D. You pay at a mailbox when it arrives." end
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
  updatePanel(e, sale, false)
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

-- Counts and "new" on the view buttons (user: "All of them should alert when new stuff has been added to the lists add a glow
-- over them ... It should be clear to them we are buying stuff!"). Entries fall in four groups: buy, craft, sale (members) and
-- bank (the bank's listings). Each group remembers per character the newest entry seen (EGM_CharDB ui.seenAt); entries of
-- others created after it are new. Opening a view marks its groups seen. Worked out once per update, not per frame.
local VIEW_GROUPS = { all = { "buy", "craft", "sale", "bank" }, buy = { "buy" }, craft = { "craft" }, sale = { "sale", "bank" }, bank = { "bank" } }
local function viewInfo(markOpen)   -- markOpen: Browse is on screen, so the open view counts as seen
  local g = { buy = {}, craft = {}, sale = {}, bank = {} }   -- per group: count, and the created times of others' entries
  local count = { buy = 0, craft = 0, sale = 0, bank = 0 }
  local newest = {}
  local bankBuying = 0
  local function add(grp, created, own)
    count[grp] = count[grp] + 1
    if not own and created then
      table.insert(g[grp], created)
      if not newest[grp] or created > newest[grp] then newest[grp] = created end
    end
  end
  local list = EGM.Orders and EGM.Orders.list() or {}
  for i = 1, table.getn(list) do
    local o = list[i]
    if o.state == "open" and num(o.open, 0) > 0 and EGM.Orders.visibleTo(o, me()) then
      add(o.craft and "craft" or "buy", o.created, o.buyer == me())
      if not o.craft and o.buyer ~= me() and EGM.Bank and EGM.Bank.listed and EGM.Bank.listed(o.buyer) then bankBuying = bankBuying + 1 end
    end
  end
  local ls = EGM.Listings and EGM.Listings.list() or {}
  for i = 1, table.getn(ls) do
    local l = ls[i]
    if l.state == "open" and num(l.avail, 0) > 0 then add(EGM.Bank.official(l) and "bank" or "sale", l.created, l.seller == me()) end
  end
  -- what was seen: the first time a group is met, everything up to now counts as seen
  local c = EGM.DB and EGM.DB.char
  local seen = {}
  if c then c.ui = c.ui or {}; c.ui.seenAt = c.ui.seenAt or {}; seen = c.ui.seenAt end
  for grp in pairs(count) do
    if not seen[grp] then seen[grp] = math.max(newest[grp] or 0, time()) end
  end
  local open = markOpen and VIEW_GROUPS[B.filter.view]
  if open then for i = 1, table.getn(open) do local grp = open[i]; if newest[grp] and newest[grp] > seen[grp] then seen[grp] = newest[grp] end end end
  local fresh_ = {}
  for grp, times in pairs(g) do
    local n = 0
    for i = 1, table.getn(times) do if times[i] > seen[grp] then n = n + 1 end end
    fresh_[grp] = n
  end
  local out = { bankBuying = bankBuying }
  for v, grps in pairs(VIEW_GROUPS) do
    local n, nn = 0, 0
    for i = 1, table.getn(grps) do n = n + count[grps[i]]; nn = nn + fresh_[grps[i]] end
    out[v] = { n = n, new = nn }
  end
  return out
end

-- the glow over a view button (K.glow): new entries pulse, the bank buying glows steady
local function setGlow(b, mode) K.glow(b, mode, 2) end
-- a coin on Sell to Orders while the guild bank buys
local function setCoin(b, on)
  if not b._coin then
    local t = b:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t:SetWidth(14); t:SetHeight(14)
    t:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    b._coin = t
  end
  if on then b._coin:Show() else b._coin:Hide() end
end
-- the same alert for the Browse tab and the minimap button (frame.lua, minimap.lua): new entries in all views, bank buy
-- orders. Kept up to date while the window is closed too: worked out once a second at most after the market changed.
local alerts = { new = 0, bank = 0 }
function P.alerts() return alerts end
function P.setAlerts(info)
  local nw, bk = info.all and info.all.new or 0, info.bankBuying or 0
  if nw == alerts.new and bk == alerts.bank then return end
  alerts = { new = nw, bank = bk }
  EGM.Fire("ALERTS", alerts)
end
local recalc = function()
  if not (EGM.DB and EGM.DB.char and EGM.Orders and EGM.Bank) then return end
  P.setAlerts(viewInfo(B.frame and B.frame:IsVisible() and true or false))
end
local recalcSoon = EGM.Soon and EGM.Soon(recalc, 1) or recalc
EGM.On("STATE", recalcSoon); EGM.On("ROSTER", recalcSoon)

update = function()
  if not (B.frame and W.reset) then return end -- still being built
  local inc = isIncoming()
  local n = 0
  do
    local l = EGM.Mail and EGM.Mail.incoming and EGM.Mail.incoming() or {}
    for i = 1, table.getn(l) do if l[i].hasItem ~= false then n = n + 1 end end
  end
  local info = viewInfo(B.frame:IsVisible())
  P.setAlerts(info)
  B.viewInfo = info
  for i = 1, table.getn(VIEWS) do
    local b, v = W.views[i], VIEWS[i][1]
    K.markFilter(b, B.filter.view == v)
    if v == "incoming" then
      b._label:SetText("Incoming C.O.D. (" .. n .. ")")
      setGlow(b, n > 0 and B.filter.view ~= v and "steady" or nil)
    else
      local x = info[v]
      local bank = v == "buy" and info.bankBuying > 0
      b._label:SetText((v == "bank" and BANK_NAME or VIEWS[i][2]) .. " (" .. x.n .. ")" .. (x.new > 0 and (" |cff20ff20+" .. x.new .. "|r") or ""))
      setGlow(b, (x.new > 0 and "pulse") or (bank and "steady") or nil)
      if v == "buy" then setCoin(b, bank) end
    end
  end
  W.online.sync(); W.only.sync(); W.own.sync()
  B.orders = collect()
  B.mails = collectMails()
  if W.cats then
    if inc then W.cats:Hide() else W.cats:Show(); W.cats.fill() end
  end
  if inc then
    if not selectedMail() then B.incoming = B.mails[1] and B.mails[1].id or nil end
    B.list.setLayout(nil)
    B.list.setHeads({ { nil, "Status" }, { nil, "Item" }, { nil, "From" }, { nil, "Online" }, { nil, "C.O.D." }, { nil, "Qty" }, { nil, "You can" }, { nil, "Order" } })
    B.list.sel = B.incoming
    local keepKey = B.list.sortKey
    B.list.sortKey = nil
    B.list.setData(B.mails)
    B.list.sortKey = keepKey
    B.list.empty:SetText("")
  else
    keepSelection()
    if B.filter.view == "buy" then B.list.setLayout(BUY_COLS, 1); B.list.setHeads(BUY_COLS)
    else B.list.setLayout(nil); B.list.setHeads(priceHeads()) end
    B.list.sel = B.lid or B.oid
    B.list.setData(B.orders)
    local any = B.filter.item ~= "" or B.filter.buyer ~= "" or B.filter.onlineOnly or B.filter.deliverableOnly or B.filter.hideOwn or B.filter.cat
    B.list.empty:SetText(table.getn(B.orders) == 0 and (K.GREY .. (any and "Nothing matches your filters. Reset shows everything."
      or B.filter.view == "bank" and "The guild bank has nothing listed right now. The bank character lists stock with /egm bank list."
      or "Nothing here right now.") .. "|r") or "")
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
  -- typing a word repaints once, 0.15 s after the last letter starts a burst
  local typed = EGM.Soon and EGM.Soon(function() update() end, 0.15) or function() update() end
  W.item = K.box("EGMFrameBrowseFilterItem", f, 180, 84, -56, false, function() B.filter.item = W.item:GetText() or ""; typed() end)
  K.label(f, "GameFontHighlightSmall", 280, -41, "Player")
  W.buyer = K.box("EGMFrameBrowseFilterBuyer", f, 140, 284, -56, false, function() B.filter.buyer = W.buyer:GetText() or ""; typed() end)
  -- the checkboxes stand in the top bar again: the left column holds the categories
  local function toggle(key) return function() return B.filter[key] end, function(v) B.filter[key] = v; update() end end
  local g, s = toggle("onlineOnly")
  W.online = K.check("EGMFrameBrowseCheckOnline", f, "Online only", 440, -40, g, s, { title = "Online only",
    help = "Entries whose player is online now. The guild bank always counts: it serves orders on its next run." })
  g, s = toggle("hideOwn")
  W.own = K.check("EGMFrameBrowseCheckHideOwn", f, "Hide own", 440, -58, g, s, { title = "Hide own", help = "Hides your own orders and listings." })
  g, s = toggle("deliverableOnly")
  W.only = K.check("EGMFrameBrowseCheckDeliverable", f, "Only what I can do", 536, -40, g, s, { title = "Only what I can do",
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
    fl.cat, fl.sub, B.cats.top = nil, nil, 0
    W.item:SetText(""); W.buyer:SetText("")
    B.list.sortKey = nil
    setView("all")
  end)
end

local VIEW_TIP = { all = "Everything on the guild market: buy orders, items for sale and crafting requests.", buy = "Sell to guild members: what they want to buy. Deliver it by C.O.D. and get the price shown, or offer another price.",
  sale = "What guild members sell, the guild bank included. Buy reserves it for you.",
  bank = "What the guild bank sells, at the price of your guild rank (a discount off the AH median). It sends your order by C.O.D. on its next run.",
  craft = "What guild members want crafted. Claim it when you know the recipe, or deliver the finished item.",
  incoming = "C.O.D. mails in your mailbox that belong to your orders, checked against them." }
local function buildLeft(f)
  W.views = {}
  local prev
  for i = 1, table.getn(VIEWS) do
    local v, title = VIEWS[i][1], VIEWS[i][2]
    local b = EGM.UI.filterButton(f, "EGMFrameBrowseView" .. i, title, prev, prev and 0 or 23, prev and -2 or -105, function() setView(v) end)
    b:SetScript("OnEnter", function()
      local x, lines = B.viewInfo and B.viewInfo[v], {}
      if x and x.new > 0 then table.insert(lines, { x.new .. " new since you last looked. Open it to see them.", 0.13, 1, 0.13 }) end
      if v == "buy" and B.viewInfo and B.viewInfo.bankBuying > 0 then
        table.insert(lines, { "The guild bank is buying: " .. B.viewInfo.bankBuying .. " order" .. (B.viewInfo.bankBuying == 1 and "" or "s") ..
          ". Deliver by C.O.D. and get paid.", 1, 0.82, 0 })
      end
      K.tip(b, "ANCHOR_RIGHT", { title = title, help = VIEW_TIP[v], lines = lines })
    end)
    b:SetScript("OnLeave", K.hideTip)
    W.views[i] = b
    prev = b
  end
  -- AH categories under the views, each with the number of entries in it; a click on a category opens its sub-categories
  local CROWS, CH = 10, 16 -- two more than fit before the window grew (TALLER)
  K.caption("EGMBrowseCatCaption", f, "Categories", 101, -242)
  local c = CreateFrame("Frame", "EGMFrameBrowseCats", f)
  c:SetPoint("TOPLEFT", f, "TOPLEFT", 23, -258)
  c:SetWidth(156); c:SetHeight(CROWS * CH)
  c:EnableMouseWheel(true)
  W.cats = c
  local rows = {}
  local function pick(r)
    local fl = B.filter
    if not r.cat then fl.cat, fl.sub = nil, nil
    elseif r.sub then fl.cat, fl.sub = r.cat, r.sub
    elseif fl.cat == r.cat and not fl.sub and r.hasSubs then B.cats.open[r.cat] = not B.cats.open[r.cat]
    else fl.cat, fl.sub = r.cat, nil; if r.hasSubs then B.cats.open[r.cat] = true end end
    if B.list then B.list.top() end
    update()
  end
  c.fill = function()
    local list = B.cats.list
    local maxTop = math.max(0, table.getn(list) - CROWS)
    if B.cats.top > maxTop then B.cats.top = maxTop end
    for i = 1, CROWS do
      local b, r = rows[i], list[B.cats.top + i]
      b._row = r
      if r then
        local on = (r.cat == B.filter.cat and r.sub == B.filter.sub) or (not r.cat and not B.filter.cat)
        local mark = r.hasSubs and (B.cats.open[r.cat] and "- " or "+ ") or "  "
        local text = (r.level > 0 and "      " or mark) .. r.text .. " |cff9d9d9d(" .. r.n .. ")|r"
        b._label:SetText(text)
        if on then b._label:SetTextColor(1, 1, 1); b._sel:Show()
        elseif r.level > 0 then b._label:SetTextColor(0.85, 0.85, 0.85); b._sel:Hide()
        else b._label:SetTextColor(1, 0.82, 0); b._sel:Hide() end
        b:Show()
      else b:Hide() end
    end
  end
  for i = 1, CROWS do
    local b = CreateFrame("Button", "EGMFrameBrowseCat" .. i, c)
    b:SetWidth(156); b:SetHeight(CH)
    b:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -(i - 1) * CH)
    local sel = b:CreateTexture(nil, "ARTWORK")
    sel:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    if sel.SetBlendMode then sel:SetBlendMode("ADD") end
    sel:SetVertexColor(1.0, 0.82, 0.0, 0.45)
    sel:SetAllPoints(b)
    sel:Hide()
    b._sel = sel
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    hl:SetAllPoints(b)
    local lbl = b:CreateFontString("EGMFrameBrowseCat" .. i .. "Text", "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("LEFT", b, "LEFT", 6, 0)
    lbl:SetWidth(146); lbl:SetJustifyH("LEFT")
    b._label = lbl
    b:SetScript("OnClick", function() if this._row then pick(this._row) end end)
    b:SetScript("OnEnter", function() K.tip(this, "ANCHOR_RIGHT", { title = "Categories",
      help = "Shows only items of this Auction House category; the number is how many entries are in it. A category with + opens its sub-categories. Scroll with the mouse wheel. Items your client has never seen are under Other until you see them once." }) end)
    b:SetScript("OnLeave", K.hideTip)
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function() c:GetScript("OnMouseWheel")() end)
    rows[i] = b
  end
  c:SetScript("OnMouseWheel", function()
    local d = (arg1 or 0) > 0 and -1 or 1
    B.cats.top = math.max(0, B.cats.top + d * 3)
    c.fill()
  end)
end

local function buildList(f)
  B.list = K.list({ name = "EGMFrameBrowse", parent = f, x = 190, headY = -82, rowY = -106, cols = COLS, rows = ROWS, rowH = ROW_H, scrollRight = 789, iconCol = 2,
    key = function(e) return e.id end,
    sort = { kind = function(e) return KIND_RANK[tag(e)] or 0 end, name = function(e) return string.lower(e.name or "") end,
      buyer = function(e) return string.lower(e.buyer or "") end, online = function(e) return e.online and 1 or 0 end,
      price = function(e) return e.price end, open = function(e) return e.open end, can = function(e) return e.canRank or 0 end, exp = function(e) return e.exp or 0 end,
      pct = function(e) return ahPct(e) or -1 end, total = function(e) return (e.price or 0) * (e.open or 0) end },
    desc = { online = true, price = true, open = true, can = true, pct = true, total = true },
    fill = fill,
    onSelect = function(id, e)
      if e and e.mail then B.incoming = id; B.note = nil
      elseif e then take(e) end
      update()
    end,
    tip = rowTip })
end

-- detail panel (15 Dec 2026, user: "a better layout in terms of choosing how many of an item we want to buy ... all the data
-- easy to see ... hover over tooltips explaining everything"): the selected row's item, how many, and the price worked out
-- line by line. Every part explains itself on hover.
-- square in the list box (187..814, bottom -444): 3 px in on both sides like the list above, 3 px under the last row
local PX, PY, PW, PH = 190, -296 - TALLER, 621, 82
-- an invisible hover area over a text: font strings take no mouse. spec() is built at hover time (the data changes).
local P_ = {}  -- the panel's widgets
local function hot(name, parent, region, spec)
  local h = CreateFrame("Frame", name, parent)
  h:SetAllPoints(region)
  h:EnableMouse(true)
  h:SetScript("OnEnter", function()
    if parent == P_.frame and isIncoming() then return end -- the panel shows no row then
    local s = spec()
    if s then K.tip(h, "ANCHOR_TOP", s) end
  end)
  h:SetScript("OnLeave", K.hideTip)
  return h
end
local function text(p, font, x, y, w, justify)
  local fs = p:CreateFontString(nil, "OVERLAY", font)
  fs:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
  fs:SetWidth(w); fs:SetHeight(14); fs:SetJustifyH(justify or "LEFT")
  return fs
end
local function myRank()
  local _, name = nil, nil
  if GetGuildInfo then _, name = GetGuildInfo("player") end
  return (name and name ~= "") and name or "your rank"
end
-- the listing's discount per rank, as tooltip lines (yours marked)
local function discLines(l)
  local out = {}
  if not (l and l.disc) then return out end
  local names = EGM.Roster and EGM.Roster.rankNames and EGM.Roster.rankNames() or {}
  local mine = EGM.Roster and EGM.Roster.rankIndex and EGM.Roster.rankIndex(me())
  for r = 0, 9 do
    local n = names[r]
    if n or l.disc[r] then
      local p = l.disc[r] or 0
      local left = (n or ("Rank " .. r)) .. (r == mine and "  (you)" or "")
      table.insert(out, { left, p > 0 and (p .. "% off") or "full price", p > 0 and 0.13 or 0.6, p > 0 and 1 or 0.6, p > 0 and 0.13 or 0.6 })
    end
  end
  return out
end
local function quick(name, p, w, label, x, tip, amount)
  local b = K.button(name, p, w, label, tip, function()
    local e = selectedEntry()
    local n = amount(e)
    if n then setQty(math.min(n, B.maxQty or 0)); updateBar() end
  end)
  b:SetHeight(18)
  b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -54)
  return b
end
local function buildPanel(f)
  local p = K.inset("EGMFrameBrowsePanel", f, PX, PY, PW, PH)
  P_.frame = p
  -- empty state
  P_.hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  P_.hint:SetPoint("CENTER", p, "CENTER", 0, 0); P_.hint:SetWidth(PW - 40)
  -- item: icon, name, stock, time left, where the price comes from
  local ib = CreateFrame("Button", "EGMFrameBrowsePanelIcon", p)
  ib:SetWidth(40); ib:SetHeight(40)
  ib:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -12)
  P_.icon = ib:CreateTexture(nil, "ARTWORK"); P_.icon:SetAllPoints(ib)
  P_.count = ib:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  P_.count:SetPoint("BOTTOMRIGHT", ib, "BOTTOMRIGHT", -2, 2)
  ib:SetScript("OnEnter", function()
    local e = selectedEntry()
    if e then K.itemTip(ib, e.item, e.name, { title = "This item", help = "Hold Shift for what the guild market knows about it.",
      stats = function(add) EGM.UI.statLines("browse", e.item, add, e) end, statHint = true }) end
  end)
  ib:SetScript("OnLeave", K.hideTip)
  P_.iconBtn = ib
  P_.name = text(p, "GameFontNormalLarge", 60, -10, 200)
  P_.sub1 = text(p, "GameFontHighlightSmall", 60, -30, 200)
  P_.sub2 = text(p, "GameFontHighlightSmall", 60, -44, 200)
  P_.sub3 = text(p, "GameFontDisableSmall", 60, -58, 200)
  hot("EGMFrameBrowsePanelName", p, P_.name, function()
    local e = selectedEntry()
    return e and { title = e.name, help = "The item of the row you selected. Hover the icon for its full tooltip." }
  end)
  hot("EGMFrameBrowsePanelSub1", p, P_.sub1, function()
    local e = selectedEntry()
    if not e then return nil end
    if e.bank then return { title = "In stock", help = "How many the Guild Bank has for sale right now: all its characters share one stock. " ..
      "It updates every 30 minutes, and items others have just bought are already taken off." } end
    if e.kind == "sale" then return { title = "For sale", help = e.buyer .. " sells this many. Buying reserves them for you." } end
    return { title = "Wanted", help = e.buyer .. " still wants this many." }
  end)
  hot("EGMFrameBrowsePanelSub2", p, P_.sub2, function()
    local e = selectedEntry()
    if not e then return nil end
    return { title = "Time left", help = e.bank and "How long this Guild Bank listing runs. The bank renews its listings before they end, so they never lapse."
      or "When this ends. After that it can no longer be bought or delivered." }
  end)
  hot("EGMFrameBrowsePanelSub3", p, P_.sub3, function()
    local e = selectedEntry()
    if not e then return nil end
    if e.bank then return { title = "How the Guild Bank prices", help = "Every Guild Bank item costs its Auction House median: the middle price " ..
      "of the last 30 days of guild AH scans. Guild ranks get a discount on that.", lines = discLines(e.listing) } end
    if e.kind == "sale" then return { title = "Delivery", help = "You pay when the C.O.D. mail arrives, at a mailbox. Nothing is taken now." } end
    return { title = "You have", help = "How many of this item are in your bags right now: that is what you can deliver." }
  end)
  -- quantity: - [box] +, then quick amounts
  P_.qtyTitle = text(p, "GameFontNormalSmall", 278, -10, 150)
  hot("EGMFrameBrowsePanelQtyTitle", p, P_.qtyTitle, function()
    return { title = "How many", help = "Choose how many with the box, - and +, or the quick buttons below. The total on the right follows." }
  end)
  local function step(d)
    readQty()
    if IsShiftKeyDown and IsShiftKeyDown() then d = d * 5 end
    setQty(math.max(1, math.min(B.qty + d, B.maxQty or 0))); updateBar()
  end
  W.minus = K.button("EGMFrameBrowseMinusBtn", p, 24, "-", { title = "One less", help = "Shift-click: 5 less." }, function() step(-1) end)
  W.minus:SetPoint("TOPLEFT", p, "TOPLEFT", 276, -27)
  W.qty = CreateFrame("EditBox", "EGMFrameBrowseDeliverQty", p, "InputBoxTemplate")
  W.qty:SetWidth(52); W.qty:SetHeight(20)
  -- placed on the panel itself, not on another widget: a box whose place is not known at its first SetText shows its text
  -- one character too far left from then on (seen in the client 2026-11-29: the field looked empty)
  W.qty:SetPoint("TOPLEFT", p, "TOPLEFT", 310, -28)
  W.qty:SetAutoFocus(false); W.qty:SetNumeric(true); W.qty:SetJustifyH("CENTER")
  W.qty:SetScript("OnTextChanged", function()
    if W.qty._updating then return end
    B.qty = math.max(0, math.floor(tonumber(W.qty:GetText()) or 0))
    updateBar()
  end)
  -- clicking into the field selects the number, so typing "3" replaces the prefilled maximum instead of making "63"
  W.qty:SetScript("OnEditFocusGained", function() W.qty:HighlightText() end)
  W.qty:SetScript("OnEnterPressed", function() W.qty:ClearFocus() end)
  W.qty:SetScript("OnEscapePressed", function() W.qty:ClearFocus() end)
  W.qty:SetScript("OnEnter", function()
    K.tip(W.qty, "ANCHOR_TOP", { title = "Quantity", help = "Type how many. Clicking the box selects the number, so typing replaces it. " ..
      "Enter or Escape leaves the box." })
  end)
  W.qty:SetScript("OnLeave", K.hideTip)
  W.plus = K.button("EGMFrameBrowsePlusBtn", p, 24, "+", { title = "One more", help = "Shift-click: 5 more." }, function() step(1) end)
  W.plus:SetPoint("TOPLEFT", p, "TOPLEFT", 364, -27)
  P_.of = text(p, "GameFontHighlightSmall", 392, -31, 60)
  hot("EGMFrameBrowsePanelOf", p, P_.of, function()
    return { title = "Most you can take", help = "The highest amount for this row: all that is for sale, or all of it in your bags when you deliver." }
  end)
  W.q1 = quick("EGMFrameBrowseQ1Btn", p, 30, "1", 276, { title = "1", help = "Set the amount to 1." }, function() return 1 end)
  W.q5 = quick("EGMFrameBrowseQ5Btn", p, 30, "5", 308, { title = "5", help = "Set the amount to 5 (or the most there is)." }, function() return 5 end)
  W.qStack = quick("EGMFrameBrowseQStackBtn", p, 52, "Stack", 340, { title = "One stack", help = "One full stack of this item. " ..
    "Each C.O.D. mail carries one stack." }, function(e) return e and e.stack or 1 end)
  W.max = quick("EGMFrameBrowseMaxBtn", p, 46, "Max", 394, { title = "Max", help = "As many as are for sale, or as you can deliver from your bags." },
    function() return B.maxQty or 0 end)
  -- price, line by line: label left, amount right
  P_.lines = {}
  for i = 1, 3 do
    local l = text(p, "GameFontHighlightSmall", 452, -10 - (i - 1) * 15, 150)
    local v = text(p, "GameFontHighlightSmall", 452, -10 - (i - 1) * 15, 150, "RIGHT")
    local n = i
    hot("EGMFrameBrowsePanelLine" .. i, p, l, function() return P_.lineTip and P_.lineTip[n] end)
    P_.lines[i] = { l, v }
  end
  P_.rule = p:CreateTexture(nil, "ARTWORK")
  P_.rule:SetTexture("Interface\\Buttons\\WHITE8X8"); P_.rule:SetVertexColor(1, 0.82, 0, 0.35)
  P_.rule:SetHeight(1); P_.rule:SetWidth(150)
  P_.rule:SetPoint("TOPLEFT", p, "TOPLEFT", 452, -55)
  P_.totalL = text(p, "GameFontNormal", 452, -60, 150)
  P_.totalV = text(p, "GameFontNormal", 452, -60, 150, "RIGHT")
  hot("EGMFrameBrowsePanelTotal", p, P_.totalL, function() return P_.totalTip end)
end
local function setLine(i, label, value, tip)
  local l = P_.lines[i]
  l[1]:SetText(label or ""); l[2]:SetText(value or "")
  P_.lineTip[i] = label and tip or nil
end
-- fills the panel for the selected row (e), or the hint when there is none
updatePanel = function(e, sale, inc)
  if not P_.frame then return end
  P_.lineTip = {}
  local has = e and not inc
  local parts = { P_.iconBtn, P_.name, P_.sub1, P_.sub2, P_.sub3, P_.qtyTitle, P_.of, P_.rule, P_.totalL, P_.totalV }
  for i = 1, table.getn(parts) do if has then parts[i]:Show() else parts[i]:Hide() end end
  for i = 1, 3 do if has then P_.lines[i][1]:Show(); P_.lines[i][2]:Show() else P_.lines[i][1]:Hide(); P_.lines[i][2]:Hide() end end
  for _, b in ipairs({ W.minus, W.plus, W.q1, W.q5, W.qStack, W.max }) do K.showBtn(b, has) end
  if has then W.qty:Show() else W.qty:Hide() end
  if not has then
    P_.hint:Show()
    P_.hint:SetText(inc and "Incoming C.O.D. mails: select one, then Pay. Pay Verified pays every mail that fits its order."
      or B.filter.view == "buy" and "Pick an order you can fill: Deliver mails it by C.O.D., and you are paid when the buyer collects it."
      or "Select a row in the list: the item, how many you want and the price worked out show here.")
    return
  end
  P_.hint:Hide()
  P_.icon:SetTexture(e.tex or K.NOTEX)
  P_.count:SetText(e.stack and e.stack > 1 and e.stack or "")
  P_.name:SetText(K.item(e.item, e.name))
  local left = expText(e.exp)
  local qty = B.qty
  local can = (B.maxQty or 0) > 0
  K.setBtn(W.minus, can and qty > 1, "Already at 1, or nothing to take.")
  K.setBtn(W.plus, can and qty < (B.maxQty or 0), "That is the most there is.")
  K.setBtn(W.q1, can, "Nothing to take."); K.setBtn(W.q5, can, "Nothing to take."); K.setBtn(W.qStack, can, "Nothing to take.")
  P_.of:SetText(can and ("of " .. B.maxQty) or "")
  if sale then
    P_.qtyTitle:SetText(e.own and "Your listing" or "How many to buy")
    if e.bank then
      P_.sub1:SetText(K.GREEN .. BANK_NAME .. "|r  -  " .. e.open .. " in stock")
      P_.sub2:SetText("Listed: " .. left .. " left")
      P_.sub3:SetText("Priced at the AH median (30 days)")
      local off = math.max(0, e.basePrice - e.price)
      setLine(1, "AH median each", K.cell(e.basePrice), { title = "AH median each", help = "The middle Auction House price of the last 30 days " ..
        "(guild scans). The Guild Bank's full price." })
      if e.bankPct > 0 then
        setLine(2, myRank() .. " -" .. e.bankPct .. "%", K.GREEN .. "-" .. EGM.Util.moneyPlain(off) .. "|r", { title = "Your rank discount",
          help = "Your guild rank (" .. myRank() .. ") gets " .. e.bankPct .. "% off everything the Guild Bank sells.", lines = discLines(e.listing) })
      else
        setLine(2, "No discount for " .. myRank(), K.GREY .. "-|r", { title = "Rank discount",
          help = "Your guild rank gets no discount on Guild Bank items. These ranks do:", lines = discLines(e.listing) })
      end
      setLine(3, "You pay each", K.cell(e.price), { title = "You pay each", help = "Your price per item: the AH median minus your discount." })
    else
      P_.sub1:SetText("Sold by " .. e.buyer .. "  -  " .. e.open .. " for sale")
      P_.sub2:SetText("Ends in " .. left)
      P_.sub3:SetText(e.online and "Seller online" or "Seller offline")
      setLine(1, "Price each", K.cell(e.price), { title = "Price each", help = e.buyer .. "'s asking price per item." })
      setLine(2, "In your bags", tostring(e.bags or 0), { title = "In your bags", help = "How many of this you already carry." })
      setLine(3, nil)
    end
    P_.totalL:SetText("Total for " .. qty)
    P_.totalV:SetText(K.total(qty, e.price))
    P_.totalTip = { title = "Total", help = "What the C.O.D. mail will ask: " .. qty .. " x " .. EGM.Util.moneyPlain(e.price) ..
      ". You pay it at a mailbox when the mail arrives; nothing is taken now." }
  else
    P_.qtyTitle:SetText(e.own and "Your order" or (e.craft and "How many to make" or "How many to deliver"))
    P_.sub1:SetText("Wanted by " .. e.buyer .. "  -  " .. e.open .. " still open")
    P_.sub2:SetText("Ends in " .. left)
    P_.sub3:SetText("You have " .. (e.bags or 0) .. " in your bags")
    setLine(1, "Buyer pays each", K.cell(e.price), { title = "Buyer pays each", help = e.buyer .. " pays this per item, by C.O.D." })
    setLine(2, "Still wanted", tostring(e.open), { title = "Still wanted", help = "How many the buyer still waits for." })
    setLine(3, "You can deliver", tostring(e.deliverable or 0), { title = "You can deliver", help = "What you carry of it, up to what is still wanted." })
    P_.totalL:SetText("You get for " .. qty)
    P_.totalV:SetText(K.total(qty, e.price))
    P_.totalTip = { title = "You get", help = "The C.O.D. on your mails: the buyer pays it when they take the items; the gold comes to you by mail." }
  end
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
  W.status = f:CreateFontString("EGMFrameBrowseDeliveryStatus", "OVERLAY", "GameFontHighlightSmall")
  W.status:SetPoint("TOPLEFT", f, "TOPLEFT", 196, -387 - TALLER)   -- centred between the box (-412) and the list box bottom (-444)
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
  buildPanel(parent)
  -- every column header and the message line explain themselves on hover (sorting is still a click)
  for i = 1, table.getn(B.list.heads) do
    local h, n = B.list.heads[i], i
    h:SetScript("OnEnter", function()
      local t = (B.filter.view == "buy" and BUY_TIP or COL_TIP)[n]
      if isIncoming() then t = { "Incoming C.O.D.", "Mails waiting for you to pay: status (Verified = fits your order), item, sender, C.O.D. and amount." } end
      if t then K.tip(h, "ANCHOR_TOP", { title = t[1], help = t[2] .. " Click to sort; click again to reverse." }) end
    end)
    h:SetScript("OnLeave", K.hideTip)
  end
  hot("EGMFrameBrowseStatusTip", parent, W.status, function()
    return { title = "What happens", help = "What the button for the selected row will do, or why it cannot be done right now." }
  end)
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
if EGM.UI.setTabExtra then EGM.UI.setTabExtra(1, TALLER) end
