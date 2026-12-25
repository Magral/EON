local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local C=require "scripts.civilization_turn_situations"
local Slots=require "scripts.world_slots"
local function copy(t)
    if type(t)~="table" then return t end
    local out={} for k,v in pairs(t) do out[k]=copy(v) end; return out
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
local function save(slot) return function(w) return Slots.save(slot,w) end end
local function ok() return true end
local function refuse() return false,"controlled_save_failure" end
local function forbidden() error("unexpected write") end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function archive(w,id)
    for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end
    error("missing retained archive entry "..id)
end
local function wait_choice(w,year)
    local state=T.status(w) or assert(T.start(w))
    while w.meta.year<year do
        if state.phase=="seeking" then w,state=T.advance_detached(w,ok);assert(w,state)
        elseif state.phase=="choice" then
            if state.choice_kind=="creator" then
                assert(E.Creator.choose(w,state.choice_id,"observe"));E.Chronicle.collect(w);state=assert(T.start(w))
            else
                local q=assert(T.community_quote(w)); assert(q.year==year)
                return w,q
            end
        else assert(state.phase=="chapter" or state.phase=="quiet" or state.phase=="community_result");state=assert(T.start(w)) end
    end
    error("missing genuine choice at "..year)
end
local function option(q,kind,region)
    for _,a in ipairs(q.actions) do if a.kind==kind and (not region or a.region==region) then return a.key end end
    error("missing genuine option "..kind)
end
local function proof(w,id,q,mode,dest,moved,paid)
    local e=archive(w,id)
    local p=assert(E.Chronicle.civic_founding(e));local a=p.event
    assert(p.id==q.id and p.authorization==mode and p.year==q.year and p.region==q.region and p.actor==q.actor)
    assert(a.id==id and a.other_region==dest and a.moved==moved and math.abs(a.cost-paid)<1e-10)
    assert(a.result==(e.detail=="resettlement" and "moved" or "founded"))
    local c=copy(e); c.civic=nil;assert(not E.Chronicle.civic_founding(c))
    c=copy(e); c.civic.source_region_id=dest;assert(not E.Chronicle.civic_founding(c))
    c=copy(e); c.civic.action_key="site:999";assert(not E.Chronicle.civic_founding(c))
    local detached=assert(E.Chronicle.civic_founding(e));detached.event.before.food=-1
    assert(equal(E.Chronicle.civic_founding(e),p))
    return p
end
local function unchanged(w,expected,digest,rng)
    local projected=copy(w)
    projected.chronicle.world_turn,projected.chronicle.normal_situations,projected.chronicle.normal_situation_pending=nil,nil,nil
    local archival,raws=0,0
    local last=projected.chronicle.entries[#projected.chronicle.entries]
    if last and last.arrival then
        local actual=assert(E.Chronicle.civic_arrival(last))
        assert(actual.year==w.meta.year and actual.id==C.last(w).id and C.last(w).chronicle_id==last.id)
        assert(last.id==projected.chronicle.sequence)
        projected.chronicle.entries[#projected.chronicle.entries]=nil
        projected.chronicle.sequence=projected.chronicle.sequence-1
    end
    for _,e in ipairs(projected.chronicle.entries) do if e.civic then
        local k=assert(expected[e.id],"new civic proof at another existing ID")
        local p=assert(E.Chronicle.civic_founding(e));assert(p.id==k.id and p.authorization==k.authorization)
        assert(equal(p,k));archival=archival+1;e.civic=nil
    end end
    for _,e in ipairs(projected.civilization.events) do if e.civic then
        local match
        for _,k in pairs(expected) do
            if e.civic.quote_id==k.id then
                assert(not match and e.kind=="settlement" and e.year==k.year and e.region_id==k.event.other_region
                    and e.civilization_id==k.society_id and e.civic.destination_id==k.event.other)
                match=true
            end
        end
        assert(match,"unexpected raw tag"); raws=raws+1;e.civic=nil
    end end
    local count=0 for _ in pairs(expected) do count=count+1 end
    assert(archival==count and raws==count and w.rng_states.biosphere==rng)
    if jit and jit.arch=="x64" then assert(stamp(projected)==digest,"unexpected physical or ID change under optional evidence") end
end

local q1, q2
local land=assert(Slots.new_standard(1047290,true));land,q1=wait_choice(land,127)
assert(Slots.save(1,land));land=assert(Slots.load(1)); assert(T.community_quote(land).id==q1.id)
local prior=stamp(land)
local host,not_archived=T.resolve_community(copy(land),q1.id,option(q1,"receive",109),ok)
assert(host and not_archived.receipt.event.action=="receive" and not_archived.receipt.chronicle_id)
assert(E.Chronicle.civic_arrival(archive(host,not_archived.receipt.chronicle_id)).event.action=="receive")
for _,e in ipairs(host.chronicle.entries) do assert(not e.civic) end -- no fake founding for hosting
local no,_=T.resolve_community(copy(land),q1.id,"decline",ok)
for _,e in ipairs(assert(no).chronicle.entries) do assert(not e.civic) end
local selected=option(q1,"resettle",77)
assert(select(2,T.resolve_community(land,q1.id,selected,refuse))=="normal_situation_save_failed")
assert(stamp(land)==prior and stamp(assert(Slots.load(1)))==prior)
local stale=copy(land);stale.planet.map.regions[1].pollution=stale.planet.map.regions[1].pollution+.01
assert(select(2,T.resolve_community(stale,q1.id,selected,forbidden))=="stale_normal_situation")
local r
land,r=T.resolve_community(land,q1.id,selected,save(1));assert(land and r.receipt.chronicle_id==111 and r.receipt.event.id==2)
local first=proof(land,111,q1,"selected",77,21,.77)
assert(first.command==selected and first.event.other=="settlement_3" and first.event.material_arrival==0)
land=assert(Slots.load(1));unchanged(land,{[111]=first},"4214a264",841617971)
land,q2=wait_choice(land,137)
land,r=T.resolve_community(land,q2.id,option(q2,"resettle",94),save(1));assert(land and r.receipt.chronicle_id==120 and r.receipt.event.id==1)
land=assert(Slots.load(1));local second=proof(land,120,q2,"selected",94,10,.77)
assert(C.last(land).id==q2.id and q1.id~=q2.id and equal(E.Chronicle.civic_founding(archive(land,111)),first))
assert(E.Chronicle.collect(land)==0);unchanged(land,{[111]=first,[120]=second},"15bb797b",357291417)
print("EON CIVIC PROVENANCE two genuine resettlements #111 y127 and #120 y137 survives overwriting last")

local old=assert(Slots.new_standard(1331161550,true));local expansion
old,expansion=wait_choice(old,142)
for _,case in ipairs({{"delegate","delegated",110,237,"350e28c9","6d35c05b",1429515907},
    {"site:108","selected",108,201,"029f73f4","0072aca5",1581030156}}) do
    local command,mode,dest,later,early_hash,late_hash,late_rng=unpack(case)
    local world,out=T.resolve_community(copy(old),expansion.id,command,save(2));assert(world and out.event_id==120 and out.receipt.event.id==120)
    local early=proof(world,120,expansion,mode,dest,26,1)
    assert(early.command==command and early.event.material_arrival==.5 and early.event.other=="settlement_2")
    unchanged(assert(Slots.load(2)),{[120]=early},early_hash,408753647)
    local conflict;world,conflict=wait_choice(world,later)
    world,out=T.resolve_community(world,conflict.id,option(conflict,"receive",109),save(2));assert(world and out.receipt.event.action=="receive")
    world=assert(Slots.load(2));assert(C.last(world).id==conflict.id and conflict.id~=expansion.id)
    assert(equal(E.Chronicle.civic_founding(archive(world,120)),early) and E.Chronicle.collect(world)==0)
    unchanged(world,{[120]=early},late_hash,late_rng)
    print(("EON CIVIC PROVENANCE %s y142 expansion #120 r%d survived real choice y%d; only original archive ID"):format(mode,dest,later))
end
assert(not E.Chronicle.civic_founding(0))
print("EON CIVIC FOUNDING PROVENANCE PASS: two native families, durable retained history, no new IDs, explicit/observe parity, rollback and old absence")
return true
