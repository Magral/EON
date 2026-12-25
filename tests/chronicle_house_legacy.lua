local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local V=require "scripts.chronicle_view"
local H=require "scripts.house_duties"
local Kin=require "scripts.figure_kin_story"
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
local function seek(w,year)
    for _=1,250 do
        if w.meta.year>=year then return w end
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
        if r.phase=="choice" and r.choice_kind=="creator" then
            assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.phase=="choice" and r.choice_kind=="community" then
            w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
        else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet") end
    end
    error("ordinary turn did not reach "..year)
end
local function start(seed,year)
    local w=assert(W.new_standard(seed,true,true))
    while w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    return w
end
local function id(w,id)
    return find(w.chronicle.entries,function(e)return e.id==id end)
end
local function includes(s,term) return s:find(term,1,true)~=nil end
local cases={
    {15050,449,11,12,"lineage.civilization_3.3","lineage.civilization_3.6",451,453,455,405,412},
    {15050,459,11,27,"lineage.civilization_3.5","lineage.civilization_3.10",461,465,468,417,424},
}
local function scene(c)
    local seed,begin,r,d,parent_id,child_id,completed,died,used,source_id,used_id=unpack(c)
    local w=start(seed,begin)
    local q=assert(find(T.strategic_offers(w,r),function(a)return a.available and a.family=="partnership" and a.destination==d end))
    local named=assert(find(T.house_duty_candidates(w,q),function(a)return a.id==parent_id end))
    local working,order=assert(T.support_project(w,q,yes,{house=named.house_id,person=named.id}))
    local eligible=seek(working,died)
    local base=stamp(eligible)
    local term=assert(find(T.passage_offers(eligible,r),function(a)
        return a.project==order.data.id and a.work_possible and not a.consent and a.kind=="schools"
    end))
    assert(term.destination==d)
    local signed,contract_receipt=assert(T.sign_passage(eligible,term,yes))
    local task=assert(find(T.passage_actions(signed,r),function(a)
        return a.command=="use" and a.available and a.project==order.data.id
    end))
    local control=copy(signed)
    local armed=assert(T.act_on_passage(signed,task,yes))
    local f=seek(armed,used)
    assert(f.meta.year==used and stamp(eligible)==base)
    local e,s=assert(id(f,used_id)),assert(id(f,source_id))
    assert(e.kind=="passage_trained" and e.region_id==r and e.data.destination==d and e.year==used)
    assert(e.data.project==order.data.id and s.data.id==order.data.id and s.year==completed)
    local m=e.data.measure
    assert(m.work>0 and m.guest_paid==.08 and m.host_paid==.04)
    local cp=seek(control,used)
    assert(not find(T.passage_journal(cp),function(a)return a.kind=="passage_trained" and a.data.id==contract_receipt.data.id end))
    local line=assert(find(f.civilization.figures.lines,function(l)return l.id==named.house_id end))
    local known,edge=Kin.links(line,f.meta.year)
    local ancestor,successor,ai,ci
    for i=1,#line.people do
        local p=known(i)
        if p and p.id==parent_id then ancestor,ai=p,i elseif p and p.id==child_id then successor,ci=p,i end
    end
    assert(ancestor and ancestor.death_year==died and successor and successor.status=="resident"
        and successor.adult_year<=e.year and edge(ci)==ai)
    local before=stamp(f)
    local prose=assert(V.project_result(e,f.chronicle.entries,f))
    local elapsed=begin==449 and "Через два года его не стало. Ещё через два года"
        or "Через четыре года его не стало. Ещё через три года"
    local measured=begin==449 and "0,07592" or "0,04042"
    assert(prose.contract and includes(prose.body,"за который отвечал "..ancestor.name)
        and includes(prose.body,elapsed) and not includes(prose.body,successor.name)
        and includes(prose.body,"знания по инженерии") and not includes(prose.body,measured)
        and not includes(prose.body,"0,08") and not includes(prose.body,"0,04"))
    assert(includes(prose.record_note,measured) and includes(prose.record_note,"ГОСТИ 0,08, ХОЗЯЕВА 0,04"))
    -- Looking at earlier chapters cannot leak the later death or names.
    for _,earlier in ipairs({s,prose.contract}) do
        local p=assert(V.project_result(earlier,f.chronicle.entries,f))
        local clean=assert(V.project_result(earlier,f.chronicle.entries))
        assert(p.body==clean.body and not p.record_note and not includes(p.body,"его не стало"))
    end
    local bad={ "missing first stage","duplicate completion","wrong cost","wrong exact relative","unknown actor","later death","earlier death","settlement lost","missing register","different contract" }
    for _,mode in ipairs(bad) do
        local altered=copy(f);local lease=id(altered,used_id);local entries=altered.chronicle.entries
        local altered_line=assert(find(altered.civilization.figures.lines,function(l)return l.id==named.house_id end))
        if mode=="missing first stage" then
            for i,x in ipairs(entries) do
                local b=H.evidence(x);if b and b.project==order.data.id and b.stage==1 then table.remove(entries,i);break end
            end
        elseif mode=="duplicate completion" then entries[#entries+1]=copy(id(altered,source_id))
        elseif mode=="wrong cost" then lease.data.measure.guest_paid=0
        elseif mode=="wrong exact relative" then
            for _,x in ipairs(entries) do
                local a=H.evidence(x)
                if a and a.project==order.data.id and a.stage==1 then a.person=child_id;a.name=successor.name end
            end
        elseif mode=="unknown actor" then altered_line.people[ai].name=""
        elseif mode=="later death" then altered_line.people[ai].death_year=used+1
        elseif mode=="earlier death" then altered_line.people[ai].death_year=begin
        elseif mode=="settlement lost" then altered_line.untraced=used
        elseif mode=="missing register" then altered_line.people=nil
        else lease.data.project="another_project" end
        local p=V.project_result(lease,entries,altered)
        assert(not p or (not p.record_note and not includes(p.body,"за который отвечал")),mode)
    end
    assert(stamp(f)==before and W.save(1,f))
    local loaded=assert(W.load(1));assert(stamp(loaded)==before)
    local extra=assert(V.project_result(id(loaded,used_id),loaded.chronicle.entries,loaded))
    assert(extra.body==prose.body and extra.record_note==prose.record_note)
    print("HOUSE AFTEREFFECT",seed,r,d,ancestor.id,successor.id,s.id,s.year,prose.contract.id,prose.contract.year,
        e.id,e.year,e.data.field,m.work,before,prose.body)
    if bundled then msg.post("@system:","exit",{code=0}) end
end
if bundled then return {run=function() scene(assert(cases[sys.get_config_int("eon.fixture_legacy",1)])) end} end
for _,c in ipairs(cases) do scene(c) end
print("PASS: named paid work, fixed public effects after death, earlier pages quiet, save/load, ten absent or contradictory witnesses")
