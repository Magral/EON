local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local UI=require "scripts.civilization_turn_ui"
local Story=require "scripts.story_view"
local Nav=require "scripts.ui_navigation"
local Slots=require "scripts.world_slots"
local Selector=require "scripts.turn_event_selector"
local View=require "scripts.chronicle_view"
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
    local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,n) return root.."/"..n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function save(s) return Slots.save(s.world_index,s.world) end
local function show(w,slot)
    local s={turn_clock=true,world=w,world_index=slot}
    Nav.reset(s,w);Story.connect(s,nil);UI.restore(s)
    return s
end
local function observe(w)
    assert(w.creator.pending and E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
end
local function plain_step(w)
    local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng)
    w.rng_states.biosphere=rng:get_state()
end
local function fresh(slot,seed,year)
    local active=Slots.active()
    local current=Slots.load(active)
    local w=assert(Slots.open(slot,{active=active,current=current,seed=seed,time=0}))
    assert(w.meta.seed==seed and w.meta.year==0)
    while w.meta.year<year do
        plain_step(w)
        if w.creator.pending then observe(w) end
    end
    assert(Slots.save(slot,w))
    return w
end
local function go(s)
    assert(Nav.show(s,"map"))
    UI.go(s,save)
    local frames=0
    while s.turn_driving do frames=frames+1;assert(frames<=128);UI.tick(s,save) end
    return assert(T.status(s.world)),frames
end
local function entry(w,id)
    for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end
    error("missing authentic Chronicle record")
end

local function check_focus(w,id,related)
    local stamp=assert(E.Save.boundary_stamp(w))
    local status,group=T.status(w),T.group_for(w,id)
    local current,companion=entry(w,id),entry(w,related)
    local unrelated
    for _,e in ipairs(w.chronicle.entries) do
        if e.id~=id and e.id~=related then unrelated=e;break end
    end
    assert(unrelated)
    local focus=assert(View.turn_focus(w,status,group))
    assert(View.turn_role(focus,current)=="current" and View.turn_role(focus,companion)=="related"
        and not View.turn_role(focus,unrelated))
    status.related_ids[#status.related_ids+1]=unrelated.id
    assert(not View.turn_role(assert(View.turn_focus(w,status,group)),unrelated))
    assert(not View.turn_role(assert(View.turn_focus(w,status)),companion))
    local wrong=copy(status);wrong.stop_tick=wrong.stop_tick-1
    assert(not View.turn_focus(w,wrong,group))
    wrong=copy(status);wrong.event_id=w.chronicle.sequence+1
    assert(not View.turn_focus(w,wrong,group))
    assert(E.Save.boundary_stamp(w)==stamp)
end

-- Two naturally linked pairs, produced after real official seasons on an
-- ordinary world. Use exactly the player-facing TurnUI driver, not a bespoke
-- loop to cross the stop. Direct setup is a fixture, not an age override.
local w=fresh(1,16619,176)
local sliced=copy(w)
assert(T.start(sliced).phase=="seeking" and T.advance(sliced,2).total==2)
assert(E.Save.save(sliced,"pacing-sliced"))
sliced=assert(E.Save.load("pacing-sliced"))
local different_slice=assert(T.advance(sliced,8))
assert(different_slice.event_id==145 and different_slice.related_ids[1]==144 and different_slice.total==4)
local s=show(w,1)
local stop,frames=go(s)
assert(stop.phase=="chapter" and stop.event_id==145 and stop.total==4 and frames==4)
assert(s.view=="history" and s.history_event==145 and stop.related_ids[1]==144 and #stop.related_ids==1)
assert(equal(w,sliced)) -- different slices and an actual mid-turn save
-- Schema-2 saves previously tracked only the latest shown ID, not season
-- provenance. Resume genuine remaining history as singleton; none is lost.
local legacy=copy(w)
legacy.chronicle.world_turn={version=1,model=T.MODEL,phase="chapter",scope={},cursor=144,total=4,
    start_tick=176*4,stop_tick=177*4,event_id=144}
legacy=assert(E.Save.migrate(legacy))
assert(not T.group_for(legacy,144))
local legacy_next=assert(T.start(legacy))
assert(legacy_next.event_id==145 and legacy_next.total==0 and not legacy_next.related_ids)
local a,b=entry(w,144),entry(w,145)
assert(a.kind=="abandoned" and a.region_id==46 and b.kind=="collapse" and b.region_id==0 and a.year==177)
assert(a.society_id==b.society_id and b.year==177)
local by_sibling=assert(T.group_for(w,144))
assert(by_sibling.primary_id==145 and by_sibling.related_ids[1]==144 and by_sibling.tick==177*4)
by_sibling.related_ids[1]=0;stop.related_ids[1]=0
assert(T.related(w,145)[1]==144 and T.status(w).related_ids[1]==144)
local reading=copy(w)
for _=1,5 do assert(not UI.tick(s,save)) end
assert(equal(reading,w)) -- navigation/review never drives time
local loaded=assert(Slots.load(1))
assert(equal(w,loaded))
local reopened=show(loaded,1)
assert(reopened.history_event==145 and T.group_for(loaded,144).primary_id==145)
check_focus(loaded,145,144)

-- No zero-time duplicate chapter; next explicit turn reaches the real y182
-- prompt. Same role and event order across a different per-call slice size.
local alternate=copy(loaded)
assert(T.start(alternate).phase=="seeking")
local alt
repeat alt=assert(T.advance(alternate,7)) until alt.phase~="seeking"
stop,frames=go(reopened)
assert(stop.phase=="choice" and stop.choice_kind=="creator" and stop.choice_id==12 and stop.total==20 and frames==20)
assert(reopened.creator_modal and loaded.meta.year==182 and equal(loaded,alternate))
local before=copy(loaded)
assert(T.advance(loaded,7).steps==0 and equal(loaded,before))
observe(loaded);Nav.close_creator(reopened,loaded);assert(save(reopened))
stop,frames=go(reopened)
assert(stop.phase=="chapter" and stop.event_id==158 and stop.related_ids[1]==157 and stop.total==40 and frames==40)
assert(loaded.meta.year==192 and entry(loaded,158).predecessor_id=="civilization_1")
assert(entry(loaded,157).kind=="founding" and entry(loaded,158).kind=="revival")
assert(T.related(loaded,145)[1]==144 and T.group_for(loaded,157).primary_id==158)
check_focus(assert(Slots.load(1)),158,157)
assert(equal(loaded,assert(Slots.load(1))))

-- The same completed boundary really can include both an urgent Creator
-- choice and an unrelated settlement fact. It must not be hidden or rerolled.
local ordinary=fresh(2,1466206,149)
local gate=show(ordinary,2)
stop,frames=go(gate)
assert(stop.phase=="choice" and stop.choice_id==10 and ordinary.meta.year==150 and frames==4)
assert(gate.creator_modal and ordinary.creator.pending.kind=="recovery")
assert(not View.turn_focus(ordinary,stop))
assert(entry(ordinary,190).kind=="settlement" and entry(ordinary,190).region_id==74)
local same_gate=assert(Slots.load(2))
assert(equal(ordinary,same_gate) and T.status(same_gate).choice_id==10)
local paused=show(same_gate,2)
assert(paused.creator_modal and T.start(same_gate).choice_id==10)
local region=same_gate.planet.map.regions[same_gate.creator.pending.region_id]
local damage=region.disturbance
assert(E.Creator.choose(same_gate,10,"restore"));E.Chronicle.collect(same_gate)
assert(region.disturbance<damage and same_gate.creator.accounting.spent==12)
Nav.close_creator(paused,same_gate);assert(save(paused))
stop,frames=go(paused)
assert(stop.phase=="chapter" and stop.event_id==190 and stop.total==0 and frames==0)
assert(paused.history_event==190 and same_gate.meta.year==150 and same_gate.creator.accounting.chosen==1)
assert(equal(same_gate,assert(Slots.load(2))))
assert(entry(same_gate,190).kind=="settlement" and #T.related(same_gate,190)==0)

-- Pure guard against grouping merely adjacent IDs, equal dates or an explicit
-- player-action outcome. This is a comparator test, not a generated example.
local other={id=145,year=177,source="civilization",society_id="civilization_9",kind="abandoned",detail=a.detail}
local head=copy(b);head.id=146
local protected=copy(a);protected.id=147;protected.explicit_outcome=true
local packets=Selector.packets({a,other,head,protected},177*4,177)
assert(#packets==3 and packets[1].id==146 and packets[1].related[1]==144)
assert(packets[2].id==145 and not packets[2].related and packets[3].id==147 and not packets[3].related)
assert(#Selector.packets({a,b},177*4)==2) -- old backlog has no proven tick
-- A genuine normal-turn chapter can call the same command directly.
-- Archive pages, unresolved choices, and visits on the map cannot run the clock.
local normal=assert(Slots.new_standard(1466206,true,true))
while normal.meta.year<113 do
    plain_step(normal)
    if normal.creator.pending then observe(normal) end
end
assert(Slots.save(3,normal))
local live=show(normal,3)
local current=go(live)
assert(current.phase=="chapter" and current.event_id==134 and live.world.meta.year==114)
assert(UI.can_continue_chapter(live))
local baseline=assert(E.Save.boundary_stamp(live.world))
local be=copy(live.world)
local old_id=91
assert(entry(live.world,old_id))
local contrast={
    {history_event=old_id},
    {history_visit=current.event_id,history_visit_kind="CHRONICLE REGION"},
    {history_reading_site=current.event_id},
    {turn_unsaved=true}, {save_blocked=true}, {story_book=true}, {legacy_saved="saved"},
    {creator_modal=true}, {founding_read=current.event_id}, {projects_sheet={}},
}
for _,changes in ipairs(contrast) do
    local h=copy(live)
    for k,v in pairs(changes) do h[k]=v end
    assert(not UI.can_continue_chapter(h))
    UI.go(h,function()error("non-current read attempted to save a turn")end)
    assert(h.view=="history" and not h.turn_driving and not UI.tick(h,save)
        and E.Save.boundary_stamp(h.world)==baseline)
end
local with_pending=copy(live)
local next_choice=copy(before.creator.pending)
assert(next_choice)
with_pending.world.creator.pending=next_choice
assert(not UI.can_continue_chapter(with_pending))
UI.go(with_pending,function()error("pending choice attempted to advance")end)
assert(with_pending.view=="history" and not with_pending.turn_driving)
local read=copy(live)
assert(Nav.show(read,"map")) -- the existing «К планете» still just navigates
assert(not UI.tick(read,save) and E.Save.boundary_stamp(read.world)==baseline)
-- Only an exact current-chapter round trip can restore the Continue button.
-- The map and archived site reads are still paused and never advance by return.
local trip=copy(live)
local travel_event=assert(entry(trip.world,current.event_id))
local origin=assert(UI.chapter_visit(trip,travel_event))
trip.history_visit,trip.history_reading_site,trip.history_visit_kind=travel_event.id,travel_event.id,"CHRONICLE REGION"
Nav.show(trip,"map")
assert(not UI.ready(trip) and not UI.tick(trip,save))
Nav.show(trip,"history")
trip.history_event=travel_event.id
require("scripts.k2_history_view").clear_focus(trip)
assert(not UI.can_continue_chapter(trip))
assert(UI.resume_chapter_visit(trip,origin) and UI.can_continue_chapter(trip))
assert(not UI.tick(trip,save) and E.Save.boundary_stamp(trip.world)==baseline)
local archived=copy(trip)
archived.history_event,archived.history_reading_site=old_id,old_id
assert(not UI.chapter_visit(archived,entry(archived.world,old_id))
    and not UI.resume_chapter_visit(archived,origin) and not UI.can_continue_chapter(archived))
trip.history_reading_site=travel_event.id
trip.world_index=2
assert(not UI.resume_chapter_visit(trip,origin) and not UI.can_continue_chapter(trip))
trip.world_index=origin.slot
trip.world.creator.pending=copy(next_choice)
assert(not UI.resume_chapter_visit(trip,origin) and not UI.can_continue_chapter(trip))
local direct=show(live.world,3)
assert(UI.can_continue_chapter(direct))
UI.go(direct,save)
assert(direct.view=="map" and direct.turn_driving)
while direct.turn_driving do UI.tick(direct,save) end
assert(Slots.save(3,be))
local from_map=show(be,3)
local next_stop=go(from_map)
assert(T.status(direct.world).event_id==next_stop.event_id
    and T.status(direct.world).choice_id==next_stop.choice_id
    and direct.world.meta.year>114 and equal(direct.world,from_map.world))
print("EON CURRENT CHAPTER PASS",current.event_id,"direct action matches ordinary map turn",next_stop.phase,
    direct.world.meta.year,"archive/pending/map visit and read-only routes blocked")
print("EON PACING PASS: 16619 y177 145+144, y182 Creator 12, y192 158+157; 1466206 y150 genuine choice before unrelated 190 with no tick; persisted current/related focus is read-only")
return true
