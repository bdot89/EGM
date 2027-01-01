# Changelog

## 0.4.2 - 2027-01-01 (guild bank error fixed)

- **Fixed: "bank.lua:18: attempt to perform arithmetic on field 'huge'".** Guild bank discounts used a value the 1.12 client does not have, so players without another addon that adds it got this error and no bank prices. Since 0.3.0.

## 0.4.1 - 2027-01-01 (guild bank alerts)

- **Guild bank alerts.** Every 45 minutes a `[Guild Bank]` chat line, in turn: what the bank is buying, what guildmates want, orders ending within a day, what the bank has for sale, and how-to tips for selling to and buying from the bank. Built from EGM's own synced data, so it needs no one online. Option "Guild bank alerts" under Chat Notices; `/egm tips now` shows one, `/egm tips off` turns them off.

## 0.4.0 - 2026-12-16 (sell to the bank, guild prices, update alerts)

- **Told when you are out of date.** The guild bot announces the newest release. An older EGM shows it in the middle of the screen with a sound, says in the chat where to get it (and again every 30 minutes), and the version in the window title turns red. Older versions since 0.1 still get their one chat line.
- **Sell to the guild bank.** Browse's "Buy Orders" is now **Sell to Orders**: what you get, the AH %, how many are wanted, the total and a clear Action. The guild bank's own buy orders show "Bank"; press **Deliver** to sell to them.
- **Guild Bank page for officers.** Officers set what the bank buys (hold up to, price % of the AH median) and its limits (gold a day per member and per guest, in total, gold to keep). Synced to the guild bot, the same settings as `/bankbuy` in Discord.
- **Guild AH prices.** Items aux has no price for today get the guild's price from the guild bot, shown with "(guild)". One question answers the whole guild, kept for 6 hours. Only the guild bot's answers count.
- **Browse: counts and alerts.** Every list has a count; new entries from others show "+n" and the button glows until you look. While the bank is buying, Sell to Orders glows gold with a coin, and the Browse tab and the minimap tooltip say so.
- **Browse: squared up**, and the AH tooltip names guild prices with their median, offers and age.
- **A new look** (ui/skin.lua, art in media/).

### Also in 0.4.0 (was "Unreleased 0.3.1")

- **Browse: Auction House categories.** The left column lists the categories of what is shown (Weapon, Armor, Consumable, Trade Goods, Recipe, Reagent, ...) with the number of entries in each. Click one to see only those; a category with + opens its sub-categories (Potions, Herbs, Cloth, ...), each with its own number. Scroll with the mouse wheel. Items the client has never seen are under Other until seen once; after that EGM remembers their category.
- The three filter checkboxes moved back to the top bar, next to the search boxes.
- **Faster.** Work that ran once per event now runs once per burst. A loot or bag move counts the bags and the bank once instead of once per bag. Item counts read the bags once per frame instead of once per item, so Browse with hundreds of rows no longer walks your bags hundreds of times per repaint. Guild members logging in or out no longer rebuild the order book. The status line no longer scans the whole journal twice a second. The shared journal file (SuperWoW) no longer re-encodes every event every 5 seconds. The money you have tied up in orders is worked out once per repaint, and Supplies plans a kit in one pass over your orders. What EGM shows and sends is unchanged.

## 0.3.0 - 2026-12-15 (guild bank)

- **Browse: a detail panel under the list.** Select a row to see the item large (hover the icon for its tooltip), its stock and time left, and the price worked out line by line: on Guild Bank rows the AH median, your rank's discount and what you pay each, then the total. Choose the amount with the box, - and + (Shift: 5 at a time), or 1 / 5 / Stack / Max. Every part of the panel, every column header and the message line explain themselves on hover. Columns renamed: "Your Price" and "Action".

- **Guild bank mailbox autopilot** (Options > Guild Bank "Run the mailbox by itself", or `/egm bank auto on`; only on the guild bank). At an open mailbox, with no click: takes the gold and the mails without C.O.D. (a C.O.D. sent to the bank is never paid), delivers every purchase reserved for the bank that it has in its bags by C.O.D., and sends each buyer it delivered to one mail listing their orders with the bank. New purchases and new mail start it again while the mailbox stays open. `/egm bank status` lists what it could not deliver and why; `/egm bank run` tries again. With SuperWoW it writes `imports/egm_bank_status.txt` after each round for the program that runs the bank account.

- **Guild bank listings.** Mark a character as the guild bank (Options > Guild Bank, or `/egm bank on`). Its listings carry a discount per guild rank (`/egm bank rank <0-9> <percent>`, at most 90%); every member pays the price of their own rank, worked out from their guild roster. The buy dialog and the tooltip say the discount.
- **Only named characters are the guild bank.** An officer writes a line `EGM bank: Name, Name` in the guild's Guild Information. Every client ignores rank discounts on anyone else's listings (they show as a normal For Sale at the full price), so no member can pose as the bank. The Guild Bank options only show on a named character; `/egm bank` lists the named ones.
- The rank discounts are shared by every character on the account in the same guild: set them once, and all bank characters list at the same prices. Discounts set on one character before this change move over by themselves.
- `/egm bank list <item> <qty> [24|48|168]` lists at the **median of aux's daily AH minimums** (up to 11 days; needs 3 days, the newest at most 3 days old). `/egm bank price <item>` shows it per rank.
- A purchase counts only at the full price or a listed discount no bigger than the buyer's rank gets, so nobody can buy at a better rank's price. Buying is refused while the roster is still loading.
- Members need this version to buy at their rank price; older versions see bank listings at the full price only.

- **Browse tab.** A **Guild Bank (n)** view lists what the bank sells. Bank rows have a green "Bank" tag, show "Guild Bank" as the player and "Open" as the status (the bank serves orders on its next run, so "Online only" keeps them), and show your rank discount next to the price ("1g 02s -15%"). Selecting one shows the AH median it is based on.
- The filter checkboxes moved to the left column, under the views; the search boxes are wider. Each type has its own color (Wanted gold, For Sale white, Bank green, Crafting blue). The "You can" column stays empty when there is nothing to do, instead of showing "-".

## 0.2.1 - 2026-11-29

- **Supplies: the kit name is kept.** A typed name was only saved with Enter; clicking New Kit replaced it with "New Kit 2". Now whatever you do next saves it, and there is a **Rename** button.
- **Supplies: goods that are only ordered are no longer called "Fully stocked"**; the line says how many items are ordered and not here yet.
- The hint of an empty kit no longer lies over the search results.

## 0.2.0 - 2026-11-29

- **Seven tabs**: Browse, Buy, Sell, Craft, Supplies, Statistics, Options. Create Order and My Orders became Buy and Craft, the options window became a tab.
- **Browse** is the whole market: buy orders, items for sale and crafting requests in one list (own ones greyed out), with type, player, amount and what you can do. The views All, Buy Orders, For Sale, Crafting and Incoming C.O.D. replace Matching/All Orders; the filters work in every view and the last view is remembered. Deliver and Buy never share a spot; a double click does nothing.
- **Sell**: list items you sell (price, amount, 24 h / 48 h / 7 days). A guildmate buys any amount; that becomes an order reserved for you at your price. Change or cancel your listings; purchases beyond the listed amount (two buyers at the same moment) are marked; My Sales lists everything you sold. Deliver works right there.
- **Counter-offers**: offer another unit price or a part of the quantity on a guildmate's order. The buyer accepts, declines or ignores it (it lapses after 3 days). Accept asks first with seller, amount, unit price, sum, your own price and materials, and only accepts exactly that.
- **Change orders**: unit price, the amount still wanted and the duration of an open order. Deliveries already on their way stay valid.
- **Craft**: ask for an item to be made; the crafter brings the materials, or you send them (the price is then the crafting fee). Three lists (My Requests, You Can Craft, My Jobs), the steps of every request, whose turn it is, and one button for the next step: Claim, Accept, Send Materials (from the crafter's recipe, read from their profession window), Deliver, Pay C.O.D. Only who knows the recipe can claim; a request without your materials may be delivered by whoever has the finished item.
- **Blocked: What Now?**: when you cannot place orders, the order buttons say so and open an explanation: every reason, when it ends by itself, and how to end it now (Show Mail, Whisper).
- **Got Paid** replaces Mark Received: a payment ErrorGuildMarket did not notice is confirmed by the seller who got the gold (Sell, Craft), no longer by the buyer.
- Fixed: a C.O.D. mail you saw but let expire blocked your new orders for good, and its gold stayed reserved in the budget. Both end once it has gone back. Only a mail that ErrorGuildMarket found Verified blocks at all.
- Returning a verified delivery blocks new orders for 7 days (before: for good). Paying a new delivery of it from the same seller ends it at once.
- A payment names the mail's sender, amount and C.O.D.; that seller's delivery counts, also when somebody else announced the same shipment. Older versions ignore the new fields.
- Got Paid needs a delivery the buyer saw with the announced amount and C.O.D.; a copied mail subject no longer changes which delivery counts.
- Fixed: Pay Verified paid only one mail per press (the client takes one at a time); the mails are now paid one after the other.
- **Supplies**: save item kits under any name. Restock places guild buy orders for exactly what is missing in your bags (optionally the bank), minus what you already ordered. Prices: the kit's own, else your last price, else the AH price (aux).
- **Statistics** rebuilt: guild and you side by side with case counts, filter by group of goods and profession and by time, price history, my cases. Changed orders are not counted as cancelled, partial deliveries count, a payment nobody reported is "unknown". No rankings except who trades most.
- **Payments**: recognized as soon as the gold leaves, kept over a closed mailbox, a logout or a crash, and never guessed. The seller's "COD Payment" mail confirms a payment the buyer's client could not report.
- **AH price** (aux) noted with new orders and listings, for the comparison in the statistics.
- **Questions** before everything that binds gold, goods or a promise; when the facts change while the question is open, nothing is done.
- **Buttons** that are grey say why in their tooltip. **Counters** on the tabs show what waits for you (entries forged in your name do not count).
- **Tooltips**: explanations can be switched off; guild market numbers by option or with Shift; what the guild sells shows in item tooltips.
- **Chat notices**: new guild orders you can deliver from bags or bank (or craft), offers on your orders, answers to your offers, purchases from your listings, materials sent to you. Each can be switched off in the options.
- **Relist**: an expired order can be ordered again, by default only the part that was never delivered.
- Fixed: a crafting fee was kept as the item's last price, so Restock could order the item at the fee.
- Characters on the same PC (other accounts included, needs SuperWoW) share the guild's order data through a local file.
- Limits: at most 200 open orders (and 200 purchases, 200 listings) per character; orders run at most 7 days; entries dated more than a day ahead or before the addon existed do not count. A forged date no longer keeps the sync status at "Syncing". One sending client can bring at most 5000 new entries at once (5000 per hour).
- Fixed: an order forged in your name by another client could be delivered and paid by Pay Verified or auto-pay. Orders in your name that this character did not create on this PC are never verified and do not use up your budget. An order id copied with another price, buyer or an earlier date no longer replaces the real order.
- Such an order can only be cancelled (not changed, relisted or accepted on), it does not count as ordered for Restock and does not block ordering. Pay on a mail that is not verified asks first, with the amount and the reason.
- Cancelling a crafting order after you sent the materials asks first.
- Fixed: Deliver could act on an order the filter had hidden; a filtered list could look empty after scrolling; dropping an equipped or vendor item on a form took the last bag item; large amounts of gold ran into the next column.
- Buttons at the bottom of My Orders, For Sale and Supplies fit the slots of the window.
- Fixed: an entry whose id was sent as a number stopped the order list from loading, also after a reload.
- Optional witness: a char that is nearly always online (e.g. a guild chat bot) can confirm or dispute entries that reach you through another player. Officers name it in the guild information with a line `EGM-Witness: Name`. Everything works without it: while it is offline or says nothing, entries count as before. What you heard from a player directly always counts, and payment never relies on the witness.
- Stricter checks: deliveries, payments and purchases only count when they fit their order; an order whose item name does not match the item is not delivered; a C.O.D. that does not fit the order can no longer close it or block the buyer; a warning names entries in your name that this character did not create.
- Fixed: Pay Verified and auto-pay could pay two deliveries that together exceed the order.
- Fixed: after a reload while a mail was under way, Retry offered that mail again.
- Fixed: an order that ran out was still shown as open until the next event; changing it then created an already expired order.
- Materials sent for a crafting order give the crafter 48 hours from that moment.
- Fixed: ids of orders and deliveries could repeat when one character created more than 36 within one second (a restock of many items could lose an order with "Could not store the order").
- Compatibility: 0.2.0 syncs with 0.1.x. Older versions keep seeing all buy orders, edits and purchases as normal orders and stay in sync; offers, listings and material notes are only seen and synced by 0.2.0.

## 0.1.12 - 2026-11-28

- Fixed: a buyer who returned a duplicate delivery was blocked from creating orders for good ("You returned a verified C.O.D. delivery"). A return no longer blocks when the buyer had already paid an earlier delivery of the same order, or the order was already filled.
- Fixed: an unrelated error while a delivery mail was on its way (for example "Unknown unit." from a macro, full bags) marked the mail as failed although it arrived, so the order stayed open and could be delivered twice. Only mail errors stop a delivery now.
- The buyer's addon reports the quantity and C.O.D. of each delivery it sees; a delivery whose announcement is missing still counts for the order, so nobody delivers it again.
- Create Order: Quantity starts at 1, or at the quantity you last ordered for that item.
- Item names show their quality colour in Browse, Incoming C.O.D., My Orders and the chosen item in Create Order.
- The version shown in chat, in the options and announced to guildmates is right again (0.1.11 still said 0.1.10).

## 0.1.11 - 2026-11-17

- Create Order shows the Auction House price (optional aux-addon data, no scan needed): lowest unit buyout seen today, else the last known daily minimum with its age. Click it to fill Unit Price; search results get an "AH Price" column; tooltips list source, age and record count.

## 0.1.10 - 2026-11-10

- Restore 0.1.8 journal acceptance for large and fractional quantities; reject non-finite numeric fields only in addition to the original rules. Large saved orders and their shipments/payments survive loading and replay.
- Keep the 12-mail preview cap and inbox throttle; previews and tooltips now count all mails correctly.
- Refuse new orders above the WoW money limit (2147483647 copper), and refuse both planning and delivery when a stack C.O.D. exceeds that limit.

## 0.1.9 - 2026-11-10

- mailbox freeze: inbox scan throttled to once per second (MAIL_INBOX_UPDATE storm when reading mails past page 1); diagnosis by a guild member
- Reject orders and shipments with quantities outside the finite integer range 1..10000, or non-finite/negative prices and C.O.D. amounts, including numeric strings received through guild sync. Log invalid amounts once when debug is enabled.
- Limit shipment previews to 12 stacks; Browse summarizes further mails with "+N more", preventing oversized quantities from freezing the client.

## 0.1.8 - 2026-11-08

- Delivering works next to other mail addons that replace the game's attach function without keeping the original ("Could not attach item (refused by the client)"): ErrorGuildMarket now uses the game's own functions, saved when it loads.

## 0.1.7 - 2026-11-08

- Renamed to ErrorGuildMarket: addon list, window and options titles, tooltips and chat messages. Commands keep the short form (`/egm`); the folder stays `EGM`, so saved data carries over.
- The window no longer opens by itself at the mailbox. Option "Open with the mailbox" is off by default and switched off once for existing characters; turn it on in the options to get the old behaviour.
- Delivering: soulbound copies of an item are skipped (they can never be mailed); when only soulbound copies are left the message says so.
- "Could not attach item" now carries the game's own reason (for example "You can't mail soulbound items.") instead of the bare text.

## 0.1.6 - 2026-11-08

- Sync status in the bottom-left box of the window: "In sync", "Syncing: N missing" or "Alone - synced 3h ago". The tooltip shows how many entries you hold, how old the newest one is, when the last full sync with a guildmate was, and warns that orders or payments may be missing while nobody with EGM is online.
- Statistics: the "Volume - All Time" label in the bottom bar is gone (the selected buttons on the left already show it); the box now holds the sync status.

## 0.1.5 - 2026-11-06

- Create Order: duration 7 days in addition to 24 and 48 hours; time left of 48 hours and more reads in days ("6d 23h").
- Statistics: a left filter list like Browse (Volume / Fulfillment / Payment, All Time / 30 Days / 7 Days); the bottom bar shows the current choice and Close.
- Deliver and Retry ask first and say exactly what is sent (quantity, item, buyer, total C.O.D., number of mails); option "Confirm before delivering" (on by default).
- My Orders: Mark Received and Cancel Remaining explain themselves on hover, also while they are greyed out.
- Browse: clicking the deliver quantity selects it, so typing replaces the prefilled maximum.

## 0.1.4 - 2026-11-06

- Item tooltips list the open guild orders of the item: total open, best unit price and buyer, plus the top three orders (your own are marked). Works in bags, bank, character, loot, vendor, auction, trade, mail, crafting and chat links. Option "Show guild orders in item tooltips" (on by default).

## 0.1.3 - 2026-11-06

- Browse: the Deliv., Payout and Expires columns are shown (they stayed empty before).
- Browse: your own orders are marked "Yours" and are never deliverable (you cannot mail yourself); "Deliverable only" hides them.
- Browse: an order you cannot deliver right now shows its total value in grey under Payout.
- Options window: the empty slots of the bottom bar show the version and the buttons Defaults and Reset.

## 0.1.2 - 2026-11-06

- Options window in the Auction House style, with a UI scale slider (0.7 to 1.3, saved, applied live).
- Mailbox full: a refused delivery shows "Mailbox Full" and the rejected stack is taken out of the send slot.
- Orders can be cancelled while deliveries are in transit. Deliveries sent before the cancel stay valid, later ones are a mismatch.
- The window that the mailbox opened closes with the mailbox; a window you opened yourself stays open.
- Data is guild-scoped: orders and history are stored per realm and guild. A character without a guild has no market ("Join a guild to use EGM"). Orders of players who are not guild members are hidden, and nothing is relayed before the guild roster is known.

## 0.1.1 - 2026-11-05

- The trace export only runs with `/egm debug`.
- Create Order: delivery note at the bottom of the result list, 13 result rows.
- Inbox: the client's "(COD)" subject prefix is stripped so C.O.D. deliveries are recognized.
- Paying or returning a C.O.D. through the normal mailbox is recorded; "Mark Received" in My Orders for deliveries paid before EGM saw them.
- Statistics: meter layout with class colors, ranks and tooltips; online status updates at once.
- Fixes: addon messages no longer contain a bare pipe (WoW refused them), attaching works with other mail addons, item icon and stack size read in the 1.12 order.

## 0.1.0 - 2026-11-05

- First version: guild buy orders with C.O.D. delivery, event journal with guild sync, C.O.D. mail queue and inbox validation, Auction House style window with Browse, Create Order, My Orders and Statistics, minimap button and options.
