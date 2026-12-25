local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local C=require "scripts.civilization_turn_situations"
local R=require "scripts.situation_runtime"
local Slots=require "scripts.world_slots"
local Story=require "scripts.story_situation_facts"
local View=require "scripts.chronicle_situation_view"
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
local function save(w) return Slots.save(1,w) end
local function ok() return true end
local function refuse() return false,"controlled_save_failure" end
local function forbidden() error("unexpected write") end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function near(a,b) return math.abs(a-b)<1e-9 end
local function archive(w,id)
    for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end
    error("missing archive "..id)
end
local function find_choice(w,year)
    local state=T.status(w) or assert(T.start(w))
    while w.meta.year<year do
        if state.phase=="seeking" then w,state=T.advance_detached(w,ok);assert(w,state)
        elseif state.phase=="choice" then
            if state.choice_kind=="creator" then
                assert(E.Creator.choose(w,state.choice_id,"observe")); E.Chronicle.collect(w);state=assert(T.start(w))
            else
                local q=assert(T.community_quote(w));assert(q.year==year)
                for _,a in ipairs(q.actions) do if a.kind=="receive" and a.region==109 then return w,q,a.key end end
                error("missing real host")
            end
        else assert(state.phase=="chapter" or state.phase=="quiet" or state.phase=="community_result"); state=assert(T.start(w)) end
    end
    error("missing real community choice")
end
local function archived_move(w,expected,q)
    local row=archive(w,expected.id)
    local rec=assert(E.Chronicle.civic_arrival(row));local e=rec.event
    assert(row.source=="civilization" and row.kind=="civic_arrival" and row.region_id==109 and row.year==expected.year)
    assert(row.society_id=="civilization_1" and not row.civic and not row.situation and not E.Chronicle.civic_founding(row))
    assert(rec.id==q.id and e.id==expected.id and e.action=="receive" and e.actor=="settlement_1" and e.region==93)
    assert(e.other=="settlement_2" and e.other_region==109 and e.moved==expected.people and near(e.cost,.1925))
    assert(near(e.host_before.population,expected.host) and near(e.host_after.population,expected.host+expected.people)
        and near(e.host_before.food,expected.food) and e.host_after.food==e.host_before.food
        and e.host_after.materials==e.host_before.materials)
    assert(not e.provisions and not e.material_arrival and e.before.food==e.after.food)
    local bad=copy(row);bad.region_id=93;assert(not E.Chronicle.civic_arrival(bad))
    bad=copy(row);bad.arrival.host_before.population=0;assert(not E.Chronicle.civic_arrival(bad))
    bad=copy(row);bad.arrival.host_after.food=2;assert(not E.Chronicle.civic_arrival(bad))
    bad=copy(row);bad.arrival=nil;assert(not E.Chronicle.civic_arrival(bad))
    local separate=assert(E.Chronicle.civic_arrival(row));separate.event.host_before.food=-1
    assert(equal(E.Chronicle.civic_arrival(row),rec))
    return rec
end

-- Exact pre-feature simulation baselines. Removing the real new row(s)
-- merely closes the resulting ID gaps for records created AFTER each arrival.
-- Raw simulation data and pre-existing row fields are never ignored.
local function historical_projection(w,count,digest,rng)
    local projected=copy(w);local h=projected.chronicle
    h.world_turn,h.normal_situations,h.normal_situation_pending=nil,nil,nil
    local keep,inserted={},{}
    for _,e in ipairs(h.entries) do if e.arrival then
        assert(E.Chronicle.civic_arrival(e) and (#inserted==0 and e.id==112 or #inserted==1 and e.id==120))
        inserted[#inserted+1]=e.id
    else keep[#keep+1]=e end end
    assert(#inserted==count and w.rng_states.biosphere==rng)
    local function original(id)
        local offset=0
        for _,added in ipairs(inserted) do
            assert(id~=added,"native row unexpectedly links to an appended arrival")
            if added<id then offset=offset+1 end
        end
        return id-offset
    end
    for _,e in ipairs(keep) do e.id=original(e.id);if e.related_id then e.related_id=original(e.related_id) end end
    h.entries,h.sequence=keep,h.sequence-count
    if jit and jit.arch=="x64" then assert(stamp(projected)==digest,"unexpected physical or timeline change") end
end

local w=assert(Slots.new_standard(1047290,true))
local first,first_story,last_native_event,last_native_key,last_quote
local expected={
    {year=127,id=112,people=21,host=31.955078515,food=1.425355586,digest="25e4fa4a",rng=841617971},
    {year=137,id=120,people=14,host=64.501923464,food=1.604332845,digest="5d9dabba",rng=357291417},
}
for i,k in ipairs(expected) do
    local q,key;w,q,key=find_choice(w,k.year);assert(save(w));w=assert(Slots.load(1));assert(T.community_quote(w).id==q.id)
    local previous=stamp(w)
    assert(select(2,T.resolve_community(w,q.id,key,refuse))=="normal_situation_save_failed")
    assert(stamp(w)==previous and stamp(assert(Slots.load(1)))==previous)
    local stale=copy(w);stale.planet.map.regions[1].pollution=stale.planet.map.regions[1].pollution+.01
    assert(select(2,T.resolve_community(stale,q.id,key,forbidden))=="stale_normal_situation")
    if k.year==127 then
        local declined=assert(T.resolve_community(copy(w),q.id,"decline",ok))
        for _,e in ipairs(declined.chronicle.entries) do assert(not e.arrival) end
        local delegated,result=T.resolve_community(copy(w),q.id,"delegate",ok)
        assert(delegated and result.receipt.event.action=="receive")
        local d=archived_move(delegated,k,q)
        assert(d.authorization=="delegated" and d.command=="delegate" and d.action_key==key)
    end
    local prior_resolve=R.resolve
    R.resolve=function(world,selection)
        local e,why=prior_resolve(world,selection)
        if e and e.action=="receive" then last_native_event,last_native_key=copy(e),selection.key end
        return e,why
    end
    local state;w,state=T.resolve_community(w,q.id,key,save);R.resolve=prior_resolve
    assert(w and state.phase=="community_result" and state.steps==1 and state.receipt.chronicle_id==k.id)
    last_quote=q
    local current=archived_move(w,k,q)
    assert(current.authorization=="selected" and current.command==key)
    assert(w.chronicle.sequence==k.id and w.meta.year==k.year)
    assert(E.Chronicle.collect(w)==0) -- direct row is invisible to native sources/cursors
    local before_retry=stamp(w)
    assert(E.Chronicle.commit_civic_arrival(w,q,key,last_native_key,last_native_event)==k.id and stamp(w)==before_retry)
    local mismatch=copy(last_native_event);mismatch.destination.food=mismatch.destination.food+.1
    assert(not E.Chronicle.commit_civic_arrival(w,q,key,last_native_key,mismatch) and stamp(w)==before_retry)
    mismatch.host_before.food=mismatch.destination.food
    assert(select(2,E.Chronicle.commit_civic_arrival(w,q,key,last_native_key,mismatch))=="conflicting_civic_arrival"
        and stamp(w)==before_retry)
    assert(select(2,T.resolve_community(w,q.id,key,forbidden))=="normal_situation_turn_not_waiting")
    w=assert(Slots.load(1));assert(equal(archived_move(w,k,q),current))
    historical_projection(w,i,k.digest,k.rng)
    local visible=E.Chronicle.page(w,0,"civilization",4)
    assert(visible[1].id==k.id and E.Chronicle.civic_arrival(visible[1]).id==q.id)
    local clock=stamp(w)
    local title,prose=Story.describe(visible[1],w.chronicle.entries)
    local visual=assert(View.read(visible[1],w));assert(visual.body==prose and visual.rule=="civic_arrival"
        and visual.from_region==93 and visual.region==109 and visual.metric=="ПРИНЯЛИ: "..k.people
        and visual.place:find(i==1 and "около 32" or "около 65",1,true)
        and visual.note:find("0,1925",1,true))
    assert(title=="Пришли в обжитое место" and prose:find("Переселенцев приняли в уже обжитом посёлке",1,true)
        and not prose:find("основали",1,true) and not prose:find("голод закончился",1,true))
    if first_story then assert(select(2,Story.describe(archive(w,112),w.chronicle.entries))==first_story) else first_story=prose end
    local old=copy(visible[1]);old.arrival=nil;assert(not Story.describe(old) and stamp(w)==clock)
    assert(E.Save.save(w,"hosted_y"..k.year))
    if k.year==127 then
        first=current
        assert(archive(w,109).kind=="biome" and archive(w,109).region_id==28)
        assert(archive(w,110).kind=="biome" and archive(w,110).region_id==85)
        local school=archive(w,111)
        assert(school.kind=="school" and school.region_id==109 and school.year==127 and not school.arrival)
        assert(not E.Chronicle.civic_arrival(school))
    else assert(C.last(w).id==q.id and q.id~=first.id and equal(first,E.Chronicle.civic_arrival(archive(w,112)))) end
    local turn=T.start(w);assert(turn.event_id~=k.id and w.meta.year==k.year) -- no new auto stop
    for _,native in ipairs(w.civilization.events) do assert(native.kind~="civic_arrival" and not native.arrival) end
    print(("EON CIVIC ARRIVAL reloaded #%d y%d: %d into existing r109, %.4f source debit, no extra stop"):format(k.id,k.year,k.people,current.event.cost))
end

-- Capacity control only: the sole appended proof still comes from the real
-- y137 transaction above, not from the deliberately filled archive queue.
local trim=copy(w);trim.chronicle.entries={};trim.chronicle.sequence=384
for i=1,384 do trim.chronicle.entries[i]={id=i,kind="capacity_fixture"} end
local start=stamp(trim)
assert(E.Chronicle.commit_civic_arrival(trim,last_quote,last_native_key,last_native_key,last_native_event)==385)
assert(#trim.chronicle.entries==384 and trim.chronicle.entries[1].id==2 and stamp(trim)~=start)
local end_trim=stamp(trim)
assert(E.Chronicle.commit_civic_arrival(trim,last_quote,last_native_key,last_native_key,last_native_event)==385 and stamp(trim)==end_trim)
trim.meta.year=138;trim.chronicle.entries={}
assert(select(2,E.Chronicle.commit_civic_arrival(trim,last_quote,last_native_key,last_native_key,last_native_event))=="civic_arrival_not_current")
print("EON CIVIC ARRIVAL PASS: original timeline, exact hosted cohorts, next-turn retention, native archive and fail-closed admission")
return true
