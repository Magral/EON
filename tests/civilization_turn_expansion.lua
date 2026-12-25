local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local C=require "scripts.civilization_turn_situations"
local R=require "scripts.situation_rule_catalog"
local Runtime=require "scripts.situation_runtime"
local Slots=require "scripts.world_slots"
local function copy(t)
    if type(t)~="table" then return t end
    local out={} for k,v in pairs(t) do out[k]=copy(v) end; return out
end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,
        save=function(k,w) files[k]=copy(w);return true end,load=function(k) return copy(files[k] or {}) end}
end
local function save(slot) return function(w) return Slots.save(slot,w) end end
local function ok() return true end
local function refuse() return false,"controlled_save_failure" end
local function dont_save() error("unexpected write") end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function physical(w)
    local a=copy(w)
    a.chronicle.world_turn,a.chronicle.normal_situations,a.chronicle.normal_situation_pending=nil,nil,nil
    return stamp(a)
end
local function prefix(seed,year)
    local w=E.WorldGen.generate(seed); assert(C.enable(w,true))
    local r=assert(T.start(w))
    while w.meta.year<year-1 or w.planet.climate.season_index~=4 do
        if r.phase=="seeking" then w,r=T.advance_detached(w,ok); assert(w,r)
        elseif r.phase=="choice" then
            if r.choice_kind=="creator" then
                assert(E.Creator.choose(w,r.choice_id,"observe")); E.Chronicle.collect(w); r=assert(T.start(w))
            else
                local q=assert(T.community_quote(w)); local cmd=q.rule_id=="settlement_expansion" and "delegate" or "decline"
                w,r=T.resolve_community(w,r.choice_id,cmd,ok); assert(w,r)
            end
        else assert(r.phase=="chapter" or r.phase=="quiet" or r.phase=="community_result");r=assert(T.start(w)) end
    end
    assert(not w.creator.pending and not T.community_quote(w)); r=assert(T.start(w)); assert(r.phase=="seeking")
    return w
end
-- The two real settlement candidates show the same raw site values in both layouts.
local function check_food_base_labels(w,q,width,height,ordinary,without_deposits)
    local Panel=require "scripts.legacy_turn_panel"
    local present,foot,actions={},{},{}
    local food_y,deposit_y={},{}
    local function noop() end
    local v=vmath
    if not vmath then vmath={vector4=noop} end
    local host={world=w,world_index=1,buttons={},legacy_modal={world=w,slot=1,mode="community",quote=q}}
    Panel.draw(host,{width=width,height=height},q,{box=noop,colors={},wrap=ordinary and noop,
        text=function(_,_,y,label)
            present[#present+1]=label
            if label:find("Основа питания:",1,true) then food_y[#food_y+1]=y end
            if label:find("Залежи минералов:",1,true) then deposit_y[#deposit_y+1]=y end
            if label:find("которые создают себе пищу",1,true) or label=="Это не запасы пищи и не прогноз." or label:find("Залежи нужно добыть.",1,true) then
                foot[#foot+1]=y
            end
        end,button=function(_,_,y,_,h,_,action)
            if action=="legacy_delegate" then actions[#actions+1]=y+h*.5 end
        end})
    vmath=v
    local all=table.concat(present,"|")
    for _,a in ipairs(q.actions) do
        assert(all:find("Основа питания: "..("%.2f"):format(a.site.producers):gsub("%.",","),1,true))
    end
    for _,a in ipairs(q.actions) do
        if without_deposits then
            assert(not all:find("Залежи минералов:",1,true))
        else
            local val=w.planet.map.regions[a.region].minerals
            assert(all:find("Залежи минералов: "..("%.2f"):format(val):gsub("%.",",").." усл. ед.",1,true))
            assert(all:find("Залежи нужно добыть.",1,true))
        end
    end
    if not without_deposits then
        assert(#food_y==2 and #deposit_y==2)
        for i=1,2 do assert(food_y[i]-deposit_y[i]>=16) end
    end
    assert(not all:find("производител",1,true) and not all:find("продуцент",1,true))
    assert(#foot==2 and #actions==1 and foot[1]-foot[2]>=15 and foot[2]-actions[1]>=25)
end
local first_before,first_choice
for slot,k in ipairs({{1331161550,142,109,110,108,.759019780172,408753647}, {69651375,159,50,66,51,.765234048717,1021554330}}) do
    local seed,year,origin,best,other,food,rng=unpack(k)
    local w=prefix(seed,year);local before=stamp(w)
    assert(select(2,T.advance_detached(w,refuse))=="normal_situation_save_failed" and stamp(w)==before)
    local held,r=T.advance_detached(w,save(slot)); assert(held and r.phase=="choice" and r.choice_kind=="community" and r.steps==0)
    assert(physical(held)==physical(w) and stamp(w)==before)
    held=assert(Slots.load(slot));local q=assert(T.community_quote(held));assert(q.id==r.choice_id)
    assert(q.rule_id=="settlement_expansion" and not q.can_decline and q.can_delegate and q.region==origin and q.year==year)
    assert(q.actions[1].region==best and q.actions[2].region==other and q.actions[1].site.biome~=q.actions[2].site.biome)
    assert(q.actions[1].site.habitat<q.actions[2].site.habitat and q.actions[1].site.producers>q.actions[2].site.producers)
    assert(q.fact.food_security==1 and q.fact.people==26 and q.fact.material_cost==1 and q.fact.material_arrival==.5)
    local old_pending=stamp(held)
    check_food_base_labels(held,q,700,500,true)
    check_food_base_labels(held,q,640,480,false)
    if slot==1 then
        local missing=copy(held);missing.planet.map.regions[other].minerals=nil
        local old=stamp(missing);check_food_base_labels(missing,q,700,500,true,true);assert(old==stamp(missing))
        missing.planet.map.regions[other].minerals="12"
        check_food_base_labels(missing,q,640,480,false,true)
        local invalid=copy(held);invalid.chronicle.normal_situation_pending.actions[1]=false
        check_food_base_labels(invalid,q,700,500,true,true)
        local stale=copy(q);stale.id=q.id.."_older"
        check_food_base_labels(held,stale,700,500,true,true)
    end
    assert(stamp(held)==old_pending)
    assert(E.Save.save(held,"expansion_pending_"..slot)) -- reusable exact native fixture
    print(("EON CIVIC EXPANSION QUOTE seed=%d y%d sites=%d/%d producer biomass %.6f/%.6f"):format(seed,year,best,other,
        q.actions[1].site.producers,q.actions[2].site.producers))
    assert(select(2,T.resolve_community(held,q.id,"decline",dont_save))=="invalid_normal_situation_action")
    assert(select(2,T.resolve_community(held,q.id,"site:1",dont_save))=="invalid_normal_situation_action")
    assert(select(2,T.resolve_community(held,q.id,q.actions[2].key,refuse))=="normal_situation_save_failed")
    assert(stamp(held)==old_pending and stamp(assert(Slots.load(slot)))==old_pending)
    local stale=copy(held); stale.planet.map.regions[1].pollution=stale.planet.map.regions[1].pollution+.01
    assert(select(2,T.resolve_community(stale,q.id,q.actions[1].key,dont_save))=="stale_normal_situation")
    local vanilla=copy(w); vanilla.chronicle.normal_situations.expansion=nil
    vanilla=assert(T.advance_detached(vanilla,ok))
    local delegated,p=T.resolve_community(copy(held),q.id,"delegate",ok)
    assert(delegated and p.phase=="chapter" and p.receipt.event.id==p.event_id and p.receipt.event.other_region==best)
    local projected=copy(delegated)
    local count=0
    for _,entry in ipairs(projected.chronicle.entries) do if entry.civic then
        local proof=assert(E.Chronicle.civic_founding(entry))
        assert(entry.id==p.event_id and proof.authorization=="delegated" and proof.id==q.id)
        entry.civic=nil;count=count+1
    end end
    for _,entry in ipairs(projected.civilization.events) do if entry.civic then
        assert(entry.civic.quote_id==q.id and entry.civic.authorization=="delegated" and entry.detail=="expansion"
            and entry.year==q.year and entry.region_id==best)
        entry.civic=nil;count=count+1
    end end
    assert(count==2 and physical(projected)==physical(vanilla)) -- precisely the new optional tags, never native facts
    local alternate,a=T.resolve_community(held,q.id,q.actions[2].key,save(slot))
    assert(alternate and a.phase=="chapter" and a.steps==1 and a.event_id==a.receipt.event.id)
    local e=a.receipt.event
    assert(e.region==origin and e.other_region==other and e.result=="founded" and e.moved==26
        and math.abs(e.provisions-food)<1e-10 and e.cost==1 and e.material_arrival==.5)
    alternate=assert(Slots.load(slot)); assert(T.status(alternate).event_id==e.id and C.last(alternate).event.id==e.id)
    assert(alternate.meta.year==year and alternate.planet.climate.season_index==1 and alternate.rng_states.biosphere==rng)
    assert(delegated.rng_states.biosphere==alternate.rng_states.biosphere)
    local count=0
    for _,entry in ipairs(alternate.chronicle.entries) do
        if entry.year==year then local proof=R.observation(entry)
            if proof and proof.rule_id=="settlement_expansion" then
                assert(entry.id==e.id and proof.actors[2].region_id==other);count=count+1
            end
        end
    end
    assert(count==1 and not T.community_quote(alternate))
    assert(select(2,T.resolve_community(alternate,q.id,q.actions[2].key,dont_save))=="normal_situation_turn_not_waiting")
    assert(T.start(alternate).event_id~=e.id and alternate.meta.year==year)
    local remembered=copy(w);remembered.chronicle.normal_situations.expansion_pairs={[q.pair]=true}
    local no_repeat,stop=T.advance_detached(remembered,ok)
    assert(no_repeat and stop.phase=="chapter" and not T.community_quote(no_repeat) and physical(no_repeat)==physical(vanilla))
    local Archive=require "scripts.chronicle_view"
    local Followup=require "scripts.chronicle_foundation_followup"
    local record=assert(Archive.recorded_site(alternate,e.id))
    assert(not Followup.read(alternate,record)) -- no new observation in its founding year
    local later=copy(alternate)
    repeat
        local stage=assert(T.status(later))
        if stage.phase=="seeking" then later=assert(T.advance_detached(later,ok))
        elseif stage.phase=="choice" then
            if stage.choice_kind=="creator" then
                assert(E.Creator.choose(later,stage.choice_id,"observe")); E.Chronicle.collect(later)
                assert(T.start(later))
            else
                local offer=assert(T.community_quote(later))
                local command=offer.rule_id=="settlement_expansion" and "delegate" or "decline"
                later=assert(T.resolve_community(later,offer.id,command,ok))
            end
        else assert(T.start(later)) end
    until later.meta.year>year
    local live_stamp=stamp(later)
    local view=assert(Followup.read(later,record))
    assert(view.current==year+1 and view.founded==year and view.region==other and view.town==e.other)
    assert(view.line:find("Добыто за "..(year+1).." год:",1,true) and view.line:find("усл. ед.",1,true))
    assert(live_stamp==stamp(later))
    local wrong_town=copy(later)
    for _,t in ipairs(wrong_town.civilization.settlements) do
        if t.id==e.other then t.id=e.other.."_replacement" end
    end
    assert(not Followup.read(wrong_town,record)) -- same region, different town
    local wrong_actor=copy(later)
    for _,t in ipairs(wrong_actor.civilization.settlements) do
        if t.id==e.other then t.civilization_id="civilization_unrelated" end
    end
    assert(not Followup.read(wrong_actor,record)) -- same ID, no longer the same society
    local ambiguous=copy(later)
    for _,t in ipairs(ambiguous.civilization.settlements) do
        if t.id==e.other then
            local twin=copy(t);twin.id=e.other.."_neighbour"
            ambiguous.civilization.settlements[#ambiguous.civilization.settlements+1]=twin;break
        end
    end
    assert(not Followup.read(ambiguous,record)) -- no accidental attachment to a second live map marker
    if slot==1 then first_before,first_choice=copy(w),copy(held) end
    print(("EON CIVIC EXPANSION REAL seed=%d y%d r%d alternate=%d native=%d 26 people, %.9f food, no extra tick and observe parity"):format(seed,year,origin,other,best,e.provisions))
end

-- Neither two ocean variants with equal fit nor a dominated forest is a civic dilemma.
for _,k in ipairs({{1466206,117},{1047290,117}}) do
    local plain,r=T.advance_detached(prefix(k[1],k[2]),ok)
    assert(plain and r.phase=="chapter" and not T.community_quote(plain))
end

-- Deliberate priority controls. No genuine conflict occurred in the separate
-- 8-world scan. These hooks force collision on an otherwise real winter.
local original=E.Creator.step
local function creator_collision(alt_only)
    E.Creator.step=function(w,y)
        local result=original(w,y)
        local reaches=not alt_only
        if alt_only then for _,s in ipairs(w.civilization.settlements) do if s.region_id==108 then reaches=true end end end
        if y==142 and reaches then assert(not w.creator.pending); w.creator.pending={id=199001} end
        return result
    end
end
creator_collision(false)
local world,creator=T.advance_detached(copy(first_before),ok)
E.Creator.step=original
assert(world and creator.phase=="choice" and creator.choice_kind=="creator" and creator.choice_id==199001
    and world.meta.year==142 and not T.community_quote(world))
creator_collision(true)
local fallback,done=T.advance_detached(copy(first_before),ok)
local before=stamp(first_choice)
local pending=assert(T.community_quote(first_choice))
assert(select(2,T.resolve_community(first_choice,pending.id,pending.actions[2].key,dont_save))=="normal_expansion_season_conflict")
E.Creator.step=original
assert(fallback and done.phase=="chapter" and not T.community_quote(fallback) and stamp(first_choice)==before)
local raw=assert(R.observation(fallback.chronicle.entries[#fallback.chronicle.entries])); assert(raw.actors[2].region_id==110)

local old_trade=Runtime.before_trade
Runtime.before_trade=function(w,year)
    local run=Runtime.session(w)
    if year==142 and run and run.explicit_only then
        -- Intentional fake competing prompt only to assert precedence; never resolve it.
        run.choose({year=year,fact={id="synthetic_priority_fixture",region=101},actions={{key="a"},{key="b"}}})
    end
    return old_trade(w,year)
end
local shortage,blocked=T.advance_detached(copy(first_before),ok)
Runtime.before_trade=old_trade
assert(shortage and blocked.phase=="choice" and blocked.choice_kind=="community" and blocked.steps==0)
assert(T.community_quote(shortage).actor=="synthetic_priority_fixture" and not T.community_quote(shortage).rule_id
    and physical(shortage)==physical(first_before))
print("EON CIVIC EXPANSION PASS: actual site geometry and balanced debit, durable one-turn replay, exact no intervention, modeled priority controls")
return true
