-- EGM tab 6: Supplies (supply kits) on the AH "Auction" art: left panel = kit list + settings, right list = what the kit wants and what
-- is missing, bottom bar = Restock (places the guild buy orders for everything missing). AuctionFrame coordinates.
-- Core: core/kits.lua. Everything that needs shared state lives on S/W/st (Lua 5.0 allows at most 32 upvalues per function).
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local S = {}
local K = EGM.UI.K
local W = {}                -- widgets
local st = { sel = nil, shownSel = nil, nameFor = nil, item = nil, search = "", results = {}, pick = nil, msg = "", kind = nil,
  plan = nil, shown = {}, kits = {}, pendingDelete = nil }
local f
local ROWS, KROWS, ROW_H, K_H = 9, 6, 21, 16
-- column offsets inside a row (row starts at x 222) and header spans
local COLS = { 0, 164, 208, 252, 308, 364, 468, 540 }
local GREY, RED, GREEN, YELLOW, BLUE = "|cff9d9d9d", "|cffff2020", "|cff20ff20", "|cffffd100", "|cff7fbfff"

-- helpers ---------------------------------------------------------------------------------------------
local function trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end
local function num(b) return math.floor(tonumber(b and b:GetText() or "") or 0) end
local function currentKit() return st.sel and EGM.Kits and EGM.Kits.get(st.sel) or nil end

local function copyKit(k)
  local c = { name = k.name, hours = k.hours, bank = k.bank, items = {} }
  for i = 1, table.getn(k.items) do
    local e = k.items[i]
    c.items[i] = { item = e.item, name = e.name, tex = e.tex, qty = e.qty, price = e.price }
  end
  return c
end

local function entryIndex(kit, id)
  for i = 1, table.getn(kit.items) do if kit.items[i].item == id then return i end end
  return nil
end

function S.setStatus(msg, kind)
  st.msg, st.kind = msg or "", kind
  if W.status then
    local c = (kind == "error" and RED) or (kind == "ok" and GREEN) or GREY
    W.status:SetText(st.msg ~= "" and (c .. st.msg .. "|r") or "")
  end
end

function S.setPriceBoxes(c)
  if not c or c < 1 then
    W.g:SetText(""); W.s:SetText(""); W.c:SetText("")
  else
    c = math.floor(c)
    W.g:SetText(math.floor(c / 10000)); W.s:SetText(math.floor(math.mod(c, 10000) / 100)); W.c:SetText(math.mod(c, 100))
  end
end
function S.boxPrice()
  local p = num(W.g) * 10000 + num(W.s) * 100 + num(W.c)
  if p < 1 then return nil end
  return p
end

-- the name that stands in the box and is not saved yet, or nil. A click on a button, a row or a bag item leaves the focus in the
-- box (1.12), so nothing tells that the typing is over: whatever is done next with the kit saves the name too.
function S.typedName()
  local t = W.name and trim(W.name:GetText()) or ""
  if t == "" or t == st.sel or st.nameFor ~= st.sel then return nil end
  return t
end
-- saves it; returns nil, err when it cannot be (taken, too long)
function S.saveName()
  local t = currentKit() and S.typedName()
  if not t then return true end
  return S.rename(t)
end

-- saves a changed copy of the current kit (newName given = rename); keeps the selection through the KITS refresh
function S.commit(kit, old)
  local t = kit.name == old and old == st.sel and S.typedName()
  if t and not EGM.Kits.get(t) and string.len(t) <= EGM.Kits.MAX_NAME then kit.name = t end
  local prev, prevShown = st.sel, st.shownSel
  st.sel, st.shownSel = trim(kit.name), trim(kit.name)
  local k, err = EGM.Kits.save(kit, old)
  if not k then
    st.sel, st.shownSel = prev, prevShown
    st.nameFor = false
    S.setStatus(err, "error")
    S.update()
    return nil, err
  end
  return k
end

-- selecting ---------------------------------------------------------------------------------------------
function S.selectItem(id)
  st.item = id
  local kit = currentKit()
  local i = kit and entryIndex(kit, id)
  if i then
    W.qty:SetText(kit.items[i].qty)
    S.setPriceBoxes(kit.items[i].price)
  else
    W.qty:SetText(""); S.setPriceBoxes(nil)
  end
  S.update()
end

function S.select(name)
  if not (EGM.Kits and EGM.Kits.get(name)) then return false end
  st.sel = trim(name)
  st.shownSel, st.nameFor, st.item = st.sel, false, nil
  if W.qty then W.qty:SetText(""); S.setPriceBoxes(nil) end
  S.setStatus("", nil)
  S.update()
  return true
end

-- kit actions -------------------------------------------------------------------------------------------
function S.newKit(name)
  name = trim(name)
  if name == "" then
    name = "New Kit"
    local n = 1
    while EGM.Kits.get(name) do n = n + 1; name = "New Kit " .. n end
  end
  local k, err = EGM.Kits.save({ name = name, hours = 48, bank = false, items = {} })
  if not k then S.setStatus(err, "error"); S.update(); return nil, err end
  S.select(k.name)
  S.setStatus("Kit created. Type its name on the left and press Enter or Rename, then add items.", "ok")
  return k
end

-- the button: a typed name belongs to the selected kit. One that is still empty was just started, so that was all; without a kit
-- the name is the new kit's.
function S.newClick()
  if not currentKit() then return S.newKit(S.typedName()) end
  local typed = S.typedName()
  if typed then
    local k, err = S.rename(typed)
    if not k then return nil, err end
    if table.getn(k.items) == 0 then return k end
  end
  return S.newKit("")
end

function S.renameClick()
  if not currentKit() then return end
  local typed = S.typedName()
  if typed then
    if S.rename(typed) then W.name:ClearFocus() end
    return
  end
  W.name:SetText(st.sel); st.nameFor = st.sel
  W.name:SetFocus(); W.name:HighlightText()
  S.setStatus("Type the new name, then press Enter or Rename.", "ok")
end

function S.rename(newName)
  local kit = currentKit()
  if not kit then return nil, "No kit selected." end
  newName = trim(newName)
  if newName == kit.name then return kit end
  local c = copyKit(kit)
  c.name = newName
  local k, err = S.commit(c, kit.name)
  if k then S.setStatus("Renamed to " .. k.name .. ".", "ok"); S.update() end
  return k, err
end

function S.deleteKit(name)
  name = trim(name or st.sel)
  local ok, err = EGM.Kits.delete(name)
  if not ok then S.setStatus(err, "error"); S.update(); return nil, err end
  if st.sel == name then st.sel, st.shownSel, st.item, st.nameFor = nil, nil, nil, false end
  S.setStatus("Kit " .. name .. " deleted.", "ok")
  S.update()
  return true
end

function S.setHours(h)
  local kit = currentKit()
  if not kit or kit.hours == h then S.update(); return end
  local c = copyKit(kit); c.hours = h
  S.commit(c, kit.name)
  S.update()
end

function S.setBank(on)
  local kit = currentKit()
  if not kit then S.update(); return end
  local c = copyKit(kit); c.bank = on and true or false
  S.commit(c, kit.name)
  S.update()
end

-- item actions ------------------------------------------------------------------------------------------
function S.addItem(id, qty)
  local kit = currentKit()
  if not kit then S.setStatus("Select or create a kit first.", "error"); return nil end
  id = tonumber(id)
  if not id then S.setStatus("Pick an item first.", "error"); return nil end
  local info = EGM.Util.itemInfo(id)
  local c = copyKit(kit)
  table.insert(c.items, { item = id, name = info and info.name, tex = info and info.tex, qty = tonumber(qty) })
  local k, err = S.commit(c, kit.name)
  if not k then return nil, err end
  st.pick, st.search, st.results = nil, "", {}
  if W.search then W.search:SetText("") end
  S.setStatus((info and info.name or ("Item " .. id)) .. " added to the kit. Set a fixed price in the box above, or leave it empty.", "ok")
  S.selectItem(id)
  return true
end

-- row: index into the kit's items (= the plan rows)
function S.change(row, qty, price)
  local kit = currentKit()
  local e = kit and kit.items[row]
  if not e then S.setStatus("Select an item first.", "error"); return nil end
  local c = copyKit(kit)
  if qty then c.items[row].qty = tonumber(qty) end
  c.items[row].price = price or nil
  local k, err = S.commit(c, kit.name)
  if not k then return nil, err end
  S.setStatus("Saved.", "ok")
  S.update()
  return true
end
function S.setPrice(row, copper)
  local kit = currentKit()
  local e = kit and kit.items[row]
  if not e then return nil, "No such item." end
  return S.change(row, e.qty, copper)
end
function S.setAmount(row, qty)
  local kit = currentKit()
  local e = kit and kit.items[row]
  if not e then return nil, "No such item." end
  return S.change(row, qty, e.price)
end

function S.removeItem(row)
  local kit = currentKit()
  local e = kit and kit.items[row]
  if not e then return nil end
  local c = copyKit(kit)
  table.remove(c.items, row)
  local k, err = S.commit(c, kit.name)
  if not k then return nil, err end
  if st.item == e.item then st.item = nil; W.qty:SetText(""); S.setPriceBoxes(nil) end
  S.setStatus(e.name .. " removed from the kit.", "ok")
  S.update()
  return true
end

function S.applyClick()
  local kit = currentKit()
  local i = kit and st.item and entryIndex(kit, st.item)
  if not i then S.setStatus("Select an item in the list first.", "error"); return end
  local ok = S.change(i, num(W.qty), S.boxPrice())
  if ok then S.selectItem(st.item) end
end

function S.removeClick()
  local kit = currentKit()
  local i = kit and st.item and entryIndex(kit, st.item)
  if i then S.removeItem(i) else S.setStatus("Select an item in the list first.", "error") end
end

function S.setPick(id, name)
  id = tonumber(id)
  if not id then return end
  local info = EGM.Util.itemInfo(id)
  st.pick = { id = id, name = (info and info.name) or name or ("Item " .. id), tex = info and info.tex }
  local _, q = EGM.Orders.lastFor(id)
  if W.pickQty then W.pickQty:SetText(q or 1) end
  S.setStatus("", nil)
  S.update()
end

function S.fromCursor()
  local link = EGM.Util.cursorLink()
  if not link then return end
  ClearCursor()
  local id, name = EGM.Util.itemIdFromLink(link)
  if id then S.setPick(id, name) end
end

-- restock -----------------------------------------------------------------------------------------------
-- what the popup lists: rows with something to order (max 8 lines, then "and N more")
function S.restockText(kit, plan)
  local lines, n = {}, 0
  for i = 1, table.getn(plan.rows) do
    local r = plan.rows[i]
    if r.need > 0 then
      n = n + 1
      if n <= 8 then
        local right = r.price and EGM.Util.moneyPlain(r.cost or 0) or "no price, skipped"
        table.insert(lines, r.need .. "x " .. (r.name or "?") .. "  (" .. right .. ")")
      end
    end
  end
  if n > 8 then table.insert(lines, "and " .. (n - 8) .. " more") end
  return "Place guild buy orders for kit " .. kit.name .. "?\n\n" .. table.concat(lines, "\n") .. "\n\nTotal up to " ..
    EGM.Util.moneyPlain(plan.total) .. ", paid on delivery (C.O.D.)."
end

-- does the restock now (the popup already asked); returns the result table or nil, err
function S.restock(kit)
  kit = kit or currentKit()
  if not kit then S.setStatus("Select or create a kit first.", "error"); return nil, "No kit selected." end
  local res, err = EGM.Kits.restock(kit)
  if not res then
    S.setStatus(err, "error")
    S.update()
    return nil, err
  end
  local msg = "Kit " .. kit.name .. ": created " .. res.created .. " order" .. (res.created == 1 and "" or "s") .. "."
  if table.getn(res.skipped) > 0 then msg = msg .. " Skipped (no price): " .. table.concat(res.skipped, ", ") .. "." end
  if table.getn(res.failed) > 0 then msg = msg .. " Failed: " .. table.concat(res.failed, "; ") .. "." end
  EGM.Util.print(msg)
  S.setStatus(msg, (table.getn(res.failed) > 0 or table.getn(res.skipped) > 0) and "error" or "ok")
  if res.created > 0 and PlaySound then PlaySound("LOOTWINDOWCOINSOUND") end
  S.update()
  return res
end

function S.defineDialogs()
  if not StaticPopupDialogs then return end
  StaticPopupDialogs["EGM_DELETE_KIT"] = {
    text = "Delete the supply kit %s?", button1 = "Delete", button2 = "Cancel",
    OnAccept = function() local n = st.pendingDelete; st.pendingDelete = nil; if n then S.deleteKit(n) end end,
    OnCancel = function() st.pendingDelete = nil end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
  }
  StaticPopupDialogs["EGM_RESTOCK_KIT"] = {
    text = "%s", button1 = "Order", button2 = "Cancel",
    OnAccept = function() local p = st.pendingRestock; st.pendingRestock = nil; if p then S.restockConfirmed(p) end end,
    OnCancel = function() st.pendingRestock = nil end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
  }
end

function S.deleteClick()
  local kit = currentKit()
  if not kit then return end
  S.defineDialogs()
  if not (StaticPopup_Show and StaticPopupDialogs) then S.deleteKit(kit.name); return end
  StaticPopup_Show("EGM_DELETE_KIT", kit.name)
  st.pendingDelete = kit.name -- after Show: showing it again cancels the open one first, which clears the field
end

function S.restockClick()
  if K.blockClick(W.restock, S.updateRestock) then return end
  S.saveName()
  local kit = currentKit()
  if not kit then return end
  local plan = EGM.Kits.plan(kit)
  S.defineDialogs()
  if not (StaticPopup_Show and StaticPopupDialogs) then S.restock(); return end
  local text = S.restockText(kit, plan)
  StaticPopup_Show("EGM_RESTOCK_KIT", text)
  st.pendingRestock = { name = kit.name, text = text } -- after Show, see deleteClick
end

-- the popup is not modal: order only what it listed, for the kit it named (kit, bags or prices may have changed since)
function S.restockConfirmed(p)
  local kit = EGM.Kits.get(p.name)
  if not kit then S.setStatus("Kit " .. p.name .. " no longer exists.", "error"); return nil end
  if S.restockText(kit, EGM.Kits.plan(kit)) ~= p.text then
    S.setStatus("Kit " .. p.name .. " changed since you were asked. Nothing ordered; press Restock again.", "error")
    S.update()
    return nil
  end
  return S.restock(kit)
end

-- refresh -----------------------------------------------------------------------------------------------
function S.updateKits()
  local kits = EGM.Kits.list()
  st.kits = kits
  if st.sel and not EGM.Kits.get(st.sel) then st.sel = nil end
  if not st.sel and kits[1] then st.sel = kits[1].name end
  if st.sel ~= st.shownSel then st.shownSel, st.nameFor, st.item = st.sel, false, nil end
  FauxScrollFrame_Update(W.kscroll, table.getn(kits), KROWS, K_H)
  local off = FauxScrollFrame_GetOffset(W.kscroll)
  for i = 1, KROWS do
    local b, k = W.krows[i], kits[i + off]
    if k then
      b.kit = k.name
      b.label:SetText(k.name .. " " .. GREY .. "(" .. table.getn(k.items) .. ")|r")
      if k.name == st.sel then b:LockHighlight() else b:UnlockHighlight() end
      b:Show()
    else b.kit = nil; b:Hide() end
  end
end

local function fillRow(r, e, kit)
  r.item, r.res = e.item, nil
  r.icon:SetTexture(e.tex or "Interface\\Icons\\INV_Misc_QuestionMark")
  r.cells[1]:SetText(EGM.Util.qualityText(e.item, e.name or ("Item " .. e.item)))
  r.cells[2]:SetText(e.want)
  -- "12 +40": the bank part is a short blue number; the row tooltip names it (the column holds about 40 px)
  local have = tostring(e.bags)
  r.bankTip = nil
  if kit.bank and e.bank > 0 then
    have = have .. " " .. BLUE .. "+" .. e.bank .. "|r"
    r.bankTip = e.bags .. " in your bags, " .. e.bank .. " more in your bank (as of your last visit)."
  end
  r.cells[3]:SetText(have)
  r.cells[4]:SetText(e.ordered > 0 and (BLUE .. e.ordered .. "|r") or (GREY .. "0|r"))
  r.cells[5]:SetText(e.need > 0 and (YELLOW .. e.need .. "|r") or ((e.bags + e.bank < e.want and BLUE or GREEN) .. "0|r"))
  if not e.price then r.cells[6]:SetText(RED .. "no price|r")
  elseif e.src == "kit" then r.cells[6]:SetText(EGM.Util.money(e.price))
  else r.cells[6]:SetText(GREY .. EGM.Util.moneyPlain(e.price) .. " (" .. (e.src == "ah" and "AH" or "last") .. ")|r") end
  r.cells[7]:SetText(e.cost and EGM.Util.money(e.cost) or (GREY .. "-|r"))
  if st.item == e.item then r:LockHighlight() else r:UnlockHighlight() end
  r:Show()
end

local function fillResult(r, e)
  r.item, r.res, r.bankTip = nil, e, nil
  r.icon:SetTexture(e.tex)
  r.cells[1]:SetText((EGM.Util.QCOLOR[e.q] or "") .. e.name .. "|r")
  r.cells[2]:SetText(e.stack)
  r.cells[3]:SetText(EGM.Bags and EGM.Bags.countAll and EGM.Bags.countAll(e.id) or 0)
  r.cells[4]:SetText(""); r.cells[5]:SetText("")
  local lp = EGM.Orders.lastFor(e.id)
  r.cells[6]:SetText(lp and EGM.Util.money(lp) or (GREY .. "-|r"))
  local ah = EGM.Util.ahLookup and EGM.Util.ahLookup(e.id)
  r.cells[7]:SetText(ah and ah.price and EGM.Util.money(math.floor(ah.price + 0.5)) or (GREY .. "-|r"))
  if st.pick and st.pick.id == e.id then r:LockHighlight() else r:UnlockHighlight() end
  r:Show()
end

function S.updateTable()
  local kit = currentKit()
  local plan = kit and EGM.Kits.plan(kit) or nil
  st.plan, st.shown = plan, plan and plan.rows or {}
  if st.item and kit and not entryIndex(kit, st.item) then st.item = nil end
  local searching = string.len(st.search) >= 2
  local list = searching and st.results or S.sorted(st.shown)
  local heads = W.heads
  if searching then
    heads[1]:SetText("Search Results (" .. table.getn(st.results) .. (table.getn(st.results) >= 200 and "+" or "") .. ")")
    heads[2]:SetText("Stack"); heads[3]:SetText("Have"); heads[4]:SetText(""); heads[5]:SetText("")
    heads[6]:SetText("Your Last Price"); heads[7]:SetText("AH Price")
  else
    heads[1]:SetText(kit and kit.name or "Kit Contents")
    heads[2]:SetText("Want"); heads[3]:SetText("Have"); heads[4]:SetText("Ordered"); heads[5]:SetText("Missing")
    heads[6]:SetText("Unit Price"); heads[7]:SetText("Cost")
  end
  FauxScrollFrame_Update(W.scroll, table.getn(list), ROWS, ROW_H)
  local off = FauxScrollFrame_GetOffset(W.scroll)
  for i = 1, ROWS do
    local r, e = W.rows[i], list[i + off]
    if e and searching then fillResult(r, e)
    elseif e then fillRow(r, e, kit)
    else r.item, r.res = nil, nil; r:Hide() end
  end
  if searching and table.getn(st.results) > 0 then W.empty:SetText("")
  elseif searching then
    W.empty:SetText(GREY .. (EGM.ItemSearch and EGM.ItemSearch.available() and "No tradeable item matches." or "Item list missing.") .. "|r")
  elseif not kit then
    W.empty:SetText(GREY .. "No kit yet. Click New Kit on the left.|r")
  elseif table.getn(kit.items) == 0 then
    W.empty:SetText(GREY .. "This kit is empty. Type an item name into Add Item below, or shift-click an item in your bags.|r")
  else W.empty:SetText("") end
end

-- rows that lack something which is already ordered
function S.waiting(p)
  local n = 0
  for i = 1, table.getn(p.rows) do
    local r = p.rows[i]
    if r.need == 0 and r.bags + r.bank < r.want then n = n + 1 end
  end
  return n
end

function S.updateSide()
  local kit = currentKit()
  if st.nameFor ~= st.sel then
    W.name:SetText(st.sel or ""); st.nameFor = st.sel
  end
  W.r24:SetChecked(kit and kit.hours == 24 or nil)
  W.r48:SetChecked(kit and kit.hours == 48 or nil)
  W.r7d:SetChecked(kit and kit.hours == 168 or nil)
  W.bank:SetChecked(kit and kit.bank or nil)
  local i = kit and st.item and entryIndex(kit, st.item)
  if i then
    W.selName:SetText(EGM.Util.qualityText(st.item, kit.items[i].name))
    K.setBtn(W.apply, true); K.setBtn(W.remove, true)
  else
    W.selName:SetText(GREY .. "Click an item in the list to change its amount or price.|r")
    K.setBtn(W.apply, false, "Click an item in the list first."); K.setBtn(W.remove, false, "Click an item in the list first.")
  end
  if st.pick then
    W.pickIcon:SetTexture(st.pick.tex or "Interface\\Icons\\INV_Misc_QuestionMark")
    W.pickName:SetText(EGM.Util.qualityText(st.pick.id, st.pick.name))
  else
    W.pickIcon:SetTexture(nil)
    W.pickName:SetText(GREY .. "No item picked|r")
  end
  local aw = (not kit and "Select or create a kit first.") or (not st.pick and "Pick an item first.") or (num(W.pickQty) < 1 and "Enter an amount of at least 1.") or nil
  K.setBtn(W.add, aw == nil, aw)
  local p = st.plan
  if p then
    local need, noPrice, wait = 0, p.missing, S.waiting(p)
    for k = 1, table.getn(p.rows) do if p.rows[k].need > 0 then need = need + 1 end end
    if table.getn(p.rows) == 0 then W.summary:SetText("")
    elseif need == 0 and wait > 0 then W.summary:SetText(BLUE .. wait .. "|r" .. (wait == 1 and " item is" or " items are") .. " ordered and not here yet. " .. GREY .. "Nothing more to order.|r")
    elseif need == 0 then W.summary:SetText(GREEN .. "Fully stocked.|r " .. GREY .. "Nothing to order.|r")
    else
      W.summary:SetText(YELLOW .. need .. "|r of " .. table.getn(p.rows) .. " items missing, orders cost " .. EGM.Util.money(p.total) ..
        (noPrice > 0 and ("  " .. RED .. noPrice .. " without price|r") or ""))
    end
  else W.summary:SetText("") end
end

-- a column click sorts what is shown (not the kit); the same column again turns it round, a third time the kit's own order
local SORT = { function(e) return string.lower(e.name or "") end, function(e) return e.want end, function(e) return e.bags + e.bank end,
  function(e) return e.ordered end, function(e) return e.need end, function(e) return e.price or 0 end, function(e) return e.cost or 0 end }
function S.sortBy(i)
  local down = i ~= 1
  if st.sort ~= i then st.sort, st.down = i, down elseif st.down == down then st.down = not down else st.sort = nil end
  S.update()
end
function S.sorted(list)
  if not st.sort then return list end
  local out, pos, key = {}, {}, SORT[st.sort]
  for i = 1, table.getn(list) do out[i] = list[i]; pos[list[i]] = i end
  table.sort(out, function(a, b)
    local va, vb = key(a), key(b)
    if va ~= vb then if st.down then return va > vb end return va < vb end
    return pos[a] < pos[b]
  end)
  return out
end

-- why Restock cannot run now (nil = it can) and what it would order
function S.restockState()
  local kit, p = currentKit(), st.plan
  if not kit or not p then return "Select or create a kit first.", 0 end
  if not (EGM.DB and EGM.DB.hasGuild()) then return EGM.NO_GUILD or "Join a guild first.", 0 end
  local why = EGM.Budget.blocked()
  local need, orderable = 0, 0
  for i = 1, table.getn(p.rows) do
    local r = p.rows[i]
    if r.need > 0 then need = need + 1; if r.price then orderable = orderable + 1 end end
  end
  if why then return why, orderable end
  if table.getn(p.rows) == 0 then return "Add items to this kit first.", 0 end
  if need == 0 and S.waiting(p) > 0 then return "Nothing to order: what you do not have is already ordered.", 0 end
  if need == 0 then return "Nothing is missing: you have what the kit wants.", 0 end
  if orderable == 0 then return "Set a price for the missing items first (select an item, enter a price, Apply).", 0 end
  return nil, orderable
end

function S.updateRestock()
  local reason, n = S.restockState()
  local p = st.plan
  local avail = EGM.Budget.available()
  K.setBtn(W.restock, reason == nil, reason)
  K.blockBtn(W.restock, "Restock", EGM.Budget.blocked(), "Blocked: Why?")
  K.setBtn(W.del, currentKit() ~= nil, "Select a kit first.")
  K.setBtn(W.ren, currentKit() ~= nil, "Select a kit first.")
  if reason then
    W.hint:SetText(YELLOW .. reason .. "|r")
  else
    local plan = "Restock places " .. n .. " order" .. (n == 1 and "" or "s") .. " for " .. EGM.Util.moneyPlain(p.total) .. "."
    if p.total > avail then W.hint:SetText(RED .. plan .. " That is more than your free budget.|r")
    else W.hint:SetText(plan) end
  end
  local over = p and p.total > avail
  W.budget:SetText("Free budget: " .. (over and RED or "") .. EGM.Util.money(math.max(0, avail)) .. (over and "|r" or ""))
end

function S.update()
  if not f then return end
  S.updateKits()
  S.updateTable()
  S.updateSide()
  S.updateRestock()
end

function S.refresh() S.update() end

-- widgets -----------------------------------------------------------------------------------------------
local function label(x, y, s, font)
  local fs = f:CreateFontString(nil, "ARTWORK", font or "GameFontNormalSmall")
  fs:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
  if s then fs:SetText(s) end
  return fs
end

local function box(name, w, x, y, numeric)
  local e = CreateFrame("EditBox", name, f, "InputBoxTemplate")
  e:SetWidth(w); e:SetHeight(16)
  e:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
  e:SetAutoFocus(false)
  if numeric then e:SetNumeric(true) end
  e:SetScript("OnEnterPressed", function() this:ClearFocus() end)
  e:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  return e
end

local function radio(name, x, y, text, h)
  local b = CreateFrame("CheckButton", name, f, "UIRadioButtonTemplate")
  b:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
  local t = getglobal(name .. "Text")
  if not t then t = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"); t:SetPoint("LEFT", b, "RIGHT", 2, 0) end
  t:SetText(text)
  b:SetScript("OnClick", function() S.setHours(h) end)
  return b
end

local function header(i, x, w, txt)
  local h = CreateFrame("Button", "EGMSuppliesHead" .. i, f, "WhoFrameColumnHeaderTemplate")
  h:SetPoint("TOPLEFT", f, "TOPLEFT", x, -51)
  if WhoFrameColumn_SetWidth then WhoFrameColumn_SetWidth(w, h) else h:SetWidth(w) end
  h:SetText(txt)
  h:SetScript("OnClick", function() S.sortBy(i) end)
  return h
end

local function rowTip()
  local id = this.item or (this.res and this.res.id)
  if not id then return end
  GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
  if GetItemInfo(id) then GameTooltip:SetHyperlink("item:" .. id .. ":0:0:0")
  else GameTooltip:SetText(this.cells[1]:GetText() or "?", 1, 1, 1) end
  if this.item then
    if this.bankTip then GameTooltip:AddLine(this.bankTip, 0.5, 0.75, 1, 1) end
    if K.helpOn() then GameTooltip:AddLine("Click to change the amount or price.", 0.62, 0.62, 0.62) end
  else
    if K.helpOn() then GameTooltip:AddLine("Click to pick this item for Add Item.", 0.62, 0.62, 0.62) end
  end
  GameTooltip:Show()
end

local function rowClick()
  if this.item then S.selectItem(this.item)
  elseif this.res then S.setPick(this.res.id, this.res.name); W.pickQty:ClearFocus() end
end

function S.buildKitList()
  -- caption in the art's box at the top left (AuctionsTabText)
  local cap = f:CreateFontString("EGMSuppliesCaption", "ARTWORK", "GameFontHighlightSmall")
  cap:SetPoint("TOP", f, "TOPLEFT", 121, -55)
  cap:SetText("Supply Kits")
  W.krows = {}
  K.inset("EGMSuppliesKitBox", f, 26, -88, 180, KROWS * K_H + 12)
  for i = 1, KROWS do
    local b = CreateFrame("Button", "EGMSuppliesKit" .. i, f)
    b:SetFrameLevel((f:GetFrameLevel() or 1) + 3)
    b:SetWidth(170); b:SetHeight(K_H)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 30, -94 - (i - 1) * K_H)
    b:SetHighlightTexture("Interface\\HelpFrame\\HelpFrameButton-Highlight", "ADD")
    b:GetHighlightTexture():SetTexCoord(0, 1, 0, 0.578125)
    b.label = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", b, "LEFT", 4, 0); b.label:SetWidth(162); b.label:SetHeight(14); b.label:SetJustifyH("LEFT")
    b:SetScript("OnClick", function()
      local to = this.kit
      if to and (to == st.sel or S.saveName()) then S.select(to) end
    end)
    b:Hide()
    W.krows[i] = b
  end
  W.kscroll = CreateFrame("ScrollFrame", "EGMSuppliesKitScroll", f, "FauxScrollFrameTemplate")
  W.kscroll:SetWidth(172); W.kscroll:SetHeight(KROWS * K_H)
  W.kscroll:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -94)
  W.kscroll:SetScript("OnVerticalScroll", function() FauxScrollFrame_OnVerticalScroll(K_H, S.updateKits) end)
  -- New Kit sits in the form button's slot of the art, Delete acts on the selected kit and stays under the list
  W.newBtn = K.formButton("EGMSuppliesNewButton", f, "New Kit", { title = "New Kit", help = "Starts an empty kit. Give it a name, then add the items and amounts you want to carry." },
    function()
      local _, err = S.newClick()
      if not err then W.name:SetFocus(); W.name:HighlightText() end
    end)
  W.ren = K.button("EGMSuppliesRenameButton", f, 88, "Rename", { title = "Rename", help = "Gives the selected kit the name in the box below. Nothing typed yet: marks the name, so that you can type over it." }, S.renameClick)
  W.ren:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -196)
  W.del = K.button("EGMSuppliesDeleteButton", f, 88, "Delete", { title = "Delete", help = "Deletes the selected kit. Asks first; orders already placed stay." }, S.deleteClick)
  W.del:SetPoint("TOPLEFT", f, "TOPLEFT", 120, -196)
  label(28, -224, "Kit Name")
  W.name = box("EGMSuppliesName", 168, 34, -238, false)
  if W.name.SetMaxLetters then W.name:SetMaxLetters(EGM.Kits.MAX_NAME) end
  local function commitName()
    if not currentKit() then return end -- the first kit: New Kit takes it
    if S.typedName() then S.rename(S.typedName()) else st.nameFor = false; S.update() end
  end
  W.name:SetScript("OnEnterPressed", function() commitName(); this:ClearFocus() end)
  W.name:SetScript("OnEditFocusLost", commitName)
  f:SetScript("OnHide", function() S.saveName() end)
  W.name:SetScript("OnEscapePressed", function() st.nameFor = false; this:ClearFocus(); S.update() end)
end

function S.buildSettings()
  label(28, -283, "Order Duration")
  W.r24 = radio("EGMSupplies24", 28, -296, "24h", 24)
  W.r48 = radio("EGMSupplies48", 82, -296, "48h", 48)
  W.r7d = radio("EGMSupplies7d", 136, -296, "7 Days", 168)
  W.bank = CreateFrame("CheckButton", "EGMSuppliesBank", f, "UICheckButtonTemplate")
  W.bank:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -316)
  local t = getglobal("EGMSuppliesBankText")
  if not t then t = W.bank:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"); t:SetPoint("LEFT", W.bank, "RIGHT", 2, 0) end
  t:SetText("Count bank too")
  W.bank:SetScript("OnClick", function() S.setBank(this:GetChecked() and true or false) end)
  W.bank:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
    GameTooltip:SetText("Count bank too", 1, 1, 1)
    GameTooltip:AddLine("Uses what was in your bank when you last opened it.", 1, 0.82, 0, 1)
    local n, at = 0, nil
    if EGM.Bags and EGM.Bags.bankCount then n, at = EGM.Bags.bankCount(0) end
    if at and EGM.Util.ahAgeText then GameTooltip:AddLine("Last counted " .. EGM.Util.ahAgeText(time() - at) .. " ago.", 0.62, 0.62, 0.62, 1)
    else GameTooltip:AddLine("Open your bank once so EGM can count it.", 0.62, 0.62, 0.62, 1) end
    GameTooltip:Show()
  end)
  W.bank:SetScript("OnLeave", function() GameTooltip:Hide() end)
  W.budget = f:CreateFontString("EGMSuppliesBudget", "ARTWORK", "GameFontNormal")
  W.budget:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -364)
end

function S.buildTable()
  W.heads, W.rows = {}, {}
  for i = 1, 7 do
    -- the last column reaches the list box's right side (811), as far in as the first starts from its left (219 vs 216)
    W.heads[i] = header(i, 219 + COLS[i], i == 7 and (811 - 219 - COLS[i]) or (COLS[i + 1] - COLS[i] + 2), "")
    if K.Skin then K.Skin.colHead(W.heads[i], i == 1) end
  end
  for i = 1, ROWS do
    local r = CreateFrame("Button", "EGMSuppliesRow" .. i, f)
    r:SetWidth(540); r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", f, "TOPLEFT", 222, -74 - (i - 1) * ROW_H)
    r:SetHighlightTexture("Interface\\HelpFrame\\HelpFrameButton-Highlight", "ADD")
    r:GetHighlightTexture():SetTexCoord(0, 1, 0, 0.578125)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetWidth(18); r.icon:SetHeight(18); r.icon:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.cells = {}
    for c = 1, 7 do
      local fs = r:CreateFontString(nil, "ARTWORK", c == 1 and "GameFontNormalSmall" or "GameFontHighlightSmall")
      fs:SetPoint("LEFT", r, "LEFT", COLS[c] + (c == 1 and 22 or 2), 0)
      fs:SetWidth(COLS[c + 1] - COLS[c] - (c == 1 and 24 or 4)); fs:SetHeight(14); fs:SetJustifyH("LEFT")
      r.cells[c] = fs
    end
    r:SetScript("OnClick", rowClick)
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:Hide()
    W.rows[i] = r
  end
  W.scroll = CreateFrame("ScrollFrame", "EGMSuppliesScroll", f, "FauxScrollFrameTemplate")
  W.scroll:SetWidth(560); W.scroll:SetHeight(ROWS * ROW_H)
  W.scroll:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, -72)
  W.scroll:SetScript("OnVerticalScroll", function() FauxScrollFrame_OnVerticalScroll(ROW_H, S.updateTable) end)
  W.empty = f:CreateFontString("EGMSuppliesEmpty", "ARTWORK", "GameFontHighlightSmall")
  W.empty:SetPoint("TOPLEFT", f, "TOPLEFT", 232, -90); W.empty:SetWidth(520); W.empty:SetJustifyH("LEFT")
end

function S.buildEdit()
  W.summary = label(224, -268, "", "GameFontHighlightSmall")
  W.summary:SetWidth(560); W.summary:SetJustifyH("LEFT")
  label(224, -286, "Selected:")
  W.selName = label(276, -286, "", "GameFontNormalSmall")
  W.selName:SetWidth(500); W.selName:SetJustifyH("LEFT")
  label(224, -304, "Amount", "GameFontHighlightSmall")
  W.qty = box("EGMSuppliesQty", 40, 278, -302, true)
  label(330, -304, "Unit Price", "GameFontHighlightSmall")
  W.g = box("EGMSuppliesGold", 46, 396, -302, true)
  label(446, -306, "|cffffd700g|r")
  W.s = box("EGMSuppliesSilver", 24, 460, -302, true)
  label(488, -306, "|cffc7c7cfs|r")
  W.c = box("EGMSuppliesCopper", 24, 500, -302, true)
  label(528, -306, "|cffeda55fc|r")
  W.apply = K.button("EGMSuppliesApplyButton", f, 60, "Apply", { title = "Apply",
    help = "Saves amount and price. An empty price is automatic: your last price for the item, else the AH price." }, S.applyClick)
  W.apply:SetPoint("TOPLEFT", f, "TOPLEFT", 544, -299)
  W.remove = K.button("EGMSuppliesRemoveButton", f, 70, "Remove", { title = "Remove", help = "Takes the selected item out of the kit." }, S.removeClick)
  W.remove:SetPoint("TOPLEFT", f, "TOPLEFT", 610, -299)
  for _, b in ipairs({ W.qty, W.g, W.s, W.c }) do b:SetScript("OnEnterPressed", function() S.applyClick(); this:ClearFocus() end) end

  label(224, -330, "Add Item")
  W.search = box("EGMSuppliesSearch", 120, 290, -328, false)
  -- the hint lies in the empty box and goes away when typing starts
  W.searchHint = W.search:CreateFontString("EGMSuppliesSearchHint", "OVERLAY", "GameFontDisableSmall")
  W.searchHint:SetPoint("LEFT", W.search, "LEFT", 2, 0)
  W.searchHint:SetText("Shift-click or drag")
  local focus = false
  local function hint() if st.search == "" and not focus then W.searchHint:Show() else W.searchHint:Hide() end end
  W.search:SetScript("OnEditFocusGained", function() focus = true; hint() end)
  W.search:SetScript("OnEditFocusLost", function() focus = false; hint() end)
  W.search:SetScript("OnTextChanged", function()
    local t = this:GetText() or ""
    if string.find(t, "item:", 1, true) then
      local id, name = EGM.Util.itemIdFromLink(t)
      if id then this:SetText(""); S.setPick(id, name); return end
    end
    st.search = t
    hint()
    st.results = (EGM.ItemSearch and string.len(t) >= 2) and EGM.ItemSearch.find(t, 200) or {}
    K.scrollTop(W.scroll)
    S.update()
  end)
  W.search:SetScript("OnEnterPressed", function()
    local t = this:GetText() or ""
    local id, name = EGM.Util.itemIdFromLink(t)
    if not id then id = tonumber(t) end
    if not id and st.results[1] then id, name = st.results[1].id, st.results[1].name end
    if id then this:SetText(""); S.setPick(id, name); this:ClearFocus() else S.setStatus("Unknown item.", "error") end
  end)
  W.pickBtn = CreateFrame("Button", "EGMSuppliesPickButton", f)
  W.pickBtn:SetWidth(24); W.pickBtn:SetHeight(24)
  W.pickBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 418, -324)
  W.pickBtn:RegisterForDrag("LeftButton")
  W.pickBtn:SetScript("OnReceiveDrag", S.fromCursor)
  W.pickBtn:SetScript("OnClick", S.fromCursor)
  W.pickIcon = W.pickBtn:CreateTexture("EGMSuppliesPickIcon", "ARTWORK")
  W.pickIcon:SetAllPoints(W.pickBtn)
  W.pickBtn:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
    if st.pick and GetItemInfo(st.pick.id) then GameTooltip:SetHyperlink("item:" .. st.pick.id .. ":0:0:0")
    else GameTooltip:SetText("Drag an item here, shift-click one in your bags, or type a name into the box.", 1, 1, 1, 1) end
    GameTooltip:Show()
  end)
  W.pickBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  W.pickName = label(448, -330, "", "GameFontNormalSmall")
  W.pickName:SetWidth(144); W.pickName:SetHeight(14); W.pickName:SetJustifyH("LEFT")
  label(598, -330, "Amount", "GameFontHighlightSmall")
  W.pickQty = box("EGMSuppliesPickQty", 36, 650, -328, true)
  W.pickQty:SetScript("OnTextChanged", function() S.update() end)
  W.pickQty:SetScript("OnEnterPressed", function() S.addItem(st.pick and st.pick.id, num(this)); this:ClearFocus() end)
  W.add = K.button("EGMSuppliesAddButton", f, 56, "Add", { title = "Add", help = "Adds the picked item with this amount to the kit." }, function() S.addItem(st.pick and st.pick.id, num(W.pickQty)) end)
  W.add:SetPoint("TOPLEFT", f, "TOPLEFT", 696, -325)
end

function S.buildBottom()
  W.hint = label(224, -350, "", "GameFontHighlightSmall")
  W.hint:SetWidth(560); W.hint:SetJustifyH("LEFT")
  W.status = label(224, -366, "", "GameFontHighlightSmall")
  W.status:SetWidth(560); W.status:SetJustifyH("LEFT")
  local close = K.close("EGMSuppliesCloseButton", f)
  -- the art's slot left of Close (AuctionsCancelAuctionButton)
  W.restock = K.bar("EGMSuppliesRestockButton", f, 126, "Restock", close, 2, { title = "Restock",
    help = "Places guild buy orders for everything the kit wants that you do not carry or have already ordered. Asks first." }, S.restockClick)
end

-- bag pickups, shift-clicks (bag items, item links while the search box has focus) go to the picker while this tab is open
function S.hooks()
  EGM.Util.watchCursor()
  local origClick = ContainerFrameItemButton_OnClick
  if origClick then
    ContainerFrameItemButton_OnClick = function(button, ignoreShift)
      if button == "LeftButton" and IsShiftKeyDown() and not ignoreShift and f:IsVisible() then
        local id, name = EGM.Util.itemIdFromLink(GetContainerItemLink(this:GetParent():GetID(), this:GetID()))
        if id then S.setPick(id, name); return end
      end
      return origClick(button, ignoreShift)
    end
  end
  local origRef = SetItemRef
  if origRef then
    SetItemRef = function(link, text, button)
      if IsShiftKeyDown() and f:IsVisible() and GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() == W.search
         and string.find(link or "", "^item:") then
        local id, name = EGM.Util.itemIdFromLink(text or link)
        if id then W.search:SetText(""); S.setPick(id, name); return end
      end
      return origRef(link, text, button)
    end
  end
end

function S.build(parent)
  f = parent
  S.defineDialogs()
  S.buildKitList()
  S.buildSettings()
  S.buildTable()
  S.buildEdit()
  S.buildBottom()
  S.hooks()
  S.update()
end

EGM.On("KITS", function() if f and f:IsVisible() then S.update() end end)

-- test / tool API
EGM.UI.Supplies = {
  sortBy = function(i) S.sortBy(i) end, sorted = function(l) return S.sorted(l) end,
  refresh = S.refresh, select = S.select, newKit = S.newKit, rename = S.rename, deleteKit = S.deleteKit,
  addItem = S.addItem, setPrice = S.setPrice, setAmount = S.setAmount, removeItem = S.removeItem,
  restock = S.restock, setHours = S.setHours, setBank = S.setBank,
  rows = function() return st.shown end,
  selected = function() return st.sel end,
  status = function() return st.msg, st.kind end,
  restockState = S.restockState,
  widgets = W,
  hint = function() return W.hint:GetText() end,
  restockText = function() local kit = currentKit(); return kit and S.restockText(kit, EGM.Kits.plan(kit)) end,
}

EGM.UI.registerTab(5, S.build, S.refresh, "Auction")
