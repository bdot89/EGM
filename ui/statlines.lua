-- EGM guild market numbers for tooltips, where they help to decide: buying (what it cost, how long it takes), selling (what is
-- wanted), browsing (against the AH), crafting (what crafters got). Source: EGM.StatCalc.item, nothing is computed here.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local function mp(c) return EGM.Util.moneyPlain(math.floor((tonumber(c) or 0) + 0.5)) end
local function span(s)
  s = math.max(0, math.floor(tonumber(s) or 0))
  if s >= 48 * 3600 then return string.format("%.1f days", s / 86400) end
  if s >= 3600 then return string.format("%.1f h", s / 3600) end
  return math.max(1, math.floor(s / 60)) .. " min"
end
EGM.UI.spanText = span

-- kind: "buy" | "sell" | "browse" | "craft"; add(left, right) adds a line; e = the Browse entry (browse only)
function EGM.UI.statLines(kind, item, add, e)
  local c = EGM.StatCalc and EGM.StatCalc.item and EGM.StatCalc.item(item) or nil
  local ah = EGM.Util.ahLookup(item)
  local n = 0
  local function line(a, b) n = n + 1; add(a, b) end
  if c and kind ~= "craft" and c.lastPrice then
    line("Last guild price", mp(c.lastPrice) .. (c.lastAt and (" (" .. EGM.Util.ahAgeText(EGM.Util.now() - c.lastAt) .. " ago)") or ""))
  end
  if c and kind ~= "craft" and c.minPrice and c.maxPrice and (c.n or 0) >= 3 then line("Paid so far (" .. c.n .. " deliveries)", mp(c.minPrice) .. " to " .. mp(c.maxPrice)) end
  if ah and kind ~= "craft" then
    line("Auction House" .. (ah.kind == "last" and (" (" .. EGM.Util.ahAgeText(ah.age) .. " old)") or ah.kind == "guild" and " (guild median)" or ""), mp(ah.price))
    if kind == "browse" and e and e.price and e.price > 0 and ah.price > 0 and not e.mats then
      local d = math.floor((e.price - ah.price) * 100 / ah.price + (e.price >= ah.price and 0.5 or -0.5))
      line("This price against the AH", (d > 0 and "+" or "") .. d .. "%")
    end
  end
  if c and kind == "buy" then
    if c.waitMedian and (c.waitN or 0) >= 3 then line("Usual wait for the first delivery", span(c.waitMedian)) end
    if c.fulfilled and (c.fulfilledN or 0) >= 3 then line("Ordered amount delivered", math.floor(c.fulfilled * 100 + 0.5) .. "% (" .. c.fulfilledN .. " orders)") end
    if (c.offeredOpen or 0) > 0 then line("For sale in the guild now", c.offeredOpen) end
  elseif c and kind == "sell" then
    if (c.demandOpen or 0) > 0 then line("Wanted in the guild now", c.demandOpen) end
    if (c.paidQty or 0) > 0 then line("Sold in the guild so far", c.paidQty) end
  elseif kind == "craft" then
    if c and c.lastFee then line("Last crafting fee" .. ((c.feeN or 0) > 1 and (" (" .. c.feeN .. " jobs)") or ""), mp(c.lastFee)) end
    local r = EGM.Recipes and EGM.Recipes.get and EGM.Recipes.get(item)
    local per = r and EGM.Journal.parseMats(r.mats)
    if per then
      local sum, known = 0, 0
      for i = 1, table.getn(per) do
        local p = EGM.Util.ahLookup(per[i].item)
        if p then sum = sum + p.price * per[i].count; known = known + 1 end
      end
      if known > 0 then line("Materials per craft at the AH" .. (known < table.getn(per) and (" (" .. known .. " of " .. table.getn(per) .. " priced)") or ""), mp(sum)) end
    end
    if ah then line("Finished item at the AH", mp(ah.price)) end
  end
  if n == 0 then add("No trades of this item yet.") end
end
