-- EGM core: guild bank alerts in the chat (21 Dec 2026, user: "Make our discord bot tell them in game ... how to use the
-- bank every now and then" and "Add different alerts all make sense to our bank system"). The guild bot cannot say them
-- in game, so every EGM builds them from its own synced journal: what the bank is buying, what guildmates want, what
-- ends soon, what the bank has for sale, plus how-to tips. One line every N.EVERY seconds (first one N.FIRST after
-- login), in turn; an alert with nothing to say is skipped. Off with the "Guild bank alerts" option or /egm tips off.
EGM = EGM or {}
local T = {}
EGM.Tips = T

T.FIRST = 10 * 60
T.EVERY = 45 * 60
T.SOON = 24 * 3600
T.MAX_ITEMS = 4

local nextAt, index

local function char() return (EGM.DB and EGM.DB.char) or {} end
local function isBank(name) return EGM.Roster and EGM.Roster.isBankChar and EGM.Roster.isBankChar(name) or false end
local function gold(c) return EGM.Util.moneyPlain(c or 0) end
local function now() return EGM.Util.now() end

-- "a, b, c and 2 more"
local function join(parts)
  local n = table.getn(parts)
  if n == 0 then return nil end
  local out = {}
  for i = 1, math.min(n, T.MAX_ITEMS) do table.insert(out, parts[i]) end
  local text = table.concat(out, ", ")
  if n > T.MAX_ITEMS then text = text .. " and " .. (n - T.MAX_ITEMS) .. " more" end
  return text
end

local function openOrders(filter)
  local out = {}
  local list = EGM.Orders and EGM.Orders.list and EGM.Orders.list() or {}
  local t = now()
  for i = 1, table.getn(list) do
    local o = list[i]
    if o.state == "open" and (o.open or 0) > 0 and not o.suspect and (o.exp or 0) > t and filter(o) then table.insert(out, o) end
  end
  return out
end

local function orderText(o, who)
  return (o.name or "?") .. " x" .. o.open .. " at " .. gold(o.price) .. (who and (" for " .. o.buyer) or "")
end

-- what the guild bank buys, biggest gold first
function T.bankBuying()
  local l = openOrders(function(o) return isBank(o.buyer) end)
  table.sort(l, function(a, b) return a.open * (a.price or 0) > b.open * (b.price or 0) end)
  local parts = {}
  for i = 1, table.getn(l) do table.insert(parts, orderText(l[i])) end
  local s = join(parts)
  return s and ("|cff20ff20The guild bank is buying:|r " .. s .. ". Sell it: Browse > Sell to Orders > Deliver.")
end

-- what guildmates want (not your own orders), newest first
function T.memberOrders()
  local me = EGM.Util.player()
  local l = openOrders(function(o) return not isBank(o.buyer) and o.buyer ~= me end)
  table.sort(l, function(a, b) return (a.created or 0) > (b.created or 0) end)
  local parts = {}
  for i = 1, table.getn(l) do table.insert(parts, orderText(l[i], true)) end
  local s = join(parts)
  return s and ("|cffffd100Guildmates want:|r " .. s .. ". Got some? Browse > Sell to Orders.")
end

-- orders that end within a day
function T.endingSoon()
  local me, t = EGM.Util.player(), now()
  local l = openOrders(function(o) return o.buyer ~= me and o.exp - t < T.SOON end)
  table.sort(l, function(a, b) return a.exp < b.exp end)
  local parts = {}
  for i = 1, table.getn(l) do table.insert(parts, orderText(l[i]) .. " (" .. EGM.Util.left(l[i].exp) .. ")") end
  local s = join(parts)
  return s and ("|cffff8040Ending soon:|r " .. s .. ". Last chance to deliver!")
end

-- a few things the bank has for sale, different ones each time
function T.bankStock()
  local list = EGM.Listings and EGM.Listings.list and EGM.Listings.list() or {}
  local l, t = {}, now()
  for i = 1, table.getn(list) do
    local x = list[i]
    if x.state == "open" and (x.avail or 0) > 0 and not x.suspect and (x.exp or 0) > t and isBank(x.seller) then table.insert(l, x) end
  end
  local n = table.getn(l)
  if n == 0 then return nil end
  local parts, start = {}, math.random(n)
  for k = 0, math.min(n, T.MAX_ITEMS) - 1 do
    local x = l[math.mod(start + k - 1, n) + 1]
    table.insert(parts, (x.name or "?") .. " x" .. x.avail)
  end
  return "|cff69ccf0The guild bank has for sale:|r " .. table.concat(parts, ", ") .. (n > T.MAX_ITEMS and (" and " .. (n - T.MAX_ITEMS) .. " more") or "") ..
    ". Members pay less by rank: Browse, kind Bank."
end

T.HOWTO = {
  "Sell to the guild bank: Browse > Sell to Orders. Lines marked Bank are what it buys; press Deliver and the gold comes back by C.O.D. mail.",
  "The guild bank sells at a discount for your rank: Browse shows its stock (kind Bank), buy with one click and pay the C.O.D. mail.",
  "While the bank is buying, Sell to Orders glows gold with a coin. Look there before you vendor or auction your mats!",
  "Need something? Make a buy order on the Buy tab: every guildmate with EGM sees it, and the guild bank may fill it too.",
}

-- the rotation: live alerts first, a how-to tip in between
T.ROTATION = {
  T.bankBuying, function() return T.HOWTO[1] end, T.memberOrders, T.bankStock, function() return T.HOWTO[3] end,
  T.endingSoon, T.bankBuying, function() return T.HOWTO[2] end, T.memberOrders, function() return T.HOWTO[4] end,
}

function T.enabled() return char().notifyBank ~= false end

-- the next alert with something to say (nil when none has)
function T.next()
  local n = table.getn(T.ROTATION)
  index = index or 0
  for k = 1, n do
    index = math.mod(index, n) + 1
    local ok, text = pcall(T.ROTATION[index])
    if ok and text then return text end
  end
  return nil
end

function T.show(text)
  if text and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff8000[Guild Bank]|r " .. text) end
end

function T.update(t)
  if not nextAt then nextAt = t + T.FIRST; return end
  if t < nextAt then return end
  nextAt = t + T.EVERY
  if T.enabled() and (not IsInGuild or IsInGuild()) then T.show(T.next()) end
end

-- /egm tips [on|off|now]
function T.slash(arg)
  local c = char()
  if arg == "off" then c.notifyBank = false
  elseif arg == "on" then c.notifyBank = true
  elseif arg == "now" or arg == "" then T.show(T.next() or "Nothing to tell about the guild bank right now.") return end
  T.show("Alerts " .. (T.enabled() and "on" or "off") .. " (one every " .. math.floor(T.EVERY / 60) .. " minutes). /egm tips now shows the next one.")
end
