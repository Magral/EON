local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local UI=require "scripts.civilization_turn_ui"
local Nav=require "scripts.ui_navigation"
local Story=require "scripts.story_view"
local Legacy=require "scripts.civilization_turn_legacy"
local Rules=require "scripts.situation_rule_catalog"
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
local function near(a,b) return math.abs(a-b)<1e-10 end
if not sys or not sys.get_save_file then
    local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,n) return tmp.."/"..n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function save(s) return Slots.save(s.world_index,s.world) end
local function show(w,slot)
    local s={turn_clock=true,world=w,world_index=slot}
    Nav.reset(s,w);Story.connect(s,nil);UI.restore(s)
    return s
end
local function confirm(s,action)
    local p=assert(s.world.creator.pending)
    local year,when=s.world.meta.year,s.world.planet.climate.season_index
    assert(E.Creator.choose(s.world,p.id,action))
    E.Chronicle.collect(s.world)
    assert(save(s))
    Nav.close_creator(s,s.world)
    assert(s.world.meta.year==year and s.world.planet.climate.season_index==when)
end
local function go(s)
    assert(Nav.show(s,"map"))
    UI.go(s,save)
    local frames=0
    while s.turn_driving do frames=frames+1;assert(frames<=128);UI.tick(s,save) end
    return frames
end
local function settle_view(s)
    if s.creator_modal then confirm(s,"observe") end
end
local function next_family(s,family)
    for _=1,80 do
        if s.creator_modal then
            local q=assert(E.Creator.situation(s.world))
            if q.family==family then return q end
            settle_view(s)
        end
        go(s)
        assert(s.world.meta.year<260)
    end
    error("missing natural Creator family "..family)
end
local function by_key(q,key)
    for _,a in ipairs(q.actions) do if a.key==key then return a end end
end
local function discounted(authority)
    local state=copy(authority);state.creator.influence=0
    local q=assert(E.Creator.situation(state))
    assert(not q.actions[1].available and q.actions[#q.actions].available)
    assert(select(2,E.Creator.choose(state,q.id,q.actions[1].key))=="insufficient_influence")
end
local function fresh(slot,seed)
    local active=Slots.active()
    local current=Slots.load(active)
    local w=assert(Slots.open(slot,{active=active,current=current,seed=seed,time=0}))
    assert(w.meta.year==0 and E.Creator.situation(w)==nil)
    for _,r in ipairs(Rules.eligible(w)) do assert(r.family~="knowledge") end
    return show(w,slot)
end

-- Editorial action plates must remain stable illustrations of the rule,
-- not seed-specific invented places. The content is unique by action.
local Visual=require "scripts.creator_card_art"
local Sheet=require "scripts.situation_panel_view"
local distinct={}
for _,key in ipairs{"restore","adapt","mediate","shelter","relief","conserve","heal","immunity","inspire","diversify","observe"} do
    local rgba=Visual.raster(1,1,1,key,5)
    assert(#rgba==Visual.WIDTH*Visual.HEIGHT*4)
    assert(rgba==Visual.raster(1466206,110,150,key,12))
    assert(not distinct[rgba])
    distinct[rgba]=key
end
local negative={effects={{metric="disturbance",unit="index",operation="add_per_application",amount=-.045},
    {metric="fertility",unit="index",operation="add_per_application",amount=.018}}}
local rows=assert(Sheet.delta_rows(negative))
assert(rows[1]=="Разрушение до -4,5 п. п." and rows[2]=="Плодородие до +1,8 п. п.")
assert(Sheet.delta_line(negative)==table.concat(rows," · ").." за год действия.")
-- Actual normal world route and controller, not an injected aged save.
local forest=fresh(1,87867631)
local q=next_family(forest,"knowledge")
assert(q.rule_id=="society_knowledge" and q.channel=="creator" and q.id==8 and q.year==118)
assert(forest.creator_modal and forest.world.meta.year==118)
assert(q.actors[1].kind=="society" and q.actors[1].id=="civilization_1")
local cooperation=assert(q.facts.cooperation)
local inspire=assert(by_key(q,"inspire"))
local conserve=assert(by_key(q,"conserve"))
assert(inspire.costs[1].amount==12 and inspire.effects[1].metric=="knowledge" and inspire.effects[1].amount==.22
    and conserve.costs[1].amount==9 and conserve.effects[1].metric=="conservation")
-- An unresolved intelligent-producer portrait or an absent attained
-- equipment record must not become an expanded knowledge scene.
local InsightArt=require "scripts.creator_insight_plate"
local SheetView=require "scripts.situation_panel_view"
local function insight_art(w)
    local p=w.creator.pending;local q=E.Creator.situation(w)
    return InsightArt.read(w,p,q,SheetView.options(q,E.Creator.options(w)))
end
assert(not insight_art(forest.world))
local forest_exact=assert(Slots.load(1))
q.facts.knowledge=-99;q.actions[1].effects[1].amount=999
assert(equal(forest_exact,forest.world))
assert(E.Creator.situation(forest.world).actions[1].effects[1].amount==.22)
discounted(forest.world)
local knowledge=E.Creator.situation(forest.world).facts.knowledge
confirm(forest,"inspire")
local v=forest.world.civilization.societies[1]
assert(near(v.knowledge,knowledge+.22) and forest.world.creator.accounting.spent==12)
local alternative=show(copy(forest_exact),1)
confirm(alternative,"conserve")
assert(near(alternative.world.civilization.societies[1].culture.cooperation,cooperation+.009))
assert(near(alternative.world.civilization.societies[1].knowledge,knowledge) and alternative.world.creator.accounting.spent==9)
local control=show(copy(forest_exact),1)
confirm(control,"observe")
assert(near(control.world.civilization.societies[1].knowledge,knowledge) and control.world.creator.accounting.spent==0)
assert(not E.Creator.situation(control.world))

-- Same family is reusable in a second generated world, with different
-- thresholds/state. Same ordinary play continues into a different family.
local valley=fresh(2,1466206)
local q2=next_family(valley,"knowledge")
assert(q2.rule_id==q.rule_id and q2.year==86 and q2.id==6 and valley.world.meta.year==86)
settle_view(valley)
-- The ordinary UI route can reach the same technology level without
-- retaining enough portrait evidence to illustrate its attained equipment.
-- This is intentionally a fail-closed case, not grounds for fake art.
local q102=next_family(valley,"knowledge");assert(q102.year==102 and not insight_art(valley.world))
settle_view(valley)
local q118=next_family(valley,"knowledge");assert(q118.year==118 and q118.id==8)
local context=valley.world
local stamp_context=assert(E.Save.boundary_stamp(context))
assert(context.creator.pending.region_id==nil and not insight_art(context))
assert(E.Save.boundary_stamp(context)==stamp_context)
settle_view(valley)
local q3=next_family(valley,"environment")
assert(q3.year==150 and q3.id==10 and q3.rule_id=="terrain_recovery")
assert(valley.creator_modal and q3.actors[1].kind=="region" and q3.actors[1].region_id==110)
assert(q3.facts.disturbance>.18)
local restore=assert(by_key(q3,"restore"))
assert(restore.costs[1].amount==12 and restore.effects[1].amount==-.045)
-- Recovery art: source record, current region and current representative
-- species must agree. Neither the archived storm nor the specimen claims a
-- predicted effect. The significant surviving producer is not a civilization.
local Recovery=require "scripts.creator_recovery_plate"
local Sheet=require "scripts.situation_panel_view"
local live=valley.world
local function read_recovery(w)
    local p=w.creator.pending
    local q=E.Creator.situation(w)
    return Recovery.read(w,p,q,Sheet.options(q,E.Creator.options(w)))
end
local before_art=assert(E.Save.boundary_stamp(live))
local art=assert(read_recovery(live))
assert(art.region.id==110 and art.incident.hazard_kind=="storm" and art.incident.native_id==4
    and art.incident.incident_year==149 and art.subject.id=="spore_fern" and art.subject.role=="producer"
    and art.subject.populations[110]>49)
assert(E.Save.boundary_stamp(live)==before_art)
local wrong=copy(live)
for _,h in ipairs(wrong.planet.climate.disaster_log) do if h.id==4 then h.severity=h.severity+.02 end end
assert(not read_recovery(wrong))
wrong=copy(live)
for i=#wrong.chronicle.entries,1,-1 do
    local e=wrong.chronicle.entries[i]
    if e.id==186 then table.remove(wrong.chronicle.entries,i) end
end
assert(not read_recovery(wrong))
wrong=copy(live)
wrong.planet.map.regions[110].disaster_type="flood"
assert(not read_recovery(wrong))
wrong=copy(live)
for _,sp in ipairs(wrong.planet.biosphere.species) do sp.populations[110]=0 end
assert(not read_recovery(wrong))
-- Check both scopes against the first authoritative application on a copy
-- of the ordinary pause. The illustrated fern is not the whole action.
local opts=Sheet.options(q3,E.Creator.options(live))
local n=assert(Recovery.scope(live,art,opts))
local trial=copy(live);assert(E.Creator.choose(trial,trial.creator.pending.id,"adapt"))
local affected=0
for i,sp in ipairs(live.planet.biosphere.species) do
    local actual=trial.planet.biosphere.species[i].traits
    if not sp.extinct and (sp.populations[110] or 0)>0 then
        affected=affected+1
        assert(near(actual.resilience,math.min(1,sp.traits.resilience+.012)))
        assert(near(actual.efficiency,math.max(0,sp.traits.efficiency-.004)))
    else assert(equal(actual,sp.traits)) end
end
assert(affected==n and E.Save.boundary_stamp(live)==before_art)
local altered=copy(opts);altered[2].effects[2].amount=.004
assert(not Recovery.scope(live,art,altered))
local pre=assert(Slots.load(2))
confirm(valley,"restore")
local terrain=valley.world.planet.map.regions[110]
assert(near(terrain.disturbance,math.max(0,q3.facts.disturbance-.045)))
assert(near(terrain.fertility,math.min(1,q3.facts.fertility+.018)) and valley.world.creator.accounting.spent==12)
assert(equal(valley.world,assert(Slots.load(2))))
local nochange=show(pre,2)
confirm(nochange,"observe")
assert(near(nochange.world.planet.map.regions[110].disturbance,q3.facts.disturbance))

-- A second channel using the same display shape, no automatic Creator
-- intervention, no false world rewrite from reading the existing Book quote.
local job,p=Slots.begin_chronicle_start()
while p.phase=="preparing" do p=assert(Slots.step_chronicle_start(job,8)) end
local c=assert(Rules.community(p.offer))
assert(c.channel=="community" and c.rule_id=="community_shortage_response" and c.actors[1].region_id==93)
assert(by_key(c,p.offer.actions[1].key).costs[1].resource=="materials" and by_key(c,"delegate").available)
for _,a in ipairs(c.actions) do
    if a.kind=="aid" then assert(a.costs[1].payer_id=="settlement_10" and a.effects[1].operation=="projected") end
end
local port=assert(Slots.create_from_chronicle_start(3,job))
assert(equal(Rules.community(Legacy.status(port)),c) and not E.Creator.situation(port))
assert(port.meta.year==194 and port.creator.accounting.spent==0)

print(("EON GENERIC SITUATION RULES PASS: knowledge 87867631 y118 and 1466206 y86; terrain 1466206 r110 y150 %.9f -> %.9f; real separate community channel y195"):
    format(q3.facts.disturbance,terrain.disturbance))
return true
