-- Planetary projects. Only explicitly funded projects affect ordinary annual
-- Science/Politics. No step, fabricated town, material, route or extra clock.
local CivicTech=require "scripts.civic_technology_rules"
local ResearchSource=require "scripts.research_provenance"
local House=require "scripts.house_duties"
local APPLIED_FEE,APPLIED_YEARS,MENTOR_YEARS=.10,32,64
local M={MODEL="eon:strategic-projects-v1",MAX_ACTIVE=6,MAX_JOURNAL=128}
-- Chronicle owns the archival consumer. Do not make Projects depend
-- on archive/technology presentation (static Defold dependency cycle).
local retain_handoff
function M.install_handoff_retention(archive)
    assert(type(archive)=="function" and retain_handoff==nil)
    retain_handoff=archive
end
local rules={
    research={cost=10,years=3,work=2,materials=.08,title="Поддержать исследование"},
    partnership={cost=8,years=4,work=2,materials=.04,title="Поддержать обмен"},
    dissemination={cost=6,years=3,work=1,materials=.05,title="Открыть доступ к знаниям"},
    workshop_program={cost=6,years=3,work=2,materials=.04,title="Практическая мастерская",followup="workshop_retool"},
    outreach_program={cost=6,years=3,work=2,materials=.04,title="Выездное обучение",followup="outreach_lesson"},
    workshop_retool={cost=0,years=2,work=1,materials=.20,title="Оснастить производство"},
    outreach_lesson={cost=0,years=2,work=1,materials=.06,recipient_materials=.02,title="Провести выездной урок"},
    joint_research={cost=0,years=2,work=1,materials=.08,partner_materials=.04,title="Провести совместное исследование"}
}
local Industry=require "scripts.industry_growth"
local Ready=require "scripts.research_readiness"
local fields={energy=true,engineering=true,biology=true,information=true}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function number(n) return finite(n) and n or 0 end
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function state(w)
    local h=w.chronicle
    local s=h and h.strategic_projects
    if type(s)=="table" and s.model==M.MODEL and s.version==1
        and type(s.active)=="table" and type(s.journal)=="table" and finite(s.sequence) then return s end
end
function M.enable(w)
    local h=w.chronicle
    if not h or h.strategic_projects~=nil or h.book or h.world_turn
        or w.meta.year~=0 or w.planet.climate.season_index~=1 then return false end
    h.strategic_projects={model=M.MODEL,version=1,sequence=0,active={},journal={}}
    return true
end
function M.enabled(w) return state(w)~=nil end
function M.active(w)
    local s=state(w)
    return s and copy(s.active) or {}
end
function M.has_transfer(w)
    local s=state(w)
    if s then
        for _,p in ipairs(s.active) do if p.family=="dissemination" or p.family=="outreach_lesson" then return true end end
    end
    return false
end
function M.has_joint_research(w)
    local s=state(w)
    if s then
        for _,p in ipairs(s.active) do if p.family=="joint_research" then return true end end
    end
    return false
end
function M.journal(w)
    local s=state(w)
    return s and copy(s.journal) or {}
end
local function recorded_region(w,id)
    local r=finite(id) and id%1==0 and id>0 and w.planet.map.regions[id]
    return r and r.id==id and r or nil
end
local function active_society(w,id)
    for _,v in ipairs(w.civilization.societies) do
        if v.id==id and not v.extinct and number(v.population)>0 then return v end
    end
end
local function adjacent(w,a,b)
    if a==b then return false end
    local from=recorded_region(w,a)
    local to=recorded_region(w,b)
    if not from or not to then return false end
    for _,id in ipairs(from.neighbors or {}) do if id==b then return true end end
    return false
end
local function live_town(w,t)
    if t and number(t.population)>0 and not t.k2_local and recorded_region(w,t.region_id)
        and type(t.id)=="string" then return active_society(w,t.civilization_id) end
end
local function target(w,id,region,actor)
    for _,t in ipairs(w.civilization.settlements) do
        if t.id==id and t.region_id==region and t.civilization_id==actor then
            local v=live_town(w,t)
            if v then return t,v end
        end
    end
end
-- Running jobs are not new offers. Both map and local list resolve
-- the live endpoints of the original order, never old journal entries.
local function running(w,p)
    return rules[p.family] and finite(p.deadline) and p.deadline>w.meta.year
        and finite(p.work) and number(p.completed)<p.work
        and target(w,p.town,p.region,p.actor)
        and (not p.other or target(w,p.other,p.destination,p.partner))
end
function M.running_regions(w,out)
    local s=state(w)
    if not s then return end
    for _,p in ipairs(s.active) do
        if running(w,p) then out[p.region]=true end
    end
end
function M.running(w,region)
    local s=state(w)
    local out={}
    for _,p in ipairs(s and s.active or {}) do
        if p.region==region and running(w,p) then out[#out+1]=copy(p) end
    end
    return out
end
local function relation(w,a,b)
    local p=w.civilization.politics
    if not p or not p.relations or a==b then return nil end
    local rel=p.relations[a<b and (a.."|"..b) or (b.."|"..a)]
    if rel and ((rel.a_id==a and rel.b_id==b) or (rel.a_id==b and rel.b_id==a)) then return rel end
end
local function read_posting(posting,a,b)
    if type(posting)~="table" then return end
    local from,to=a,b
    if posting.from==b.id and posting.to==a.id then from,to=b,a end
    if posting.from~=from.id or posting.to~=to.id or posting.from_region~=from.region_id or posting.to_region~=to.region_id then return end
    if not finite(posting.from_before) or not finite(posting.from_after)
        or not finite(posting.to_before) or not finite(posting.to_after) then return end
    local debit=posting.from_before-posting.from_after
    local credit=posting.to_after-posting.to_before
    if debit>0 and credit>0 and math.abs(credit-debit)<1e-8 then return debit,from,to end
end
local function posted(w,a,b,first,last)
    local p=w.civilization.politics
    for i=#(p and p.trade_routes or {}),1,-1 do
        local route=p.trade_routes[i]
        if finite(route.year) and route.year>=first and route.year<=last and type(route.postings)=="table" then
            local ac,bc=a.civilization_id,b.civilization_id
            local x,y=route.a_civilization_id,route.b_civilization_id
            if (x==ac and y==bc) or (x==bc and y==ac) then
                for _,goods in ipairs({"food","materials"}) do
                    local amount,from,to=read_posting(route.postings[goods],a,b)
                    if amount then return {year=route.year,goods=goods,amount=amount,
                        from=from.id,to=to.id,from_region=from.region_id,to_region=to.region_id} end
                end
            end
        end
    end
end
local function knowledge_pair(w,from,to)
    if not from.science or not to.science or not adjacent(w,from.region_id,to.region_id)
        or number(from.science.knowledge)-number(to.science.knowledge)<Ready.DIRECTED_STUDY_GAP then return false end
    if from.civilization_id==to.civilization_id then return true end
    local rel=relation(w,from.civilization_id,to.civilization_id)
    return rel and rel.treaty~="war" and number(rel.attitude)>-.35
end
local function full(s,family,actor)
    for _,p in ipairs(s.active) do if p.family==family and p.actor==actor then return true end end
end
local function school_slot(s,t,year)
    for _,p in ipairs(s.active) do
        local rule=rules[p.family]
        if (p.town==t.id and ((rule and rule.followup) or p.family=="research"))
            or (p.family=="joint_research" and (p.town==t.id or p.other==t.id)) then return false end
    end
    local ready=s.certificates and s.certificates[t.id]
    return not ready or ready.used or year>ready.expires
end
local function certificate(s,t,family,year)
    local r=s.certificates and s.certificates[t.id]
    if r and r.family==family and r.actor==t.civilization_id and r.region==t.region_id
        and not r.used and year<=r.expires then return r end
end
local function mentor_key(teacher,learner) return teacher.id.."/"..learner.id end
local function mentor_link(s,teacher,learner,year)
    local p=s.mentorships and s.mentorships[mentor_key(teacher,learner)]
    if p and not p.used and year<=p.deadline and p.actor==teacher.civilization_id
        and teacher.civilization_id==learner.civilization_id and p.region==teacher.region_id
        and p.destination==learner.region_id then return p end
end
local function joint_field(v,teacher,learner,grid)
    local a,b=teacher.science,learner.science
    local f=a and a.focus
    if not fields[f] or not b or b.focus~=f or number(a.institute)<=0 or number(b.institute)<=0
        or not v.science or v.science.discoveries[f]
        or not Ready.institution(f,a,grid) or not Ready.institution(f,b,grid)
        or (f=="information" and number(v.technology and v.technology.era)<2) then return end
    return f
end
function M.mentorships(w)
    local s=state(w)
    return s and copy(s.mentorships or {}) or {}
end
local function technology_plan(w,s,v)
    local tech=CivicTech.next(v)
    local remaining=tech and tech.knowledge-number(v.knowledge)
    if not remaining or remaining<=0 or (s.applied and s.applied[v.id]) then return end
    local population,security,materials,towns=0,0,0,0
    for _,t in ipairs(w.civilization.settlements) do
        if t.civilization_id==v.id and number(t.population)>0 then
            population=population+t.population
            security=security+number(t.food_security)
            materials=materials+number(t.materials)
            towns=towns+1
        end
    end
    if towns==0 or materials<tech.materials+APPLIED_FEE then return end
    local regular=CivicTech.annual_knowledge(number(v.culture and v.culture.curiosity),security/towns,population)
    -- Only quote an actual attainable next civic requirement, not an arbitrary technology.
    if remaining>regular*APPLIED_YEARS then return end
    local id,name=CivicTech.native_outcome(v,tech)
    return {id=id,base_id=tech.id,name=name,knowledge=tech.knowledge,materials=tech.materials,
        fee=APPLIED_FEE,years=APPLIED_YEARS}
end
function M.technology_preparation(w)
    local s=state(w)
    return s and copy(s.applied or {}) or {}
end
function M.offers(w,region)
    local s=state(w)
    if not s or #s.active>=M.MAX_ACTIVE or not recorded_region(w,region) then return {} end
    local t,v
    for _,town in ipairs(w.civilization.settlements) do
        if town.region_id==region then
            local civ=live_town(w,town)
            if civ and (not t or town.id<t.id) then t,v=town,civ end
        end
    end
    if not t then return {} end
    local out={}
    local now=w.meta.year
    local function add(family,other,field,evidence,mentorship,through)
        if full(s,family,v.id) then return end
        local r=rules[family]
        local have=number(t.materials)
        local echo_ok=number(w.creator.influence)>=r.cost
        local local_ok=have>=r.materials
        local recipient_ok=not r.recipient_materials or other and number(other.materials)>=r.recipient_materials
        local partner_ok=not r.partner_materials or other and number(other.materials)>=r.partner_materials
        local q={version=1,model=M.MODEL,family=family,title=r.title,actor=v.id,town=t.id,region=region,
            cost=r.cost,years=r.years,work=r.work,materials=r.materials,field=field,route=evidence,
            recipient_materials=r.recipient_materials,partner_materials=r.partner_materials,followup=r.followup,
            mentorship=mentorship and mentorship.lesson,
            available=echo_ok and local_ok and recipient_ok and partner_ok}
        -- A newly supported job cannot work in its year of appointment
        -- (see ready). Keep an expiring right visible, but do not sell a
        -- job whose first possible working year is outside that right.
        if through and now+1>through then
            q.available,q.unavailable=false,"first_year_after_deadline"
        end
        -- A practical course only grants its own town the right to retool.
        -- Its two distinct paid years and the later retool year all run
        -- Technology before Science; each needs the same, populated actor.
        -- Succession creates a new actor, not a way to transfer this right.
        local tech=v.technology
        if not q.unavailable and (family=="workshop_program" or family=="workshop_retool")
            and tech and finite(tech.last_year) and tech.last_year<=now
            and finite(w.civilization.technology_last_year) and w.civilization.technology_last_year<=now
            and Industry.no_room_after(tech.industry,family=="workshop_program" and r.work+1 or 1) then
            q.available,q.unavailable=false,"workshop_capacity_full"
        end
        if family=="research" then
            if field=="information" and Ready.information_paused(v) then
                q.available,q.unavailable=false,"research_information_paused"
            elseif number(t.science.knowledge)>=Ready.TOWN_KNOWLEDGE_CAP then
                q.available,q.unavailable=false,"research_knowledge_full"
            end
        end
        if family=="outreach_program" and r.work==2 and other and t.civilization_id==other.civilization_id
            and adjacent(w,t.region_id,other.region_id) and adjacent(w,other.region_id,t.region_id)
            and Ready.outreach_gap_absorbed(number(t.science.knowledge),number(other.science.knowledge)) then
            q.available,q.unavailable=false,"outreach_gap_absorbed"
        end
        -- Ephemeral explanation of this quote only. Never infer a missing
        -- stock from a defaulted/negative balance or a second failed gate.
        if not local_ok and echo_ok and recipient_ok and partner_ok and not q.unavailable
            and finite(t.materials) and t.materials>=0 and finite(w.creator.influence)
            and (not r.recipient_materials or finite(other.materials))
            and (not r.partner_materials or finite(other.materials)) then
            q.local_material_shortfall=r.materials-have
        end
        if other then
            q.other,q.destination,q.partner=other.id,other.region_id,other.civilization_id
        end
        if family=="workshop_retool" then q.technology_target=technology_plan(w,s,v) end
        q.key=table.concat({family,t.id,q.other or "-",field or "-"},"/")
        if q.technology_target then q.key=q.key.."/"..q.technology_target.id end
        if q.mentorship then q.key=q.key.."/"..q.mentorship end
        out[#out+1]=q
    end
    local q=t.science
    local school=q and number(q.institute)>0
    local open=school and school_slot(s,t,now)
    if open and number(v.technology and v.technology.industry)<1 then add("workshop_program") end
    local trained=school and certificate(s,t,"workshop_retool",now)
    if trained and number(v.technology and v.technology.industry)<1 then
        add("workshop_retool",nil,nil,nil,nil,trained.expires)
    end
    local schooled=school and certificate(s,t,"outreach_lesson",now)
    if open and fields[q.focus] and v.science and not v.science.discoveries[q.focus]
        and Ready.institution(q.focus,q,Ready.measured_grid(v))
        and not (q.funded_fields and q.funded_fields[q.focus]) then
        add("research",nil,q.focus)
    end
    for _,other in ipairs(w.civilization.settlements) do
        if other~=t and live_town(w,other) and adjacent(w,t.region_id,other.region_id) then
            if other.civilization_id~=t.civilization_id then
                local rel=relation(w,t.civilization_id,other.civilization_id)
                if rel and rel.treaty~="war" and number(rel.attitude)>-.55
                    and (number(rel.attitude)<.99 or number(rel.tension)>0) then
                    local evidence=posted(w,t,other,now-4,now)
                    if evidence then add("partnership",other,nil,evidence) end
                end
            end
            if other.civilization_id==t.civilization_id and open and school_slot(s,other,now) then
                local link=mentor_link(s,other,t,now)
                local field=link and joint_field(v,other,t,Ready.measured_grid(v))
                if field then add("joint_research",other,field,nil,link,link.deadline) end
            end
            if other.civilization_id==t.civilization_id and school and knowledge_pair(w,t,other) then
                if open then add("outreach_program",other) end
                if schooled and schooled.other==other.id and schooled.destination==other.region_id
                    and schooled.partner==other.civilization_id then add("outreach_lesson",other,nil,nil,nil,schooled.expires) end
            end
            if q and number(q.institute)>0 and q.funded_fields and knowledge_pair(w,t,other) then
                for field,trained in pairs(q.funded_fields) do
                    if trained==true and fields[field]
                        and not (other.science.received_studies and other.science.received_studies[t.id.."/"..field]) then
                        add("dissemination",other,field)
                    end
                end
            end
        end
    end
    -- Keep the established choices in their former order. A prepared action
    -- takes priority; new course proposals follow older choices until selected.
    local function priority(q)
        if q.cost==0 then return 0 end
        return q.followup and 2 or 1
    end
    table.sort(out,function(a,b)
        local av,bv=priority(a),priority(b)
        if av~=bv then return av<bv end
        return a.key<b.key
    end)
    return out
end
local function record(w,s,p,kind,data,ref)
    local event={year=w.meta.year,kind=kind,civilization_id=p.actor,region_id=p.region,
        ref=ref or p.id.."/"..kind.."/"..w.meta.year,detail=p.title,data={
            id=p.id,family=p.family,stage=kind,town=p.town,actor=p.actor,other=p.other,destination=p.destination,
            partner=p.partner,field=p.field,completed=p.completed,measure=copy(data)}}
    s.journal[#s.journal+1]=event
    if #s.journal>M.MAX_JOURNAL then
        if retain_handoff and s.journal[1].kind=="strategic_duty_handoff" then
            retain_handoff(w,s.journal[1],s.journal,M.MAX_JOURNAL)
        end
        table.remove(s.journal,1)
    end
    return event
end
-- Internal: the Turn façade has validated the current offer and owns payment/saving.
function M.start(w,q,duty)
    local s=state(w)
    if not s or #s.active>=M.MAX_ACTIVE or not rules[q.family] or full(s,q.family,q.actor) then return end
    s.sequence=s.sequence+1
    local p=copy(q)
    p.id="project_"..s.sequence
    p.stamp,p.available,p.local_material_shortfall=nil,nil,nil
    if duty then p.house_duty=copy(duty) end
    p.start_year,p.deadline,p.completed=w.meta.year,w.meta.year+p.years,0
    s.active[#s.active+1]=p
    return copy(record(w,s,p,"strategic_supported",{echo=p.cost,route=p.route,
        technology_target=p.technology_target,mentorship=p.mentorship,partner_materials=p.partner_materials,
        house_duty=duty and copy(duty) or nil}))
end
local function ready(p,year)
    return p.start_year<year and year<=p.deadline and p.completed<p.work and p.last_year~=year
end
local function progress(w,s,p,year,data,person,line)
    p.last_year=year
    p.completed=p.completed+1
    p.materials_used=number(p.materials_used)+data.materials
    p.knowledge_gain=number(p.knowledge_gain)+number(data.knowledge)
    if person then
        data.house_work=House.work(p,person,line)
        if data.house_work and w.civilization.figure_capacity_sampling_version==1 then person.sample_last_deed=year end
    end
    p.last_effect=copy(data)
    record(w,s,p,"strategic_work",data)
end
-- Optional paid practice runs after the ordinary school maintenance/work is
-- computed. It creates a right, not additional ordinary research points.
function M.school_program(w,town,gain,year)
    local s=state(w)
    if not s or gain<=0 or #s.active==0 then return end
    for _,p in ipairs(s.active) do
        local rule=rules[p.family]
        if rule and rule.followup and p.town==town.id and p.region==town.region_id and p.actor==town.civilization_id
            and ready(p,year) and number(town.materials)>=p.materials then
            local guest=p.other and target(w,p.other,p.destination,p.partner)
            if not p.other or (guest and guest.civilization_id==town.civilization_id and knowledge_pair(w,town,guest)) then
                local before=town.materials
                town.materials=before-p.materials
                progress(w,s,p,year,{materials=p.materials,material_before=before,material_after=town.materials,
                    ordinary_school_work=gain,program=rule.followup})
                if p.completed==p.work then
                    s.certificates=s.certificates or {}
                    s.certificates[town.id]={family=rule.followup,project=p.id,actor=p.actor,region=p.region,
                        other=p.other,destination=p.destination,partner=p.partner,expires=year+8}
                end
            end
        end
    end
end
-- Workshop money is not abstract science: add only purchased capital to the
-- existing industry formula, after ordinary allocations and their own cap.
function M.workshop_target(w,actor,year)
    local s=state(w)
    if s then
        for _,p in ipairs(s.active) do
            if p.family=="workshop_retool" and p.actor==actor and ready(p,year)
                and (not p.house_duty or House.worker(w,p)) then return p.town end
        end
    end
end
function M.workshop(w,society,coefficient,room,year,ordinary_town_spend,ordinary_industry_share)
    local s=state(w)
    if not s or room<=0 or coefficient<=0 then return 0 end
    for _,p in ipairs(s.active) do
        if p.family=="workshop_retool" and p.actor==society.id and ready(p,year) then
            local person,line
            if p.house_duty then
                person,line=House.worker(w,p)
                if not person then return 0 end
            end
            local town=target(w,p.town,p.region,p.actor)
            local cert=town and certificate(s,town,p.family,year)
            if cert and town.science and number(town.science.institute)>0 and number(town.materials)>=p.materials then
                local actual=math.min(room,p.materials*coefficient)
                if actual<=0 then return 0 end
                local paid=math.min(p.materials,actual/coefficient)
                local before=town.materials
                town.materials=before-paid
                cert.used=true
                local next_tech=CivicTech.next(society)
                local planned
                if p.technology_target and next_tech and next_tech.id==p.technology_target.base_id
                    and CivicTech.native_outcome(society,next_tech)==p.technology_target.id
                    and number(society.knowledge)<next_tech.knowledge and not (s.applied and s.applied[society.id]) then
                    s.applied=s.applied or {}
                    planned={id=p.id.."/practical",parent=p.id,family="workshop_practical",actor=p.actor,
                        region=p.region,town=p.town,title="Прикладная подготовка: "..p.technology_target.name,
                        target=copy(p.technology_target),start_year=year,deadline=year+APPLIED_YEARS,completed=0}
                    s.applied[society.id]=planned
                end
                progress(w,s,p,year,{materials=paid,material_before=before,material_after=town.materials,
                    industry_before=1-room,industry_after=math.min(1,1-room+actual),
                    industry_added=actual,coefficient=coefficient,school_program=cert.project,
                    ordinary_town_spend=ordinary_town_spend,
                    ordinary_industry_equivalent=ordinary_town_spend*ordinary_industry_share*coefficient,
                    technology_prepared=planned and copy(planned.target),technology_deadline=planned and planned.deadline},person,line)
                return actual
            end
        end
    end
    return 0
end
local function end_preparation(w,s,p,reason)
    s.applied[p.actor]=nil
    record(w,s,p,"strategic_preparation_ended",{reason=reason,materials=0,technology_target=p.target})
end
-- Pay the second bill only when an ordinary year's real work has made the
-- exact civic technology close enough. The native gate still decides and pays
-- for the actual technology; we never set its flag or manufacture budget.
function M.applied_training(w,society,year,tech,regular,materials)
    local s=state(w)
    local p=s and s.applied and s.applied[society.id]
    if not p or year<=p.start_year then return end
    local town=target(w,p.town,p.region,p.actor)
    local ended
    if not tech or p.target.base_id~=tech.id or CivicTech.native_outcome(society,tech)~=p.target.id then ended="target_changed"
    elseif number(society.knowledge)>=tech.knowledge then ended="requirements_already_met"
    elseif year>p.deadline then ended="deadline"
    elseif not town or not town.science or number(town.science.institute)<=0 then ended="lost_school" end
    if ended then
        end_preparation(w,s,p,ended)
        return
    end
    local before=number(society.knowledge)
    -- Fixed share of measured annual practice, not the amount missing at
    -- the threshold. Only pay when that actual share can make a difference.
    local gain=regular*.5
    if gain<=0 or before+gain<tech.knowledge or number(town.food_security)<.75
        or number(town.materials)<APPLIED_FEE or materials-APPLIED_FEE<tech.materials then return end
    local stock=town.materials
    town.materials=stock-APPLIED_FEE
    s.applied[society.id]=nil
    local application={p=p,materials=APPLIED_FEE,material_before=stock,material_after=town.materials,
        knowledge=gain,knowledge_before=before,knowledge_after=before+gain,ordinary_knowledge=regular,
        technology_target=copy(p.target),project=p.parent}
    p.completed=1
    return application
end
function M.confirm_applied_training(w,application,native_outcome,native_name,native_ref)
    local s=state(w)
    if not s then return end
    local p=application.p
    application.p=nil
    application.native_opened=native_outcome~=nil
    application.native_technology=native_outcome
    application.native_name=native_name
    application.native_ref=native_ref
    record(w,s,p,"strategic_finished",{reason="completed",materials=application.materials,
        knowledge=application.knowledge,last=application})
end
-- Existing Science contribution, funded by the local workshop; no new
-- institute, discovery or knowledge is conjured by merely opening a panel.
local function fund_field(science,project)
    science.funded_fields=science.funded_fields or {}
    local old=science.funded_fields[project.field]
    if old==nil or old==false then project.first_funding=true end
    science.funded_fields[project.field]=true
end
function M.research(w,town,q,gain,year,grid)
    local s=state(w)
    if not s or gain<=0 or q.knowledge>=Ready.TOWN_KNOWLEDGE_CAP or not Ready.institution(q.focus,q,grid) then return 0 end
    for _,p in ipairs(s.active) do
        if p.family=="research" and p.town==town.id and p.region==town.region_id and p.actor==town.civilization_id
            and p.field==q.focus and ready(p,year) and number(town.materials)>=p.materials then
            local room=Ready.TOWN_KNOWLEDGE_CAP-q.knowledge
            local added=math.min(room-math.min(gain,room),gain*.6)
            if added<=0 then return 0 end
            town.materials=town.materials-p.materials
            progress(w,s,p,year,{materials=p.materials,knowledge=added})
            if p.completed==p.work then
                fund_field(q,p)
            end
            return added
        end
    end
    return 0
end
-- This traces an additional copy in the existing Science exchange stage;
-- the caller has already checked the same pair on the pre-exchange snapshot.
function M.dissemination(w,from,to,gap,room,year)
    local s=state(w)
    if not s or room<=0 or gap<Ready.DIRECTED_STUDY_GAP then return 0 end
    for _,p in ipairs(s.active) do
        if (p.family=="dissemination" or p.family=="outreach_lesson") and p.town==from.id and p.other==to.id
            and p.region==from.region_id and p.destination==to.region_id and p.actor==from.civilization_id
            and p.partner==to.civilization_id and ready(p,year) and number(from.materials)>=p.materials
            and knowledge_pair(w,from,to) then
            local lesson=p.family=="outreach_lesson"
            local cert=lesson and certificate(s,from,p.family,year)
            local qualifies
            if lesson then
                qualifies=cert and cert.other==to.id and cert.destination==to.region_id
                    and cert.partner==to.civilization_id and number(from.science.institute)>0
                    and from.civilization_id==to.civilization_id and number(to.materials)>=p.recipient_materials
            else
                qualifies=from.science.funded_fields and from.science.funded_fields[p.field]
            end
            if qualifies then
                local copied=math.min(room,.10,gap*.18)
                if copied<=0 then return 0 end
                local before=from.materials
                from.materials=before-p.materials
                local recipient_paid,recipient_before
                if lesson then
                    recipient_paid=p.recipient_materials
                    recipient_before=to.materials
                    to.materials=recipient_before-recipient_paid
                    cert.used=true
                    s.mentorships=s.mentorships or {}
                    s.mentorships[mentor_key(from,to)]={lesson=p.id,actor=p.actor,teacher=from.id,learner=to.id,
                        region=from.region_id,destination=to.region_id,year=year,deadline=year+MENTOR_YEARS}
                else
                    to.science.received_studies=to.science.received_studies or {}
                    to.science.received_studies[p.town.."/"..p.field]=true
                end
                local measure={materials=p.materials,knowledge=copied,from=from.id,to=to.id}
                if lesson then
                    measure.recipient_materials,measure.recipient_before,measure.recipient_after=recipient_paid,recipient_before,to.materials
                    measure.material_before,measure.material_after,measure.school_program=before,from.materials,cert.project
                else
                    measure.research_source=ResearchSource.for_transfer(from,p.field,year)
                end
                progress(w,s,p,year,measure)
                return copied
            end
        end
    end
    return 0
end
-- An actual taught pair may pool still-active work in the same recorded
-- direction after both institutes exist. This is not a new school or an
-- unearned discovery; the existing Science accumulator owns the decision.
function M.joint_research(w,v,field,work,room,year,grid)
    local s=state(w)
    if not s or room<=0 then return 0 end
    for _,p in ipairs(s.active) do
        if p.family=="joint_research" and p.actor==v.id and p.field==field and ready(p,year) then
            local learner=target(w,p.town,p.region,p.actor)
            local teacher=target(w,p.other,p.destination,p.partner)
            local a,b=work[p.town],work[p.other]
            local link=learner and teacher and mentor_link(s,teacher,learner,year)
            if link and link.lesson==p.mentorship and joint_field(v,teacher,learner,grid)==field
                and adjacent(w,learner.region_id,teacher.region_id) and a and b
                and a.field==field and b.field==field and a.gain>0 and b.gain>0
                and number(learner.materials)>=p.materials and number(teacher.materials)>=p.partner_materials then
                local gain=math.min(room,.6*(a.gain+b.gain))
                local lm,tm=learner.materials,teacher.materials
                learner.materials=lm-p.materials
                teacher.materials=tm-p.partner_materials
                link.used=true
                fund_field(learner.science,p)
                progress(w,s,p,year,{materials=p.materials,material_before=lm,material_after=learner.materials,
                    partner_materials=p.partner_materials,partner_before=tm,partner_after=teacher.materials,
                    teacher=teacher.id,learner=learner.id,teacher_work=b.gain,learner_work=a.gain,
                    knowledge=gain,field=field,lesson=link.lesson})
                return gain
            end
        end
    end
    return 0
end
function M.partnership(w,rel,year)
    local s=state(w)
    if not s or rel.treaty=="war" then return end
    for _,p in ipairs(s.active) do
        if p.family=="partnership" and ready(p,year)
            and ((p.actor==rel.a_id and p.partner==rel.b_id) or (p.actor==rel.b_id and p.partner==rel.a_id)) then
            local a,b=target(w,p.town,p.region,p.actor),target(w,p.other,p.destination,p.partner)
            local person,line
            if p.house_duty then person,line=House.worker(w,p) end
            if (not p.house_duty or person) and a and b and adjacent(w,a.region_id,b.region_id) and number(a.materials)>=p.materials then
                local route=posted(w,a,b,year,year)
                local before,tension=number(rel.attitude),number(rel.tension)
                if route and (before<1 or tension>0) then
                    a.materials=a.materials-p.materials
                    rel.attitude=math.min(1,before+.045)
                    rel.tension=math.max(0,tension-.025)
                    progress(w,s,p,year,{materials=p.materials,route=route,attitude_before=before,
                        attitude_after=rel.attitude,tension_before=tension,tension_after=rel.tension},person,line)
                end
            end
        end
    end
end
-- Only the existing strategic project can carry a mandate. Management is
-- called from Turn's detached, revalidated/save-or-rollback transaction.
function M.house_duty_candidates(w,q)
    local s=state(w)
    return s and House.candidates(w,q,s.active) or {}
end
function M.house_duty_appointment(w,q,intent)
    local s=state(w)
    return s and House.appoint(w,q,s.active,intent)
end
function M.house_duties(w,region)
    local s=state(w)
    local out={}
    for _,p in ipairs(s and s.active or {}) do
        if p.house_duty and (not region or region==p.region) then
            local item=House.management(w,p,s.journal)
            if item then
                -- Readout only: committed costs and the exact still-inhabited participants.
                local origin=target(w,p.town,p.region,p.actor)
                local partner=p.other and target(w,p.other,p.destination,p.partner)
                if origin and (p.family~="partnership" or partner) then
                    item.terms={family=p.family,region=origin.region_id,cost=p.cost,
                        materials=p.materials,paid=number(p.materials_used),
                        destination=partner and partner.region_id}
                    local t=p.technology_target
                    if p.family=="workshop_retool" and t then
                        local v=active_society(w,p.actor)
                        local next_tech=v and CivicTech.next(v)
                        if next_tech and next_tech.id==t.base_id and CivicTech.native_outcome(v,next_tech)==t.id
                            and number(v.knowledge)<next_tech.knowledge and not (s.applied and s.applied[v.id]) then
                            item.terms.technology_target={id=t.id,name=t.name,years=t.years}
                        end
                    end
                end
                out[#out+1]=item
            end
        end
    end
    return out
end
function M.manage_house_duty(w,q)
    local s=state(w)
    for i,p in ipairs(s and s.active or {}) do
        if p.id==q.id and p.region==q.region then
            local item=House.management(w,p)
            if not item then return end
            if q.command=="withdraw" and q.key==item.withdraw.key then
                table.remove(s.active,i)
                return record(w,s,p,"strategic_duty_withdrawn",{reason="withdrawn",paid=number(p.materials_used),
                    person=p.house_duty.person,house=p.house_duty.house})
            end
            if q.command=="handoff" then
                for _,handoff in ipairs(item.handoffs) do
                    if handoff.key==q.key and handoff.target==q.target then
                        local x=House.handoff(w,p,q.target)
                        if x then
                            x.house=p.house_duty.house
                            local ref=House.handoff_ref(p.id,w.meta.year,x.same_year_revision)
                            return record(w,s,p,"strategic_duty_handoff",x,ref)
                        end
                    end
                end
            end
            return
        end
    end
end
function M.finish_year(w,year)
    local s=state(w)
    if not s then return end
    local active={}
    for _,p in ipairs(s.active) do
        local a=target(w,p.town,p.region,p.actor)
        local b=p.other and target(w,p.other,p.destination,p.partner)
        local reason
        if p.completed>=p.work then reason="completed"
        elseif not a or (p.other and not b) then reason="lost_target"
        elseif year>=p.deadline then reason="deadline" end
        local v=p.family=="joint_research" and active_society(w,p.actor)
        if p.completed<p.work and v and v.science and v.science.discoveries[p.field] then
            reason="requirements_already_met"
        end
        if reason then
            local kind=reason=="completed" and "strategic_finished" or "strategic_failed"
            if p.family=="joint_research" and p.completed==0 then kind="strategic_preparation_ended" end
            local entry=record(w,s,p,kind,{reason=reason,materials=number(p.materials_used),
                knowledge=number(p.knowledge_gain),last=p.last_effect})
            if kind=="strategic_finished" and p.first_funding and a then ResearchSource.remember(a,entry) end
        else
            active[#active+1]=p
        end
    end
    s.active=active
    for town,cert in pairs(s.certificates or {}) do
        if year>cert.expires or not target(w,town,cert.region,cert.actor) then s.certificates[town]=nil end
    end
    for k,p in pairs(s.mentorships or {}) do
        if year>p.deadline or not target(w,p.teacher,p.region,p.actor)
            or not target(w,p.learner,p.destination,p.actor) then s.mentorships[k]=nil end
    end
    local ended={}
    for _,p in pairs(s.applied or {}) do
        if year>=p.deadline or not target(w,p.town,p.region,p.actor) then ended[#ended+1]=p end
    end
    table.sort(ended,function(a,b)return a.id<b.id end)
    for _,p in ipairs(ended) do
        end_preparation(w,s,p,year>=p.deadline and "deadline" or "lost_school")
    end
end
return M
