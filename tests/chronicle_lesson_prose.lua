local inspect=...
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local V=require "scripts.chronicle_view"

local function copy(t)
    if type(t)~="table" then return t end
    local out={};for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local bundled=sys and sys.get_save_file and sys.get_config_int
local baseline=not bundled and os.getenv("EON_LESSON_BASELINE")=="1"
if not bundled then
    local files={}
    sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,
        load=function(k)return copy(files[k] or {})end}
end
local function yes() return true end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function resolve(w,r)
    if r.phase=="choice" and r.choice_kind=="creator" then
        assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
    elseif r.phase=="choice" and r.choice_kind=="community" then
        w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
    else assert(r.phase=="chapter" or r.phase=="quiet" or r.phase=="seeking") end
    return w
end
local function step(w)
    local r=assert(T.start(w))
    while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
    return resolve(w,r),r
end
local function first_courses(seed,y)
    local w=assert(W.new_standard(seed,true,true))
    while #w.civilization.settlements==0 and w.meta.year<y do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    for _=1,5 do w=step(w) end
    assert(w.meta.year==y,w.meta.year)
    return w
end
-- The untreated twin need not stop on a chapter that year. Compare the
-- exact common season by using standard detached season commits.
local function control_at(w,y)
    for i=1,130 do
        if w.meta.year>=y then assert(w.meta.year==y,w.meta.year);return w end
        local r=T.status(w)
        if not r or r.phase~="seeking" then r=assert(T.start(w)) end
        if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r) end
        w=resolve(w,r)
    end
    error("ordinary turn did not reach "..y)
end
local function quote(w,from,to,family)
    for _,q in ipairs(T.strategic_offers(w,from)) do
        if q.available and q.family==family and q.destination==to then return q end
    end
    error("ordinary project unavailable: "..family)
end
local function chapter(w,id)
    for i=1,40 do
        local r=T.status(w)
        local e=r and r.phase=="chapter" and V.links(w,r.event_id)
        if e and e.kind=="strategic_finished" and e.data.id==id then return w,e end
        w=step(w)
    end
    error("ordinary Chronicle did not stop at "..id)
end
local function has(s,x) return s:find(x,1,true)~=nil end
local cases={{1466206,118,75,76},{87867631,150,95,111}}
local function scene(case)
    local seed,begin,from,to=unpack(case)
    local w=first_courses(seed,begin)
    local q=quote(w,from,to,"outreach_program")
    local prepared,course=assert(T.support_project(w,q,yes))
    local learned,earlier=chapter(prepared,course.data.id)
    assert(earlier.year==begin+2 and earlier.kind=="strategic_finished" and earlier.data.family=="outreach_program")
    local costs=quote(learned,from,to,"outreach_lesson")
    assert(costs.cost==0 and costs.materials==.06 and costs.recipient_materials==.02)
    local blind=copy(learned)
    local paid,start=assert(T.support_project(learned,costs,yes))
    assert(paid.meta.year==learned.meta.year and paid.creator.influence==learned.creator.influence)
    local f,e=chapter(paid,start.data.id)
    assert(e.year==begin+3 and e.region_id==from and e.data.destination==to)
    local z=e.data.measure.last
    assert(z.school_program==earlier.data.id and z.materials==.06 and z.recipient_materials==.02)
    assert(z.knowledge>0)
    local control=control_at(blind,e.year)
    assert(control.planet.climate.season_index==f.planet.climate.season_index)
    local a,b=E.Civilization.region(f,to),E.Civilization.region(control,to)
    assert(a.id==z.to and b.id==a.id and math.abs(a.science.knowledge-b.science.knowledge-z.knowledge)<1e-10)
    local saved=stamp(f)
    local body=assert(V.project_result(e,f.chronicle.entries))
    print(seed,from,to,e.id,e.year,earlier.id,earlier.year,z.knowledge,saved)
    if type(inspect)=="function" then inspect(f,e,"lesson")end
    print("PROSE",body.body)
    if baseline then return f,e end
    local lead=("Подготовку к уроку закончили в %d-м."):format(earlier.year)
    assert(body.recipient==to and has(body.body,lead) and has(body.body,"Оба поселения выделили материалы на урок.")
        and has(body.body,"знают и в соседнем посёлке"))
    assert(not has(body.body,"приехали") and not has(body.body,"открыли") and not has(body.body,"договор"))
    for _,mode in ipairs({"missing course","changed place","duplicate preparation","incomplete cost","wrong pointer"}) do
        local c=copy(e)
        local old=copy(earlier)
        local entries={old,c}
        if mode=="missing course" then entries={c}
        elseif mode=="changed place" then old.data.other="unrelated_town"
        elseif mode=="duplicate preparation" then entries={old,copy(old),c}
        elseif mode=="incomplete cost" then old.data.measure.materials=.04
        else c.data.measure.last.school_program="some_other_course" end
        local short=assert(V.project_result(c,entries))
        assert(short.recipient==to and has(short.body,"знают и в соседнем посёлке") and not has(short.body,lead),mode)
    end
    local corrupted=copy(e);corrupted.data.measure.last.recipient_after=corrupted.data.measure.last.recipient_before
    assert(not V.project_result(corrupted,{earlier,corrupted}),"an unpaid lesson must not tell a result")
    assert(stamp(f)==saved)
    if bundled then
        assert(W.save(1,f))
        local g=assert(W.load(1))
        assert(stamp(g)==saved)
        print("EON LESSON FIXTURE READY",seed,e.id,e.year,saved)
        msg.post("@system:","exit",{code=0})
    end
    return f,e
end
if bundled then
    return {run=function() scene(assert(cases[sys.get_config_int("eon.fixture_lesson",1)])) end}
end
for _,case in ipairs(cases) do scene(case) end
print("PASS: real directed knowledge A/B; absent or contradictory preparation; unpaid lesson rejected; reads unchanged")
