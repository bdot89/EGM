-- EGM main window: a copy of Blizzard's AuctionFrame (1.12): fixed 832x447, six art tiles that change per tab
-- (Browse / Bid / Auction sets), portrait at 12,-8, title at the top, tabs on the bottom edge (15,11, -8 overlap).
-- Tab content frames cover the whole window, so tabs place their parts in AuctionFrame coordinates.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local UI = EGM.UI

local W, H = 832, 447
local NUM_TABS = 8
local TAB_NAMES = { "Browse", "Buy", "Sell", "Craft", "Supplies", "Statistics", "Options", "Guild Bank" }
local TAB_TODO = { [2] = "buy", [3] = "sell", [4] = "craft" } -- what waits for this char (Orders.todo)
local DEFAULT_ART = { "Browse", "Auction", "Auction", "Auction", "Auction", "Browse", "Bid", "Auction" }
-- up to 0.1.12 the tabs were Browse, Create Order, My Orders, Statistics (, For Sale, Supplies in test builds)
local OLD_TAB = { 1, 2, 2, 6, 1, 5 }
local TILES = { { "TopLeft", 256, 256, 0, 0 }, { "Top", 320, 256, 256, 0 }, { "TopRight", 256, 256, 576, 0 },
                { "BotLeft", 256, 256, 0, -256 }, { "Bot", 320, 256, 256, -256 }, { "BotRight", 256, 256, 576, -256 } }

local frame, tiles, tabs, title, portrait
local defs = {}
local active = 1

local function db() return EGM.DB and EGM.DB.char end

-- A tab may make the window taller (15 Dec 2026, user: "make the window slightly higher, couple of rows"): a band of art
-- cut from just above the seam of the top tiles (list area and borders, the same all the way down) goes between the top
-- and the bottom row; the bottom row moves down. The window keeps its top; tabs and buttons hang from the bottom edge.
local extras = {}   -- tab index -> extra height in px
local mids          -- the band's three textures
local extra = 0
local function setExtra(px)
  px = math.max(0, math.min(64, px or 0))
  extra = px
  frame:SetHeight(H + px)
  for i = 4, 6 do
    local t = TILES[i]
    tiles[i]:ClearAllPoints()
    tiles[i]:SetPoint("TOPLEFT", frame, "TOPLEFT", t[4], t[5] - px)
  end
  for i = 1, 3 do
    local m = mids[i]
    if px > 0 then
      m:SetHeight(px)
      m:SetTexCoord(0, 1, (256 - px) / 256, 1)
      m:Show()
    else m:Hide() end
  end
end
function UI.setTabExtra(index, px) extras[index] = px end
local function setArt(set)
  if UI.K and UI.K.Skin then   -- skinned: the AH tiles stay hidden (selectTab draws the panels)
    for i = 1, table.getn(TILES) do tiles[i]:Hide() end
    if mids then for i = 1, 3 do mids[i]:SetAlpha(0) end end
    return
  end
  for i = 1, table.getn(TILES) do
    tiles[i]:SetTexture("Interface\\AuctionFrame\\UI-AuctionFrame-" .. set .. "-" .. TILES[i][1])
    if mids and i <= 3 then mids[i]:SetTexture("Interface\\AuctionFrame\\UI-AuctionFrame-" .. set .. "-" .. TILES[i][1]) end
  end
end


-- the skin (15 Dec 2026, user: "the exact images i posted need to be put ingame"): the AH tiles stay hidden; the window,
-- its title strip, the emblem, the X, the panels and the tabs are the art cut from the user's pictures (media\*.tga).
-- Panels per art set, where the AH art had its boxes: { x, y, w, kind } from the top-left; each ends 37 px above the bottom.
local PANELS = {
  Browse = { { 18, -76, 166, "panel" }, { 187, -76, 627, "list" } },
  Auction = { { 18, -44, 196, "panel" }, { 216, -49, 598, "list" } },   -- the list starts under the view buttons (-33..-49)
  Bid = { { 18, -44, 796, "list" } },
}
local panels = {}
local function skinPanels(set)
  local K = UI.K
  if not (K and K.Skin) then return end
  for k, list in pairs(panels) do for i = 1, table.getn(list) do list[i]:Hide() end end
  local spec = PANELS[set] or PANELS.Bid
  if not panels[set] then
    panels[set] = {}
    for i = 1, table.getn(spec) do
      local p = spec[i]
      local f = K.Skin.panel(nil, frame, p[4])
      f:SetFrameLevel(frame:GetFrameLevel() + 1)
      f:SetPoint("TOPLEFT", frame, "TOPLEFT", p[1], p[2])
      f:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", p[1], 37)
      f:SetWidth(p[3])
      panels[set][i] = f
    end
  end
  for i = 1, table.getn(panels[set]) do panels[set][i]:Show() end
end
local tabArt = {}
local function skinTabs()
  local K = UI.K
  if not (K and K.Skin) then return end
  for i = 1, NUM_TABS do
    local b = tabs[i]
    if not tabArt[i] then
      local n = b:GetName()
      local parts = { "Left", "Middle", "Right", "LeftDisabled", "MiddleDisabled", "RightDisabled" }
      for p = 1, 6 do local t = getglobal(n .. parts[p]); if t then t:SetAlpha(0) end end
      local bg = CreateFrame("Frame", nil, b)
      bg:SetPoint("TOPLEFT", b, "TOPLEFT", 5, -5)
      bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -5, 5)
      bg:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
      tabArt[i] = K.Skin.three(bg, "tab-off", "BACKGROUND", 10)
      local hl = b:GetHighlightTexture()
      if hl then
        hl:SetTexture("Interface\\Buttons\\WHITE8X8"); hl:SetVertexColor(1, 0.92, 0.7, 0.07); hl:ClearAllPoints()
        hl:SetPoint("TOPLEFT", bg, "TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -3, 3)
      end
    end
    tabArt[i].set(i == active and "tab-on" or "tab-off")
  end
end
local function savePos()
  local c = db(); if not c or not frame then return end
  local x, y = frame:GetLeft(), frame:GetTop()
  if x and y then c.ui = c.ui or {}; c.ui.x = x; c.ui.y = y end
end

local function restorePos()
  local c = db()
  frame:ClearAllPoints()
  if c and c.ui and c.ui.x and c.ui.y then frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", c.ui.x, c.ui.y)
  else frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -104) end -- where the AH opens
  frame:SetScale(EGM.Util.getScale())
end

local function build(i)
  local d = defs[i]
  if not d or d.built then return end
  d.frame = d.frame or CreateFrame("Frame", "EGMFrameTab" .. i .. "Content", frame)
  d.frame:SetAllPoints(frame)
  d.frame:SetFrameLevel(frame:GetFrameLevel() + 2)   -- above the skin's panels
  d.frame:Hide()
  d.built = true
  if d.build then d.build(d.frame) end
  if UI.K and UI.K.skinTree then UI.K.skinTree(d.frame) end
end

local function selectTab(i)
  active = i
  PanelTemplates_SetTab(frame, i)
  setExtra(extras[i] or 0)
  setArt((defs[i] and defs[i].art) or DEFAULT_ART[i])
  skinPanels((defs[i] and defs[i].art) or DEFAULT_ART[i])
  skinTabs()
  if UI._updateTabs then UI._updateTabs() end   -- the Browse tab glows only while another tab is open
  for k = 1, NUM_TABS do
    local d = defs[k]
    if d and d.frame then if k == i then d.frame:Show() else d.frame:Hide() end end
  end
  build(i)
  if defs[i] and defs[i].frame then defs[i].frame:Show() end
  if defs[i] and defs[i].refresh then defs[i].refresh() end
  local c = db(); if c then c.ui = c.ui or {}; c.ui.tab = i end
end

-- counters on the tabs: offers to answer, purchases to deliver, crafting to do
local tabText = {}
local function updateTabs()
  if not tabs then return end
  local todo = EGM.Orders and EGM.Orders.todo and EGM.Orders.todo() or {}
  for i = 1, NUM_TABS do
    local n = TAB_TODO[i] and todo[TAB_TODO[i]] or 0
    local text = TAB_NAMES[i] .. (n > 0 and (" |cff20ff20(" .. n .. ")|r") or "")
    if i == 1 and UI.Browse and UI.Browse.alerts then   -- Browse: new on the market (pulse), the guild bank buying (steady)
      local a = UI.Browse.alerts()
      if a.new > 0 then text = text .. " |cff20ff20+" .. a.new .. "|r" end
      if UI.K and UI.K.glow then UI.K.glow(tabs[i], (a.new > 0 and active ~= 1 and "pulse") or (a.bank > 0 and active ~= 1 and "steady") or nil, 8) end
    end
    if tabText[i] ~= text then
      tabText[i] = text
      tabs[i]:SetText(text)
      if PanelTemplates_TabResize then PanelTemplates_TabResize(0, tabs[i]) end
    end
    if UI.tabAllowed(i) then tabs[i]:Show() else tabs[i]:Hide() end
  end
end
function UI.tabText(i) return tabText[i] end
UI._updateTabs = updateTabs
-- tab 8 (Guild Bank) only for guild rank 0 and 1 (EGM.UI.BankAdmin.allowed)
function UI.tabAllowed(i)
  if i ~= 8 then return true end
  return UI.BankAdmin and UI.BankAdmin.allowed and UI.BankAdmin.allowed() or false
end

local function create()
  if frame then return frame end
  frame = CreateFrame("Frame", "EGMFrame", UIParent)
  frame:SetWidth(W); frame:SetHeight(H)
  frame:SetToplevel(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function() this:StartMoving() end)
  frame:SetScript("OnDragStop", function() this:StopMovingOrSizing(); savePos() end)
  frame:SetScript("OnShow", function() if PlaySound then PlaySound("AuctionWindowOpen") end end)
  frame:SetScript("OnHide", function() if UI.Block then UI.Block.hide() end if PlaySound then PlaySound("AuctionWindowClose") end end)

  portrait = frame:CreateTexture("EGMFramePortrait", "BACKGROUND")
  portrait:SetWidth(58); portrait:SetHeight(58)
  portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -8)
  if SetPortraitTexture then SetPortraitTexture(portrait, "player") end

  tiles = {}
  for i = 1, table.getn(TILES) do
    local t = TILES[i]
    local tex = frame:CreateTexture("EGMFrame" .. t[1], "BORDER")
    tex:SetWidth(t[2]); tex:SetHeight(t[3])
    tex:SetPoint("TOPLEFT", frame, "TOPLEFT", t[4], t[5])
    tiles[i] = tex
  end
  mids = {}
  for i = 1, 3 do
    local t = TILES[i]
    local m = frame:CreateTexture("EGMFrameMid" .. t[1], "BORDER")
    m:SetWidth(t[2]); m:SetPoint("TOPLEFT", frame, "TOPLEFT", t[4], -256)
    m:Hide()
    mids[i] = m
  end

  title = frame:CreateFontString("EGMFrameTitle", "ARTWORK", "GameFontNormal")
  title:SetPoint("TOP", frame, "TOP", 0, -18)
  title:SetText("|cffd94f2bError|rGuildMarket")

  local close
  local K = UI.K
  if K and K.Skin then
    local M = K.Skin.M
    portrait:Hide()
    -- the window: its frame, the title strip, the emblem over the top-left corner
    local win = CreateFrame("Frame", nil, frame)
    win:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    win:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 8)
    win:SetFrameLevel(frame:GetFrameLevel())
    K.Skin.nine(win, "window", "BACKGROUND", 12)
    local strip = win:CreateTexture(nil, "BORDER")
    strip:SetTexture(M .. "title"); strip:SetTexCoord(0, 1, 0, 0.9)
    strip:SetPoint("TOPLEFT", win, "TOPLEFT", 52, -4); strip:SetPoint("TOPRIGHT", win, "TOPRIGHT", -36, -4)
    strip:SetHeight(24)
    local logoF = CreateFrame("Frame", "EGMFrameLogo", frame)
    logoF:SetWidth(78); logoF:SetHeight(78)
    logoF:SetPoint("TOPLEFT", frame, "TOPLEFT", -16, 16)
    logoF:SetFrameLevel(frame:GetFrameLevel() + 12)
    local logo = logoF:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(K.Skin.LOGO); logo:SetAllPoints(logoF)
    -- "EGM - Error Guild Market v0.3.1" on the left, "Error Guild Market" in the middle, as in the pictures
    title:ClearAllPoints()
    title:SetPoint("LEFT", win, "TOPLEFT", 64, -16)
    -- (16 Dec 2026) out of date: the version shows red with the new number, so the window itself says it
    local function titleText()
      local u = EGM.Comm and EGM.Comm.update_available
      return "|cffefe0c0EGM|r |cffefe0c0-|r |cffd9806aError Guild Market|r  " .. (u
        and ("|cffff4040v" .. (EGM.VERSION or "") .. " (" .. u.version .. " is out!)|r")
        or ("|cff8c8780v" .. (EGM.VERSION or "") .. "|r"))
    end
    title:SetText(titleText())
    EGM.On("UPDATE", function() if title then title:SetText(titleText()) end end)
    local mid = frame:CreateFontString("EGMFrameTitleMid", "ARTWORK", "GameFontNormal")
    mid:SetPoint("CENTER", win, "TOP", 40, -16)
    mid:SetText("|cffe8c8a0Error Guild Market|r")
    -- the red X
    close = CreateFrame("Button", "EGMFrameCloseButton", frame)
    close:SetWidth(30); close:SetHeight(30)
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -3, -4)
    close:SetFrameLevel(frame:GetFrameLevel() + 12)
    close:SetNormalTexture(M .. "close")
    close:SetPushedTexture(M .. "close")
    close:GetPushedTexture():SetVertexColor(0.75, 0.75, 0.75)
    close:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    close:GetHighlightTexture():SetVertexColor(1, 0.85, 0.6, 0.12)
    close:GetHighlightTexture():ClearAllPoints()
    close:GetHighlightTexture():SetPoint("TOPLEFT", close, "TOPLEFT", 6, -6)
    close:GetHighlightTexture():SetPoint("BOTTOMRIGHT", close, "BOTTOMRIGHT", -6, 6)
    close:SetScript("OnClick", function() frame:Hide() end)
  else
    close = CreateFrame("Button", "EGMFrameCloseButton", frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 3, -8)
  end

  tabs = {}
  for i = 1, NUM_TABS do
    local b = CreateFrame("Button", "EGMFrameTab" .. i, frame, "CharacterFrameTabButtonTemplate")
    b:SetID(i)
    b:SetText(TAB_NAMES[i])
    tabText[i] = TAB_NAMES[i]
    if i == 1 then b:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 15, 11)
    else b:SetPoint("TOPLEFT", tabs[i - 1], "TOPRIGHT", -8, 0) end
    b:SetScript("OnClick", function() selectTab(this:GetID()); if PlaySound then PlaySound("igCharacterInfoTab") end end)
    if PanelTemplates_TabResize then PanelTemplates_TabResize(0, b) end
    tabs[i] = b
  end
  PanelTemplates_SetNumTabs(frame, NUM_TABS)

  -- sync state in the empty bottom-left box: how fresh the order data is, last sync, whether something may be missing
  local sync = CreateFrame("Frame", "EGMFrameSync", frame)
  sync:SetWidth(150); sync:SetHeight(16)
  sync:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 22, 19)
  sync:EnableMouse(true)
  local stext = sync:CreateFontString("EGMFrameSyncText", "ARTWORK", "GameFontHighlightSmall")
  stext:SetAllPoints(sync); stext:SetJustifyH("LEFT")
  local dot
  if UI.K and UI.K.Skin then   -- the pictures' green light in front of "In sync"
    sync:SetWidth(170)
    dot = sync:CreateTexture(nil, "ARTWORK")
    dot:SetTexture(UI.K.Skin.M .. "dot"); dot:SetWidth(14); dot:SetHeight(14)
    dot:SetPoint("LEFT", sync, "LEFT", 0, 0)
    stext:ClearAllPoints(); stext:SetPoint("TOPLEFT", sync, "TOPLEFT", 17, 0); stext:SetPoint("BOTTOMRIGHT", sync, "BOTTOMRIGHT", 0, 0)
  end
  local acc = 1
  sync:SetScript("OnUpdate", function()   -- runs only while the window is open; repaints once per second, not per frame
    acc = acc + (arg1 or 0)
    if acc < 1 or not (EGM.Comm and EGM.Comm.syncStatus) then return end
    acc = 0
    local st = EGM.Comm.syncStatus()
    if dot then if st.state == "synced" then dot:Show() else dot:Hide() end end
    stext:SetText(EGM.Comm.syncLine(st, time()))
  end)
  sync:SetScript("OnEnter", function()
    if not (EGM.Comm and EGM.Comm.syncTip) then return end
    local lines = EGM.Comm.syncTip(EGM.Comm.syncStatus(), time())
    GameTooltip:SetOwner(this, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(lines[1], 1, 0.82, 0)
    for i = 2, table.getn(lines) do GameTooltip:AddLine(lines[i], 1, 1, 1, 1) end
    GameTooltip:Show()
  end)
  sync:SetScript("OnLeave", function() GameTooltip:Hide() end)

  tinsert(UISpecialFrames, "EGMFrame")
  restorePos()
  setArt("Browse")
  frame:Hide()
  return frame
end

-- public API ------------------------------------------------------------------------------------------
-- art: "Browse" | "Bid" | "Auction" (the AH texture set the tab is laid out on); default per index
function UI.registerTab(index, buildFn, refreshFn, art)
  if type(index) ~= "number" or index < 1 or index > NUM_TABS then return end
  local old = defs[index]
  defs[index] = { build = buildFn, refresh = refreshFn, art = art or DEFAULT_ART[index], built = false, frame = old and old.frame }
  if frame and frame:IsShown() and active == index then selectTab(index) end
end

-- fromMailbox: opened by clicking the mailbox; such a window closes again with the mailbox (UI.closeFromMailbox)
local openedByMailbox = false
function UI.show(i, fromMailbox)
  create()
  if not frame:IsShown() then openedByMailbox = fromMailbox and true or false end
  local c = db()
  if c and c.ui and c.ui.tab and c.ui.tabRev ~= 2 then c.ui.tab = OLD_TAB[c.ui.tab] or 1 end
  if c then c.ui = c.ui or {}; c.ui.tabRev = 2 end
  i = tonumber(i) or (c and c.ui and c.ui.tab) or active or 1
  if i < 1 or i > NUM_TABS or not UI.tabAllowed(i) then i = 1 end
  frame:Show()
  updateTabs()
  selectTab(i)
end

function UI.hide() if frame then frame:Hide() end end
-- the mailbox closed (walked away or closed it): close the window only if the mailbox opened it
function UI.closeFromMailbox()
  if openedByMailbox and frame and frame:IsShown() then frame:Hide() end
  openedByMailbox = false
end
function UI.toggle() if frame and frame:IsShown() then frame:Hide() else UI.show() end end
-- puts the main window back to its default place and the scale to 1.0 (forgets the saved position)
function UI.resetWindow()
  local c = db()
  if c and c.ui then c.ui.x = nil; c.ui.y = nil; c.ui.scale = nil end
  if frame then restorePos() end
  if EGM.Options and EGM.Options.applyScale then EGM.Options.applyScale() end
  if UI.Edit then UI.Edit.applyScale() end
  if UI.Block then UI.Block.applyScale() end
end
function UI.isShown() return frame and frame:IsShown() end
function UI.active() return active end
-- save the scale and apply it live; the window keeps its top-left corner on screen
function UI.setScale(s)
  s = EGM.Util.saveScale(s)
  if frame then
    local old = frame:GetScale() or 1
    local x, y = frame:GetLeft(), frame:GetTop()
    frame:SetScale(s)
    if x and y and old > 0 then
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x * old / s, y * old / s)
      savePos()
    end
  end
  if EGM.Options and EGM.Options.applyScale then EGM.Options.applyScale() end
  if UI.Edit then UI.Edit.applyScale() end
  if UI.Block then UI.Block.applyScale() end
  return s
end

local function refresh()
  if frame and frame:IsShown() then updateTabs() end
  if frame and frame:IsShown() and defs[active] and defs[active].refresh then defs[active].refresh() end
end
-- a sync brings hundreds of events a second: the window repaints once per burst (0.1 s after it starts), not per event
local refreshSoon = EGM.Soon and EGM.Soon(refresh, 0.1) or refresh
EGM.On("STATE", refreshSoon); EGM.On("ROSTER", refreshSoon); EGM.On("BAGS", refreshSoon); EGM.On("INBOX", refreshSoon); EGM.On("SEND", refreshSoon)
EGM.On("MAIL_SHOW", refreshSoon); EGM.On("MAIL_CLOSED", refreshSoon)
EGM.On("ALERTS", function() if frame and frame:IsShown() then updateTabs() end end)   -- the Browse tab's glow only

-- tabs that loaded before this file
if EGM.PendingTabs then
  for _, p in ipairs(EGM.PendingTabs) do UI.registerTab(p.index, p.build, p.refresh, p.art) end
  EGM.PendingTabs = {}
end
