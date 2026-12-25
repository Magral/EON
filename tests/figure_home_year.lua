-- Two ordinary turn stops, two different families, two independent forms of
-- home evidence. Historical chapters/paid personal biography remain untouched.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Bio=require "scripts.figure_biography"
local Home=require "scripts.figure_home_year"
local Reader=require "scripts.figures_reader"

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local files={}
    sys={save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local w=assert(W.new_standard(3874973,true,true))
local function until_year(y)
    for it=1,65 do
        if w.meta.year>=y then return end
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end) end
        if r.choice_kind=="creator" then
            assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.choice_kind=="community" then
            w=assert(T.resolve_community(w,r.choice_id,T.community_quote(w).can_decline and "decline" or "delegate",function()return true end))
        end
    end
    error("ordinary turn did not reach target year")
end
local fallback="О делах этого жителя в Хронике нет подтверждённых записей."
local function check(li,pi,expected)
    local self={world=w,world_index=1}
    local before=E.Save.boundary_stamp(w)
    local v=assert(Reader.select(w,li,pi))
    local note,place,household=Bio.read(self,v,true)
    assert(note==expected and place==nil and household==true,tostring(note))
    assert(Bio.read(self,v)==fallback)
    assert(Home.read(w,v)==note)
    assert(E.Save.boundary_stamp(w)==before)
    assert(E.Save.save(w,"home-read"))
    local loaded=assert(E.Save.load("home-read"))
    local q=Reader.select(loaded,li,pi)
    assert(Bio.read({world=loaded,world_index=1},q,true)==expected)
    print("LAYOUT",require("hybrid.figure_portrait").reconstructed_body(v.line,v.person) or "ordinary",#Reader.life_labels(v,w.meta.year))
    print("HOME",w.meta.year,v.line.id,v.line.settlement_id,v.line.founding.region_id,v.person.id,note)
    return v
end
until_year(209)
assert(w.meta.year==214)
assert(w.civilization.figure_birth_sampling_version==1 and w.civilization.figure_capacity_sampling_version==1)
-- The same slot and name no longer prove the same birth or recovery.
local earlier=assert(Reader.select(w,3,18))
assert(earlier.person.name=="Реиор" and earlier.person.birth_year==205 and not Home.read(w,earlier))
local steppe=check(3,22,"Ульош рождается в 193-м, Ульис в 209-м. В год рождения родителя пастбищникам не хватало еды. К рождению ребёнка еды хватало уже второй год.")
assert(steppe.line.name=="Нелош" and steppe.line.species_id=="grazer")
local p=steppe.person
local function rejected()
    assert(Home.read(w,steppe)==nil)
    assert(Bio.read({world=w,world_index=1},steppe,true)==fallback)
end
p.relation="apprentice";rejected();p.relation="biological"
for _,e in ipairs(w.civilization.figures.events) do
    if e.kind=="birth" and e.figure_id==p.id then
        local old=e.settlement_id;e.settlement_id="wrong";rejected();e.settlement_id=old;break
    end
end
local log=w.chronicle[require("scripts.settlement_needs").STATE_KEY]
local changed
for _,e in ipairs(log.entries) do
    if e.kind=="confirmed_recovery" and e.actor==steppe.line.settlement_id then
        local c=e.confirmed_full;local old=c.intake;c.intake=0;rejected();c.intake=old;changed=true;break
    end
end
assert(changed and Home.read(w,steppe))
until_year(278)
assert(w.meta.year==278)
local sea=check(1,135,"278-й. Тарен и Тарель, родитель и ребёнок. Предки отцеживали пищу из воды. В тот год еду прислали два других посёлка.")
assert(sea.line.species_id=="filter_feeder")
local list=w.civilization.politics.trade_routes
local list2={}
for _,r in ipairs(list) do
    if r.year~=278 or r.from~="settlement_4" then list2[#list2+1]=r end
end
-- Duplicate receipts from the same donor do not prove a second village fed the town.
for _,r in ipairs(list) do
    if r.year==278 and r.from=="settlement_2" then list2[#list2+1]=copy(r) end
end
w.civilization.politics.trade_routes=list2
assert(not Home.read(w,sea))
w.civilization.politics.trade_routes=list
assert(Home.read(w,sea))
-- Different planet/house: the same decision rule works without a name/seed
-- table. The first generation's marine body is confirmed by its own founding.
w=assert(W.new_standard(1865790641,true,true));until_year(189)
local third=Reader.select(w,1,68)
assert(third.person.birth_year==189 and third.person.name=="Шелен" and third.line.name=="Кольет")
local text=assert(Home.read(w,third))
assert(text:find("Шелен",1,true) and text:find("два других посёлка",1,true) and text:find("запас был пуст",1,true))
check(1,68,text)
print("EON HOME YEARS PASS: pasture rations, aquatic two-donor pantry, scope, archive, corrupt ration, duplicate donor and genealogy negatives, no time/RNG change")
return true
