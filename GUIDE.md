# ErrorGuildMarket - Guide

How to use ErrorGuildMarket 0.2.1, step by step. The numbers in the pictures are explained below them. All names, orders and prices in the pictures are made up.

**Contents**

1. [The idea in a minute](#the-idea-in-a-minute)
2. [Getting started](#getting-started)
3. [Step by step](#step-by-step)
    - [Order something](#order-something) · [Pay a delivery](#pay-a-delivery) · [Deliver an order](#deliver-an-order) · [Offer another price](#offer-another-price)
    - [Buy what a guildmate sells](#buy-what-a-guildmate-sells) · [Sell an item](#sell-an-item) · [Confirm a payment](#confirm-a-payment)
    - [Have something crafted](#have-something-crafted) · [Restock a kit](#restock-a-kit) · [Change, cancel or relist](#change-cancel-or-relist)
    - [When new orders are blocked](#when-new-orders-are-blocked)
4. [The window, tab by tab](#the-window-tab-by-tab)
    - [Browse](#browse) · [Buy](#buy) · [Sell](#sell) · [Craft](#craft) · [Supplies](#supplies) · [Statistics](#statistics) · [Options](#options)
5. [Item tooltips](#item-tooltips)
6. [FAQ and common traps](#faq-and-common-traps)
    - [The most common traps](#the-most-common-traps) · [Window and lists](#window-and-lists) · [Ordering and paying](#ordering-and-paying)
    - [Delivering and selling](#delivering-and-selling) · [Crafting questions](#crafting-questions) · [Guild, versions and several characters](#guild-versions-and-several-characters)
    - [Messages and what they mean](#messages-and-what-they-mean)

---

## The idea in a minute

<a href="screenshots/overview-0.2.0.png"><img src="screenshots/overview-0.2.0.png" width="100%" alt="ErrorGuildMarket at a glance"></a>

| You want to ... | Tab | What happens |
|---|---|---|
| buy something nobody sells yet | **Buy** | You post an order. Guildmates deliver it to you by C.O.D. mail; you pay when you take the mail. |
| buy what a guildmate sells | **Browse** | You reserve it at the seller's price. The seller mails it by C.O.D. |
| earn gold with what is in your bags | **Browse** | You deliver open orders. The mails are written and sent for you. |
| sell something | **Sell** | You list it. Whoever buys it gets it from you by C.O.D. |
| have something made | **Craft** | A crafter with the recipe claims it, with their materials or with yours. |
| always carry the same consumables | **Supplies** | One click orders what is missing. |

ErrorGuildMarket never holds gold or items. Every trade is a normal C.O.D. mail: the goods come first, the gold is paid when the mail is taken, and an unpaid mail goes back to the sender after 3 days. Only members of your guild who run the addon see the market.

## Getting started

<img src="screenshots/guide/open-minimap.jpg" width="420" alt="Minimap button">

**1** Click the coin on the minimap, or type `/egm`. A right click opens the options. The tooltip says what is waiting for you.

<img src="screenshots/guide/open-sync.jpg" width="340" alt="Sync status">

**1** The box at the bottom left shows whether your data is current. *In sync* means you have the same data as the guildmates who are online; *Alone* means nobody else with the addon is online right now.

<img src="screenshots/guide/why-grey.jpg" width="440" alt="Why a button is grey">

**1** A grey button tells you in its tooltip why it is grey. Every button that costs gold, sends goods or makes a promise asks first and shows the exact amounts.

You need an open mailbox to **deliver**, to **send materials** and to **pay**. Everything else works anywhere. More of this kind: [common traps](#the-most-common-traps).

---

## Step by step

### Order something

<img src="screenshots/guide/buy-1-search.jpg" width="780" alt="Search an item">

Open **Buy**. Type part of the name **(1)** and click the item **(2)**, or drag an item on the icon, or shift-click a link. The list shows your last price, and the Auction House price if you use aux-addon.

<table><tr><td width="330" valign="top"><img src="screenshots/guide/buy-2-form.jpg" width="310" alt="The order form"></td><td valign="top"><ol><li>The item.</li><li>What you pay <b>for one</b>.</li><li>The Auction House price. Click it to use it.</li><li>How long the order stays open.</li><li>How many you want. Next to it: what that costs in total.</li><li><b>Create Order</b>. Above it: your budget, which is your gold minus what your open orders may still cost.</li></ol></td></tr></table>

<img src="screenshots/guide/buy-3-ask.jpg" width="420" alt="Confirm the order">

Check the amounts and confirm **(1)**.

<img src="screenshots/guide/buy-4-list.jpg" width="780" alt="Your orders">

Your orders are listed on the right: **(1)** has an offer waiting for your answer, **(2)** is half delivered (5 of 10 still open). Move the mouse over an order to see each delivery and whether it is paid.

### Pay a delivery

When a guildmate delivers, a C.O.D. mail arrives. ErrorGuildMarket checks it against your order **before** you pay.

<img src="screenshots/guide/pay-1-list.jpg" width="820" alt="Incoming C.O.D.">

At a mailbox, open **Browse** and choose **Incoming C.O.D. (1)**.

- **Verified (2)**: a guildmate announced exactly this delivery, and item, quantity and price fit your order.
- **Mismatch (3)**: something does not fit. Do not pay it before you know why; the tooltip says it:

<img src="screenshots/guide/pay-4-why.jpg" width="300" alt="Why a mail is not verified">

- **Unknown**: the order or the delivery is not known here yet. Wait until you are in sync.

<img src="screenshots/guide/pay-2-buttons.jpg" width="480" alt="Pay Verified"> <img src="screenshots/guide/pay-3-ask.jpg" width="400" alt="Confirm the payment">

**Pay Verified (4)** pays all verified mails one after the other, after you confirmed the sum **(5)**. You can also pay in the normal mailbox; that counts just the same:

<img src="screenshots/guide/pay-0-mail.jpg" width="270" alt="The same mails in the mailbox">

### Deliver an order

<img src="screenshots/guide/deliver-1-row.jpg" width="780" alt="An order you can deliver">

Open a mailbox and **Browse**. The column *You can* shows what you could deliver from your bags. Click the row **(1)**. *Only what I can do* hides everything else.

<img src="screenshots/guide/deliver-2-bar.jpg" width="780" alt="Amount and Deliver">

Choose how many **(2)** and press **Deliver (3)**.

<img src="screenshots/guide/deliver-3-ask.jpg" width="420" alt="Confirm the delivery">

Confirm **(4)**. The mails go out one after the other, one stack per mail; keep the mailbox open until they are sent. The buyer gets a whisper (you can switch that off).

<img src="screenshots/guide/deliver-4-sales.jpg" width="780" alt="My Sales">

Under **Sell**, **My Sales (5)** shows everything you sent: *on its way* **(6)**, *arrived, unpaid*, *paid*. The gold comes to you by mail when the buyer takes the goods.

### Offer another price

The price does not suit you? Select the order in **Browse** and press **Offer Price**.

<img src="screenshots/guide/offer-1-dialog.jpg" width="420" alt="Offer Price">

Set your unit price **(1)** and how many you would deliver **(2)**, then **Send Offer (3)**.

<img src="screenshots/guide/offer-2-buyer.jpg" width="780" alt="The buyer sees the offer">

The buyer sees it in **Buy**: the order says *1 offer* **(4)**, the offer is listed below **(5)** with the difference to the own price. **Accept (6)** or **Decline**; an offer nobody answers lapses after 3 days.

<img src="screenshots/guide/offer-3-ask.jpg" width="420" alt="Accept an offer">

After **Accept (7)** that amount is reserved for the seller for 48 hours at the offered price. The rest of the order stays open at the old price.

### Buy what a guildmate sells

<img src="screenshots/guide/shop-1-row.jpg" width="780" alt="An item for sale">

In **Browse**, rows with the type *For Sale* can be bought. Click one **(1)**.

<img src="screenshots/guide/shop-2-bar.jpg" width="780" alt="Amount and Buy">

Choose how many **(2)** and press **Buy (3)**.

<img src="screenshots/guide/shop-3-ask.jpg" width="420" alt="Confirm the purchase">

After you confirmed **(4)** it is reserved for you. The seller mails it by C.O.D.; you pay as described under [Pay a delivery](#pay-a-delivery).

### Sell an item

<table><tr><td width="330" valign="top"><img src="screenshots/guide/sell-1-form.jpg" width="310" alt="The sell form"></td><td valign="top"><p>Open <b>Sell</b>.</p><ol><li>Pick the item (drag, shift-click or search).</li><li>Your price for one.</li><li>How many. Below: what you have in your bags.</li><li><b>List Item</b>.</li></ol></td></tr></table>

<img src="screenshots/guide/sell-3-ask2.jpg" width="420" alt="Confirm the listing">

Confirm **(5)**. Whoever buys relies on you delivering it.

<img src="screenshots/guide/sell-4-purchase.jpg" width="780" alt="Somebody bought">

When somebody bought, the tab shows a number, the listing says *1 to deliver* **(6)**, and the purchase appears below **(7)**. You have 48 hours.

<img src="screenshots/guide/sell-5-buttons.jpg" width="600" alt="Deliver a purchase">

At a mailbox, select the purchase and press **Deliver (8)**.

### Confirm a payment

ErrorGuildMarket notices payments by itself. In rare cases it cannot, for example when the buyer paid with the addon switched off. Then the seller, who got the gold, confirms it.

<img src="screenshots/guide/paid-1-list.jpg" width="780" alt="Arrived, unpaid">

Under **Sell**, **My Sales**, select the sale that says *arrived, unpaid* **(1)**.

<img src="screenshots/guide/paid-2-button.jpg" width="600" alt="Got Paid"> <img src="screenshots/guide/paid-3-ask.jpg" width="400" alt="Confirm that you got the gold">

Press **Got Paid (2)** and confirm **(3)**, but only if the gold really came in your mail. For crafting jobs the button is in **Craft**, **My Jobs**. It works once the buyer's addon has seen the mail.

### Have something crafted

<table><tr><td width="330" valign="top"><img src="screenshots/guide/craft-1-form.jpg" width="310" alt="The crafting form"></td><td valign="top"><p><b>You</b>, in <b>Craft</b>:</p><ol><li>Pick the item to be made.</li><li>The price for one. If you send the materials, this is only the crafting fee.</li><li>Who brings the materials: the crafter, or you.</li><li><b>Request Crafting</b>, then confirm <b>(5)</b>.</li></ol><img src="screenshots/guide/craft-2-ask.jpg" width="380" alt="Confirm the request"></td></tr></table>

Below the list you always see how far it is (Request, Crafter, Materials, Delivery, Payment), whose turn it is, and one button that does the next step.

**The crafter** finds it under **You Can Craft (6)**, which lists only what they know the recipe for (open the profession window once so that it can be read). Select it **(7)** and press **Claim (8)**. *Other Price* claims it for another price.

<img src="screenshots/guide/craft-3-claim.jpg" width="780" alt="The crafter claims the request">

**You** see the claim **(9)** and press **Accept (10)**.

<img src="screenshots/guide/craft-5-accept.jpg" width="780" alt="Accept a crafter">

**You** send the materials **(11)**, if you chose that: go to a mailbox and press **Send Materials (12)**. The list shows what you have and what is needed. Materials are sent without C.O.D., so send them only to somebody you trust.

<img src="screenshots/guide/craft-6-mats.jpg" width="780" alt="Send the materials"> <img src="screenshots/guide/craft-7-matsask.jpg" width="400" alt="Confirm the materials">

**The crafter** makes the item and delivers it under **My Jobs (13)** at a mailbox with **Deliver (14)**.

<img src="screenshots/guide/craft-8-deliver.jpg" width="780" alt="The crafter delivers">

**You** pay **(15)** when the mail is there: **Pay C.O.D. (16)** at a mailbox. Until then new orders are blocked, see [below](#when-new-orders-are-blocked).

<img src="screenshots/guide/craft-9-pay.jpg" width="780" alt="Pay the crafter">

A request *without* your materials can also be delivered by anybody who already has the finished item.

### Restock a kit

Under **Supplies** you save kits, for example everything for a raid night.

<img src="screenshots/guide/kit-1-table.jpg" width="780" alt="A kit">

*Missing* **(1)** is what you want, minus what is in your bags (and bank, if you tick *Count bank too*), minus what you already ordered; a blue 0 means that it is ordered and not here yet. **Restock** orders exactly that, after you confirmed **(2)**:

<img src="screenshots/guide/kit-2-ask.jpg" width="420" alt="Confirm the restock">

All or nothing: if your budget does not cover everything, nothing is ordered.

### Change, cancel or relist

<table><tr><td width="430" valign="top"><img src="screenshots/guide/buy-5-change.jpg" width="400" alt="Change an order"></td><td valign="top"><p>Select an order in <b>Buy</b> and press <b>Change</b>.</p><ol><li>New unit price.</li><li>How many you still want.</li><li><i>Keep</i> leaves the end as it is.</li><li><b>Save</b>.</li></ol><p>Deliveries already on their way stay valid at the old price, also after <b>Cancel Order</b>.</p></td></tr><tr><td valign="top"><img src="screenshots/guide/buy-6-relist.jpg" width="400" alt="Relist an order"></td><td valign="top"><p>An expired order has <b>Relist</b> instead <b>(1)</b>. It asks only for what was never delivered.</p></td></tr></table>

### When new orders are blocked

New orders are blocked in two cases only:

- A **verified** C.O.D. mail is waiting for your payment.
- You sent a **verified** delivery back that your order still needed.

<img src="screenshots/guide/blocked-1-button.jpg" width="780" alt="Blocked: What Now?">

The order buttons then read **Blocked: What Now? (1)**. Click one: the window lists every reason, when it ends by itself, and what you can do now.

<img src="screenshots/guide/blocked-2-window.jpg" width="560" alt="Why you are blocked and how to end it">

- *Unpaid mail*: **Show Mail (2)** takes you to it. Pay it, and the block is gone. Already paid? Ask the seller **(3)** to press [Got Paid](#confirm-a-payment). If you do nothing, the mail goes back after 3 days and the block ends.
- *Sent back*: pay a new delivery of it from the same seller, or wait 7 days.

Letting a mail expire, returning a mail that does not match, or sending back a duplicate of something you already got never blocks you.

---

## The window, tab by tab

### Browse

<img src="screenshots/guide/ref-browse.jpg" width="100%" alt="Browse with numbers">

1. The tabs. A green number means something waits for you there.
2. What to show: everything, buy orders, items for sale, crafting requests, or the C.O.D. mails in your mailbox.
3. Filters: item, player, only online players, hide your own, only what you can do right now.
4. Click a column to sort by it.
5. The selected entry. Your own entries are grey.
6. What you can do with it: *Deliver 40*, *Buy 15*, *Claim*.
7. How many to deliver or buy; *Max* takes the most possible.
8. Offer another price.
9. Buy (items for sale).
10. Deliver (buy orders and crafting requests).
11. What the button would do, with the sum.
12. Sync status.

### Buy

<img src="screenshots/guide/ref-buy.jpg" width="100%" alt="Buy with numbers">

1. Item: search, drag or shift-click.
2. Price for one.
3. Auction House price (aux-addon). Click to use it.
4. Duration.
5. Quantity.
6. Budget: your gold minus what your open orders may still cost.
7. Create Order.
8. Your orders.
9. Offers on the selected order. *Yours* compares them to your price.
10. Accept the selected offer.
11. Decline it.
12. Change the order (or Relist, when it has expired).
13. Cancel the order.

### Sell

<img src="screenshots/guide/ref-sell.jpg" width="100%" alt="Sell with numbers">

1. Item.
2. Price for one.
3. Quantity.
4. How many you carry.
5. List Item.
6. My Listings: what you have for sale.
7. My Sales: everything you sold, with its state.
8. The selected listing. *Left* is what nobody bought yet.
9. Who bought from it.
10. Got Paid: confirm gold that ErrorGuildMarket did not notice.
11. Deliver the selected purchase (mailbox).
12. Change the listing.
13. Cancel the listing. Purchases made so far stay.

### Craft

<img src="screenshots/guide/ref-craft.jpg" width="100%" alt="Craft with numbers">

1. The item to be made.
2. Price for one, or the crafting fee.
3. Who brings the materials.
4. Request Crafting.
5. My Requests.
6. You Can Craft: requests for recipes you know.
7. My Jobs: what you promised to make.
8. The selected request. *Next Step* says whose turn it is.
9. How far it is.
10. What happens next.
11. The crafters who want to make it.
12. The next step, always this one button.

### Supplies

<img src="screenshots/guide/ref-supplies.jpg" width="100%" alt="Supplies with numbers">

1. Your kits.
2. The kit's name. Type another one and press **Rename** or Enter. **Delete** removes the kit; orders already placed stay.
3. How long its orders stay open.
4. Also count what is in the bank (as seen the last time you opened it).
5. New kit.
6. The items: wanted, in your bags, already ordered, missing, price, cost.
7. Change or remove the selected item.
8. Add an item.
9. Restock: order everything that is missing.

### Statistics

<img src="screenshots/guide/ref-stats.jpg" width="100%" alt="Statistics with numbers">

1. The views.
2. The period.
3. Only some goods, by group or profession.
4. The whole guild. The grey number is how many cases it rests on; below three it says so instead of showing a share.
5. You.

In *Goods* and *Prices* you can click a row. An item opens its price history:

<img src="screenshots/guide/stats-price.jpg" width="780" alt="Price history">

*My Cases* lists your own trades with order numbers only, so you can share a picture of it:

<img src="screenshots/guide/stats-cases.jpg" width="780" alt="My Cases">

### Options

<img src="screenshots/guide/ref-options.jpg" width="100%" alt="Options with numbers">

1. Tooltips: explanations, guild numbers (Shift always shows them), guild orders in item tooltips.
2. Chat notices.
3. Mailbox: ask before delivering, whisper the buyer, open with the mailbox, pay verified mails automatically (off by default, pays without asking).
4. Minimap button.
5. Window size.
6. Reset Window: size and position only.
7. Defaults: the check boxes.

---

## Item tooltips

<img src="screenshots/guide/tip-orders.jpg" width="330" alt="Item tooltip with guild orders"> <img src="screenshots/guide/tip-sells.jpg" width="240" alt="Item tooltip with an item for sale">

Item tooltips show what the guild wants and sells, everywhere: bags, bank, vendor, mail, auction house, chat links.

---

## FAQ and common traps

### The most common traps

1. **No mailbox open.** Deliver, Send Materials and paying need an open mailbox. Away from one the button is grey **(1)** and the line above says *Open a mailbox first* **(2)**:

    <img src="screenshots/guide/faq-mailbox.jpg" width="720" alt="Deliver without an open mailbox">

    *Incoming C.O.D.* stays empty as well **(1)**. That does not mean that no mail has come:

    <img src="screenshots/guide/faq-incoming.jpg" width="720" alt="Incoming C.O.D. without an open mailbox">

2. **Mailbox closed too early.** Several stacks are several mails. Stay at the mailbox, and leave the Send Mail tab alone, until it says *Sent*. If it stopped **(1)**, select the order again; **Retry (2)** sends only the rest:

    <img src="screenshots/guide/faq-retry.jpg" width="720" alt="A delivery that stopped, and Retry">

3. **The goods are in the bank.** Only your bags count for delivering. Soulbound copies do not count either.

4. **No free bag slot.** To send a part of a stack it has to be split first, and that needs one free slot.

5. **A mail written by hand.** ErrorGuildMarket cannot connect it to an order: it is not checked, not counted, and the order stays open so that somebody else may deliver too. Always use **Deliver** and **Send Materials**. The same goes for trading face to face; cancel the order yourself then.

6. **The wrong character.** An order belongs to the character who made it: the mail goes there, and the gold has to be there. What is reserved for you must be delivered by the character that listed it or made the offer.

7. **Unit price and total mixed up.** All prices are **for one**. Read the sum in the question before you confirm.

8. **The search box is not empty.** In Buy, Sell and Craft the search results cover your own list.

9. **The profession window was never opened.** Without it ErrorGuildMarket does not know your recipes.

10. **A verified mail sent back.** That blocks your new orders for 7 days. If you cannot pay right now, leave it in the mailbox instead.

### Window and lists

**Browse is empty, or an entry is missing.**

<img src="screenshots/guide/faq-filters.jpg" width="780" alt="Filters that hide entries">

A filter is usually set: item or player **(1)**, the check boxes **(2)** or only one kind of entry **(3)**. **Reset (4)** clears them. Besides, entries that are finished, expired or reserved for somebody else are not listed.

**My orders are gone; I only see other items.**

<img src="screenshots/guide/faq-search.jpg" width="620" alt="Search results cover the list">

Those are search results. Pick one, or empty the box **(1)**, and your list is back.

**A button is grey.** Point at it: the last line of its tooltip says why. See also [Messages](#messages-and-what-they-mean).

**I cannot find an item by its name.** Type at least two letters. If it is not in the list, drag it on the icon or shift-click it in your bags.

**The window does not open at the mailbox.**

<img src="screenshots/guide/faq-mailopt.jpg" width="440" alt="Mailbox options">

That is off by default: **Options**, *Open this window with the mailbox* **(1)**. *Pay verified C.O.D. mails automatically* **(2)** pays them as soon as you open the mailbox, *without asking*; it is off by default too.

**How do I change the price of an item in a kit?** Click the item, enter the unit price and press **Apply** or Enter. Left empty, it is automatic: your last price for it, else the Auction House price (aux).

**The minimap button is gone.** `/egm` always opens the window; the button is switched on under **Options**.

### Ordering and paying

**What do I pay in the end?**

<table><tr><td width="290" valign="top"><img src="screenshots/guide/faq-price.jpg" width="270" alt="Unit price and total"></td><td valign="top"><p>The unit price <b>(1)</b> times the quantity <b>(2)</b> gives the total <b>(3)</b>. Several sellers may deliver parts of it; each mail costs its own part.</p><p>The budget <b>(4)</b> is this character's gold minus what open orders and unpaid mails may still cost. Gold on other characters does not count.</p></td></tr></table>

| Question | Answer |
|---|---|
| Is my gold taken when I order? | No. You pay when you take the mail, so the gold must be there then. |
| *Not enough free budget*, but I have the gold. | Your open orders already claim it. Cancel or lower one, or wait until it has expired. |
| I was sent something. Where is it? | In the mailbox of the character that ordered, and under *Incoming C.O.D.* when the mailbox is open. |
| *Incoming C.O.D.* does not show a mail that is there. | It was written by hand, or the game does not show it: the client lists at most 50 mails. Empty the mailbox and open it again. |
| May I pay in the normal mailbox? | Yes, that counts just the same. |
| A mail is *Unknown*. | Mostly your data is not complete: wait until the box at the bottom left says *In sync*, then open the mailbox again. The tooltip says the reason. |
| A mail is *Mismatch*. | Read the reason in its tooltip. When in doubt send it back; returning a mail that does not match has no consequences. |
| Two people delivered the same thing. | Pay one. The other mail then shows *Overdelivery*; send it back, that never counts against you. |
| *Pay Verified* stops. | The bags are full, the gold is not enough, or it is an item you can only have once. Nothing is lost: make room and press it again. |
| I cannot pay a verified mail right now. | Leave it. It goes back by itself after 3 days; until then you cannot place new orders, after that you can. Do not send it back yourself. |
| I paid, but the order still says unpaid. | Open the mailbox once with the addon on. If that does not help, ask the seller to press [Got Paid](#confirm-a-payment). |
| Nobody delivers. What now? | The order ends by itself. Change the price, or relist it later. |
| I cancelled, and a mail came anyway. | If it was sent before you cancelled it is still valid and can be paid. One sent afterwards is a *Mismatch*; send it back. |
| I bought something, or accepted an offer, and it does not come. | It waits 48 hours, then it ends and your gold is free again. It cannot be relisted and does not go back into the old order: make a new one. |
| I want to change a purchase or an accepted offer. | That is an agreement with the seller; it can only be cancelled. Talk to the seller first. |

### Delivering and selling

| Question | Answer |
|---|---|
| Deliver is grey, though I have the item. | It has to be in your bags, not in the bank, not soulbound, not locked (for example in a trade or auction slot), and the mailbox must be open. |
| My delivery stopped in the middle. | What was sent counts. For the rest select the order again and press **Retry** (Browse), or **Deliver** under Sell or Craft, which then sends the rest. |
| It stopped with *Unknown*. Was the mail sent? | Perhaps; the server did not answer. Look whether the stack has left your bags. Retry leaves this mail out, so nothing goes out twice; if it arrived, the buyer's addon counts it. If the stack is still there, deliver it again. |
| *Mailbox Full* | The **buyer's** mailbox is full. The buyer gets a whisper (when online and you left whispers on); send the rest later with Retry. |
| *Send mail already has an attachment* | Something lies in the Send Mail tab. Take it out. |
| Why several mails? | One mail carries one stack. If your stacks are small, more mails are needed than expected; put them together first. |
| When do I get my gold? | When the buyer takes the mail. It comes to you by mail. |
| The buyer does not pay. | The mail comes back to you after 3 days. Once the buyer has seen a verified mail, they cannot place new orders until it is paid or has gone back. |
| *Got Paid* is grey. | The buyer has not opened the mailbox yet (*The buyer has not seen your mail yet*), or nothing is unpaid. |
| Can I take *Got Paid* back? | No. Press it only when the gold is really in your mail. |
| I listed something. Is it taken out of my bags? | No. It stays with you until you deliver it. If you use or sell it elsewhere, cancel or change the listing. |
| Somebody bought, but I no longer have it. | Tell the buyer, so that they can cancel. Otherwise it ends after 48 hours. |
| *Reserved for ...* | Somebody else agreed on this with the buyer. Only that character can deliver it. |
| Can I take an offer back? | Yes, as long as it is not answered: select the order in Browse and press **Withdraw**. |
| *This order names the item ..., but it is ...* | The order shows another name than the item has. It is not delivered, so that nobody can get something expensive at the price of something cheap. Tell an officer. |
| A whisper was sent in my name. | After a delivery the buyer is told. Switch it off with *Whisper the buyer after a delivery*. |

### Crafting questions

| Question | Answer |
|---|---|
| *You Can Craft* is empty, or a recipe is missing. | Open each profession window once, with all groups expanded and no filter set; only what is listed there can be read. Do it again after learning a recipe. |
| What about Enchanting? | Its window is not read, so enchants cannot be claimed. |
| Does the price include the materials? | If the crafter brings them, yes. If **you** send them, the price is only the crafting fee; the form says which. |
| When do I send the materials? | After you accepted a crafter, never before. Use **Send Materials**: if you mail them by hand, the request keeps waiting for them. |
| *Not enough ... in bags* for the materials. | The whole list must be in your bags, for all pieces. If it stops on the way, pressing it again sends only the rest. |
| The materials are sent and the crafter does not answer. | They are sent without C.O.D. and ErrorGuildMarket cannot get them back. Choose crafters you trust. |
| I claimed a request. Do I have to start now? | Only after the buyer accepted. An unanswered claim lapses after 3 days; after the acceptance you have 48 hours to deliver. |
| I already have the finished item. | If the buyer does not send materials, deliver it directly, no claim is needed. |

### Guild, versions and several characters

| Question | Answer |
|---|---|
| Who sees my orders? | Guildmates who run ErrorGuildMarket. What is reserved is listed only for its buyer and seller. |
| It says *Alone*. | Nobody else with the addon is online. You can order; the others see it as soon as your data meets theirs. What happened meanwhile may be missing until then. |
| *Join a guild to use ErrorGuildMarket* | Each guild has its own market. Right after login the guild may take a few seconds to load. |
| Do all guildmates need 0.2.0? | For offers, listings and crafting yes. Plain buy orders work with older versions too. |
| After the update something is missing or there are errors. | New files are only read at the start: close the game completely and start it again, `/reload` is not enough. The folder must be named `EGM`, not for example `EGM-main`. |
| I play on two accounts on one PC. | They share the order data (needs SuperWoW). Orders and reservations still belong to the single character. |
| *This character did not create this order on this PC* | Your own order came back from others, normally because the game crashed or you play on a second PC. You can only cancel it and make a new one; check mails for it yourself before you pay. If neither fits, tell an officer. |
| The others do not see my entry. | Check the date and time of your PC. Entries more than a day in the future are ignored. |
| Is there a limit? | 200 open orders, 200 purchases and 200 listings per character. |

### Messages and what they mean

| Message | Meaning |
|---|---|
| Open a mailbox first. | Go to a mailbox and leave it open. |
| A mail series is already running. | Wait until the mails before it are sent. |
| Not in your bags. | Nothing that can be mailed. Fetch it from the bank. |
| You can deliver at most ... | That is how much you carry, or how much is still open. |
| Needs 1 free bag slot to split a stack | Free a slot, then Retry. |
| Order changed ... | The buyer changed it meanwhile. Look at it again. |
| Claim this order first. | The buyer sends the materials; only an accepted crafter delivers. |
| Overdelivery | More than was ordered, or it was already delivered by somebody else. |
| C.O.D. does not match price | The mail costs more or less than agreed. Do not pay it. |
| Wrong item | The mail holds something else. Do not pay it. |
| Sender is not the announced seller | Somebody else sent this mail. Do not pay it. |
| Needs Sync: ... | The order or the delivery is not known here yet. Wait for *In sync*. |
| Two mails look the same | Open the right one in the normal mailbox and check it yourself. |
| Blocked: ... | See [When new orders are blocked](#when-new-orders-are-blocked). |
