-- Vanilla 1.12 guild membership and recently observed EGM peers.
EGM = EGM or {}
EGM.Roster = EGM.Roster or {}
local R = EGM.Roster
local members, online, seen, classes = {}, {}, {}, {}
local ranks, rankNames = {}, {} -- name -> guild rank index (0 = guild master); index -> rank name
-- Guild bank characters, named by an officer in the guild's Guild Information text (only ranks with that right can edit
-- it): a line "EGM bank: Name, Name". Only these count as the guild bank. lower-case name -> name as written
local bankChars, bankText = {}, ""
function R.parseBankChars(text)
    local out = {}
    if type(text) ~= "string" then return out end
    for line in string.gfind(text, "[^\n]+") do
        local _, e = string.find(string.lower(line), "^%s*egm%s+bank%s*:%s*")
        if e then
            for n in string.gfind(string.sub(line, e + 1), "[^%s,;]+") do out[string.lower(n)] = n end
        end
    end
    return out
end
local function readBankChars()
    local t = GetGuildInfoText and GetGuildInfoText() or ""
    if type(t) ~= "string" then t = "" end
    if t == bankText then return false end
    bankText, bankChars = t, R.parseBankChars(t)
    return true
end
-- is this char named as a guild bank character in the Guild Information?
function R.isBankChar(name) return type(name) == "string" and bankChars[string.lower(name)] and true or false end
function R.bankChars() local out = {}; for _, n in pairs(bankChars) do table.insert(out, n) end; table.sort(out); return out end
local elapsed = 0
local function now() return GetTime() end
-- ROSTER carries "structural": false when only someone's online status changed (logins and logouts), so listeners that
-- depend on members, ranks or bank characters only (the order book) need not rebuild (0.3.2 speed)
local function fire(structural)
    if EGM.Fire then EGM.Fire("ROSTER", structural ~= false) end
end
function R.refresh()
    if EGM.DB and EGM.DB.switch then EGM.DB.switch() end
    local m, o, rk, rn = {}, {}, {}, {}
    local count = GetNumGuildMembers(true) or 0
    local i
    for i = 1, count do
        local name, rank, rankIndex, level, class, zone, note, officer, connected = GetGuildRosterInfo(i)
        if name then
            m[name] = true
            if class then classes[name] = class end
            if connected and connected ~= 0 then o[name] = true end
            if rankIndex then rk[name] = rankIndex; if rank then rn[rankIndex] = rank end end
        end
    end
    local changed, structural = false, false
    local name
    for name in pairs(members) do
        if not m[name] then structural = true elseif online[name] ~= o[name] then changed = true end
    end
    -- a rank change also changes guild bank prices: orders are rebuilt on ROSTER
    for name in pairs(m) do if not members[name] or ranks[name] ~= rk[name] then structural = true end end
    -- so does a change of the guild bank characters
    if readBankChars() then structural = true end
    members, online, ranks, rankNames = m, o, rk, rn
    if structural or changed then fire(structural) end
end
-- class colors (1.12 has no RAID_CLASS_COLORS); keys are the English class names the guild roster returns
local CLASS_HEX = { Warrior = "c79c6e", Paladin = "f58cba", Hunter = "abd473", Rogue = "fff569", Priest = "ffffff",
    Shaman = "0070de", Mage = "69ccf0", Warlock = "9482c9", Druid = "ff7d0a" }
local CLASS_RGB = {}
for k, h in pairs(CLASS_HEX) do
    CLASS_RGB[k] = { tonumber(string.sub(h, 1, 2), 16) / 255, tonumber(string.sub(h, 3, 4), 16) / 255, tonumber(string.sub(h, 5, 6), 16) / 255 }
end
function R.class(name) return classes[name] end
-- "|cffRRGGBB" for the member's class, grey when unknown
function R.classHex(name) return "|cff" .. (CLASS_HEX[classes[name] or ""] or "b0b0b0") end
function R.classRGB(name) local c = CLASS_RGB[classes[name] or ""]; if c then return c[1], c[2], c[3] end; return 0.7, 0.7, 0.7 end
-- guild rank index of a member (0 = guild master), nil when unknown; rank names by index (guild bank discounts)
function R.rankIndex(name) return ranks[name] end
function R.rankNames() return rankNames end
function R.isMember(name) return members[name] and true or false end
-- true once the roster has been read
function R.known() return next(members) ~= nil end
-- may this char take part in the guild market? (everybody while the roster is still unknown)
function R.counts(name) if not R.known() then return true end; return members[name] and true or false end
function R.isOnline(name) return online[name] and true or false end
function R.notePeer(name)
    if type(name) ~= "string" or name == "" then return end
    local fresh = not seen[name] or now() - seen[name] > 180
    seen[name] = now()
    if members[name] and not online[name] then online[name] = true; fresh = true end
    if fresh then fire(false) end
end
function R.peers()
    local result, name, at = {}, nil, nil
    for name, at in pairs(seen) do
        if now() - at <= 180 then table.insert(result, name) end
    end
    table.sort(result)
    return result
end
-- "X has come online." / "X has gone offline." (ERR_FRIEND_ONLINE_SS / ERR_FRIEND_OFFLINE_S, also sent for guild members):
-- set the status at once instead of waiting for the next roster poll (2026-11-05: online status only updated late)
local function toPattern(fmt)
    local p = string.gsub(fmt, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    p = string.gsub(p, "%%s", "(.-)")
    return "^" .. p .. "$"
end
local ONLINE_P = toPattern(ERR_FRIEND_ONLINE_SS or "|Hplayer:%s|h[%s]|h has come online.")
local OFFLINE_P = toPattern(ERR_FRIEND_OFFLINE_S or "%s has gone offline.")
function R.system(msg)
    if type(msg) ~= "string" then return end
    local _, _, a, b = string.find(msg, ONLINE_P)
    local name, state = b or a, true
    if not name then _, _, name = string.find(msg, OFFLINE_P); state = nil end
    if not name or not members[name] then return end
    if online[name] ~= state then online[name] = state; fire(false) end
    if GuildRoster then GuildRoster() end
end
function R.init()
    if GuildRoster and (not IsInGuild or IsInGuild()) then GuildRoster() end
    if EGM.DB and EGM.DB.switch then EGM.DB.switch() end
    R.refresh()
end
local frame = CreateFrame("Frame", "EGMFrameRoster")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_GUILD_UPDATE")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:RegisterEvent("CHAT_MSG_SYSTEM")
frame:SetScript("OnEvent", function()
    if event == "GUILD_ROSTER_UPDATE" then R.refresh()
    elseif event == "CHAT_MSG_SYSTEM" then R.system(arg1)
    else R.init() end
end)
frame:SetScript("OnUpdate", function()
    elapsed = elapsed + (arg1 or 0)
    if elapsed < 20 then return end -- the server throttles GuildRoster() to about one answer per 10-15 s
    elapsed = 0
    R.init()
    local name, at, changed
    for name, at in pairs(seen) do
        if now() - at > 180 then seen[name] = nil; changed = true end
    end
    if changed then fire(false) end -- EGM peers that went quiet
end)
