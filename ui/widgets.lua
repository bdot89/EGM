-- EGM shared widgets: what every tab is built from, with the look and handling of the Blizzard Auction House.
-- Labels, number boxes, money fields, durations, item picker (drag, shift-click, type), sortable lists, buttons that tell why
-- they are grey, confirm popups and tooltips in one form (what it is, what you can do, why not, numbers).
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = {}
EGM.UI.K = K

K.NOTEX = "Interface\\Icons\\INV_Misc_QuestionMark"
K.GREY, K.RED, K.GREEN, K.GOLD, K.BLUE, K.ORANGE, K.WHITE = "|cff9d9d9d", "|cffff2020", "|cff20ff20", "|cffffd100", "|cff7fbfff", "|cffff8000", "|cffffffff"

function K.num(b) return math.floor(tonumber(b and b:GetText() or "") or 0) end
function K.plain(s)
  s = string.gsub(s or "", "|c%x%x%x%x%x%x%x%x", "")
  s = string.gsub(s, "|r", "")
  return s
end
function K.short(id) return "#" .. EGM.Util.shortId(id) end
-- "5m", "3h", "2d"
function K.age(at)
  local s = math.max(0, EGM.Util.now() - (at or 0))
  if s >= 86400 then return math.floor(s / 86400) .. "d" end
  if s >= 3600 then return math.floor(s / 3600) .. "h" end
  return math.max(1, math.floor(s / 60)) .. "m"
end
-- text cut to the cell; the full one is in the tooltip
function K.cut(s, max)
  s = s or ""
  if string.len(s) > max then return string.sub(s, 1, max - 2) .. ".." end
  return s
end
-- money in a table cell: from 1000g on without copper (four digits of gold ran into the next column)
function K.cell(c)
  c = math.max(0, math.floor(tonumber(c) or 0))
  if c >= 10000000 then c = math.floor(c / 100) * 100 end
  if c >= 100000000 then c = math.floor(c / 10000) * 10000 end
  return EGM.Util.money(c)
end
function K.total(qty, price)
  local t = qty * price
  if EGM.Util.finite(t) and t <= EGM.Util.MAX_MONEY then return EGM.Util.money(t) end
  return K.RED .. "over the money limit|r"
end
function K.item(id, name) return EGM.Util.qualityText(id, name or ("Item " .. tostring(id))) end

local function char() return (EGM.DB and EGM.DB.char) or {} end
-- help texts (what a thing is and does) can be switched off; reasons, warnings and everything about gold and goods never
function K.helpOn() return char().helpTips ~= false end
-- guild numbers in tooltips: on by option, and always while Shift is held
function K.statsOn() return char().statTips == true or (IsShiftKeyDown and IsShiftKeyDown()) and true or false end

-- tooltips ------------------------------------------------------------------------------------------------------
-- spec = { title, help (text), lines = { {text, r, g, b} | {left, right, r, g, b} | text }, warn (text), why (text), stats = function(add) }
function K.tipLines(spec)
  local tt = GameTooltip
  if spec.help and K.helpOn() then tt:AddLine(spec.help, 1, 1, 1, 1) end
  if spec.lines then
    for i = 1, table.getn(spec.lines) do
      local l = spec.lines[i]
      if type(l) == "string" then tt:AddLine(l, 1, 1, 1, 1)
      elseif type(l[2]) == "string" then tt:AddDoubleLine(l[1], l[2], 0.8, 0.8, 0.8, l[3] or 1, l[4] or 1, l[5] or 1)
      else tt:AddLine(l[1], l[2] or 1, l[3] or 1, l[4] or 1, 1) end
    end
  end
  if spec.stats then
    if K.statsOn() then
      local n = 0
      spec.stats(function(left, right)
        if n >= 4 then return end -- a tooltip stays readable
        if n == 0 then tt:AddLine("Guild market", 1, 0.82, 0) end
        n = n + 1
        if right then tt:AddDoubleLine(left, right, 0.7, 0.7, 0.7, 1, 1, 1) else tt:AddLine(left, 0.7, 0.7, 0.7, 1) end
      end)
    elseif spec.statHint and K.helpOn() then
      tt:AddLine("Hold Shift for guild market numbers.", 0.5, 0.5, 0.5)
    end
  end
  if spec.warn then tt:AddLine(spec.warn, 1, 0.5, 0, 1) end
  if spec.why then tt:AddLine(spec.why, 1, 0.3, 0.3, 1) end
end
-- Pressing or releasing Shift while one of our tooltips with guild numbers is up rebuilds it (1.12 tells no key changes)
local watch = CreateFrame("Frame", "EGMTipWatch")
watch:Hide()
local shown = nil -- { owner, shift, redo }
local function shiftDown() return IsShiftKeyDown and IsShiftKeyDown() and true or false end
local function note(owner, spec, redo)
  if spec and spec.stats then
    shown = { owner = owner, shift = shiftDown(), redo = redo }
    watch:Show()
  else shown = nil; watch:Hide() end
end
function K.tipTick()
  if not shown then watch:Hide() return end
  local o = shown.owner
  if (GameTooltip.IsOwned and not GameTooltip:IsOwned(o)) or not o:IsVisible() then shown = nil; watch:Hide() return end
  if shiftDown() ~= shown.shift then shown.redo() end
end
watch:SetScript("OnUpdate", function() K.tipTick() end)
function K.tip(owner, anchor, spec)
  if not GameTooltip then return end
  note(owner, spec, function() K.tip(owner, anchor, spec) end)
  local tt = GameTooltip
  tt:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  tt:SetText(spec.title or "", 1, 0.82, 0)
  K.tipLines(spec)
  tt:Show()
end
function K.hideTip() shown = nil; watch:Hide(); if GameTooltip then GameTooltip:Hide() end end
-- the item's own tooltip, then spec's lines; the open guild orders of the item are left out (they are on screen already)
function K.itemTip(owner, id, name, spec, anchor)
  if not GameTooltip then return end
  note(owner, spec, function() K.itemTip(owner, id, name, spec, anchor) end)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  if id and GetItemInfo and GetItemInfo(id) then
    if EGM.Tooltip then EGM.Tooltip.mute = true end
    pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id .. ":0:0:0")
    if EGM.Tooltip then EGM.Tooltip.mute = nil end
  else GameTooltip:SetText(name or ("Item " .. tostring(id)), 1, 1, 1) end
  if spec then
    GameTooltip:AddLine(" ")
    if spec.title then GameTooltip:AddLine(spec.title, 1, 0.82, 0) end
    K.tipLines(spec)
  end
  GameTooltip:Show()
end
-- the Auction House price as tooltip lines (source: aux-addon)
function K.ahLines(tt, id)
  local r = EGM.Util.ahLookup(id)
  if r and r.kind == "guild" then   -- aux has nothing today: the guild bot's AH median (comm/ahshare.lua)
    tt:AddLine("Auction House (guild prices)", 1, 0.82, 0)
    tt:AddDoubleLine("AH median (guild)", EGM.Util.moneyPlain(r.price), 1, 1, 1, 1, 1, 1)
    if r.points then tt:AddDoubleLine("AH offers", r.points, 1, 1, 1, 1, 1, 1) end
    if r.age then tt:AddDoubleLine("Prices from", EGM.Util.ahAgeText(r.age) .. " ago", 1, 1, 1, 1, 1, 1) end
    return r
  end
  tt:AddLine("Auction House (aux-addon)", 1, 0.82, 0)
  if not r then
    tt:AddLine((EGM.Util.ahAPI() and "No price recorded for this item yet." or "No AH price for this item yet (no aux-addon, and none from the guild)."), 0.62, 0.62, 0.62)
    return nil
  end
  if r.kind == "today" then tt:AddDoubleLine("Lowest unit buyout today", EGM.Util.moneyPlain(r.price), 1, 1, 1, 1, 1, 1)
  else
    tt:AddDoubleLine("Last known unit buyout", EGM.Util.moneyPlain(r.price), 1, 1, 1, 1, 1, 1)
    tt:AddDoubleLine("Last seen", EGM.Util.ahAgeText(r.age) .. " ago", 1, 1, 1, 1, 1, 1)
  end
  tt:AddDoubleLine("Daily records kept", r.points, 1, 1, 1, 1, 1, 1)
  return r
end

-- confirm popup. key names the dialog; asking again replaces what waits. run = what Accept does.
-- check (optional) returns the question as it is now: when the facts changed since the popup was shown, nothing is done.
local waiting = {}
function K.ask(key, text, yes, run, check, no)
  if not (StaticPopup_Show and StaticPopupDialogs) then run(); return true end
  local id = "EGM_" .. key
  StaticPopupDialogs[id] = {
    text = "%s", button1 = yes or "OK", button2 = no or "Cancel",
    OnAccept = function()
      local w = waiting[id]
      waiting[id] = nil
      if not w then return end
      if w.check and w.check() ~= w.text then
        EGM.Util.print("This changed since you were asked. Nothing was done; please try again.")
        if w.stale then w.stale() end
        return
      end
      w.run()
    end,
    OnCancel = function() waiting[id] = nil end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
  }
  StaticPopup_Show(id, text)
  waiting[id] = { run = run, check = check, text = text } -- after Show: showing it again cancels the open one first, which clears this
  return true
end

-- plain parts ----------------------------------------------------------------------------------------------------
function K.label(parent, font, x, y, text, w, name)
  local fs = parent:CreateFontString(name, "ARTWORK", font or "GameFontNormalSmall")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  if w then fs:SetWidth(w); fs:SetJustifyH("LEFT") end
  if text then fs:SetText(text) end
  return fs
end

function K.box(name, parent, w, x, y, numeric, onChange, onEnter)
  local e = CreateFrame("EditBox", name, parent, "InputBoxTemplate")
  e:SetWidth(w); e:SetHeight(16)
  e:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  e:SetAutoFocus(false)
  if numeric then
    e:SetNumeric(true)
    -- clicking into a number selects it, so typing replaces it
    e:SetScript("OnEditFocusGained", function() this:HighlightText() end)
  end
  if onChange then e:SetScript("OnTextChanged", onChange) end
  e:SetScript("OnEnterPressed", function() if onEnter then onEnter() end this:ClearFocus() end)
  e:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  if K.Skin then K.Skin.box(e) end
  return e
end

-- A button that explains itself, also while it is grey: 1.12 sends no OnEnter to a disabled button, so a transparent frame
-- on top takes the mouse only then. tip = { title, help, extra = function(spec) } (extra may add lines, stats, warn).
function K.button(name, parent, w, label, tip, onClick)
  local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  b:SetWidth(w); b:SetHeight(22)
  b:SetText(label)
  b.tip, b.tip0 = tip, tip
  b.on, b.why, b.blocked = true, false, false
  local function show(owner)
    local t = b.tip
    if not t then return end
    local spec = { title = t.title, help = t.help, why = (not b.on) and b.why or nil }
    if t.extra then t.extra(spec) end
    K.tip(owner, "ANCHOR_TOP", spec)
  end
  b:SetScript("OnEnter", function() show(b) end)
  b:SetScript("OnLeave", K.hideTip)
  if onClick then b:SetScript("OnClick", function() onClick() end) end
  local cover = CreateFrame("Frame", name .. "Tip", parent)
  cover:SetAllPoints(b)
  cover:SetFrameLevel((b:GetFrameLevel() or 1) + 2)
  cover:SetScript("OnEnter", function() show(cover) end)
  cover:SetScript("OnLeave", K.hideTip)
  cover:EnableMouse(false)
  b.cover = cover
  if K.Skin then K.Skin.button(b) end
  return b
end
function K.setBtn(b, on, why)
  b.on = on and true or false
  b.why = (not on) and why or false
  if on then b:Enable() else b:Disable() end
  b.cover:EnableMouse(not on)
end
-- a button that would place an order: while that is blocked it says so and opens the explanation instead. -> true when blocked
K.BLOCK_LABEL = "Blocked: What Now?"
K.BLOCK_TIP = { title = K.BLOCK_LABEL, help = "Shows why you cannot order now, when that ends by itself and how to end it now." }
function K.blockBtn(b, label, blocked, short)
  b.blocked = blocked and true or false
  b.tip = blocked and K.BLOCK_TIP or b.tip0
  b:SetText(blocked and (short or K.BLOCK_LABEL) or label)
  if blocked then K.setBtn(b, true) end
  return b.blocked
end
-- the click on such a button: explains, or redraws when the block has ended meanwhile. -> true when that was all
function K.blockClick(b, redraw)
  if not b.blocked then return false end
  if not EGM.UI.Block.open() and redraw then redraw() end
  return true
end
function K.showBtn(b, on)
  b.visible = on and true or false
  if on then b:Show(); b.cover:Show() else b:Hide(); b.cover:Hide() end
end
-- buttons of the bottom bar: Close in its slot of the window art, the others left of it (Browse/Bid art: 80 px slots,
-- Auction art: one 126 px slot that overlaps Close by 2 px, as AuctionsCancelAuctionButton)
function K.close(name, parent)
  local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  b:SetWidth(80); b:SetHeight(22)
  b:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -8, 14)
  b:SetText("Close")
  b:SetScript("OnClick", function() EGM.UI.hide() end)
  if K.Skin then K.Skin.button(b, "danger") end
  return b
end
function K.bar(name, parent, w, label, anchor, ax, tip, onClick)
  local b = K.button(name, parent, w, label, tip, onClick)
  b:SetPoint("RIGHT", anchor, "LEFT", ax or 0, 0)
  return b
end
-- the form's main button: the slot under the left panel of the Auction art (AuctionsCreateAuctionButton)
function K.formButton(name, parent, label, tip, onClick)
  local b = K.button(name, parent, 191, label, tip, onClick)
  b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 18, 39)
  return b
end
-- the small box over the left panel: Auction art (AuctionsTabText), x = 85, y = -85 for the Browse art (BrowseTabText)
function K.caption(name, parent, text, x, y)
  local fs = parent:CreateFontString(name, "ARTWORK", "GameFontHighlightSmall")
  fs:SetPoint("TOP", parent, "TOPLEFT", x or 121, y or -55)
  fs:SetText(text)
  return fs
end

-- checkbox with label and tooltip
function K.check(name, parent, label, x, y, get, set, tip)
  local cb = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
  cb:SetWidth(20); cb:SetHeight(20)
  cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  local t = getglobal(name .. "Text")
  if not t then t = cb:CreateFontString(name .. "Label", "OVERLAY", "GameFontHighlightSmall") end
  t:ClearAllPoints()
  t:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  t:SetText(label)
  if GameFontHighlightSmall and t.SetFontObject then t:SetFontObject(GameFontHighlightSmall) end
  cb.sync = function() cb.value = get() and true or false; cb:SetChecked(cb.value and 1 or nil) end
  cb:SetScript("OnClick", function() set(not cb.value); cb.sync() end)
  if tip then
    cb:SetScript("OnEnter", function() K.tip(cb, "ANCHOR_RIGHT", tip) end)
    cb:SetScript("OnLeave", K.hideTip)
  end
  cb.sync()
  return cb
end

-- unit price in gold, silver, copper: m.get() -> copper, m.set(copper or nil)
function K.money(name, parent, x, y, onChange, onEnter)
  local m = { quiet = false }
  local function changed() if not m.quiet and onChange then onChange() end end
  m.g = K.box(name .. "Gold", parent, 46, x + 6, y, true, changed, onEnter)
  K.label(parent, "GameFontNormalSmall", x + 54, y - 3, "|cffffd700g|r")
  m.s = K.box(name .. "Silver", parent, 24, x + 70, y, true, changed, onEnter)
  K.label(parent, "GameFontNormalSmall", x + 96, y - 3, "|cffc7c7cfs|r")
  m.c = K.box(name .. "Copper", parent, 24, x + 112, y, true, changed, onEnter)
  K.label(parent, "GameFontNormalSmall", x + 138, y - 3, "|cffeda55fc|r")
  function m.get() return K.num(m.g) * 10000 + K.num(m.s) * 100 + K.num(m.c) end
  function m.set(c)
    c = math.max(0, math.floor(tonumber(c) or 0))
    m.quiet = true
    m.g:SetText(math.floor(c / 10000)); m.s:SetText(math.floor(math.mod(c, 10000) / 100)); m.c:SetText(math.mod(c, 100))
    m.quiet = false
    if onChange then onChange() end
  end
  return m
end

-- AH price under a price field: today's lowest unit price (or the last known one); a click copies it into the field.
-- off() = why a click does nothing now (a crafting fee is not the item's price)
function K.ahHint(name, parent, x, y, item, money, off)
  local h = { cur = nil }
  local b = CreateFrame("Button", name .. "AHButton", parent)
  b:SetWidth(176); b:SetHeight(14)
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  h.btn = b
  h.fs = b:CreateFontString(name .. "AHText", "ARTWORK", "GameFontHighlightSmall")
  h.fs:SetPoint("LEFT", b, "LEFT", 0, 0)
  b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
  -- never disabled: a disabled button shows no tooltip in 1.12
  b:SetScript("OnClick", function() if h.cur and not (off and off()) then money.set(h.cur.price) end end)
  b:SetScript("OnEnter", function()
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText("Auction House price", 1, 0.82, 0)
    local id = item()
    if id then
      local known, why = K.ahLines(GameTooltip, id), off and off()
      if known and why then GameTooltip:AddLine(why, 1, 0.3, 0.3, 1)
      elseif known and K.helpOn() then GameTooltip:AddLine("Click: use as unit price.", 0.5, 1, 0.5) end
    else GameTooltip:AddLine("Pick an item first.", 0.62, 0.62, 0.62) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", K.hideTip)
  function h.update()
    local id = item()
    h.cur = id and EGM.Util.ahLookup(id) or nil
    h.fs:SetText("|cffffd100AH:|r " .. EGM.Util.ahText(h.cur))
  end
  return h
end

-- duration radios: d.get() -> 24 | 48 | 168 | nil (keep the current end), d.set(hours). pos = { {x, y}, ... } 24h, 48h, 7 days[, keep]
function K.duration(name, parent, pos, onChange)
  local d = { hours = 48, btn = {} }
  local HOURS, TEXT = { 24, 48, 168, 0 }, { "24 Hours", "48 Hours", "7 Days", "Keep" }
  local SUFFIX = { "24", "48", "7d", "Keep" }
  local function sync() for i = 1, table.getn(d.btn) do d.btn[i]:SetChecked(d.hours == HOURS[i]) end end
  for i = 1, table.getn(pos) do
    local b = CreateFrame("CheckButton", name .. SUFFIX[i], parent, "UIRadioButtonTemplate")
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", pos[i][1], pos[i][2])
    local t = getglobal(name .. SUFFIX[i] .. "Text")
    if not t then t = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"); t:SetPoint("LEFT", b, "RIGHT", 2, 0) end
    t:SetText(TEXT[i])
    local h = HOURS[i]
    b:SetScript("OnClick", function() d.set(h); if onChange then onChange() end end)
    d.btn[i] = b
  end
  function d.set(h) d.hours = h or 0; sync() end
  function d.get() if d.hours == 0 then return nil end return d.hours end
  sync()
  return d
end

-- filter button of the AH's left list (156 x 20) ----------------------------------------------------------------
function EGM.UI.filterButton(parent, name, labelText, anchorTo, x, y, onClick)
  local btn = CreateFrame("Button", name, parent)
  btn:SetWidth(156); btn:SetHeight(20)
  if anchorTo then btn:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", x, y)
  else btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end
  local bg = btn:CreateTexture(name .. "NormalTex", "BACKGROUND")
  bg:SetTexture("Interface\\AuctionFrame\\UI-AuctionFrame-FilterBg")
  bg:SetTexCoord(0, 0.53125, 0, 0.625)
  bg:SetAllPoints(btn)
  btn._bgTex = bg
  local sel = btn:CreateTexture(name .. "SelTex", "ARTWORK")
  sel:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
  if sel.SetBlendMode then sel:SetBlendMode("ADD") end
  sel:SetVertexColor(1.0, 0.82, 0.0, 0.55)
  sel:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
  sel:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
  sel:Hide()
  btn._selTex = sel
  local hl = btn:CreateTexture(name .. "HighlightTex", "HIGHLIGHT")
  hl:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
  hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
  btn._hlTex = hl
  local lbl = btn:CreateFontString(name .. "Text", "OVERLAY", "GameFontNormalSmall")
  lbl:SetPoint("LEFT", btn, "LEFT", 8, 0)
  lbl:SetJustifyH("LEFT")
  lbl:SetText(labelText)
  btn._label = lbl
  if K.Skin then K.Skin.filter(btn) end
  btn:SetScript("OnClick", function()
    if PlaySound then PlaySound("igMainMenuOptionCheckBoxOn") end
    if onClick then onClick() end
  end)
  return btn
end
-- buttons that switch the list of a tab: between the title and the column heads of the Auction art
function K.viewButton(parent, name, label, x, onClick)
  local b = EGM.UI.filterButton(parent, name, label, nil, x, -32, onClick)
  b:SetHeight(17)
  return b
end
-- black under a dialog: the background of the dialog art lets the list shine through
function K.solid(f)
  if K.Skin then return K.Skin.dialog(f) end   -- the pictures' window art instead of the dialog box
  local t = f:CreateTexture(nil, "BACKGROUND")
  t:SetTexture("Interface\\Buttons\\WHITE8X8")
  t:SetVertexColor(0.04, 0.04, 0.04, 1)
  t:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
  t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 10)
  return t
end
-- a black inset with a thin border (covers the item slot of the Auction art where a tab has a list there)
function K.inset(name, parent, x, y, w, h)
  local f = CreateFrame("Frame", name, parent)
  f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  f:SetWidth(w); f:SetHeight(h)
  if K.Skin then f._nine = K.Skin.nine(f, "list", "BACKGROUND", 10) return f end
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(0, 0, 0, 1)
  f:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
  return f
end
-- a gold glow over a button: mode nil (off), "steady", or "pulse". round = a ring (the minimap button), else a bar inset px
-- in from the edges. One OnUpdate pulses every glow that pulses; it is hidden while none does.
local pulsing, pulser = {}, nil
function K.glow(f, mode, inset, round)
  local t = f._egmGlow
  if not t then
    t = f:CreateTexture(nil, "OVERLAY")
    if round then
      t:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
      t:SetWidth(round); t:SetHeight(round)
      t:SetPoint("CENTER", f, "CENTER", 0, 0)
    else
      t:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
      inset = inset or 2
      t:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset); t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    end
    if t.SetBlendMode then t:SetBlendMode("ADD") end
    t:SetVertexColor(1, 0.78, 0.25)
    t:Hide()
    f._egmGlow = t
  end
  pulsing[t] = (mode == "pulse") or nil
  if mode then t:Show(); if mode == "steady" then t:SetAlpha(round and 0.6 or 0.35) end else t:Hide() end
  if not pulser then
    pulser = CreateFrame("Frame", "EGMGlowPulse", UIParent)
    local clock = 0
    pulser:SetScript("OnUpdate", function()
      clock = clock + (arg1 or 0)
      local a = 0.18 + 0.47 * (0.5 + 0.5 * math.sin(clock * 4))
      for g in pairs(pulsing) do g:SetAlpha(a) end
    end)
  end
  if next(pulsing) then pulser:Show() else pulser:Hide() end
end
function K.markFilter(btn, on)
  btn._checked = on and true or false
  local tc = K.Skin and K.Skin.C.text or { 1, 0.82, 0 }
  if on then btn._selTex:Show(); btn._label:SetTextColor(1, 1, 1) else btn._selTex:Hide(); btn._label:SetTextColor(tc[1], tc[2], tc[3]) end
  if btn._selLine then if on then btn._selLine:Show() else btn._selLine:Hide() end end
end

-- lists ----------------------------------------------------------------------------------------------------------
function K.header(name, parent, label, x, y, w, onClick)
  local hb = CreateFrame("Button", name, parent)
  hb:SetWidth(w); hb:SetHeight(19)
  hb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  local TEX = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"
  local lt = hb:CreateTexture(nil, "BACKGROUND")
  lt:SetTexture(TEX); lt:SetWidth(5); lt:SetHeight(19)
  lt:SetPoint("TOPLEFT", hb, "TOPLEFT", 0, 0); lt:SetTexCoord(0, 0.078125, 0, 0.59375)
  local rt = hb:CreateTexture(nil, "BACKGROUND")
  rt:SetTexture(TEX); rt:SetWidth(4); rt:SetHeight(19)
  rt:SetPoint("TOPRIGHT", hb, "TOPRIGHT", 0, 0); rt:SetTexCoord(0.90625, 0.96875, 0, 0.59375)
  local mt = hb:CreateTexture(nil, "BACKGROUND")
  mt:SetTexture(TEX); mt:SetHeight(19)
  mt:SetPoint("TOPLEFT", lt, "TOPRIGHT", 0, 0); mt:SetPoint("BOTTOMRIGHT", rt, "BOTTOMLEFT", 0, 0)
  mt:SetTexCoord(0.078125, 0.90625, 0, 0.59375)
  local hl = hb:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetPoint("TOPLEFT", hb, "TOPLEFT", 2, -2); hl:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", -2, 2)
  local fs = hb:CreateFontString(name .. "Text", "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("LEFT", hb, "LEFT", 5, 0)
  fs:SetText(label)
  hb._label = fs
  if K.Skin then K.Skin.header(hb, lt, mt, rt, hl) end
  if onClick then hb:SetScript("OnClick", function() onClick() end) end
  return hb
end

-- back to the first row: offset and scroll bar (the bar would put its old value back)
function K.scrollTop(scroll)
  if not scroll then return end
  if FauxScrollFrame_SetOffset then FauxScrollFrame_SetOffset(scroll, 0) end
  local bar = scroll.GetName and scroll:GetName() and getglobal(scroll:GetName() .. "ScrollBar")
  if bar and bar.SetValue then bar:SetValue(0) end
end

-- A list as in the AH: column headers that sort, rows with icon and cells, a click selects, the scroll bar of the art.
-- s = { name, parent, x (headers start), headY, rowY, cols = { {key, label, w[, justify]} }, rows, rowH, scrollRight (x of the
--   list's right end, default 797), key(entry) -> unique id, fill(entry, cells, row), onSelect(id, entry), tip(row, entry),
--   sort = { [colkey] = function(entry) -> value }, desc = { [colkey] = true } (first click sorts down) }
-- Sorting keeps the given order until a header is clicked.
function K.list(s)
  local l = { s = s, data = {}, shown = {}, rows = {}, heads = {}, visible = s.rows, sel = nil, sortKey = nil, asc = true, off = 0 }
  local p = s.parent
  local right = s.scrollRight or 797
  local function headText(i)
    local c = (l.cols or s.cols)[i]
    if not c then return "" end
    if c[1] and c[1] == l.sortKey then return "|cffffffff" .. c[2] .. (l.asc and " ^" or " v") .. "|r" end
    return c[2]
  end
  function l.sortBy(key)
    if not (key and s.sort and s.sort[key]) then return end
    if l.sortKey == key then
      if l.asc == not (s.desc and s.desc[key]) then l.asc = not l.asc else l.sortKey, l.asc = nil, true end
    else l.sortKey, l.asc = key, not (s.desc and s.desc[key]) end
    l.refresh()
  end
  -- x of every column; headers overlap by 2 px like the AH's
  local x = s.x
  for i = 1, table.getn(s.cols) do
    local n = i
    l.heads[i] = K.header(s.name .. "Head" .. i, p, s.cols[i][2], x, s.headY, s.cols[i][3] + (i < table.getn(s.cols) and 2 or 0),
      function() local c = (l.cols or s.cols)[n]; l.sortBy(c and c[1]) end)
    if i == 1 and l.heads[i]._sep then l.heads[i]._sep:Hide() end   -- no line at the list's own edge
    x = x + s.cols[i][3]
  end
  local width = x - s.x
  l.width = width
  for i = 1, s.rows do
    local r = CreateFrame("Button", s.name .. "Row" .. i, p)
    r:SetWidth(width - 6); r:SetHeight(s.rowH)
    r:SetPoint("TOPLEFT", p, "TOPLEFT", s.x + 3, s.rowY - (i - 1) * s.rowH)
    r.selBg = r:CreateTexture(nil, "BACKGROUND")
    r.selBg:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    if r.selBg.SetBlendMode then r.selBg:SetBlendMode("ADD") end
    r.selBg:SetVertexColor(1, 0.82, 0, 0.45)
    r.selBg:SetAllPoints(r)
    r.selBg:Hide()
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    hl:SetVertexColor(1, 1, 1, 0.25)
    hl:SetAllPoints(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetWidth(s.rowH - 3); r.icon:SetHeight(s.rowH - 3)
    r.cells = {}
    local iconCol = s.iconCol or 1
    local cx = 0
    for c = 1, table.getn(s.cols) do
      local w = s.cols[c][3]
      local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      local inset = 2
      if c == iconCol and not s.noIcon then
        r.icon:SetPoint("LEFT", r, "LEFT", cx + 1, 0)
        inset = s.rowH + 1
      end
      fs:SetPoint("LEFT", r, "LEFT", cx + inset, 0)
      fs:SetWidth(w - inset - 3); fs:SetHeight(12); fs:SetJustifyH(s.cols[c][4] or "LEFT")
      r.cells[c] = fs
      cx = cx + w
    end
    if s.noIcon then r.icon:Hide() end
    if K.Skin then K.Skin.row(r, i) end
    r.entry = false -- false, not nil: frame fields read as nil in the client
    r:SetScript("OnClick", function()
      if r.entry then l.select(s.key(r.entry), r.entry) end
    end)
    r:SetScript("OnEnter", function() if r.entry and s.tip then s.tip(r, r.entry) end end)
    r:SetScript("OnLeave", K.hideTip)
    r:Hide()
    l.rows[i] = r
  end
  l.scroll = CreateFrame("ScrollFrame", s.name .. "Scroll", p, "FauxScrollFrameTemplate")
  l.scroll:SetPoint("TOPLEFT", p, "TOPLEFT", s.x, s.rowY + 2)
  l.scroll:SetPoint("TOPRIGHT", p, "TOPLEFT", right, s.rowY + 2)
  l.scroll:SetHeight(s.rows * s.rowH)
  l.scroll:SetScript("OnVerticalScroll", function()
    if FauxScrollFrame_OnVerticalScroll then FauxScrollFrame_OnVerticalScroll(s.rowH, l.draw) else l.draw() end
  end)
  l.empty = p:CreateFontString(s.name .. "Empty", "ARTWORK", "GameFontHighlightSmall")
  l.empty:SetPoint("TOPLEFT", p, "TOPLEFT", s.x + 8, s.rowY - 14)
  l.empty:SetWidth(width - 16); l.empty:SetJustifyH("LEFT")

  -- another set of columns headers for a while (search results): { {key, label}, ... } or nil
  function l.setHeads(cols) l.cols = cols end
  -- other columns with other widths (same count, same total width), e.g. for one view of a tab: { {key, label, w[, justify]} }
  -- and the column with the icon; nil puts the list's own columns back. Headers, cells and the icon move; fill() decides
  -- what each cell shows.
  local layout = nil
  function l.setLayout(cols, iconCol)
    if layout == cols then return end
    layout = cols
    l.cols = cols
    local cs = cols or s.cols
    local ic = cols and (iconCol or 1) or (s.iconCol or 1)
    local n, hx = table.getn(cs), s.x
    for i = 1, n do
      local h = l.heads[i]
      h:ClearAllPoints(); h:SetPoint("TOPLEFT", p, "TOPLEFT", hx, s.headY)
      h:SetWidth(cs[i][3] + (i < n and 2 or 0))
      hx = hx + cs[i][3]
    end
    for k = 1, s.rows do
      local r, cx = l.rows[k], 0
      for c = 1, n do
        local fs, w, inset = r.cells[c], cs[c][3], 2
        if c == ic and not s.noIcon then
          r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", r, "LEFT", cx + 1, 0)
          inset = s.rowH + 1
        end
        fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", cx + inset, 0)
        fs:SetWidth(w - inset - 3); fs:SetJustifyH(cs[c][4] or "LEFT")
        cx = cx + w
      end
    end
  end
  function l.setVisible(n) l.visible = n; l.scroll:SetHeight(n * s.rowH) end
  function l.draw()
    local n = table.getn(l.shown)
    if FauxScrollFrame_Update then pcall(FauxScrollFrame_Update, l.scroll, n, l.visible, s.rowH) end
    local off = FauxScrollFrame_GetOffset and FauxScrollFrame_GetOffset(l.scroll) or 0
    if type(off) ~= "number" or off < 0 then off = 0 end
    -- scrolled further than a (filtered) list is long: show its end, never an empty page
    off = math.min(off, math.max(0, n - l.visible))
    l.off = off
    for i = 1, s.rows do
      local r = l.rows[i]
      local e = i <= l.visible and l.shown[i + off] or nil
      if e then
        r.entry = e
        s.fill(e, r.cells, r)
        local tex = e.tex
        if not s.noIcon then r.icon:SetTexture(tex or K.NOTEX) end
        local on = l.sel ~= nil and s.key(e) == l.sel
        if on then r.selBg:Show() else r.selBg:Hide() end
        if r.selLine then if on then r.selLine:Show() else r.selLine:Hide() end end
        r:Show()
      else r.entry = false; r:Hide() end
    end
    for i = 1, table.getn(l.heads) do l.heads[i]._label:SetText(headText(i)) end
  end
  function l.refresh()
    local out = {}
    for i = 1, table.getn(l.data) do out[i] = l.data[i] end
    local f = l.sortKey and s.sort and s.sort[l.sortKey]
    if f then
      local pos, kv = {}, {}   -- the sort key once per entry, not twice per comparison
      for i = 1, table.getn(out) do pos[out[i]] = i; kv[out[i]] = f(out[i]) end
      table.sort(out, function(a, b)
        local va, vb = kv[a], kv[b]
        if va ~= vb then
          if l.asc then return va < vb end
          return va > vb
        end
        return pos[a] < pos[b]
      end)
    end
    l.shown = out
    l.draw()
  end
  function l.setData(data) l.data = data; l.refresh() end
  function l.find(id)
    for i = 1, table.getn(l.shown) do if s.key(l.shown[i]) == id then return l.shown[i], i end end
    return nil
  end
  function l.top() K.scrollTop(l.scroll) end
  -- a click (or a tab) selects; onSelect refreshes the rest of the tab
  function l.select(id, entry)
    l.sel = id
    if s.onSelect then s.onSelect(id, entry or l.find(id)) else l.draw() end
  end
  return l
end

-- item picker: an item slot, its name, and a search box. Ways in: drag an item on the slot or the window part, shift-click a
-- bag item or a chat link, type a name (results go to the tab's list), an item id or a link + Enter.
-- s = { name, parent, x, y, onPick(id, name), onSearch(text, results), locked() }
local pickers = {}
function K.picker(s)
  local p = { s = s, text = "", results = {} }
  local par = s.parent
  local b = CreateFrame("Button", s.name .. "ItemButton", par, "ItemButtonTemplate")
  b:SetPoint("TOPLEFT", par, "TOPLEFT", s.x, s.y)
  b:RegisterForDrag("LeftButton")
  local function drop()
    if p.locked() then return end
    local link = EGM.Util.cursorLink()
    if not link then return end
    ClearCursor()
    local id, name = EGM.Util.itemIdFromLink(link)
    if id then p.pick(id, name) end
  end
  b:SetScript("OnReceiveDrag", drop)
  b:SetScript("OnClick", drop)
  b:SetScript("OnEnter", function()
    if p.item then
      K.itemTip(b, p.item, p.name, p.s.stats and { stats = function(add) p.s.stats(p.item, add) end, statHint = true } or nil)
    else
      K.tip(b, "ANCHOR_RIGHT", { title = "Item", lines = { "Drag an item here, shift-click one in your bags, or type its name into the box." } })
    end
  end)
  b:SetScript("OnLeave", K.hideTip)
  p.btn = b
  p.nameText = par:CreateFontString(s.name .. "ItemName", "ARTWORK", "GameFontNormal")
  p.nameText:SetPoint("TOPLEFT", b, "TOPRIGHT", 6, -1)
  p.nameText:SetWidth(s.nameW or 140); p.nameText:SetHeight(14); p.nameText:SetJustifyH("LEFT")
  p.box = K.box(s.name .. "Search", par, s.boxW or 128, s.x + 50, s.y - 22, false, function()
    local t = p.box:GetText() or ""
    if string.find(t, "item:", 1, true) then
      local id, name = EGM.Util.itemIdFromLink(t)
      if id then p.pick(id, name); p.box:SetText(""); return end
    end
    if t == p.text then return end -- the client tells a change one frame later: nothing new was typed
    p.text = t
    p.results = (EGM.ItemSearch and string.len(t) >= 2) and EGM.ItemSearch.find(t, 200) or {}
    p.hint()
    if s.onSearch then s.onSearch(t, p.results) end
  end, function()
    local t = p.box:GetText() or ""
    local id, name = EGM.Util.itemIdFromLink(t)
    if not id then id = tonumber(t) end
    if not id and p.results[1] then id, name = p.results[1].id, p.results[1].name end
    if id then p.pick(id, name); p.box:SetText("")
    elseif t ~= "" and s.onUnknown then s.onUnknown() end
  end)
  -- the hint lies in the empty box and goes away when typing starts
  p.hintText = p.box:CreateFontString(s.name .. "SearchHint", "OVERLAY", "GameFontDisableSmall")
  p.hintText:SetPoint("LEFT", p.box, "LEFT", 2, 0)
  p.hintText:SetText("Shift-click or drag")
  function p.hint() if p.text == "" and not p.focus then p.hintText:Show() else p.hintText:Hide() end end
  p.box:SetScript("OnEditFocusGained", function() p.focus = true; p.hint() end)
  p.box:SetScript("OnEditFocusLost", function() p.focus = false; p.hint() end)
  function p.locked() return s.locked and s.locked() or false end
  function p.searching() return string.len(p.text) >= 2 end
  function p.show()
    if p.item then
      p.nameText:SetText(K.item(p.item, p.name))
      SetItemButtonTexture(b, p.tex or K.NOTEX)
    else
      p.nameText:SetText(K.GREY .. "Pick an item|r")
      SetItemButtonTexture(b, nil)
    end
  end
  function p.set(id, name)
    id = tonumber(id)
    local info = id and EGM.Util.itemInfo(id)
    p.item, p.name, p.tex, p.stack = id, (info and info.name) or name, info and info.tex, (info and info.stack) or 1
    p.show()
  end
  function p.pick(id, name)
    if p.locked() or not tonumber(id) then return end
    p.set(id, name)
    if s.onPick then s.onPick(p.item, p.name) end
  end
  -- leaves the search (results picked, tab left)
  function p.endSearch() p.text, p.results = "", {}; p.box:SetText(""); p.box:ClearFocus(); p.hint() end
  p.show()
  table.insert(pickers, p)
  return p
end

-- one hook for all pickers: shift-clicks go to the visible one (bag items; chat and other item links while its box has the focus)
local function visiblePicker()
  for i = 1, table.getn(pickers) do
    local p = pickers[i]
    if p.s.parent:IsVisible() and not p.locked() then return p end
  end
  return nil
end
local hooked = false
function K.hooks()
  if hooked then return end
  hooked = true
  EGM.Util.watchCursor()
  local origClick = ContainerFrameItemButton_OnClick
  if origClick then
    ContainerFrameItemButton_OnClick = function(button, ignoreShift)
      if button == "LeftButton" and IsShiftKeyDown() and not ignoreShift then
        local p = visiblePicker()
        local id, name
        if p then id, name = EGM.Util.itemIdFromLink(GetContainerItemLink(this:GetParent():GetID(), this:GetID())) end
        if id then p.pick(id, name); return end
      end
      return origClick(button, ignoreShift)
    end
  end
  local origRef = SetItemRef
  if origRef then
    SetItemRef = function(link, text, button)
      if IsShiftKeyDown() and string.find(link or "", "^item:") and GetCurrentKeyBoardFocus then
        local p = visiblePicker()
        if p and GetCurrentKeyBoardFocus() == p.box then
          local id, name = EGM.Util.itemIdFromLink(text or link)
          if id then p.pick(id, name); return end
        end
      end
      return origRef(link, text, button)
    end
  end
end

-- search results of a picker as list rows: columns item | your last price | stack | AH price
function K.resultHeads(n) return { { nil, "Search Results (" .. n .. (n >= 200 and "+" or "") .. ")" }, { nil, "Your Last Price" }, { nil, "Stack" }, { nil, "AH Price" }, { nil, "" } } end
function K.fillResult(e, cells)
  cells[1]:SetText((EGM.Util.QCOLOR[e.q] or "") .. e.name .. "|r")
  local lp = EGM.Orders.lastFor(e.id)
  cells[2]:SetText(lp and K.cell(lp) or (K.GREY .. "-|r"))
  cells[3]:SetText(e.stack)
  cells[4]:SetText(EGM.Util.ahText(EGM.Util.ahLookup(e.id)))
  for c = 5, table.getn(cells) do cells[c]:SetText("") end
end
