-- No simulation changes. First page follows the society actually pictured,
-- not the first two society IDs in the planet-wide alphabetical directory.
local E=require "scripts.eon"
local O=require "scripts.observatory"
local T=require "scripts.civilization_turn"
local Slots=require "scripts.world_slots"
local function pair(a,b,t,h)
    return {a={id=a},b={id=b},trade_year=t,event=h and {year=h}}
end
local v={pair("a","b",36),pair("a","c",19),pair("b","c",17,21)}
assert(O.diplomacy_entry(v,"c",36)==3)
v[2].trade_year=21;assert(O.diplomacy_entry(v,"c",36)==2) -- stable tie
v[2].trade_year=37;assert(O.diplomacy_entry(v,"c",36)==3) -- future
v[3].event=nil;v[3].trade_year=0;assert(O.diplomacy_entry(v,"c",36)==2) -- no invented contact
assert(O.diplomacy_entry(v,nil,36)==1 and O.diplomacy_entry({},'a',36)==1)
assert(O.diplomacy_entry(v,"gone",36)==1) -- still a planet-wide directory

local function copy(t)
    if type(t)~="table" then return t end
    local out={};for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function ordinary(seed,n)
    local w=assert(Slots.new_standard(seed,true,true))
    local accept=function()return true end
    for i=1,n do
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,accept);assert(w,r) end
        if i==n then return w end
        if r.choice_kind=="creator" then
            assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",accept)) end
    end
end
for _,c in ipairs({{87867631,24,222,59,"civilization_3","civilization_2",3},{15050,55,403,11,"civilization_3","civilization_1",2}}) do
    local seed,turns,year,region,id,partner,expected=unpack(c)
    local w=ordinary(seed,turns);assert(w.meta.year==year)
    local snapshot=copy(w)
    local pictured=assert(O.civilization_summary(w,region).society);assert(pictured.id==id)
    local list=O.diplomacy_pairs(w)
    assert(list[1].a.id~=id and list[1].b.id~=id) -- previous first page omitted the selected polity
    local index=O.diplomacy_entry(list,pictured.id,w.meta.year)
    local row=assert(list[index])
    assert(index==expected and row.trade_year==year)
    assert(row.a.id==partner and row.b.id==id)
    assert(equal(w,snapshot),"read changed simulation")
    print(("world %d turn %d year %d r%d: %s + %s, latest exchange %d, page %d/%d"):format(seed,turns,year,region,partner,id,row.trade_year,index,#list))
end
print("EON DIPLOMACY ENTRY PASS")
