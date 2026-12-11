-- Mock WoW + Auctionator harness: lua5.1 tests/test_qshop.lua QuestShop.lua
local NOW=100*86400+3600
function time() return NOW end
date=os.date
local log={{isHeader=true},{questID=1,title="A"},{questID=2,title="B"}}
local function item(n,have,req) return {type="item",text=have.."/"..req.." "..n,numRequired=req,numFulfilled=have} end
local obj={{item("Linen Cloth",0,10),item("Gone Thing",0,2),item("Thread",0,3),item("Salt",0,1),item("Flask",0,1)},
 {item("Linen Cloth",0,5),item("Wolf Heart",0,4),item("Quest Vial",0,2),item("Done Item",1,1),item("Mystery",0,3),item("Spice",0,2),{type="monster",text="0/3 Wolf",numRequired=3,numFulfilled=0}}}
local selected,opened,combat
C_QuestLog={GetNumQuestLogEntries=function() return #log end,GetInfo=function(i) return log[i] end,GetQuestObjectives=function(q) return obj[q] end,
 SetSelectedQuest=function(q) selected=q end,GetLogIndexForQuestID=function(q) if q==1 or q==2 then return q+1 end end}
QuestUtil={OpenQuestDetails=function(q) opened=q end}
function InCombatLockdown() return combat end
local ids={[10]="Linen Cloth",[11]="Gone Thing",[13]="Wolf Heart",[14]="Done Item",[15]="Thread",[16]="Salt",[17]="Flask",[18]="Quest Vial",[19]="Spice"}
local sellers={[15]={100},[16]={100,101,102},[18]={101},[19]={100}}
local npc={[100]={name="Zed",subName="Trade Supplies",zoneID=1,friendlyToFaction="A"},[101]={name="Amy",subName="General Goods",zoneID=2,friendlyToFaction="AH"},[102]={name="Orc",zoneID=1,friendlyToFaction="H"}}
LibQuestieDB={Quest={Get=function(q) if q==1 then return {[3]={{10},{11},{15},{16},{17}}} end return {[3]={{10},{13},{18},{14},{19}}} end},
 Item={Get=function(i,k) if k=="name" then return ids[i] end return sellers[i] end},Npc={Get=function(n,k) return npc[n][k] end}}
function UnitFactionGroup() return "Alliance" end
who="Alpha" function UnitName() return who,surname end function GetRealmName() return "Realm" end function UnitClass() return "Hunter","HUNTER" end
RAID_CLASS_COLORS={HUNTER={colorStr="ffaad372"}}
function GetRealZoneText() return "Zone2" end
C_Map={GetAreaInfo=function(a) return "Zone"..a end}
function GetItemInfo(n) if n==13 or n==18 then return 1,2,3,4,5,6,7,8,9,10,11,12,13,4 end end
function GetItemInfoInstant(n) if useInstant then for i,v in pairs(instant) do if v==n then return i end end end end
function GetItemIcon() return "icon" end
function GetCoinTextureString(c) return c.."c" end
function GetItemCount(i) return carried and carried[i] or 0 end
local money=100 function GetMoney() return money end
-- AH: 10 listed at 7; 11 gone; 15 listed 50 with vendor 20; 16 listed 5 with vendor 9; 17 listed 40; 19 listed 3, vendor price unknown
local ages={[10]=0,[11]=3,[15]=0,[16]=0,[17]=0,[19]=0}
local ah={[10]=7,[11]=999,[15]=50,[16]=5,[17]=40,[19]=3}
local vend={[15]=20,[16]=9,[18]=12.5}
local made,deleted,searched,ahOpen,button,handler
local function full(c) local db={suffixes=true} for i=1,c do db[tostring(1000+i)]={h={["100"]=5}} end return db end
Auctionator={Constants={SCAN_DAY_0=0},SavedState={TimeOfLastBrowseScan=NOW-600},Database={db=full(2000)},API={v1={
 ConvertToSearchString=function(_,t) assert(t.isExact) return t.searchString.."="..t.quantity end,
 CreateShoppingList=function(_,_,s) made={} for i,v in ipairs(s) do made[i]=v end end,
 DeleteShoppingListItem=function(_,_,s) deleted=s end,
 MultiSearchExact=function(_,n) if not ahOpen then error("closed") end searched=n[1] end,
 GetAuctionAgeByItemID=function(_,i) return ages[i] end,GetAuctionPriceByItemID=function(_,i) return ah[i] end,GetVendorPriceByItemID=function(_,i) return vend[i] end}}}
local tip={}
local function widget(kind)
 local w={scripts={},shown=true}
 return setmetatable(w,{__index=function(_,k)
  if k=="CreateFontString" or k=="CreateTexture" then return function() return widget(k) end end
  if k=="SetScript" then return function(s,n,f) s.scripts[n]=f if n=="OnEvent" then handler=f end end end
  if k=="SetText" or k=="SetTexture" then return function(s,v) rawset(s,"value",v) end end
  if k=="Show" then return function(s) s.shown=true end end
  if k=="Hide" then return function(s) s.shown=false if s.scripts.OnHide then s.scripts.OnHide(s) end end end
  if k=="IsShown" then return function(s) return s.shown end end
  if k=="SetupMenu" then return function(s,g) s.generator=g s:GenerateMenu() end end
  if k=="GenerateMenu" then return function(s) local radios={} s.generator(s,{CreateRadio=function(_,label,isSelected,pick,data) radios[#radios+1]={label=label,isSelected=isSelected,pick=pick,data=data} end})
    s.radios=radios s.value=nil for _,r in ipairs(radios) do if r.isSelected(r.data) then assert(not s.value) s.value=r.label end end end end
  if k=="CloseMenu" then return function(s) s.closed=true end end
  if k=="GetPoint" then return function() return "CENTER",nil,"CENTER",1,2 end end
  if k:match("^%u") then return function() end end
 end})
end
function CreateFrame(kind,name) local w=widget(kind) if name then _G[name]=w end return w end
UIParent={} UISpecialFrames={} tinsert=table.insert
GameTooltip={SetOwner=function() tip={} end,SetText=function(_,t) tip[#tip+1]=t end,SetItemByID=function() end,AddLine=function(_,t) tip[#tip+1]=t end,
 AddDoubleLine=function(_,a,b) tip[#tip+1]=a.." | "..b end,Show=function() end,Hide=function() end}
function LibStub(n) if n=="LibDataBroker-1.1" then return {NewDataObject=function(_,_,o) button=o return o end} end return {Register=function() end} end
SlashCmdList={}
local printed={} print_=print print=function(m) printed[#printed+1]=m end
dofile(arg[1]) handler()
button.OnClick(nil,"LeftButton") local w=QuestShopFrame assert(w.shown and w.empty.value:match("Press Update") and not made)
button.OnClick(nil,"RightButton")
local function row(n) for _,r in ipairs(w.rows) do if r.shown and r.item.name==n then return r end end end
local function list() table.sort(made) return table.concat(made,",") end
-- AH search list: vendor-cheaper (Thread) and vendor-only (Quest Vial) excluded
assert(list()=="Flask=1,Linen Cloth=15,Mystery=3,Salt=1,Spice=2",list())
assert(not row("Gone Thing") and not row("Wolf Heart") and not row("Done Item"))
local function check(n,from,each,total) local r=assert(row(n),n) assert(r.from.label.value:find(from,1,true),n.." from "..r.from.label.value) assert(r.each.value==each and r.total.value==total,n.." "..tostring(r.each.value).." "..tostring(r.total.value)) end
check("Linen Cloth","AH","7c","105c") check("Thread","Vendor","20c","60c") check("Salt","AH/Vendor?","5c","5c") check("Quest Vial","Vendor","13c","26c") check("Spice","AH/Vendor?","3c","6c") check("Mystery","AH","no price","-")
assert(w.total.value=="Estimated total: 242c  (+ 1 without a price)",w.total.value)
assert(w.scanLine.value=="Auction prices from your scan 10 min ago.",w.scanLine.value)
assert(w.listLine.value=="List updated just now. Left off: 1 quest-only (can't be bought), 1 not for sale.",w.listLine.value)
assert(w.warning.value=="|cffff4040|r")
w.leftOff.scripts.OnEnter(w.leftOff) local all=table.concat(tip,"\n") assert(all:find("Wolf Heart") and all:find("Gone Thing"))
-- vendor tooltip: faction filtered, local zone first, type shown
local salt=row("Salt") salt.from.scripts.OnEnter(salt.from) all=table.concat(tip,"\n")
assert(all:find("Amy <General Goods> | Zone2",1,true) and all:find("Zed <Trade Supplies> | Zone1",1,true) and not all:find("Orc") and all:find("Amy")<all:find("Zed"),all)
for _,r in ipairs(w.rows) do r.scripts.OnEnter(r) r.from.scripts.OnEnter(r.from) end
-- one quest opens directly, two ask
local thread=row("Thread") thread.scripts.OnClick(thread,"LeftButton") assert(opened==1 and selected==1 and not QuestShopChooser)
opened=nil local linen=row("Linen Cloth") linen.scripts.OnClick(linen,"LeftButton") local c=assert(QuestShopChooser)
assert(c.shown and not opened and c.buttons[1].value=="A" and c.buttons[2].value=="B")
c.buttons[2].scripts.OnClick() assert(opened==2 and not c.shown)
linen.from.scripts.OnClick(linen.from,"LeftButton") assert(c.shown) button.OnClick(nil,"LeftButton") assert(not c.shown and not w.shown) button.OnClick(nil,"LeftButton")
combat=true opened=nil thread=row("Thread") thread.scripts.OnClick(thread,"LeftButton") assert(not opened) combat=false
-- right click searches only with the AH open
thread.scripts.OnClick(thread,"RightButton") assert(not searched and printed[#printed]:match("Open the auction house"))
ahOpen=true thread.scripts.OnClick(thread,"RightButton") assert(searched=="Thread")
-- bin: row, total and Auctionator entry go; update brings it back
linen=row("Linen Cloth") linen.remove.scripts.OnClick() assert(not row("Linen Cloth") and deleted=="Linen Cloth=15")
assert(w.total.value:match("137c") and w.listLine.value:match("1 binned"),w.total.value)
deleted=nil row("Thread").remove.scripts.OnClick() assert(not deleted)
button.OnClick(nil,"RightButton") assert(row("Linen Cloth") and row("Thread") and not w.listLine.value:match("binned"))
-- data saved by 1.2 still draws and asks for an update on click
local function put(l) QuestShopDB.chars["Alpha-Realm"].last=l end put({items={{name="Linen Cloth",id=10,need=2,quests="A"}},time=NOW,absent=1,bound=18})
button.OnClick(nil,"LeftButton") button.OnClick(nil,"LeftButton") check("Linen Cloth","AH","7c","14c")
w.rows[1].scripts.OnClick(w.rows[1],"LeftButton") assert(printed[#printed]:match("Press Update"))
-- warnings
log[1].isCollapsed=true button.OnClick(nil,"RightButton") assert(w.warning.value:match("heading is closed"))
-- a closed heading that hid nothing stays quiet; hidden quests are reported with counts
local count=C_QuestLog.GetNumQuestLogEntries
C_QuestLog.GetNumQuestLogEntries=function() return #log,2 end button.OnClick(nil,"RightButton") assert(w.warning.value=="|cffff4040|r",w.warning.value)
C_QuestLog.GetNumQuestLogEntries=function() return #log,5 end button.OnClick(nil,"RightButton") assert(w.warning.value:find("Only read 2 of 5 quests",1,true),w.warning.value)
C_QuestLog.GetNumQuestLogEntries=count log[1].isCollapsed=nil local k=obj[2] obj[2]=nil button.OnClick(nil,"RightButton") assert(w.warning.value:match("had not loaded")) obj[2]=k
Auctionator.Database.db=full(5) button.OnClick(nil,"RightButton") assert(w.scanLine.value:match("unfinished") and row("Gone Thing"))
Auctionator.SavedState={} button.OnClick(nil,"RightButton") assert(w.scanLine.value:match("No auction scan"))
-- 1.2 rows can be binned from the Auctionator list too
put({items={{name="Linen Cloth",id=10,need=2,quests="A"}},time=NOW}) button.OnClick(nil,"LeftButton") button.OnClick(nil,"LeftButton")
deleted=nil w.rows[1].remove.scripts.OnClick() assert(deleted=="Linen Cloth=2")
-- no scan: unknown, not "not listed"
button.OnClick(nil,"RightButton") local m=row("Mystery") m.from.scripts.OnEnter(m.from) assert(table.concat(tip,"\n"):find("Auction house | unknown",1,true))
-- a vendor only the other faction can use is ignored
Auctionator.SavedState={TimeOfLastBrowseScan=NOW-600} Auctionator.Database.db=full(2000) sellers[15]={102} button.OnClick(nil,"RightButton")
check("Thread","AH","50c","150c") assert(list():find("Thread=3",1,true)) sellers[15]={100}
-- an item the vendor database doesn't know is kept, not written off
local held=ids[11] ids[11]=nil useInstant,instant=true,{[11]="Gone Thing"}
button.OnClick(nil,"RightButton") assert(row("Gone Thing"),"unknown to the database: keep") ids[11]=held useInstant,instant=nil,nil
button.OnClick(nil,"RightButton") assert(not row("Gone Thing"))
-- no vendor database: absent items are kept
local qdb=LibQuestieDB LibQuestieDB=nil useInstant,instant=true,ids
button.OnClick(nil,"RightButton") assert(row("Gone Thing") and row("Gone Thing").each.value=="not on AH") LibQuestieDB=qdb
log={} button.OnClick(nil,"RightButton") assert(#made==0 and w.empty.value=="Nothing to buy.")
-- characters: another character views, searches and bins this one's list
log={{isHeader=true},{questID=1,title="A"},{questID=2,title="B"}}
button.OnClick(nil,"RightButton") local art=QuestShopDB.chars["Alpha-Realm"] assert(art.name=="Alpha" and art.class=="HUNTER" and QuestShopDB.listOwner=="Alpha-Realm" and not QuestShopCharDB)
local artCount,artList=#art.last.items,list()
assert(w.character.value:find("|cffaad372Alpha|r",1,true) and w.update.value=="Update list")
-- switch to a new character with no list: it is offered first, Alpha second
who="Banker" log={} handler() button.OnClick(nil,"LeftButton") button.OnClick(nil,"LeftButton")
assert(w.empty.value:match("Press Update") and w.character.value:find("Banker") and w.update.value=="Update list")
local d=w.character MenuResponse={CloseAll="close"}
local function pick(i) d:GenerateMenu() return d.radios[i].pick(d.radios[i].data) end
assert(#d.radios==2 and d.radios[1].label:find("Banker") and d.radios[1].label:find("no list yet") and d.radios[2].label:find(artCount.." to buy"),d.radios[2].label)
assert(pick(2)=="close" and row("Linen Cloth") and w.update.value=="Use in Auctionator")
assert(d.value:find("Alpha") and d.value:find(artCount.." to buy"),d.value)
assert(w.listLine.value:find("^Alpha's list, updated just now."),w.listLine.value)
-- its quests can't be opened here, but it can be searched
opened=nil local l=row("Linen Cloth") l.scripts.OnClick(l,"LeftButton") assert(not opened and printed[#printed]:find("Alpha's log",1,true))
searched=nil l.scripts.OnClick(l,"RightButton") assert(searched=="Linen Cloth")
carried={[10]=4} tip={} l.scripts.OnEnter(l) assert(table.concat(tip," "):find("You're carrying 4.",1,true)) carried=nil
-- the banker's own empty update empties Auctionator; the button then copies Alpha's list in
button.OnClick(nil,"RightButton") assert(#made==0 and w.character.value:find("Banker") and QuestShopDB.listOwner=="Banker-Realm" and art.last.items[1])
assert(d.radios[1].label:find("0 to buy")) pick(2)
-- binning while Auctionator holds another list leaves Auctionator alone
deleted=nil local n=#art.last.items row("Linen Cloth").remove.scripts.OnClick() assert(not deleted and #art.last.items==n-1 and d.value:find((n-1).." to buy"),d.value)
made=nil w.update.scripts.OnClick() assert(made and QuestShopDB.listOwner=="Alpha-Realm" and not list():find("Linen") and list():find("Mystery=3",1,true) and not list():find("Quest Vial"),list())
assert(printed[#printed]:find("Alpha's list",1,true) and #QuestShopDB.chars["Banker-Realm"].last.items==0)
-- once it is loaded, binning removes the search too
deleted=nil row("Mystery").remove.scripts.OnClick() assert(deleted=="Mystery=3",tostring(deleted))
-- incomplete list wording for someone else, and their update button does not rescan
art.last.unread=1 pick(2) assert(w.warning.value:find("while on Alpha",1,true),w.warning.value)
-- another realm is labelled; closing the window closes the menu
art.realm="Other" d:GenerateMenu() assert(d.radios[2].label:find("Alpha (Other)",1,true),d.radios[2].label) d.closed=nil button.OnClick(nil,"LeftButton") assert(d.closed) art.realm="Realm"
-- 1.3 per-character data moves across once and never overwrites a newer account copy
who="Old" QuestShopCharDB={last={items={{name="Linen Cloth",id=10,need=7,quests="A",onAH=true,search="x"}},time=NOW}} handler()
assert(QuestShopDB.chars["Old-Realm"].last.items[1].need==7 and QuestShopCharDB.last==nil)
button.OnClick(nil,"LeftButton") assert(row("Linen Cloth").need.value==7 and w.update.value=="Update list")
QuestShopCharDB={last={items={},time=1}} handler() assert(#QuestShopDB.chars["Old-Realm"].last.items==1)
-- a newer per-character list (after rolling back and upgrading again) is taken
QuestShopCharDB={last={items={},time=NOW+60}} handler() assert(#QuestShopDB.chars["Old-Realm"].last.items==0 and not QuestShopCharDB.last)
-- unknown owner (just upgraded): removing a row never touches Auctionator
QuestShopDB.chars["Old-Realm"].last={items={{name="Linen Cloth",id=10,need=7,quests="A",onAH=true,search="x"}},time=NOW}
QuestShopDB.listOwner=nil button.OnClick(nil,"LeftButton") button.OnClick(nil,"LeftButton") deleted=nil w.rows[1].remove.scripts.OnClick() assert(not deleted and #QuestShopDB.chars["Old-Realm"].last.items==0,tostring(deleted))
-- a Chinese client's full-width colon is read the same way
LibQuestieDB=qdb log={{questID=1,title="A"}} obj[1]={{type="item",text="Linen Cloth\239\188\1540/10",numRequired=10,numFulfilled=0}}
who="Wide" handler() button.OnClick(nil,"RightButton") assert(QuestShopDB.chars["Wide-Realm"].last.items[1].name=="Linen Cloth" and QuestShopDB.chars["Wide-Realm"].last.unread==0)
-- 1.5.0 keyed by first name: the list follows the character to its full name
local function entry(class,need) return {name="Ann",realm="Realm",class=class,last={items={{name="Linen Cloth",id=10,need=need,quests="A"}},time=NOW}} end
QuestShopDB.chars={["Ann-Realm"]=entry("HUNTER",4),["Bob-Realm"]=entry("MAGE",9)} QuestShopDB.listOwner="Ann-Realm" QuestShopCharDB=nil
who,surname="Ann","Stone" handler()
local moved=QuestShopDB.chars["Ann Stone-Realm"] assert(moved and moved.last.items[1].need==4 and moved.name=="Ann Stone" and not QuestShopDB.chars["Ann-Realm"],"list moves")
assert(QuestShopDB.listOwner=="Ann Stone-Realm","Auctionator list keeps its owner") assert(QuestShopDB.chars["Bob-Realm"],"others wait for their own login")
button.OnClick(nil,"LeftButton") d:GenerateMenu() assert(d.radios[1].label:find("Ann Stone",1,true) and d.radios[1].label:find("1 to buy",1,true),d.radios[1].label) button.OnClick(nil,"LeftButton")
-- a namesake of another class leaves the old list for its owner
QuestShopDB.chars["Cat-Realm"]=entry("MAGE",2) who,surname="Cat","Reed" handler() assert(QuestShopDB.chars["Cat-Realm"] and not QuestShopDB.chars["Cat Reed-Realm"],"not ours")
-- a list already under the full name is not overwritten, and the stale one goes
QuestShopDB.chars["Ann-Realm"]=entry("HUNTER",8) who,surname="Ann","Stone" handler() assert(QuestShopDB.chars["Ann Stone-Realm"].last.items[1].need==4 and not QuestShopDB.chars["Ann-Realm"],"new wins")
local later=entry("HUNTER",6) later.last.time=NOW+60 QuestShopDB.chars["Ann-Realm"]=later handler() assert(QuestShopDB.chars["Ann Stone-Realm"].last.items[1].need==6 and not QuestShopDB.chars["Ann-Realm"],"a newer old-key list is taken")
-- an update saves under the full name
button.OnClick(nil,"RightButton") assert(QuestShopDB.chars["Ann Stone-Realm"].name=="Ann Stone" and not QuestShopDB.chars["Ann-Realm"])
surname=nil
print_("PASS")
