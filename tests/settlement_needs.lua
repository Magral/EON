local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Turn=require "scripts.civilization_turn"
local Needs=require "scripts.settlement_needs"
local K=Needs.STATE_KEY
local function copy(x)
    if type(x)~="table" then return x end
    local t={} for k,v in pairs(x) do t[k]=copy(v) end return t
end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function ok() return true end
local function deny() return false,"controlled_save_failure" end
local function fail_write() error("must not save twice") end
if not (sys and sys.get_save_file) then
    local files={}
    sys={get_save_file=function(_,file) return file end,save=function(k,v) files[k]=copy(v);return true end,
        load=function(k) return copy(files[k] or {}) end}
end
local function save(k) return function(w) return E.Save.save(w,k) end end
local function pair(w)
    local c=copy(w);c.chronicle[K]=nil;return c
end
local function count(t)
    local n=0 for _ in pairs(t) do n=n+1 end return n
end
local peak=0
local function check_bound(w)
    local h=w.chronicle[K]
    if not h then return end
    peak=math.max(peak,count(h.towns))
    assert(peak<=Needs.MAX_TOWNS and #h.entries<=Needs.MAX_HISTORY)
end
local function observe(w)
    assert(E.Creator.choose(w,w.creator.pending.id,"observe"))
    E.Chronicle.collect(w)
end
local function drive(w,wanted)
    local s=Turn.status(w) or Turn.start(w)
    for _=1,5000 do
        check_bound(w)
        if s.phase=="choice" and s.choice_kind=="community" then
            local q=assert(Turn.community_quote(w))
            if q.year==wanted and q.rule_id==nil then return w,q end
            w,s=Turn.resolve_community(w,q.id,q.can_decline and "decline" or "delegate",ok)
            assert(w,s)
        elseif w.meta.year>=wanted then return w
        elseif s.phase=="choice" then
            assert(s.choice_kind=="creator")
            observe(w)
            s=Turn.start(w)
        elseif s.phase=="seeking" then
            w,s=Turn.advance_detached(w,ok);assert(w,s)
        else
            assert(s.phase~="outcome");s=Turn.start(w)
        end
    end
    error("ordinary driver exceeded its bounded test horizon")
end
local function choose(q,kind,region)
    for _,a in ipairs(q.actions) do if a.kind==kind and (not region or a.region==region) then return a.key end end
    error("missing real native alternative")
end
local function fact(w,year,kind)
    for _,e in ipairs(E.Chronicle.need_history(w)) do if e.year==year and e.kind==kind then return e end end
    error("missing measured aftermath in "..year)
end
local function exactly_once(w)
    local ids={}
    local rows=E.Chronicle.need_history(w)
    assert(#rows==#w.chronicle[K].entries)
    for _,e in ipairs(rows) do assert(not ids[e.id]);ids[e.id]=true end
end
local w,q=drive(assert(Slots.new_standard(1047290,true,true)),127)
assert(q and q.region==93 and q.actor=="settlement_1" and w.meta.year==126)
assert(w.chronicle[K].year==126 and #E.Chronicle.need_history(w)==0)
assert(E.Save.save(w,"need-held"))
w=assert(E.Save.load("need-held"))
assert(Turn.community_quote(w).id==q.id and stamp(w)==stamp(assert(E.Save.load("need-held"))))
assert(Turn.advance_detached(w,fail_write)==w) -- same held quote, not a second episode
local held=stamp(w)
local key=choose(q,"resettle",77)
assert(select(2,Turn.resolve_community(w,q.id,key,deny))=="normal_situation_save_failed")
assert(stamp(w)==held and stamp(assert(E.Save.load("need-held")))==held)
local veto=copy(w)
veto.planet.map.regions[q.region].pollution=veto.planet.map.regions[q.region].pollution+.01
local vetoed=stamp(veto)
assert(select(2,Turn.resolve_community(veto,q.id,key,fail_write))=="stale_normal_situation")
assert(stamp(veto)==vetoed and veto.chronicle[K].year==126)

-- Fresh ordinary path, same underlying state as an earlier observation-enabled
-- save without the optional lane. Existing quote IDs and all physics must agree.
local plain=pair(w)
local declined=assert(Turn.resolve_community(copy(w),q.id,"decline",save("need-declined")))
plain=assert(Turn.resolve_community(plain,q.id,"decline",ok))
assert(stamp(pair(declined))==stamp(plain) and plain.chronicle[K]==nil)
assert(stamp(declined)==stamp(assert(E.Save.load("need-declined"))))
assert(declined.chronicle[K].year==127 and not next(declined.chronicle[K].towns[q.actor].responses))

-- A malformed optional prior sample used to stall an actual saved ordinary
-- turn forever. Lose only that town's unsupported earlier evidence.
local clean128=drive(copy(declined),128)
local missing_first=copy(declined)
missing_first.chronicle[K].towns[q.actor].first=nil
assert(E.Save.save(missing_first,"need-missing-first"))
local restored128=drive(assert(E.Save.load("need-missing-first")),128)
assert(stamp(pair(restored128))==stamp(pair(clean128)))
assert(fact(clean128,128,"sustained_shortfall").first_shortfall.year==127)
assert(#E.Chronicle.need_history(restored128)==0)
assert(restored128.chronicle[K].towns[q.actor].first.year==128)

local clean148=drive(copy(declined),148)
assert(clean148.chronicle[K].towns[q.actor].first_full.year==148)
local clean149=drive(copy(clean148),149)
for _,broken in ipairs({"first_full","sustained"}) do
    local bad=copy(clean148)
    bad.chronicle[K].towns[q.actor][broken]=true
    assert(E.Save.save(bad,"need-malformed-"..broken))
    local restored149=drive(assert(E.Save.load("need-malformed-"..broken)),149)
    assert(stamp(pair(restored149))==stamp(pair(clean149)))
    local supported=E.Chronicle.need_history(restored149)
    assert(#supported==1 and supported[1].year==128 and supported[1].kind=="sustained_shortfall")
    assert(restored149.chronicle[K].towns[q.actor]==nil) -- no inferred recovery
end
local bad_response=copy(clean148)
bad_response.chronicle[K].towns[q.actor].responses.delivery=true
assert(E.Save.save(bad_response,"need-malformed-response"))
local observed149=drive(assert(E.Save.load("need-malformed-response")),149)
assert(stamp(pair(observed149))==stamp(pair(clean149)))
assert(not next(fact(observed149,149,"confirmed_recovery").responses))

plain=drive(plain,149)
declined=clean149
assert(stamp(pair(declined))==stamp(plain) and #E.Chronicle.need_history(plain)==0)
local stand=fact(declined,149,"confirmed_recovery")
assert(stand.first_full.year==148 and stand.last_shortfall.year==147 and not next(stand.responses))
assert(stand.region==93 and stand.actor=="settlement_1")
exactly_once(declined)

local hosted=assert(Turn.resolve_community(copy(w),q.id,choose(q,"receive",109),ok))
local hmove=assert(hosted.chronicle[K].towns[q.actor].responses.movement)
assert(hmove.action=="receive" and hmove.people_moved==21 and hmove.other_region==109
    and hmove.materials_debited==.1925 and hmove.chronicle_id==112)
local moved=assert(Turn.resolve_community(w,q.id,key,save("need-moved")))
assert(stamp(w)==held and stamp(moved)==stamp(assert(E.Save.load("need-moved"))))
assert(select(2,Turn.resolve_community(moved,q.id,key,fail_write))=="normal_situation_turn_not_waiting")
local resumed=drive(assert(E.Save.load("need-moved")),140)
local straight=drive(copy(moved),140)
assert(stamp(straight)==stamp(resumed))
local recovery=fact(resumed,140,"confirmed_recovery")
local movement=assert(recovery.responses.movement)
assert(recovery.first_shortfall.year==127 and recovery.sustained_shortfall.year==128
    and recovery.first_full.year==139 and recovery.confirmed_full.year==140)
assert(movement.action=="resettle" and movement.year==127 and movement.people_moved==21
    and movement.chronicle_id==111 and movement.other_region==77 and movement.materials_debited==.77)
recovery.responses.movement.people_moved=-1
assert(fact(resumed,140,"confirmed_recovery").responses.movement.people_moved==21)
exactly_once(resumed)

local flood,offer=drive(assert(Slots.new_standard(16619,true,true)),231)
assert(offer and offer.actor=="settlement_2" and offer.region==35)
local aided=assert(Turn.resolve_community(flood,offer.id,choose(offer,"aid",19),save("need-aid")))
local link=assert(aided.chronicle[K].towns[offer.actor].responses.delivery)
assert(link.year==231 and link.other=="settlement_3" and link.food_received==link.food_debited
    and math.abs(link.food_received-.1548413261668)<1e-10 and link.chronicle_id==nil)
assert(aided.chronicle[K].towns[offer.actor].last.hungry) -- paid AFTER intake, not retrospectively fed
aided=drive(assert(E.Save.load("need-aid")),258)
local a=fact(aided,258,"confirmed_recovery")
assert(a.actor=="settlement_2" and a.region==35 and a.last_shortfall.year==256 and a.first_full.year==257
    and a.responses.delivery.quote_id==offer.id and a.responses.movement==nil)
assert(fact(aided,153,"sustained_shortfall").actor=="settlement_1") -- not the aided town
exactly_once(aided)
local corrupted=copy(aided)
corrupted.chronicle[K].entries[#corrupted.chronicle[K].entries].responses.delivery.other_region=35
assert(#E.Chronicle.need_history(corrupted)==#E.Chronicle.need_history(aided))
assert(not next(fact(corrupted,258,"confirmed_recovery").responses))

-- Small comparator for uninterrupted measurement, owner identity and finite
-- memory; not a natural event, and no insertion in the ordinary Chronicle.
local control={meta={year=0},chronicle={},planet={climate={season_index=1}},
    civilization={settlements={{id="settlement_test",civilization_id="civilization_1",region_id=1,population=10}}}}
assert(Needs.enable(control))
local function sample(y,amount)
    control.meta.year=y
    local samples,record=Needs.sample(control,y)
    if amount~=nil then record(control.civilization.settlements[1],1,amount) end
    Needs.finish(control,y,samples)
end
sample(1,.4);sample(2,.4);sample(3,nil);sample(4,1);sample(5,1)
assert(#Needs.history(control)==1 and Needs.history(control)[1].kind=="sustained_shortfall")
sample(6,.4);sample(7,.4);control.civilization.settlements[1].civilization_id="civilization_2"
sample(8,1);sample(9,1)
assert(#Needs.history(control)==2)
for i=0,19 do local y=10+i*4;sample(y,.5);sample(y+1,.5);sample(y+2,1);sample(y+3,1) end
exactly_once(control)
assert(#Needs.history(control)==Needs.MAX_HISTORY and count(control.chronicle[K].towns)==0)

print(("EON SETTLEMENT NEEDS PASS: natural unchanged no-response y149; y127 resettle #111 → measured y140; y127 receive #112; y231 aid .1548413261668 → measured y258; save/rollback, malformed optional history recovers, original clock/physics, peak tracked=%d, bounded archive=%d")
    :format(peak,Needs.MAX_HISTORY))
