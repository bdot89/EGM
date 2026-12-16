-- EGM tab 6: Statistics on the AH "Browse" art. Left list: views, period, goods filter. Table: one figure per row, left half the
-- whole guild, right half "You" (this character), each with the number of cases it rests on. Goods and Prices open up: group ->
-- items -> price history (bars). No names but your own, except "Most active" in Market; My Cases shows order numbers only, so a
-- screenshot can be shared. Calculation: core/stats.lua, in small steps and only while this tab is open.
-- All state and widgets live on T / W (Lua 5.0: 32 upvalues per function).
EGM = EGM or {}
local T = { view = "overview", days = nil, group = nil, prof = nil, drill = nil, item = nil, rows = {}, shown = {}, job = nil, res = nil }
local W = { heads = {}, rows = {}, viewBtns = {}, periodBtns = {}, bars = { {}, {} } }
EGM.StatsTab = T

local ROWS, ROW_H = 17, 17
local NBARS = 10
local STEP = 150          -- units per frame, see core/stats.lua (a full guild journal is done in well under a second)
local X0 = 190            -- left edge of the table: 3 px inside the list box (187..814), as on its right (811)
-- columns: the figure, the guild's half, your half
local LABEL_X, LABEL_W = 198, 144
local HALF = { { x = 346, w = 232 }, { x = 578, w = 233 } }   -- the halves touch: their lines fall on the header edges (346, 578, 810)
local VAL_W, N_W = 118, 90
local VIEWS = {
  { "overview", "Overview", "The most important figures." },
  { "efficiency", "Efficiency", "How fast and how completely orders are delivered and paid." },
  { "goods", "Goods", "What is traded, by group of goods. Click a group to see its items, an item for its prices." },
  { "prices", "Prices", "What was paid per unit. Click an item for its price history." },
  { "sales", "Sales & Craft", "Sell offers, counter-offers and crafting." },
  { "market", "Market", "What is wanted and for sale right now, and who trades most." },
  { "cases", "My Cases", "Your own orders, sales and crafts one by one, with order numbers only." },
}
local PERIODS = { { 7, "7 Days" }, { 30, "30 Days" }, { nil, "All Time" } }
local CASE_COLS = { { "Order", 58 }, { "Kind", 84 }, { "Item", 148 }, { "Ordered", 54 }, { "Sent", 44 }, { "Paid", 44 }, { "First mail", 62 }, { "Paid after", 62 }, { "Result", 62 } }
local RESULT_COLOR = { fulfilled = "|cff20ff20", paid = "|cff20ff20", partly = "|cffffd100", open = "|cff7fbfff", ["on the way"] = "|cff7fbfff",
  expired = "|cff9d9d9d", cancelled = "|cff9d9d9d", returned = "|cffff8040", unknown = "|cff9d9d9d" }
local GREY = "|cff9d9d9d"
local SIDE_RGB = { { 0.85, 0.65, 0.13 }, { 0.25, 0.6, 0.95 } }

-- helpers -----------------------------------------------------------------------------------------------------
function T.help() local c = EGM.DB and EGM.DB.char; return not (c and c.helpTips == false) end
function T.viewName() for i = 1, table.getn(VIEWS) do if VIEWS[i][1] == T.view then return VIEWS[i][2] end end return "" end
function T.periodName() for i = 1, table.getn(PERIODS) do if PERIODS[i][1] == T.days then return PERIODS[i][2] end end return "" end
function T.goodsName()
  if not T.group then return "All Goods" end
  if T.group == "trade" and T.prof then return T.prof end
  return EGM.StatCalc.groupName(T.group)
end
function T.cut(s, n) s = s or ""; if string.len(s) > n then return string.sub(s, 1, n - 2) .. ".." end return s end

-- the two lines a screenshot needs: who, which guild, when, which period, how fresh
function T.headLines()
  local guild = EGM.DB and EGM.DB.guildName and EGM.DB.guildName()
  local d = date or (os and os.date)
  local now = EGM.Util.now()
  local day = d and d("%d %b %Y %H:%M", now) or ""
  local a = EGM.Util.player() .. (guild and ("  <" .. guild .. ">") or "") .. "    " .. day .. "    ErrorGuildMarket " .. tostring(EGM.VERSION)
  local per = T.days and (T.periodName() .. " (since " .. (d and d("%d %b", now - T.days * 86400) or "?") .. ")") or T.periodName()
  local m = EGM.DB and EGM.DB.syncMeta and EGM.DB.syncMeta()
  local sync = m and m.lastSync and (EGM.Util.ahAgeText(math.max(0, now - m.lastSync)) .. " ago") or "unknown"
  return a, T.viewName() .. "    Period: " .. per .. "    Goods: " .. T.goodsName() .. "    Last sync: " .. sync
end

-- calculation -------------------------------------------------------------------------------------------------
-- starts a new run when the filter or the orders changed (the orders' list is a new table after every rebuild), or after a
-- minute; the old figures stay on screen until the new ones are complete
function T.want(force)
  local key = tostring(T.days) .. "|" .. tostring(T.group) .. "|" .. tostring(T.prof)
  local list = EGM.Orders.list()
  local cur = T.job or T.res
  if not force and cur and cur.key == key and cur.src == list and EGM.Util.now() - cur.now < 60 then return end
  local j = EGM.StatCalc.start({ days = T.days, group = T.group, prof = T.prof })
  j.key, j.src = key, list
  if T.res and T.res.key ~= key then T.res = nil end -- never another filter's figures under this headline
  T.job = j
end
function T.tick()
  if not T.job then return false end
  if EGM.StatCalc.step(T.job, STEP) then
    T.res, T.job = T.job, nil
    T.paint()
  else
    T.paintProgress()
  end
  return true
end
-- for tests and tools: everything at once
function T.finish() T.want(); while T.job do T.tick() end end

-- rows --------------------------------------------------------------------------------------------------------
-- kept until the figures or what is shown change: bag events repaint the window often
function T.collect()
  if not T.res then return {} end
  local key = T.view .. "|" .. tostring(T.drill)
  if T.keptFor ~= T.res or T.keptKey ~= key then T.kept, T.keptFor, T.keptKey = T.build_rows(T.res), T.res, key end
  return T.kept
end
function T.build_rows(j)
  local S = EGM.StatCalc
  if T.view == "goods" then return S.goodsRows(j, T.drill) end
  if T.view == "prices" then return S.priceRows(j) end
  if T.view == "cases" then return S.caseRows(j) end
  return S.rows(j, T.view)
end

local function setHead(i, x, w, text)
  local h = W.heads[i]
  if not text then h:Hide(); return end
  h:ClearAllPoints()
  h:SetPoint("TOPLEFT", W.f, "TOPLEFT", x, -79)
  if WhoFrameColumn_SetWidth then WhoFrameColumn_SetWidth(w, h) else h:SetWidth(w) end
  h:SetText(text)
  h:Show()
end
function T.paintHeads()
  local n = table.getn(CASE_COLS)
  if T.view == "cases" then
    local x = X0
    for i = 1, n do setHead(i, x, CASE_COLS[i][2], CASE_COLS[i][1]); x = x + CASE_COLS[i][2] - 2 end
    return
  end
  local first = "Figure"
  if T.item then first = "Price history"
  elseif T.view == "goods" then first = T.drill and EGM.StatCalc.groupName(T.drill) or "Group"
  elseif T.view == "prices" then first = "Item" end
  local guild = EGM.DB and EGM.DB.guildName and EGM.DB.guildName()
  setHead(1, X0, 157, first)
  setHead(2, 346, 233, "EGM total" .. (guild and ("  <" .. T.cut(guild, 18) .. ">") or ""))
  setHead(3, 578, 233, "You  (" .. EGM.Util.player() .. ")")
  for i = 4, n do setHead(i) end
end
-- scale under the bars: 0 to 100 % for shares, 0 to the largest value for gold
function T.paintAxis(rows)
  local S = EGM.StatCalc
  for k = 1, 2 do
    local a = W.axis[k]
    local lo, mid, hi = "0%", "50%", "100%"
    if T.view == "cases" or T.view == "prices" or T.item or not rows[1] then lo, mid, hi = "", "", ""
    elseif T.view == "goods" or T.view == "market" then
      local best = 0
      if T.view == "goods" then
        for i = 1, table.getn(rows) do local v = rows[i].val and rows[i].val[k] or 0; if v > best then best = v end end
      elseif k == 1 then best = T.res and T.res.active[1] and T.res.active[1].value or 0 end
      if best > 0 then lo, mid, hi = "0", S.coins(best / 2), S.coins(best) elseif T.view == "goods" then lo, mid, hi = "", "", "" end
    end
    a[1]:SetText(lo); a[2]:SetText(mid); a[3]:SetText(hi)
    for i = 1, 3 do if lo == "" then a.line[i]:Hide() else a.line[i]:Show() end end
  end
end

local function clearRow(r)
  r.data = nil
  r.label:SetText(""); r.label:SetWidth(LABEL_W)
  for k = 1, 2 do local c = r.side[k]; c.bar:Hide(); c.value:SetText(""); c.n:SetText("") end
  for i = 1, table.getn(CASE_COLS) do r.cells[i]:SetText("") end
  r.line:Hide()
end
local function fillSide(c, cell)
  if not cell then return end
  c.value:SetText((cell.few and GREY or "") .. (cell.text or "") .. (cell.few and "|r" or ""))
  c.n:SetText(cell.n or "")
  if cell.frac and cell.frac > 0 then
    c.bar:SetWidth(math.max(2, cell.frac * (c.w - 3)))   -- stops 1 px before the next line
    c.bar:Show()
  end
end
local function fillCase(r, d)
  local v = { "#" .. d.no, d.role, EGM.Util.qualityText(d.item, T.cut(d.name or "?", 22)), d.ordered, d.sent, d.paid,
    d.first and EGM.StatCalc.timeText(d.first) or "-", d.payAfter and EGM.StatCalc.timeText(d.payAfter) or "-", (RESULT_COLOR[d.result] or "") .. d.result .. "|r" }
  for i = 1, table.getn(CASE_COLS) do r.cells[i]:SetText(v[i]) end
end
local function fillRow(r, d)
  clearRow(r)
  r.data = d
  if d.role then fillCase(r, d)
  elseif d.head then
    r.label:SetWidth(300)
    r.label:SetText("|cffffd100" .. d.head .. "|r")
    r.line:Show()
  else
    local t = d.label
    if d.item then t = EGM.Util.qualityText(d.item, T.cut(t, 23))
    elseif d.player then t = (EGM.Roster and EGM.Roster.classHex and EGM.Roster.classHex(d.player) or "|cffffffff") .. t .. "|r" end
    r.label:SetText(t)
    fillSide(r.side[1], d.g); fillSide(r.side[2], d.y)
  end
  r:Show()
end

function T.paintProgress()
  if not W.note then return end
  if T.job and not T.res then W.note:SetText(GREY .. "Calculating " .. math.floor(EGM.StatCalc.progress(T.job) * 100) .. "%|r") end
end

local function mark(btns, list, current)
  for i = 1, table.getn(btns) do
    local b, on = btns[i], list[i][1] == current
    b._checked = on
    if b._selTex then if on then b._selTex:Show() else b._selTex:Hide() end end
    if b._label then if on then b._label:SetTextColor(1, 1, 1) else b._label:SetTextColor(1, 0.82, 0) end end
  end
end

function T.paint()
  if not W.f then return end
  mark(W.viewBtns, VIEWS, T.view)
  mark(W.periodBtns, PERIODS, T.days)
  W.goodsBtn._label:SetText("Goods: " .. T.goodsName())
  local a, b = T.headLines()
  W.info1:SetText(a); W.info2:SetText(b)
  T.paintHeads()
  local chart = T.item and T.res and true or false
  if T.drill or T.item then W.back:Show() else W.back:Hide() end
  T.rows = chart and {} or T.sorted(T.collect())
  local n = table.getn(T.rows)
  FauxScrollFrame_Update(W.scroll, n, ROWS, ROW_H)
  local off = math.min(FauxScrollFrame_GetOffset(W.scroll), math.max(0, n - ROWS))
  T.shown = {}
  for i = 1, ROWS do
    local d = T.rows[i + off]
    if d then fillRow(W.rows[i], d); T.shown[i] = d else clearRow(W.rows[i]); W.rows[i]:Hide() end
  end
  T.paintAxis(T.rows)
  if chart then T.paintChart() else W.chart:Hide() end
  if not T.res then W.note:SetText(GREY .. "Calculating...|r")
  elseif n == 0 and not chart then W.note:SetText(GREY .. (T.view == "cases" and "You have no cases here yet." or "Nothing traded here yet.") .. "|r")
  else W.note:SetText("") end
end

-- price history: one bar per time span, the guild's average left, yours right, same scale -----------------------
function T.paintChart()
  local S = EGM.StatCalc
  local bars, top = S.history(T.res, T.item, NBARS)
  local it = T.res.items[T.item]
  W.chart:Show()
  local max = S.axisTop(top)
  W.chartTitle:SetText(EGM.Util.qualityText(T.item, (it and it.name) or ("Item " .. T.item)) .. GREY .. "   average paid price per unit|r")
  local d = date or (os and os.date)
  for k = 1, 2 do
    local p = W.panels[k]
    local t = it and (k == 1 and it.g or it.y)
    p.top:SetText(EGM.Util.money(max)); p.mid:SetText(EGM.Util.money(math.floor(max / 2))); p.zero:SetText("0")
    local n = table.getn(bars)
    local w = math.floor((p.w - 8) / math.max(n, 5))
    for i = 1, NBARS do
      local b, x = bars[i], W.bars[k][i]
      local v = b and t and t.n >= S.MIN and (k == 1 and b.g or b.y) or nil
      x.data, x.side = b, k
      if v then
        x:ClearAllPoints()
        x:SetPoint("BOTTOMLEFT", W.f, "TOPLEFT", p.x + 4 + (i - 1) * w, -352)
        x:SetWidth(math.max(4, w - 4)); x:SetHeight(math.max(2, p.h * v / max))
        x:Show()
      else x:Hide() end
    end
    if n > 0 and d then p.from:SetText(d("%d %b", bars[1].from)); p.to:SetText(d("%d %b", bars[n].to)) else p.from:SetText(""); p.to:SetText("") end
    if t and t.n > 0 and t.n < S.MIN then
      p.sum:SetText(GREY .. S.TOO_FEW .. " (" .. t.n .. ")|r"); p.none:SetText("")
    elseif t and t.n > 0 then
      p.sum:SetText(t.n .. (t.n == 1 and " trade" or " trades") .. ", lowest " .. EGM.Util.money(t.min) .. ", highest " .. EGM.Util.money(t.max))
      p.none:SetText("")
    else p.sum:SetText(""); p.none:SetText(GREY .. (k == 1 and "No paid trade yet." or "You have no paid trade yet.") .. "|r") end
  end
end

-- actions -----------------------------------------------------------------------------------------------------
local function resetScroll() T.sort = nil; if W.scroll then EGM.UI.K.scrollTop(W.scroll) end end
-- a column click sorts the tables (Goods, Prices, My Cases); again turns it round, a third time the normal order
local CASE_KEY = { "no", "role", "name", "ordered", "sent", "paid", "first", "payAfter", "result" }
function T.sortable() return not T.item and (T.view == "goods" or T.view == "prices" or T.view == "cases") end
function T.sortBy(i)
  if not T.sortable() then return end
  local down = not (i == 1 or (T.view == "cases" and (i == 2 or i == 3 or i == 9)))
  if T.sort ~= i then T.sort, T.down = i, down elseif T.down == down then T.down = not down else T.sort = nil end
  T.paint()
end
function T.sorted(rows)
  if not T.sort or not T.sortable() then return rows end
  local out, pos = {}, {}
  local function key(d)
    local v
    if T.view == "cases" then v = d[CASE_KEY[T.sort]] elseif T.sort == 1 then v = d.label else v = d.val and d.val[T.sort - 1] end
    if type(v) == "string" then return string.lower(v) end
    return v or -1
  end
  for i = 1, table.getn(rows) do out[i] = rows[i]; pos[rows[i]] = i end
  table.sort(out, function(a, b)
    local va, vb = key(a), key(b)
    if va ~= vb then if T.down then return va > vb end return va < vb end
    return pos[a] < pos[b]
  end)
  return out
end
function T.refresh() if not W.f then return end T.want(); T.paint() end
function T.setView(v) T.view, T.drill, T.item = v, nil, nil; resetScroll(); T.refresh() end
function T.setPeriod(days) T.days = days; resetScroll(); T.refresh() end
function T.setGroup(g, prof) T.group, T.prof = g, prof; T.drill, T.item = nil, nil; resetScroll(); T.refresh() end
function T.state() return T.view, T.days, T.group, T.prof, T.drill, T.item end
function T.back()
  if T.item then T.item = nil elseif T.drill then T.drill = nil end
  resetScroll(); T.refresh()
end
function T.click(d)
  if not d then return end
  if T.view == "goods" and d.key then T.drill = d.key; resetScroll(); T.refresh()
  elseif (T.view == "goods" or T.view == "prices") and d.item then T.item = d.item; resetScroll(); T.refresh() end
end

-- tooltips ----------------------------------------------------------------------------------------------------
function T.rowTip(owner, d)
  if not d or d.head then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if d.role then
    GameTooltip:SetText("Order #" .. d.no, 1, 0.82, 0)
    GameTooltip:AddLine(d.role .. ": " .. (d.name or "?"), 1, 1, 1)
    GameTooltip:AddDoubleLine("Ordered / sent / paid", d.ordered .. " / " .. d.sent .. " / " .. d.paid, 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("First mail after", EGM.StatCalc.timeText(d.first), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Paid after the mail was seen", EGM.StatCalc.timeText(d.payAfter), 1, 1, 1, 1, 1, 1)
    if d.result == "unknown" and T.help() then GameTooltip:AddLine("Unknown: no payment recorded. It may have happened while ErrorGuildMarket could not see it.", 0.7, 0.7, 0.7, 1) end
    GameTooltip:Show()
    return
  end
  GameTooltip:SetText(d.label, 1, 0.82, 0)
  local function side(name, c)
    if c and c.text and c.text ~= "" then GameTooltip:AddDoubleLine(name, c.text .. ((c.n and c.n ~= "") and ("  " .. GREY .. c.n .. "|r") or ""), 1, 1, 1, 1, 1, 1) end
  end
  side("EGM total", d.g); side("You", d.y)
  if T.help() and d.tip then for i = 1, math.min(7, table.getn(d.tip)) do GameTooltip:AddLine(d.tip[i], 0.8, 0.8, 0.8) end end
  GameTooltip:Show()
end
function T.barTip(owner, b, side)
  if not b then return end
  local v, n = b.g, b.gn
  if side == 2 then v, n = b.y, b.yn end
  if not v then return end
  local d = date or (os and os.date)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:SetText((side == 1 and "EGM total" or "You"), 1, 0.82, 0)
  if d then GameTooltip:AddLine(d("%d %b", b.from) .. " - " .. d("%d %b", b.to), 1, 1, 1) end
  GameTooltip:AddDoubleLine("Average per unit", EGM.Util.moneyPlain(math.floor(v + 0.5)), 1, 1, 1, 1, 1, 1)
  GameTooltip:AddDoubleLine("Trades", n, 1, 1, 1, 1, 1, 1)
  GameTooltip:Show()
end

-- widgets -----------------------------------------------------------------------------------------------------
local function tipOn(b, title, text)
  b:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_RIGHT"); GameTooltip:SetText(title, 1, 0.82, 0)
    if T.help() and text then GameTooltip:AddLine(text, 1, 1, 1, 1) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function fsAt(parent, font, x, y, w, name)
  local fs = parent:CreateFontString(name, "ARTWORK", font)
  fs:SetPoint("TOPLEFT", W.f, "TOPLEFT", x, y)
  if w then fs:SetWidth(w); fs:SetHeight(12); fs:SetJustifyH("LEFT") end
  return fs
end

-- goods filter: the groups as a menu, Trade Goods with its professions as a second level
function T.goodsMenu()
  local level = UIDROPDOWNMENU_MENU_LEVEL or 1
  local function entry(text, group, prof, arrow)
    local info = {}
    info.text = text
    info.checked = (T.group == group and T.prof == prof) and 1 or nil
    info.hasArrow = arrow and 1 or nil
    info.value = group or "all"
    info.func = function() T.setGroup(group, prof); if CloseDropDownMenus then CloseDropDownMenus() end end
    UIDropDownMenu_AddButton(info, level)
  end
  if level == 1 then
    entry("All Goods", nil, nil)
    local g = EGM.StatCalc.GROUPS
    for i = 1, table.getn(g) do entry(g[i][2], g[i][1], nil, g[i][1] == "trade") end
  elseif UIDROPDOWNMENU_MENU_VALUE == "trade" then
    local p = EGM.StatCalc.professions()
    for i = 1, table.getn(p) do entry(p[i], "trade", p[i]) end
  end
end

function T.buildFilters()
  EGM.UI.K.caption("EGMStatsCaption", W.f, "View", 85, -85)
  local mk = EGM.UI.filterButton
  local prev
  for i = 1, table.getn(VIEWS) do
    local v = VIEWS[i]
    local b
    if prev then b = mk(W.f, "EGMStatsView" .. i, v[2], prev, 0, -1, function() T.setView(v[1]) end)
    else b = mk(W.f, "EGMStatsView" .. i, v[2], nil, 23, -105, function() T.setView(v[1]) end) end
    tipOn(b, v[2], v[3])
    prev = b; W.viewBtns[i] = b
  end
  for i = 1, table.getn(PERIODS) do
    local d = PERIODS[i][1]
    local b = mk(W.f, "EGMStatsPeriod" .. i, PERIODS[i][2], prev, 0, i == 1 and -10 or -1, function() T.setPeriod(d) end)
    tipOn(b, PERIODS[i][2], "Counts orders, offers and deliveries made in this time. What is open right now is always shown.")
    prev = b; W.periodBtns[i] = b
  end
  local g = mk(W.f, "EGMStatsGoods", "Goods: All Goods", prev, 0, -10, function()
    if ToggleDropDownMenu then ToggleDropDownMenu(1, nil, W.menu, "EGMStatsGoods", 8, 2) end
  end)
  tipOn(g, "Goods", "Only this group of goods. Trade Goods can be narrowed down to a profession: the goods its recipes use.")
  W.goodsBtn = g
  W.menu = CreateFrame("Frame", "EGMStatsGoodsMenu", W.f, "UIDropDownMenuTemplate")
  W.menu:Hide()
  if UIDropDownMenu_Initialize then UIDropDownMenu_Initialize(W.menu, T.goodsMenu, "MENU") end
end

local function buildRow(i)
  local r = CreateFrame("Button", "EGMStatsRow" .. i, W.f)
  r:SetWidth(617); r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", W.f, "TOPLEFT", X0 + 4, -103 - (i - 1) * ROW_H)
  local base = X0 + 4
  local hl = r:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetVertexColor(1, 1, 1, 0.2)
  hl:SetAllPoints(r)
  r.line = r:CreateTexture(nil, "BACKGROUND")
  r.line:SetTexture("Interface\\Buttons\\WHITE8X8")
  r.line:SetVertexColor(1, 0.82, 0, 0.25)
  r.line:SetWidth(621); r.line:SetHeight(1)   -- 190..810: the full width under the headers
  r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", X0 - (X0 + 4), 1)
  r.label = r:CreateFontString("EGMStatsRow" .. i .. "Label", "OVERLAY", "GameFontHighlightSmall")
  r.label:SetPoint("LEFT", r, "LEFT", LABEL_X - base, 0)
  r.label:SetWidth(LABEL_W); r.label:SetHeight(12); r.label:SetJustifyH("LEFT")
  r.side = {}
  for k = 1, 2 do
    local c, h = { w = HALF[k].w }, HALF[k]
    c.bar = r:CreateTexture("EGMStatsRow" .. i .. "Bar" .. k, "BACKGROUND")
    c.bar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    c.bar:SetHeight(ROW_H - 3)
    c.bar:SetPoint("LEFT", r, "LEFT", h.x - base + 1, 0)
    c.bar:SetVertexColor(SIDE_RGB[k][1], SIDE_RGB[k][2], SIDE_RGB[k][3], 0.35)
    c.value = r:CreateFontString("EGMStatsRow" .. i .. "Value" .. k, "OVERLAY", "GameFontHighlightSmall")
    c.value:SetPoint("LEFT", r, "LEFT", h.x - base + 4, 0)
    c.value:SetWidth(VAL_W); c.value:SetHeight(12); c.value:SetJustifyH("LEFT")
    c.n = r:CreateFontString("EGMStatsRow" .. i .. "N" .. k, "OVERLAY", "GameFontDisableSmall")
    c.n:SetPoint("RIGHT", r, "LEFT", h.x - base + h.w - 4, 0)
    c.n:SetWidth(N_W); c.n:SetHeight(12); c.n:SetJustifyH("RIGHT")
    r.side[k] = c
  end
  r.cells = {}
  local x = X0
  for c = 1, table.getn(CASE_COLS) do
    local fs = r:CreateFontString("EGMStatsRow" .. i .. "Cell" .. c, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", r, "LEFT", x - base + 8, 0)
    fs:SetWidth(CASE_COLS[c][2] - 10); fs:SetHeight(12); fs:SetJustifyH("LEFT")
    r.cells[c] = fs
    x = x + CASE_COLS[c][2] - 2
  end
  r:SetScript("OnClick", function() T.click(this.data) end)
  r:SetScript("OnEnter", function() T.rowTip(this, this.data) end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:Hide()
  W.rows[i] = r
end

function T.buildTable()
  for i = 1, table.getn(CASE_COLS) do
    local h = CreateFrame("Button", "EGMStatsHead" .. i, W.f, "WhoFrameColumnHeaderTemplate")
    h:SetPoint("TOPLEFT", W.f, "TOPLEFT", X0, -79)
    local n = i
    h:SetScript("OnClick", function() T.sortBy(n) end)
    W.heads[i] = h
    if EGM.UI.K.Skin then EGM.UI.K.Skin.colHead(h, i == 1) end
  end
  for i = 1, ROWS do buildRow(i) end
  W.scroll = CreateFrame("ScrollFrame", "EGMStatsScroll", W.f, "FauxScrollFrameTemplate")
  W.scroll:SetPoint("TOPLEFT", W.f, "TOPLEFT", X0, -103)
  W.scroll:SetPoint("TOPRIGHT", W.f, "TOPLEFT", 789, -103)   -- its bar (+6, 16 wide) ends at 811, inside the box
  W.scroll:SetHeight(ROWS * ROW_H)
  W.scroll:SetScript("OnVerticalScroll", function() FauxScrollFrame_OnVerticalScroll(ROW_H, T.paint) end)
  W.note = fsAt(W.f, "GameFontNormal", 200, -130, 560, "EGMStatsNote")
  W.axis = {}
  for k = 1, 2 do
    local h, a = HALF[k], { line = {} }
    local just = { "LEFT", "CENTER", "RIGHT" }
    for i = 1, 3 do
      local x = h.x + math.floor((i - 1) * h.w / 2)
      local l = W.f:CreateTexture(nil, "BACKGROUND")
      l:SetTexture("Interface\\Buttons\\WHITE8X8"); l:SetVertexColor(1, 1, 1, 0.12)
      l:SetWidth(1); l:SetHeight(ROWS * ROW_H)
      l:SetPoint("TOPLEFT", W.f, "TOPLEFT", (k == 2 and i == 3) and (h.x + h.w - 1) or x, -103)
      a.line[i] = l
      local fs = W.f:CreateFontString("EGMStatsAxis" .. k .. "_" .. i, "ARTWORK", "GameFontDisableSmall")
      fs:SetWidth(72); fs:SetHeight(12); fs:SetJustifyH(just[i])
      fs:SetPoint("TOPLEFT", W.f, "TOPLEFT", h.x + (i - 1) * (h.w - 72) / 2, -396)
      a[i] = fs
    end
    W.axis[k] = a
  end
end

-- two panels side by side, the same scale: axis line, three scale labels, bars, first and last day
function T.buildChart()
  local c = CreateFrame("Frame", "EGMStatsChart", W.f)
  c:SetAllPoints(W.f)
  W.chart = c
  W.chartTitle = fsAt(c, "GameFontNormal", 200, -110, 580, "EGMStatsChartTitle")
  W.panels = {}
  local xs = { 262, 562 }
  for k = 1, 2 do
    local p = { x = xs[k], w = 224, h = 190 }
    local function line(x, y, w, h, a)
      local t = c:CreateTexture(nil, "BACKGROUND")
      t:SetTexture("Interface\\Buttons\\WHITE8X8"); t:SetVertexColor(1, 1, 1, a)
      t:SetWidth(w); t:SetHeight(h); t:SetPoint("TOPLEFT", W.f, "TOPLEFT", x, y)
    end
    line(p.x, -162, 1, p.h + 1, 0.6); line(p.x, -352, p.w, 1, 0.6)
    line(p.x, -162, p.w, 1, 0.15); line(p.x, -257, p.w, 1, 0.15)
    local function axis(y)
      local fs = c:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
      fs:SetPoint("TOPRIGHT", W.f, "TOPLEFT", p.x - 4, y); fs:SetWidth(64); fs:SetHeight(12); fs:SetJustifyH("RIGHT")
      return fs
    end
    p.top, p.mid, p.zero = axis(-156), axis(-251), axis(-346)
    p.sum = fsAt(c, "GameFontHighlightSmall", p.x - 62, -134, 290)
    p.none = fsAt(c, "GameFontHighlightSmall", p.x + 20, -250, 190)
    p.from = fsAt(c, "GameFontDisableSmall", p.x, -356, 60)
    p.to = c:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    p.to:SetPoint("TOPRIGHT", W.f, "TOPLEFT", p.x + p.w, -356); p.to:SetWidth(60); p.to:SetHeight(12); p.to:SetJustifyH("RIGHT")
    W.panels[k] = p
    for i = 1, NBARS do
      local b = CreateFrame("Button", "EGMStatsChart" .. k .. "Bar" .. i, c)
      local tex = b:CreateTexture(nil, "ARTWORK")
      tex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
      tex:SetVertexColor(SIDE_RGB[k][1], SIDE_RGB[k][2], SIDE_RGB[k][3], 0.9)
      tex:SetAllPoints(b)
      b:SetScript("OnEnter", function() T.barTip(this, this.data, this.side) end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      b:Hide()
      W.bars[k][i] = b
    end
  end
  c:Hide()
end

function T.buildBar()
  local close = CreateFrame("Button", "EGMStatsClose", W.f, "UIPanelButtonTemplate")
  close:SetWidth(80); close:SetHeight(22)
  close:SetPoint("BOTTOMRIGHT", W.f, "BOTTOMRIGHT", -8, 14)
  close:SetText("Close")
  close:SetScript("OnClick", function() EGM.UI.hide() end)
  W.back = CreateFrame("Button", "EGMStatsBack", W.f, "UIPanelButtonTemplate")
  W.back:SetWidth(80); W.back:SetHeight(22)
  W.back:SetPoint("RIGHT", close, "LEFT", 0, 0)
  W.back:SetText("Back")
  W.back:SetScript("OnClick", function() T.back() end)
  W.back:Hide()
end

function T.build(parent)
  W.f = parent
  W.info1 = fsAt(parent, "GameFontNormalSmall", 80, -40, 710, "EGMStatsInfo1")
  W.info2 = fsAt(parent, "GameFontHighlightSmall", 80, -58, 710, "EGMStatsInfo2")
  T.buildFilters()
  T.buildTable()
  T.buildChart()
  T.buildBar()
  -- a child of the tab: its OnUpdate runs only while the tab is open
  local drv = CreateFrame("Frame", "EGMStatsDriver", parent)
  local acc = 0
  drv:SetScript("OnUpdate", function()
    if T.tick() then return end
    acc = acc + (arg1 or 0)
    if acc < 0.5 then return end
    acc = 0
    T.want()
  end)
  T.want()
  T.paint()
end
T.widgets = W

if EGM.UI and EGM.UI.registerTab then EGM.UI.registerTab(6, T.build, T.refresh, "Browse")
else EGM.PendingTabs = EGM.PendingTabs or {}; table.insert(EGM.PendingTabs, { index = 6, build = T.build, refresh = T.refresh, art = "Browse" }) end
