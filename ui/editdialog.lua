-- EGM change dialog: price, quantity and duration of an own order, crafting request or listing (and Relist of an expired order).
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local E = {}
EGM.UI.Edit = E
local w = {}
local cur = nil   -- what is being changed: { title, save, item, name, id, price, qty, qtyLabel, hint, hours, keep, onSave }

local function build()
  if w.frame then return end
  local d = CreateFrame("Frame", "EGMEdit", UIParent)
  w.frame = d
  d:SetWidth(330); d:SetHeight(262)
  d:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  d:SetFrameStrata("DIALOG"); d:SetToplevel(true)
  d:EnableMouse(true); d:SetMovable(true); d:SetClampedToScreen(true)
  d:RegisterForDrag("LeftButton")
  d:SetScript("OnDragStart", function() this:StartMoving() end)
  d:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  -- the look of StaticPopup1
  d:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
  K.solid(d)
  d:SetScale(EGM.Util.getScale())
  w.title = d:CreateFontString("EGMEditTitle", "ARTWORK", "GameFontNormal")
  w.title:SetPoint("TOP", d, "TOP", 0, -20)
  w.item = d:CreateFontString("EGMEditItem", "ARTWORK", "GameFontHighlight")
  w.item:SetPoint("TOP", d, "TOP", 0, -40)
  w.item:SetWidth(290)
  local function changed() if w.ready then E.update() end end
  w.priceLabel = K.label(d, "GameFontNormalSmall", 28, -66, "Unit Price")
  w.money = K.money("EGMEdit", d, 28, -80, changed)
  w.qtyLabel = K.label(d, "GameFontNormalSmall", 28, -110, "Quantity")
  w.qty = K.box("EGMEditQty", d, 50, 34, -124, true, changed)
  w.hint = K.label(d, "GameFontDisableSmall", 96, -126, "", 210)
  K.label(d, "GameFontNormalSmall", 28, -152, "Duration")
  w.dur = K.duration("EGMEdit", d, { { 90, -166 }, { 165, -166 }, { 240, -166 }, { 24, -166 } }, changed)
  w.err = K.label(d, "GameFontHighlightSmall", 28, -196, "", 274)
  w.err:SetHeight(26); w.err:SetJustifyV("TOP")
  w.save = K.button("EGMEditSave", d, 110, "Save", { title = "Save", help = "The new version replaces the old one for everyone. Deliveries already on their way stay valid." },
    function() E.save() end)
  w.save:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 38, 20)
  local cancel = CreateFrame("Button", "EGMEditCancel", d, "UIPanelButtonTemplate")
  cancel:SetWidth(110); cancel:SetHeight(22)
  cancel:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -38, 20)
  cancel:SetText("Cancel")
  cancel:SetScript("OnClick", function() E.hide() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "EGMEdit") end
  d:SetScript("OnHide", function() cur = nil end)
  d:Hide()
  w.ready = true
end

function E.update()
  if not cur then return end
  local price, qty = w.money.get(), K.num(w.qty)
  w.hint:SetText(K.GREY .. (cur.hint or "") .. "|r")
  local why
  if price < 1 then why = "Set a price."
  elseif qty < 1 then why = "Enter a quantity of at least 1."
  elseif not cur.keep and not w.dur.get() then why = "Choose a duration." end
  K.setBtn(w.save, why == nil, why)
end

-- opens the dialog; spec see cur
function E.open(spec)
  build()
  w.frame:Hide() -- another one may be open
  cur = spec
  w.title:SetText(spec.title)
  w.save:SetText(spec.save or "Save")
  w.item:SetText(K.item(spec.item, spec.name) .. "  " .. K.GREY .. K.short(spec.id) .. "|r")
  w.priceLabel:SetText(spec.priceLabel or "Unit Price")
  w.qtyLabel:SetText(spec.qtyLabel or "Quantity")
  w.money.set(spec.price)
  w.qty:SetText(spec.qty)
  w.dur.set(spec.hours or 0)
  if spec.keep then w.dur.btn[4]:Show() else w.dur.btn[4]:Hide() end
  w.err:SetText("")
  E.update()
  w.frame:SetScale(EGM.Util.getScale())
  w.frame:Show()
  cur = spec -- Hide above cleared it when the dialog was open
  E.left = spec.left
  -- over the window it belongs to (the middle of a wide screen is somewhere else)
  if EGMFrame and EGMFrame.IsVisible and EGMFrame:IsVisible() then
    w.frame:ClearAllPoints()
    w.frame:SetPoint("CENTER", EGMFrame, "CENTER", 0, 10)
  end
  return true
end
-- price in copper, quantity, hours 24 | 48 | 168 | nil = keep
function E.set(price, qty, hours)
  if not cur then return false end
  w.money.set(price)
  w.qty:SetText(qty or "")
  w.dur.set(hours or 0)
  E.update()
  return true
end
function E.save()
  if not cur then return nil, "No dialog open." end
  if not cur.keep and not w.dur.get() then
    w.err:SetText(K.RED .. "Choose a duration.|r")
    return nil, "Choose a duration."
  end
  local id, err = cur.onSave(w.money.get(), K.num(w.qty), w.dur.get())
  if not id then
    w.err:SetText(K.RED .. tostring(err) .. "|r")
    return nil, err
  end
  local done = cur.onDone
  E.hide()
  if done then done(id) end
  return id
end
-- the amount changed while the dialog was open: put the new one in, say so, and let the user save again
function E.stale(left, total, gone)
  if not left or not cur then return "This is no longer open." end
  E.left = left
  cur.hint = "of " .. (total or "?") .. " " .. (cur.of or "") .. ", " .. (gone or 0) .. " " .. (cur.word or "")
  w.qty:SetText(math.max(1, left))
  E.update()
  return "Meanwhile this changed: " .. left .. " left. Check the quantity and save again."
end
function E.hide() if w.frame then w.frame:Hide() end cur = nil end
function E.visible() return w.frame ~= nil and cur ~= nil and w.frame:IsShown() and true or false end
function E.error() return w.err and K.plain(w.err:GetText()) or "" end
function E.applyScale() if w.frame then w.frame:SetScale(EGM.Util.getScale()) end end
E.widgets = w

-- own order / crafting request (also Relist) and own listing
function E.order(oid, onDone)
  local o = EGM.Orders.get(oid)
  if not o then return false, "Unknown order." end
  local rest = EGM.Orders.relistable(o)
  local live = o.state == "open" or o.state == "transit"
  if not live and not rest then return false, "Select an open order or one to relist." end
  if live and o.seller then return false, "A reserved order can only be cancelled, not changed." end
  return E.open({ title = rest and "Relist Order" or "Change Order", save = rest and "Relist" or "Save", item = o.item, name = o.name, id = o.oid,
    left = rest or o.open, word = "delivered", of = "ordered", priceLabel = o.mats and "Crafting Fee" or "Unit Price", price = o.price, qty = rest or o.open, qtyLabel = rest and "Quantity" or "Still wanted",
    hint = "of " .. o.qty .. " ordered, " .. (o.paid + o.transit) .. " delivered", keep = not rest, hours = rest and (o.hours or 48) or nil,
    onSave = function(price, qty, hours)
      -- deliveries that came in while the dialog was open: the amount in it is out of date
      local n = EGM.Orders.get(oid)
      local left = n and (rest and EGM.Orders.relistable(n) or (not rest and n.open)) or nil
      if left ~= E.left then return nil, E.stale(left, n and n.qty, n and n.paid + n.transit) end
      if rest then return EGM.Orders.relist(oid, price, qty, hours) end
      return EGM.Orders.edit(oid, price, qty, hours)
    end, onDone = onDone and function(id) onDone(id, rest and true or false) end })
end
function E.listing(lid, onDone)
  local l = EGM.Listings.get(lid)
  if not l then return false, "Unknown listing." end
  return E.open({ title = "Change Listing", left = l.avail, word = "bought", of = "listed", item = l.item, name = l.name, id = l.lid, price = l.price, qty = math.max(1, l.avail or 1),
    qtyLabel = "Still for sale", hint = "of " .. l.qty .. " listed, " .. (l.reserved or 0) .. " bought", keep = true,
    onSave = function(price, qty, hours)
      local n = EGM.Listings.get(lid)
      if not n or n.avail ~= E.left then return nil, E.stale(n and n.avail, n and n.qty, n and n.reserved) end
      return EGM.Listings.edit(lid, price, qty, hours)
    end, onDone = onDone })
end

-- "Blocked: What Now?": why new orders are blocked, when each block ends and how to end it now -----------------------------
local X = {}
EGM.UI.Block = X
local x = {}
local ROWS, TALL, FLAT = 3, 90, 64 -- rows with and without buttons

local function rowText(b)
  local what = (b.qty or "?") .. "x " .. (b.name or "?") .. " from " .. tostring(b.seller)
  if b.kind == "unpaid" and b.gone then
    return "Not marked as paid: " .. what, "This mail is no longer in your mailbox. If you paid it, " .. tostring(b.seller) .. " confirms that in ErrorGuildMarket (Sell or Craft, Got Paid)." ..
      "\nIf nobody does anything, the block ends in " .. EGM.Util.left(b.ends) .. "."
  end
  if b.kind == "unpaid" then
    return "Unpaid mail: " .. what, "To end it now: open a mailbox, press Show Mail and pay " .. EGM.Util.moneyPlain(b.cod or 0) .. "." ..
      "\nPaid already? " .. tostring(b.seller) .. " confirms that in ErrorGuildMarket (Sell or Craft, Got Paid). If you do nothing, the mail goes back and the block ends in " .. EGM.Util.left(b.ends) .. "."
  end
  return "Sent back: " .. what, "You returned a delivery that was right. " .. (b.again and
    ("To end it now: ask " .. tostring(b.seller) .. " to deliver it again (your order is still open) and pay that mail.\nIf you do nothing, the block ends in " .. EGM.Util.left(b.ends) .. ".") or
    ("You have no open order they could deliver it to again, so it only ends by itself: in " .. EGM.Util.left(b.ends) .. "."))
end
local function buildBlock()
  if x.frame then return end
  local d = CreateFrame("Frame", "EGMBlock", UIParent)
  x.frame = d
  d:SetWidth(510); d:SetHeight(200)
  d:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  d:SetFrameStrata("DIALOG"); d:SetToplevel(true)
  d:EnableMouse(true); d:SetMovable(true); d:SetClampedToScreen(true)
  d:RegisterForDrag("LeftButton")
  d:SetScript("OnDragStart", function() this:StartMoving() end)
  d:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  d:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
  K.solid(d)
  local t = d:CreateFontString("EGMBlockTitle", "ARTWORK", "GameFontNormal")
  t:SetPoint("TOP", d, "TOP", 0, -18)
  t:SetText("New orders are blocked")
  x.sub = K.label(d, "GameFontHighlightSmall", 26, -38, "You cannot order, buy or request crafting until this is settled. Everything else works.", 458)
  x.rows = {}
  for i = 1, ROWS do
    local r, n = {}, i
    r.title = K.label(d, "GameFontNormal", 26, -64, "", 458)
    r.text = K.label(d, "GameFontHighlightSmall", 26, -81, "", 458)
    r.text:SetHeight(42); r.text:SetJustifyV("TOP")
    r.mail = K.button("EGMBlockMail" .. i, d, 100, "Show Mail", { title = "Show Mail", help = "Opens Browse with the mails you got. Pay it there at a mailbox." }, function()
      X.hide()
      EGM.UI.show(1)
      EGM.UI.Browse.setFilter("view", "incoming")
    end)
    r.tell = K.button("EGMBlockTell" .. i, d, 120, "Whisper", { title = "Whisper", help = "Opens a whisper to the seller, for example to ask for Got Paid. Sends nothing by itself." }, function()
      local b = x.shown and x.shown[n]
      if b and b.seller and ChatFrame_SendTell then ChatFrame_SendTell(b.seller) end
    end)
    x.rows[i] = r
  end
  x.more = K.label(d, "GameFontDisableSmall", 26, -64, "", 300)
  local close = CreateFrame("Button", "EGMBlockClose", d, "UIPanelButtonTemplate")
  close:SetWidth(110); close:SetHeight(22)
  close:SetPoint("BOTTOM", d, "BOTTOM", 0, 18)
  close:SetText("Close")
  close:SetScript("OnClick", function() X.hide() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "EGMBlock") end
  d:Hide()
end
function X.update()
  if not x.frame then return end
  local l = EGM.Budget.blocks()
  x.shown = l
  local n = table.getn(l)
  if n == 0 then X.hide() return end
  local y = -64
  for i = 1, ROWS do
    local r, b = x.rows[i], l[i]
    local a, t = "", ""
    if b then
      a, t = rowText(b)
      r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", x.frame, "TOPLEFT", 26, y)
      r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", x.frame, "TOPLEFT", 26, y - 17)
      r.mail:ClearAllPoints(); r.mail:SetPoint("TOPLEFT", x.frame, "TOPLEFT", 24, y - 58)
      r.tell:ClearAllPoints(); r.tell:SetPoint("TOPLEFT", x.frame, "TOPLEFT", b.gone and 24 or 128, y - 58)
      y = y - (b.kind == "unpaid" and TALL or FLAT)
    end
    r.title:SetText(a); r.text:SetText(t)
    K.showBtn(r.mail, b and b.kind == "unpaid" and not b.gone)
    K.showBtn(r.tell, b and b.kind == "unpaid" and b.seller)
  end
  x.more:SetText(n > ROWS and ("and " .. (n - ROWS) .. " more") or "")
  x.more:ClearAllPoints()
  x.more:SetPoint("TOPLEFT", x.frame, "TOPLEFT", 26, y)
  x.frame:SetHeight(-y + (n > ROWS and 16 or 0) + 46)
end
function X.open()
  if table.getn(EGM.Budget.blocks()) == 0 then return false end
  buildBlock()
  X.update()
  x.frame:SetScale(EGM.Util.getScale())
  -- over the window it belongs to
  if EGMFrame and EGMFrame.IsVisible and EGMFrame:IsVisible() then
    x.frame:ClearAllPoints()
    x.frame:SetPoint("CENTER", EGMFrame, "CENTER", 0, 10)
  end
  x.frame:Show()
  return true
end
function X.hide() if x.frame then x.frame:Hide() end end
function X.applyScale() if x.frame then x.frame:SetScale(EGM.Util.getScale()) end end
function X.visible() return x.frame ~= nil and x.frame:IsShown() and true or false end
X.widgets = x
-- a block may end while its explanation is open (paid, sent again)
if EGM.On then
  local function again() if X.visible() then X.update() end end
  EGM.On("STATE", again); EGM.On("INBOX", again)
end
