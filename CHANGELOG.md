# Changelog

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
