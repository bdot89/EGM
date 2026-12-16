-- EGM mail: bag counts. Only unlocked stacks in bags 0-4 count as mailable.
EGM = EGM or {}
EGM.Bags = EGM.Bags or {}
local B = EGM.Bags

local function idFromLink(link)
  if not link then return nil end
  if EGM.Util and EGM.Util.itemIdFromLink then
    local id = EGM.Util.itemIdFromLink(link)
    return tonumber(id)
  end
  local _, _, id = string.find(link, "item:(%d+)")
  return id and tonumber(id) or nil
end

-- Speed (0.3.2): which item lies in which slot of bags 0-4, read once per frame instead of once per item asked about (Browse
-- asks for every order's item on every repaint: ~100 slots x 200 items of link reads and parses). Only the slot -> item map
-- is kept, and only for the frame it was read in (or until a BAG_UPDATE): counts, locks and soulbound are still read live
-- from the matching slots, so every answer is the same as a fresh walk.
local idx, idxAt = nil, nil
local function slotsOf(item)
  local now = GetTime and GetTime() or 0
  if not idx or idxAt ~= now then
    idx, idxAt = {}, now
    for bag = 0, 4 do
      local n = GetContainerNumSlots(bag) or 0
      for slot = 1, n do
        local id = idFromLink(GetContainerItemLink(bag, slot))
        if id then
          local l = idx[id]
          if not l then l = {}; idx[id] = l end
          table.insert(l, bag * 100 + slot)
        end
      end
    end
  end
  return idx[item]
end
function B.forgetSlots() idx = nil end
-- a soulbound stack can never be mailed (ERR_MAIL_BOUND_ITEM). Only equippable items get bound in bags (equipped once, or a
-- bind-on-pickup copy), so only those are read from a hidden tooltip; trade goods never are.
local scan
function B.isBound(bag, slot)
  local link = GetContainerItemLink(bag, slot)
  local id = link and idFromLink(link)
  if not id or not GetItemInfo then return false end
  local _, _, _, _, _, _, _, equipLoc = GetItemInfo(id)
  if not equipLoc or equipLoc == "" then return false end
  if not scan then
    scan = CreateFrame("GameTooltip", "EGMBindScanTip", nil, "GameTooltipTemplate")
    scan:SetOwner(WorldFrame, "ANCHOR_NONE")
  end
  scan:ClearLines()
  scan:SetBagItem(bag, slot)
  for i = 2, 4 do
    local fs = getglobal("EGMBindScanTipTextLeft" .. i)
    local t = fs and fs:GetText()
    if t and (t == ITEM_SOULBOUND or t == "Soulbound") then return true end
  end
  return false
end

-- array of {bag, slot, count} for item id (unlocked, mailable slots only); second value = soulbound stacks skipped
function B.stacks(item)
  local out, bound = {}, 0
  item = tonumber(item)
  if not item then return out, 0 end
  local l = slotsOf(item)
  if not l then return out, 0 end
  local info = EGM.Util.real("GetContainerItemInfo")
  for i = 1, table.getn(l) do
    local bag, slot = math.floor(l[i] / 100), math.mod(l[i], 100)
    local _, count, locked = info(bag, slot)
    if count and not locked then
      if B.isBound(bag, slot) then bound = bound + 1
      else table.insert(out, { bag = bag, slot = slot, count = count }) end
    end
  end
  return out, bound
end

function B.count(item)
  local s = B.stacks(item)
  local total = 0
  for i = 1, table.getn(s) do total = total + s[i].count end
  return total
end

-- first empty slot -> bag, slot (or nil)
function B.freeSlot()
  for bag = 0, 4 do
    local n = GetContainerNumSlots(bag) or 0
    for slot = 1, n do
      if not GetContainerItemLink(bag, slot) then return bag, slot end
    end
  end
  return nil
end

-- every unit in bags 0-4, soulbound and locked ones too: what the char owns (supplies, notices)
function B.countAll(item)
  item = tonumber(item)
  if not item then return 0 end
  local total = 0
  local l = slotsOf(item)
  if not l then return 0 end
  local info = EGM.Util.real("GetContainerItemInfo")
  for i = 1, table.getn(l) do
    local _, count = info(math.floor(l[i] / 100), math.mod(l[i], 100))
    total = total + (count or 0)
  end
  return total
end

-- bank: counted while the bank is open (bank slots -1 and bank bags 5-10), kept per char. bankCount -> units, time of the count
local bankOpen = false
function B.scanBank()
  local items = {}
  local bags = { -1, 5, 6, 7, 8, 9, 10 }
  for i = 1, table.getn(bags) do
    local n = GetContainerNumSlots(bags[i]) or 0
    for slot = 1, n do
      local id = idFromLink(GetContainerItemLink(bags[i], slot))
      if id then
        local _, count = EGM.Util.real("GetContainerItemInfo")(bags[i], slot)
        items[id] = (items[id] or 0) + (count or 0)
      end
    end
  end
  local c = EGM.DB and EGM.DB.char
  if c then c.bank = { items = items, at = time() } end
end
function B.bankCount(item)
  local c = EGM.DB and EGM.DB.char
  local b = c and c.bank
  if not b or not b.items then return 0, nil end
  return b.items[tonumber(item) or 0] or 0, b.at
end

if CreateFrame then
  local f = CreateFrame("Frame", "EGMBagsFrame")
  f:RegisterEvent("BAG_UPDATE")
  f:RegisterEvent("BANKFRAME_OPENED")
  f:RegisterEvent("BANKFRAME_CLOSED")
  f:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
  -- one loot / bag move fires BAG_UPDATE for every bag it touches: count the bank and tell the listeners once per burst
  local rescan = EGM.Soon(function() if bankOpen then pcall(B.scanBank) end end) -- next frame: before the bank can close
  local bagsChanged = EGM.Soon(function() if EGM.Fire then EGM.Fire("BAGS") end end, 0.1)
  f:SetScript("OnEvent", function()
    if event == "BANKFRAME_OPENED" then bankOpen = true; pcall(B.scanBank); return end
    if event == "BANKFRAME_CLOSED" then bankOpen = false; return end
    if bankOpen then rescan() end
    if event == "BAG_UPDATE" then B.forgetSlots(); bagsChanged() end
  end)
end
