-- Planetary projects. Only explicitly funded projects affect ordinary annual
-- Science/Politics. No step, fabricated town, material, route or extra clock.
local M={MODEL="eon:strategic-projects-v1",MAX_ACTIVE=6,MAX_JOURNAL=128}
local rules={
    research={cost=10,years=3,work=2,materials=.08,title="Поддержать исследование"},
    partnership={cost=8,years=4,work=2,materials=.04,title="Поддержать обмен"},
    dissemination={cost=6,years=3,work=1,materials=.05,title="Открыть доступ к знаниям"},
    workshop_program={cost=6,years=3,work=2,materials=.04,title="Практическая мастерская",followup="workshop_retool"},
    outreach_program={cost=6,years=3,work=2,materials=.04,title="Выездное обучение",followup="outreach_lesson"},
    workshop_retool={cost=0,years=2,work=1,materials=.20,title="Оснастить производство"},
    outreach_lesson={cost=0,years=2,work=1,materials=.06,recipient_materials=.02,title="Провести выездной урок"}
}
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
        or number(from.science.knowledge)-number(to.science.knowledge)<.08 then return false end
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
        if p.town==t.id and ((rule and rule.followup) or p.family=="research") then return false end
    end
    local ready=s.certificates and s.certificates[t.id]
    return not ready or ready.used or year>ready.expires
end
local function certificate(s,t,family,year)
    local r=s.certificates and s.certificates[t.id]
    if r and r.family==family and r.actor==t.civilization_id and r.region==t.region_id
        and not r.used and year<=r.expires then return r end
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
    local function add(family,other,field,evidence)
        if full(s,family,v.id) then return end
        local r=rules[family]
        local q={version=1,model=M.MODEL,family=family,title=r.title,actor=v.id,town=t.id,region=region,
            cost=r.cost,years=r.years,work=r.work,materials=r.materials,field=field,route=evidence,
            recipient_materials=r.recipient_materials,followup=r.followup,
            available=number(w.creator.influence)>=r.cost and number(t.materials)>=r.materials
                and (not r.recipient_materials or other and number(other.materials)>=r.recipient_materials)}
        if other then
            q.other,q.destination,q.partner=other.id,other.region_id,other.civilization_id
        end
        q.key=table.concat({family,t.id,q.other or "-",field or "-"},"/")
        out[#out+1]=q
    end
    local q=t.science
    local now=w.meta.year
    local school=q and number(q.institute)>0
    local open=school and school_slot(s,t,now)
    if open and number(v.technology and v.technology.industry)<1 then add("workshop_program") end
    if school and certificate(s,t,"workshop_retool",now) and number(v.technology and v.technology.industry)<1 then
        add("workshop_retool")
    end
    local schooled=school and certificate(s,t,"outreach_lesson",now)
    if open and fields[q.focus] and v.science and not v.science.discoveries[q.focus]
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
            if other.civilization_id==t.civilization_id and school and knowledge_pair(w,t,other) then
                if open then add("outreach_program",other) end
                if schooled and schooled.other==other.id and schooled.destination==other.region_id
                    and schooled.partner==other.civilization_id then add("outreach_lesson",other) end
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
local function record(w,s,p,kind,data)
    local event={year=w.meta.year,kind=kind,civilization_id=p.actor,region_id=p.region,
        ref=p.id.."/"..kind.."/"..w.meta.year,detail=p.title,data={
            id=p.id,family=p.family,stage=kind,town=p.town,actor=p.actor,other=p.other,destination=p.destination,
            partner=p.partner,field=p.field,completed=p.completed,measure=copy(data)}}
    s.journal[#s.journal+1]=event
    if #s.journal>M.MAX_JOURNAL then table.remove(s.journal,1) end
    return event
end
-- Internal: the Turn façade has validated the current offer and owns payment/saving.
function M.start(w,q)
    local s=state(w)
    if not s or #s.active>=M.MAX_ACTIVE or not rules[q.family] or full(s,q.family,q.actor) then return end
    s.sequence=s.sequence+1
    local p=copy(q)
    p.id="project_"..s.sequence
    p.stamp,p.available=nil,nil
    p.start_year,p.deadline,p.completed=w.meta.year,w.meta.year+p.years,0
    s.active[#s.active+1]=p
    return copy(record(w,s,p,"strategic_supported",{echo=p.cost,route=p.route}))
end
local function ready(p,year)
    return p.start_year<year and year<=p.deadline and p.completed<p.work and p.last_year~=year
end
local function progress(w,s,p,year,data)
    p.last_year=year
    p.completed=p.completed+1
    p.materials_used=number(p.materials_used)+data.materials
    p.knowledge_gain=number(p.knowledge_gain)+number(data.knowledge)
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
            if p.family=="workshop_retool" and p.actor==actor and ready(p,year) then return p.town end
        end
    end
end
function M.workshop(w,society,coefficient,room,year,ordinary_town_spend,ordinary_industry_share)
    local s=state(w)
    if not s or room<=0 or coefficient<=0 then return 0 end
    for _,p in ipairs(s.active) do
        if p.family=="workshop_retool" and p.actor==society.id and ready(p,year) then
            local town=target(w,p.town,p.region,p.actor)
            local cert=town and certificate(s,town,p.family,year)
            if cert and town.science and number(town.science.institute)>0 and number(town.materials)>=p.materials then
                local actual=math.min(room,p.materials*coefficient)
                if actual<=0 then return 0 end
                local paid=math.min(p.materials,actual/coefficient)
                local before=town.materials
                town.materials=before-paid
                cert.used=true
                progress(w,s,p,year,{materials=paid,material_before=before,material_after=town.materials,
                    industry_before=1-room,industry_after=math.min(1,1-room+actual),
                    industry_added=actual,coefficient=coefficient,school_program=cert.project,
                    ordinary_town_spend=ordinary_town_spend,
                    ordinary_industry_equivalent=ordinary_town_spend*ordinary_industry_share*coefficient})
                return actual
            end
        end
    end
    return 0
end
-- Existing Science contribution, funded by the local workshop; no new
-- institute, discovery or knowledge is conjured by merely opening a panel.
function M.research(w,town,q,gain,year)
    local s=state(w)
    if not s or gain<=0 or q.knowledge>=12 then return 0 end
    for _,p in ipairs(s.active) do
        if p.family=="research" and p.town==town.id and p.region==town.region_id and p.actor==town.civilization_id
            and p.field==q.focus and ready(p,year) and number(town.materials)>=p.materials then
            local added=math.min(12-q.knowledge-math.min(gain,12-q.knowledge),gain*.6)
            if added<=0 then return 0 end
            town.materials=town.materials-p.materials
            progress(w,s,p,year,{materials=p.materials,knowledge=added})
            if p.completed==p.work then
                q.funded_fields=q.funded_fields or {}
                q.funded_fields[p.field]=true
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
    if not s or room<=0 or gap<.08 then return 0 end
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
                else
                    to.science.received_studies=to.science.received_studies or {}
                    to.science.received_studies[p.town.."/"..p.field]=true
                end
                local measure={materials=p.materials,knowledge=copied,from=from.id,to=to.id}
                if lesson then
                    measure.recipient_materials,measure.recipient_before,measure.recipient_after=recipient_paid,recipient_before,to.materials
                    measure.material_before,measure.material_after,measure.school_program=before,from.materials,cert.project
                end
                progress(w,s,p,year,measure)
                return copied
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
            if a and b and adjacent(w,a.region_id,b.region_id) and number(a.materials)>=p.materials then
                local route=posted(w,a,b,year,year)
                local before,tension=number(rel.attitude),number(rel.tension)
                if route and (before<1 or tension>0) then
                    a.materials=a.materials-p.materials
                    rel.attitude=math.min(1,before+.045)
                    rel.tension=math.max(0,tension-.025)
                    progress(w,s,p,year,{materials=p.materials,route=route,attitude_before=before,
                        attitude_after=rel.attitude,tension_before=tension,tension_after=rel.tension})
                end
            end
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
        if reason then
            record(w,s,p,reason=="completed" and "strategic_finished" or "strategic_failed",
                {reason=reason,materials=number(p.materials_used),knowledge=number(p.knowledge_gain),last=p.last_effect})
        else
            active[#active+1]=p
        end
    end
    s.active=active
    for town,cert in pairs(s.certificates or {}) do
        if year>cert.expires or not target(w,town,cert.region,cert.actor) then s.certificates[town]=nil end
    end
end
return M
