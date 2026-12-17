local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.prologue_pace"
local O=require "scripts.society_origin"
local View=require "scripts.chronicle_view"

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,n) return root.."/"..n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local expected={
    {1865790641,86,88,58,"ocean","aquatic","в океане","добывала в воде"},
    {1047290,87,77,93,"grassland","pastoral","в степи","смену мест выпаса"}
}
for i,case in ipairs(expected) do
    local w=assert(W.new_standard(case[1],true,true))
    for _=1,640 do
        if F.founding_entry(w) then break end
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe")); E.Chronicle.collect(w) end
        assert(T.start(w))
        w=assert(T.advance_detached(w,function() return true end))
    end
    local e=assert(F.founding_entry(w))
    local facts=assert(O.read(e))
    assert(e.year==case[2] and e.id==case[3] and e.region_id==case[4]
        and facts.biome==case[5] and facts.subsistence==case[6] and facts.headcount==60)
    local text=assert(View.founding_body(e,w))
    assert(text==View.detail(e,w) and text:find(case[7],1,true) and text:find(case[8],1,true))
    local legacy=copy(e)
    legacy.society_origin=nil
    assert(not View.founding_body(legacy,w))
    assert(not View.detail(legacy,w):find("60",1,true))
    for _,field in ipairs({"society_id","region_id","year","headcount","biome","subsistence"}) do
        local bad=copy(e)
        bad.society_origin[field]="invalid"
        assert(not View.founding_body(bad,w),field)
    end
    local raw=assert(w.civilization.events[1])
    assert(raw.society_origin~=e.society_origin)
    local source=facts.species_id
    facts.species_id="forged"
    assert(O.read(e).species_id==source)
    local loc=w.planet.map.regions[e.region_id]
    loc.biome="desert" -- current views are not historical evidence
    w.civilization.settlements[1].population=233
    local stamp=E.Save.boundary_stamp(w)
    assert(View.detail(e,w)==text and E.Save.boundary_stamp(w)==stamp)
    local slot="eon_founders_"..i
    assert(E.Save.write_new(w,slot))
    local loaded=assert(E.Save.load(slot))
    assert(View.detail(assert(F.founding_entry(loaded)),loaded)==text)
    print(("EON ORIGIN FACTS seed=%d y%d #%d r%d %s"):format(case[1],e.year,e.id,e.region_id,text))
end
return true
