-- Quest shopping list: builds an Auctionator list from the quest log and shows the
-- estimated cost in a window. Each character's list is kept for the whole account, so
-- another character can view it and buy for them. Minimap button or /qshop.
-- Rule: only leave an item out when we know it is not needed, or that neither the
-- auction house (at the last scan) nor a vendor sells it. Unchecked items are kept.
local ADDON = "QuestShop"
local LIST = "Quest Items"
-- A full scan on this realm records about 7,000 items; ordinary browsing records
-- far fewer. Below this the scan is treated as incomplete and nothing is filtered.
local MIN_SCANNED = 2000

local ItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local ItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local ItemInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local ItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local Coins = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
local NO_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local ROW = 20

-- Defined with the window further down.
local refresh, window, chooser
-- Character keys are "Name-Realm": the one logged in, and the one the window shows.
local me, viewing

local function say(msg)
  print("|cff33ff99QuestShop|r: " .. msg)
end

local function mine()
  return viewing == me
end

local function saved()
  local char = QuestShopDB.chars[viewing]
  return char and char.last
end

-- Forever names are a first name and a surname, and UnitName gives the surname where
-- other clients give the realm. First names are shared, so a key needs both.
local function fullName()
  local first, surname = UnitName("player")
  if type(surname) == "string" and surname ~= "" and not first:find(" ", 1, true) then
    return first .. " " .. surname, first
  end
  return first, first
end

local function store(last)
  local _, class = UnitClass("player")
  QuestShopDB.chars[me] = { name = (fullName()), realm = GetRealmName(), class = class, last = last }
end

-- Only this character can be missing from the saved ones.
local function charName(key)
  local char = QuestShopDB.chars[key]
  if not char then return (fullName()) end
  if char.realm ~= GetRealmName() then return char.name .. " (" .. char.realm .. ")" end
  return char.name
end

local function coloured(key)
  local char = QuestShopDB.chars[key]
  local class = char and char.class or select(2, UnitClass("player"))
  local colour = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  return colour and ("|c" .. colour.colorStr .. charName(key) .. "|r") or charName(key)
end

-- Objective text is "0/8 Linen Cloth" or "Linen Cloth: 0/8" depending on client.
local function itemName(text)
  if not text then return nil end
  text = text:gsub("\239\188\154", ":") -- Chinese clients write a full-width colon
  local name = text:match("^%s*%d+%s*/%s*%d+%s+(.-)%s*$")
    or text:match("^%s*(.-)%s*:%s*%d+%s*/%s*%d+%s*$")
  if name and name ~= "" then return name end
end

-- Bind on pickup (1) and quest bound (4) cannot be on the auction house.
-- Unknown items (client has not seen them) are kept.
local function unsellable(name)
  local bind = select(14, ItemInfo(name))
  return bind == 1 or bind == 4
end

-- Item ID for an objective: Questie's database first, then the client's item cache.
local function itemID(name, questIDs)
  local db = LibQuestieDB
  if db then
    for _, questID in ipairs(questIDs) do
      local objectives = db.Quest.Get(questID, "objectives")
      for _, entry in pairs(objectives and objectives[3] or {}) do
        if db.Item.Get(entry[1], "name") == name then return entry[1] end
      end
    end
  end
  return (ItemInstant(name))
end

local function dayOf(stamp)
  return math.floor((stamp - Auctionator.Constants.SCAN_DAY_0) / 86400)
end

local function scanStamp()
  local state = Auctionator.SavedState or {}
  return math.max(state.TimeOfLastBrowseScan or 0, state.TimeOfLastReplicateScan or 0)
end

-- Auctionator stores one price record per item per day. Returns the maximum age in
-- days an item may have to count as seen at the last scan, or nil plus the reason
-- when there is no usable scan to compare against.
local function lastScan()
  local stamp = scanStamp()
  if stamp == 0 then return nil, "No auction scan on record" end

  local scanDay = dayOf(stamp)
  -- The timestamp is set when a scan starts, so check that it recorded a full set.
  local recorded = 0
  for _, entry in pairs(Auctionator.Database and Auctionator.Database.db or {}) do
    if type(entry) == "table" and entry.h then
      for day in pairs(entry.h) do
        if tonumber(day) >= scanDay then
          recorded = recorded + 1
          if recorded >= MIN_SCANNED then
            return dayOf(time()) - scanDay, nil, stamp
          end
          break
        end
      end
    end
  end
  return nil, "The last auction scan looks incomplete"
end

-- Vendors from Questie's database that will deal with this character, local zone first.
local function vendorsFor(id)
  local db, found = LibQuestieDB, {}
  if not (db and id) then return found end
  local letter = UnitFactionGroup("player") == "Horde" and "H" or "A"
  for _, npc in pairs(db.Item.Get(id, "vendors") or {}) do
    local friendly = db.Npc.Get(npc, "friendlyToFaction")
    local name = db.Npc.Get(npc, "name")
    if name and (not friendly or friendly:find(letter)) then
      local area = db.Npc.Get(npc, "zoneID")
      found[#found + 1] = {
        name = name,
        kind = db.Npc.Get(npc, "subName"),
        zone = area and area > 0 and C_Map.GetAreaInfo(area) or "Unknown zone",
      }
    end
  end
  local here = GetRealZoneText()
  table.sort(found, function(a, b)
    if (a.zone == here) ~= (b.zone == here) then return a.zone == here end
    if a.zone ~= b.zone then return a.zone < b.zone end
    return a.name < b.name
  end)
  return found
end

-- Per-unit buy price Auctionator recorded when the vendor was last opened.
local function vendorPrice(id)
  local listed = id and LibQuestieDB and LibQuestieDB.Item.Get(id, "vendors")
  if listed and next(listed) and #vendorsFor(id) == 0 then return nil end
  local price = id and Auctionator.API.v1.GetVendorPriceByItemID(ADDON, id)
  if price and price > 0 then return math.ceil(price) end
end

-- Current auction price, plus true when a price exists but the item has gone.
local function auctionPrice(id, maxAge)
  local price = id and Auctionator.API.v1.GetAuctionPriceByItemID(ADDON, id)
  if price and maxAge then
    local age = Auctionator.API.v1.GetAuctionAgeByItemID(ADDON, id)
    if not age or age > maxAge then return nil, true end
  end
  return price
end

local function questsFor(item)
  local seen, out = {}, {}
  for index, id in ipairs(item.questIDs) do
    if not seen[id] then
      seen[id] = true
      out[#out + 1] = { id = id, title = item.quests[index] }
    end
  end
  return out
end

local function scan()
  local items, order = {}, {}
  local unread, collapsed, read = 0, false, 0
  local entries, total = C_QuestLog.GetNumQuestLogEntries()

  for index = 1, entries do
    local info = C_QuestLog.GetInfo(index)
    if info and info.isHeader then
      collapsed = collapsed or info.isCollapsed
    elseif info then
      read = read + 1
      local objectives = C_QuestLog.GetQuestObjectives(info.questID)
      if not objectives then unread = unread + 1 end
      for _, objective in ipairs(objectives or {}) do
        if objective.type == "item" then
          local name = itemName(objective.text)
          if name then
            local item = items[name]
            if not item then
              item = { name = name, required = 0, have = 0, quests = {}, questIDs = {} }
              items[name] = item
              order[#order + 1] = item
            end
            item.required = item.required + (objective.numRequired or 0)
            item.have = math.max(item.have, objective.numFulfilled or 0)
            item.quests[#item.quests + 1] = info.title
            item.questIDs[#item.questIDs + 1] = info.questID
          else
            unread = unread + 1
          end
        end
      end
    end
  end

  -- A closed heading only matters if it actually hid quests from this read.
  local missing
  if total then
    if read < total then missing = "Only read " .. read .. " of " .. total .. " quests." end
  elseif collapsed then
    missing = "A quest log heading is closed."
  end

  return order, unread, missing
end

local function names(list)
  local seen, out = {}, {}
  for _, name in ipairs(list) do
    if not seen[name] then
      seen[name] = true
      out[#out + 1] = name
    end
  end
  return table.concat(out, ", ")
end

local function run()
  viewing = me -- an update always reads, and shows, this character
  local order, unread, missing = scan()
  local searches, wanted, skipped, absent, unchecked = {}, {}, {}, {}, {}
  local maxAge, noScan, stamp = lastScan()
  local fromVendor = 0

  table.sort(order, function(a, b) return a.name < b.name end)

  for _, item in ipairs(order) do
    -- Totalled across quests, so bag stock is only subtracted once.
    local need = item.required - math.max(item.have, ItemCount(item.name) or 0)
    if need > 0 then
      local id = itemID(item.name, item.questIDs)
      local age = id and maxAge and Auctionator.API.v1.GetAuctionAgeByItemID(ADDON, id)
      local bound = unsellable(id or item.name)
      local gone = id and maxAge and (not age or age > maxAge)
      local onAH = not bound and not gone
      local vendor = vendorPrice(id)
      -- "No vendor sells it" only means something for an item the database knows.
      local known = LibQuestieDB and id and LibQuestieDB.Item.Get(id, "name")
      if not onAH and not vendor and #vendorsFor(id) == 0 and (bound or known) then
        if bound then
          skipped[#skipped + 1] = item.name
        else
          absent[#absent + 1] = item.name
        end
      else
        local entry = {
          name = item.name, id = id, need = need, onAH = onAH,
          quests = names(item.quests), questList = questsFor(item),
        }
        local auction = onAH and auctionPrice(id, maxAge)
        -- Search the auction house unless a vendor is known to be as cheap.
        if onAH and not (vendor and auction and vendor <= auction) then
          if maxAge and not id then unchecked[#unchecked + 1] = item.name end
          entry.search = Auctionator.API.v1.ConvertToSearchString(ADDON, {
            searchString = item.name,
            isExact = true,
            quantity = need,
          })
          searches[#searches + 1] = entry.search
        else
          fromVendor = fromVendor + 1
        end
        wanted[#wanted + 1] = entry
      end
    end
  end

  if #unchecked > 0 then
    say("Kept but could not check against the scan: " .. table.concat(unchecked, ", "))
  end
  if noScan then
    say(noScan .. ", so nothing was filtered by it. Scan at the auction house and run again.")
  elseif time() - stamp > 86400 then
    say("Last auction scan was " .. math.floor((time() - stamp) / 86400) .. " day(s) ago. Rescan for current results.")
  end
  if unread > 0 then
    say(unread .. " quest(s) or objective(s) not loaded yet, update again.")
  end
  if missing then
    say(missing .. " Open every heading in the quest log, then update again.")
  end

  -- An empty result only clears the old list when the whole log was read.
  if #wanted == 0 and (unread > 0 or missing) then
    say("Nothing found to buy so far. Any existing list was left as it is.")
    refresh("Nothing found yet, quest log not fully read. Update again.")
    return
  end

  Auctionator.API.v1.CreateShoppingList(ADDON, LIST, searches)
  QuestShopDB.listOwner = me
  store({
    items = wanted,
    absentNames = absent,
    boundNames = skipped,
    binned = 0,
    unread = unread,
    missing = missing,
    time = time(),
  })
  if #wanted == 0 then
    say("Nothing to buy. The '" .. LIST .. "' list has been emptied.")
  else
    say(#searches .. " item(s) saved to the Auctionator list '" .. LIST .. "', "
      .. fromVendor .. " to buy from a vendor.")
  end
  refresh()
end

local function text(parent, font, justify, width)
  local line = parent:CreateFontString(nil, "OVERLAY", font)
  line:SetJustifyH(justify)
  if width then
    line:SetWidth(width)
    line:SetWordWrap(false)
  end
  return line
end

-- Same route Questie uses on Forever: the pop-up detail frame leaves the map alone.
local function openQuest(questID)
  if InCombatLockdown() then
    say("Can't open a quest during combat.")
  elseif InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then
    say("Opening quests from here is off in controller mode.")
  elseif not C_QuestLog.GetLogIndexForQuestID(questID) then
    say("That quest is no longer in your log. Update the list.")
  elseif QuestUtil and QuestUtil.OpenQuestDetails then
    C_QuestLog.SetSelectedQuest(questID)
    QuestUtil.OpenQuestDetails(questID)
    if QuestLogPopupDetailFrame then QuestLogPopupDetailFrame:Raise() end
  else
    say("This client has no quest window to open.")
  end
end

-- A small titled frame under the anchor with one button per choice.
local function menu(frame, name, title, choices, anchor, x)
  if not frame then
    frame = CreateFrame("Frame", name, window, "BasicFrameTemplateWithInset")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    local heading = text(frame, "GameFontNormal", "CENTER")
    heading:SetPoint("TOP", 0, -5)
    heading:SetText(title)
    frame.buttons = {}
  end
  for index, choice in ipairs(choices) do
    local button = frame.buttons[index]
    if not button then
      button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
      button:SetSize(256, 22)
      button:SetPoint("TOP", 0, -30 - (index - 1) * 24)
      frame.buttons[index] = button
    end
    button:SetText(choice.label)
    button:SetScript("OnClick", function()
      frame:Hide()
      choice.pick()
    end)
    button:Show()
  end
  for index = #choices + 1, #frame.buttons do
    frame.buttons[index]:Hide()
  end
  frame:SetSize(280, 40 + #choices * 24)
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, 0)
  frame:Show()
  return frame
end

local function chooseQuest(row)
  local quests = row.item.questList
  if not quests then
    say("Press Update list once to link quests.")
    return
  end
  if chooser then chooser:Hide() end
  if #quests == 1 then
    openQuest(quests[1].id)
    return
  end
  local choices = {}
  for index, quest in ipairs(quests) do
    choices[index] = { label = quest.title, pick = function() openQuest(quest.id) end }
  end
  chooser = menu(chooser, "QuestShopChooser", "Which quest?", choices, row, 24)
end

-- Fills the Character drop-down: this one first, then every other with a saved list.
local function characterMenu(_, root)
  if chooser then chooser:Hide() end
  local keys = {}
  for key in pairs(QuestShopDB.chars) do
    if key ~= me then keys[#keys + 1] = key end
  end
  table.sort(keys)
  table.insert(keys, 1, me)
  for _, key in ipairs(keys) do
    local last = QuestShopDB.chars[key] and QuestShopDB.chars[key].last
    local label = coloured(key) .. "  (" .. (last and (#last.items .. " to buy") or "no list yet") .. ")"
    root:CreateRadio(label, function() return viewing == key end, function()
      viewing = key
      window.scroll:SetVerticalScroll(0)
      refresh()
      return MenuResponse and MenuResponse.CloseAll
    end, key)
  end
end

local function rowClick(row, button)
  if button == "RightButton" then
    local ok = pcall(Auctionator.API.v1.MultiSearchExact, ADDON, { row.item.name })
    if not ok then say("Open the auction house first to search it.") end
  elseif mine() then
    chooseQuest(row)
  else
    say("That quest is in " .. charName(viewing) .. "'s log, so it can't be opened here.")
  end
end

local function itemTooltip(row)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if row.item.id then
    GameTooltip:SetItemByID(row.item.id)
  else
    GameTooltip:SetText(row.item.name)
  end
  GameTooltip:AddLine("Wanted by: " .. row.item.quests, 1, 0.82, 0, true)
  if mine() then
    GameTooltip:AddLine("Click: open quest. Right-click: search the auction house.", 0.6, 0.6, 0.6, true)
  else
    GameTooltip:AddLine("You're carrying " .. (ItemCount(row.item.id or row.item.name) or 0) .. ".", 1, 1, 1)
    GameTooltip:AddLine("Right-click: search the auction house.", 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

local function sourceTooltip(cell)
  local item = cell.row.item
  local maxAge = lastScan()
  local auction, gone
  if item.onAH ~= false then auction, gone = auctionPrice(item.id, maxAge) end
  local absent = item.onAH == false or gone or (item.id and maxAge)
  local vendor = vendorPrice(item.id)
  local sellers = vendorsFor(item.id)
  GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
  GameTooltip:SetText("Where to buy " .. item.name)
  GameTooltip:AddDoubleLine("Auction house", auction and Coins(auction) or (absent and "not listed" or "unknown"), 1, 1, 1, 1, 1, 1)
  if vendor or #sellers > 0 then
    GameTooltip:AddDoubleLine("Vendor", vendor and Coins(vendor) or "price unknown", 1, 1, 1, 1, 1, 1)
    for index = 1, math.min(#sellers, 6) do
      local seller = sellers[index]
      local label = seller.kind and (seller.name .. " <" .. seller.kind .. ">") or seller.name
      GameTooltip:AddDoubleLine(label, seller.zone, 0.4, 1, 0.4, 0.8, 0.8, 0.8)
    end
    if #sellers > 6 then GameTooltip:AddLine("and " .. (#sellers - 6) .. " more", 0.6, 0.6, 0.6) end
    if not vendor then
      GameTooltip:AddLine("Open the vendor once and Auctionator records the price.", 0.6, 0.6, 0.6, true)
    end
  else
    GameTooltip:AddLine("No vendor known to sell it.", 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

-- The Auctionator search for a saved row; nil if it is only bought from a vendor.
local function searchFor(entry)
  if entry.onAH ~= nil then return entry.search end
  -- saved by 1.2, which did not keep the search string
  return Auctionator.API.v1.ConvertToSearchString(ADDON,
    { searchString = entry.name, isExact = true, quantity = entry.need })
end

-- Auctionator has one list for the whole account, so another character's list has to
-- be copied into it before it can be searched in one go.
local function loadList()
  local last = saved()
  if not last then return end
  local searches = {}
  for _, entry in ipairs(last.items) do
    searches[#searches + 1] = searchFor(entry)
  end
  Auctionator.API.v1.CreateShoppingList(ADDON, LIST, searches)
  QuestShopDB.listOwner = viewing
  say(#searches .. " item(s) from " .. charName(viewing) .. "'s list saved to the Auctionator list '"
    .. LIST .. "', " .. (#last.items - #searches) .. " to buy from a vendor.")
end

-- Drop one row until the next update, from the window and the Auctionator list.
local function bin(item)
  local last = saved()
  if not last then return end
  for index, entry in ipairs(last.items) do
    if entry == item then
      table.remove(last.items, index)
      last.binned = (last.binned or 0) + 1
      local search = searchFor(entry)
      -- Leave Auctionator alone when its list is some other character's.
      if search and QuestShopDB.listOwner == viewing then
        pcall(Auctionator.API.v1.DeleteShoppingListItem, ADDON, LIST, search)
      end
      break
    end
  end
  GameTooltip:Hide()
  refresh()
end

local function hideTooltip() GameTooltip:Hide() end

local function makeRow(index)
  local row = CreateFrame("Button", nil, window.list)
  row:SetSize(598, ROW)
  row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 2, 0)
  row.name = text(row, "GameFontHighlightSmall", "LEFT", 200)
  row.name:SetPoint("LEFT", 24, 0)
  row.need = text(row, "GameFontHighlightSmall", "RIGHT", 40)
  row.need:SetPoint("LEFT", 226, 0)
  row.from = CreateFrame("Button", nil, row)
  row.from.row = row
  row.from:SetSize(80, ROW)
  row.from:SetPoint("LEFT", 278, 0)
  row.from.label = text(row.from, "GameFontHighlightSmall", "LEFT", 80)
  row.from.label:SetPoint("LEFT", 0, 0)
  row.each = text(row, "GameFontHighlightSmall", "RIGHT", 100)
  row.each:SetPoint("LEFT", 362, 0)
  row.total = text(row, "GameFontHighlightSmall", "RIGHT", 100)
  row.total:SetPoint("LEFT", 468, 0)
  row.remove = CreateFrame("Button", nil, row)
  row.remove:SetSize(16, 16)
  row.remove:SetPoint("LEFT", 576, 0)
  row.remove:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
  row.remove:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight", "ADD")
  row.remove:SetScript("OnClick", function() bin(row.item) end)
  row.remove:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Remove until the next update")
    GameTooltip:Show()
  end)
  row.remove:SetScript("OnLeave", hideTooltip)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", rowClick)
  row:SetScript("OnEnter", itemTooltip)
  row:SetScript("OnLeave", hideTooltip)
  row.from:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.from:SetScript("OnClick", function(self, button) rowClick(self.row, button) end)
  row.from:SetScript("OnEnter", sourceTooltip)
  row.from:SetScript("OnLeave", hideTooltip)
  return row
end

local function ago(stamp)
  local seconds = time() - stamp
  if seconds < 90 then return "just now" end
  if seconds < 3600 then return math.floor(seconds / 60) .. " min ago" end
  if seconds < 86400 then return math.floor(seconds / 3600) .. " h ago" end
  return math.floor(seconds / 86400) .. " day(s) ago"
end

local function footer(last, maxAge, note)
  local stamp = scanStamp()
  if stamp == 0 then
    window.scanLine:SetText("|cffff4040No auction scan yet. Scan at the auction house for prices.|r")
  elseif not maxAge then
    window.scanLine:SetText("|cffff4040Last auction scan looks unfinished, so prices may be old. Scan again.|r")
  else
    window.scanLine:SetText("Auction prices from your scan " .. ago(stamp) .. ".")
  end

  local line, warning = "", ""
  if last then
    line = (mine() and "List" or charName(viewing) .. "'s list,") .. " updated " .. ago(last.time) .. "."
    local out = {}
    local bound, absent = #(last.boundNames or {}), #(last.absentNames or {})
    if bound > 0 then out[#out + 1] = bound .. " quest-only (can't be bought)" end
    if absent > 0 then out[#out + 1] = absent .. " not for sale" end
    if (last.binned or 0) > 0 then out[#out + 1] = last.binned .. " binned" end
    if #out > 0 then line = line .. " Left off: " .. table.concat(out, ", ") .. "." end
    if not mine() then
      if (last.unread or 0) > 0 or last.missing then
        warning = "That list may be incomplete. Press Update list while on " .. charName(viewing) .. "."
      end
    elseif (last.unread or 0) > 0 then
      warning = "Some quests had not loaded, so items may be missing. Press Update list again."
    elseif last.missing then
      warning = last.missing .. " Open every quest log heading, then press Update list."
    end
  end
  window.listLine:SetText(line)
  window.warning:SetText("|cffff4040" .. (note or warning) .. "|r")
end

local function leftOffTooltip(self)
  local last = saved()
  if not last then return end
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:SetText("Left off the list")
  for _, group in ipairs({ { "Quest-only, can't be bought", last.boundNames },
    { "Not on the auction house or a vendor", last.absentNames } }) do
    if group[2] and #group[2] > 0 then
      GameTooltip:AddLine(group[1], 1, 0.82, 0)
      GameTooltip:AddLine(table.concat(group[2], ", "), 1, 1, 1, true)
    end
  end
  GameTooltip:Show()
end

-- Prices are read when the window is drawn, so they follow the latest scan.
function refresh(note)
  if not window or not window:IsShown() then return end
  if chooser then chooser:Hide() end
  window.character:GenerateMenu() -- redraws the name and count in the box
  window.update:SetText(mine() and "Update list" or "Use in Auctionator")
  local last = saved()
  local items = last and last.items or {}
  local sum, unpriced = 0, 0
  local maxAge = lastScan()

  for index, item in ipairs(items) do
    local row = window.rows[index] or makeRow(index)
    window.rows[index] = row
    local auction, gone = nil, item.onAH == false
    if item.onAH ~= false then auction, gone = auctionPrice(item.id, maxAge) end
    local vendor = vendorPrice(item.id)
    local sold = vendor or #vendorsFor(item.id) > 0
    local price, source, missing
    if vendor and (not auction or vendor <= auction) then
      price, source = vendor, "|cff40ff40Vendor|r"
    elseif auction then
      price = auction
      source = sold and "|cffffd100AH/Vendor?|r" or "AH"
    elseif sold then
      source, missing = "|cff40ff40Vendor|r", "unknown"
    else
      source, missing = "AH", gone and "not on AH" or "no price"
    end
    row.item = item
    row.icon:SetTexture(item.id and ItemIcon(item.id) or NO_ICON)
    row.name:SetText(item.name)
    row.need:SetText(item.need)
    row.from.label:SetText(source)
    row.each:SetText(price and Coins(price) or missing)
    row.total:SetText(price and Coins(price * item.need) or "-")
    if price then
      sum = sum + price * item.need
    else
      unpriced = unpriced + 1
    end
    row:Show()
  end
  for index = #items + 1, #window.rows do
    window.rows[index]:Hide()
  end
  window.list:SetHeight(math.max(1, #items * ROW))

  if not last then
    window.empty:SetText("Press Update list to read your quest log.")
  elseif #items == 0 then
    window.empty:SetText("Nothing to buy.")
  else
    window.empty:SetText("")
  end

  local total = (maxAge and "Estimated total: " or "Total from old prices: ") .. Coins(sum)
  if unpriced > 0 then
    total = total .. "  (+ " .. unpriced .. " without a price)"
  end
  window.total:SetText(total)
  local money = GetMoney()
  window.money:SetText("Your money: " .. Coins(money)
    .. (sum > money and "  |cffff4040short " .. Coins(sum - money) .. "|r" or ""))

  footer(last, maxAge, note)
end

local function makeWindow()
  window = CreateFrame("Frame", "QuestShopFrame", UIParent, "BasicFrameTemplateWithInset")
  window:Hide()
  window:SetSize(640, 486)
  window:SetFrameStrata("MEDIUM") -- so an opened quest can sit above it
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relative, x, y = self:GetPoint()
    QuestShopDB.pos = { point, relative, x, y }
  end)
  local pos = QuestShopDB.pos
  if pos then
    window:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    window:SetPoint("CENTER")
  end
  tinsert(UISpecialFrames, "QuestShopFrame") -- Escape closes it

  local title = text(window, "GameFontNormal", "CENTER")
  title:SetPoint("TOP", 0, -5)
  title:SetText("QuestShop")

  local who = text(window, "GameFontNormalSmall", "LEFT")
  who:SetPoint("TOPLEFT", 14, -34)
  who:SetText("Character:")
  -- The game's own drop-down, so it looks and behaves like the others.
  window.character = CreateFrame("DropdownButton", nil, window, "WowStyle1DropdownTemplate")
  window.character:SetWidth(220)
  window.character:SetPoint("TOPLEFT", 82, -27)
  window.character:SetupMenu(characterMenu)

  for _, column in ipairs({ { "Item", 36, 200, "LEFT" }, { "Need", 238, 40, "RIGHT" },
    { "From", 290, 80, "LEFT" }, { "Each", 374, 100, "RIGHT" }, { "Total", 480, 100, "RIGHT" } }) do
    local head = text(window, "GameFontNormalSmall", column[4], column[3])
    head:SetPoint("TOPLEFT", column[2], -58)
    head:SetText(column[1])
  end

  local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 12, -76)
  scroll:SetPoint("BOTTOMRIGHT", -30, 116)
  window.list = CreateFrame("Frame", nil, scroll)
  window.list:SetSize(598, 1)
  scroll:SetScrollChild(window.list)
  window.scroll = scroll
  window.rows = {}

  window.empty = text(window, "GameFontDisable", "CENTER")
  window.empty:SetPoint("CENTER", 0, 20)
  local function footLine(font, y, width)
    local line = text(window, font, "LEFT", width)
    line:SetPoint("BOTTOMLEFT", 14, y)
    return line
  end
  window.total = footLine("GameFontNormal", 90, 460)
  window.money = footLine("GameFontHighlightSmall", 72, 460)
  window.scanLine = footLine("GameFontHighlightSmall", 46, 612)
  window.listLine = footLine("GameFontHighlightSmall", 30, 612)
  window.warning = footLine("GameFontHighlightSmall", 12, 612)

  local hover = CreateFrame("Frame", nil, window)
  hover:SetSize(612, 16)
  hover:SetPoint("BOTTOMLEFT", 14, 28)
  hover:EnableMouse(true)
  hover:SetScript("OnEnter", leftOffTooltip)
  hover:SetScript("OnLeave", hideTooltip)
  window.leftOff = hover

  local update = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
  update:SetSize(140, 24)
  update:SetPoint("BOTTOMRIGHT", -14, 72)
  update:SetScript("OnClick", function()
    if mine() then run() else loadList() end
  end)
  update:SetScript("OnEnter", function(self)
    if mine() then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Copy this list to Auctionator")
    GameTooltip:AddLine("Replaces the '" .. LIST .. "' list, so you can search it all at once.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  update:SetScript("OnLeave", hideTooltip)
  window.update = update
  window:SetScript("OnHide", function()
    if chooser then chooser:Hide() end
    window.character:CloseMenu()
  end)
end

local function toggle()
  if not window then makeWindow() end
  if window:IsShown() then
    window:Hide()
  else
    window:Show()
    refresh()
  end
end

local function onLogin()
  local broker = LibStub("LibDataBroker-1.1"):NewDataObject(ADDON, {
    type = "launcher",
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    OnClick = function(_, button)
      if button == "RightButton" then run() else toggle() end
    end,
    OnTooltipShow = function(tooltip)
      tooltip:AddLine("QuestShop")
      tooltip:AddLine("Left-click: open the shopping list", 1, 1, 1)
      tooltip:AddLine("Right-click: update the list", 1, 1, 1)
    end,
  })
  QuestShopDB = QuestShopDB or {}
  QuestShopDB.minimap = QuestShopDB.minimap or {}
  QuestShopDB.chars = QuestShopDB.chars or {}
  local name, first = fullName()
  me = name .. "-" .. GetRealmName()
  viewing = me
  -- Up to 1.5.0 the key was the first name alone. Take that list over, unless its class
  -- shows it belongs to another character with the same first name.
  local was = first .. "-" .. GetRealmName()
  local entry = was ~= me and QuestShopDB.chars[was]
  if entry and entry.class == select(2, UnitClass("player")) then
    local function made(e) return e and e.last and e.last.time or 0 end
    local have = QuestShopDB.chars[me]
    -- The old key can be the newer one, after going back to 1.5.0 for a while.
    if not have or made(entry) > made(have) then
      entry.name = name
      QuestShopDB.chars[me] = entry
    end
    QuestShopDB.chars[was] = nil
    if QuestShopDB.listOwner == was then QuestShopDB.listOwner = me end
  end
  -- Up to 1.3 each character kept its own list; move it where the others can see it.
  if QuestShopCharDB and QuestShopCharDB.last then
    local old, have = QuestShopCharDB.last, saved()
    if not have or (old.time or 0) > (have.time or 0) then store(old) end
    QuestShopCharDB.last = nil
  end
  LibStub("LibDBIcon-1.0"):Register(ADDON, broker, QuestShopDB.minimap)
end

-- Saved variables exist by PLAYER_LOGIN, which keeps the button position.
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", onLogin)

SLASH_QUESTSHOP1 = "/qshop"
SlashCmdList["QUESTSHOP"] = function(message)
  if (message or ""):lower():match("update") then run() else toggle() end
end
