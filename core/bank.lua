-- EGM core: guild bank. A character marked as the guild bank lists goods at the median of aux's daily AH minimums, with a
-- discount per guild rank. The discounts travel with the listing (LIST_CREATED field "disc", text "rank:pct,..."), so every
-- client works out the same price for a buyer from its own guild roster.
-- Settings: bankOn (per char) = this char is the guild bank; bankDisc = { [rank index] = percent off } (0 = guild master),
-- shared by all chars of the account in the guild (see Bk.discounts).
EGM = EGM or {}
local Bk = {}
EGM.Bank = Bk

Bk.MAX_PCT = 90           -- a discount never takes the price below a tenth
Bk.MAX_RANK = 9           -- 1.12 guilds have rank indexes 0 (guild master) to 9
Bk.MIN_POINTS = 3         -- aux days needed before the median says anything
Bk.MAX_AGE = 3 * 86400    -- newest aux day may be this old, else the bank does not price the item (scan with aux)

local function char() return (EGM.DB and EGM.DB.char) or {} end
local function int(v, lo, hi)
  v = tonumber(v)
  if not v or v ~= v or v == math.huge or v == -math.huge or v ~= math.floor(v) or v < lo or v > hi then return nil end
  return v
end

-- settings ------------------------------------------------------------------------------------------------------
-- Only characters an officer named in the Guild Information ("EGM bank: Name, Name") count as the guild bank: anyone else's
-- discounts are ignored by every client, so no member can pose as the bank.
function Bk.listed(name)
  local R = EGM.Roster
  return R and R.isBankChar and R.isBankChar(name) or false
end
function Bk.isBank() return char().bankOn == true and Bk.listed(EGM.Util.player()) end
-- a listing of a guild bank character with rank discounts; nil while the roster is not read yet
function Bk.official(l)
  if not (l and l.disc) then return false end
  local R = EGM.Roster
  if not (R and R.known and R.known()) then return nil end
  return Bk.listed(l.seller)
end
Bk.NOT_LISTED = "This character is not named as a guild bank character. An officer adds it to the Guild Information: a line \"EGM bank: Name, Name\"."
function Bk.setBank(on) char().bankOn = on and true or false; if EGM.Fire then EGM.Fire("STATE") end end
-- The discounts are shared by every char of the account in the same guild (EGM_DB, per realm and guild), so all bank
-- chars list at the same rank prices. Until the guild is known they stay on the char; they move over (filling only ranks
-- the shared table has no value for) as soon as it is.
function Bk.discounts()
  local c = char()
  local g = EGM.DB and EGM.DB.guildShared and EGM.DB.guildShared()
  if not g then
    if type(c.bankDisc) ~= "table" then c.bankDisc = {} end
    return c.bankDisc
  end
  if type(g.bankDisc) ~= "table" then g.bankDisc = {} end
  if type(c.bankDisc) == "table" then
    for r, p in pairs(c.bankDisc) do if g.bankDisc[r] == nil then g.bankDisc[r] = p end end
    c.bankDisc = nil
  end
  return g.bankDisc
end
-- pct nil or 0 removes the rank's discount
function Bk.setDiscount(rank, pct)
  rank = int(rank, 0, Bk.MAX_RANK)
  if not rank then return nil, "Rank must be a number from 0 (guild master) to " .. Bk.MAX_RANK .. "." end
  if pct == nil then pct = 0 end
  pct = int(pct, 0, Bk.MAX_PCT)
  if not pct then return nil, "Discount must be a whole percent from 0 to " .. Bk.MAX_PCT .. "." end
  Bk.discounts()[rank] = pct > 0 and pct or nil
  return true
end

-- wire form -----------------------------------------------------------------------------------------------------
-- table -> "0:30,1:20" (sorted by rank, zero discounts left out); nil when there is no discount
function Bk.encode(disc)
  if type(disc) ~= "table" then return nil end
  local out = {}
  for r = 0, Bk.MAX_RANK do
    local p = int(disc[r], 0, Bk.MAX_PCT)
    if p and p > 0 then table.insert(out, r .. ":" .. p) end
  end
  if table.getn(out) == 0 then return nil end
  return table.concat(out, ",")
end
-- "0:30,1:20" -> { [0] = 30, [1] = 20 }; nil for anything malformed (the whole field is dropped, never the listing)
function Bk.parse(s)
  if type(s) ~= "string" or s == "" or string.len(s) > 60 or string.find(s, "[^%d:,]") then return nil end
  local out, n = {}, 0
  for part in string.gfind(s, "[^,]+") do
    local _, _, r, p = string.find(part, "^(%d+):(%d+)$")
    r, p = int(r, 0, Bk.MAX_RANK), int(p, 1, Bk.MAX_PCT)
    if not r or not p or out[r] then return nil end
    out[r] = p
    n = n + 1
  end
  if n == 0 then return nil end
  return out
end

-- prices --------------------------------------------------------------------------------------------------------
-- unit price after pct off: whole copper, rounded down, at least 1
function Bk.priceAt(base, pct)
  pct = pct or 0
  return math.max(1, math.floor(base * (100 - pct) / 100))
end
-- percent off for this buyer on listing l: 0 without a discount or rank; nil = the guild roster is not read yet
function Bk.pctFor(l, name)
  if not (l and l.disc) then return 0 end
  local R = EGM.Roster
  if not (R and R.known and R.known()) then return nil end
  if not Bk.listed(l.seller) then return 0 end
  local r = R.rankIndex and R.rankIndex(name)
  if not r then return 0 end
  return l.disc[r] or 0
end
-- what this buyer pays per unit on listing l (the full price while the roster is unknown)
function Bk.priceFor(l, name)
  if not l then return nil end
  return Bk.priceAt(l.price, Bk.pctFor(l, name) or 0)
end
-- a purchase at price p by buyer counts for listing l: the full price, or a listed discount up to the buyer's own.
-- While the roster is unknown every listed discount counts (it settles when the roster comes in: ROSTER rebuilds orders).
-- A smaller discount than the buyer's is fine: the rank may have changed after the purchase; paying more never harms the bank.
function Bk.fits(l, p, buyer)
  if p == l.price then return true end
  if not l.disc then return false end
  -- discounts of a char that is not a named bank character never count
  if Bk.official(l) == false then return false end
  local mine = Bk.pctFor(l, buyer)
  for _, pct in pairs(l.disc) do
    if (mine == nil or pct <= mine) and Bk.priceAt(l.price, pct) == p then return true end
  end
  return false
end

-- AH base price: median of aux's daily minimums (up to 11 days). Returns price, days, age of the newest day (seconds);
-- or nil, reason.
local function median(vals)
  table.sort(vals)
  local n = table.getn(vals)
  if math.mod(n, 2) == 1 then return vals[(n + 1) / 2] end
  return math.floor((vals[n / 2] + vals[n / 2 + 1]) / 2)
end
Bk.median = median
function Bk.basePrice(item)
  item = tonumber(item)
  if not item then return nil, "Unknown item." end
  local h = EGM.Util and EGM.Util.ahAPI and EGM.Util.ahAPI()
  if not h then return nil, "aux-addon is not loaded on this character." end
  local ok, pts = pcall(h.data_points, item .. ":0")
  if not ok or type(pts) ~= "table" then return nil, "aux has no history for this item." end
  local vals, newest = {}, nil
  for i = 1, table.getn(pts) do
    local p = pts[i]
    local v = type(p) == "table" and tonumber(p.value)
    if v and v >= 1 and v <= EGM.Util.MAX_MONEY then
      table.insert(vals, math.floor(v))
      local t = tonumber(p.time)
      if t and (not newest or t > newest) then newest = t end
    end
  end
  local n = table.getn(vals)
  if n < Bk.MIN_POINTS then return nil, "aux knows only " .. n .. " day(s) of prices for this item (needs " .. Bk.MIN_POINTS .. ")." end
  local age = math.max(0, EGM.Util.now() - (newest or 0))
  if age > Bk.MAX_AGE then return nil, "aux's newest price for this item is " .. EGM.Util.ahAgeText(age) .. " old: scan the AH with aux first." end
  return median(vals), n, age
end

-- the discount field for a new listing of this char (nil unless it is the bank)
function Bk.listingDisc() if Bk.isBank() then return Bk.encode(Bk.discounts()) end return nil end

-- list an item at the AH median with the bank's discounts
function Bk.list(item, qty, hours)
  if not Bk.listed(EGM.Util.player()) then return nil, Bk.NOT_LISTED end
  if not Bk.isBank() then return nil, "This character is not the guild bank (/egm bank on)." end
  local price, why = Bk.basePrice(item)
  if not price then return nil, why end
  local info = EGM.Util.itemInfo(item)
  return EGM.Listings.create(item, info and info.name, info and info.tex, info and info.stack, price, qty, hours or 168)
end

-- /egm bank ... ---------------------------------------------------------------------------------------------------
local function say(s) EGM.Util.print(s) end
local function rankName(r)
  local names = EGM.Roster and EGM.Roster.rankNames and EGM.Roster.rankNames() or {}
  return names[r] and (names[r] .. " (" .. r .. ")") or ("rank " .. r)
end
local function itemOf(s)
  if not s then return nil end
  local _, _, id = string.find(s, "item:(%d+)")
  return tonumber(id or s)
end
local function status()
  local named = EGM.Roster and EGM.Roster.bankChars and EGM.Roster.bankChars() or {}
  say("Guild bank characters (Guild Information): " .. (table.getn(named) > 0 and table.concat(named, ", ") or "none named"))
  if not Bk.listed(EGM.Util.player()) then say("|cffff8040" .. Bk.NOT_LISTED .. "|r") end
  say("Guild bank: " .. (Bk.isBank() and "|cff20ff20on|r" or "off") .. ". Discounts per rank:")
  local names = EGM.Roster and EGM.Roster.rankNames and EGM.Roster.rankNames() or {}
  local d, any = Bk.discounts(), false
  for r = 0, Bk.MAX_RANK do
    if names[r] or d[r] then say("  " .. rankName(r) .. ": " .. (d[r] or 0) .. "% off"); any = true end
  end
  if not any then say("  none set") end
  local P = EGM.Autopilot
  say("Mailbox autopilot: " .. ((P and P.enabled()) and "|cff20ff20on|r" or "off") .. (P and P.state() ~= "idle" and (" (" .. P.state() .. ")") or ""))
  local skipped = P and P.skipped() or {}
  for oid, why in pairs(skipped) do
    local o = EGM.Orders.get(oid)
    say("  not delivered: #" .. EGM.Util.shortId(oid) .. (o and (" " .. o.open .. "x " .. (o.name or "?") .. " for " .. o.buyer) or "") .. ": " .. tostring(why))
  end
  say("/egm bank on|off, /egm bank rank <0-9> <percent>, /egm bank price <item>, /egm bank list <item> <qty> [24|48|168], /egm bank auto on|off, /egm bank run")
end
function Bk.slash(rest)
  local args = {}
  for w in string.gfind(rest or "", "%S+") do table.insert(args, w) end
  local cmd = args[1]
  if not cmd then return status() end
  if cmd == "on" or cmd == "off" then
    Bk.setBank(cmd == "on")
    if EGM.Options and EGM.Options.refresh then EGM.Options.refresh() end
    return status()
  elseif cmd == "rank" then
    local ok, err = Bk.setDiscount(args[2], args[3])
    if not ok then return say(err) end
    if EGM.Options and EGM.Options.refresh then EGM.Options.refresh() end
    say(rankName(tonumber(args[2])) .. ": " .. (tonumber(args[3]) or 0) .. "% off. New bank listings carry it; open ones keep theirs until changed.")
  elseif cmd == "auto" then
    if args[2] ~= "on" and args[2] ~= "off" then return status() end
    EGM.Autopilot.setEnabled(args[2] == "on")
    if EGM.Options and EGM.Options.refresh then EGM.Options.refresh() end
    if args[2] == "on" and not Bk.isBank() then say("The autopilot only runs on the guild bank: /egm bank on.") end
    if args[2] == "on" then EGM.Autopilot.start(true) end
    return status()
  elseif cmd == "run" then
    if not EGM.Autopilot.enabled() then return say("Turn the autopilot on first: /egm bank auto on.") end
    if not EGM.Autopilot.start(true) then return say("Open a mailbox first.") end
    say("Working through the mailbox.")
  elseif cmd == "status" then
    return status()
  elseif cmd == "price" then
    local item = itemOf(args[2])
    local price, n = Bk.basePrice(item)
    if not price then return say(n) end
    say("AH median (" .. n .. " days): " .. EGM.Util.moneyPlain(price))
    local d = Bk.discounts()
    for r = 0, Bk.MAX_RANK do if d[r] then say("  " .. rankName(r) .. ": " .. EGM.Util.moneyPlain(Bk.priceAt(price, d[r]))) end end
  elseif cmd == "list" then
    local lid, err = Bk.list(itemOf(args[2]), tonumber(args[3]), tonumber(args[4]))
    if not lid then return say(err) end
    say("Listed at the AH median. Listing " .. EGM.Util.shortId(lid) .. ".")
  else
    status()
  end
end
