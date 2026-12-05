# QuestShop

An add-on for World of Warcraft: Forever. It reads your quest log and builds an
Auctionator shopping list of the items your quests still need, with an estimated cost.

## Features

- An Auctionator shopping list called **Quest Items**, made from your quest log
- Quantity, price each and an estimated total, shown next to your money
- Leaves off objectives you have finished or already carry in your bags
- Says whether to buy at the auction house or from a vendor
- Shows another character's list, so one character can buy for another
- Click a row to open the quest; right-click to search the auction house
- Minimap button

## Requirements

- [Auctionator](https://www.curseforge.com/wow/addons/auctionator) (required)
- QuestieDB (optional): finds item IDs more reliably and adds vendor names and zones

## Install

Install it from CurseForge, or unzip a release into
`World of Warcraft/_forever_/Interface/AddOns/` so that you have
`AddOns/QuestShop/QuestShop.toc`.

## Use

1. Run a scan at the auction house with Auctionator.
2. Left-click the minimap button, or type `/qshop`.
3. Press **Update list**. A right-click on the button, or `/qshop update`, does the same.
4. At the auction house, search the **Quest Items** list in Auctionator.

The red cross removes a row until the next update.

## Limits

- Without QuestieDB, items that bind when picked up are left off as quest-only, even
  if a vendor happens to sell them. Hover the footer to see what was left off.
- Prices are the cheapest unit price at your last scan, so buying many can cost more.
- A scan that records fewer than 2,000 items is treated as unfinished and nothing is
  filtered by it. A quiet realm may always be under that.
- Vendor prices are known only for vendors you have opened with Auctionator installed.
- Items in your bank are not counted.
- Only quest objectives that ask for an item are covered.
- Used in game on the English client only.

## Problems

Open an issue on this repository. Include the add-on version, your client language and
any error text.

## Development

The test runs the add-on against a mock of the game with Lua 5.1:

```
lua5.1 tests/test_qshop.lua QuestShop.lua
python3 build.py
```

`build.py` writes the upload zip to `dist/`.

## Credits and licence

Written with Claude Code assistance.

QuestShop is released under the MIT licence (see `LICENSE`). The libraries in `Libs/`
(LibStub, CallbackHandler-1.0, LibDataBroker-1.1, LibDBIcon-1.0) belong to their
authors and keep their own terms.
