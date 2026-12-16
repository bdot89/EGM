-- EGM mail: C.O.D. send queue. One stack per mail, one mail at a time, confirmed by MAIL_SEND_SUCCESS.
EGM = EGM or {}
EGM.Mail = EGM.Mail or {}
local M = EGM.Mail

local GAP = 0.6        -- seconds between two mails
local SPLITWAIT = 0.4  -- seconds after a split before attaching
local TIMEOUT = 10     -- seconds without answer -> Unknown

local open = false
local q = nil          -- active series
local status = nil     -- {oid, sent, total, err}
local timer = 0
local phase = nil      -- nil | "gap" | "split" | "await"
local cur = nil        -- current mail

local function fire(n) if EGM.Fire then EGM.Fire(n) end end
local function char() return (EGM.DB and EGM.DB.char) or {} end
local function player() return (EGM.Util and EGM.Util.player and EGM.Util.player()) or UnitName("player") end
local function mp(c) if EGM.Util and EGM.Util.moneyPlain then return EGM.Util.moneyPlain(c) end return tostring(c) end
local function short(id) if EGM.Util and EGM.Util.shortId then return EGM.Util.shortId(id) end return id end

local function stackSize(o)
  local info = EGM.Util and EGM.Util.itemInfo and EGM.Util.itemInfo(o.item)
  local s = (info and info.stack) or o.stack or 1
  s = tonumber(s)
  if not s or s - s ~= 0 or s < 1 then s = 1 end
  s = math.floor(s)
  return s
end

function M.isOpen() return open end
function M.busy() return q ~= nil end
function M.status() return status end

local COD_ERROR = "Cannot deliver: stack C.O.D. exceeds the WoW money limit (2147483647 copper)."

-- preview: array of {qty, cod}, one stack per mail
function M.plan(oid, qty)
  local out = {}
  local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(oid)
  if not o then return out end
  local price
  qty, price = EGM.Util.validAmounts(qty, o.price)
  if not qty then return out end
  local size = stackSize(o)
  if not EGM.Util.stackCOD(math.min(qty, size), price) then return {}, nil, COD_ERROR end
  local rest = qty
  while rest > 0 and table.getn(out) < EGM.Util.PREVIEW_LIMIT do
    local n = rest
    if n > size then n = size end
    local cod = EGM.Util.stackCOD(n, price)
    if not cod then return {}, nil, COD_ERROR end
    table.insert(out, { qty = n, cod = cod })
    rest = rest - n
  end
  return out, math.ceil(qty / size)
end

local function saveDraft(oid, rest)
  local c = char()
  c.drafts = c.drafts or {}
  if rest and rest > 0 then c.drafts[oid] = { qty = rest, at = time() } else c.drafts[oid] = nil end
end

function M.draft(oid)
  local c = char()
  local d = c.drafts and c.drafts[oid]
  if not d or not d.qty or d.qty < 1 then return nil end
  local p = M.plan(oid, d.qty)
  if table.getn(p) == 0 then return nil end
  p.totalQty = d.qty
  return p
end

local function whisper(msg)
  if char().whisper == false then return end
  if EGM.Roster and EGM.Roster.isOnline and EGM.Roster.isOnline(q.buyer) then
    SendChatMessage(msg, "WHISPER", nil, q.buyer)
  end
end

local function finish()
  local s = q
  phase = nil; cur = nil; timer = 0
  if s and s.kind == "mats" then
    -- announced once everything went out; a stopped series keeps the rest as a draft (matsDrafts) for Send Materials
    if not status.err and EGM.Journal and EGM.Journal.emit then
      EGM.Journal.emit("MATS_SENT", { oid = s.oid, to = s.buyer, n = s.sentMails + (s.before or 0) })
    end
    if not status.err and s.sentMails > 0 then
      whisper(string.format("[GuildMarket] Sent the materials for Order #%s (%d mail%s).", short(s.oid), s.sentMails, s.sentMails == 1 and "" or "s"))
    end
  elseif s then
    if not status.err and s.sentMails > 0 then
      whisper(string.format("[GuildMarket] Sent %dx %s via %d C.O.D. mail%s for Order #%s (%s total).",
        s.sentQty, s.name, s.sentMails, s.sentMails == 1 and "" or "s", short(s.oid), mp(s.sentCod)))
    elseif status.err == "Mailbox Full" then
      whisper("[GuildMarket] My mail for Order #" .. short(s.oid) ..
        " could not be sent: your mailbox is full. Please make room, then I will send the rest.")
    end
  end
  q = nil
  fire("SEND")
end

-- stop the series. uncertain = the current mail may or may not have gone out (not in the draft, no SHIP_FAILED)
-- what is still to send of a stopped materials series: the rest of the current material and all later ones
local function saveMatsDraft(rest)
  local c = char()
  c.matsDrafts = c.matsDrafts or {}
  local left = {}
  if rest > 0 then table.insert(left, { item = q.mats[q.mi].item, count = rest }) end
  for i = q.mi + 1, table.getn(q.mats) do table.insert(left, { item = q.mats[i].item, count = q.mats[i].count }) end
  if table.getn(left) > 0 then c.matsDrafts[q.oid] = { mats = left, sent = q.sentMails + (q.before or 0), at = time() } else c.matsDrafts[q.oid] = nil end
end

local function stop(err, uncertain, emitFail)
  local rest = q.remaining
  if uncertain and cur then rest = rest - cur.qty end
  status.err = err
  -- a refused mail keeps its stack in the send slot; take it out so a retry can attach again
  if err ~= "Unknown" and EGM.Util.real("GetSendMailItem") and EGM.Util.real("GetSendMailItem")() then
    EGM.Util.real("ClickSendMailItemButton")()
    if ClearCursor then ClearCursor() end
  end
  if q.kind ~= "mats" then saveDraft(q.oid, rest) else saveMatsDraft(rest) end
  if emitFail and cur and q.kind ~= "mats" and EGM.Journal and EGM.Journal.emit then
    EGM.Journal.emit("SHIP_FAILED", { sid = cur.sid, oid = q.oid, why = err })
  end
  finish()
end

-- pick the bag stack for one mail of up to want units: exact stack, else split a bigger one, else the biggest as is
local function pickStack(item, name, want)
  local stacks, bound = EGM.Bags.stacks(item)
  local exact, bigger, biggest
  for i = 1, table.getn(stacks) do
    local s = stacks[i]
    if s.count == want then
      exact = exact or s
    elseif s.count > want then
      if not bigger or s.count < bigger.count then bigger = s end
    end
    if not biggest or s.count > biggest.count then biggest = s end
  end
  local m = { qty = want, item = item, name = name }
  m.sid = (EGM.Util.newId and EGM.Util.newId()) or tostring(time())
  if exact then
    m.bag, m.slot = exact.bag, exact.slot
  elseif bigger then
    local fb, fs
    if EGM.Bags.freeSlot then fb, fs = EGM.Bags.freeSlot() end
    if not fb then return nil, "Needs 1 free bag slot to split a stack" end
    m.bag, m.slot, m.fbag, m.fslot = bigger.bag, bigger.slot, fb, fs
  elseif biggest then
    -- no stack as large as wanted: send the largest one as is
    m.qty = biggest.count
    m.bag, m.slot = biggest.bag, biggest.slot
  elseif (bound or 0) > 0 then
    return nil, "Only soulbound copies in bags (they cannot be mailed)"
  else
    return nil, "Item not in bags"
  end
  return m
end

-- a reserved order (listing purchase / accepted offer) is delivered only by its seller
local function reservedFor(o)
  if o.seller and o.seller ~= player() then return "Reserved for " .. o.seller end
  -- the buyer sends the materials: only the crafter whose claim was accepted delivers (then the order is reserved for that crafter)
  if o.mats and not o.seller then return "Claim it first: the buyer sends the materials" end
  return nil
end

-- crafting materials: the next stack of the current material (plain mail, no C.O.D.)
local spoofed -- defined before M.deliver
local function prepareMats()
  local mat = q.mats[q.mi]
  local info = EGM.Util.itemInfo(mat.item)
  local name = (info and info.name) or ("Item " .. mat.item)
  -- no cap by stack size: a bag stack is never bigger than the item's stack size, and the size may be unknown here
  local m, err = pickStack(mat.item, name, q.remaining)
  if not m then return nil, err .. " (" .. name .. ")" end
  m.cod = 0
  return m
end

-- choose the stack for the next mail; returns mail table or nil, err
local function prepare()
  if q.kind == "mats" then return prepareMats() end
  local o = EGM.Orders.get(q.oid)
  if not o then return nil, "Order not found" end
  if o.buyer == player() then return nil, "Cannot deliver to your own order" end
  local r = reservedFor(o)
  if r then return nil, r end
  if o.state ~= "open" then return nil, "Order is " .. tostring(o.state) end
  -- what was asked and started: an order that changed on the way (a forged copy replaced by another one) is not served
  if o.price ~= q.price or o.item ~= q.item or o.buyer ~= q.buyer then return nil, "Order changed (price, item or buyer)" end
  if q.remaining > o.open then return nil, "Order changed (only " .. o.open .. " open)" end
  local sp = spoofed(o)
  if sp then return nil, sp end
  local want = q.remaining
  local size = stackSize(o)
  if want > size then want = size end
  local m, err = pickStack(o.item, o.name, want)
  if not m then return nil, err end
  m.cod = EGM.Util.stackCOD(m.qty, o.price)
  if not m.cod then return nil, COD_ERROR end
  return m
end

-- the 1.12 client attaches asynchronously: open the Send Mail tab, put the stack into the slot, then wait (phase
-- "attach") until GetSendMailItem() reports it before setting C.O.D. and sending (2026-11-05: "Could not attach item")
local function sendNow()
  SetSendMailCOD(cur.cod)
  phase = "await"; timer = 0
  -- a reload or crash from here on: this mail may be out, so what a retry would send leaves it out (like the timeout)
  if q.kind == "mats" then saveMatsDraft(q.remaining - cur.qty) else saveDraft(q.oid, q.remaining - cur.qty) end
  if q.kind == "mats" then
    -- no "<oid>/<sid>": never read as a C.O.D. delivery (parseSubject needs the slash)
    SendMail(q.buyer, "EGM mats " .. q.oid .. " " .. cur.qty .. "x " .. cur.name, "ErrorGuildMarket crafting materials")
    return
  end
  local subject = "EGM " .. q.oid .. "/" .. cur.sid .. " " .. cur.qty .. "x " .. cur.name
  SendMail(q.buyer, subject, "ErrorGuildMarket C.O.D. delivery")
end

-- the client's own reason when it refuses the attachment (ERR_MAIL_BOUND_ITEM, ERR_MAIL_QUEST_ITEM, ...), caught while attaching
local attachErr = nil
-- stage: "refused" = the stack came back on the cursor; "unconfirmed" = no attachment reported within 3 s (another mail addon?)
local function attachText(stage)
  if attachErr then return "Could not attach item: " .. attachErr end
  return "Could not attach item (" .. (stage == "refused" and "refused by the client" or "not confirmed by the client") .. ")"
end

local function attachAndSend()
  local b, s = cur.bag, cur.slot
  if cur.fbag then b, s = cur.fbag, cur.fslot end
  local _, count = EGM.Util.real("GetContainerItemInfo")(b, s)
  if not count or count ~= cur.qty then return false, "Item split failed" end
  if SendMailFrame and not SendMailFrame:IsVisible() and MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, 2) end
  if EGM.Util.real("GetSendMailItem") and EGM.Util.real("GetSendMailItem")() then return false, "Send mail already has an attachment" end
  attachErr = nil
  EGM.Util.real("PickupContainerItem")(b, s); if EGM.Bags.forgetSlots then EGM.Bags.forgetSlots() end
  EGM.Util.real("ClickSendMailItemButton")()
  -- refused: the stack goes back; its UI_ERROR_MESSAGE arrives after this script, so the stop waits a moment for the reason
  if CursorHasItem and CursorHasItem() then ClearCursor(); phase = "attachfail"; timer = 0; return true end
  if not GetSendMailItem then sendNow(); return true end
  phase = "attach"; timer = 0
  return true
end

local function nextMail()
  if q.kind == "mats" then
    while q.remaining <= 0 and q.mi < table.getn(q.mats) do q.mi = q.mi + 1; q.remaining = q.mats[q.mi].count end
  end
  if q.remaining <= 0 then finish() return end
  local m, err = prepare()
  if not m then
    cur = nil
    stop(err, false, false)
    return
  end
  cur = m
  if m.fbag then
    EGM.Util.real("SplitContainerItem")(m.bag, m.slot, m.qty)
    EGM.Util.real("PickupContainerItem")(m.fbag, m.fslot); if EGM.Bags.forgetSlots then EGM.Bags.forgetSlots() end
    phase = "split"; timer = 0
  else
    local ok, e = attachAndSend()
    if not ok then stop(e, false, true) end
  end
end

local function sendDone()
  q.remaining = q.remaining - cur.qty
  q.sentQty = q.sentQty + cur.qty
  q.sentCod = q.sentCod + cur.cod
  q.sentMails = q.sentMails + 1
  status.sent = status.sent + 1
  if status.sent > status.total then status.total = status.sent end
  if q.kind == "mats" then
    cur = nil
    fire("SEND")
    if q.remaining > 0 or q.mi < table.getn(q.mats) then phase = "gap"; timer = 0 else finish() end
    return
  end
  if EGM.Journal and EGM.Journal.emit then
    EGM.Journal.emit("SHIP_SENT", { sid = cur.sid, oid = q.oid, seller = player(), buyer = q.buyer,
      item = cur.item, qty = cur.qty, cod = cur.cod })
  end
  cur = nil
  saveDraft(q.oid, q.remaining)
  fire("SEND")
  if q.remaining > 0 then phase = "gap"; timer = 0 else finish() end
end

-- client texts that mean the mail itself was refused; anything else (a macro's "Unknown unit.", full bags, ...) is not about
-- the mail (guild report 2026-11-27: such an error marked a delivered mail as failed and the order was delivered twice)
local MAIL_ERRORS = { "ERR_MAIL_TO_SELF", "ERR_MAIL_TARGET_NOT_FOUND", "ERR_MAIL_REACHED_CAP", "ERR_MAIL_DATABASE_ERROR",
  "ERR_MAIL_WRONG_FACTION", "ERR_NOT_ENOUGH_MONEY", "ERR_PLAYER_WRONG_FACTION" }
local function aboutMail(text)
  local low = string.lower(text or "")
  if string.find(low, "mail", 1, true) or string.find(low, "could not be sent", 1, true) then return true end
  for i = 1, table.getn(MAIL_ERRORS) do
    local g = getglobal and getglobal(MAIL_ERRORS[i])
    if g and g == text then return true end
  end
  return false
end

local function failure(text)
  if not q or phase ~= "await" then return end
  if not aboutMail(text) then return end
  local low = string.lower(text or "")
  local err = text or "Mail failed"
  if string.find(low, "mailbox") and string.find(low, "full") then err = "Mailbox Full"
  -- the client only shows this generic text when the server refuses the mail (a full recipient mailbox on the test realm)
  elseif string.find(low, "could not be sent", 1, true) then err = "Mailbox Full" end
  stop(err, false, true)
end

-- the order's item name is the buyer's text: an expensive item ordered under a cheap item's name must not be sent at the
-- cheap price (security review 2026-11-29). Checked against this client's own name for the item id.
spoofed = function(o)
  local named = o.spoofedName or o.name
  local real = GetItemInfo and GetItemInfo(o.item)
  if type(real) ~= "string" or real == "" then real = o.spoofedName and o.name or nil end
  if real and named and string.lower(real) ~= string.lower(named) then
    return "This order names the item \"" .. named .. "\", but it is " .. real .. ". Not delivered."
  end
  return nil
end
M.spoofed = spoofed

function M.deliver(oid, qty)
  if q then return nil, "Already sending" end
  if not open then return nil, "Open a mailbox first" end
  local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(oid)
  if not o then return nil, "Order not found" end
  qty = EGM.Util.validAmounts(qty, o.price)
  if not qty then return nil, "Invalid quantity or price" end
  local plan, total, err = M.plan(oid, qty)
  if err then return nil, err end
  if table.getn(plan) == 0 then return nil, "Invalid quantity or price" end
  if o.buyer == player() then return nil, "Cannot deliver to your own order" end
  local r = reservedFor(o)
  if r then return nil, r end
  local sp = spoofed(o)
  if sp then return nil, sp end
  if o.state ~= "open" then return nil, "Order is " .. tostring(o.state) end
  if qty > o.open then return nil, "Only " .. o.open .. " still open" end
  if EGM.Bags.count(o.item) < qty then
    local _, bound = EGM.Bags.stacks(o.item)
    if (bound or 0) > 0 then return nil, "Not enough in bags (soulbound copies cannot be mailed)" end
    return nil, "Not enough in bags"
  end
  q = { kind = "cod", oid = oid, buyer = o.buyer, item = o.item, price = o.price, name = o.name, remaining = qty, sentQty = 0, sentCod = 0, sentMails = 0 }
  status = { oid = oid, sent = 0, total = math.ceil(qty / stackSize(o)), err = nil }
  local c = char()
  if c.drafts then c.drafts[oid] = nil end
  phase = "gap"; timer = 0
  fire("SEND")
  return true
end

-- the rest of a stopped materials series, or nil
function M.matsDraft(oid) local d = char().matsDrafts and char().matsDrafts[oid]; return d end

-- crafting order where the buyer sends the materials: mail them (plain mails, one stack each) to the crafter it is
-- reserved for. matsPlan returns {item, name, count, have, mails} per material, and a reason when something is missing.
-- mails needed for count units from the current bag stacks (biggest first, the last one split); at least 1
local function mailsFor(item, count)
  local st = EGM.Bags.stacks(item)
  local sizes = {}
  for i = 1, table.getn(st) do sizes[i] = st[i].count end
  table.sort(sizes, function(a, b) return a > b end)
  local n, rest = 0, count
  for i = 1, table.getn(sizes) do
    if rest <= 0 then break end
    n = n + 1; rest = rest - sizes[i]
  end
  return math.max(1, n)
end

function M.matsPlan(oid)
  local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(oid)
  if not o then return nil, "Order not found" end
  local d = char().matsDrafts and char().matsDrafts[oid]
  local mats = (d and d.mats) or (EGM.Orders.materials and EGM.Orders.materials(o))
  if not mats then return nil, "The crafter's offer has no material list" end
  local out, err = {}, nil
  for i = 1, table.getn(mats) do
    local info = EGM.Util.itemInfo(mats[i].item)
    local have = EGM.Bags.count(mats[i].item)
    local name = (info and info.name) or ("Item " .. mats[i].item)
    table.insert(out, { item = mats[i].item, name = name, count = mats[i].count, have = have, mails = mailsFor(mats[i].item, mats[i].count) })
    if have < mats[i].count and not err then err = "Not enough " .. name .. " in bags (" .. have .. "/" .. mats[i].count .. ")" end
  end
  return out, err
end

function M.sendMats(oid)
  if q then return nil, "Already sending" end
  if not open then return nil, "Open a mailbox first" end
  local o = EGM.Orders and EGM.Orders.get and EGM.Orders.get(oid)
  if not o then return nil, "Order not found" end
  if o.buyer ~= player() then return nil, "Only the buyer sends the materials" end
  if not (o.mats and o.seller) then return nil, "No crafter has this order yet" end
  if o.matsSent then return nil, "Materials already sent" end
  if o.state ~= "open" and o.state ~= "transit" then return nil, "Order is " .. tostring(o.state) end
  local plan, err = M.matsPlan(oid)
  if not plan then return nil, err end
  if err then return nil, err end
  local mats, mails = {}, 0
  for i = 1, table.getn(plan) do table.insert(mats, { item = plan[i].item, count = plan[i].count }); mails = mails + plan[i].mails end
  local d = char().matsDrafts and char().matsDrafts[oid]
  q = { kind = "mats", oid = oid, buyer = o.seller, name = o.name, mats = mats, mi = 1, remaining = mats[1].count,
    sentQty = 0, sentCod = 0, sentMails = 0, before = d and d.sent or 0 }
  if char().matsDrafts then char().matsDrafts[oid] = nil end
  status = { oid = oid, sent = 0, total = mails, err = nil, kind = "mats" }
  phase = "gap"; timer = 0
  fire("SEND")
  return true
end

function M.retry(oid)
  local d = char().drafts and char().drafts[oid]
  if not d or not d.qty or d.qty < 1 then return nil, "No draft" end
  return M.deliver(oid, d.qty)
end

function M._onUpdate(elapsed)
  if not q or not phase then return end
  timer = timer + (elapsed or 0)
  if phase == "gap" then
    if timer >= GAP then timer = 0; phase = nil; nextMail() end
  elseif phase == "split" then
    if timer >= SPLITWAIT then
      local ok, e = attachAndSend()
      if not ok then
        if timer < 2 then return end -- split stack may still be locked, retry briefly
        stop(e, false, true)
      end
    end
  elseif phase == "attachfail" then
    if timer >= 0.5 then stop(attachText("refused"), false, true) end
  elseif phase == "attach" then
    if EGM.Util.real("GetSendMailItem")() then sendNow()
    elseif timer >= 3 then stop(attachText("unconfirmed"), false, true) end
  elseif phase == "await" then
    if timer >= TIMEOUT then stop("Unknown", true, false) end
  end
end

function M._onEvent(ev, a1)
  if ev == "MAIL_SHOW" then
    open = true
    fire("MAIL_SHOW")
    if char().openAtMailbox ~= false and EGM.UI and EGM.UI.show then EGM.UI.show(1, true) end
  elseif ev == "MAIL_CLOSED" then
    open = false
    if q then
      if phase == "await" then stop("Unknown", true, false) else stop("Mailbox closed", false, cur ~= nil) end
    end
    fire("MAIL_CLOSED")
    if EGM.UI and EGM.UI.closeFromMailbox then EGM.UI.closeFromMailbox() end
  elseif ev == "MAIL_SEND_SUCCESS" then
    if q and phase == "await" then sendDone() end
  elseif ev == "MAIL_FAILED" then
    failure("Mail failed")
  elseif ev == "UI_ERROR_MESSAGE" then
    if phase == "split" or phase == "attach" or phase == "attachfail" then attachErr = a1 return end
    failure(a1)
  elseif ev == "CHAT_MSG_SYSTEM" then
    local low = string.lower(a1 or "")
    if string.find(low, "online") or string.find(low, "offline") then return end
    failure(a1)
  end
end

if CreateFrame then
  local f = CreateFrame("Frame", "EGMMailSendFrame")
  f:RegisterEvent("MAIL_SHOW")
  f:RegisterEvent("MAIL_CLOSED")
  f:RegisterEvent("MAIL_SEND_SUCCESS")
  f:RegisterEvent("MAIL_FAILED")
  f:RegisterEvent("UI_ERROR_MESSAGE")
  f:RegisterEvent("CHAT_MSG_SYSTEM")
  f:SetScript("OnEvent", function() EGM.Mail._onEvent(event, arg1) end)
  f:SetScript("OnUpdate", function() EGM.Mail._onUpdate(arg1) end)
end
