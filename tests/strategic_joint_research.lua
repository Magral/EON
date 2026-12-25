local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Source=require "scripts.research_provenance"
local function copy(t)
 if type(t)~="table" then return t end
 local r={} for k,v in pairs(t) do r[k]=copy(v) end return r
end
local function persist()return true end
local function reply(w,r)
 if r.phase=="choice" and r.choice_kind=="creator" then
  assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.phase=="choice" and r.choice_kind=="community" then
  w=assert(T.resolve_community(w,r.choice_id,'delegate',persist))
 end
 return w
end
local function stop(w)
 local r=assert(T.start(w))
 local dates=0
 while r.phase=="seeking" do
  w,r=T.advance_detached(w,persist)
  assert(w,r)
  dates=dates+1;assert(dates<400)
 end
 return reply(w,r),r
end
local function founding(seed,expected)
 local w=assert(W.new_standard(seed,true,true))
 while #w.civilization.settlements==0 and w.meta.year<expected do
  local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w) end
 end
 local rn
 for i=1,5 do w,rn=stop(w) end
 assert(w.meta.year==expected)
 return w
end
local function select_project(w,r,key)
 for _,q in ipairs(T.strategic_offers(w,r)) do
  if q.family==key and q.available then return q end
 end
end

local function record(w,family,kind)
    for _,event in ipairs(T.strategic_journal(w)) do
        if event.kind==kind and event.data.family==family then return event end
    end
end

local function discovery(w,region,field)
    local _,v=E.Civilization.region(w,region)
    return v.science.discoveries[field]
end
local function equal(a,b)return math.abs(a-b)<1e-10 end
local cases={{87867631,150,95,111,162,198,203},{1466206,118,75,76,132,166,178}}
for _,item in ipairs(cases) do if not arg or not arg[1] or tonumber(arg[1])==item[1] then
    local seed,year,teacher,learner,school_year,bio_year,vanilla_year=unpack(item)
    local field=seed==1466206 and "engineering" or "biology"
    local base=founding(seed,year)
    local w=assert(T.support_project(base,assert(select_project(base,teacher,"outreach_program")),persist))
    w=stop(w)
    w=assert(T.support_project(w,assert(select_project(w,teacher,"outreach_lesson")),persist))
    w=stop(w)
    local a,b=E.Civilization.region(w,teacher),E.Civilization.region(w,learner)
    local l=assert(T.strategic_mentorships(w)[a.id.."/"..b.id])
    assert(w.meta.year==year+3 and l.teacher==a.id and l.learner==b.id and not l.used)
    assert(b.science.institute==0 and not select_project(w,learner,"joint_research"))
    local n,school_visible,planned=2
    for _=1,10 do
        w=stop(w);n=n+1
        local x=E.Civilization.region(w,learner)
        if x.science.institute>0 and not school_visible then
            assert(w.meta.year==school_year)
            assert(x.science.focus=="information") -- the native era gate still applies
            assert(not select_project(w,learner,"joint_research"))
            school_visible=n
        end
        planned=select_project(w,learner,"joint_research")
        if planned and planned.field==field then break end
    end
    assert(school_visible and planned and w.meta.year==bio_year and n==9 and planned.field==field)
    assert(planned.other==a.id and planned.town==b.id and planned.mentorship==l.lesson
        and planned.cost==0 and planned.materials==.08 and planned.partner_materials==.04)
    local ProjectView=require "scripts.school_project_view"
    local ordinary=assert(ProjectView.describe(planned,b,"Научная школа",a,field))
    assert(ordinary.tag==(a.science.institute==1 and b.science.institute==1 and "РАБОТА ДВУХ ШКОЛ"
        or a.science.institute>=2 and b.science.institute>=2 and "РАБОТА ДВУХ УНИВЕРСИТЕТОВ"
        or "РАБОТА ДВУХ ПОСЕЛЕНИЙ"))
    -- Explicit deadline control on the same naturally taught pair: the
    -- first possible work year must still be inside the existing right.
    local due=copy(w)
    local right=assert(due.chronicle.strategic_projects.mentorships[a.id.."/"..b.id])
    right.deadline=due.meta.year+1
    assert(select_project(due,learner,"joint_research"))
    right.deadline=due.meta.year
    local closed
    for _,q in ipairs(T.strategic_offers(due,learner)) do if q.family=="joint_research" then closed=q end end
    assert(closed and not closed.available and closed.unavailable=="first_year_after_deadline")
    local detail=assert(ProjectView.describe(closed,b,"Научная школа",a,field))
    assert(detail.unavailable=="Срок наставничества истечёт до начала работ.")
    local no_order,why=T.support_project(due,closed,function()error("expired right must not save")end)
    assert(not no_order and why=="strategic_unavailable")
    -- Synthetic boundary on copies of the live offer, not an ordinary occurrence.
    if seed==1466206 then
        local boundary=copy(w)
        local instructor,actor=E.Civilization.region(boundary,teacher)
        local pupil=E.Civilization.region(boundary,learner)
        instructor.science.focus,pupil.science.focus="energy","energy"
        actor.science.discoveries.energy=nil
        actor.technology.era=0
        actor.science.energy_supply,actor.science.energy_demand=0,0
        assert(not select_project(boundary,learner,"joint_research"))
        assert(not select_project(boundary,learner,"research"))
        actor.technology.era=1
        actor.science.energy_supply,actor.science.energy_demand=.2,.2
        assert(not select_project(boundary,learner,"joint_research"))
        assert(not select_project(boundary,learner,"research"))
        pupil.science.institute=2
        assert(select_project(boundary,learner,"research").field=="energy")
        assert(not select_project(boundary,learner,"joint_research"))
        instructor.science.institute=2
        local grid_quote=assert(select_project(boundary,learner,"joint_research"))
        assert(grid_quote.field=="energy")
        local label=assert(ProjectView.describe(grid_quote,pupil,"Университет",instructor,"Энергетика"))
        assert(label.tag=="РАБОТА ДВУХ УНИВЕРСИТЕТОВ" and not label.site:find("Школа",1,true))
        local unknown=assert(ProjectView.describe(grid_quote,nil,nil,nil,"Энергетика"))
        assert(unknown.tag=="РАБОТА ДВУХ ПОСЕЛЕНИЙ" and not unknown.site)
        print("ENERGY ACCESS: no grid/schools rejected; active grid plus universities accepted")
    end
    local before,unplanned=E.Save.boundary_stamp(w),copy(w)
    local wrong,why=T.support_project(w,planned,function()return false end)
    assert(not wrong and why=="strategic_save_failed" and E.Save.boundary_stamp(w)==before)
    local accepted=assert(T.support_project(w,planned,persist))
    assert(accepted.meta.year==w.meta.year and accepted.creator.influence==w.creator.influence
        and E.Civilization.region(accepted,learner).materials==E.Civilization.region(w,learner).materials)
    local moot=copy(accepted)
    local _,natural_society=E.Civilization.region(moot,learner)
    natural_society.science.progress[field]=field=="engineering" and 1.99 or 1.59
    moot=stop(moot)
    local unpaid=assert(record(moot,"joint_research","strategic_preparation_ended"))
    assert(unpaid.data.measure.reason=="requirements_already_met" and unpaid.data.measure.materials==0
        and not record(moot,"joint_research","strategic_finished"))
    accepted=stop(accepted)
    local real=assert(record(accepted,"joint_research","strategic_finished"))
    local m=real.data.measure.last
    -- The underlying actual records, rather than a research offer or a
    -- current institution, permit the editorial art in the detailed chapter.
    local Art=require "scripts.chronicle_joint_study_art"
    local native
    for _,e in ipairs(accepted.chronicle.entries)do if e.ref==real.ref then native=e end end
    assert(native,"missing completed joint research Chronicle entry")
    local stamp=E.Save.boundary_stamp(accepted)
    local proof=assert(Art.read(accepted,native),"joint research illustration proof")
    assert(proof.teacher==teacher and proof.learner==learner and proof.field==field
      and proof.year==bio_year+1 and proof.lesson_year==year+3 and equal(proof.gain,m.knowledge))
    assert(E.Save.boundary_stamp(accepted)==stamp)
    do
      -- Run the real detail renderer and capture its logical draw commands;
      -- the old fallback must retain exactly the same prose and navigation.
      local _,view,_,render=require("tests.chronicle_literary_view_probe")(E,
        require("scripts.chronicle_view"),require("scripts.figures_reader"),"deep",true)
      local draw=Art.draw
      for _,width in ipairs{960,1200}do
        Art.draw=function()return false end
        local old,buttons,old_art=view(accepted,native,width,render)
        Art.draw=draw
        local now,links,art=view(accepted,native,width,render)
        assert(buttons==links and #old==#now and not old_art:find("sprite:joint_study",1,true))
        for i,v in ipairs(now)do assert(v.text==old[i].text and v.x==old[i].x and v.y==old[i].y and v.w==old[i].w)end
        assert(art:find("sprite:joint_study",1,true) and art:find("УСЛОВНЫЙ ОБРАЗ",1,true))
        print("JOINT DETAIL SOURCE",seed,width,proof.year)
      end
      assert(E.Save.boundary_stamp(accepted)==stamp)
    end
    local function reject(change)
      local w=copy(accepted)
      local e
      for _,r in ipairs(w.chronicle.entries)do if r.ref==real.ref then e=r end end
      change(w,e);assert(not Art.read(w,e),"invalid joint illustration")
    end
    reject(function(w,e)e.data.measure.last.teacher_work=0 end)
    reject(function(w,e)e.data.measure.last.learner_work=0 end)
    reject(function(w,e)e.data.measure.last.partner_materials=nil end)
    reject(function(w,e)e.data.measure.last.lesson="project_999999" end)
    reject(function(w,e)w.chronicle.entries[#w.chronicle.entries+1]=copy(e)end)
    reject(function(w,e)
      local j=w.chronicle.strategic_projects.journal
      for i,r in ipairs(j)do if r.kind=="strategic_work" and r.data.id==e.data.id then table.remove(j,i);break end end
    end)
    print("JOINT ART RECEIPT",seed,native.id,proof.lesson_year,proof.year,proof.learner,proof.teacher,proof.gain)
    assert(real.year==bio_year+1 and m.learner==b.id and m.teacher==a.id and m.lesson==l.lesson)
    assert(equal(m.material_before-m.material_after,.08) and equal(m.partner_before-m.partner_after,.04)
        and equal(m.knowledge,.6*(m.learner_work+m.teacher_work)))
    local learner_after=E.Civilization.region(accepted,learner)
    local teacher_after=E.Civilization.region(accepted,teacher)
    assert(learner_after.science.funded_fields[field]==true)
    local source=assert(Source.for_transfer(learner_after,field,real.year+1))
    assert(source.family=="joint_research" and source.ref==real.ref
        and source.town==learner_after.id and source.teacher==teacher_after.id
        and real.data.measure.funded_access_opened and not Source.for_transfer(teacher_after,field,real.year+1))
    assert(not record(moot,"joint_research","strategic_finished"))
    local legacy_funded=copy(w)
    local legacy_learner=E.Civilization.region(legacy_funded,learner)
    legacy_learner.science.funded_fields=legacy_learner.science.funded_fields or {}
    legacy_learner.science.funded_fields[field]=true
    assert(not Source.for_transfer(legacy_learner,field,legacy_funded.meta.year+1))
    local prior_quote=assert(select_project(legacy_funded,learner,"joint_research"))
    legacy_funded=assert(T.support_project(legacy_funded,prior_quote,persist))
    legacy_funded=stop(legacy_funded)
    local old_result=assert(record(legacy_funded,"joint_research","strategic_finished"))
    assert(not old_result.data.measure.funded_access_opened
        and not Source.for_transfer(E.Civilization.region(legacy_funded,learner),field,old_result.year+1)
        and equal(old_result.data.measure.last.knowledge,m.knowledge))
    assert(T.strategic_mentorships(accepted)[a.id.."/"..b.id].used
        and not select_project(accepted,learner,"joint_research"))
    for _=1,3 do
        if not discovery(accepted,learner,field) then accepted=stop(accepted) end
        if not discovery(unplanned,learner,field) then unplanned=stop(unplanned) end
    end
    local earlier,ordinary=discovery(accepted,learner,field),discovery(unplanned,learner,field)
    assert(ordinary==vanilla_year and earlier==ordinary-1)
    local unavailable=copy(w)
    unavailable.chronicle.strategic_projects.mentorships=nil
    assert(not select_project(unavailable,learner,"joint_research"))
    local no_school=copy(w)
    E.Civilization.region(no_school,teacher).science.institute=0
    assert(not select_project(no_school,learner,"joint_research"))
    print(("JOINT A/B seed=%d teacher r%d / learner r%d; real school y%d at +%d, right at +%d y%d; spending learner .08 teacher .04 → %.8f native %s y%d vs y%d. No late fee without recorded mentorship/school."):
        format(seed,teacher,learner,school_year,school_visible,n,bio_year,m.knowledge,field,earlier,ordinary))
end end
