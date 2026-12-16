-- EGM tab 8: Guild Bank (officers only: guild rank 0 and 1). What the guild bank buys from members and guests, and its limits.
-- Nothing is stored here: the page asks the guild bot (Errorgchat) over the addon channel "EGMB" and sends it every change;
-- the bot checks the rank again, saves, and sends the new settings to every open page.
--   send:    GET | ON~1 | ON~0 | SET~<member|guest|day|keep|offers>~<n> | ADD~<id>~<hold>~<pct>~<name> | DEL~<id>
--   receive: CFG~<to>~<on>~<member>~<guest>~<day>~<keep>~<offers>~<n>, n x IT~<to>~<id>~<hold>~<pct>~<held>~<copper>~<name>,
--            END~<to>~<n>, OK~<to>~<text>, NO~<to>~<text>   (<to> = the player it is for, "" = everyone)
-- Auction art: left the switch, the limits and the item form; right the buy list.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local T = { w = {}, cfg = nil, items = {}, sel = nil }
EGM.UI.BankAdmin = T
local W = T.w
local INDEX = 8
local PREFIX, BOT = "EGMB", "Errorgchat"
local ROWS, ROW_H = 13, 20
local COLS = { { "name", "Item", 200 }, { "hold", "Hold up to", 80, "RIGHT" }, { "pct", "Price %", 64, "RIGHT" },
               { "held", "Holds now", 80, "RIGHT" }, { "each", "Pays each", 146, "RIGHT" } }
local LIMITS = {
  { key = "member", max = 100000, label = "Per member a day", unit = "g", tip = "Most gold the bank pays one guild member for their sales in one day." },
  { key = "guest", max = 100000, label = "Per guest a day", unit = "g", tip = "Most gold the bank pays one guest (a player outside the guild) in one day." },
  { key = "day", max = 1000000, label = "All buying a day", unit = "g", tip = "Most gold the bank pays for everything it buys in one day, all sellers together." },
  { key = "keep", max = 1000000, label = "Gold to keep", unit = "g", tip = "The bank never spends below this much gold. With less than this, it buys nothing." },
  { key = "offers", max = 1000, label = "Min AH offers", unit = "", tip = "The bank only buys an item when the Auction House price is based on at least this many offers. Fewer offers mean the price may be wrong." },
}
local list, picker

-- who may see the page: guild rank 0 (guild master) and 1 (officer). The bot checks the rank again on every change.
function T.allowed()
  if not GetGuildInfo then return false end
  local g, _, idx = GetGuildInfo("player")
  if not g then return false end
  if idx == nil and EGM.Roster and EGM.Roster.rankIndex then idx = EGM.Roster.rankIndex(EGM.Util.player()) end
  return idx == 0 or idx == 1
end

-- talking to the bot ---------------------------------------------------------------------------------------------------
local asked = 0          -- when GET was sent last
local waiting = false    -- a GET without an answer yet
local function send(body)
  if not (SendAddonMessage and T.allowed()) then return false end
  SendAddonMessage(PREFIX, body, "GUILD")
  return true
end
function T.ask(force)
  if not force and GetTime() - asked < 5 then return end
  asked = GetTime()
  if send("GET") then waiting = true end
end
local function say(text, bad) T.note, T.noteBad, T.noteAt = text, bad, GetTime(); if T.update then T.update() end end
local function clean(s) return string.sub((string.gsub(tostring(s or ""), "[~\t]", "")), 1, 60) end

local function split(s)
  local out, pos = {}, 1
  while true do
    local a = string.find(s, "~", pos, true)
    if not a then table.insert(out, string.sub(s, pos)); return out end
    table.insert(out, string.sub(s, pos, a - 1))
    pos = a + 1
  end
end

local incoming = nil     -- settings and items of a CFG until its END
local function receive(msg)
  local f = split(msg)
  local kind, to = f[1], f[2] or ""
  if to ~= "" and to ~= EGM.Util.player() then return end
  if kind == "CFG" then
    waiting = false   -- the bot is there; a long list may take a while to arrive
    incoming = { cfg = { on = f[3] == "1", member = tonumber(f[4]) or 0, guest = tonumber(f[5]) or 0, day = tonumber(f[6]) or 0,
      keep = tonumber(f[7]) or 0, offers = tonumber(f[8]) or 0 }, n = tonumber(f[9]) or 0, items = {} }
  elseif kind == "IT" and incoming then
    local id = tonumber(f[3])
    if id then
      local name = f[8] or ""
      for i = 9, table.getn(f) do name = name .. "~" .. f[i] end   -- a name with "~" in it
      local info = EGM.Util.itemInfo(id)
      table.insert(incoming.items, { id = id, hold = tonumber(f[4]) or 0, pct = tonumber(f[5]) or 0, held = tonumber(f[6]) or 0,
        each = tonumber(f[7]) or 0, name = (info and info.name) or (name ~= "" and name) or ("Item " .. id), tex = info and info.tex })
    end
  elseif kind == "END" and incoming then
    T.cfg, T.items, T.wantOn = incoming.cfg, incoming.items, nil
    incoming, waiting = nil, false
    T.got = GetTime()
    if T.fillLimits then T.fillLimits() end
    if T.refresh then T.refresh() end
  elseif kind == "OK" or kind == "NO" then
    local text = f[3] or ""
    for i = 4, table.getn(f) do text = text .. "~" .. f[i] end
    if kind == "OK" then
      if PlaySound then PlaySound("LOOTWINDOWCOINSOUND") end
      say(text ~= "" and text or "Saved.", false)
    else
      T.wantOn = nil
      say(text ~= "" and text or "Refused.", true)
    end
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function()
  if arg1 ~= PREFIX or arg3 ~= "GUILD" then return end
  if arg4 ~= BOT then return end   -- only the guild bot speaks for the bank
  receive(arg2 or "")
end)

-- the page -------------------------------------------------------------------------------------------------------------
local function cfg() return T.cfg end
local function find(id)
  for i = 1, table.getn(T.items) do if T.items[i].id == id then return T.items[i] end end
  return nil
end
local function searching() return picker and picker.searching() end
local function selected() return not searching() and T.sel and find(T.sel) or nil end

local function boxTip(e, title, text)
  e:SetScript("OnEnter", function() K.tip(e, "ANCHOR_RIGHT", { title = title, lines = { text } }) end)
  e:SetScript("OnLeave", K.hideTip)
end

-- the limit boxes show the bot's values; a box being typed in keeps what is typed
function T.fillLimits()
  local c = cfg()
  if not (c and W.limit) then return end
  local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  for i = 1, table.getn(LIMITS) do
    local b = W.limit[i]
    if b ~= focus then b:SetText(tostring(c[LIMITS[i].key] or 0)) end
  end
end
local function changedLimits()
  local c, out = cfg(), {}
  if not c then return out end
  for i = 1, table.getn(LIMITS) do
    local b = W.limit[i]
    local v = K.num(b)
    if b:GetText() ~= "" and v ~= c[LIMITS[i].key] then table.insert(out, { key = LIMITS[i].key, v = math.min(v, LIMITS[i].max), label = LIMITS[i].label }) end
  end
  return out
end
function T.saveLimits()
  local ch = changedLimits()
  if table.getn(ch) == 0 then return end
  for i = 1, table.getn(ch) do send("SET~" .. ch[i].key .. "~" .. ch[i].v) end
  for i = 1, table.getn(W.limit) do W.limit[i]:ClearFocus() end
  say("Sent to the guild bot. Waiting for its answer...", false)
end

-- the item form: the picked item, hold up to, price %
local function formValues()
  return { id = picker.item, name = picker.name, hold = K.num(W.hold), pct = K.num(W.pct) }
end
local function loadItem(id)
  local e = id and find(id)
  W.hold:SetText(tostring(e and e.hold or 20))
  W.pct:SetText(tostring(e and e.pct or 50))
end
function T.saveItem()
  local v = formValues()
  if not v.id then return end
  local e = find(v.id)
  K.ask("EGM_BANKADMIN_ADD", (e and "Change" or "Add") .. " " .. (v.name or "?") .. ": the bank holds up to " .. v.hold .. " and pays " .. v.pct ..
    "% of the Auction House price?", e and "Save" or "Add", function()
    send("ADD~" .. v.id .. "~" .. v.hold .. "~" .. v.pct .. "~" .. clean(v.name))
    T.sel = v.id
    say("Sent to the guild bot. Waiting for its answer...", false)
  end)
end
function T.remove()
  local e = selected()
  if not e then return end
  K.ask("EGM_BANKADMIN_DEL", "Remove " .. e.name .. " from the bank's buy list? The bank stops buying it. What it holds stays in the bank.", "Remove",
    function()
      send("DEL~" .. e.id)
      say("Sent to the guild bot. Waiting for its answer...", false)
    end)
end
function T.setOn(v)
  if not cfg() then return end
  T.wantOn = v and true or false
  send(v and "ON~1" or "ON~0")
  say("Sent to the guild bot. Waiting for its answer...", false)
end

local function fill(e, cells)
  if not e.hold then K.fillResult(e, cells); return end
  cells[1]:SetText(K.item(e.id, e.name))
  cells[2]:SetText(e.hold)
  cells[3]:SetText(e.pct .. "%")
  cells[4]:SetText((e.held >= e.hold and K.GREEN or "") .. e.held .. (e.held >= e.hold and "|r" or ""))
  cells[5]:SetText(e.each > 0 and K.cell(e.each) or (K.GREY .. "no AH price|r"))
end
local function rowTip(row, e)
  if not e.hold then K.itemTip(row, e.id, e.name); return end
  local lines = {
    { "Holds up to", e.hold .. "", 1, 1, 1 }, { "Holds now", e.held .. "", 1, 1, 1 }, { "Price", e.pct .. "% of the AH price", 1, 1, 1 },
    { "Pays each", e.each > 0 and EGM.Util.moneyPlain(e.each) or "nothing: no usable AH price", 1, 1, 1 } }
  if e.held >= e.hold then table.insert(lines, { "Full: the bank buys no more of it.", 0.13, 1, 0.13 }) end
  table.insert(lines, { "Click to change it on the left.", 0.6, 0.6, 0.6 })
  K.itemTip(row, e.id, e.name, { lines = lines })
end

function T.update()
  if not (list and W.status) then return end
  local c = cfg()
  local find_ = searching()
  -- the switch
  local on = T.wantOn
  if on == nil then on = c and c.on or false end
  W.on.sync()
  if c then W.on:Enable() else W.on:Disable() end
  W.onNote:SetText(c and (on and (K.GREEN .. "ON|r: the bank buys at the prices below.") or (K.RED .. "OFF|r: the bank pays nothing.")) or
    (K.GREY .. "Waiting for the guild bot...|r"))
  -- limits
  local ch = changedLimits()
  K.setBtn(W.saveLimits, c and table.getn(ch) > 0, not c and "No settings from the guild bot yet." or "Change a number first.")
  -- the list
  if find_ then
    local res = picker.results
    list.setHeads(K.resultHeads(table.getn(res)))
    list.empty:SetText(table.getn(res) == 0 and (K.GREY .. "No tradeable item matches.|r") or "")
    local keep = list.sortKey
    list.sortKey, list.sel = nil, nil
    list.setData(res)
    list.sortKey = keep
  else
    list.setHeads(nil)
    list.sel = T.sel
    list.empty:SetText(table.getn(T.items) == 0 and (K.GREY .. (c and "The bank buys nothing yet. Pick an item on the left, set how many it holds and the price %, and add it." or
      "Asking the guild bot (" .. BOT .. ") for the bank's settings...") .. "|r") or "")
    list.setData(T.items)
  end
  -- item form
  local v = formValues()
  local e = v.id and find(v.id)
  W.add:SetText(e and "Save Item" or "Add Item")
  local why
  if not c then why = "No settings from the guild bot yet."
  elseif not v.id then why = "Pick an item first."
  elseif v.hold < 1 or v.hold > 100000 then why = "Hold up to: from 1 to 100000."
  elseif v.pct < 1 or v.pct > 100 then why = "Price %: from 1 to 100."
  elseif e and e.hold == v.hold and e.pct == v.pct then why = "Nothing changed."
  end
  K.setBtn(W.add, why == nil, why)
  local sel = selected()
  K.setBtn(W.remove, sel ~= nil, find_ and "These are search results. Empty the search box first." or "Select an item in the list first.")
  -- status line
  local text = ""
  if T.note then text = (T.noteBad and K.RED or K.GREEN) .. T.note .. "|r"
  elseif waiting and GetTime() - asked > 5 then text = K.RED .. "Guild bot offline - try later.|r"
  elseif T.got then text = K.GREY .. table.getn(T.items) .. " items on the buy list.|r" end
  W.status:SetText(text)
end

function T.select(id)
  T.sel = id
  local e = find(id)
  if e then picker.set(e.id, e.name); loadItem(e.id) end
  T.update()
end

function T.build(parent)
  K.hooks()
  K.caption("EGMBankAdminCaption", parent, "Guild Bank")
  -- buying on/off
  W.on = K.check("EGMBankAdminOn", parent, "Buying on", 26, -66, function()
    if T.wantOn ~= nil then return T.wantOn end
    return T.cfg and T.cfg.on or false
  end, function(v) T.setOn(v) end,
    { title = "Buying on", lines = { "On: the bank buys the items on the list from members and guests, by the limits below.",
      "Off: the bank pays nothing, whatever is on the list." } })
  W.onNote = K.label(parent, "GameFontHighlightSmall", 30, -88, "", 180, "EGMBankAdminOnNote")
  -- limits
  W.limit = {}
  for i = 1, table.getn(LIMITS) do
    local L, y = LIMITS[i], -110 - (i - 1) * 22
    local lab = K.label(parent, "GameFontNormalSmall", 28, y - 2, L.label .. (L.unit ~= "" and (" (" .. L.unit .. ")") or ""), 124)
    local b = K.box("EGMBankAdminLimit" .. i, parent, 46, 156, y, true, function() T.update() end, function() T.saveLimits() end)
    boxTip(b, L.label, L.tip .. (L.unit == "g" and " In gold." or ""))
    W.limit[i] = b
    lab:SetHeight(14)
  end
  W.saveLimits = K.button("EGMBankAdminSaveLimits", parent, 176, "Save Limits",
    { title = "Save Limits", help = "Sends the changed numbers to the guild bot, which saves them for the bank." }, function() T.saveLimits() end)
  W.saveLimits:SetPoint("TOPLEFT", parent, "TOPLEFT", 28, -222)
  -- the item form
  K.label(parent, "GameFontNormalSmall", 28, -254, "Item")
  picker = K.picker({ name = "EGMBankAdmin", parent = parent, x = 28, y = -268,
    onPick = function(id) T.sel = find(id) and id or nil; loadItem(id); picker.box:ClearFocus(); T.update() end,
    onSearch = function() T.note = nil; if list then list.top(); T.update() end end,
    onUnknown = function() say("Unknown item.", true) end })
  K.label(parent, "GameFontNormalSmall", 28, -312, "Hold up to")
  W.hold = K.box("EGMBankAdminHold", parent, 60, 34, -325, true, function() T.update() end, function() T.saveItem() end)
  boxTip(W.hold, "Hold up to", "The bank buys this item until it holds this many. Then it stops until some are sold or used.")
  K.label(parent, "GameFontNormalSmall", 120, -312, "Price %")
  W.pct = K.box("EGMBankAdminPct", parent, 40, 126, -325, true, function() T.update() end, function() T.saveItem() end)
  boxTip(W.pct, "Price %", "The bank pays this part of the Auction House price (the median of the last 11 days). 50 = half the AH price.")
  K.label(parent, "GameFontHighlightSmall", 170, -326, "%")
  W.hint = K.label(parent, "GameFontDisableSmall", 28, -346, "Shift-click an item or type its name. Click a row on the right to change it.", 180)
  W.add = K.formButton("EGMBankAdminAdd", parent, "Add Item",
    { title = "Add Item", help = "Adds the item to the bank's buy list, or saves its new numbers. The guild bot saves it." }, function() T.saveItem() end)
  -- the buy list
  list = K.list({ name = "EGMBankAdminList", parent = parent, x = 219, headY = -51, rowY = -73, cols = COLS, rows = ROWS, rowH = ROW_H, scrollRight = 792,
    key = function(e) return e.hold and e.id or ("i" .. e.id) end,
    sort = { name = function(e) return string.lower(e.name or "") end, hold = function(e) return e.hold or 0 end, pct = function(e) return e.pct or 0 end,
      held = function(e) return e.held or 0 end, each = function(e) return e.each or 0 end },
    desc = { hold = true, pct = true, held = true, each = true }, fill = fill,
    onSelect = function(id, e)
      if e and not e.hold then picker.pick(e.id, e.name); picker.endSearch() else T.select(id) end
    end,
    tip = rowTip })
  -- bottom bar
  W.close = K.close("EGMBankAdminClose", parent)
  W.remove = K.bar("EGMBankAdminRemove", parent, 100, "Remove Item", W.close, 0,
    { title = "Remove Item", help = "Takes the selected item off the bank's buy list. What the bank holds stays." }, function() T.remove() end)
  W.reload = K.bar("EGMBankAdminReload", parent, 80, "Refresh", W.remove, 0,
    { title = "Refresh", help = "Asks the guild bot for the bank's settings again." }, function() T.note = nil; T.ask(true); T.update() end)
  W.status = K.label(parent, "GameFontHighlightSmall", 224, -360, "", 560, "EGMBankAdminStatus")
  W.status:SetHeight(24); W.status:SetJustifyV("TOP")
  -- "no answer" after 10 s, and notes fade after 15 s
  local acc = 0
  parent:SetScript("OnUpdate", function()
    acc = acc + (arg1 or 0)
    if acc < 1 then return end
    acc = 0
    if T.note and GetTime() - (T.noteAt or 0) > 15 then T.note = nil end
    T.update()
  end)
  loadItem(nil)
  T.fillLimits()
end

function T.refresh()
  if not list then return end
  if not T.allowed() then EGM.UI.show(1); return end
  T.ask()
  T.update()
end

EGM.UI.registerTab(INDEX, T.build, T.refresh, "Auction")
