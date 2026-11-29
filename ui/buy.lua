-- EGM tab 2: Buy. Left the order form, right your orders with their offers (ui/orderpane.lua). Auction art.
EGM = EGM or {}
EGM.UI = EGM.UI or {}
local K = EGM.UI.K
local T = {}
EGM.UI.Buy = T
local form, pane

function T.build(parent)
  K.hooks()
  form = K.form({ name = "EGMBuy", parent = parent, caption = "Buy", itemLabel = "Item", button = "Create Order", blocks = true, hours = 24,
    tip = { title = "Create Order", help = "Your guild sees the order in Browse. Several members may deliver parts of it by C.O.D.; you pay each mail when you take it. Keep some space in your mailbox." },
    stats = function(item, add) EGM.UI.statLines("buy", item, add) end,
    onSearch = function() if pane then pane.list.top(); pane.refresh() end end,
    onNote = function() if pane then pane.refresh() end end,
    onPick = function(f, id)
      local p, q = EGM.Orders.lastFor(id)
      f.money.set(p or 0) -- never the previous item's price
      f.qty:SetText(q or 1)
    end,
    bottom = function() return "Budget: " .. EGM.Util.money(math.max(0, EGM.Budget.available())) end,
    why = function(f)
      local v = f.values()
      local why = EGM.Budget.blocked()
      if why then return why end
      local total, avail = v.qty * v.price, EGM.Budget.available()
      if total > avail then return "Not enough free budget: " .. EGM.Util.moneyPlain(math.max(0, avail)) .. " left after your open orders." end
      return nil
    end,
    ask = function(v)
      return "Order " .. v.qty .. "x " .. (v.name or "?") .. " at " .. EGM.Util.moneyPlain(v.price) .. " each = " .. EGM.Util.moneyPlain(v.qty * v.price) .. ", for " ..
        (v.hours == 168 and "7 days" or (v.hours or "?") .. " hours") .. "?\n\nGuild members deliver by C.O.D.; you pay each mail when you take it."
    end,
    submit = function(f, v)
      local oid, err = EGM.Orders.create(v.item, v.name, v.tex, v.stack, v.price, v.qty, v.hours)
      if oid then
        pane.selected = oid
        f.note("Order " .. K.short(oid) .. " created: " .. v.qty .. "x " .. (v.name or "?") .. " at " .. EGM.Util.moneyPlain(v.price) .. ".")
      end
      return oid, err
    end })
  pane = EGM.UI.orderPane({ name = "EGMBuyOrders", parent = parent, form = form, offerWord = "offer", stats = "buy",
    filter = function(o) return not o.craft end, empty = "You have no orders yet. Pick an item on the left, set price and quantity, and create one." })
  parent:SetScript("OnHide", function() EGM.UI.Edit.hide() end)
  T.form, T.pane = form, pane
  form.update()
  pane.refresh()
end

function T.refresh()
  if not pane then return end
  form.update()
  pane.refresh()
end

EGM.UI.registerTab(2, T.build, T.refresh, "Auction")
