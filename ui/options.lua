-- EGM tab 7: Options on the AH "Bid" art. Four groups: Help & Tooltips, Chat Notices, Mailbox, Display. "Defaults" restores the
-- check boxes only, "Reset Window" only position and size. `/egm options` and a right click on the minimap button open it.
EGM = EGM or {}
EGM.Options = EGM.Options or {}
local O = EGM.Options
local K = EGM.UI.K
local W = { boxes = {} }
local syncing = false
local function char() return (EGM.DB and EGM.DB.char) or {} end

O.groups = {
  { name = "Help & Tooltips", x = 40, y = -84, rows = {
    { key = "helpTips", label = "Explain buttons and columns in tooltips", tip = "What something is and what it does. Reasons why a button is grey, warnings and everything about gold and goods always show." },
    { key = "statTips", label = "Guild market numbers in tooltips", tip = "Last guild price, waiting time, demand and the like. Hold Shift to see them in any case." },
    { key = "tooltip", label = "Guild orders in item tooltips", tip = "Open guild orders and items for sale in the tooltip of every item (bags, bank, vendor, mail, auction, chat)." },
  } },
  { name = "Chat Notices", x = 40, y = -190, rows = {
    { key = "notifyDeliverable", label = "New orders you can deliver", tip = "A chat line when a guildmate orders something you carry, have in the bank or can craft." },
    { key = "notifyTrade", label = "Offers, purchases, materials", tip = "A chat line for offers on your orders, answers to your offers, purchases from your listings and materials sent to you." },
    { key = "notifyBank", label = "Guild bank alerts", tip = "Every 45 minutes a chat line about the guild bank: what it buys, what guildmates want, what ends soon, what it sells, and how to use it. /egm tips now shows one." },
    { key = "notifySound", label = "Sound with chat notices" },
  } },
  { name = "Mailbox", x = 430, y = -84, rows = {
    { key = "confirmDeliver", label = "Ask before delivering", tip = "Shows what is sent, to whom and for how much before any mail goes out." },
    { key = "whisper", label = "Whisper the buyer after a delivery" },
    { key = "openAtMailbox", label = "Open this window with the mailbox" },
    { key = "autopay", label = "Pay verified C.O.D. mails automatically", tip = "Off by default. Pays every mail that fits your order exactly as soon as you open the mailbox, without asking." },
  } },
  { name = "Display", x = 430, y = -226, rows = {
    { key = "minimap", label = "Minimap button" },
  } },
  { name = "Guild Bank", x = 40, y = -314, rows = {
    { key = "bankOn", label = "This character is the guild bank", tip = "Its listings carry the discount per guild rank below; members pay the price of their rank. Set discounts with /egm bank rank <0-9> <percent>; /egm bank shows them. The discounts are shared by every bank character on this account in this guild." },
    { key = "bankAuto", label = "Run the mailbox by itself", tip = "Guild bank only. At an open mailbox, without a click: takes gold and item mails (never pays a C.O.D.), delivers every purchase it has in its bags by C.O.D. and mails each buyer a list of their orders. /egm bank status shows what was left." },
  } },
}
-- the guild bank's discounts per rank as one line
local function bankText()
  if not (EGM.Bank and EGM.Bank.isBank()) then return "|cff9d9d9dDiscounts per rank: /egm bank|r" end
  local names = EGM.Roster and EGM.Roster.rankNames and EGM.Roster.rankNames() or {}
  local d, out = EGM.Bank.discounts(), {}
  for r = 0, EGM.Bank.MAX_RANK do
    if d[r] then table.insert(out, (names[r] or ("rank " .. r)) .. " " .. d[r] .. "%") end
  end
  return "Discounts: " .. (table.getn(out) > 0 and table.concat(out, ", ") or "none (/egm bank rank <0-9> <percent>)")
end
-- all check boxes as one list
O.rows = {}
for g = 1, table.getn(O.groups) do
  for i = 1, table.getn(O.groups[g].rows) do table.insert(O.rows, O.groups[g].rows[i]) end
end

local function scaleText(v) return string.format("Window size: %.2f", v) end

local function get(key)
  local v = char()[key]
  if v == nil then v = EGM.DB.defaults and EGM.DB.defaults[key] end
  return v == true
end
local function set(key, v)
  char()[key] = v and true or false
  if key == "minimap" and EGM.Minimap and EGM.Minimap.update then EGM.Minimap.update() end
  if key == "tooltip" and EGM.Tooltip and EGM.Tooltip.invalidate then EGM.Tooltip.invalidate() end
  if key == "bankOn" and W.bankLabel then W.bankLabel:SetText(bankText()) end
  if key == "bankAuto" and v and EGM.Autopilot then EGM.Autopilot.start(true) end
end

function O.refresh()
  if not W.built then return end
  for i = 1, table.getn(W.boxes) do W.boxes[i].sync() end
  if W.bankLabel then W.bankLabel:SetText(bankText()) end
  -- the Guild Bank group only on characters an officer named in the Guild Information ("EGM bank: Name, Name")
  local bankParts = W.groupParts and W.groupParts["Guild Bank"] or {}
  local named = EGM.Bank and EGM.Bank.listed(EGM.Util.player())
  for i = 1, table.getn(bankParts) do if named then bankParts[i]:Show() else bankParts[i]:Hide() end end
  local s = EGM.Util.getScale()
  syncing = true
  W.slider:SetValue(s)
  syncing = false
  W.scaleLabel:SetText(scaleText(s))
end

function O.build(f)
  W.f = f
  local n = 0
  for g = 1, table.getn(O.groups) do
    local grp = O.groups[g]
    local parts = {}
    W.groupParts = W.groupParts or {}
    W.groupParts[grp.name] = parts
    table.insert(parts, K.label(f, "GameFontNormal", grp.x, grp.y, grp.name))
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(1, 0.82, 0, 0.35)
    line:SetWidth(340); line:SetHeight(1)
    line:SetPoint("TOPLEFT", f, "TOPLEFT", grp.x, grp.y - 16)
    table.insert(parts, line)
    for i = 1, table.getn(grp.rows) do
      local r = grp.rows[i]
      n = n + 1
      local cb = K.check("EGMOptionsCheck" .. n, f, r.label, grp.x + 4, grp.y - 22 - (i - 1) * 24, function() return get(r.key) end,
        function(v) set(r.key, v) end, r.tip and { title = r.label, lines = { r.tip } } or nil)
      cb.egmKey = r.key
      W.boxes[n] = cb
      table.insert(parts, cb)
    end
  end
  W.bankLabel = K.label(f, "GameFontHighlightSmall", 48, -388, bankText(), 360, "EGMOptionsBankLabel")
  table.insert(W.groupParts["Guild Bank"], W.bankLabel)
  -- Display: size slider and window reset
  local x, y = 438, -280
  W.scaleLabel = K.label(f, "GameFontNormalSmall", x, y, scaleText(EGM.Util.getScale()), 240, "EGMOptionsScaleLabel")
  W.slider = CreateFrame("Slider", "EGMOptionsScale", f, "OptionsSliderTemplate")
  W.slider:SetWidth(240); W.slider:SetHeight(16)
  W.slider:SetPoint("TOPLEFT", f, "TOPLEFT", x, y - 18)
  W.slider:SetMinMaxValues(EGM.Util.SCALE_MIN, EGM.Util.SCALE_MAX)
  W.slider:SetValueStep(EGM.Util.SCALE_STEP)
  W.slider:SetValue(EGM.Util.getScale())
  local lo, hi, tx = getglobal("EGMOptionsScaleLow"), getglobal("EGMOptionsScaleHigh"), getglobal("EGMOptionsScaleText")
  if lo then lo:SetText(string.format("%.1f", EGM.Util.SCALE_MIN)) end
  if hi then hi:SetText(string.format("%.1f", EGM.Util.SCALE_MAX)) end
  if tx then tx:SetText("") end
  -- The slider sits in the window it sizes: sizing while it is dragged moves it under the mouse and the value swings between
  -- the ends. So the label follows the drag and the window is sized when the mouse lets go.
  local wanted = nil
  local function apply()
    if not wanted then return end
    local v = wanted
    wanted = nil
    O.setScale(v)
  end
  W.slider:SetScript("OnValueChanged", function()
    if syncing then return end
    wanted = EGM.Util.clampScale(this:GetValue())
    W.scaleLabel:SetText(scaleText(wanted))
  end)
  W.slider:SetScript("OnMouseUp", apply)
  W.slider:SetScript("OnHide", apply)
  W.reset = K.button("EGMOptionsResetWindowBtn", f, 110, "Reset Window", { title = "Reset Window", help = "Puts the window back to its default place and size. Your settings stay." },
    function() if EGM.UI.resetWindow then EGM.UI.resetWindow() end end)
  W.reset:SetPoint("TOPLEFT", f, "TOPLEFT", x, y - 52)
  -- bottom bar
  W.close = K.close("EGMOptionsClose", f)
  W.defaults = K.bar("EGMOptionsDefaultsBtn", f, 80, "Defaults", W.close, 0, { title = "Defaults", help = "Sets all check boxes on this page back. Position and size stay." },
    function() O.resetDefaults() end)
  W.version = f:CreateFontString("EGMOptionsVersion", "ARTWORK", "GameFontHighlightSmall")
  W.version:SetPoint("LEFT", f, "BOTTOMLEFT", 230, 25)
  W.version:SetText("ErrorGuildMarket " .. tostring(EGM.VERSION or "?"))
  W.built = true
  O.refresh()
end
O.widgets = W

-- "Defaults": the check boxes only
function O.resetDefaults()
  local c = char()
  for k, v in pairs(EGM.DB.defaults or {}) do c[k] = v end
  if EGM.Minimap and EGM.Minimap.update then EGM.Minimap.update() end
  if EGM.Tooltip and EGM.Tooltip.invalidate then EGM.Tooltip.invalidate() end
  O.refresh()
end

-- the slider and its label follow every change of the scale (load, reset, slider)
function O.applyScale() O.refresh() end
-- slider callback: saves, scales all EGM windows; returns the snapped value
function O.setScale(v)
  if EGM.UI and EGM.UI.setScale then return EGM.UI.setScale(v) end
  local s = EGM.Util.saveScale(v)
  O.refresh()
  return s
end

local INDEX = 7
function O.show() EGM.UI.show(INDEX) end
function O.toggle()
  if EGM.UI.isShown() and EGM.UI.active() == INDEX then EGM.UI.hide() else O.show() end
end

EGM.UI.registerTab(INDEX, O.build, O.refresh, "Bid")
