local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function save() return true end
local function pick(list,family)
    for _,q in ipairs(list) do if q.family==family then return q end end
end
local Panel=require "scripts.strategic_project_panel"
local UI=require "scripts.civilization_turn_ui"
local Chapters=require "scripts.chronicle_view"
local function say(...) local s={} for i=1,select("#",...) do s[i]=tostring(select(i,...)) end; print(table.concat(s," "));io.flush() end
local function fresh(seed,stop)
    local w=assert(W.new_standard(seed,true,true))
    while #w.civilization.settlements==0 do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    for _=1,stop do
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,save);assert(w,r) end
        if _==stop then return w,r end
        if r.phase=="choice" and w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
        elseif r.phase=="choice" and r.choice_kind=="community" then
            w=assert(T.resolve_community(w,r.choice_id,"delegate",save))
        end
    end
end
local function host(w,e,slot)
    return {world=w,world_index=slot or 1,selected_region=1,turn_clock=true,view="history",
        history_event=e.id,school_chapter_origin=e,layer="biome"}
end
local function enter(s,r)
    s.view,s.selected_region,s.layer="map",r,"biome"
end
local function refused()error("non-project route must not navigate")end
local cases={{87867631,4,101,147,95},{1466206,3,134,114,75}}
local function proof()
    local ready={}
    for i,rec in ipairs(cases) do
        local seed,stop,id,year,region=unpack(rec)
        local w,r=fresh(seed,stop)
        assert(r.phase=="chapter" and r.event_id==id and w.meta.year==year and w.planet.climate.season_index==1)
        local e=assert(Chapters.links(w,id))
        assert(e.kind=="school" and e.region_id==region)
        local q=T.strategic_offers(w,region)
        local a,b=assert(pick(q,"research")),assert(pick(q,"workshop_program"))
        assert(a.available and b.available and a.town==b.town and a.town=="settlement_1"
            and a.cost==10 and b.cost==6 and not pick(q,"outreach_program"))
        local digest=assert(E.Save.boundary_stamp(w))
        local t=host(w,e)
        local f=T.strategic_offers
        local count=0
        T.strategic_offers=function(...) count=count+1;return f(...) end
        for _=1,40 do assert(Panel.chapter_target(t,e)==region) end
        assert(count==1)
        local current=t.school_project_link
        assert(Panel.open_school(t,e,enter))
        assert(t.view=="map" and t.projects_sheet.region==region and t.projects_sheet.page==1
            and not t.projects_sheet.quote and count==2)
        assert(E.Save.boundary_stamp(w)==digest)
        assert(Panel.action(t,"projects_close",refused) and not t.projects_sheet)
        assert(E.Save.boundary_stamp(w)==digest)
        T.strategic_offers=f
        ready[i]={w=w,e=e,region=region,digest=digest}
        say("SCHOOL",seed,id,year,region,a.town,a.cost,b.cost,"stamp",digest,"quote reads across 40 redraws:",count-1)
    end
    local x=ready[1]
    local archived=host(x.w,x.e)
    archived.school_chapter_origin=nil
    assert(not Panel.chapter_target(archived,x.e) and not Panel.open_school(archived,x.e,refused))
    local wrong=copy(x.e)
    wrong.situation.actors[1].id="settlement_2"
    wrong.situation.costs[1].payer_id="settlement_2"
    assert(not Panel.chapter_target(host(x.w,wrong),wrong))
    local pend,r=fresh(87867631,5)
    assert(r.phase=="choice" and r.choice_kind=="creator" and pend.creator.pending)
    assert(not Panel.chapter_target(host(pend,x.e),x.e))
    local poor=copy(x.w); poor.creator.influence=0
    assert(not Panel.chapter_target(host(poor,x.e),x.e))
    local legacy=copy(x.w);legacy.chronicle.strategic_projects=nil
    assert(not Panel.chapter_target(host(legacy,x.e,2),x.e))
    local stale=host(x.w,x.e)
    assert(Panel.chapter_target(stale,x.e))
    stale.world_index=2
    assert(not Panel.open_school(stale,x.e,refused))
    stale.world_index=1
    assert(Panel.chapter_target(stale,x.e))
    stale.turn_unsaved=true
    assert(not Panel.open_school(stale,x.e,refused))
    local dry=copy(x.w)
    local dry_ui=host(dry,x.e)
    assert(Panel.chapter_target(dry_ui,x.e))
    E.Civilization.region(dry,95).materials=0
    assert(not Panel.open_school(dry_ui,x.e,refused) and not Panel.chapter_target(dry_ui,x.e))
    say("PASS","archive,wrong authentic nearby ID,pending,no Echo,legacy,stale-slot,unsaved,stale affordability")
end
proof()

-- A verified university upgrade is the same ordinary knowledge boundary
-- as opening a school. Use the actual restore/continue path, not a UI stub.
local function university()
    local w=assert(W.new_standard(87867631,true,true))
    local r
    for _=1,70 do
        r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,save);assert(w,r) end
        if r.phase=="chapter" and r.event_id==252 then break end
        if r.phase=="choice" and r.choice_kind=="creator" then
            assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.phase=="choice" and r.choice_kind=="community" then
            local q=assert(T.community_quote(w))
            w=assert(T.resolve_community(w,q.id,q.can_decline and "decline" or "delegate",save))
        end
    end
    assert(r.phase=="chapter" and r.event_id==252 and w.meta.year==322)
    local e=assert(Chapters.links(w,r.event_id))
    assert(e.kind=="university" and e.region_id==44)
    local a=assert(pick(T.strategic_offers(w,44),"research"))
    assert(a.available and a.field=="engineering" and a.cost==10)
    local function restore(world)
        local s={world=world,world_index=1,selected_region=1,turn_clock=true,view="map",layer="biome"}
        UI.restore(s)
        return s
    end
    local digest=assert(E.Save.boundary_stamp(w))
    local s=restore(w)
    assert(s.school_chapter_origin==e and UI.can_continue_chapter(s) and Panel.chapter_target(s,e)==44)
    assert(Panel.open_school(s,e,enter))
    assert(s.view=="map" and s.selected_region==44 and s.projects_sheet.region==44
        and not s.projects_sheet.quote and E.Save.boundary_stamp(w)==digest)
    assert(Panel.action(s,"projects_close",refused) and E.Save.boundary_stamp(w)==digest)
    local archived=restore(w)
    archived.school_chapter_origin=nil
    assert(not Panel.chapter_target(archived,e) and not Panel.open_school(archived,e,refused))
    local moved=copy(w)
    local wrong
    for _,town in ipairs(moved.civilization.settlements) do
        if town.id==a.town then wrong=town;break end
    end
    assert(wrong and wrong.region_id==44)
    wrong.region_id=43
    local stale=restore(moved)
    assert(not Panel.chapter_target(stale,Chapters.links(moved,e.id)))
    local dry=copy(w)
    local dry_ui=restore(dry)
    local dry_e=assert(Chapters.links(dry,e.id))
    assert(Panel.chapter_target(dry_ui,dry_e)==44)
    dry.creator.influence=0
    assert(not Panel.open_school(dry_ui,dry_e,refused) and not Panel.chapter_target(dry_ui,dry_e))
    say("UNIVERSITY",w.meta.seed,e.id,e.year,e.region_id,a.field,a.cost,"archive/stale local site/stale budget refused")
end
university()
