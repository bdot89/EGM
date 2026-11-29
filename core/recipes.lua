-- EGM core: what this char can craft, read from its own profession window (TradeSkill API, 1.12). Used to show crafting
-- orders you can make and to put the materials per craft into a crafting offer. Enchanting (Craft API) makes no items: skipped.
EGM = EGM or {}
local R = {}
EGM.Recipes = R

local function store()
  local c = EGM.DB and EGM.DB.char
  if not c then return {} end
  c.recipes = c.recipes or {}
  return c.recipes
end

local function idOf(link)
  if not link then return nil end
  local _, _, id = string.find(link, "item:(%d+)")
  return tonumber(id)
end

-- reagents of trade skill i as "id:n,id:n" (at most 8), or nil when one of them is not readable yet
function R.matsOf(i)
  local n = GetTradeSkillNumReagents and GetTradeSkillNumReagents(i) or 0
  if n < 1 or n > 8 then return nil end
  local parts = {}
  for r = 1, n do
    local _, _, count = GetTradeSkillReagentInfo(i, r)
    local id = idOf(GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, r))
    count = tonumber(count)
    if not id or not count or count < 1 then return nil end
    table.insert(parts, id .. ":" .. count)
  end
  return table.concat(parts, ",")
end

-- read every recipe of the open profession window; returns how many were stored
function R.scan()
  if not GetNumTradeSkills then return 0 end
  local n = GetNumTradeSkills() or 0
  local prof = GetTradeSkillLine and GetTradeSkillLine() or nil
  local db, stored = store(), 0
  for i = 1, n do
    local name, kind = GetTradeSkillInfo(i)
    if name and kind ~= "header" then
      local id = idOf(GetTradeSkillItemLink and GetTradeSkillItemLink(i))
      local mats = R.matsOf(i)
      if id and mats then
        local made = GetTradeSkillNumMade and GetTradeSkillNumMade(i)
        made = tonumber(made) or 1
        if made < 1 then made = 1 end
        db[id] = { made = math.floor(made), mats = mats, prof = prof, at = EGM.Util.now() }
        stored = stored + 1
      end
    end
  end
  if stored > 0 and EGM.Fire then EGM.Fire("RECIPES") end
  return stored
end

-- {made, mats, prof, at} when this char knows how to make item, else nil
function R.get(item)
  item = tonumber(item)
  if not item then return nil end
  return store()[item]
end
function R.canCraft(item) return R.get(item) ~= nil end

if CreateFrame then
  local dirty, acc = false, 0
  local f = CreateFrame("Frame", "EGMRecipesFrame")
  f:RegisterEvent("TRADE_SKILL_SHOW")
  f:RegisterEvent("TRADE_SKILL_UPDATE")
  f:SetScript("OnEvent", function() dirty = true; acc = 0 end)
  -- the reagent links fill in over a few frames: scan once, half a second after the last update
  f:SetScript("OnUpdate", function()
    if not dirty then return end
    acc = acc + (arg1 or 0)
    if acc < 0.5 then return end
    dirty = false
    pcall(R.scan)
  end)
end
