-- EGM core: chat notices for what needs you: a new guild order you can deliver (bags + last bank count), a crafting order
-- you know the recipe for, an offer on your order, the answer to your offer, a purchase from your listing, materials sent
-- to you. Collected for 2 seconds and printed as a few lines, so a login sync does not flood the chat.
EGM = EGM or {}
local N = {}
EGM.Notify = N

N.FRESH = 3 * 86400   -- orders older than this are no news (they arrive again with every sync)
N.MAX_LINES = 5
N.DELAY = 2

local pending, pendingN, deliverable = {}, 0, {}
local timer = 0

local function char() return (EGM.DB and EGM.DB.char) or {} end
local function me() return EGM.Util.player() end
local function short(id) return "#" .. EGM.Util.shortId(id) end
local function item(id, name) return EGM.Util.qualityText(id, name or ("Item " .. tostring(id))) end

local function push(kind, text)
  local c = char()
  if kind == "deliver" and c.notifyDeliverable == false then return end
  if kind ~= "deliver" and c.notifyTrade == false then return end
  pendingN = pendingN + 1
  pending[pendingN] = text
  timer = 0
end

-- each order announces itself once per char; the list forgets orders after they expired
local function firstTime(oid, exp)
  local c = char()
  c.notified = c.notified or {}
  if c.notified[oid] then return false end
  c.notified[oid] = exp or (EGM.Util.now() + N.FRESH)
  return true
end
function N.prune()
  local c = char()
  if not c.notified then return end
  local now = EGM.Util.now()
  for oid, exp in pairs(c.notified) do if exp < now then c.notified[oid] = nil end end
end

-- the tab that shows an own order
local function tabOf(oid)
  local o = EGM.Orders.get(oid)
  return o and o.craft and "Craft" or "Buy"
end
local function have(id)
  local bags = EGM.Bags and EGM.Bags.count and EGM.Bags.count(id) or 0
  local bank = EGM.Bags and EGM.Bags.bankCount and EGM.Bags.bankCount(id) or 0
  return bags, bank
end

-- an event that arrived (from a guildmate or a sync) is only queued here, after cheap checks (own events and anything older
-- than FRESH are never news); the queue is evaluated in N.flush with one rebuild of the orders, not one rebuild per event
local queue, queueN = {}, 0
N.QUEUE_MAX = 500
function N.onEvent(ev)
  if type(ev) ~= "table" or type(ev.d) ~= "table" or ev.o == me() then return end
  if ev.t ~= "ORDER_CREATED" and ev.t ~= "OFFER_MADE" and ev.t ~= "OFFER_ANSWER" and ev.t ~= "MATS_SENT" then return end
  if (tonumber(ev.at) or 0) < EGM.Util.now() - N.FRESH then return end
  if ev.t == "ORDER_CREATED" and ev.d.buyer == me() then return end
  if ev.t == "MATS_SENT" and ev.d.to ~= me() then return end
  if queueN >= N.QUEUE_MAX then return end
  queueN = queueN + 1
  queue[queueN] = ev
  timer = 0
end

local function evaluate(ev, name)
  local d = ev.d
  if ev.t == "ORDER_CREATED" then
    local o = EGM.Orders.get(d.oid)
    if not o or o.buyer == name then return end
    if o.seller == name then
      -- only a real purchase from your listing / a real accept of your offer (the claim is checked, not just the field)
      local l = o.lid and EGM.Listings.get(o.lid)
      if EGM.Orders.agreed(o, name) and o.state == "open" and firstTime(o.oid, o.exp) then
        local what = l and "bought" or "accepted your offer:"
        push("trade", o.buyer .. " " .. what .. " " .. o.qty .. "x " .. item(o.item, o.name) .. " at " .. EGM.Util.money(o.price) ..
          " each (Order " .. short(o.oid) .. "). Deliver it at a mailbox.")
      end
      return
    end
    if o.seller or o.state ~= "open" then return end
    if o.prevOrder then return end -- an edit of an order you already heard about
    local bags, bank = have(o.item)
    local craft = o.craft and EGM.Recipes and EGM.Recipes.canCraft(o.item)
    if (bags + bank > 0 or craft) and firstTime(o.oid, o.exp) then
      table.insert(deliverable, { o = o, bags = bags, bank = bank, craft = craft })
    end
  elseif ev.t == "OFFER_MADE" then
    local of = EGM.Orders.offer(d.bid)
    if of and of.buyer == name and of.state == "pending" then
      push("trade", of.seller .. " offers " .. of.qty .. "x " .. item(of.item, of.name) .. " at " .. EGM.Util.money(of.price) ..
        " each (your price " .. EGM.Util.money(of.orderPrice or 0) .. "). Answer it in " .. (tabOf(of.head)) .. ".")
    end
  elseif ev.t == "OFFER_ANSWER" then
    local of = EGM.Orders.offer(d.bid)
    if of and of.seller == name and d.ans == "decline" and of.state == "declined" then
      push("trade", not of.buyer and (ev.o .. " declined your offer.") or of.buyer .. " declined your offer of " .. of.qty .. "x " .. item(of.item, of.name) .. " at " .. EGM.Util.money(of.price) .. ".")
    end
    -- an accept arrives with the reserved ORDER_CREATED, which is announced above
  elseif ev.t == "MATS_SENT" then
    local o = EGM.Orders.get(d.oid)
    if o and o.matsSent and o.seller == name then
      push("trade", ev.o .. " sent you the materials for " .. o.qty .. "x " .. item(o.item, o.name) ..
        " (" .. d.n .. " mail" .. (d.n == 1 and "" or "s") .. ").")
    end
  end
end

local function deliverLine(x)
  local o = x.o
  local where = {}
  if x.bags > 0 then table.insert(where, x.bags .. " in bags") end
  if x.bank > 0 then table.insert(where, x.bank .. " in the bank") end
  if x.craft then table.insert(where, "you can craft it") end
  return o.buyer .. " wants " .. o.open .. "x " .. item(o.item, o.name) .. " at " .. EGM.Util.money(o.price) ..
    (o.craft and " (crafting order)" or "") .. " - " .. table.concat(where, ", ") .. "."
end

function N.flush()
  local q, n, name = queue, queueN, me()
  queue, queueN = {}, 0
  if EGM.Orders then
    for i = 1, n do
      local ok, err = pcall(evaluate, q[i], name)
      if not ok and EGM.debug then EGM.Util.print("notice error: " .. tostring(err)) end
    end
  end
  local lines = {}
  local nd = table.getn(deliverable)
  if nd > 3 then
    table.insert(lines, "You can deliver " .. nd .. " new guild orders - /egm")
  else
    for i = 1, nd do table.insert(lines, deliverLine(deliverable[i])) end
  end
  for i = 1, pendingN do table.insert(lines, pending[i]) end
  pending, pendingN, deliverable = {}, 0, {}
  local shown = math.min(table.getn(lines), N.MAX_LINES)
  for i = 1, shown do EGM.Util.print(lines[i]) end
  if table.getn(lines) > shown then EGM.Util.print("... and " .. (table.getn(lines) - shown) .. " more - /egm") end
  if shown > 0 and char().notifySound ~= false and PlaySound then PlaySound("TellMessage") end
  return lines
end

function N.waiting() return queueN + pendingN + table.getn(deliverable) end

EGM.On("STATE", function(ev) N.onEvent(ev) end)

if CreateFrame then
  local f = CreateFrame("Frame", "EGMNotifyFrame")
  f:SetScript("OnUpdate", function()
    if queueN == 0 and pendingN == 0 and not deliverable[1] then return end
    timer = timer + (arg1 or 0)
    if timer >= N.DELAY then timer = 0; N.flush() end
  end)
end
