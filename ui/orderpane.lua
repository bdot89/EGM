-- EGM own orders (Buy tab): sortable list, the offers of the selected order under it,
-- actions for the selected row left of Close. Laid out on the Auction art, right of the form (x 219..792).
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local A = EGM.UI.A
local ROWS, ROWS_OFFERS, ROW_H = 14, 9, 20
local OFFER_ROWS, OFFER_H = 3, 18
local COLS = { { "name", "Item", 190 }, { "price", "Unit Price", 92 }, { "open", "Open", 62 }, { "state", "State", 158 }, { "exp", "Expires", 68 } }
local OCOLS = { { "Seller", 140 }, { "Qty", 44 }, { "Unit Price", 92 }, { "Yours", 120 }, { "Age", 46 } }
local OSORT = { function(of) return string.lower(of.seller) end, function(of) return of.qty end, function(of) return of.price end, function(of) return of.price end,
  function(of) return -of.at end }
local STATE_COLOR = { open = K.GREEN, transit = K.BLUE, filled = K.GOLD, cancelled = K.GREY, expired = K.GREY }
local STATE_TEXT = { open = "open", transit = "in transit", filled = "filled", cancelled = "cancelled", expired = "expired" }

local function isActive(o) return o and (o.state == "open" or o.state == "transit") end
local function rank(p, o)
  if isActive(o) and (p.count[o.oid] or 0) > 0 then return 0 end
  return isActive(o) and 1 or 2
end
local function stateText(p, o)
  if o.replacedBy then return K.GREY .. (o.relisted and "relisted" or "edited") .. "|r" end
  local s = (STATE_COLOR[o.state] or "") .. (STATE_TEXT[o.state] or o.state) .. "|r"
  -- the offer count leads, so a long tag list can never push it out of the cell
  local n = p.count[o.oid] or 0
  if n > 0 and isActive(o) then s = K.GOLD .. n .. " " .. p.s.offerWord .. (n == 1 and "" or "s") .. "|r, " .. s end
  local tags = {}
  if o.seller then table.insert(tags, "reserved") end
  if o.suspect then table.insert(tags, "unconfirmed") end
  if table.getn(tags) > 0 then s = s .. " " .. K.GREY .. "(" .. table.concat(tags, ", ") .. ")|r" end
  return s
end

-- s = { name, parent, form (or nil), filter(o), offerWord = "offer" | "claim", empty, stats = kind }
function EGM.UI.orderPane(s)
  local p = { s = s, selected = nil, selOffer = nil, count = {}, pending = 0, offers = {}, offerOff = 0, data = {}, w = {} }
  local W, par = p.w, s.parent
  local update -- defined below, used by every click

  local function say(text, bad) p.note, p.noteBad = text, bad end
  function p.searching() return s.form and s.form.picker.searching() or false end

  local function collect()
    local out = {}
    p.count, p.pending = {}, 0
    local pend = EGM.Orders.pendingOffers()
    for i = 1, table.getn(pend) do
      local h = EGM.Orders.get(pend[i].head)
      if h and s.filter(h) then
        p.pending = p.pending + 1
        p.count[h.oid] = (p.count[h.oid] or 0) + 1
      end
    end
    local me, list = EGM.Util.player(), EGM.Orders.list()
    for i = 1, table.getn(list) do
      local o = list[i]
      -- an order replaced by an edit shows only while a delivery sent before the edit is still unpaid
      if o.buyer == me and s.filter(o) and not (o.replacedBy and o.transit == 0) then table.insert(out, o) end
    end
    table.sort(out, function(a, b)
      local ra, rb = rank(p, a), rank(p, b)
      if ra ~= rb then return ra < rb end
      if a.created ~= b.created then return a.created > b.created end
      return a.oid < b.oid
    end)
    p.data = out
  end

  local function orderTip(row, o)
    local lines = {}
    local function add(a, b) table.insert(lines, { a, b }) end
    add("Ordered", o.qty .. "x at " .. EGM.Util.moneyPlain(o.price) .. (o.mats and " crafting fee" or ""))
    add("Paid / on its way / open", o.paid .. " / " .. o.transit .. " / " .. o.open)
    if o.replacedBy then table.insert(lines, { (o.relisted and "Relisted as order " or "Changed into order ") .. K.short(o.replacedBy), 0.6, 0.6, 0.6 }) end
    if o.seller then
      table.insert(lines, { o.lid and ("Bought from " .. o.seller .. "'s listing.") or o.bid and ("Offer of " .. o.seller .. " accepted.") or ("Reserved for " .. o.seller .. "."), 1, 0.82, 0 })
    end
    if o.craft then table.insert(lines, { o.mats and "You send the materials; the price is the crafting fee." or "The crafter brings the materials.", 0.5, 0.8, 1 }) end
    if o.matsSent then table.insert(lines, { "Materials sent (" .. tostring(o.matsSent.n) .. " mails).", 0.4, 1, 0.4 }) end
    local n = p.count[o.oid] or 0
    if n > 0 and isActive(o) then table.insert(lines, { n .. " " .. s.offerWord .. (n == 1 and "" or "s") .. " waiting for your answer.", 1, 0.82, 0 }) end
    A.shipLines(o, lines, 4)
    K.itemTip(row, o.item, o.name, { title = "Your order " .. K.short(o.oid), lines = lines,
      warn = o.suspect and "This character did not create this order on this PC; it may be forged. You can only cancel it." or nil,
      stats = function(add2) EGM.UI.statLines(s.stats, o.item, add2) end, statHint = true })
  end

  p.list = K.list({ name = s.name, parent = par, x = 219, headY = -51, rowY = -73, cols = COLS, rows = ROWS, rowH = ROW_H, scrollRight = 792,
    key = function(e) return e.oid or ("i" .. e.id) end,
    sort = { name = function(e) return string.lower(e.name or "") end, price = function(e) return e.price or 0 end,
      open = function(e) return e.open or 0 end, state = function(e) return e.oid and rank(p, e) * 100 + (isActive(e) and 0 or string.byte(e.state or "z")) or 0 end,
      exp = function(e) return e.exp or 0 end },
    desc = { price = true, open = true },
    fill = function(e, cells)
      if not e.oid then
        K.fillResult(e, cells)
        return
      end
      cells[1]:SetText(K.item(e.item, e.name))
      cells[2]:SetText(K.cell(e.price))
      cells[3]:SetText(e.open .. " / " .. e.qty)
      cells[4]:SetText(stateText(p, e))
      cells[5]:SetText(e.state == "open" and EGM.Util.left(e.exp) or "-")
    end,
    onSelect = function(id, e)
      if e and not e.oid then
        s.form.set(e.id, e.name)
        s.form.picker.endSearch()
        update()
      else p.select(id) end
    end,
    tip = function(row, e)
      if e.oid then orderTip(row, e)
      else K.itemTip(row, e.id, e.name, { lines = K.helpOn() and { { "Click to pick this item.", 0.5, 1, 0.5 } } or nil, stats = function(add) EGM.UI.statLines(s.stats, e.id, add) end, statHint = true }) end
    end })
  p.list.empty:SetText("")

  -- status line under the list: the last action's result, else what is going on with the selected order
  W.status = K.label(par, "GameFontHighlightSmall", 224, -360, "", 560, s.name .. "Status")
  W.status:SetHeight(24); W.status:SetJustifyV("TOP")
  local function statusText()
    if s.form and s.form.noteText then return (s.form.noteBad and K.RED or K.GREEN) .. s.form.noteText .. "|r" end
    if p.note then return (p.noteBad and K.RED or K.GREEN) .. p.note .. "|r" end
    local why = EGM.Budget.blocked()
    if why then return K.RED .. why .. "|r" end
    local o = p.selected and EGM.Orders.get(p.selected)
    if not o then return "" end
    return ""
  end
  function p.statusText() return K.plain(statusText()) end

  -- offers panel -------------------------------------------------------------------------------------------------
  local panel = CreateFrame("Frame", s.name .. "Offers", par)
  W.panel = panel
  panel:SetAllPoints(par)
  do
    local x = 219
    for c = 1, table.getn(OCOLS) do
      local n = c
      W.oheads = W.oheads or {}
      W.oheads[c] = K.header(s.name .. "OfferHead" .. c, panel, OCOLS[c][1], x, -260, OCOLS[c][2] + (c < 5 and 2 or 0), function()
        if p.oSort == n then p.oDown = not p.oDown else p.oSort, p.oDown = n, n ~= 1 and n ~= 3 end
        p.offerOff = 0
        update()
      end)
      if c == 1 and W.oheads[c]._sep then W.oheads[c]._sep:Hide() end
      x = x + OCOLS[c][2]
    end
  end
  W.panelHint = K.label(panel, "GameFontDisableSmall", 226, -286, "", 420, s.name .. "OffersHint")
  W.orows = {}
  local function offerTip(row, of)
    local lines = { { "Offered", of.qty .. "x at " .. EGM.Util.moneyPlain(of.price) .. " = " .. EGM.Util.moneyPlain(of.qty * of.price) },
      { "Your price", EGM.Util.moneyPlain(of.orderPrice or 0) .. " (" .. A.versus(of.price, of.orderPrice) .. ")" } }
    if of.mats then
      table.insert(lines, { "Needs your materials per craft" .. (of.made and (" (makes " .. of.made .. ")") or "") .. ": " .. A.matsText(of.mats), 0.5, 0.8, 1 })
    end
    K.tip(row, "ANCHOR_RIGHT", { title = of.seller .. "'s " .. s.offerWord, help = "Accept or decline it. An unanswered one lapses after 3 days.", lines = lines })
  end
  for i = 1, OFFER_ROWS do
    local r = CreateFrame("Button", s.name .. "OfferRow" .. i, panel)
    r:SetWidth(440); r:SetHeight(OFFER_H)
    r:SetPoint("TOPLEFT", panel, "TOPLEFT", 222, -281 - (i - 1) * OFFER_H)
    r.selBg = r:CreateTexture(nil, "BACKGROUND")
    r.selBg:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    if r.selBg.SetBlendMode then r.selBg:SetBlendMode("ADD") end
    r.selBg:SetVertexColor(1, 0.82, 0, 0.45)
    r.selBg:SetAllPoints(r)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    hl:SetVertexColor(1, 1, 1, 0.25); hl:SetAllPoints(r)
    r.cells = {}
    local cx = 2
    for c = 1, table.getn(OCOLS) do
      local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("LEFT", r, "LEFT", cx, 0); fs:SetWidth(OCOLS[c][2] - 6); fs:SetHeight(12); fs:SetJustifyH("LEFT")
      r.cells[c] = fs
      cx = cx + OCOLS[c][2]
    end
    r.offer = false
    r:SetScript("OnClick", function() if r.offer then p.selOffer = r.offer.bid; update() end end)
    r:SetScript("OnEnter", function() if r.offer then offerTip(r, r.offer) end end)
    r:SetScript("OnLeave", K.hideTip)
    -- mouse wheel over the offers scrolls them (the list above keeps its own)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function()
      local max = math.max(0, table.getn(p.offers) - OFFER_ROWS)
      p.offerOff = math.max(0, math.min(max, p.offerOff - arg1))
      update()
    end)
    r:Hide()
    W.orows[i] = r
  end
  W.accept = K.button(s.name .. "Accept", panel, 90, "Accept", { title = "Accept", help = "The offered amount becomes an order reserved for this seller at their price; the rest of your order stays open at your price. Asks first." },
    function() p.accept() end)
  W.accept:SetPoint("TOPLEFT", panel, "TOPLEFT", 684, -282)
  W.decline = K.button(s.name .. "Decline", panel, 90, "Decline", { title = "Decline", help = "Turn this one down. Doing nothing also works: it lapses after 3 days." },
    function() p.decline() end)
  W.decline:SetPoint("TOPLEFT", panel, "TOPLEFT", 684, -308)
  panel:Hide()

  local function updateOffers()
    local o = p.selected and EGM.Orders.get(p.selected)
    local out = {}
    if o and not o.replacedBy then
      local all = EGM.Orders.offersFor(o.oid)
      for i = 1, table.getn(all) do if all[i].state == "pending" then table.insert(out, all[i]) end end
    end
    if p.oSort then
      local key = OSORT[p.oSort]
      table.sort(out, function(a, b)
        local va, vb = key(a), key(b)
        if va ~= vb then if p.oDown then return va > vb end return va < vb end
        return a.bid < b.bid
      end)
    end
    for c = 1, table.getn(OCOLS) do W.oheads[c]._label:SetText(OCOLS[c][1] .. (p.oSort == c and (p.oDown and " v" or " ^") or "")) end
    p.offers = out
    local n = table.getn(out)
    p.offerOff = math.min(p.offerOff, math.max(0, n - OFFER_ROWS))
    -- preselect the first offer once per order; after that only a click selects, and an offer that is gone or scrolled out of
    -- sight is never selected: Accept must not act on a row nobody sees
    if n > 0 and p.autoFor ~= p.selected then
      p.autoFor = p.selected
      if not p.selOffer then p.selOffer = out[1].bid end
    end
    local found = false
    for i = 1, OFFER_ROWS do local of = out[i + p.offerOff]; if of and of.bid == p.selOffer then found = true end end
    if not found then p.selOffer = nil end
    if p.pending == 0 or p.searching() then panel:Hide(); return end
    panel:Show()
    if n == 0 then W.panelHint:SetText(o and ("No " .. s.offerWord .. "s on this one. Those with " .. s.offerWord .. "s are listed first.") or ("Select an order to see its " .. s.offerWord .. "s."))
    else W.panelHint:SetText("") end
    for i = 1, OFFER_ROWS do
      local r, of = W.orows[i], out[i + p.offerOff]
      if of then
        r.offer = of
        r.cells[1]:SetText(of.seller)
        r.cells[2]:SetText(of.qty)
        r.cells[3]:SetText(K.cell(of.price))
        local own = of.orderPrice or 0
        if own <= 0 or of.price == own then r.cells[4]:SetText("same price")
        else
          local pct = math.max(1, math.floor(math.abs(of.price - own) * 100 / own + 0.5))
          r.cells[4]:SetText((of.price < own and (K.GREEN .. "-") or (K.RED .. "+")) .. pct .. "%|r")
        end
        r.cells[5]:SetText(K.age(of.at))
        if of.bid == p.selOffer then r.selBg:Show() else r.selBg:Hide() end
        r:Show()
      else r.offer = false; r:Hide() end
    end
    local why = not p.selOffer and (n > 0 and "Select one of the rows first." or "Nothing to answer here.") or nil
    if not why and o.suspect then why = "This character did not create this order on this PC (it may be forged). You can only cancel it." end
    K.setBtn(W.accept, why == nil, why)
    K.setBtn(W.decline, p.selOffer ~= nil, "Select one of the rows first.")
  end

  -- bottom bar ------------------------------------------------------------------------------------------------------
  W.close = K.close(s.name .. "Close", par)
  W.cancel = K.bar(s.name .. "Cancel", par, 126, "Cancel Order", W.close, 2, { title = "Cancel Order",
    help = "Cancels what is not delivered yet. Deliveries already on their way stay valid and can still be paid." },
    function() if p.selected and not p.searching() then A.cancel(p.selected, function(ok, err) if not ok then say(tostring(err), true) end update() end) end end)
  W.change = K.bar(s.name .. "Change", par, 80, "Change", W.cancel, 0, { title = "Change / Relist",
    help = "Changes price, the quantity still wanted or the duration. On an expired order: orders what was never delivered again." },
    function() p.openEdit() end)

  -- refresh -----------------------------------------------------------------------------------------------------------
  update = function()
    collect()
    local searching = p.searching()
    local n = table.getn(p.data)
    local still = false
    for i = 1, n do if p.data[i].oid == p.selected then still = true end end
    if not still then p.selected = nil end
    p.list.sel = p.selected
    p.list.setVisible((p.pending > 0 and not searching) and ROWS_OFFERS or ROWS)
    if searching then
      local res = s.form.picker.results
      p.list.setHeads(K.resultHeads(table.getn(res)))
      p.list.empty:SetText(table.getn(res) == 0 and (K.GREY .. (EGM.ItemSearch and EGM.ItemSearch.available() and "No tradeable item matches.|r" or "Item list missing.|r")) or "")
      local keep = p.list.sortKey
      p.list.sortKey = nil
      p.list.setData(res)
      p.list.sortKey = keep
    else
      p.list.setHeads(nil)
      p.list.empty:SetText(n == 0 and (K.GREY .. s.empty .. "|r") or "")
      p.list.setData(p.data)
    end
    -- while search results are on screen no order is acted on: it could not be seen
    local o = not searching and p.selected and EGM.Orders.get(p.selected) or nil
    local none = searching and "These are search results. Pick one, or empty the search box to see your orders." or "Select one of your orders first."
    local live = isActive(o)
    K.setBtn(W.cancel, live, o and ("The order is " .. (o.state or "?") .. ".") or none)
    local relist, whyRelist = nil, nil
    if o then relist, whyRelist = EGM.Orders.relistable(o) end
    W.change:SetText(relist and "Relist" or "Change")
    local why
    if not o then why = none
    elseif o.suspect then why = "This character did not create this order on this PC (it may be forged). You can only cancel it."
    elseif live and o.seller then why = "A reserved order (purchase or accepted " .. s.offerWord .. ") can only be cancelled."
    elseif not live and not relist then why = whyRelist or ("The order is " .. o.state .. ".") end
    K.setBtn(W.change, why == nil, why)
    updateOffers()
    W.status:SetText(statusText())
  end

  -- actions -------------------------------------------------------------------------------------------------------------
  function p.select(oid)
    p.selected, p.selOffer, p.offerOff, p.autoFor, p.note = oid, nil, 0, nil, nil
    if s.form then s.form.note(nil) end
    update()
  end
  function p.selectOffer(bid) p.selOffer = bid; update() end
  local function hidden() return p.searching() and "These are search results. Empty the search box first." or nil end
  function p.accept()
    if hidden() then return nil, hidden() end
    if not p.selOffer then say("Select one of the rows first.", true); update(); return nil, "Select one of the rows first." end
    local of = EGM.Orders.offer(p.selOffer)
    local out
    local noid, err = A.accept(p.selOffer, function(id, e)
      out = id
      if id then
        p.selected, p.selOffer = id, nil
        say("Accepted: order " .. K.short(id) .. " is reserved for " .. (of and of.seller or "the seller") .. ".")
      else say(tostring(e), true) end
      update()
    end)
    if err then say(err, true); update() end
    return out or noid, err
  end
  function p.decline()
    if hidden() then return nil, hidden() end
    if not p.selOffer then say("Select one of the rows first.", true); update(); return nil, "Select one of the rows first." end
    local of = EGM.Orders.offer(p.selOffer)
    local ok, err = EGM.Orders.declineOffer(p.selOffer)
    if not ok then say(tostring(err), true); update(); return nil, err end
    p.selOffer = nil
    say("Declined: " .. (of and of.seller or "?") .. ".")
    update()
    return true
  end
  function p.openEdit()
    if hidden() then return false end
    local ok, err = EGM.UI.Edit.order(p.selected, function(id, relisted)
      p.selected, p.selOffer = id, nil
      say((relisted and "Relisted: " or "Changed: ") .. K.short(id) .. ".")
      update()
    end)
    if not ok then say(tostring(err), true); update() end
    return ok and true or false
  end
  function p.say(text, bad) say(text, bad); update() end
  function p.refresh() update() end
  function p.panelVisible() return p.pending > 0 and not p.searching() end
  return p
end
