-- EGM core: namespace, callbacks, money, ids, item helpers (Lua 5.0)
EGM = EGM or {}
-- The released number. Test builds keep it: every client tells the guild its version (HI/PING) and older clients then
-- announce "a newer version is available", so the number goes up only with the Gitea release (EGM.toc, README too).
EGM.VERSION = "0.4.0"
EGM.NO_GUILD = "Join a guild to use ErrorGuildMarket"
EGM.PROTO = 1

local U = {}
EGM.Util = U

U.PREVIEW_LIMIT = 12
U.MAX_MONEY = 2147483647
U.MONEY_LIMIT_ERROR = "Order total exceeds the WoW money limit (2147483647 copper)."
function U.finite(n)
  n = tonumber(n)
  return n and n - n == 0 and n or nil
end
-- Local creation/delivery inputs; journal compatibility is checked separately.
function U.validAmounts(qty, money)
  qty, money = U.finite(qty), U.finite(money)
  if qty and qty >= 1 and qty == math.floor(qty) and money and money >= 0 then
    return qty, money
  end
  return nil
end
-- Divide before multiplying, so even a finite unit price cannot overflow.
function U.stackCOD(qty, price)
  qty, price = U.validAmounts(qty, price)
  if not qty or price > U.MAX_MONEY / qty then return nil end
  return qty * price
end

-- internal callbacks ------------------------------------------------------------------------------
local callbacks = {}
function EGM.On(name, fn)
  if not callbacks[name] then callbacks[name] = {} end
  table.insert(callbacks[name], fn)
end
function EGM.Fire(name, a1, a2, a3)
  local list = callbacks[name]
  if not list then return end
  for i = 1, table.getn(list) do
    local ok, err = pcall(list[i], a1, a2, a3)
    if not ok and EGM.debug and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("ErrorGuildMarket error in " .. name .. ": " .. tostring(err)) end
  end
end

-- Coalescing (0.3.2): EGM.Soon(fn, delay) returns a function that, however often it is called, runs fn ONCE, <delay> seconds
-- (default: the next frame) after the first call. A sync brings hundreds of journal events a second and one loot fires
-- BAG_UPDATE for every bag: listeners that only repaint or recount need to do it once per burst, not once per event.
-- The driver frame is hidden (no OnUpdate cost) while nothing is waiting.
local soonList, soonN, soonDriver = {}, 0, nil
local function soonTick()
  local now, i = GetTime(), 1
  while i <= soonN do
    local s = soonList[i]
    if now >= s.due then
      s.waiting = false
      soonList[i] = soonList[soonN]; soonList[soonN] = nil; soonN = soonN - 1
      local ok, err = pcall(s.fn)
      if not ok and EGM.debug and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("ErrorGuildMarket error (soon): " .. tostring(err)) end
    else
      i = i + 1
    end
  end
  if soonN == 0 and soonDriver then soonDriver:Hide() end
end
function EGM.Soon(fn, delay)
  local s = { fn = fn, delay = delay or 0, waiting = false }
  return function()
    if s.waiting then return end
    if not (CreateFrame and GetTime) then fn(); return end -- outside the game (tests): at once
    if not soonDriver then
      soonDriver = CreateFrame("Frame", "EGMSoonFrame")
      soonDriver:SetScript("OnUpdate", soonTick)
    end
    s.waiting = true; s.due = GetTime() + s.delay
    soonN = soonN + 1; soonList[soonN] = s
    soonDriver:Show()
  end
end

-- UI scale ----------------------------------------------------------------------------------------
U.SCALE_MIN, U.SCALE_MAX, U.SCALE_STEP, U.SCALE_DEFAULT = 0.7, 1.3, 0.05, 1
-- clamp to [MIN, MAX] and snap to STEP; anything that is not a number falls back to the default
function U.clampScale(s)
  s = tonumber(s)
  if not s then return U.SCALE_DEFAULT end
  if s < U.SCALE_MIN then s = U.SCALE_MIN elseif s > U.SCALE_MAX then s = U.SCALE_MAX end
  s = math.floor(s / U.SCALE_STEP + 0.5) * U.SCALE_STEP
  return math.floor(s * 100 + 0.5) / 100
end
-- saved value (EGM_CharDB.ui.scale), clamped; default when unset
function U.getScale()
  local c = EGM.DB and EGM.DB.char
  return U.clampScale(c and c.ui and c.ui.scale)
end
-- clamp + save; returns the stored value
function U.saveScale(s)
  s = U.clampScale(s)
  local c = EGM.DB and EGM.DB.char
  if c then c.ui = c.ui or {}; c.ui.scale = s end
  return s
end

-- money -------------------------------------------------------------------------------------------
local function parts(c)
  c = math.floor(tonumber(c) or 0)
  if c < 0 then c = 0 end
  return math.floor(c / 10000), math.floor(math.mod(c, 10000) / 100), math.mod(c, 100)
end
function U.moneyPlain(c)
  local g, s, k = parts(c)
  local out = ""
  if g > 0 then out = g .. "g" end
  if s > 0 or (g > 0 and k > 0) then out = out .. (out ~= "" and " " or "") .. s .. "s" end
  if k > 0 then out = out .. (out ~= "" and " " or "") .. k .. "c" end
  if out == "" then out = "0c" end
  return out
end
function U.money(c)
  local g, s, k = parts(c)
  local out = ""
  local function add(v, suffix, color)
    out = out .. (out ~= "" and " " or "") .. "|cffffffff" .. v .. "|r|c" .. color .. suffix .. "|r"
  end
  if g > 0 then add(g, "g", "ffffd700") end
  if s > 0 or (g > 0 and k > 0) then add(s, "s", "ffc7c7cf") end
  if k > 0 then add(k, "c", "ffeda55f") end
  if out == "" then add(0, "c", "ffeda55f") end
  return out
end

-- AH price hint (optional aux-addon) ---------------------------------------------------------------------
-- aux keeps, per item key "id:suffix": today's lowest unit buyout seen (market_value, reset at midnight) and up to 11 daily
-- minimums (data_points, newest first, time = day end). Read lazily at call time (aux loads after EGM); no scan is started.
-- Tests replace U.ahAPI. Returns { kind = "today"|"last", price = copper per unit, age = seconds (last only), points = n } or nil.
function U.ahAPI()
  local g = getfenv(0)
  if type(g.aux) ~= "table" or type(g.require) ~= "function" then return nil end
  local ok, h = pcall(g.require, "aux.core.history")
  if ok and type(h) == "table" and h.market_value and h.data_points then return h end
  return nil
end
function U.ahLookup(id)
  id = tonumber(id); if not id then return nil end
  local ok, res = pcall(function()
    local h = U.ahAPI(); if not h then return nil end
    local key = id .. ":0"
    local pts = h.data_points(key) or {}
    local n = table.getn(pts)
    local cur = tonumber(h.market_value(key))
    if cur and cur > 0 then return { kind = "today", price = cur, points = n } end
    local p = pts[1]
    if p and tonumber(p.value) and tonumber(p.value) > 0 then
      return { kind = "last", price = tonumber(p.value), age = math.max(0, U.now() - (tonumber(p.time) or U.now())), points = n }
    end
    return nil
  end)
  if not ok then res = nil end
  -- (16 Dec 2026) no scan of today: the guild bot's AH median (comm/ahshare.lua) comes before an older aux record, and
  -- stands in when aux has nothing or is not installed. kind "guild": points = AH offers behind the median.
  if res and res.kind == "today" then return res end
  local g = EGM.AHShare and EGM.AHShare.get and EGM.AHShare.get(id)
  if g then return { kind = "guild", price = g.p, points = g.n or 0, age = math.max(0, U.now() - (g.at or U.now())) } end
  return res
end
function U.ahAgeText(s)
  s = s or 0
  if s >= 86400 then return math.floor(s / 86400) .. "d" end
  if s >= 3600 then return math.floor(s / 3600) .. "h" end
  if s >= 60 then return math.floor(s / 60) .. "m" end
  return "<1m"
end
function U.ahText(r)
  if not r then return "|cff9d9d9d-|r" end
  if r.kind == "last" then return U.money(r.price) .. " |cff9d9d9d(" .. U.ahAgeText(r.age) .. ")|r" end
  if r.kind == "guild" then return U.money(r.price) .. " |cff9d9d9d(guild)|r" end
  return U.money(r.price)
end

-- time, ids, player ----------------------------------------------------------------------------------
function U.now() return time() end

local B36 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
local function b36(n, width)
  n = math.floor(n)
  local s = ""
  repeat
    local d = math.mod(n, 36)
    s = string.sub(B36, d + 1, d + 1) .. s
    n = math.floor(n / 36)
  until n == 0
  while string.len(s) < width do s = "0" .. s end
  return string.sub(s, -width)
end
local function hash(str)
  local h = 7
  for i = 1, string.len(str or "") do h = math.mod(h * 31 + string.byte(str, i), 1679616) end
  return h
end
local lastSec, counter = nil, 0
-- 8 chars: 2 from the char name, 4 from the clock, 2 from a counter that runs on within the same second (starting at a
-- random value per second). Up to 1296 ids per second and client never repeat; before 0.2.0 the counter wrapped after 36
-- ids, so a supply restock of many items could produce the same id twice and lose an order.
function U.newId(prefix)
  local now = U.now()
  if now ~= lastSec then lastSec = now; counter = math.random(0, 647) else counter = counter + 1 end
  return (prefix or "") .. b36(hash(U.player()), 2) .. b36(math.mod(now, 1679616), 4) .. b36(math.mod(counter, 1296), 2)
end
-- short form for display ("#A7F29K")
function U.shortId(id) return id and string.sub(id, -6) or "?" end

function U.player() return UnitName("player") or "?" end

-- items ---------------------------------------------------------------------------------------------
function U.itemIdFromLink(link)
  if not link then return nil end
  local _, _, id = string.find(link, "item:(%d+)")
  local _, _, name = string.find(link, "%[(.-)%]")
  return id and tonumber(id), name
end
-- {name, tex, stack, quality} from the client cache, else from orders we know
function U.itemInfo(id)
  id = tonumber(id)
  if not id then return nil end
  -- 1.12 order: name, link, quality, minLevel, type, subType, stackCount, equipLoc, texture (no item level)
  local name, _, quality, _, _, _, stack, _, tex = GetItemInfo(id)
  if name then return { name = name, tex = tex, stack = stack or 1, quality = quality } end
  local cache = EGM.DB and EGM.DB.realm and EGM.DB.realm.items
  local c = cache and cache[id]
  if c then return { name = c.name, tex = c.tex, stack = c.stack or 1, quality = c.quality } end
  local e = EGM.ItemSearch and EGM.ItemSearch.byId(id)
  if e then return { name = e.name, tex = e.tex, stack = e.stack, quality = e.q } end
  return nil
end

-- AH category of an item: type, subType as the client names them ("Consumable", "Potion"); nil while the item is not in
-- the client's cache. Once known it is kept in EGM_DB (realm.classes), so it shows next session without the cache.
function U.itemClass(id)
  id = tonumber(id)
  if not id then return nil end
  local realm = EGM.DB and EGM.DB.realm
  local _, _, _, _, t, st = GetItemInfo(id)
  if type(t) == "string" and t ~= "" then
    if realm then
      realm.classes = realm.classes or {}
      local c = realm.classes[id]
      if not c or c[1] ~= t or c[2] ~= st then realm.classes[id] = { t, st } end
    end
    return t, (type(st) == "string" and st ~= "") and st or nil
  end
  local c = realm and realm.classes and realm.classes[id]
  if c then return c[1], c[2] end
  return nil
end

-- item text in its quality colour (as the game's links); unknown quality leaves the text as it is
U.QCOLOR = { [0] = "|cff9d9d9d", "|cffffffff", "|cff1eff00", "|cff0070dd", "|cffa335ee", "|cffff8000" }
function U.qualityText(id, text)
  local info = U.itemInfo(id)
  local c = info and U.QCOLOR[tonumber(info.quality) or -1]
  if not c or not text then return text end
  return c .. text .. "|r"
end

function U.print(msg)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffd94f2bErrorGuildMarket|r " .. tostring(msg)) end
end

-- "18h", "45m", "expired"
function U.left(at)
  local s = (at or 0) - U.now()
  if s <= 0 then return "expired" end
  -- 48 h and more read as days ("6d 23h"), below that in hours
  if s >= 48 * 3600 then return math.floor(s / 86400) .. "d " .. math.floor(math.mod(s, 86400) / 3600) .. "h" end
  if s >= 3600 then return math.floor(s / 3600) .. "h" end
  return math.max(1, math.floor(s / 60)) .. "m"
end

-- The "Mail" addon (shirsig, 12-slot send window) replaces ClickSendMailItemButton / PickupContainerItem /
-- GetContainerItemInfo with hooks that keep attachments in its own table; the real send slot stays empty
-- ("Could not attach item", 2026-11-05; same cause as an earlier addon bug). Its originals live in Mail.orig.
-- Resolved per call: the hooks are installed at PLAYER_LOGIN, after EGM loaded.
-- The client's own mail/bag functions, captured while EGM loads: other mail addons replace them at PLAYER_LOGIN, some without
-- keeping the original anywhere (Ludenlord 2026-11-08: the attach click was swallowed, "refused by the client").
U.NATIVE_NAMES = { "ClickSendMailItemButton", "PickupContainerItem", "GetContainerItemInfo", "SplitContainerItem", "GetSendMailItem" }
U.native = {}
function U.captureNative()
  local g = getfenv(0)
  for i = 1, table.getn(U.NATIVE_NAMES) do
    local f = rawget(g, U.NATIVE_NAMES[i])
    if type(f) == "function" then U.native[U.NATIVE_NAMES[i]] = f end
  end
end
U.captureNative()

function U.real(name)
  if U.native[name] then return U.native[name] end
  local g = getfenv(0)
  local m = rawget(g, "Mail")
  local o = type(m) == "table" and rawget(m, "orig") or nil
  if type(o) == "table" and type(o[name]) == "function" then return o[name] end
  return g[name]
end

-- event ids carry a hash of their creator's name (newId, after the one-letter prefix): true = name may have made this id
function U.idFits(id, name)
  return type(id) == "string" and type(name) == "string" and string.sub(id, 2, 3) == b36(hash(name), 2)
end

-- item on the cursor: 1.12 has no GetCursorInfo, so the functions that pick one up are watched. Anything that puts another
-- thing on the cursor forgets the last pick (an equipped item or a vendor's dropped on the form took the last bag item).
local pick = nil
local function watch(name, fn)
  local orig = getglobal(name)
  if not orig then return end
  setglobal(name, function(a1, a2, a3, a4, a5)
    pick = fn and fn(a1, a2) or nil
    return orig(a1, a2, a3, a4, a5)
  end)
end
local function fromBag(bag, slot) return { bag = bag, slot = slot } end
local watched = false
function U.watchCursor()
  if watched then return end
  watched = true
  watch("PickupContainerItem", fromBag)
  watch("SplitContainerItem", fromBag)
  watch("PickupInventoryItem", function(slot) return { inv = slot } end)
  watch("PickupBagFromSlot", function(slot) return { inv = slot } end)
  local others = { "PickupMerchantItem", "PickupAction", "PickupSpell", "PickupMacro", "PickupGuildBankItem", "ClickSendMailItemButton",
    "ClickAuctionSellItemButton", "ClickTradeButton", "PickupPlayerMoney", "PickupTradeMoney", "PickupStablePet", "PickupPetAction" }
  for i = 1, table.getn(others) do watch(others[i], nil) end
end
-- link of the item on the cursor (nil = none, or not known where it came from)
function U.cursorLink()
  if not (CursorHasItem and CursorHasItem()) or not pick then return nil end
  if pick.inv then return GetInventoryItemLink and GetInventoryItemLink("player", pick.inv) or nil end
  return GetContainerItemLink(pick.bag, pick.slot)
end
