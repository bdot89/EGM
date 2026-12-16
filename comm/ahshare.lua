-- EGM comm: the guild's Auction House prices from the guild bot (16 Dec 2026).
-- EGM's AH prices come from the player's own aux scans, so a member who has not scanned an item (or has no aux) saw no
-- price, no AH %, no "AH:" line. The guild bot keeps the realm's AH median per item (the same prices the guild bank
-- sells and buys at). When aux has nothing, EGM asks the bot over the guild addon channel and keeps the answer:
--   member -> guild  EGMP  Q~<id>,<id>,...                 (up to ~35 items a message, at most one message a second)
--   bot    -> guild  EGMP  P~<price date>~<id>:<median>:<offers>,...   (median 0 = the bot has no price for it)
-- Every member's EGM keeps what the bot says, so one question answers the whole guild. Only the guild bot's answers
-- count. Kept per realm in EGM_DB; asked again after 6 hours, an unanswered item after 30 minutes.
EGM.AHShare = EGM.AHShare or {}
local S = EGM.AHShare
local PREFIX, BOT = "EGMP", "Errorgchat"
local FRESH, RETRY, MAX_BODY = 6 * 3600, 1800, 230

local function now() return (EGM.Util and EGM.Util.now and EGM.Util.now()) or time() end
local function store()
  local r = EGM.DB and EGM.DB.realm
  if not r then return nil end
  r.ahShare = r.ahShare or {}
  return r.ahShare
end

-- the items to ask about, sent together a moment after the first one is wanted
local asked, want, wantN = {}, {}, 0
local function send()
  if wantN == 0 then return end
  if not (SendAddonMessage and IsInGuild and IsInGuild()) then want, wantN = {}, 0; return end
  local body, left = "Q~", {}
  local n = 0
  for id in pairs(want) do
    local part = (n > 0 and "," or "") .. id
    if string.len(body) + string.len(part) <= MAX_BODY then body = body .. part; n = n + 1
    else left[id] = true end
  end
  want, wantN = left, 0
  for _ in pairs(left) do wantN = wantN + 1 end
  if n > 0 then SendAddonMessage(PREFIX, body, "GUILD") end
  if wantN > 0 and S.later then S.later() end
end
S.later = EGM.Soon and EGM.Soon(send, 1) or send
local refresh = EGM.Soon and EGM.Soon(function() if EGM.Fire then EGM.Fire("STATE") end end, 0.5)
  or function() if EGM.Fire then EGM.Fire("STATE") end end

-- the guild price of an item: { p = median copper, n = AH offers, at = price date, got = when heard } or nil.
-- A missing or old one is asked for (the answer comes a few seconds later and repaints the window).
function S.get(id)
  id = tonumber(id)
  if not id then return nil end
  local t = store()
  if not t then return nil end
  local v, tn = t[id], now()
  if (not v or tn - (v.got or 0) > FRESH) and (not asked[id] or tn - asked[id] > RETRY) then
    asked[id] = tn
    if not want[id] then want[id] = true; wantN = wantN + 1 end
    S.later()
  end
  if v and v.p and v.p > 0 then return v end
  return nil
end

function S.receive(body)
  local _, _, at, list = string.find(body or "", "^P~(%d+)~(.*)$")
  if not at then return end
  local t = store()
  if not t then return end
  local tn, got = now(), false
  for id, p, n in string.gfind(list, "(%d+):(%d+):(%d+)") do
    t[tonumber(id)] = { p = tonumber(p), n = tonumber(n), at = tonumber(at), got = tn }
    got = true
  end
  if got then refresh() end
end

local ev = CreateFrame and CreateFrame("Frame")
if ev then
  ev:RegisterEvent("CHAT_MSG_ADDON")
  ev:SetScript("OnEvent", function()
    if arg1 ~= PREFIX or arg3 ~= "GUILD" or arg4 ~= BOT then return end   -- only the guild bot's prices count
    S.receive(arg2)
  end)
end
