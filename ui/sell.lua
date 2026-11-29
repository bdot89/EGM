-- EGM tab 3: Sell. Left the listing form, right your listings (with the purchases of the selected one) or your sales.
-- Auction art. Buying other members' listings happens in Browse.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local A = EGM.UI.A
local T = { view = "listings", sel = nil, selOrder = nil, purchases = {}, w = {} }
EGM.UI.Sell = T
local W = T.w
local ROWS, ROWS_PURCH, ROW_H, PROWS, PROW_H = 13, 8, 20, 4, 18
local COLS = { { "name", "Item", 190 }, { "price", "Unit Price", 92 }, { "open", "Left", 72 }, { "state", "State", 148 }, { "exp", "Expires", 68 } }
local PCOLS = { 130, 50, 110, 150, 120 }
local ORDER_TEXT = { open = "waiting for you", transit = "C.O.D. on its way", filled = "paid", cancelled = "cancelled", expired = "expired" }
local LIST_COLOR = { open = K.GREEN, soldout = K.GOLD, cancelled = K.GREY, expired = K.GREY }
local form, list

local function say(text, bad) T.note, T.noteBad = text, bad end
-- an edited listing is followed to its newest version
local function head(lid)
  local l, n = lid and EGM.Listings.get(lid), 0
  while l and l.replacedBy and n < 20 do l = EGM.Listings.get(l.replacedBy); n = n + 1 end
  return l
end
function T.selectedListing() return T.view == "listings" and head(T.sel) or nil end
function T.selectedOrder()
  local id = T.view == "sales" and T.sel or T.selOrder
  return id and EGM.Orders.get(id) or nil
end

-- own listings (newest versions), open ones first
local function listings()
  local out, all, me = {}, EGM.Listings.list(), EGM.Util.player()
  for i = 1, table.getn(all) do
    local l = all[i]
    if l.seller == me and not l.replacedBy then table.insert(out, l) end
  end
  local function rank(l) return (l.state == "open" and 0) or (l.state == "soldout" and 1) or 2 end
  table.sort(out, function(a, b)
    local ra, rb = rank(a), rank(b)
    if ra ~= rb then return ra < rb end
    if a.created ~= b.created then return a.created > b.created end
    return a.lid < b.lid
  end)
  return out
end
-- sales: what was agreed with you (purchases, accepted offers) and what you delivered on open orders; waiting ones first. Accepted
-- crafting jobs are in Craft.
local function sales()
  local out, me, all = {}, EGM.Util.player(), EGM.Orders.list()
  for i = 1, table.getn(all) do
    local o = all[i]
    local mine = not o.craft and o.seller == me and EGM.Orders.agreed(o, me)
    -- a crafting request served without a claim is no job in Craft: it is listed here
    if not mine and o.buyer ~= me and not (o.craft and EGM.Orders.agreed(o, me)) then
      for k = 1, table.getn(o.ships) do if o.ships[k].seller == me then mine = true end end
    end
    if mine then table.insert(out, o) end
  end
  local function rank(o) return (o.seller == me and o.state == "open" and 0) or (o.state == "transit" and 1) or 2 end
  table.sort(out, function(a, b)
    local ra, rb = rank(a), rank(b)
    if ra ~= rb then return ra < rb end
    if a.created ~= b.created then return a.created > b.created end
    return a.oid < b.oid
  end)
  return out
end
-- what this char delivered of an order: units, copper, units paid
local function mine(o)
  local q, c, paid, me = 0, 0, 0, EGM.Util.player()
  for k = 1, table.getn(o.ships) do
    local s = o.ships[k]
    if s.seller == me and not s.returned then
      q = q + s.qty; c = c + s.cod
      if s.paid then paid = paid + s.qty end
    end
  end
  return q, c, paid
end

local function listingTip(row, l)
  local lines = { { "Left", l.avail .. " of " .. l.qty }, { "Bought / paid", (l.reserved or 0) .. " / " .. (l.sold or 0) } }
  if l.state == "open" or l.state == "soldout" then table.insert(lines, { "Expires", EGM.Util.left(l.exp) }) end
  K.itemTip(row, l.item, l.name, { title = "Your listing " .. K.short(l.lid), lines = lines,
    warn = l.suspect and "This character did not create this listing on this PC; it may be forged. You can only cancel it." or nil,
    stats = function(add) EGM.UI.statLines("sell", l.item, add) end, statHint = true })
end
local function saleTip(row, o)
  local q, c, paid = mine(o)
  local lines = { { "Buyer", o.buyer }, { "Ordered", o.qty .. "x at " .. EGM.Util.moneyPlain(o.price) }, { "You sent / paid", q .. " / " .. paid .. " (" .. EGM.Util.moneyPlain(c) .. ")" } }
  if o.state == "open" and o.seller then table.insert(lines, { "Still to deliver", o.open .. ", within " .. EGM.Util.left(o.exp) }) end
  K.itemTip(row, o.item, o.name, { title = "Sale " .. K.short(o.oid), lines = lines,
    warn = o.overbooked and "This purchase exceeds what you listed. You may still deliver it; the buyer reserved it." or nil,
    stats = function(add) EGM.UI.statLines("sell", o.item, add) end, statHint = true })
end

local function saleState(o)
  if o.seller == EGM.Util.player() and o.state == "open" then return K.GOLD .. "deliver " .. o.open .. "|r" end
  local q, _, paid = mine(o)
  if q > 0 then
    if paid >= q then return K.GREEN .. "paid|r" end
    if EGM.Orders.unconfirmed(o.oid) then return K.ORANGE .. "arrived, unpaid|r" end
    return K.BLUE .. "on its way|r"
  end
  return K.GREY .. (ORDER_TEXT[o.state] or o.state) .. "|r"
end

local function searching() return form and form.picker.searching() end
local SEARCHING = "These are search results. Pick one, or empty the search box to see your own list."

local function fill(e, cells)
  if not (e.lid or e.oid) then K.fillResult(e, cells); return end
  cells[1]:SetText(K.item(e.item, e.name))
  cells[2]:SetText(K.cell(e.price))
  if T.view == "sales" then
    local q = mine(e)
    cells[3]:SetText(q .. " / " .. e.qty)
    cells[4]:SetText(saleState(e) .. " " .. K.GREY .. K.cut(e.buyer, 12) .. "|r")
    cells[5]:SetText(e.state == "open" and EGM.Util.left(e.exp) or "-")
  else
    cells[3]:SetText(e.avail .. " / " .. e.qty)
    local n = 0
    local o = e.chainOrders or e.orders or {}
    for i = 1, table.getn(o) do if o[i].state == "open" then n = n + 1 end end
    cells[4]:SetText((n > 0 and (K.GOLD .. n .. " to deliver|r, ") or "") .. (LIST_COLOR[e.state] or "") .. (e.state == "soldout" and "sold out" or e.state) .. "|r")
    cells[5]:SetText((e.state == "open" or e.state == "soldout") and EGM.Util.left(e.exp) or "-")
  end
end

-- purchases of the selected listing: undelivered first
function T.collectPurchases(l)
  local out = {}
  if l then
    local o = l.chainOrders or l.orders or {}
    for pass = 1, 2 do
      for i = 1, table.getn(o) do if (pass == 1) == (o[i].state == "open") then table.insert(out, o[i]) end end
    end
  end
  T.purchases = out
  return out
end

local function updatePurchases(l)
  local p = T.collectPurchases(l)
  local n = table.getn(p)
  local found = false
  for i = 1, math.min(n, PROWS) do if p[i].oid == T.selOrder then found = true end end
  if not found then T.selOrder = p[1] and p[1].oid or nil end
  W.pHead:SetText(n > 0 and ("Purchases (" .. n .. (n > PROWS and ", see My Sales for all" or "") .. ")") or "")
  for i = 1, PROWS do
    local r, o = W.prow[i], p[i]
    if o then
      r.order = o
      r.cells[1]:SetText(o.buyer)
      r.cells[2]:SetText(o.qty .. "x")
      r.cells[3]:SetText(K.cell(o.qty * o.price))
      r.cells[4]:SetText(ORDER_TEXT[o.state] or tostring(o.state))
      r.cells[5]:SetText(o.overbooked and (K.ORANGE .. "overbooked|r") or "")
      if o.oid == T.selOrder then r.selBg:Show() else r.selBg:Hide() end
      r:Show()
    else r.order = false; r:Hide() end
  end
end

function T.update()
  if not list then return end
  local find = searching()
  local l = T.selectedListing()
  local withPurch = T.view == "listings" and l and not find and table.getn(T.collectPurchases(l)) > 0
  K.markFilter(W.vList, T.view == "listings"); K.markFilter(W.vSales, T.view == "sales")
  local nl, ns = listings(), sales()
  local todo = EGM.Orders.todo().sell
  W.vSales._label:SetText("My Sales" .. (todo > 0 and (" (" .. todo .. " to deliver)") or ""))
  list.setVisible(withPurch and ROWS_PURCH or ROWS)
  if find then
    local res = form.picker.results
    list.setHeads(K.resultHeads(table.getn(res)))
    list.empty:SetText(table.getn(res) == 0 and (K.GREY .. "No tradeable item matches.|r") or "")
    local keep = list.sortKey
    list.sortKey, list.sel = nil, nil
    list.setData(res)
    list.sortKey = keep
  else
    local data = T.view == "sales" and ns or nl
    if T.view == "sales" then list.setHeads({ { "name", "Item" }, { "price", "Unit Price" }, { "open", "Sent" }, { "state", "State" }, { "exp", "Expires" } })
    else list.setHeads(nil) end
    list.sel = T.view == "sales" and T.sel or (l and l.lid)
    list.empty:SetText(table.getn(data) == 0 and (K.GREY .. (T.view == "sales" and "Nothing sold yet. Purchases and accepted offers appear here." or
      "You have no listings. Pick an item on the left, set price and quantity, and list it.") .. "|r") or "")
    list.setData(data)
  end
  if withPurch then updatePurchases(l); W.purch:Show() else W.purch:Hide(); if T.view == "listings" then T.selOrder = nil end end
  -- buttons
  if find then l = nil end -- the rows on screen are search results: nothing hidden is acted on
  local live = l and (l.state == "open" or l.state == "soldout")
  local none = find and SEARCHING or T.view == "sales" and "Switch to My Listings and select one." or "Select one of your listings first."
  K.setBtn(W.cancel, live, l and ("The listing is " .. l.state .. ".") or none)
  local why = (not l and none) or (l.suspect and "This character did not create this listing on this PC (it may be forged). You can only cancel it.") or
    (not live and ("The listing is " .. l.state .. ".")) or nil
  K.setBtn(W.change, why == nil, why)
  local o = not find and T.selectedOrder() or nil
  local dw
  if find then dw = SEARCHING
  elseif not o then dw = T.view == "sales" and "Select a sale first." or (l and "Nobody has bought from this listing yet." or "Select a listing with a purchase first.")
  elseif not o.seller then dw = "Deliver open orders in Browse."
  else dw = A.deliverWhy(o, A.deliverable(o)) end
  K.setBtn(W.deliver, dw == nil, dw)
  local gw
  if find then gw = SEARCHING
  elseif not o then gw = T.view == "sales" and "Select a sale first." or "Switch to My Sales and select one."
  else gw = A.gotPaidWhy(o.oid) end
  K.setBtn(W.paid, gw == nil, gw)
  -- status line
  local text
  if form.noteText then text = (form.noteBad and K.RED or K.GREEN) .. form.noteText .. "|r"
  elseif T.note then text = (T.noteBad and K.RED or K.GREEN) .. T.note .. "|r"
  else text = o and A.sendStatus(o.oid) or "" end
  W.status:SetText(text)
end

function T.setView(v)
  T.view = v == "sales" and "sales" or "listings"
  T.sel, T.selOrder, T.note = nil, nil, nil
  form.note(nil)
  form.picker.endSearch()
  list.sortKey, list.asc = nil, true
  list.top()
  T.update()
end
function T.select(id)
  T.sel, T.selOrder, T.note = id, nil, nil
  form.note(nil)
  T.update()
end
function T.selectOrder(oid) T.selOrder = oid; T.update() end

function T.cancelListing()
  local l = not searching() and T.selectedListing() or nil
  if not l then return nil, "Select one of your listings first." end
  local ok, err = EGM.Listings.cancel(l.lid)
  if ok then say("Listing cancelled. Purchases already made stay valid.") else say(tostring(err), true) end
  T.update()
  return ok, err
end
function T.change()
  local l = not searching() and T.selectedListing() or nil
  local ok, err = false, "Select one of your listings first."
  if l then
    ok, err = EGM.UI.Edit.listing(l.lid, function(id)
      T.sel = id
      say("Listing changed.")
      T.update()
    end)
  end
  if not ok then say(tostring(err), true); T.update() end
  return ok, err
end
-- deliver the selected purchase by C.O.D. (the open amount, or what is in the bags)
function T.deliver()
  local o = not searching() and T.selectedOrder() or nil
  local qty = A.deliverable(o)
  local why = A.deliverWhy(o, qty)
  if why then say(why, true); T.update(); return nil, why end
  local rest = A.draftQty(o.oid)
  A.confirmSend({ oid = o.oid, item = o.item, name = o.name, buyer = o.buyer, price = o.price }, (rest > 0 and rest <= qty) and rest or qty, rest > 0 and rest <= qty, T.update)
  return o.oid
end

function T.gotPaid()
  local o = not searching() and T.selectedOrder() or nil
  if not o then return nil, "Select a sale first." end
  local ok, err = A.gotPaid(o.oid, function(n, e) if n then say("Confirmed: you got the gold.") else say(tostring(e), true) end T.update() end)
  if not ok then say(tostring(err), true); T.update() end
  return ok, err
end

local function ownPrice(item)
  local all, me = EGM.Listings.list(), EGM.Util.player()
  for i = 1, table.getn(all) do
    local l = all[i]
    if l.seller == me and l.item == item and (l.state == "open" or l.state == "soldout") then return l.price end
  end
  return nil
end

local function buildPurchases(par)
  local g = CreateFrame("Frame", "EGMSellPurchases", par)
  W.purch = g
  g:SetAllPoints(par)
  W.pHead = K.label(g, "GameFontNormalSmall", 226, -262, "", 400, "EGMSellPurchasesHead")
  W.prow = {}
  for i = 1, PROWS do
    local r = CreateFrame("Button", "EGMSellPurchase" .. i, g)
    r:SetWidth(564); r:SetHeight(PROW_H)
    r:SetPoint("TOPLEFT", g, "TOPLEFT", 222, -276 - (i - 1) * PROW_H)
    r.selBg = r:CreateTexture(nil, "BACKGROUND")
    r.selBg:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    if r.selBg.SetBlendMode then r.selBg:SetBlendMode("ADD") end
    r.selBg:SetVertexColor(1, 0.82, 0, 0.45); r.selBg:SetAllPoints(r)
    r.cells = {}
    local cx = 4
    for c = 1, table.getn(PCOLS) do
      local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("LEFT", r, "LEFT", cx, 0); fs:SetWidth(PCOLS[c] - 6); fs:SetHeight(12); fs:SetJustifyH("LEFT")
      r.cells[c] = fs
      cx = cx + PCOLS[c]
    end
    r.order = false
    r:SetScript("OnClick", function() if r.order then T.selectOrder(r.order.oid) end end)
    r:SetScript("OnEnter", function() if r.order then saleTip(r, r.order) end end)
    r:SetScript("OnLeave", K.hideTip)
    r:Hide()
    W.prow[i] = r
  end
  g:Hide()
end

local function buildBar(par)
  W.close = K.close("EGMSellClose", par)
  W.cancel = K.bar("EGMSellCancel", par, 126, "Cancel Listing", W.close, 2, { title = "Cancel Listing",
    help = "Takes the listing off the market. Purchases already made stay valid and can still be delivered." }, T.cancelListing)
  W.change = K.bar("EGMSellChange", par, 80, "Change", W.cancel, 0, { title = "Change",
    help = "Changes the price, the amount still for sale or the duration. Purchases made so far keep their price." }, T.change)
  W.deliver = K.bar("EGMSellDeliver", par, 80, "Deliver", W.change, 0, { title = "Deliver",
    help = "Mails the selected purchase by C.O.D. Needs an open mailbox; asks first.", extra = function(spec)
      local o = T.selectedOrder()
      if o and o.seller then spec.lines = { { (o.buyer or "?") .. " bought " .. o.qty .. "x " .. (o.name or "?"), "still to deliver: " .. o.open } } end
    end }, T.deliver)
  W.paid = K.bar("EGMSellPaid", par, 80, "Got Paid", W.deliver, 0, { title = "Got Paid", help = A.GOT_PAID, extra = function(spec)
    local o = T.selectedOrder()
    local x = o and EGM.Orders.unconfirmed(o.oid)
    if x then spec.lines = { { x.qty .. "x " .. (o.name or "?") .. " to " .. o.buyer, EGM.Util.moneyPlain(x.cod) } } end
  end }, T.gotPaid)
  W.status = K.label(par, "GameFontHighlightSmall", 224, -360, "", 560, "EGMSellStatus")
  W.status:SetHeight(24); W.status:SetJustifyV("TOP")
end

function T.build(parent)
  K.hooks()
  form = K.form({ name = "EGMSell", parent = parent, caption = "Sell", itemLabel = "Item", button = "List Item", hours = 48,
    tip = { title = "List Item", help = "Puts the item on the market for your guild at this unit price. Buyers reserve what they want; you deliver by C.O.D. Nothing leaves your bags until then." },
    stats = function(item, add) EGM.UI.statLines("sell", item, add) end,
    onSearch = function() if list then list.top(); T.update() end end,
    onNote = function() if list then T.update() end end,
    onPick = function(f, id)
      f.money.set(ownPrice(id) or 0) -- never the previous item's price
      local have = math.min(10000, EGM.Bags and EGM.Bags.count(id) or 0)
      f.qty:SetText(have > 0 and have or 1)
    end,
    bottom = function(f)
      local id = f.picker.item
      return id and ("In your bags: " .. (EGM.Bags and EGM.Bags.count(id) or 0)) or ""
    end,
    why = function(f) if f.values().qty > 10000 then return "At most 10000 per listing." end return nil end,
    ask = function(v)
      return "Offer " .. v.qty .. "x " .. (v.name or "?") .. " for sale at " .. EGM.Util.moneyPlain(v.price) .. " each (" .. EGM.Util.moneyPlain(v.qty * v.price) .. "), for " ..
        (v.hours == 168 and "7 days" or (v.hours or "?") .. " hours") .. "?\n\nWhoever buys relies on you delivering it by C.O.D."
    end,
    submit = function(f, v)
      local lid, err = EGM.Listings.create(v.item, v.name, v.tex, v.stack, v.price, v.qty, v.hours)
      if lid then
        T.view, T.sel, T.selOrder = "listings", lid, nil
        f.note("Listed: " .. v.qty .. "x " .. (v.name or "?") .. " at " .. EGM.Util.moneyPlain(v.price) .. ".")
      end
      return lid, err
    end })
  -- views: in the stone strip above the list headers
  W.vList = K.viewButton(parent, "EGMSellViewListings", "My Listings", 222, function() T.setView("listings") end)
  W.vSales = K.viewButton(parent, "EGMSellViewSales", "My Sales", 382, function() T.setView("sales") end)
  list = K.list({ name = "EGMSellList", parent = parent, x = 219, headY = -51, rowY = -73, cols = COLS, rows = ROWS, rowH = ROW_H, scrollRight = 792,
    key = function(e) return e.oid or e.lid or ("i" .. e.id) end, -- a purchase carries its listing's lid too
    sort = { name = function(e) return string.lower(e.name or "") end, price = function(e) return e.price or 0 end,
      open = function(e) if T.view == "sales" then return (mine(e)) end return e.avail or 0 end, state = function(e) return e.state or "" end, exp = function(e) return e.exp or 0 end },
    desc = { price = true, open = true }, fill = fill,
    onSelect = function(id, e)
      if e and not e.lid and not e.oid then form.set(e.id, e.name); form.picker.endSearch() else T.select(id) end
    end,
    tip = function(row, e)
      if e.lid and T.view == "listings" then listingTip(row, e)
      elseif e.oid then saleTip(row, e)
      else K.itemTip(row, e.id, e.name, { stats = function(add) EGM.UI.statLines("sell", e.id, add) end, statHint = true }) end
    end })
  buildPurchases(parent)
  buildBar(parent)
  parent:SetScript("OnHide", function() EGM.UI.Edit.hide() end)
  T.form, T.list = form, list
  T.refresh()
end

function T.refresh()
  if not list then return end
  form.update()
  T.update()
end

EGM.UI.registerTab(3, T.build, T.refresh, "Auction")
