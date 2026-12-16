-- EGM item tooltips: lists the open guild orders and the guild's items for sale under the item info (option "tooltip", default
-- on), and the guild market numbers (option "statTips", or while Shift is held).
-- 1.12 has no hooksecurefunc: every tooltip method is wrapped (original first, then our lines, then Show to resize).
EGM = EGM or {}
EGM.Tooltip = EGM.Tooltip or {}
local T = EGM.Tooltip

local MAX_ROWS = 3
local sales = {} -- open listings per item id, cheapest first
local byItem, byName, dirty = {}, {}, true -- cache of open orders per item id / item name, rebuilt on STATE and ROSTER

local function enabled()
  local c = EGM.DB and EGM.DB.char
  return not (c and c.tooltip == false)
end

local function better(a, b)
  if a.price ~= b.price then return a.price > b.price end
  return a.created < b.created
end

local function rebuild()
  byItem, byName, dirty = {}, {}, false
  local list = EGM.Orders and EGM.Orders.list and EGM.Orders.list() or {}
  for i = 1, table.getn(list) do
    local o = list[i]
    -- same rule as Browse: open orders of current guild members (Orders.list already hides the others)
    if o.state == "open" and (o.open or 0) > 0 and not o.expired then
      local row = { price = o.price, qty = o.open, buyer = o.buyer, created = o.created or 0, exp = o.exp or 0, order = o }
      local e = byItem[o.item]
      if not e then e = { rows = {} }; byItem[o.item] = e end
      table.insert(e.rows, row)
      if o.name then byName[o.name] = o.item end
    end
  end
  for _, e in pairs(byItem) do table.sort(e.rows, better) end
  sales = {}
  local ls = EGM.Listings and EGM.Listings.list and EGM.Listings.list() or {}
  for i = 1, table.getn(ls) do
    local l = ls[i]
    if l.state == "open" and (l.avail or 0) > 0 then
      local s = sales[l.item]
      if not s then s = {}; sales[l.item] = s end
      table.insert(s, { price = EGM.Bank.priceFor(l, EGM.Util.player()), qty = l.avail, seller = l.seller, exp = l.exp or 0, created = l.created or 0 })
      if l.name then byName[l.name] = byName[l.name] or l.item end
    end
  end
  for _, s in pairs(sales) do
    table.sort(s, function(a, b) if a.price ~= b.price then return a.price < b.price end return a.created < b.created end)
  end
end
function T.invalidate() dirty = true end
EGM.On("STATE", T.invalidate)
EGM.On("ROSTER", function(structural) if structural ~= false then T.invalidate() end end) -- not for a login/logout

-- { {text, r, g, b}, ... } for an item (id, or name when only the name is known); empty table = nothing to show
function T.lines(id, name)
  local out = {}
  if not enabled() then return out end
  if dirty then rebuild() end
  id = tonumber(id) or (name and byName[name])
  local e = id and byItem[id]
  local now = EGM.Util.now()
  local rows, total = {}, 0
  for i = 1, e and table.getn(e.rows) or 0 do
    local r = e.rows[i]
    -- an order reserved for someone else is none of our business (only its seller and buyer see it)
    local visible = not (EGM.Orders and EGM.Orders.visibleTo) or EGM.Orders.visibleTo(r.order)
    if r.exp > now and visible then table.insert(rows, r); total = total + r.qty end
  end
  local me = EGM.Util.player()
  -- what the guild sells, cheapest first; after the orders
  local function addSales()
    local s, n, best = id and sales[id], 0, nil
    for i = 1, s and table.getn(s) or 0 do
      if s[i].exp > now then n = n + s[i].qty; best = best or s[i] end
    end
    if best then
      table.insert(out, { string.format("Guild sells: %d from %s (%s)", n, EGM.Util.moneyPlain(best.price), best.seller .. (best.seller == me and ", you" or "")), 0.4, 0.85, 0.4 })
    end
  end
  if table.getn(rows) == 0 then addSales(); return out end
  local function who(r)
    local o = r.order
    if o and o.seller and o.seller == me then return r.buyer .. " (reserved for you)" end
    return r.buyer .. (r.buyer == me and " (you)" or "")
  end
  table.insert(out, { string.format("Guild orders: %d open - best %s (%s)", total, EGM.Util.moneyPlain(rows[1].price), who(rows[1])), 0.85, 0.31, 0.17 })
  if table.getn(rows) > 1 then
    for i = 1, math.min(MAX_ROWS, table.getn(rows)) do
      local r = rows[i]
      table.insert(out, { string.format("  %dx %s - %s", r.qty, EGM.Util.moneyPlain(r.price), who(r)), 0.85, 0.85, 0.85 })
    end
  end
  addSales()
  return out
end

-- guild market numbers of an item (option, or Shift): only what is known, nothing for items nobody traded
function T.statLines(id)
  local K = EGM.UI and EGM.UI.K
  if not (K and K.statsOn() and EGM.UI.statLines) then return {} end
  local c = id and EGM.StatCalc and EGM.StatCalc.item and EGM.StatCalc.item(id)
  if not c or not ((c.n or 0) > 0 or (c.feeN or 0) > 0) then return {} end
  local out = {}
  EGM.UI.statLines("buy", id, function(left, right) table.insert(out, { left, right }) end)
  if (c.feeN or 0) > 0 and c.lastFee then table.insert(out, { "Last crafting fee", EGM.Util.moneyPlain(c.lastFee) }) end
  return out
end

-- adds the lines to a tooltip that just showed an item
function T.decorate(tt, link, name)
  if not tt then return end
  local id, linkName = EGM.Util.itemIdFromLink(link)
  local lines = T.lines(id, linkName or name)
  local stats = T.statLines(tonumber(id) or (name and byName[name]))
  if table.getn(lines) == 0 and table.getn(stats) == 0 then return end
  for i = 1, table.getn(lines) do
    local l = lines[i]
    tt:AddLine(l[1], l[2], l[3], l[4])
  end
  if table.getn(stats) > 0 then
    tt:AddLine("Guild market", 1, 0.82, 0)
    for i = 1, table.getn(stats) do tt:AddDoubleLine(stats[i][1], stats[i][2] or "", 0.7, 0.7, 0.7, 1, 1, 1) end
  end
  tt:Show() -- resizes the tooltip to the new lines
end

-- how each tooltip method tells us the item: link(a1, a2) or name(a1, a2)
local function inboxName(i) local n = GetInboxItem and GetInboxItem(i); return n end
local function sendMailName() local n = GetSendMailItem and GetSendMailItem(); return n end
local SOURCES = {
  SetBagItem = { link = function(b, s) return GetContainerItemLink and GetContainerItemLink(b, s) end },
  SetInventoryItem = { link = function(u, s) return GetInventoryItemLink and GetInventoryItemLink(u, s) end },
  SetHyperlink = { link = function(l) return l end },
  SetLootItem = { link = function(s) return GetLootSlotLink and GetLootSlotLink(s) end },
  SetMerchantItem = { link = function(i) return GetMerchantItemLink and GetMerchantItemLink(i) end },
  SetAuctionItem = { link = function(t, i) return GetAuctionItemLink and GetAuctionItemLink(t, i) end },
  SetTradePlayerItem = { link = function(i) return GetTradePlayerItemLink and GetTradePlayerItemLink(i) end },
  SetTradeTargetItem = { link = function(i) return GetTradeTargetItemLink and GetTradeTargetItemLink(i) end },
  SetCraftItem = { link = function(i, r) return GetCraftReagentItemLink and GetCraftReagentItemLink(i, r) end },
  SetTradeSkillItem = { link = function(i, r)
    if r then return GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, r) end
    return GetTradeSkillItemLink and GetTradeSkillItemLink(i)
  end },
  SetQuestItem = { link = function(t, i) return GetQuestItemLink and GetQuestItemLink(t, i) end },
  SetQuestLogItem = { link = function(t, i) return GetQuestLogItemLink and GetQuestLogItemLink(t, i) end },
  SetInboxItem = { name = inboxName },
  SetSendMailItem = { name = sendMailName },
}

-- wraps tt[method]; the original runs first with all its arguments and returns unchanged
function T.wrap(tt, method, src)
  local orig = tt and tt[method]
  if type(orig) ~= "function" then return false end
  tt[method] = function(self, a1, a2, a3, a4)
    local r1, r2, r3 = orig(self, a1, a2, a3, a4)
    -- not while one of our own tooltips shows the item (its rows say it already)
    if not T.mute then
      local link, name
      if src.link then link = src.link(a1, a2) end
      if src.name then name = src.name(a1, a2) end
      if link or name then T.decorate(self, link, name) end
    end
    return r1, r2, r3
  end
  return true
end

function T.install()
  for method, src in pairs(SOURCES) do
    T.wrap(GameTooltip, method, src)
  end
  if ItemRefTooltip then T.wrap(ItemRefTooltip, "SetHyperlink", SOURCES.SetHyperlink) end
end
T.install()
