local inspect=...
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local V=require "scripts.chronicle_view"
local H=require "scripts.house_duties"
local function copy(t)
    if type(t)~="table" then return t end
    local branch={};for k,v in pairs(t) do branch[k]=copy(v) end;return branch
end
local bundled=sys and sys.get_save_file and sys.get_config_int
if not bundled then
    local files={}
    sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,
        load=function(k)return copy(files[k])end}
end
local function yes() return true end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function find(list,predicate)
    for _,x in ipairs(list) do if predicate(x) then return x end end
end
local function contains(s,t) return s:find(t,1,true)~=nil end
local function step(w)
    local r=assert(T.start(w))
    while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
    if r.phase=="choice" and r.choice_kind=="creator" then
        assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
    elseif r.phase=="choice" and r.choice_kind=="community" then
        w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
    else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet") end
    return w
end
local function seek(w,predicate,max)
    for _=1,max do
        local e=predicate(w)
        if e then return w,e end
        w=step(w)
    end
    error("ordinary turn did not reach the record")
end
local function start(seed,year)
    local w=assert(W.new_standard(seed,true,true))
    while w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    return w
end
local function record(w,name,id)
    return find(w.chronicle.entries,function(e)
        return e.kind=="strategic_finished" and e.data.family==name and e.data.id==id
    end)
end
local function native(w,actor)
    return find(w.civilization.events,function(e)
        return e.civilization_id==actor and e.kind=="technology" and e.detail=="Металлургия"
    end)
end
local function offer(w,region,key)
    return find(T.strategic_offers(w,region),function(q)return q.family==key and q.available end)
end
local cases={
    {15050,459,11,"lineage.civilization_3.5",462,418},
    {87867631,150,95,"lineage.civilization_1.2",153,108,174,123},
    {1466206,118,75,"lineage.civilization_1.4",121,147,141,187},
}
local function scene(c)
    local seed,begin,region,person,paid_year,paid_id,tech_year,tech_id=unpack(c)
    local base=start(seed,begin)
    local start_hash=stamp(base)
    local q=assert(offer(base,region,"workshop_program"))
    local started,program=assert(T.support_project(base,q,yes))
    local ready,ret=seek(started,function(w)return offer(w,region,"workshop_retool")end,16)
    local holder=assert(find(T.house_duty_candidates(ready,ret),function(p)return p.id==person end))
    local armed,commit=assert(T.support_project(ready,ret,yes,{house=holder.house_id,person=holder.id}))
    local done,finish=seek(armed,function(w)return record(w,"workshop_retool",commit.data.id)end,16)
    assert(finish.id==paid_id and finish.year==paid_year and stamp(base)==start_hash)
    local evidence=assert(V.project_result(finish,done.chronicle.entries,done))
    local clerk=assert(H.evidence(evidence.paid_entry))
    local observed=evidence.paid_entry.data.measure
    assert(clerk.person==person and observed.ordinary_town_spend>0 and observed.industry_after>observed.industry_before
        and observed.material_before-observed.material_after>.19)
    assert(contains(evidence.body,"Обычные работы уже потребовали часть запасов.")
        and contains(evidence.body,holder.name) and not contains(evidence.body,"Металлургия")
        and not contains(evidence.body,"изобрёл") and not contains(evidence.body,"стан"))
    print("WORKSHOP",seed,region,finish.id,finish.year,holder.id,observed.ordinary_town_spend,T.status(done).event_id,evidence.body)
    local bad=copy(done)
    local altered=assert(record(bad,"workshop_retool",commit.data.id))
    altered.data.measure.last.ordinary_town_spend=0
    assert(V.project_result(altered,bad.chronicle.entries,bad).body==V.project_result(altered,bad.chronicle.entries).body)
    -- Same paid stage remains readable when the new context cannot be proven.
    local pruned=copy(done)
    local alternate=assert(record(pruned,"workshop_retool",commit.data.id))
    for i,e in ipairs(pruned.chronicle.entries) do
        if e.id==evidence.paid_entry.id then table.remove(pruned.chronicle.entries,i);break end
    end
    assert(V.project_result(alternate,pruned.chronicle.entries,pruned).body==V.project_result(alternate,pruned.chronicle.entries).body)
    local show=done
    if tech_year then
        local source_event=finish
        local completed,opening=seek(copy(done),function(w)return record(w,"workshop_practical",commit.data.id.."/practical")end,60)
        local m=opening.data.measure.last
        local paired=assert(V.project_result(opening,completed.chronicle.entries,completed))
        assert(m.knowledge_before<m.technology_target.knowledge and m.knowledge_after>=m.technology_target.knowledge
            and m.materials==.10 and paired.prepared_by.id==source_event.id and paired.technology_opening.year==tech_year
            and paired.technology_opening.id<opening.id and opening.id==tech_id and opening.year==tech_year)
        assert(contains(paired.body,holder.name) and contains(paired.body,"знаний для металлургии всё ещё не хватало")
            and contains(paired.body,"Поселение выделило материалы на отдельную практическую работу")
            and not contains(paired.body,"изобрёл") and not contains(paired.body,"0,10"))
        local earlier=assert(record(completed,"workshop_retool",commit.data.id))
        local reread=assert(V.project_result(earlier,completed.chronicle.entries,completed))
        assert(reread.body==evidence.body and reread.applied_caption=="Запись прикладной работы")
        local old=assert(V.project_result(opening,completed.chronicle.entries))
        assert(not contains(old.body,holder.name))
        local invalid=copy(completed)
        local outcome=assert(record(invalid,"workshop_practical",commit.data.id.."/practical"))
        outcome.related_id=outcome.related_id+10000
        assert(V.project_result(outcome,invalid.chronicle.entries,invalid).body==V.project_result(outcome,invalid.chronicle.entries).body)
        local natural,raw=seek(copy(base),function(w)return native(w,q.actor)end,72)
        assert(raw.year>opening.year and native(natural,q.actor).year==tech_year+1)
        print("PRACTICE",seed,region,opening.id,opening.year,paired.prepared_by.id,paired.technology_opening.id,T.status(completed).event_id,paired.body)
        if type(inspect)=="function" then inspect(completed,opening,"production")end
        show=completed
    end
    local before=stamp(show)
    assert(W.save(1,show));local b=assert(W.load(1));assert(stamp(b)==before)
    print("CRAFT FIXTURE READY",seed,show.meta.year,T.status(show).event_id,before)
    if bundled then msg.post("@system:","exit",{code=0}) end
end
if bundled then return {run=function() scene(assert(cases[sys.get_config_int("eon.fixture_craft",1)])) end} end
for _,c in ipairs(cases) do scene(c) end
print("PASS: named equipment, earlier records do not reveal technical outcome, independent civic expense, natural control, save/load")
