-- EGM tab 4: Statistics on the AH "Bid" art, laid out like a meter: per row a class-colored bar (value relative to
-- the best), rank (gold/silver/bronze for 1-3), class-colored name, the value and its case count in grey.
-- Metric and period buttons in the bottom bar. (2026-11-05: hard to read, wanted class colors)
EGM = EGM or {}
local T = {}
local f, cols, metricBtns, periodBtns
local metric, days = "volume", nil
local ROWS, ROW_H, ROW_GAP = 10, 26, 3
local COL_X, COL_W = { 30, 414 }, 370
local METRICS = {
  { "volume", "Volume", "Trading volume: gold of C.O.D. deliveries that were actually paid." },
  { "fulfillment", "Fulfillment", "Buyers: share of the ordered amount that was delivered and paid.\nSellers: paid deliveries of all sent deliveries." },
  { "payment", "Payment", "Buyers: C.O.D. mails paid after they were seen, and the average time to pay.\nSellers: share of sent deliveries the buyer paid." },
}
local PERIODS = { { nil, "All Time" }, { 7, "7 Days" }, { 30, "30 Days" } }
local RANK_COLOR = { "|cffffd100", "|cffd0d0d0", "|cffd08a4a" }
local ROLE_TITLE = { "Top Buyers", "Top Sellers" }

local function metricName() for i = 1, table.getn(METRICS) do if METRICS[i][1] == metric then return METRICS[i][2] end end; return "" end

local function valueText(r)
  if metric == "volume" then return EGM.Util.money(r.value), r.num .. (r.num == 1 and " trade" or " trades") end
  local extra = r.num .. "/" .. r.den
  if r.nd and r.nd > 0 then extra = extra .. "  avg " .. math.floor(r.delay / r.nd / 60) .. "m" end
  return r.value .. "%", extra
end

local function markSelected(btns, list, current, idx)
  for i = 1, table.getn(btns) do
    local t = getglobal(btns[i]:GetName() .. "Text")
    if list[i][idx] == current then btns[i]:LockHighlight(); if t then t:SetTextColor(1, 1, 1) end
    else btns[i]:UnlockHighlight(); if t then t:SetTextColor(1, 0.82, 0) end end
  end
end

local function update()
  if not f then return end
  markSelected(metricBtns, METRICS, metric, 1)
  markSelected(periodBtns, PERIODS, days, 1)
  local me = EGM.Util.player()
  local roles = { "buyers", "sellers" }
  for c = 1, 2 do
    local col = cols[c]
    col.head:SetText(ROLE_TITLE[c] .. "  |cff9d9d9d" .. metricName() .. "|r")
    local top = EGM.Stats.top(roles[c], metric, days)
    local best = 0
    for i = 1, table.getn(top) do if top[i].value > best then best = top[i].value end end
    for i = 1, ROWS do
      local row, r = col.rows[i], top[i]
      if r then
        local cr, cg, cb = 0.7, 0.7, 0.7
        if EGM.Roster and EGM.Roster.classRGB then cr, cg, cb = EGM.Roster.classRGB(r.name) end
        local frac = best > 0 and r.value / best or 0
        row.bar:SetWidth(math.max(2, frac * (COL_W - 4)))
        row.bar:SetVertexColor(cr, cg, cb, 0.35)
        row.rank:SetText((RANK_COLOR[i] or "|cff9d9d9d") .. i .. "|r")
        local hex = (EGM.Roster and EGM.Roster.classHex and EGM.Roster.classHex(r.name)) or "|cffffffff"
        row.name:SetText(hex .. r.name .. "|r")
        local v, extra = valueText(r)
        row.value:SetText(v)
        row.extra:SetText(extra)
        if r.name == me then row.mine:Show() else row.mine:Hide() end
        row:Show()
      else
        row:Hide()
      end
    end
    if table.getn(top) == 0 then col.empty:Show() else col.empty:Hide() end
  end
end

local function button(name, label, w, point, rel, relPoint, x, y, onClick, tip)
  local b = CreateFrame("Button", name, f, "UIPanelButtonTemplate")
  b:SetWidth(w); b:SetHeight(22)
  b:SetPoint(point, rel, relPoint, x, y)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  if tip then
    b:SetScript("OnEnter", function() GameTooltip:SetOwner(this, "ANCHOR_TOP"); GameTooltip:SetText(tip, 1, 1, 1, 1, 1); GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  return b
end

local function buildColumn(c)
  local x = COL_X[c]
  local col = { rows = {} }
  local h = CreateFrame("Button", "EGMStatsHead" .. c, f, "WhoFrameColumnHeaderTemplate")
  -- the first header starts right of the portrait (x 65, like BidQualitySort); the rows below start further left
  local hx, hw = (c == 1) and 65 or (x - 4), (c == 1) and (COL_W - 31) or (COL_W + 6)
  h:SetPoint("TOPLEFT", f, "TOPLEFT", hx, -52)
  if WhoFrameColumn_SetWidth then WhoFrameColumn_SetWidth(hw, h) else h:SetWidth(hw) end
  h:Disable()
  col.head = h
  for i = 1, ROWS do
    local row = CreateFrame("Frame", "EGMStatsRow" .. c .. "_" .. i, f)
    row:SetWidth(COL_W); row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", f, "TOPLEFT", x, -80 - (i - 1) * (ROW_H + ROW_GAP))
    row.bar = row:CreateTexture(nil, "BACKGROUND")
    row.bar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    row.bar:SetHeight(ROW_H - 2)
    row.bar:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.mine = row:CreateTexture(nil, "BORDER")
    row.mine:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row.mine:SetBlendMode("ADD"); row.mine:SetAlpha(0.35)
    row.mine:SetAllPoints(row)
    row.rank = row:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    row.rank:SetPoint("RIGHT", row, "LEFT", 28, 0)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", row, "LEFT", 36, 0)
    row.extra = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.extra:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.extra:SetWidth(96); row.extra:SetJustifyH("RIGHT")
    row.value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.value:SetPoint("RIGHT", row.extra, "LEFT", -6, 0)
    row:Hide()
    col.rows[i] = row
  end
  col.empty = f:CreateFontString(nil, "ARTWORK", "GameFontDisable")
  col.empty:SetPoint("TOP", f, "TOPLEFT", x + COL_W / 2, -130)
  col.empty:SetText("No paid trades yet")
  return col
end

function T.build(parent)
  f = parent
  cols = { buildColumn(1), buildColumn(2) }
  metricBtns, periodBtns = {}, {}
  for i = 1, table.getn(METRICS) do
    local m = METRICS[i][1]
    metricBtns[i] = button("EGMStatsMetric" .. i, METRICS[i][2], 100, "BOTTOMLEFT", f, "BOTTOMLEFT", 24 + (i - 1) * 100, 14, function() metric = m; update() end, METRICS[i][3])
  end
  local close = button("EGMStatsClose", "Close", 80, "BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 14, function() EGM.UI.hide() end)
  local prev = close
  for i = table.getn(PERIODS), 1, -1 do
    local d = PERIODS[i][1]
    periodBtns[i] = button("EGMStatsPeriod" .. i, PERIODS[i][2], 80, "RIGHT", prev, "LEFT", 0, 0, function() days = d; update() end)
    prev = periodBtns[i]
  end
  update()
end

function T.refresh() update() end

if EGM.UI and EGM.UI.registerTab then EGM.UI.registerTab(4, T.build, T.refresh, "Bid")
else EGM.PendingTabs = EGM.PendingTabs or {}; table.insert(EGM.PendingTabs, { index = 4, build = T.build, refresh = T.refresh, art = "Bid" }) end
