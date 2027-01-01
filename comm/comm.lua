-- Escaped, typed event wire format. All transport runs on the guild channel.
EGM = EGM or {}
EGM.Comm = EGM.Comm or {}
local C = EGM.Comm
local PREFIX, MAX_MESSAGE = "EGM", 252 -- prefix + body <= 255 bytes
local queue, head, tail = {}, 1, 0
local controls, controlHead, controlTail = {}, 1, 0
local assemblies, assemblyCount, peers = {}, 0, {}
-- peers asked for their data recently: the next election asks another one (security review 2026-11-29: one forged HI
-- with a huge count captured the only login sync and the status stayed "Syncing" forever)
local wantTried = {}
local syncJobs, syncHead, syncTail, syncClock = {}, 1, 0, 0
local serial, credit, housekeeping = 0, 0, 0
local started, loginAt, electionAt, nextPing, warned
local firstElection -- the login election is pending (the status shows "checking" only for that one)
local function player()
    if EGM.Util and EGM.Util.player then return EGM.Util.player() end
    return UnitName("player")
end
local function stamp()
    if EGM.Util and EGM.Util.now then return EGM.Util.now() end
    return time()
end
local function escape(s)
    if not string.find(s, "[^%w%._%-]") then return s end -- most fields need nothing (speed; the same result)
    return (string.gsub(s, "([^%w%._%-])", function(c) return string.format("%%%02X", string.byte(c)) end))
end
local function unescape(s)
    if not string.find(s, "%", 1, true) then return s end -- nothing escaped (speed; the same result)
    local rest = string.gsub(s, "%%[%x][%x]", "")
    if string.find(rest, "%", 1, true) then return nil end
    return (string.gsub(s, "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end
local function split(s)
    local result, start = {}, 1
    while true do
        local at = string.find(s, "~", start, true)
        if not at then table.insert(result, string.sub(s, start)); return result end
        table.insert(result, string.sub(s, start, at - 1))
        start = at + 1
    end
end
local function finite(n) return type(n) == "number" and n == n and n - n == 0 end
function C.serialize(ev)
    if type(ev) ~= "table" or type(ev.id) ~= "string" or ev.id == "" or
        type(ev.t) ~= "string" or type(ev.o) ~= "string" or not finite(ev.at) or type(ev.d) ~= "table" then return nil end
    local out = {escape(ev.id), escape(ev.t), escape(ev.o), string.format("%.17g", ev.at)}
    local keys, k, v = {}, nil, nil
    for k, v in pairs(ev.d) do
        if type(k) ~= "string" or (type(v) ~= "string" and not finite(v)) then return nil end
        table.insert(keys, k)
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        v = ev.d[k]
        table.insert(out, escape(k))
        table.insert(out, type(v) == "number" and "n" or "s")
        table.insert(out, escape(type(v) == "number" and string.format("%.17g", v) or v))
    end
    local wire = table.concat(out, "~")
    if string.len(wire) > 65536 then return nil end
    return wire
end
function C.deserialize(wire)
    if type(wire) ~= "string" or string.len(wire) > 65536 then return nil end
    local p = split(wire)
    local n = table.getn(p)
    if n < 4 or math.mod(n - 4, 3) ~= 0 then return nil end
    local ev = {id = unescape(p[1]), t = unescape(p[2]), o = unescape(p[3]), at = tonumber(p[4]), d = {}}
    if not ev.id or ev.id == "" or not ev.t or ev.t == "" or not ev.o or ev.o == "" or not finite(ev.at) then return nil end
    local i
    for i = 5, n, 3 do
        local k, v = unescape(p[i]), unescape(p[i + 2])
        if not k or not v or ev.d[k] ~= nil then return nil end
        if p[i + 1] == "n" then v = tonumber(v); if not finite(v) then return nil end
        elseif p[i + 1] ~= "s" then return nil end
        ev.d[k] = v
    end
    return ev
end
local function enqueue(messages)
    local n = table.getn(messages)
    if tail - head + 1 + n > 4096 then return nil end
    for _, message in ipairs(messages) do tail = tail + 1; queue[tail] = message end
    return true
end
function C.chunk(payload, id)
    if type(payload) ~= "string" or string.len(payload) > 65539 then return nil end
    serial = serial + 1
    id = id or (tostring(stamp()) .. "-" .. tostring(serial))
    if type(id) ~= "string" or string.len(id) > 40 or not string.find(id, "^[%w%-_]+$") then return nil end
    local size = MAX_MESSAGE - string.len("CH~" .. id .. "~512~512~")
    local count = math.max(1, math.ceil(string.len(payload) / size))
    if count > 512 then return nil end
    local out, i = {}, nil
    for i = 1, count do
        out[i] = "CH~" .. id .. "~" .. i .. "~" .. count .. "~" .. string.sub(payload, (i - 1) * size + 1, i * size)
    end
    return out
end
local function send(payload)
    if string.sub(payload, 1, 3) ~= "EV~" and string.len(payload) <= MAX_MESSAGE then
        if controlTail - controlHead >= 255 then return nil end
        controlTail = controlTail + 1; controls[controlTail] = payload
        return true
    end
    if string.len(payload) <= MAX_MESSAGE then return enqueue({payload}) end
    local chunks = C.chunk(payload)
    if chunks then return enqueue(chunks) end
end
function C.broadcast(ev)
    if EGM.Journal and EGM.Journal.relayable and not EGM.Journal.relayable(ev) then return end
    local wire = C.serialize(ev)
    if wire then return send("EV~" .. wire) end
end
-- HI/PING report only the legacy event types (what 0.1.x clients store), so old and new clients agree on the counts;
-- the 0.2.0 types are reported by XS and fetched by XW, messages older clients ignore.
local function summary(ext)
    if EGM.Journal and EGM.Journal.summary then return EGM.Journal.summary(ext) end
    if ext then return 0, 0 end
    local all = EGM.Journal and EGM.Journal.all and EGM.Journal.all() or {}
    local newest = 0
    for _, ev in ipairs(all) do if ev.at and ev.at > newest then newest = ev.at end end
    return table.getn(all), newest
end
-- a reported newest date in the far future says nothing (one forged entry kept every client at "Syncing")
local function plainNewest(n)
    if EGM.Journal and EGM.Journal.plausible and not EGM.Journal.plausible(n) then return 0 end
    return n
end
local function throttled(name) return EGM.Journal and EGM.Journal.throttled and EGM.Journal.throttled(name) end
local function hello(kind, target)
    local count, newest = summary()
    send(kind .. "~" .. (EGM.PROTO or 1) .. "~" .. escape(EGM.VERSION or "0") .. "~" .. count .. "~" .. newest .. "~" .. escape(target or ""))
    local xcount, xnewest = summary(true)
    send("XS~" .. (EGM.PROTO or 1) .. "~" .. xcount .. "~" .. xnewest)
end
local function isExt(ev) return EGM.Journal and EGM.Journal.isExt and EGM.Journal.isExt(ev.t) or false end
local function queueSync(ext, since)
    if EGM.Journal and EGM.Journal.all and syncTail - syncHead < 8 then
        syncTail = syncTail + 1
        local all = EGM.Journal.all()
        syncJobs[syncTail] = {events = all, index = 1, last = table.getn(all), since = since, ext = ext and true or false}
    end
end
local function newer(a, b)
    local aa, bb = {}, {}
    for n in string.gfind(a, "%d+") do table.insert(aa, tonumber(n)) end
    for n in string.gfind(b, "%d+") do table.insert(bb, tonumber(n)) end
    local i
    for i = 1, math.max(table.getn(aa), table.getn(bb)) do
        if (aa[i] or 0) ~= (bb[i] or 0) then return (aa[i] or 0) > (bb[i] or 0) end
    end
    return false
end
-- Sync state for the window: this client holds everything a same-protocol peer reported -> remember when (saved per guild).
local function syncMeta() return EGM.DB and EGM.DB.syncMeta and EGM.DB.syncMeta() or nil end
local function noteInSync(proto, count, newest)
    if proto ~= (EGM.PROTO or 1) then return end
    local mine, mineNewest = summary()
    local m = syncMeta()
    if m and count <= mine and newest <= mineNewest then m.lastSync = time() end
end
-- Witness (optional, see core/journal.lua). Its name is one line of the guild information text, "EGM-Witness: Name": only
-- ranks with that right can set it, and the server hands it out. Messages (clients before 0.2.0 ignore them all):
--   WH~proto~since   the witness is here and has recorded first-hand entries since that time
--   WQ~witness~proto~id~id...   a client asks about entries it only holds relayed (all clients hear the answers)
--   WE~entry   the witness: "I heard this entry from its origin, exactly like this"
--   WD~proto~id~id...   the witness: "I was there at that time and its origin did not send this"
-- No answer means: counts as always.
local W = { LIVE = 1800, ASK_EVERY = 30, ASK_AGAIN = 1800, IDS = 16, asked = {}, sentAgain = {} }
EGM.Witness = W
function W.name() return EGM.Journal and EGM.Journal.witness and EGM.Journal.witness() end
function W.parse(t)
    local _, _, n = string.find(t, "[Ee][Gg][Mm]%-[Ww]itness:%s*([^%s%c|,;~]+)")
    if n and string.len(n) <= 24 then return n end
end
-- "" may mean "not loaded yet": only after a minute online it means that there is none
function W.readName()
    local m = syncMeta()
    if not m or not GetGuildInfoText then return end
    local t = GetGuildInfoText()
    if type(t) ~= "string" or (t == "" and not (W.start and GetTime() - W.start > 60)) then return end
    local n = W.parse(t)
    local g = EGM.DB.guildName and EGM.DB.guildName()
    if g ~= W.guild then W.guild = g; W.since = nil; W.heard = nil end
    if n == m.witness then return end
    m.witness = n
    W.since = nil; W.heard = nil
    if EGM.Orders and EGM.Orders.invalidate then EGM.Orders.invalidate() end
    if EGM.Fire then EGM.Fire("STATE") end
end
-- online and able to answer
function W.online()
    local n = W.name()
    local p = n and peers[n]
    return p and W.since and GetTime() - p.at <= 180 and true or false
end
local function plainId(id) return type(id) == "string" and string.len(id) <= 24 and string.find(id, "^[%w%-_]+$") and true or false end
function W.receive(p, payload, sender)
    local kind, now = p[1], GetTime()
    if kind == "WQ" then
        -- someone else asks: the answers come for everybody. Exactly the form the witness answers, and only for two
        -- minutes: a question it would not understand must not keep the others from asking.
        if W.name() and p[2] == escape(W.name()) and p[3] == tostring(EGM.PROTO or 1) and table.getn(p) <= 3 + W.IDS then
            for i = 4, table.getn(p) do
                if plainId(p[i]) and EGM.Journal.has(p[i]) and not W.asked[p[i]] then W.asked[p[i]] = now - W.ASK_AGAIN + 120 end
            end
        end
        return
    end
    if sender ~= W.name() then return end
    W.heard = now
    EGM.Journal.setWitnessLive(true)
    if kind == "WH" then
        local proto, since = tonumber(p[2]), tonumber(p[3])
        if proto == (EGM.PROTO or 1) and finite(since) then
            if not W.since then W.askAt = now + 5 + math.random(0, 40) end
            W.since = since
        end
    elseif kind == "WE" then
        local ev = C.deserialize(string.sub(payload, 4))
        if ev then EGM.Journal.attest(ev, sender) end
    elseif kind == "WD" and tonumber(p[2]) == (EGM.PROTO or 1) then
        for i = 3, table.getn(p) do
            local own = plainId(p[i]) and EGM.Journal.deny(p[i], sender)
            -- this char did create it: send it again, at most every 10 minutes
            if own and not (W.sentAgain[p[i]] and now - W.sentAgain[p[i]] < 600) then
                if C.broadcast(own) then W.sentAgain[p[i]] = now end
            end
        end
    end
end
-- ask about relayed entries the witness has not confirmed (only those it can know; disputed ones again every half hour)
function W.ask()
    local me, name, now = player(), W.name(), GetTime()
    local all, ids = EGM.Journal.all(), nil
    for i = 1, table.getn(all) do
        local ev = all[i]
        if ev.relay and ev.o ~= me and ev.at >= W.since and EGM.Journal.rank(ev) == 2 and
            not (W.asked[ev.id] and now - W.asked[ev.id] < W.ASK_AGAIN) and plainId(ev.id) then
            ids = ids or {}
            table.insert(ids, ev.id)
            W.asked[ev.id] = now
            if table.getn(ids) >= W.IDS then break end
        end
    end
    if not ids then return end
    local msg = "WQ~" .. escape(name) .. "~" .. (EGM.PROTO or 1)
    for i = 1, table.getn(ids) do
        if string.len(msg) + 1 + string.len(ids[i]) > MAX_MESSAGE then W.asked[ids[i]] = nil
        else msg = msg .. "~" .. ids[i] end
    end
    send(msg)
end
function W.update(now)
    W.start = W.start or now
    if not W.nextRead or now >= W.nextRead then W.nextRead = now + 20; W.readName() end
    -- a dispute only counts while the witness is around: half an hour after its last word nothing is hidden any more
    if EGM.Journal and EGM.Journal.setWitnessLive then EGM.Journal.setWitnessLive(W.name() and W.heard and now - W.heard <= W.LIVE) end
    if W.askAt and now >= W.askAt then
        W.askAt = now + W.ASK_EVERY
        if W.online() then W.ask() end
    end
end
-- An older EGM must be hard to miss (16 Dec 2026, user: "It must alert people ingame when they are outdated"). The
-- guild bot reports the newest release, so this comes within a minute of logging in: a line in the middle of the
-- screen, a chat line with where to get it, and the version in the window title turns red (ui/frame.lua). Again every
-- 30 minutes in the chat while still out of date.
C.DOWNLOAD = "github.com/bdot89/EGM/releases/latest"
function C.updateAlert(ver)
    local text = "ErrorGuildMarket " .. ver .. " is out - you have " .. (EGM.VERSION or "?") .. ". Please update!"
    if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(text, 1.0, 0.5, 0.1, 1.0, 10) end
    if PlaySound then pcall(PlaySound, "RaidWarning") end
    C.updateReminder(ver)
    C.nextUpdateReminder = GetTime() + 1800
end
function C.updateReminder(ver)
    if not DEFAULT_CHAT_FRAME then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cffff8000[ErrorGuildMarket]|r |cffffd100Version " .. ver .. " is out|r (you have " ..
        (EGM.VERSION or "?") .. "). Get it at |cff80c0ff" .. C.DOWNLOAD .. "|r and replace your Interface\\AddOns\\EGM folder.")
end
function C.updateTick(now)
    local u = C.update_available
    if u and C.nextUpdateReminder and now >= C.nextUpdateReminder then
        C.nextUpdateReminder = now + 1800
        C.updateReminder(u.version)
    end
end
local function receive(payload, sender)
    if string.sub(payload, 1, 3) == "EV~" then
        local ev = C.deserialize(string.sub(payload, 4))
        local peer = peers[sender]
        if ev and (not peer or peer.proto == (EGM.PROTO or 1)) and EGM.Journal and EGM.Journal.add then EGM.Journal.add(ev, sender) end
        return
    end
    local p = split(payload)
    if (p[1] == "HI" or p[1] == "PING") and table.getn(p) == 6 then
        local proto, ver, count, newest, target = tonumber(p[2]), unescape(p[3]), tonumber(p[4]), tonumber(p[5]), unescape(p[6])
        if not finite(proto) or not ver or not finite(count) or count < 0 or not finite(newest) or not target then return end
        newest = plainNewest(newest)
        local old = peers[sender]
        peers[sender] = {proto = proto, count = count, newest = newest, at = GetTime(),
            xcount = old and old.xcount, xnewest = old and old.xnewest, lastWant = old and old.lastWant, lastXWant = old and old.lastXWant}
        noteInSync(proto, count, newest)
        local plainVer = string.len(ver) <= 16 and string.find(ver, "^%d+[%d%.]*$") -- shown in the chat: numbers only, no text or markup
        if not warned and plainVer and (proto > (EGM.PROTO or 1) or newer(ver, EGM.VERSION or "0")) then
            warned = true
            C.update_available = {version = ver, from = sender}
            if EGM.Fire then EGM.Fire("UPDATE", ver) end
            C.updateAlert(ver)
        end
        if p[1] == "HI" and target == "" and proto == (EGM.PROTO or 1) then hello("HI", sender) end
    elseif p[1] == "WANT" and table.getn(p) == 4 then
        local target, at, proto = unescape(p[2]), tonumber(p[3]), tonumber(p[4])
        if target ~= player() or not finite(at) or at < 0 or proto ~= (EGM.PROTO or 1) then return end
        local peer = peers[sender]
        if not peer or GetTime() - peer.at > 180 or (peer.lastWant and GetTime() - peer.lastWant < 120) then return end
        peer.lastWant = GetTime()
        queueSync(false, at)
    elseif p[1] == "XS" and table.getn(p) == 4 then
        local proto, xcount, xnewest = tonumber(p[2]), tonumber(p[3]), tonumber(p[4])
        local peer = peers[sender]
        if not peer or proto ~= peer.proto or not finite(xcount) or xcount < 0 or not finite(xnewest) then return end
        peer.xcount, peer.xnewest = xcount, plainNewest(xnewest)
    elseif p[1] == "WH" or p[1] == "WQ" or p[1] == "WE" or p[1] == "WD" then W.receive(p, payload, sender)
    elseif p[1] == "XW" and table.getn(p) == 4 then
        local target, at, proto = unescape(p[2]), tonumber(p[3]), tonumber(p[4])
        if target ~= player() or not finite(at) or at < 0 or proto ~= (EGM.PROTO or 1) then return end
        local peer = peers[sender]
        if not peer or GetTime() - peer.at > 180 or (peer.lastXWant and GetTime() - peer.lastXWant < 120) then return end
        peer.lastXWant = GetTime()
        queueSync(true, at)
    end
end
function C.receive(prefix, message, channel, sender)
    if prefix ~= PREFIX or channel ~= "GUILD" or sender == player() or type(sender) ~= "string" or sender == "" or type(message) ~= "string" or string.len(message) > MAX_MESSAGE then return end
    if EGM.Roster and EGM.Roster.notePeer then EGM.Roster.notePeer(sender) end
    if string.sub(message, 1, 3) ~= "CH~" then receive(message, sender); return end
    local _, _, id, index, count, data = string.find(message, "^CH~([%w%-_]+)~(%d+)~(%d+)~(.*)$")
    index, count = tonumber(index), tonumber(count)
    if not id or string.len(id) > 40 or not index or not count or index < 1 or count < 1 or count > 512 or index > count then return end
    local key = sender .. ":" .. id
    local a = assemblies[key]
    if not a then
        if assemblyCount >= 64 then return end
        local perSender = 0
        for _, entry in pairs(assemblies) do if entry.sender == sender then perSender = perSender + 1 end end
        if perSender >= 8 then return end
        -- A maximum-sized event can take over 30 seconds at eight chunks/second.
        a = {sender = sender, count = count, parts = {}, got = 0, bytes = 0,
            expires = GetTime() + math.max(30, count * 0.125 + 10)}
        assemblies[key] = a; assemblyCount = assemblyCount + 1
    end
    if a.count ~= count or GetTime() > a.expires then assemblies[key] = nil; assemblyCount = assemblyCount - 1; return end
    if a.parts[index] then return end
    a.parts[index] = data; a.got = a.got + 1; a.bytes = a.bytes + string.len(data)
    if a.bytes > 65539 then assemblies[key] = nil; assemblyCount = assemblyCount - 1; return end
    if a.got == count then
        assemblies[key] = nil; assemblyCount = assemblyCount - 1
        local payload = table.concat(a.parts, "")
        if string.sub(payload, 1, 3) ~= "CH~" then receive(payload, sender) end
    end
end
-- state: "checking" (login hello / election still open), "syncing" (a peer holds more), "synced", "alone" (no peer online)
function C.syncStatus()
    local now = GetTime()
    local count, newest = summary()
    local xcount, xnewest = summary(true)
    local online, missing, newer = 0, 0, false
    local name, p
    for name, p in pairs(peers) do
        if p.proto == (EGM.PROTO or 1) and now - p.at <= 180 then
            online = online + 1
            local miss = math.max(0, p.count - count)
            if p.xcount then
                miss = miss + math.max(0, p.xcount - xcount)
                if p.xnewest > xnewest then newer = true end
            end
            if miss > missing then missing = miss end
            if p.newest > newest then newer = true end
        end
    end
    count = count + xcount
    if xnewest > newest then newest = xnewest end
    local m = syncMeta()
    local state = "alone"
    if missing > 0 or newer then state = "syncing"
    elseif online > 0 then state = "synced"
    elseif not started or loginAt or firstElection then state = "checking" end
    return {state = state, peers = online, missing = missing, count = count, newest = newest, lastSync = m and m.lastSync,
        update = C.update_available}
end
local function ago(s)
    if s < 90 then return "just now" end
    if s < 5400 then return math.floor(s / 60 + 0.5) .. "m ago" end
    if s < 172800 then return math.floor(s / 3600 + 0.5) .. "h ago" end
    return math.floor(s / 86400 + 0.5) .. "d ago"
end
-- one short line for the bottom-left box (fits about 150 px)
function C.syncLine(s, nowEpoch)
    if s.state == "checking" then return "|cffbbbbbbChecking guild...|r" end
    if s.state == "syncing" then return "|cffffd100Syncing" .. (s.missing > 0 and (": " .. s.missing .. " missing") or "...") .. "|r" end
    if s.state == "synced" then return "|cff40ff40In sync|r (" .. s.peers .. (s.peers == 1 and " peer)" or " peers)") end
    if not s.lastSync then return "|cffff8040Alone|r - " .. (s.count > 0 and "last sync unknown" or "no data yet") end
    return "|cffff8040Alone|r - synced " .. ago(nowEpoch - s.lastSync)
end
-- tooltip lines
function C.syncTip(s, nowEpoch)
    local t = {"Order data sync"}
    if s.update then table.insert(t, "|cffffd100Newer version available: " .. s.update.version .. " (you have " .. (EGM.VERSION or "?") .. ").|r") end
    table.insert(t, "You hold " .. s.count .. (s.count == 1 and " entry" or " entries") .. (s.newest > 0 and (", newest " .. ago(nowEpoch - s.newest)) or "") .. ".")
    if s.state == "synced" then table.insert(t, "Same data as " .. s.peers .. " guildmate(s) online with ErrorGuildMarket.")
    elseif s.state == "syncing" then table.insert(t, "A guildmate holds newer data" .. (s.missing > 0 and (" (" .. s.missing .. " entries)") or "") .. ": it is coming in now.")
    elseif s.state == "checking" then table.insert(t, "Asking guildmates for their data.")
    else table.insert(t, "No guildmate with ErrorGuildMarket is online right now.") end
    if s.lastSync then table.insert(t, "Last full sync: " .. ago(nowEpoch - s.lastSync) .. ".")
    elseif s.count > 0 then table.insert(t, "Last full sync: unknown (recorded only since this update).")
    else table.insert(t, "No order data yet: it arrives when a guildmate with ErrorGuildMarket is online.") end
    if W.name() then table.insert(t, "Witness: " .. W.name() .. (W.online() and " (online)." or " (not online; everything works without it).")) end
    if s.state == "alone" then table.insert(t, "Orders or payments made while you were not synced may be missing until someone with ErrorGuildMarket is online.") end
    return t
end
function C.init()
    if started then return end
    started = true
    loginAt = GetTime() + 2
    nextPing = GetTime() + 60
end
C.start = C.init -- core/init.lua may explicitly start communication.
function C.update(dt)
    local now = GetTime()
    if started then W.update(now) end
    C.updateTick(now)
    if EGM.Tips and EGM.Tips.update then EGM.Tips.update(now) end
    if started and loginAt and now >= loginAt then
        loginAt = nil; hello("HI"); electionAt = now + 3; firstElection = true
    end
    if electionAt and now >= electionAt then
        electionAt = nil; firstElection = nil
        local count, newest = summary()
        local chosen, name, peer
        for name, peer in pairs(peers) do
            if peer.proto == (EGM.PROTO or 1) and now - peer.at <= 180 and not (wantTried[name] and now - wantTried[name] < 150) and not throttled(name) and
                (peer.count > count or peer.newest > newest) and (not chosen or name < chosen) then chosen = name end
        end
        -- Request all on a count mismatch: timestamps alone cannot reveal old holes.
        if chosen then
            wantTried[chosen] = now
            local since = 0
            if peers[chosen].count == count then since = math.max(0, newest - 1) end
            send("WANT~" .. escape(chosen) .. "~" .. since .. "~" .. (EGM.PROTO or 1))
        end
        -- the same election for the 0.2.0 events among peers that reported them
        local xcount, xnewest = summary(true)
        local xchosen
        for name, peer in pairs(peers) do
            if peer.proto == (EGM.PROTO or 1) and now - peer.at <= 180 and peer.xcount and not (wantTried["x" .. name] and now - wantTried["x" .. name] < 150) and not throttled(name) and
                (peer.xcount > xcount or peer.xnewest > xnewest) and (not xchosen or name < xchosen) then xchosen = name end
        end
        if xchosen then
            wantTried["x" .. xchosen] = now
            local since = 0
            if peers[xchosen].xcount == xcount then since = math.max(0, xnewest - 1) end
            send("XW~" .. escape(xchosen) .. "~" .. since .. "~" .. (EGM.PROTO or 1))
        end
    end
    -- every minute: presence, and a new election while a peer still reports more (another peer than the last one asked)
    if started and nextPing and now >= nextPing then nextPing = now + 60; hello("PING"); electionAt = electionAt or (now + 3) end
    syncClock = syncClock + dt
    if syncClock >= 0.125 then
        syncClock = 0
        -- Feed the bounded queue gradually, even for a many-thousand-event history.
        local job = syncJobs[syncHead]
        if job and tail - head < 64 then
            -- skip what this job does not send (other kind, too old) without spending a send slot
            local skipped = 0
            while job.index <= job.last and skipped < 200 do
                local e = job.events[job.index]
                if e and e.at >= job.since and isExt(e) == job.ext then break end
                job.index = job.index + 1; skipped = skipped + 1
            end
            local ev = job.index <= job.last and job.events[job.index]
            if ev then
                if ev.at >= job.since and isExt(ev) == job.ext then C.broadcast(ev) end
                job.index = job.index + 1
            elseif job.index <= job.last then
                -- still skipping
            else
                syncJobs[syncHead] = nil; syncHead = syncHead + 1
                if syncHead > syncTail then syncHead = 1; syncTail = 0 end
            end
        end
    end
    housekeeping = housekeeping + dt
    if housekeeping >= 5 then
        housekeeping = 0
        local key, a
        for key, a in pairs(assemblies) do
            if now > a.expires then assemblies[key] = nil; assemblyCount = assemblyCount - 1 end
        end
        for key, a in pairs(peers) do if now - a.at > 180 then peers[key] = nil end end
    end
    credit = math.min(1, credit + dt)
    while (head <= tail or controlHead <= controlTail) and credit >= 0.125 do
        if IsInGuild and not IsInGuild() then break end
        -- Presence and election replies must not wait behind a large history.
        if controlHead <= controlTail then
            SendAddonMessage(PREFIX, controls[controlHead], "GUILD")
            controls[controlHead] = nil; controlHead = controlHead + 1
        else
            SendAddonMessage(PREFIX, queue[head], "GUILD")
            queue[head] = nil; head = head + 1
        end
        credit = credit - 0.125
    end
    if head > tail then head = 1; tail = 0 end
    if controlHead > controlTail then controlHead = 1; controlTail = 0 end
    if tail == 0 and controlTail == 0 then credit = 0 end
end
local frame = CreateFrame("Frame", "EGMFrameComm")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function()
    if event == "PLAYER_LOGIN" then C.init()
    else C.receive(arg1, arg2, arg3, arg4) end
end)
frame:SetScript("OnUpdate", function() C.update(arg1 or 0) end)
