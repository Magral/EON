local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local Slots=require "scripts.world_slots"
local Policy=require "scripts.turn_observation_policy"
local Select=require "scripts.turn_event_selector"

local function copy(x)
    if type(x)~="table" then return x end
    local t={} for k,v in pairs(x) do t[k]=copy(v) end
    return t
end
local function equal(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,save=function(k,w) files[k]=copy(w);return true end,
        load=function(k) return copy(files[k] or {}) end}
end
local function save() return true end
local function item(w,id)
    for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end
    error("missing real ledger entry "..tostring(id))
end
local function drive(w,year,capture)
    local offers,stops={},{}
    local function observe_status(r)
        if r.phase=="chapter" and not stops[r.event_id] then
            local e=item(w,r.event_id)
            stops[e.id]={kind=e.kind,at_year=w.meta.year,ticks=r.total,related=r.related_ids}
            if capture and capture==e.id then
                assert(E.Save.save(w,"observation_native"))
                local loaded=assert(E.Save.load("observation_native"))
                assert(equal(w,loaded))
            end
        end
    end
    while true do
        if w.creator.pending then
            local p=copy(w.creator.pending)
            offers[#offers+1]=p
            assert(E.Creator.choose(w,p.id,"observe")); E.Chronicle.collect(w)
        end
        local r=T.status(w)
        if r and r.phase=="choice" and r.choice_kind=="community" then
            local q=assert(T.community_quote(w))
            local read=copy(q);read.id=nil;offers[#offers+1]=read
            w,r=T.resolve_community(w,q.id,q.can_decline and "decline" or "delegate",save);assert(w,r)
            observe_status(r)
        elseif w.meta.year>=year and not (r and r.phase=="chapter" and
               w.chronicle.world_turn.pending) then return w,offers,stops
        elseif not r or r.phase~="seeking" then
            r=assert(T.start(w));observe_status(r)
        else
            w,r=T.advance_detached(w,save);assert(w,r)
            observe_status(r)
        end
    end
end
local function pair(seed,year)
    local a,b=Slots.new_standard(seed,true),Slots.new_standard(seed,true)
    assert(equal(a,b))
    assert(T.enable_observations(b) and not T.enable_observations(b))
    local af,ac,as=drive(a,year)
    local bf,bc,bs=drive(b,year,282)
    for _,k in ipairs({"meta","calendar","planet","civilization","planetary","rng_states","creator"}) do
        assert(equal(af[k],bf[k]),"physics or RNG changed: "..k)
    end
    assert(equal(ac,bc),"an actual decision or options changed")
    for id,s in pairs(as) do assert(bs[id] and bs[id].kind==s.kind,"existing stop hidden") end
    local canonical=copy(bf.chronicle)
    for _,e in ipairs(canonical.entries) do e.turn_observation=nil end
    canonical.turn_observations,canonical.world_turn=nil,nil
    local ordinary=copy(af.chronicle);ordinary.world_turn=nil
    -- Declined/unchosen community quote fingerprints intentionally include
    -- the new opt-in. They aren't physical effects, costs or journal facts.
    local mode="normal_situations"
    for _,w in ipairs({canonical,ordinary}) do
        if w[mode] and w[mode].last then w[mode].last.id=nil end
    end
    assert(equal(canonical,ordinary),"ordinary records altered outside added proof")
    assert(not T.enable_observations(af))
    return af,bf,as,bs
end

-- These are the current recorded era and university stops in the normal project mode.
-- The A/B above still requires identical physics, decisions, raw entries, and RNG.
local old,seen,raw,stops=pair(1466206,270)
assert(not raw[134] and stops[134] and stops[134].kind=="school" and item(seen,134).region_id==75)
assert(not raw[282] and not raw[317] and stops[282].kind=="era_transition" and stops[317].kind=="era_transition")
assert(not T.observation(old,282) and not item(old,282).turn_observation)
local first=assert(T.observation(seen,282))
local later=assert(T.observation(seen,317))
assert(first.year==227 and first.from==0 and first.to==1 and later.year==250 and later.from==1 and later.to==2)
assert(first.society_id==later.society_id and item(seen,282).region_id==0)
assert(stops[283].kind=="university" and #stops[283].related==2 and stops[283].related[1]==284 and stops[283].related[2]==285)
assert(not stops[284] and not stops[285] and T.group_for(seen,285).primary_id==283)
assert(item(seen,283).region_id~=item(seen,284).region_id and item(seen,284).region_id~=item(seen,285).region_id)
assert(item(seen,282).kind~="university" and not T.group_for(seen,282)) -- not joined by timestamp
local aged=copy(seen)
aged.civilization.events={}
assert(equal(T.observation(aged,282),first))
assert(aged.civilization.societies[1].technology.era>first.to)
first.to=4
assert(T.observation(aged,282).to==1)

local anchor=assert(E.Save.load("observation_native"))
local e0=item(anchor,282)
assert(anchor.meta.year==227 and equal(T.observation(anchor,282),T.observation(aged,282)))
local base=copy(anchor);item(base,282).turn_observation=nil
assert(Policy.admit(base,item(base,282),227*4).evidence.to==1)
assert(not Policy.admit(base,item(base,282),227*4+1)) -- no guessed completed tick
local function change_raw(mutate)
    local w=copy(base)
    for _,e in ipairs(w.civilization.events) do
        if e.domain=="technology" and e.kind=="era_transition" and e.year==227 and e.civilization_id=="civilization_1" then
            mutate(w,e)
            break
        end
    end
    assert(not Policy.admit(w,item(w,282),227*4))
end
change_raw(function(_,e) e.domain="science" end)
change_raw(function(_,e) e.kind="research" end)
change_raw(function(w,e) w.civilization.events[#w.civilization.events+1]=copy(e) end)
change_raw(function(_,e) e.civilization_id="civilization_2" end)
local crossed=copy(base)
item(crossed,282).society_id="civilization_2"
assert(not Policy.admit(crossed,item(crossed,282),227*4))
local claimed=copy(e0);claimed.society_id="civilization_2"
assert(not Policy.read(claimed))

-- A family name isn't permission to merge towns or different societies.
-- Comparator-only negative; the generated positive examples are above.
local x,y=copy(item(anchor,283)),copy(item(anchor,284))
local a=assert(Policy.admit(anchor,x,227*4))
local b=assert(Policy.admit(anchor,y,227*4))
local aliases=copy(b);aliases.group_key=aliases.group_key.."/different_society"
assert(#Select.packets({x,y},227*4,227,{[x.id]=a,[y.id]=aliases})==2)
aliases=copy(b);aliases.group_key=aliases.group_key:gsub("university$","school")
assert(#Select.packets({x,y},227*4,227,{[x.id]=a,[y.id]=aliases})==2)
aliases=copy(b);aliases.subject_key=a.subject_key
assert(#Select.packets({x,y},227*4,227,{[x.id]=a,[y.id]=aliases})==2)

local _,forest,before,after=pair(87867631,270)
assert(not before[204] and after[204] and T.observation(forest,204).to==1)
assert(after[205].related[1]==206 and not after[206] and not T.group_for(forest,204))
print("EON OBSERVATIONS PASS: 1466206 school #134, eras #282/#317, grouped universities #283–285; 87867631 era #204, universities #205/#206; real slots, unchanged physics and choices")
return true
