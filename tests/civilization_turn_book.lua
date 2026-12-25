local E=require "scripts.eon"
local N=require "scripts.narrator"
local Slots=require "scripts.world_slots"
local Legacy=require "scripts.civilization_turn_legacy"
local Book=require "scripts.civilization_turn_book"
local Select=require "scripts.book_event_selector"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,name) return tmp.."/"..name end,
        save=function(path,w) files[path]=copy(w);return true end,
        load=function(path) return copy(files[path] or {}) end}
end
local function save(slot) return function(w) return Slots.save(slot,w) end end
local function no_write() error("attempted a save during a read or pending guard") end
local function refuse() return false,"controlled_save_failure" end
local function read(w,id)
    for _,c in ipairs(w.chronicle.book.chapters) do if c.id==id then return c end end
    error("missing exact retained chapter "..tostring(id))
end
local function observe(w)
    assert(w.creator.pending and E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
end
local function next(w,slot)
    local total=0
    for i=1,128 do
        local n,r=Book.step(w,save(slot))
        if not n then return w,r end
        w=n
        total=total+(r.ticks or 0)
        if r.phase~="complete" or w.creator.pending then return w,r,total end
    end
    error("no boundary in test window")
end

-- Real fresh archive timeline. Setup calls old native season logic, never
-- an age override, and pauses before a true explicit choice.
local job,p=Slots.begin_chronicle_start()
while p.phase=="preparing" do p=assert(Slots.step_chronicle_start(job,8)) end
assert(p.offer.year==195 and Slots.create_from_chronicle_start(2,job))
local w=assert(Slots.open(2,{active=1,time=0}))
local untouched=copy(w)
local candidate,offer=Book.step(w,no_write)
assert(candidate==w and equal(Legacy.status(w),offer) and equal(w,untouched))
local receive
for _,a in ipairs(offer.actions) do if a.kind=="receive" then receive=a;break end end
assert(receive and select(2,Book.resolve(w,offer.id,receive.key,refuse))=="legacy_turn_save_failed")
assert(equal(w,untouched) and equal(w,assert(Slots.load(2))))
local branch,pick=Book.resolve(w,offer.id,receive.key,save(2))
assert(branch and pick.phase=="chapter" and pick.event_id==49 and pick.ticks==1)
assert(read(branch,49).decision==receive.key and read(branch,49).moved==9)
local direct=assert(Legacy.resolve(w,offer.id,receive.key,function() return true end))
local visible_only=copy(branch);visible_only.chronicle.book_turn=nil
assert(equal(direct,visible_only)) -- includes identical seeded RNG and both journals
local r
branch,r=next(branch,2)
assert(r.event_id==51 and branch.meta.year==196 and read(branch,51).after.hunger)
branch,r=next(branch,2)
assert(r.event_id==52 and branch.meta.year==197 and r.related_ids[1]==53 and #r.related_ids==1)
local routine=read(branch,53)
assert(routine.action=="send_food" and routine.region==93 and routine.other_region==94)
assert(routine.before.hunger==routine.after.hunger and routine.before.low==routine.after.low)
assert(read(branch,52).action=="recovery")
local state=assert(Slots.load(2))
local frozen=copy(state)
local grp=assert(Book.group_for(state,53))
assert(grp.primary_id==52 and grp.related_ids[1]==53 and Book.last(state).event_id==52)
grp.related_ids[1]=0
assert(Book.group_for(state,53).related_ids[1]==53 and equal(state,frozen))
assert(not Book.group_for(state,"53") and not Book.group_for(state,-53))
state,r=next(state,2)
assert(state.meta.year==198 and state.creator.pending.id==13 and not Book.last(state))
assert(select(2,Book.step(state,no_write))=="creator_pending")
observe(state);assert(Slots.save(2,state))
state,r=next(state,2)
assert(state.meta.year==199 and r.event_id==57 and read(state,57).before.low and not read(state,57).after.low)
assert(Book.group_for(state,53).primary_id==52)

-- Truly modelled active Book in other generated worlds. Scenario records
-- below are expected values, never application-side trigger constants.
local function natural_book(seed,target)
    local f=E.WorldGen.generate(seed)
    local rng=E.RNG.for_biosphere(f)
    local run=N.attach(f,true,function() return nil end)
    while f.meta.year<target do
        local _,annual=E.Biosphere.season_step(f,rng)
        f.rng_states.biosphere=rng:get_state()
        if annual then
            N.collect(f,run)
            if f.creator.pending then observe(f) end
        end
    end
    return f
end
local land=natural_book(16619,149)
assert(Slots.save(1,land))
land,r=next(land,1)
assert(land.meta.year==150 and land.creator.pending.id==10 and r.phase=="complete")
local held=assert(Slots.load(1))
assert(equal(land,held) and select(2,Book.step(held,no_write))=="creator_pending")
observe(held);assert(Slots.save(1,held))
local deferred_before=copy(held)
assert(select(2,Book.step(held,refuse))=="legacy_turn_save_failed" and equal(held,deferred_before))
held=assert(Slots.load(1))
local warned,q=Book.step(held,save(1))
assert(warned.meta.year==150 and q.event_id==2 and q.warning and q.ticks==0)
local bare_held,bare_warned=copy(held),copy(warned)
bare_held.chronicle.book_turn=nil;bare_warned.chronicle.book_turn=nil
assert(equal(bare_held,bare_warned)) -- displaying the deferred warning is not a season
local changed=read(warned,2)
assert(changed.action=="habitat_change" and changed.region==46 and changed.before.biome==changed.after.biome
    and changed.before.producers>3 and changed.after.producers<3)
-- y152 natural loss of r46's ration. The real following isolation
-- record is a no-op with identical local facts from that same boundary.
local untouched=copy(warned)
local first,warning,spent=next(warned,1)
assert(first.meta.year==152 and warning.event_id==3 and warning.related_ids[1]==4 and #warning.related_ids==1)
assert(spent==8 and warning.warning)
local shortage,isolation=read(first,3),read(first,4)
assert(shortage.actor=="settlement_1" and isolation.actor==shortage.actor and shortage.region==46 and isolation.region==46)
assert(shortage.action=="shortfall" and not shortage.before.hunger and shortage.after.hunger)
assert(isolation.action=="isolation" and isolation.reason=="no_feasible_option" and isolation.result=="unserved")
assert(equal(shortage.after,isolation.before) and equal(isolation.before,isolation.after))
local ungrouped=copy(untouched)
for _=1,8 do ungrouped=assert(Legacy.start(ungrouped,function() return true end)) end
local physical=copy(first);physical.chronicle.book_turn=nil;ungrouped.chronicle.book_turn=nil
assert(equal(physical,ungrouped)) -- no policy, clock, fact or RNG change
local restored=assert(Slots.load(1))
assert(equal(first,restored) and Book.group_for(restored,4).primary_id==3)
assert(select(2,Book.step(restored,refuse))=="legacy_turn_save_failed")
assert(equal(restored,assert(Slots.load(1)))) -- failed save retains context and world
local next_record,path,spent_after=next(restored,1)
assert(path.event_id==6 and spent_after==4 and next_record.meta.year==153) -- no second click to show #4
local seq={6,7,9,11}
local targets={30,45,47,62}
local actual={21,14,9,6}
for i,id in ipairs(seq) do
    local move=read(next_record,id)
    assert(move.action=="resettle" and move.region==46 and move.other_region==targets[i] and move.moved==actual[i])
    if i<#seq then
        next_record,path=next(next_record,1)
        assert(path.event_id==seq[i+1])
    end
end
-- Missing authoritative boundary, a paid/mutating record, or an explicit
-- answer is not this contextual relationship even with the same actor/site.
local function separate(detail,forced,committed_year)
    local rows=Select.select({chapters={shortage,detail}},2,608,nil,forced,committed_year)
    assert(#rows==2 and rows[1].id==3 and rows[2].id==4)
end
separate(isolation,nil,nil)
local answer=copy(isolation);answer.decision="observe";separate(answer,nil,152)
separate(isolation,4,152)
local paid=copy(isolation);paid.cost=.001;separate(paid,nil,152)
local altered=copy(isolation);altered.after.food=.02;separate(altered,nil,152)
warned=untouched
local seen
while warned.meta.year<154 do
    warned,r=next(warned,1)
    if r.event_id==6 then
        local m=read(warned,6)
        assert(m.action=="resettle" and m.region==46 and m.other_region==30 and m.moved>0)
        seen=true
    end
    if warned.creator.pending then observe(warned) end
end
assert(seen and read(warned,2).before.producers==changed.before.producers)

local diplomacy=natural_book(15050,492)
assert(Slots.save(3,diplomacy))
diplomacy,r=next(diplomacy,3)
assert(r.event_id==181 and diplomacy.meta.year==493)
local treaty=read(diplomacy,181)
assert(treaty.action=="treaty_change" and treaty.region==11 and treaty.other_region==27
    and treaty.before.treaty=="neutral" and treaty.after.treaty=="trade" and not r.related_ids)
local pact=assert(Slots.load(3))
pact,r=next(pact,3)
assert(r.event_id==182 and r.ticks==0 and pact.meta.year==493)
assert(read(pact,182).action=="treaty_change" and pact.creator.accounting.spent==0)
assert(not Book.group_for(pact,181)) -- different recorded contacts do not collapse into one by date

-- Genuine repeat offers from the same partners are still player decisions;
-- payment and unresolved hunger are not reasons to suppress the outcomes.
local repeated={}
while #repeated<2 do
    assert(pact.meta.year<510)
    if pact.creator.pending then observe(pact) end
    pact,r=next(pact,3)
    if r.phase=="choice" then
        assert(r.actor=="settlement_3" and r.region==113 and r.actions[1].kind=="aid" and r.actions[1].region==97)
        local pending=assert(Slots.load(3));assert(equal(pact,pending))
        pact,r=Book.resolve(pending,r.id,"delegate",save(3))
        local actual=read(pact,r.event_id)
        assert(r.phase=="chapter" and actual.action=="aid" and actual.actor=="settlement_3"
            and actual.other=="settlement_4" and actual.region==113 and actual.other_region==97
            and actual.decision=="observe" and actual.delivered==.35 and actual.before.hunger and actual.after.hunger)
        repeated[#repeated+1]=actual
    end
end
assert(repeated[1].year==495 and repeated[2].year==505 and repeated[1].id<repeated[2].id)


-- Negative semantics on comparator inputs: opposite direction or changed
-- need stays separately admissible, even with the same material/channel.
local x,y,z=copy(read(branch,51)),copy(read(branch,52)),copy(routine)
z.other_region=75
local packets=Select.select({chapters={x,y,z}},51,197*4)
assert(#packets==2 and packets[1].id==52 and packets[2].id==53)
print("EON BOOK PACING PASS: #52/#53 context, #57 genuine change; y152 #3/#4 same incident; y153–156 distinct actual moves; distinct treaties and repeated protected paid aid; reload and physics preserved")
return true
