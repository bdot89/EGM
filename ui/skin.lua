-- EGM skin (0.3.1): the look of the user's window pictures, 1:1. Every piece (emblem, title strip, X, buttons, tabs, input
-- boxes, panels, list headers, the selected row) is cut from those pictures by tools\skin\MakeSkinArt.ps1 into media\*.tga
-- and drawn here in three parts (caps + middle) or nine parts (corners, edges, middle), so it fits any size. The words are
-- not in the art: EGM writes its own. Widgets keep their size and place, so every tab keeps its layout.
-- K.skinTree(frame) restyles what a tab built from Blizzard templates (UIPanelButtonTemplate, InputBoxTemplate); the EGM
-- widgets in widgets.lua call the parts below themselves.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local S = {}
K.Skin = S

local WHITE = "Interface\\Buttons\\WHITE8X8"
local M = "Interface\\AddOns\\EGM\\media\\"
S.M = M
S.LOGO = M .. "logo"

-- colours of the pictures' text and lines
S.C = {
  text = { 0.91, 0.86, 0.78 }, gold = { 0.94, 0.80, 0.55 }, title = { 0.85, 0.48, 0.38 }, dim = { 0.55, 0.53, 0.49 },
  line = { 0.09, 0.09, 0.08, 1 }, lineHi = { 0.27, 0.26, 0.24, 1 },
  inset = { 0.07, 0.075, 0.08, 1 }, insetEdge = { 0.24, 0.23, 0.21, 1 },
}
local C = S.C

local function hide(t) if t then t:SetAlpha(0); if t.Hide then t:Hide() end end end
local function texPath(t) return t and t.GetTexture and t:GetTexture() or nil end

-- three parts: caps (the outer eighths of the texture) cap px wide, the middle stretched between them
function S.three(f, tex, layer, cap, inset)
  inset = inset or 0
  local o = {}
  local l = f:CreateTexture(nil, layer or "BACKGROUND")
  l:SetTexture(M .. tex); l:SetTexCoord(0, 0.125, 0, 1); l:SetWidth(cap)
  l:SetPoint("TOPLEFT", f, "TOPLEFT", -inset, inset); l:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", -inset, -inset)
  local r = f:CreateTexture(nil, layer or "BACKGROUND")
  r:SetTexture(M .. tex); r:SetTexCoord(0.875, 1, 0, 1); r:SetWidth(cap)
  r:SetPoint("TOPRIGHT", f, "TOPRIGHT", inset, inset); r:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", inset, -inset)
  local m = f:CreateTexture(nil, layer or "BACKGROUND")
  m:SetTexture(M .. tex); m:SetTexCoord(0.125, 0.875, 0, 1)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
  o.parts = { l, m, r }
  function o.set(t) for i = 1, 3 do o.parts[i]:SetTexture(M .. t) end end
  function o.color(r_, g, b, a) for i = 1, 3 do o.parts[i]:SetVertexColor(r_, g, b, a or 1) end end
  function o.show(on) for i = 1, 3 do if on then o.parts[i]:Show() else o.parts[i]:Hide() end end end
  return o
end

-- nine parts: corners c px, edges and middle stretched
function S.nine(f, tex, layer, c)
  local o = { parts = {} }
  local u = { 0, 0.25, 0.75, 1 }
  local px = {}
  for j = 1, 3 do for i = 1, 3 do
    local t = f:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(M .. tex); t:SetTexCoord(u[i], u[i + 1], u[j], u[j + 1])
    px[(j - 1) * 3 + i] = t
    table.insert(o.parts, t)
  end end
  local tl, tm, tr, ml, mm, mr, bl, bm, br = px[1], px[2], px[3], px[4], px[5], px[6], px[7], px[8], px[9]
  tl:SetWidth(c); tl:SetHeight(c); tl:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  tr:SetWidth(c); tr:SetHeight(c); tr:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  bl:SetWidth(c); bl:SetHeight(c); bl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  br:SetWidth(c); br:SetHeight(c); br:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  tm:SetPoint("TOPLEFT", tl, "TOPRIGHT", 0, 0); tm:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT", 0, 0)
  bm:SetPoint("TOPLEFT", bl, "TOPRIGHT", 0, 0); bm:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT", 0, 0)
  ml:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, 0); ml:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT", 0, 0)
  mr:SetPoint("TOPLEFT", tr, "BOTTOMLEFT", 0, 0); mr:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT", 0, 0)
  mm:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT", 0, 0); mm:SetPoint("BOTTOMRIGHT", br, "TOPLEFT", 0, 0)
  function o.show(on) for i = 1, 9 do if on then o.parts[i]:Show() else o.parts[i]:Hide() end end end
  return o
end

-- a panel of the window: "panel" (the left column's), "list" (a list's darker one); head = a header strip on top
function S.panel(name, parent, kind, head)
  local f = CreateFrame("Frame", name, parent)
  f._nine = S.nine(f, kind or "panel", "BACKGROUND", 10)
  if head then
    local h = CreateFrame("Frame", nil, f)
    h:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1); h:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1); h:SetHeight(head)
    S.three(h, "panel-head", "BORDER", 10)
    f._head = h
  end
  return f
end
-- the window of a dialog (offer, edit, block): the main window's frame and title strip
function S.dialog(f)
  if f._egmSkin then return end
  f._egmSkin = true
  f:SetBackdrop(nil)
  S.nine(f, "window", "BACKGROUND", 12)
  local top = f:CreateTexture(nil, "BORDER")
  top:SetTexture(M .. "title"); top:SetHeight(28)
  top:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -3); top:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -3)
  -- its buttons and boxes come later through K.button / K.box, which skin themselves
  return top
end

-- buttons -----------------------------------------------------------------------------------------------------------
-- style -> texture and text colour; nil style picks one from the label (Close red, Search and Buy gold)
local STYLE = {
  normal = { "btn-dark", { 0.95, 0.91, 0.82 } }, primary = { "btn-gold", { 1, 0.97, 0.86 } },
  danger = { "btn-red", { 0.98, 0.80, 0.70 } }, brown = { "btn-brown", { 0.95, 0.85, 0.70 } },
  small = { "btn-small", { 0.90, 0.80, 0.62 } }, green = { "btn-green", { 0.90, 0.95, 0.85 } },
}
local LABEL = { Close = "danger", Search = "primary", Buy = "primary", Restock = "brown", Reset = "brown", ["New Kit"] = "danger" }
-- each style has its own fonts (a colour set on the text alone is undone when the button changes state)
local FONT = {}
local function font(key, base, r, g, b)
  if not FONT[key] then
    FONT[key] = CreateFont("EGMSkinFont_" .. key)
    FONT[key]:SetFontObject(base)
    FONT[key]:SetTextColor(r, g, b)
  end
  return FONT[key]
end
local function fonts(b)
  local st = b._egmStyle or "normal"
  local c = (STYLE[st] or STYLE.normal)[2]
  local base = (b:GetHeight() or 22) < 20 and GameFontNormalSmall or GameFontNormal
  local sz = (base == GameFontNormalSmall) and "s" or "n"
  if b.SetTextFontObject then b:SetTextFontObject(font(st .. sz, base, c[1], c[2], c[3])) end
  if b.SetHighlightFontObject then
    local h = { 1, 1, 1 }
    b:SetHighlightFontObject(font(st .. sz .. "h", base, h[1], h[2], h[3]))
  end
  if b.SetDisabledFontObject then b:SetDisabledFontObject(font("off" .. sz, base, 0.72, 0.69, 0.63)) end
end
local function paint(b)
  local on = b:IsEnabled() and true or false
  local s = STYLE[b._egmStyle] or STYLE.normal
  if b._egm3 then
    if on then b._egm3.color(1, 1, 1, 1) else b._egm3.color(0.78, 0.78, 0.78, 1) end
  end
  fonts(b)
end
function S.button(b, style)
  if not b or b._egmSkin then return b end
  b._egmSkin = true
  local label = b.GetText and b:GetText() or ""
  local w = b:GetWidth() or 80
  style = style or LABEL[label] or (w < 50 and "small") or "normal"
  b._egmStyle = style
  hide(b:GetNormalTexture()); hide(b:GetPushedTexture()); hide(b:GetDisabledTexture())
  b._egm3 = S.three(b, STYLE[style][1], "BACKGROUND", math.floor((b:GetHeight() or 22) / 2))
  local hl = b:GetHighlightTexture()
  if hl then
    hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.92, 0.7, 0.08); hl:ClearAllPoints()
    hl:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
  end
  fonts(b)
  -- Enable / Disable repaint (frames are tables: these fields come before the methods)
  local en, dis = b.Enable, b.Disable
  b.Enable = function(self) en(self); paint(self) end
  b.Disable = function(self) dis(self); paint(self) end
  b:SetScript("OnMouseDown", function() if this:IsEnabled() and this._egm3 then this._egm3.color(0.8, 0.8, 0.8, 1) end end)
  b:SetScript("OnMouseUp", function() paint(this) end)
  paint(b)
  return b
end
function S.setStyle(b, style)
  if not b then return end
  if not b._egmSkin then S.button(b, style) return end
  b._egmStyle = style
  b._egm3.set(STYLE[style][1])
  paint(b)
end

-- input box (InputBoxTemplate): its end caps go, the pictures' field comes
function S.box(e)
  if not e or e._egmSkin then return e end
  e._egmSkin = true
  local n = e:GetName()
  if n then hide(getglobal(n .. "Left")); hide(getglobal(n .. "Middle")); hide(getglobal(n .. "Right")) end
  local f = CreateFrame("Frame", nil, e)
  f:SetPoint("TOPLEFT", e, "TOPLEFT", -6, 4)
  f:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", 3, -4)
  f:SetFrameLevel(math.max(0, (e:GetFrameLevel() or 1) - 1))
  S.three(f, "input", "BACKGROUND", 10)
  e._egmField = f
  if e.SetTextColor then e:SetTextColor(C.text[1], C.text[2], C.text[3]) end
  return e
end

-- filter row (the views and kinds in a tab's left column): the pictures' selected bar
function S.filter(btn)
  if btn._bgTex then btn._bgTex:SetTexture(WHITE); btn._bgTex:SetVertexColor(1, 1, 1, 0) end
  if btn._selTex then
    btn._selTex:SetTexture(M .. "sel"); btn._selTex:SetTexCoord(0, 1, 0, 1)
    if btn._selTex.SetBlendMode then btn._selTex:SetBlendMode("BLEND") end
    btn._selTex:SetVertexColor(1, 1, 1, 1)
    btn._selTex:ClearAllPoints(); btn._selTex:SetAllPoints(btn)
  end
  if btn._hlTex then btn._hlTex:SetTexture(WHITE); btn._hlTex:SetVertexColor(1, 0.92, 0.7, 0.06) end
end

-- column header of a list: the header strip of the pictures; a thin divider on its right
function S.header(hb, lt, mt, rt, hl)
  lt:Hide(); rt:Hide()
  mt:ClearAllPoints(); mt:SetAllPoints(hb)
  mt:SetTexture(M .. "colhead"); mt:SetTexCoord(0.2, 0.8, 0, 1); mt:SetVertexColor(1, 1, 1, 1)
  -- the divider is the left edge of every column but the first (the list hides that one): a header covers the 2 px the
  -- one before it overlaps, so a right edge would be hidden; a dark line with a light one beside it, full height
  local sep = hb:CreateTexture(nil, "BORDER")
  sep:SetTexture(WHITE); sep:SetVertexColor(C.line[1], C.line[2], C.line[3], 1)
  sep:SetWidth(1); sep:SetPoint("TOPLEFT", hb, "TOPLEFT", 0, 0); sep:SetPoint("BOTTOMLEFT", hb, "BOTTOMLEFT", 0, 0)
  local hi = hb:CreateTexture(nil, "BORDER")
  hi:SetTexture(WHITE); hi:SetVertexColor(C.lineHi[1], C.lineHi[2], C.lineHi[3], 1)
  hi:SetWidth(1); hi:SetPoint("TOPLEFT", sep, "TOPRIGHT", 0, 0); hi:SetPoint("BOTTOMLEFT", sep, "BOTTOMRIGHT", 0, 0)
  sep.Hide = function() sep:SetAlpha(0); hi:SetAlpha(0) end
  hb._sep = sep
  if hl then hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.92, 0.7, 0.05) end
  if hb._label then hb._label:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
end

-- a WhoFrameColumnHeaderTemplate header (Statistics): the pictures' header strip; its edges are 1 px lines in the colour
-- of the table's own lines, on the header's first and last pixel, so they continue the lines under them exactly
function S.colHead(h, first)
  local n = h:GetName()
  if n then
    for _, p in ipairs({ "Left", "Middle", "Right" }) do local t = getglobal(n .. p); if t then t:SetAlpha(0) end end
  end
  local bg = h:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture(M .. "colhead"); bg:SetTexCoord(0.2, 0.8, 0, 1); bg:SetAllPoints(h)
  local function edge(right)
    local t = h:CreateTexture(nil, "BORDER")
    t:SetTexture(WHITE); t:SetVertexColor(1, 1, 1, 0.12); t:SetWidth(1)
    if right then t:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, 0); t:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    else t:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0); t:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0) end
    return t
  end
  if not first then edge(false) end
  edge(true)
  local hl = h:GetHighlightTexture()
  if hl then hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.92, 0.7, 0.05); hl:ClearAllPoints(); hl:SetAllPoints(h) end
end

-- list row: a faint stripe on every second row, the selected one in the pictures' gold-rimmed bar
function S.row(r, i)
  if math.mod(i, 2) == 0 then
    local st = r:CreateTexture(nil, "BACKGROUND")
    st:SetTexture(WHITE); st:SetVertexColor(1, 1, 1, 0.03); st:SetAllPoints(r)
  end
  local sel = S.three(r, "sel", "BACKGROUND", 10)
  sel.show(false)
  r.selBg:SetTexture(nil); r.selBg:SetAlpha(0)
  r.selLine = { Show = function() sel.show(true) end, Hide = function() sel.show(false) end }
end

-- everything a tab or dialog built from Blizzard templates, once
function K.skinTree(f)
  if not f or not f.GetChildren then return end
  local kids = { f:GetChildren() }
  for i = 1, table.getn(kids) do
    local c = kids[i]
    local t = c.GetObjectType and c:GetObjectType()
    if t == "Button" and not c._egmSkin then
      local p = texPath(c:GetNormalTexture())
      if p and string.find(string.lower(p), "ui%-panel%-button") then S.button(c) end
    elseif t == "EditBox" and not c._egmSkin then
      local n = c:GetName()
      local p = texPath(n and getglobal(n .. "Left"))
      if p and string.find(string.lower(p), "common%-input%-border") then S.box(c) end
    end
    K.skinTree(c)
  end
end
