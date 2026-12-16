-- EGM core: supply kits. A kit is a named list of items with the amount you want to carry (e.g. "Raid": 10x Major Mana
-- Potion, 10x Major Healing Potion). Restock places guild buy orders for what is missing: wanted - in bags (- in the bank
-- when the kit counts it) - already ordered. Kits are saved per realm for the whole account (every char can use them).
EGM = EGM or {}
local K = {}
EGM.Kits = K

K.MAX_ITEMS, K.MAX_NAME = 30, 32

local function db()
  local r = EGM.DB and EGM.DB.realm
  if not r then return {} end
  r.kits = r.kits or {}
  return r.kits
end

local function trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end

-- array of kits sorted by name
function K.list()
  local out = {}
  for _, k in pairs(db()) do table.insert(out, k) end
  table.sort(out, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
  return out
end
function K.get(name) return db()[trim(name)] end

-- kit = {name, hours (24|48|168), bank (true = count the bank too), items = {{item, name, tex, qty, price (copper or nil)}}}
-- oldName: the name it was saved under before (rename). Returns the stored kit or nil, err.
function K.save(kit, oldName)
  if type(kit) ~= "table" then return nil, "No kit." end
  local name = trim(kit.name)
  if name == "" then return nil, "Give the kit a name." end
  if string.len(name) > K.MAX_NAME then return nil, "The name is too long (at most " .. K.MAX_NAME .. " characters)." end
  local hours = tonumber(kit.hours) or 48
  if hours ~= 24 and hours ~= 48 and hours ~= 168 then return nil, "Duration must be 24 hours, 48 hours or 7 days." end
  local items, seen = {}, {}
  local src = kit.items or {}
  for i = 1, table.getn(src) do
    local e = src[i]
    local id = tonumber(e.item)
    local qty = EGM.Util.validAmounts(e.qty, 0)
    if not id then return nil, "Item " .. i .. " has no item." end
    if not qty or qty > 10000 then return nil, (e.name or ("Item " .. id)) .. ": amount must be a whole number from 1 to 10000." end
    if seen[id] then return nil, (e.name or ("Item " .. id)) .. " is in the kit twice." end
    local price = tonumber(e.price)
    if price ~= nil and not (EGM.Util.finite(price) and price >= 1) then price = nil end
    seen[id] = true
    local info = EGM.Util.itemInfo(id)
    table.insert(items, { item = id, name = e.name or (info and info.name) or ("Item " .. id), tex = e.tex or (info and info.tex),
      qty = qty, price = price and math.floor(price) or nil })
  end
  if table.getn(items) > K.MAX_ITEMS then return nil, "A kit holds at most " .. K.MAX_ITEMS .. " items." end
  local all = db()
  oldName = oldName and trim(oldName)
  if all[name] and name ~= oldName then return nil, "A kit named " .. name .. " already exists." end
  if oldName and oldName ~= name then all[oldName] = nil end
  local k = { name = name, hours = hours, bank = kit.bank and true or false, items = items }
  all[name] = k
  if EGM.Fire then EGM.Fire("KITS") end
  return k
end

function K.delete(name)
  local all = db()
  name = trim(name)
  if not all[name] then return nil, "Unknown kit." end
  all[name] = nil
  if EGM.Fire then EGM.Fire("KITS") end
  return true
end

-- unit price for a kit item: the kit's own, else your last price for the item, else the AH price (aux)
function K.priceFor(e)
  if e.price then return e.price, "kit" end
  local last = EGM.Orders.lastFor(e.item)
  if last then return last, "last" end
  local ah = EGM.Util.ahLookup and EGM.Util.ahLookup(e.item)
  if ah and ah.price then return math.max(1, math.floor(ah.price + 0.5)), "ah" end
  return nil, nil
end

-- units of item this char already ordered and still gets (own orders: open + on the way and still payable)
-- all items at once: item -> units (0.3.2 speed: a kit asked once per item, each a walk over all orders)
function K.orderedAll()
  local me, out = EGM.Util.player(), {}
  local list = EGM.Orders.list()
  for i = 1, table.getn(list) do
    local o = list[i]
    -- deliveries already on their way count even when their order expired or was cancelled: those mails stay valid
    if o.buyer == me and not o.suspect then out[o.item] = (out[o.item] or 0) + o.open + EGM.Orders.due(o) end
  end
  return out
end
function K.ordered(item) return K.orderedAll()[item] or 0 end

-- what Restock would order. rows {item, name, tex, want, bags, bank, ordered, need, price, src, cost}; total = cost of all
-- rows with a price; missing = rows that need something but have no price
function K.plan(kit)
  if type(kit) == "string" then kit = K.get(kit) end
  if not kit then return nil, "Unknown kit." end
  local rows, total, missing = {}, 0, 0
  local orderedBy = K.orderedAll()
  for i = 1, table.getn(kit.items) do
    local e = kit.items[i]
    local bags = EGM.Bags and EGM.Bags.countAll and EGM.Bags.countAll(e.item) or 0
    local bank = 0
    if kit.bank and EGM.Bags and EGM.Bags.bankCount then bank = EGM.Bags.bankCount(e.item) end
    local ordered = orderedBy[e.item] or 0
    local need = math.max(0, e.qty - bags - bank - ordered)
    local price, src = K.priceFor(e)
    local r = { item = e.item, name = e.name, tex = e.tex, want = e.qty, bags = bags, bank = bank, ordered = ordered, need = need,
      price = price, src = src }
    if need > 0 then
      if price then r.cost = EGM.Util.stackCOD(need, price); total = total + (r.cost or 0) else missing = missing + 1 end
    end
    table.insert(rows, r)
  end
  return { rows = rows, total = total, missing = missing, hours = kit.hours }
end

-- place the orders. All or nothing on the budget: nothing is ordered when the total does not fit.
-- Returns {created = n, skipped = {names without price}, failed = {"name: why"}} or nil, err
function K.restock(kit)
  if type(kit) == "string" then kit = K.get(kit) end
  if not kit then return nil, "Unknown kit." end
  if not EGM.DB.hasGuild() then return nil, EGM.NO_GUILD end
  local why = EGM.Budget.blocked()
  if why then return nil, why end
  local p = K.plan(kit)
  local todo = 0
  for i = 1, table.getn(p.rows) do if p.rows[i].need > 0 and p.rows[i].price then todo = todo + 1 end end
  if todo == 0 then
    if p.missing > 0 then return nil, "Set a price for the missing items first." end
    return nil, "Nothing is missing."
  end
  if p.total > EGM.Budget.available() then
    return nil, "Not enough free budget: the orders cost " .. EGM.Util.moneyPlain(p.total) .. ", " .. EGM.Util.moneyPlain(EGM.Budget.available()) .. " left."
  end
  local res = { created = 0, skipped = {}, failed = {}, oids = {} }
  for i = 1, table.getn(p.rows) do
    local r = p.rows[i]
    if r.need > 0 then
      if not r.price then
        table.insert(res.skipped, r.name)
      else
        local info = EGM.Util.itemInfo(r.item)
        local oid, err = EGM.Orders.create(r.item, r.name, r.tex or (info and info.tex), info and info.stack, r.price, r.need, kit.hours)
        if oid then res.created = res.created + 1; table.insert(res.oids, oid) else table.insert(res.failed, r.name .. ": " .. tostring(err)) end
      end
    end
  end
  return res
end
