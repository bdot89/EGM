# ErrorGuildMarket

> **Credits:** ErrorGuildMarket was originally made by **ShempError**. This is a fork; the guild bank features (0.3.0 on) are by **bdot89**.

Commands use the short form: `/egm`. The addon folder stays `EGM`, so updates keep your saved data.

A market for your guild - buy, sell and craft with C.O.D. delivery - for **TurtleWoW / OctoWoW (WoW 1.12.1, Vanilla)**.

A guild member posts what they want to buy and at which price; other members deliver it by mail as a
C.O.D. and get paid on pickup. ErrorGuildMarket keeps the orders in sync between guildmates, sends the mails for
you, and checks every incoming C.O.D. against the order before you pay. It takes no cut and no deposit. Standalone, no dependencies.

### [Read the guide](GUIDE.md) · [FAQ and common traps](GUIDE.md#faq-and-common-traps)

Every tab and every workflow step by step, with pictures.

<a href="screenshots/overview-0.2.0.png"><img src="screenshots/overview-0.2.0.png" alt="ErrorGuildMarket at a glance: what you can do, compared with the Auction House, and a trade in four steps" width="100%"></a>

> **Early test version.** ErrorGuildMarket is new, so use it at your own risk. It only works between members of the same
> guild, and every trade is a normal C.O.D. mail that you can see in your mailbox. If something does not work as
> intended, your guild mates can send the gold or items back - that is what the guild is for. Feedback is welcome.

## What's new in 0.4.2 · 2027-01-01: guild bank error fixed

- **Fixed: "bank.lua:18: attempt to perform arithmetic on field 'huge'".** Guild bank discounts used a value the 1.12 client does not have, so players without another addon that adds it got this error and no bank prices. Since 0.3.0.

## What's new in 0.4.1 · 2027-01-01: guild bank alerts

- **Guild bank alerts.** Every 45 minutes a `[Guild Bank]` line in your own chat window: what the bank buys and sells, what guildmates want, orders ending within a day, and how-to tips. Turn them off under Options > Chat Notices or with `/egm tips off`; `/egm tips now` shows one.

## What's new in 0.4.0 · 2026-12-16: sell to the bank, guild prices, update alerts

- **Told when you are out of date.** The guild bot announces the newest release; an older EGM shows it in the middle of the screen, says in the chat where to get it, and turns the version in the window title red.
- **Sell to the guild bank.** Browse > **Sell to Orders** shows what the bank (and guildmates) want, what you get, the AH % and the total. Press **Deliver**.
- **Guild Bank page for officers:** what the bank buys, at what % of the AH price, and its gold limits.
- **Guild AH prices** for items aux has not scanned, from the guild bot, marked "(guild)".
- **Browse counts and alerts:** "+n" and a glow on lists with new entries; a gold coin while the bank is buying.
- A new look, and Browse squared up. Full list in the [changelog](CHANGELOG.md).

## What's new in 0.3.0 · 2026-12-15: the guild bank

- **Buy from the guild bank at your rank's price.** Browse has a **Guild Bank** view: everything the bank characters sell, priced at the AH median (from aux) minus your guild rank's discount. Bank rows have a green "Bank" tag and show the discount next to the price.
- **A detail panel under the list.** Select a row to see the item large, its stock, and the price worked out line by line (AH median, your discount, what you pay, total). Pick the amount with -, +, 1, 5, Stack or Max.
- **Only real bank characters count.** An officer names them in the guild's Guild Information with a line `EGM bank: Name, Name`. Discounts on anyone else's listings are ignored, so nobody can pose as the bank.
- **Set the discounts once.** `/egm bank rank <0-9> <percent>` on one bank character; every bank character on the account uses them. `/egm bank` shows the ranks and the named bank characters.
- **Mailbox autopilot for the bank** (Options > Guild Bank): takes gold and items, sends every purchase by C.O.D. and mails each buyer a list of their orders.
- Browse: filters moved to the left column, wider search boxes, a color per type, an empty "Action" column when there is nothing to do.

Everyone who buys from the bank needs 0.3.0; older versions don't know the bank characters. Full list in the [changelog](CHANGELOG.md).

## What's new in 0.2.1 · 2026-11-29

- **Supplies: the kit name is kept.** A typed name was only saved with Enter; clicking New Kit replaced it with "New Kit 2". Now whatever you do next saves it, and there is a **Rename** button.
- **Supplies: goods that are only ordered are no longer called "Fully stocked"**; the line says how many items are ordered and not here yet.
- The hint of an empty kit no longer lies over the search results.

## New in 0.2.0 · 2026-11-29

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="screenshots/buy-0.2.0.png"><img src="screenshots/buy-0.2.0.png" width="420" alt="Buy"></a><br>
      <b>Buy</b><br>Post what you want on the left; your orders and the offers on them on the right. Browse shows the whole market in one list.
    </td>
    <td width="50%" valign="top">
      <a href="screenshots/sell-0.2.0.png"><img src="screenshots/sell-0.2.0.png" width="420" alt="Sell"></a><br>
      <b>Sell</b><br>List what you have. Guildmates buy any amount, you deliver by C.O.D.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <a href="screenshots/craft-0.2.0.png"><img src="screenshots/craft-0.2.0.png" width="420" alt="Craft"></a><br>
      <b>Craft</b><br>Have things made, with the crafter's materials or yours. Every request shows how far it is and one button for the next step.
    </td>
    <td valign="top">
      <a href="screenshots/offer-0.2.0.png"><img src="screenshots/offer-0.2.0.png" width="420" alt="Offer Price"></a><br>
      <b>Counter-offers</b><br>Offer another price or a part of the quantity; the buyer accepts or declines.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <a href="screenshots/supplies-0.2.0.png"><img src="screenshots/supplies-0.2.0.png" width="420" alt="Supplies"></a><br>
      <b>Supplies</b><br>Save kits, for example for a raid night, and order everything missing with one click.
    </td>
    <td valign="top">
      <a href="screenshots/stats-0.2.0.png"><img src="screenshots/stats-0.2.0.png" width="420" alt="Statistics"></a><br>
      <b>Statistics</b><br>The guild and you side by side, every figure with the number of cases behind it.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <a href="screenshots/incoming-0.2.0.png"><img src="screenshots/incoming-0.2.0.png" width="420" alt="Incoming C.O.D."></a><br>
      <b>Checked before you pay</b><br>Every C.O.D. mail is compared with your order; Pay Verified pays only what fits.
    </td>
    <td valign="top">
      <a href="screenshots/blocked-0.2.0.png"><img src="screenshots/blocked-0.2.0.png" width="420" alt="New orders are blocked"></a><br>
      <b>Blocked: What Now?</b><br>If you cannot order, the window says why, when it ends by itself, and how to end it now.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <a href="screenshots/prices-0.2.0.png"><img src="screenshots/prices-0.2.0.png" width="420" alt="Price history"></a><br>
      <b>Price history</b><br>What was paid for an item, in the guild and by you.
    </td>
    <td valign="top">
      <a href="screenshots/options-0.2.0.png"><img src="screenshots/options-0.2.0.png" width="420" alt="Options"></a><br>
      <b>Options</b><br>Tooltips, chat notices, mailbox and window size.
    </td>
  </tr>
</table>

<sub>Names, orders and prices in the pictures are made up.</sub>

**In detail**

- **One market** - Browse shows buy orders, items for sale and crafting requests in one sortable list, with what you can do with each row (Deliver 20, Buy 3, Claim). Filters work everywhere.
- **Buy, Sell, Craft** - three tabs that work like the Auction House: the form left, your own entries right, actions for the selected row left of Close. A grey button tells you why in its tooltip.
- **Sell** - list what you sell; guildmates buy any amount, you deliver by C.O.D. as usual. My Sales shows what you sold.
- **Counter-offers** - offer another price or part of the quantity on an order; the buyer accepts, declines or ignores it.
- **Craft** - ask for an item to be made; either the crafter brings the materials, or you send them (the price is then the crafting fee). Every request shows how far it is (Request, Crafter, Materials, Delivery, Payment), whose turn it is, and one button that does the next step. You Can Craft lists what others need that you know the recipe for.
- **Change and relist** - price, amount still wanted and duration of an open order; an expired order can be ordered again, by default only what was never delivered.
- **Supplies** - save item kits under any name (e.g. 10x Major Mana Potion, 10x Major Healing Potion, 10x Greater Fire Protection Potion); Restock orders everything missing in your bags with one click.
- **Statistics** - the guild's and your own figures side by side: how much is delivered and how fast, payments, prices over time, goods by group and profession, sales and crafting, your own cases. No names but yours, so a screenshot can be shared.
- **Asks first** - buying, accepting, delivering, paying, sending materials and breaking an agreement ask, with the exact amounts. When something changed meanwhile, nothing happens.
- **Payments are no longer lost** - a payment is recognized when the gold leaves, also when you close the mailbox or log out right away; the seller's payment mail confirms it too. What nobody noticed is confirmed by the seller with **Got Paid** (replaces Mark Received).
- **Blocks end** - an unpaid C.O.D. blocks new orders only while the *verified* mail is there, a returned delivery for 7 days (before: both for good). **Blocked: What Now?** explains it.
- **The seller you paid counts** - a payment says whose mail was paid, so nobody else can announce your delivery as theirs.
- **Counters** on the tabs, **chat notices** for what needs you, an **Options** tab, tooltips that explain and can be switched off.
- **Accounts on one PC** share the order data (needs SuperWoW).
- **Limits** - at most 200 open orders per character; entries with impossible dates do not count, so nobody can flood the market list or hang the sync.
- **Stricter checks** - deliveries and payments only count when they fit the order; Pay Verified never pays more than you ordered.
- Order ids no longer repeat when many orders are created within one second (a big restock could lose an order).

Everyone who should use offers, listings or crafting orders needs 0.2.0. Older versions still sync all buy orders with 0.2.0 and see purchases and accepted offers as normal orders.

## Earlier: 0.1.12 · 2026-11-28

- **No more wrong order block after a duplicate delivery.** If an order was delivered twice and you sent the second mail back, ErrorGuildMarket blocked your new orders for good ("You returned a verified C.O.D. delivery"). Returning a duplicate, or anything after the order was already covered, no longer counts against you. Characters blocked this way are unblocked by the update itself. Reported by Burutus.
- **Delivered mails are no longer marked as failed.** An unrelated game error while a delivery was on its way (for example "Unknown unit." from a macro, or full bags) stopped the delivery and marked the mail as failed although it arrived, so the order stayed open and someone else delivered it again. Only real mail errors stop a delivery now, and the buyer's ErrorGuildMarket reports what actually arrived, so such a mail still counts for the order.
- **Quantity is filled in.** Create Order starts the quantity at 1, or at the quantity you last ordered for that item.
- **Item names in their quality colour** in Browse, Incoming C.O.D., My Orders and Create Order.
- The version shown in chat and in the options is right again (0.1.11 still said 0.1.10).

Earlier in 0.1.11:

- **Auction House price on Create Order** (needs aux-addon, no scan): today's lowest unit buyout, or the last known price with its age. Click it to use it as your unit price; search results get an "AH Price" column. Suggested by Upsilon.

Older versions in short:

- **0.1.10** - very large orders are kept again; 0.1.8 and 0.1.10 sync with each other.
- **0.1.9** - mailbox freeze fixed (thanks to the guild member who tracked it down); impossible amounts from sync are ignored, delivery previews show at most 12 mails.
- **0.1.8** - delivering works next to other mail addons that replace the game's attach function.
- **0.1.7** - new name ErrorGuildMarket (`/egm` and the folder `EGM` stay); the window no longer opens by itself at the mailbox; soulbound copies are skipped.
- **0.1.6** - sync status in the bottom-left box.
- **0.1.5** - 7-day orders, Statistics filter list, Deliver asks first.
- **0.1.4** - open guild orders in item tooltips.

**Version history** - details in [CHANGELOG.md](CHANGELOG.md).

## Features

- **Browse** - the whole guild market: buy orders, items for sale and crafting requests, your own greyed out. Filter by kind, item and player, online players, or only what you can do right now. Deliver sends the mails as C.O.D. for you, one stack per mail; Buy reserves an item at the seller's price; Offer Price and Claim make an offer. Everything asks first with exactly what is sent and charged.
- **Buy** - search every tradeable item by name, drag it or shift-click it; set unit price, quantity (starts at 1 or your last quantity) and a duration of 24 hours, 48 hours or 7 days. With aux-addon installed it shows the item's Auction House price. Right: your orders with their state, every delivery with its payment status in the tooltip, the offers on the selected order, Change and Cancel.
- **Sell** - list items with price, amount and duration; see your listings with their purchases, and your sales. Buying creates an order reserved for the seller at the listed price; only that seller can deliver it, only seller and buyer see it.
- **Craft** - three lists: My Requests, You Can Craft and My Jobs. The selected entry shows its steps, one sentence about what happens next, and one main button (Claim, Accept, Send Materials, Deliver, Pay C.O.D.). ErrorGuildMarket reads your recipes when you open your profession window; only who knows the recipe can claim. A request without your materials can also be delivered by whoever has the finished item.
- **Statistics** - the whole guild and you side by side, each figure with the number of cases it rests on: overview, efficiency, goods by group and profession, prices with their history, sales and crafting, the market right now, and your own cases by order number. Below three cases it says so instead of showing a share.
- **Item tooltips** - hover any item (bags, bank, vendor, mail, auction, trade, chat links) to see its open guild orders: total open, best price and buyer, the top three orders.

  <img src="screenshots/tooltip-0.2.0.png" alt="Item tooltip with the open guild orders" width="392">

- **C.O.D. validation** - an incoming C.O.D. is marked *Verified* only if the sender is a guild member who announced exactly this delivery, the item, quantity and price match the order, and nothing is overdelivered. Everything else shows *Mismatch* or *Unknown*, with the reason. "Pay Verified" pays only verified mails, one after the other; optional auto-pay is off by default.
- **Fair penalty rule** - new orders are blocked only while a *verified* C.O.D. mail waits for your payment (until it is paid or has gone back, 3 days), or for 7 days after you actively returned a *verified* delivery that the order still needed; paying a new delivery of it from the same seller ends that at once. While blocked, the order buttons read "Blocked: What Now?" and show each reason, when it ends and how to end it now. Letting a mail expire, returning a mismatching one, or sending back a duplicate of something you already paid never counts against you.
- **Sync status** - the bottom-left box shows whether your data is current: in sync with guildmates, still syncing, or alone with the time of the last full sync.
- **Guild-scoped data** - events are stored per realm and guild and synced over the guild addon channel. Only guild members take part; a character without a guild sees "Join a guild to use ErrorGuildMarket".
- **Counter-offers** - on someone's order, *Offer Price* sends another unit price and amount. The buyer sees it in Buy (and in chat) and accepts, declines or ignores it; it lapses after 3 days. Accepting reserves that amount for the seller, the rest stays open.
- **Supplies** - kits of items with the amount you want to carry. *Restock* orders exactly what is missing (bags, optionally the bank as seen last time, minus your open orders), all at once and only if your budget covers everything.
- **Chat notices** - deliverable new orders (bags/bank/recipe), offers on your orders, answers to your offers, purchases from your listings, materials sent to you. Collected for two seconds so a sync does not flood the chat.
- **Options** - explanations in tooltips, guild numbers in tooltips (Shift always shows them), guild orders in item tooltips, chat notices, ask before delivering, whisper the buyer, open with the mailbox, auto-pay, minimap button, window size.

## Options

`/egm options`, the Options tab or a right click on the minimap button: Help & Tooltips, Chat Notices, Mailbox (auto-pay of verified C.O.D. is off by default, so is opening with the mailbox) and Display. *Defaults* sets the check boxes back, *Reset Window* only position and size.

## How it works

**Buyer**
1. Open `/egm`, go to *Buy*, pick the item, set price per unit and quantity, press *Create Order*.
2. The order appears for all guildmates who run ErrorGuildMarket.
3. When a C.O.D. mail arrives, ErrorGuildMarket shows it under *Incoming C.O.D.* in Browse as Verified, Mismatch or Unknown. Pay it at the mailbox (or with *Pay Verified*).

**Seller**
1. Open the mailbox or `/egm`, *Browse* lists the orders you can fill from your bags.
2. Select an order, choose the amount, press *Deliver*. ErrorGuildMarket sends the C.O.D. mails and announces them to the guild.
3. The buyer pays on pickup; the order updates for everyone.

**Selling and offers**
1. *Sell*: list an item with price and amount. Guildmates buy it in Browse; you find the purchase in *Sell* and deliver it by C.O.D. at a mailbox.
2. On an order whose price does not suit you, *Offer Price* sends your price. If the buyer accepts, the amount is reserved for you.

**Crafting**
1. Buyer: *Craft*, pick the item, choose who brings the materials, press *Request Crafting*.
2. Crafter: open your profession window once; the request appears under *You Can Craft*. Press *Claim*.
3. Buyer: select the request and press *Accept*. If you send the materials, *Send Materials* at a mailbox mails them.
4. Crafter: make the item, then *Deliver* it under *My Jobs* at a mailbox. The buyer takes the mail and pays.

## Witness (optional)

A char that is nearly always online, such as a guild chat bot, can confirm or dispute entries that reach you through another
player. An officer adds a line to the guild information: `EGM-Witness: Name`. Without a witness, or while it is offline,
ErrorGuildMarket works as before. What you hear from a player directly always counts; payments never rely on the witness.

## Limits

Up to 200 open orders, 200 open purchases and 200 open listings per character. An order runs at most 7 days; entries dated
more than a day ahead of your PC's clock are not shown.

## Slash commands

| Command | Effect |
|---|---|
| `/egm` | Toggle the window |
| `/egm options` | Open the Options tab |
| `/egm debug` | Toggle debug output and the inbox trace export |

## Install

1. Download the [latest release](https://github.com/bdot89/EGM/releases/latest) (or the repository) and put the folder into `Interface\AddOns\`. The folder must be named **EGM** (so that `EGM\EGM.toc` exists).
2. Restart the client. Every guildmate who should take part needs ErrorGuildMarket too.

## Known limits

- Orders are only visible to guildmates who run ErrorGuildMarket; history syncs when they are online.
- ErrorGuildMarket does not move gold itself: payment is the normal C.O.D. pickup.
- A character in a guild whose name is not yet loaded (right after login) cannot create orders for a few seconds.
- Offers, listings and material notes need 0.2.0 on both sides; members on an older version see purchases and accepted offers as normal buy orders (a delivery from someone else than the reserved seller is shown to the buyer as *Mismatch*).
- Recipes are read from the profession window (TradeSkill); Enchanting makes no items and is not read.
- The bank is counted when you open it; Supplies and the notices use that count.
- Vanilla 1.12 only (Lua 5.0).

## License

MIT, see [LICENSE](LICENSE). Copyright (c) 2026 ShempError, the creator of ErrorGuildMarket; fork changes by bdot89 under the same license.
