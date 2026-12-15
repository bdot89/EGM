-- EGM mail: guild bank autopilot. On the guild bank character (EGM.Bank.isBank) with the autopilot on (char().bankAuto), an open
-- mailbox is worked through without a click, so the bank can run unattended (a bot account opens the mailbox):
--   1. collect: gold and mails without C.O.D. are taken, one at a time (a C.O.D. sent to the bank is never paid here)
--   2. deliver: every agreed purchase reserved for the bank that it has in its bags goes out by C.O.D. (mail/send.lua)
--   3. order list: each buyer who got something this visit gets one plain mail listing their orders with the bank
-- Then it waits; new purchases (STATE) or new mail start it again while the mailbox stays open. /egm bank auto, /egm bank run.
EGM = EGM or {}
local P = {}
EGM.Autopilot = P

P.STEP = 0.7        -- seconds between two actions
P.WAIT = 3          -- seconds an inbox action may take before the next one is tried
P.TRIES = 3         -- the same mail is tried this often per visit, then left
P.POSTAGE = 30      -- copper per mail
P.BODY_MAX = 480    -- characters of one mail text (the client takes 500)

local state = "idle" -- idle | collect | deliver | lists | done
local timer, waitFor = 0, nil
local tries = {}     -- mail signature -> attempts this visit
local skipped = {}   -- oid -> why it was not delivered this visit
local served = {}    -- buyer -> true: got goods this visit, gets an order list
local listed = {}    -- buyer -> true: order list sent this visit
local letter = nil   -- order list mail being sent: { to, at }
local again = false  -- something changed while busy: one more round when done
local totals = { gold = 0, items = 0, mails = 0, lists = 0 } -- this visit (status file)
local round = { gold = 0, items = 0, mails = 0, lists = 0, failed = 0 } -- this round (chat line)
local lastReport = nil

local function char() return (EGM.DB and EGM.DB.char) or {} end
local function me() return EGM.Util.player() end
local function say(s) EGM.Util.print("|cff66ccffBank:|r " .. s) end
local function mailOpen() return EGM.Mail and EGM.Mail.isOpen and EGM.Mail.isOpen() end

function P.enabled() return EGM.Bank and EGM.Bank.isBank() and char().bankAuto == true or false end
function P.setEnabled(on) char().bankAuto = on and true or false end
function P.state() return state end
function P.totals() return totals end
function P.lastReport() return lastReport end

local function reset()
  state, timer, waitFor, letter, again = "idle", 0, nil, nil, false
  tries, skipped, served, listed = {}, {}, {}, {}
  totals = { gold = 0, items = 0, mails = 0, lists = 0 }
  round = { gold = 0, items = 0, mails = 0, lists = 0, failed = 0 }
end
local function add(k, n) totals[k] = (totals[k] or 0) + n; round[k] = (round[k] or 0) + n end
local function skip(oid, why)
  if not skipped[oid] then round.failed = round.failed + 1 end
  skipped[oid] = why
end

-- start (or restart) a round; nothing happens unless this is the bank with the autopilot on and the mailbox is open.
-- fresh = also try again the orders that failed this visit (/egm bank run); a round started by a new purchase does not,
-- so a missing item is not reported again and again.
function P.start(fresh)
  if not P.enabled() or not mailOpen() then return false end
  if fresh then skipped = {}; tries = {} end
  if state == "idle" or state == "done" then
    state, timer, waitFor = "collect", 0, nil
    round = { gold = 0, items = 0, mails = 0, lists = 0, failed = 0 }
    return true
  end
  again = true
  return true
end

-- 1. collect ----------------------------------------------------------------------------------------------------------
local function sig(i)
  local _, _, sender, subject, money, cod, _, hasItem = GetInboxHeaderInfo(i)
  return tostring(sender) .. "|" .. tostring(subject) .. "|" .. tostring(money) .. "|" .. tostring(cod) .. "|" .. tostring(hasItem)
end
-- the next mail to take from: index, "money"|"item" (nil when nothing is left that the bank takes)
function P.nextTake()
  local n = GetInboxNumItems() or 0
  local bagsFull = not EGM.Bags.freeSlot()
  for i = n, 1, -1 do
    local _, _, _, _, money, cod, _, hasItem = GetInboxHeaderInfo(i)
    local s = sig(i)
    if (tries[s] or 0) < P.TRIES and not (cod and cod > 0) then
      if money and money > 0 then return i, "money", s end
      if hasItem and not bagsFull then return i, "item", s end
    end
  end
  return nil
end
local function collectStep()
  if EGM.Mail.payState and EGM.Mail.payState() then return end -- the buyer side's pay queue is still at work
  local i, what, s = P.nextTake()
  if not i then state = "deliver"; return end
  tries[s] = (tries[s] or 0) + 1
  if what == "money" then
    local _, _, _, _, money = GetInboxHeaderInfo(i)
    add("gold", money or 0)
    TakeInboxMoney(i)
  else
    add("items", 1)
    TakeInboxItem(i)
    -- new stock: orders that waited for goods are tried again
    for oid, why in pairs(skipped) do if why == "not in bags" then skipped[oid] = nil end end
  end
  waitFor = "inbox"; timer = 0
end

-- 2. deliver ----------------------------------------------------------------------------------------------------------
-- open orders reserved for the bank that it really agreed to (a real purchase at the buyer's rank price, or its accepted offer)
function P.due()
  local out, name = {}, me()
  local list = EGM.Orders.list()
  for i = 1, table.getn(list) do
    local o = list[i]
    if o.seller == name and o.state == "open" and (o.open or 0) > 0 and not o.overbooked and not o.suspect
      and not skipped[o.oid] and EGM.Orders.agreed(o, name) and (not EGM.Roster.isMember or not EGM.Roster.known() or EGM.Roster.isMember(o.buyer)) then
      table.insert(out, o)
    end
  end
  table.sort(out, function(a, b) if a.created ~= b.created then return a.created < b.created end return a.oid < b.oid end)
  return out
end
local function deliverStep()
  if EGM.Mail.busy() then return end
  local due = P.due()
  for i = 1, table.getn(due) do
    local o = due[i]
    local have = EGM.Bags.count(o.item)
    local qty = math.min(o.open, have)
    if qty < 1 then
      skip(o.oid, "not in bags")
    elseif (GetMoney() or 0) < P.POSTAGE * math.ceil(qty / math.max(1, o.stack or 1)) then
      skip(o.oid, "no gold for the postage")
    else
      local ok, err = EGM.Mail.deliver(o.oid, qty)
      if ok then
        served[o.buyer] = true
        waitFor = "send"; timer = 0
        return
      end
      skip(o.oid, err or "?")
    end
  end
  state = "lists"
end
-- the send queue stopped: a failed order is left for this visit (its rest stays as a draft)
local function sendFinished()
  local st = EGM.Mail.status and EGM.Mail.status()
  if type(st) == "table" then
    add("mails", st.sent or 0)
    if st.err then skip(st.oid, st.err) end
  end
end

-- 3. order lists ------------------------------------------------------------------------------------------------------
local STATE_TEXT = { open = "open", transit = "C.O.D. on its way", filled = "paid", cancelled = "cancelled", expired = "expired" }
-- the text of the order list for one buyer: their orders with the bank that are still running or changed in the last week
function P.orderList(buyer)
  local lines, name, now = {}, me(), EGM.Util.now()
  local list = EGM.Orders.list()
  for i = 1, table.getn(list) do
    local o = list[i]
    -- an open order only when the bank agreed to it (else a 1c order on a forged listing would read as accepted)
    if o.buyer == buyer and o.seller == name and (o.state == "open" or o.state == "transit" or now - (o.created or 0) <= 7 * 86400)
      and (o.state ~= "open" or EGM.Orders.agreed(o, name)) then
      table.insert(lines, "#" .. EGM.Util.shortId(o.oid) .. " " .. o.qty .. "x " .. (o.name or "?") .. " at " .. EGM.Util.moneyPlain(o.price) ..
        ": " .. (STATE_TEXT[o.state] or o.state) .. " (paid " .. (o.paid or 0) .. ", sent " .. (o.transit or 0) .. ", open " .. (o.open or 0) .. ")")
    end
  end
  if table.getn(lines) == 0 then return nil end
  local text = "Your orders with the guild bank:\n"
  for i = 1, table.getn(lines) do
    if string.len(text) + string.len(lines[i]) + 1 > P.BODY_MAX - 40 then text = text .. "... and " .. (table.getn(lines) - i + 1) .. " more (see /egm)"; break end
    text = text .. lines[i] .. "\n"
  end
  return text .. "Pay the C.O.D. mails to receive the goods."
end
local function listsStep()
  if EGM.Mail.busy() then return end
  for buyer in pairs(served) do
    if not listed[buyer] then
      listed[buyer] = true
      local body = P.orderList(buyer)
      if body and (GetMoney() or 0) >= P.POSTAGE then
        if SendMailFrame and not SendMailFrame:IsVisible() and MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, 2) end
        if not (GetSendMailItem and GetSendMailItem()) then
          letter = { to = buyer }
          if SetSendMailCOD then SetSendMailCOD(0) end
          if SetSendMailMoney then SetSendMailMoney(0) end
          SendMail(buyer, "Guild bank: your orders", body)
          waitFor = "letter"; timer = 0
          return
        end
      end
    end
  end
  state = "done"
end

local function report()
  local parts, r = {}, round
  if r.gold > 0 then table.insert(parts, "took " .. EGM.Util.moneyPlain(r.gold)) end
  if r.items > 0 then table.insert(parts, r.items .. " item mail" .. (r.items == 1 and "" or "s")) end
  if r.mails > 0 then table.insert(parts, "sent " .. r.mails .. " C.O.D. mail" .. (r.mails == 1 and "" or "s")) end
  if r.lists > 0 then table.insert(parts, r.lists .. " order list" .. (r.lists == 1 and "" or "s")) end
  if r.failed > 0 then table.insert(parts, r.failed .. " order" .. (r.failed == 1 and "" or "s") .. " not delivered (/egm bank status)") end
  round = { gold = 0, items = 0, mails = 0, lists = 0, failed = 0 }
  lastReport = { at = EGM.Util.now(), totals = totals, skipped = skipped }
  if table.getn(parts) > 0 then say(table.concat(parts, ", ") .. ".") end
  -- for the program that runs the bank account: a file it can read (SuperWoW)
  if ExportFile then
    local out = { "EGM-BANK 1", "at=" .. lastReport.at, "gold=" .. totals.gold, "items=" .. totals.items, "mails=" .. totals.mails, "lists=" .. totals.lists }
    for oid, why in pairs(skipped) do table.insert(out, "skipped=" .. oid .. " " .. tostring(why)) end
    pcall(ExportFile, "egm_bank_status", table.concat(out, "\n"))
  end
end
function P.skipped() return skipped end

-- driver ----------------------------------------------------------------------------------------------------------------
function P.tick(dt)
  if state == "idle" or state == "done" then return end
  if not mailOpen() or not P.enabled() then reset(); return end
  timer = timer + (dt or 0)
  if waitFor == "inbox" then
    if timer < P.WAIT then return end
    waitFor = nil -- no answer: the next step looks again (the mail's tries count it)
  elseif waitFor == "send" then
    if EGM.Mail.busy() then return end
    waitFor = nil; sendFinished()
  elseif waitFor == "letter" then
    if timer < 10 then return end
    waitFor, letter = nil, nil -- no answer: not sent again this visit
  end
  if timer < P.STEP then return end
  timer = 0
  if state == "collect" then collectStep()
  elseif state == "deliver" then deliverStep()
  elseif state == "lists" then listsStep() end
  if state == "done" then
    report()
    if again then again = false; state = "collect" end
  end
end

function P.onEvent(ev)
  if ev == "MAIL_SHOW" then
    reset()
    if P.enabled() then state = "collect"; timer = -2 end -- the inbox list needs a moment after opening
  elseif ev == "MAIL_CLOSED" then
    if state ~= "idle" and state ~= "done" then report() end
    reset()
  elseif ev == "MAIL_INBOX_UPDATE" then
    if waitFor == "inbox" then waitFor = nil; timer = 0
    elseif state == "done" then P.start() end
  elseif ev == "MAIL_SEND_SUCCESS" then
    if waitFor == "letter" then add("lists", 1); waitFor, letter, timer = nil, nil, 0 end
  elseif ev == "MAIL_FAILED" then
    if waitFor == "letter" then waitFor, letter, timer = nil, nil, 0 end
  end
end

-- a new purchase while the mailbox is open
if EGM.On then EGM.On("STATE", function() if state == "done" then P.start() end end) end

if CreateFrame then
  local f = CreateFrame("Frame", "EGMBankAutopilotFrame")
  f:RegisterEvent("MAIL_SHOW")
  f:RegisterEvent("MAIL_CLOSED")
  f:RegisterEvent("MAIL_INBOX_UPDATE")
  f:RegisterEvent("MAIL_SEND_SUCCESS")
  f:RegisterEvent("MAIL_FAILED")
  f:SetScript("OnEvent", function() EGM.Autopilot.onEvent(event) end)
  f:SetScript("OnUpdate", function()
    local ok, err = pcall(EGM.Autopilot.tick, arg1)
    if not ok then
      char().lastError = { at = time(), where = "autopilot", err = tostring(err) }
      say("|cffff2020stopped:|r " .. tostring(err))
      reset()
    end
  end)
end
