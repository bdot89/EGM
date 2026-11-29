-- EGM form: the left panel of the Auction art as a "Create Auction" form, shared by Buy, Sell and Craft.
-- Item slot + search, unit price with AH hint, duration, quantity with total, a bottom line, and the main button in its slot.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K

-- s = { name, parent, caption, itemLabel, priceLabel, button, tip, hours, onPick(form, id), why(form) -> reason or nil,
--   ask(values) -> the question, submit(form) -> id or nil, err, bottom(form) -> text of the bottom line, onSearch(), check = { off, on, offTip, onTip } (Craft: one of two), stats }
function K.form(s)
  local f, par = { s = s, checked = false }, s.parent
  K.caption(s.name .. "Caption", par, s.caption)
  -- box 1 of the art (y -75..-271): item, unit price, duration
  K.label(par, "GameFontNormalSmall", 28, -83, s.itemLabel or "Item")
  f.picker = K.picker({ name = s.name, parent = par, x = 28, y = -98, stats = s.stats, onPick = function(id)
    f.picked(id)
  end, onSearch = function() f.note(nil); if s.onSearch then s.onSearch() end end,
    onUnknown = function() f.note("Unknown item.", true) end })
  f.priceLabel = K.label(par, "GameFontNormalSmall", 28, -153, s.priceLabel or "Unit Price")
  local changed = function() if f.ready then f.update() end end
  f.money = K.money(s.name, par, 28, -167, changed)
  f.ah = K.ahHint(s.name, par, 30, -186, function() return f.picker.item end, f.money,
    function() return f.checked and "The price is a crafting fee here, not the item's price." or nil end)
  K.label(par, "GameFontNormalSmall", 28, -203, "Duration")
  f.dur = K.duration(s.name, par, { { 31, -214 }, { 31, -230 }, { 31, -246 } }, changed)
  f.dur.set(s.hours or 48)
  -- box 2 (y -278..-344): quantity and total; with a checkbox below they move up
  local qy = s.check and -281 or -297
  K.label(par, "GameFontNormalSmall", 28, qy, "Quantity")
  f.qty = K.box(s.name .. "Qty", par, 50, 34, qy - 13, true, changed)
  f.totalText = par:CreateFontString(s.name .. "Total", "ARTWORK", "GameFontHighlightSmall")
  f.totalText:SetPoint("LEFT", f.qty, "RIGHT", 10, 0)
  f.totalText:SetWidth(112); f.totalText:SetHeight(12); f.totalText:SetJustifyH("LEFT")
  if s.check then
    -- one of two: a choice says what the other way is, a check box does not
    f.check = { btn = {} }
    local function choose(v)
      if f.checked ~= v then f.checked = v; if s.onCheck then s.onCheck(f, v) end end
      f.update()
    end
    local opt = { { "Off", s.check.off, s.check.offTip, -311 }, { "On", s.check.on, s.check.onTip, -327 } }
    for i = 1, 2 do
      local o, v = opt[i], i == 2
      local b = CreateFrame("CheckButton", s.name .. "Check" .. o[1], par, "UIRadioButtonTemplate")
      b:SetPoint("TOPLEFT", par, "TOPLEFT", 31, o[4])
      local t = getglobal(s.name .. "Check" .. o[1] .. "Text")
      if not t then t = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"); t:SetPoint("LEFT", b, "RIGHT", 2, 0) end
      t:SetText(o[2])
      b:SetScript("OnClick", function() choose(v) end)
      b:SetScript("OnEnter", function() K.tip(b, "ANCHOR_RIGHT", o[3]) end)
      b:SetScript("OnLeave", K.hideTip)
      f.check.btn[i] = b
    end
    function f.check.sync() for i = 1, 2 do f.check.btn[i]:SetChecked(f.checked == (i == 2)) end end
  end
  -- box 3 (y -354..-380)
  f.bottomText = par:CreateFontString(s.name .. "Bottom", "ARTWORK", "GameFontNormal")
  f.bottomText:SetPoint("TOPLEFT", par, "TOPLEFT", 28, -362)
  f.bottomText:SetWidth(176); f.bottomText:SetHeight(14); f.bottomText:SetJustifyH("LEFT")
  f.btn = K.formButton(s.name .. "Create", par, s.button, s.tip, function() f.submit() end)

  function f.values()
    return { item = f.picker.item, name = f.picker.name, tex = f.picker.tex, stack = f.picker.stack, price = f.money.get(),
      qty = K.num(f.qty), hours = f.dur.get(), check = f.checked }
  end
  -- text under the list of the tab (errors red)
  function f.note(text, bad) f.noteText, f.noteBad = text, bad; if s.onNote then s.onNote() end end
  function f.update()
    if not f.ready then return end
    local v = f.values()
    f.picker.show()
    f.ah.update()
    if f.check then f.check.sync() end
    if s.sync then s.sync(f) end
    f.totalText:SetText("= " .. K.total(v.qty, v.price))
    f.bottomText:SetText(s.bottom and s.bottom(f) or "")
    local why
    if not v.item then why = "Pick an item first."
    elseif v.price < 1 then why = "Set a price."
    elseif v.qty < 1 then why = "Enter a quantity of at least 1."
    elseif not EGM.Util.stackCOD(v.qty, v.price) then why = EGM.Util.MONEY_LIMIT_ERROR
    elseif not (EGM.DB and EGM.DB.hasGuild()) then why = EGM.NO_GUILD
    else why = s.why and s.why(f) end
    K.setBtn(f.btn, why == nil, why)
    K.blockBtn(f.btn, s.button, s.blocks and EGM.Budget.blocked())
  end
  function f.picked(id)
    f.note(nil)
    f.picker.box:ClearFocus()
    if s.onPick then s.onPick(f, id) end
    f.update()
  end
  function f.set(id, name) f.picker.pick(id, name) end
  -- asks with everything the click binds; what is in the form may change while the question is open: then nothing happens
  function f.submit()
    f.update()
    if K.blockClick(f.btn, f.update) then return nil, EGM.Budget.blocked() end
    if not f.btn.on then f.note(f.btn.why or "Not possible now.", true); return nil, f.btn.why end
    local out, fail
    local item, check = f.picker.item, f.checked
    local function text()
      f.update()
      if not f.btn.on or f.btn.blocked or f.picker.item ~= item or f.checked ~= check then return nil end
      return s.ask(f.values())
    end
    K.ask(s.name .. "_FORM", text(), s.button, function()
      local id, err = s.submit(f, f.values())
      out, fail = id, err
      if not id then f.note(tostring(err), true); f.update(); return end
      if PlaySound then PlaySound("LOOTWINDOWCOINSOUND") end
      f.picker.endSearch()
      f.update()
    end, text)
    return out, fail
  end
  f.ready = true
  f.qty:SetText("1")
  f.update()
  return f
end
