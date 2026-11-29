-- EGM tab 4: Craft. Left the request form, right one of three lists (My Requests, You Can Craft, My Jobs). Under the list the
-- selected entry: how far it is (Request, Crafter, Materials, Delivery, Payment), one sentence about the next step, and one main
-- button that does it. Auction art.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local A = EGM.UI.A
local T = { view = "requests", sel = nil, bid = nil, claims = {}, claimOff = 0, w = {} }
EGM.UI.Craft = T
local W = T.w
local ROWS, ROWS_FULL, ROW_H = 8, 14, 20
local CLAIM_ROWS, CLAIM_H = 3, 17
local COLS = { { "name", "Item", 178 }, { "price", "Price Each", 84 }, { "qty", "Qty", 40 }, { "with", "With", 92 }, { "next", "Next Step", 176 } }
local VIEWS = { "requests", "open", "jobs" }
local form, list

local function me() return EGM.Util.player() end
local function mp(c) return EGM.Util.moneyPlain(c) end
local function canCraft(id) return EGM.Recipes and EGM.Recipes.canCraft and EGM.Recipes.canCraft(id) and true or false end
local function bags(id) return EGM.Bags and EGM.Bags.count and EGM.Bags.count(id) or 0 end
local function live(o) return o and (o.state == "open" or o.state == "transit") end

-- where a request stands ---------------------------------------------------------------------------------------------------
-- -> { steps, cur, turn = "you" | "wait" | "done" | "off", short, next, act, why }
local STEP_TIP = {
  Request = "The buyer asks the guild for an item.",
  Crafter = "A crafter with the recipe claims it, and the buyer accepts the claim.",
  Materials = "The buyer mails the materials to the crafter, without C.O.D.",
  Delivery = "The crafter makes the item and mails it to the buyer by C.O.D.",
  Payment = "The buyer takes the mail and pays the C.O.D.; the gold comes to the crafter by mail.",
}
local function steps(o) return o.mats and { "Request", "Crafter", "Materials", "Delivery", "Payment" } or { "Request", "Crafter", "Delivery", "Payment" } end
local function at(st, name) for i = 1, table.getn(st) do if st[i] == name then return i end end return 1 end

function T.flow(e)
  local o = e.order
  local st = steps(o)
  local f = { steps = st, cur = 1, turn = "wait" }
  local function set(step, turn, short, text, act)
    f.cur, f.turn, f.short, f.next, f.act = (step == "end" and table.getn(st) + 1) or at(st, step), turn, short, text, act
    return f
  end
  if e.offer and not e.accepted then
    if e.offer.state == "pending" then
      return set("Crafter", "wait", "wait for answer", o.buyer .. " accepts or declines your claim. It lapses after 3 days.")
    end
    return set("Crafter", "off", "declined", o.buyer .. " declined your claim.")
  end
  -- what is on its way outlives the end of the request: it still has to be paid
  local due = EGM.Orders.due(o)
  if e.role == "buyer" and due > 0 and not o.suspect and table.getn(e.claims) == 0 then
    return set("Payment", "you", "you: pay the mail", "The item is on its way. Take the mail at a mailbox and pay the C.O.D.", "pay")
  end
  if e.role == "crafter" and not e.open and due > 0 and (o.open < 1 or not live(o)) then
    return set("Payment", "wait", "wait for payment", "On its way. The gold comes by mail when " .. o.buyer .. " takes it.")
  end
  -- sent, never paid, and the mail must have gone back by now
  if o.transit > 0 and o.qty - o.paid - o.transit < 1 and due < 1 and EGM.Orders.receivable(o) and not o.suspect and not e.open then
    return set("Payment", "off", "not paid in time", e.role == "buyer" and ("The mail was not paid within 3 days, so it went back. If you did pay it, " .. tostring(o.seller or "the crafter") .. " confirms that; else " .. (live(o) and "cancel the request." or "create a new request."))
      or ("The mail was not paid within 3 days and comes back to you. Agree with " .. o.buyer .. " on a new request."))
  end
  if o.state == "filled" then return set("end", "done", "done", "Delivered and paid.") end
  if not live(o) then
    if e.role == "buyer" and o.state == "expired" then return set("Crafter", "off", "expired", "It was not made in time. " .. (EGM.Orders.relistable(o) and "Relist asks the guild again." or "Create a new request to ask again.")) end
    return set("Crafter", "off", o.state, "This request is " .. o.state .. ".")
  end
  if e.role == "buyer" then
    if o.suspect then return set("Crafter", "off", "unconfirmed", "This character did not create this request on this PC; it may be forged. You can only cancel it.") end
    if not o.seller then
      local n = table.getn(e.claims)
      if n > 0 then return set("Crafter", "you", "you: pick a crafter", (n == 1 and (e.claims[1].seller .. " wants to make it. Press Accept, or Decline.") or (n .. " crafters want to make it. Select one below and press Accept.")) ..
        (due > 0 and " A delivery is on its way too: pay it at a mailbox." or ""), "accept") end
      return set("Crafter", "wait", "wait for a crafter", "A crafter with the recipe has to claim it." .. (o.mats and " You send the materials after you accepted one." or " Whoever has the finished item may also deliver it."))
    end
    if o.mats and not o.matsSent then return set("Materials", "you", "you: send materials", "Send " .. o.seller .. " the materials at a mailbox:", "mats") end
    return set("Delivery", "wait", "wait for delivery", o.seller .. " makes it" .. (o.mats and " with your materials" or "") .. " and mails it to you by C.O.D. Nothing to do for you now.")
  end
  -- the crafter's side
  if e.open then
    if e.deliverable > 0 and (e.deliverable >= o.open or not canCraft(o.item)) then
      return set("Delivery", "you", "you: deliver", "You have it in your bags. Deliver it at a mailbox by C.O.D.", "deliver")
    end
    return set("Crafter", "you", "you: claim it", "You know this recipe. Claim it; when " .. o.buyer .. " accepts, " .. (o.mats and "the materials come to you by mail." or "you make it with your own materials."), "claim")
  end
  if o.mats and not o.matsSent then return set("Materials", "wait", "wait for materials", o.buyer .. " sends you the materials by mail:") end
  if e.deliverable > 0 then return set("Delivery", "you", "you: deliver", "Finished: deliver it to " .. o.buyer .. " at a mailbox by C.O.D.", "deliver") end
  return set("Delivery", "you", "you: craft it", "Make " .. o.open .. "x " .. (o.name or "?") .. (o.mats and " with the materials from your mailbox" or "") .. ", then deliver it here at a mailbox.", "deliver")
end

-- entries ---------------------------------------------------------------------------------------------------------------------
local TURN = { you = 0, wait = 1, done = 2, off = 3 }
local memo = {} -- item -> units in the bags, counted once per update (a count walks through all bags)
local function inBags(id)
  if not memo[id] then memo[id] = bags(id) end
  return memo[id]
end
local function finish(out)
  for i = 1, table.getn(out) do
    local e = out[i]
    local o = e.order
    e.item, e.name, e.tex = o.item, o.name, o.tex
    e.deliverable = e.role == "crafter" and not (e.offer and not e.accepted) and A.deliverable(o, inBags(o.item)) or 0
    e.flow = T.flow(e)
    e.rank = TURN[e.flow.turn] or 3
  end
  table.sort(out, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.at ~= b.at then return a.at > b.at end
    return a.key < b.key
  end)
  return out
end
function T.collect(view)
  local out, m, all = {}, me(), EGM.Orders.list()
  if view == "requests" then
    for i = 1, table.getn(all) do
      local o = all[i]
      if o.craft and o.buyer == m and not (o.replacedBy and o.transit == 0) then
        local claims = {}
        if not o.replacedBy and live(o) then
          local of = EGM.Orders.offersFor(o.oid)
          for k = 1, table.getn(of) do if of[k].state == "pending" then table.insert(claims, of[k]) end end
        end
        table.insert(out, { key = o.oid, role = "buyer", order = o, claims = claims, price = o.price, qty = o.qty, with = o.seller or "", at = o.created })
      end
    end
  elseif view == "open" then
    local mine, taken = EGM.Orders.offersBy(m), {}
    for i = 1, table.getn(mine) do if mine[i].state == "pending" and not mine[i].suspect then taken[mine[i].head or mine[i].oid] = true; taken[mine[i].oid] = true end end
    for i = 1, table.getn(all) do
      local o = all[i]
      if o.craft and o.buyer ~= m and not o.seller and o.state == "open" and o.open > 0 and not taken[o.oid] and
        (canCraft(o.item) or (not o.mats and A.deliverable(o, inBags(o.item)) > 0)) then
        table.insert(out, { key = o.oid, role = "crafter", open = true, order = o, price = o.price, qty = o.open, with = o.buyer, at = o.created })
      end
    end
  else
    for i = 1, table.getn(all) do
      local o = all[i]
      if o.craft and o.seller == m and EGM.Orders.agreed(o, m) then
        table.insert(out, { key = o.oid, role = "crafter", accepted = true, order = o, price = o.price, qty = o.qty, with = o.buyer, at = o.created })
      end
    end
    local mine = EGM.Orders.offersBy(m)
    for i = 1, table.getn(mine) do
      local of = mine[i]
      local o = EGM.Orders.get(of.oid)
      if o and o.craft and not of.suspect and (of.state == "pending" or of.state == "declined") then
        table.insert(out, { key = of.bid, bid = of.bid, role = "crafter", offer = of, order = o, price = of.price, qty = of.qty, with = o.buyer, at = of.at })
      end
    end
  end
  return finish(out)
end
local function todoCount(l) local n = 0; for i = 1, table.getn(l) do if l[i].flow.turn == "you" then n = n + 1 end end return n end

function T.searching() return form and form.picker.searching() or false end
-- the selected entry, only while it is on screen
function T.selected()
  if T.searching() or not T.sel then return nil end
  return list and list.find(T.sel) or nil
end
local function say(text, bad) T.note, T.noteBad = text, bad; form.noteText = nil end

-- tooltip ----------------------------------------------------------------------------------------------------------------------
local function rowTip(row, e)
  if not e.order then
    K.itemTip(row, e.id, e.name, { lines = K.helpOn() and { { "Click to pick this item.", 0.5, 1, 0.5 } } or nil, stats = function(add) EGM.UI.statLines("craft", e.id, add) end, statHint = true })
    return
  end
  local o = e.order
  local lines = { { e.role == "buyer" and "You pay" or "You get", e.qty .. "x " .. mp(e.price) .. " = " .. mp(e.qty * e.price) .. (o.mats and " (crafting fee)" or "") } }
  if e.role == "buyer" then
    if o.paid + o.transit > 0 then table.insert(lines, { "Paid / on its way / open", o.paid .. " / " .. o.transit .. " / " .. o.open }) end
    A.shipLines(o, lines, 3)
  else
    local mats, made = o.matlist or (e.offer and e.offer.mats), o.made or (e.offer and e.offer.made)
    if o.mats and not mats then local r = EGM.Recipes.get(o.item); mats, made = r and r.mats, r and r.made end
    if o.mats and mats then table.insert(lines, { "The buyer sends: " .. A.matsText(mats, math.ceil(e.qty / (made or 1))), 0.5, 0.8, 1 })
    elseif not o.mats then table.insert(lines, { "You bring the materials.", 0.5, 0.8, 1 }) end
  end
  table.insert(lines, { "Next: " .. e.flow.next, 1, 0.82, 0 })
  K.itemTip(row, o.item, o.name, { title = (e.role == "buyer" and "Your request " or "Request of " .. o.buyer .. " ") .. K.short(o.oid), lines = lines,
    stats = function(add) EGM.UI.statLines("craft", o.item, add) end, statHint = true })
end

-- detail under the list -------------------------------------------------------------------------------------------------------
local function matLines(e)
  local o, f = e.order, e.flow
  if f.act == "mats" then
    local plan, err = EGM.Mail.matsPlan(o.oid)
    if not plan then return K.RED .. tostring(err) .. "|r" end
    local t = {}
    for i = 1, table.getn(plan) do
      local ok = plan[i].have >= plan[i].count
      table.insert(t, (ok and K.GREEN or K.RED) .. plan[i].name .. " " .. plan[i].have .. " / " .. plan[i].count .. "|r")
    end
    return table.concat(t, "   ")
  end
  if e.role == "crafter" and o.mats and not o.matsSent and o.matlist then return A.matsText(o.matlist, math.ceil(o.qty / (o.made or 1))) end
  return ""
end
local MAIN = { accept = "Accept", mats = "Send Materials", pay = "Pay C.O.D.", claim = "Claim", deliver = "Deliver" }
local function mainWhy(e)
  local f, o = e.flow, e.order
  if f.act == "accept" then return not T.bid and "Select one of the crafters first." or nil end
  if f.act == "mats" then return A.matsWhy(o) end
  if f.act == "deliver" then return A.deliverWhy(o, e.deliverable) end
  if f.act == "claim" then return A.claimWhy(o) end
  if f.act == "pay" then return nil end
  return f.next
end
local function showSteps(e)
  local f = e and e.flow
  local n = f and table.getn(f.steps) or 0
  for i = 1, 5 do
    local s = W.steps[i]
    if i <= n then
      s.name = f.steps[i]
      local color = (i < f.cur and K.GREEN) or (i == f.cur and f.turn ~= "off" and (f.turn == "you" and K.GOLD or "|cffffffff")) or K.GREY
      s.label:SetText(color .. i .. ". " .. f.steps[i] .. "|r")
      if i < f.cur then s.check:Show() else s.check:Hide() end
      K.markFilter(s, i == f.cur and f.turn ~= "off" and f.turn ~= "done")
      s:Show()
    else s:Hide() end
  end
end
local function showClaims(e)
  T.claims = e and e.flow.act == "accept" and e.claims or {}
  local n = table.getn(T.claims)
  T.claimOff = math.max(0, math.min(T.claimOff, n - CLAIM_ROWS))
  if n > 0 and T.bidFor ~= e.key then T.bidFor, T.bid = e.key, T.claims[1].bid end
  local seen = false
  for i = 1, CLAIM_ROWS do
    local r, of = W.claims[i], T.claims[i + T.claimOff]
    r.offer = of or false
    if of then
      r.cells[1]:SetText(of.seller)
      r.cells[2]:SetText(of.qty .. "x at " .. EGM.Util.money(of.price))
      r.cells[3]:SetText(A.versus(of.price, e.order.price))
      r.cells[4]:SetText(K.age(of.at))
      if of.bid == T.bid then r.selBg:Show(); seen = true else r.selBg:Hide() end
      r:Show()
    else r:Hide() end
  end
  if not seen then T.bid = nil end -- Accept never acts on a crafter nobody sees
end
local function showBar(e)
  local f, o = e and e.flow, e and e.order
  local act = f and f.act
  W.main:SetText(MAIN[act] or "Waiting")
  local why
  if not e then why = T.searching() and "These are search results. Pick one, or empty the search box." or "Select an entry first." else why = mainWhy(e) end
  if not act and f and f.turn ~= "wait" then W.main:SetText(f.turn == "done" and "Done" or "Closed") elseif not e then W.main:SetText("Next Step") end
  K.setBtn(W.main, why == nil, why)
  local buyer = e and e.role == "buyer"
  -- second: Decline | Change / Relist | Withdraw | Other Price
  local label, on, swhy = nil, true, nil
  if act == "accept" then label, on, swhy = "Decline", T.bid ~= nil, "Select one of the crafters first."
  elseif act == "claim" then label, on, swhy = "Other Price", A.claimWhy(o) == nil, A.claimWhy(o)
  elseif e and e.bid and e.offer.state == "pending" then label = "Withdraw"
  elseif buyer and not o.suspect then
    local relist = EGM.Orders.relistable(o)
    if relist then label = "Relist"
    elseif live(o) and not o.seller then label = "Change" end
  end
  K.showBtn(W.second, label ~= nil)
  if label then W.second:SetText(label); K.setBtn(W.second, on, swhy) end
  W.secondAct = label
  -- buyer only: Cancel, and Change (claims waiting); crafter: a part to deliver, or Got Paid (the buyer saw the mail)
  W.cancel:ClearAllPoints()
  W.cancel:SetPoint("RIGHT", label and W.second or W.main, "LEFT", 0, 0)
  K.showBtn(W.cancel, buyer and live(o) and true or false)
  K.setBtn(W.cancel, true)
  local extra, ewhy = buyer and act == "accept" and "Change" or nil, nil
  -- some of it is in the bags already: deliver that, or claim the whole
  if act == "claim" and e.deliverable > 0 then extra, ewhy = "Deliver " .. e.deliverable, A.deliverWhy(o, e.deliverable) end
  if e and e.accepted and EGM.Orders.unconfirmed(o.oid) then extra = "Got Paid" end
  K.showBtn(W.extra, extra ~= nil)
  if extra then W.extra:SetText(extra); K.setBtn(W.extra, ewhy == nil, ewhy) end
  W.extraAct = extra
end
local function statusText(e)
  if form and form.noteText and form.noteBad then return K.RED .. form.noteText .. "|r" end
  if T.note and T.noteBad then return K.RED .. T.note .. "|r" end
  -- a mail series of the selected entry that failed or still runs comes before what was said about its start
  local cur, run = e and e.order, EGM.Mail and EGM.Mail.status and EGM.Mail.status()
  if cur and type(run) == "table" and run.oid == cur.oid and (run.err or (run.sent or 0) < (run.total or 0)) then
    if run.kind ~= "mats" then return A.sendStatus(cur.oid) or "" end
    if run.err then return K.RED .. "Materials: " .. tostring(run.err) .. "|r" end
    return K.GOLD .. "Sending materials: " .. tostring(run.sent) .. " of " .. tostring(run.total) .. " mails|r"
  end
  if form and form.noteText then return (form.noteBad and K.RED or K.GREEN) .. form.noteText .. "|r" end
  if T.note then return (T.noteBad and K.RED or K.GREEN) .. T.note .. "|r" end
  local o = e and e.order
  if o then
    local s = A.sendStatus(o.oid)
    if s then return s end
  end
  local why = T.view == "requests" and EGM.Budget.blocked()
  return why and (K.RED .. why .. "|r") or ""
end
local EMPTY = {
  requests = "You have no crafting requests.\n\n1. Pick an item on the left and say who brings the materials.\n2. A crafter with the recipe claims it; you accept.\n3. The item comes by mail; you pay it when you take it.",
  open = "Nobody asks for something you can craft.\n\nYour recipes are known after you opened each profession window once.",
  jobs = "You have no crafting jobs.\n\nClaim a request under You Can Craft; when the buyer accepts, it becomes your job.",
}

function T.update()
  if not list then return end
  local search = T.searching()
  local data = {}
  memo = {}
  for i = 1, 3 do data[VIEWS[i]] = T.collect(VIEWS[i]) end
  local NAME = { requests = "My Requests", open = "You Can Craft", jobs = "My Jobs" }
  for i = 1, 3 do
    local v = VIEWS[i]
    local n = v == "open" and table.getn(data[v]) or todoCount(data[v])
    W.views[v]._label:SetText(NAME[v] .. (n > 0 and (" " .. K.GREEN .. "(" .. n .. ")|r") or ""))
    K.markFilter(W.views[v], T.view == v)
  end
  list.sel = T.sel
  list.setVisible(search and ROWS_FULL or ROWS)
  if search then
    local res = form.picker.results
    list.setHeads(K.resultHeads(table.getn(res)))
    list.empty:SetText(table.getn(res) == 0 and (K.GREY .. (EGM.ItemSearch and EGM.ItemSearch.available() and "No tradeable item matches.|r" or "Item list missing.|r")) or "")
    local keep = list.sortKey
    list.sortKey = nil
    list.setData(res)
    list.sortKey = keep
  else
    list.setHeads(nil)
    list.setData(data[T.view])
    list.empty:SetText(table.getn(list.data) == 0 and (K.GREY .. EMPTY[T.view] .. "|r") or "")
    if T.sel and not list.find(T.sel) then T.sel, T.bid, T.bidFor = nil, nil, nil; list.sel = nil end
  end
  local e = T.selected()
  if search then W.detail:Hide() else W.detail:Show() end
  showSteps(e)
  showClaims(e)
  if e then
    local o = e.order
    W.title:SetText(e.qty .. "x " .. K.item(o.item, o.name) .. K.GREY .. "  " .. (o.mats and "crafting fee " or "") .. "|r" .. EGM.Util.money(e.price) .. K.GREY .. " each = |r" .. EGM.Util.money(e.qty * e.price) ..
      (o.state == "open" and (K.GREY .. "   " .. EGM.Util.left(o.exp) .. " left|r") or ""))
    W.next:SetText((e.flow.turn == "you" and (K.GOLD .. "Your turn: |r") or (e.flow.turn == "wait" and (K.GREY .. "Waiting: |r") or "")) .. e.flow.next)
    W.mats:SetText(table.getn(T.claims) == 0 and matLines(e) or "")
  else
    W.title:SetText("")
    W.next:SetText(table.getn(list.data) > 0 and (K.GREY .. "Select an entry to see how far it is and what to do next.|r") or "")
    W.mats:SetText("")
  end
  showBar(e)
  W.status:SetText(statusText(e))
end

-- actions -----------------------------------------------------------------------------------------------------------------------
function T.setView(v)
  T.view = (v == "jobs" or v == "open") and v or "requests"
  T.sel, T.bid, T.bidFor, T.note = nil, nil, nil, nil
  form.note(nil)
  form.picker.endSearch()
  list.top()
  T.update()
end
function T.select(key)
  T.sel, T.bid, T.bidFor, T.claimOff, T.note = key, nil, nil, 0, nil
  form.note(nil)
  T.update()
end
function T.selectClaim(bid) T.bid = bid; T.update() end
local function result(ok, err, good)
  if ok then say(good, false) elseif err then say(tostring(err), true) end
  T.update()
end
function T.main()
  T.update()
  local e = T.selected()
  if not e then return nil, "Select an entry first." end
  local why = mainWhy(e)
  if why then result(nil, why); return nil, why end
  local o, act = e.order, e.flow.act
  if act == "accept" then
    local of = EGM.Orders.offer(T.bid)
    local _, err = A.accept(T.bid, function(id, er)
      if id then T.sel, T.bid, T.bidFor = id, nil, nil end
      result(id, er, "Accepted. " .. (of and of.seller or "The crafter") .. " makes it for you.")
    end)
    if err then result(nil, err) end
  elseif act == "mats" then
    local ok, err = A.sendMats(o.oid, function(done, er) result(done, er, "Sending materials...") end)
    if not ok then result(nil, err) end
  elseif act == "pay" then
    EGM.UI.show(1)
    EGM.UI.Browse.setFilter("view", "incoming")
  elseif act == "claim" then
    local ok, err = A.claim(o.oid, function(bid, er)
      if bid then T.view, T.sel = "jobs", bid end
      result(bid, er, "Claimed. " .. o.buyer .. " was asked to accept.")
    end)
    if not ok then result(nil, err) end
  elseif act == "deliver" then
    T.deliver(e)
  end
  return true
end
function T.deliver(e)
  local o, qty = e.order, e.deliverable
  local rest = A.draftQty(o.oid)
  local retry = rest > 0 and rest <= qty
  A.confirmSend({ oid = o.oid, item = o.item, name = o.name, buyer = o.buyer, price = o.price }, retry and rest or qty, retry, T.update)
  return true
end
function T.second()
  local e, act = T.selected(), W.secondAct
  if not e or not act then return nil end
  if act == "Decline" then
    if not T.bid then return nil end
    local of = EGM.Orders.offer(T.bid)
    local ok, err = EGM.Orders.declineOffer(T.bid)
    T.bid = nil
    result(ok, err, "Declined: " .. (of and of.seller or "?") .. ".")
    return ok, err
  elseif act == "Withdraw" then
    local ok, err = EGM.Orders.withdrawOffer(e.bid)
    if ok then T.sel = nil end
    result(ok, err, "Claim withdrawn.")
    return ok, err
  elseif act == "Other Price" then
    EGM.UI.show(1)
    EGM.UI.Browse.selectOrder(e.order.oid)
    return EGM.UI.Browse.openOffer()
  end
  return T.change(e.order.oid)
end
function T.change(oid)
  local ok, err = EGM.UI.Edit.order(oid, function(id, relisted)
    T.sel = id
    result(id, nil, (relisted and "Relisted: " or "Changed: ") .. K.short(id) .. ".")
  end)
  if not ok then result(nil, err) end
  return ok and true or false
end
function T.extra()
  local e = T.selected()
  if not e then return nil end
  if W.extraAct == "Change" then return T.change(e.order.oid) end
  if W.extraAct == "Got Paid" then
    local ok, err = A.gotPaid(e.order.oid, function(n, er) result(n, er, "Confirmed: you got the gold.") end)
    if not ok then result(nil, err) end
    return ok, err
  end
  if e.role ~= "crafter" then return nil end
  local why = A.deliverWhy(e.order, e.deliverable)
  if why then result(nil, why); return nil, why end
  return T.deliver(e)
end
function T.cancel()
  local e = T.selected()
  if not e or e.role ~= "buyer" then return nil end
  return A.cancel(e.order.oid, function(ok, err) result(ok, err, "Request cancelled.") end)
end

-- building ------------------------------------------------------------------------------------------------------------------------
local function buildDetail(par)
  local d = CreateFrame("Frame", "EGMCraftDetail", par)
  W.detail = d
  d:SetAllPoints(par)
  local line = d:CreateTexture(nil, "ARTWORK")
  line:SetTexture("Interface\\Buttons\\WHITE8X8")
  line:SetVertexColor(1, 0.82, 0, 0.35)
  line:SetWidth(566); line:SetHeight(1)
  line:SetPoint("TOPLEFT", d, "TOPLEFT", 222, -238)
  W.title = K.label(d, "GameFontHighlight", 226, -243, "", 560, "EGMCraftTitle")
  W.steps = {}
  for i = 1, 5 do
    local s = EGM.UI.filterButton(d, "EGMCraftStep" .. i, "", nil, 222 + (i - 1) * 113, -261, function() end)
    s:SetWidth(110); s:SetHeight(18)
    s.label = s._label
    s.label:ClearAllPoints()
    s.label:SetPoint("LEFT", s, "LEFT", 8, 0)
    s.check = s:CreateTexture(nil, "OVERLAY")
    s.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    s.check:SetWidth(16); s.check:SetHeight(16)
    s.check:SetPoint("RIGHT", s, "RIGHT", -2, 0)
    s:SetScript("OnEnter", function() if s.name then K.tip(s, "ANCHOR_TOP", { title = s.name, help = STEP_TIP[s.name] }) end end)
    s:SetScript("OnLeave", K.hideTip)
    W.steps[i] = s
  end
  W.next = K.label(d, "GameFontHighlightSmall", 226, -285, "", 560, "EGMCraftNext")
  W.next:SetHeight(24); W.next:SetJustifyV("TOP")
  W.mats = K.label(d, "GameFontHighlightSmall", 226, -311, "", 560, "EGMCraftMaterials")
  W.mats:SetHeight(48); W.mats:SetJustifyV("TOP")
  W.claims = {}
  local X, CW = { 4, 140, 290, 480 }, { 130, 144, 184, 70 }
  for i = 1, CLAIM_ROWS do
    local r = CreateFrame("Button", "EGMCraftClaim" .. i, d)
    r:SetWidth(560); r:SetHeight(CLAIM_H)
    r:SetPoint("TOPLEFT", d, "TOPLEFT", 222, -309 - (i - 1) * CLAIM_H)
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
    for c = 1, 4 do
      local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("LEFT", r, "LEFT", X[c], 0); fs:SetWidth(CW[c]); fs:SetHeight(12); fs:SetJustifyH("LEFT")
      r.cells[c] = fs
    end
    r.offer = false
    r:SetScript("OnClick", function() if r.offer then T.selectClaim(r.offer.bid) end end)
    r:SetScript("OnEnter", function()
      local of = r.offer
      if not of then return end
      local lines = {}
      if of.mats then table.insert(lines, { "Needs your materials per craft" .. (of.made and (" (makes " .. of.made .. ")") or "") .. ": " .. A.matsText(of.mats), 0.5, 0.8, 1 }) end
      K.tip(r, "ANCHOR_RIGHT", { title = of.seller .. "'s claim", help = "An unanswered claim lapses after 3 days.", lines = lines })
    end)
    r:SetScript("OnLeave", K.hideTip)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function()
      T.claimOff = math.max(0, math.min(math.max(0, table.getn(T.claims) - CLAIM_ROWS), T.claimOff - arg1))
      T.update()
    end)
    r:Hide()
    W.claims[i] = r
  end
  W.status = K.label(par, "GameFontHighlightSmall", 226, -364, "", 560, "EGMCraftStatus")
  W.status:SetHeight(14)
end

local function buildList(par)
  list = K.list({ name = "EGMCraftList", parent = par, x = 219, headY = -51, rowY = -73, cols = COLS, rows = ROWS_FULL, rowH = ROW_H, scrollRight = 792,
    key = function(e) return e.key or ("i" .. e.id) end,
    sort = { name = function(e) return string.lower(e.name or "") end, price = function(e) return e.price or 0 end, qty = function(e) return e.qty or 0 end,
      with = function(e) return string.lower(e.with or "") end, next = function(e) return e.rank or 0 end },
    desc = { price = true, qty = true },
    fill = function(e, cells)
      if not e.order then K.fillResult(e, cells) return end
      local f = e.flow
      cells[1]:SetText(K.item(e.item, e.name))
      cells[2]:SetText(K.cell(e.price))
      cells[3]:SetText(e.qty)
      cells[4]:SetText(e.with ~= "" and K.cut(e.with, 13) or (K.GREY .. "-|r"))
      cells[5]:SetText(((f.turn == "you" and K.GOLD) or (f.turn == "done" and K.GREEN) or K.GREY) .. f.short .. "|r")
    end,
    onSelect = function(id, e)
      if e and not e.order then
        form.set(e.id, e.name)
        form.picker.endSearch()
        T.update()
      else T.select(id) end
    end, tip = rowTip })
  list.setVisible(ROWS)
end

local function buildBar(par)
  W.close = K.close("EGMCraftClose", par)
  W.main = K.bar("EGMCraftMain", par, 126, "Next Step", W.close, 2, { title = "Next Step", help = "Does the next step of the selected entry. Asks first before anything is sent, accepted or paid.",
    extra = function(spec)
      local e = T.selected()
      if e and MAIN[e.flow.act] then spec.title = MAIN[e.flow.act] end
    end }, function() T.main() end)
  W.second = K.bar("EGMCraftSecond", par, 90, "Change", W.main, 0, { title = "Change", extra = function(spec)
    local TIP = { Decline = "Turns this crafter down.", Change = "Changes price, amount or duration of your request.", Relist = "Asks the guild again for what was never delivered.",
      Withdraw = "Takes your claim back while the buyer has not answered it.", ["Other Price"] = "Claims it at a price you set; the buyer decides." }
    spec.title, spec.help = W.secondAct or "", TIP[W.secondAct or ""]
  end }, function() T.second() end)
  W.cancel = K.bar("EGMCraftCancel", par, 118, "Cancel Request", W.second, 0, { title = "Cancel Request", help = "Takes back what is not delivered yet. Asks first when a crafter was accepted." }, function() T.cancel() end)
  W.extra = K.bar("EGMCraftExtra", par, 108, "Change", W.cancel, 0, { title = "Change", extra = function(spec)
    spec.title = W.extraAct or ""
    spec.help = W.extraAct == "Change" and "Changes price, amount or duration of your request." or
      (W.extraAct and string.find(W.extraAct, "^Deliver") and "Mails what you have in your bags by C.O.D.; no claim is needed. Asks first.") or
      A.GOT_PAID
  end }, function() T.extra() end)
end

function T.build(parent)
  K.hooks()
  form = K.form({ name = "EGMCraft", parent = parent, caption = "Request", itemLabel = "Item to craft", button = "Request Crafting", blocks = true, hours = 48,
    tip = { title = "Request Crafting", help = "Asks your guild's crafters to make the item. One with the recipe claims it; you accept, and they deliver by C.O.D." },
    check = { off = "Crafter brings materials", on = "I send the materials",
      offTip = { title = "Crafter brings materials", help = "The price covers everything. Whoever has the finished item may also deliver it." },
      onTip = { title = "I send the materials", help = "The price is only the crafting fee. After you accepted a crafter you mail them the materials." } },
    stats = function(item, add) EGM.UI.statLines("craft", item, add) end,
    onSearch = function() if list then list.top(); T.update() end end,
    onNote = function() if list then T.update() end end,
    sync = function(f) f.priceLabel:SetText(f.checked and "Crafting fee each" or "Price each, with materials") end,
    onPick = function(f, id)
      local p, q = EGM.Orders.lastFor(id)
      f.money.set((not f.checked and p) or 0)
      f.qty:SetText(q or 1)
    end,
    bottom = function() return "Budget: " .. EGM.Util.money(math.max(0, EGM.Budget.available())) end,
    why = function(f)
      local v = f.values()
      local why = EGM.Budget.blocked()
      if why then return why end
      local avail = EGM.Budget.available()
      if v.qty * v.price > avail then return "Not enough free budget: " .. mp(math.max(0, avail)) .. " left after your open orders." end
      return nil
    end,
    ask = function(v)
      return "Ask for " .. v.qty .. "x " .. (v.name or "?") .. " to be made, " .. (v.check and "crafting fee " or "") .. mp(v.price) .. " each = " ..
        mp(v.qty * v.price) .. ", for " .. (v.hours == 168 and "7 days" or (v.hours or "?") .. " hours") .. "?\n\n" ..
        (v.check and "You send the materials after you accept a crafter. " or "The crafter brings the materials. ") .. "You pay by C.O.D. when you take the mail."
    end,
    -- the price in the field belongs to the other kind: a fee never starts from the item's price and the other way round
    onCheck = function(f, v)
      local p = f.picker.item and EGM.Orders.lastFor(f.picker.item)
      f.money.set((not v and p) or 0)
    end,
    submit = function(f, v)
      local oid, err = EGM.Orders.create(v.item, v.name, v.tex, v.stack, v.price, v.qty, v.hours, { craft = true, mats = v.check and true or nil })
      if oid then
        T.view, T.sel, T.bid, T.bidFor = "requests", oid, nil, nil
        f.note("Crafting request " .. K.short(oid) .. " created.")
      end
      return oid, err
    end })
  W.views = {}
  local X = { requests = 222, open = 382, jobs = 542 }
  local TIP = { requests = "What you want made, and who makes it.", open = "Open requests of the guild that you know the recipe for.", jobs = "Your claims, and what you make for others." }
  for i = 1, 3 do
    local v = VIEWS[i]
    local b = K.viewButton(parent, "EGMCraftView" .. i, "", X[v], function() T.setView(v) end)
    b:SetScript("OnEnter", function() K.tip(b, "ANCHOR_TOP", { title = K.plain(b._label:GetText()), help = TIP[v] }) end)
    b:SetScript("OnLeave", K.hideTip)
    W.views[v] = b
  end
  buildList(parent)
  buildDetail(parent)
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

EGM.UI.registerTab(4, T.build, T.refresh, "Auction")
