-- A role is attached only to a player-commissioned ordinary active project.
-- No additional stock, eligibility of the underlying project, clock or task.
local Kin=require "scripts.figure_kin_story"
local Local=require "scripts.colony_house_identity"
local M={VERSION=1}
local families={workshop_retool="craft",partnership="pact"}
local function key(s) return type(s)=="string" and #s>0 end
local function pos(n) return type(n)=="number" and n==n and n>0 and n%1==0 and n<math.huge end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function enabled(w)
    local h=w.chronicle
    local normal=h and h.normal_situations
    return w.civilization.founding_families_version==1 and not w.civilization.figures_work_enabled
        and type(normal)=="table" and normal.version==1 and normal.model=="eon:normal-situation-turn-v1"
end
local function exact_town(w,p)
    for _,t in ipairs(w.civilization.settlements or {}) do
        if p.town==t.id and p.actor==t.civilization_id and p.region==t.region_id
            and t.population>0 and not t.k2_local then return true end
    end
end
local function line_at(w,p,requested)
    if not exact_town(w,p) then return end
    local match
    local figures=w.civilization.figures
    for _,line in ipairs(figures and figures.lines or {}) do
        local f=line.founding
        if type(f)=="table" and f.version==1 and not line.untraced and line.settlement_id==p.town
            and line.society_id==p.actor and f.region_id==p.region and f.society_id==p.actor
            and f.settlement_id==p.town and (not requested or requested==line.id) then
            if match then return end
            match=line
        end
    end
    local q=figures and figures.colonies
    if q and q.version==1 then
        for _,l in ipairs(q.lines or {}) do
            if l.settlement_id==p.town and l.society_id==p.actor and (not requested or requested==l.id) then
                local site=Local.site(w,l)
                if match or not site or site.region_id~=p.region or l.untraced then return end
                match=l
            end
        end
    end
    return match
end
local function adult(p,line,y)
    return p and p.lineage_id==line.id and p.species_id==line.species_id and p.status=="resident"
        and not p.death_year and pos(p.first_seen) and pos(p.adult_year) and p.first_seen<=p.adult_year and p.adult_year<=y
        and key(p.name) and key(p.id)
end
local function active_members(line,now)
    local member=line.colony and Local.members(line,now)
    local indexes=line.archive and line.archive.active
    local i=0
    return function()
        while true do
            i=i+1
            local n=indexes and #indexes or #line.people
            if i>n then return end
            local j=i
            if indexes then j=indexes[i] end
            local person=line.people[j]
            if (not member or member(j)==person) and adult(person,line,now) then return j,person end
        end
    end
end
local function folk(p)
    return {id=p.id,name=p.name,first_seen=p.first_seen,birth_year=p.birth_year}
end
-- All named oversight uses a single settlement slot across both families.
function M.candidates(w,quote,active)
    if not enabled(w) or not families[quote.family] or not quote.available then return {} end
    for _,p in ipairs(active) do if p.town==quote.town and p.house_duty then return {} end end
    local line=line_at(w,quote)
    local out={}
    if line then
        for _,p in active_members(line,w.meta.year) do
            local x=folk(p);x.house_id,x.house_name=line.id,line.name;out[#out+1]=x
        end
    end
    return out
end
function M.appoint(w,quote,active,intent)
    if type(intent)~="table" or not key(intent.house) or not key(intent.person) then return end
    for _,candidate in ipairs(M.candidates(w,quote,active)) do
        if candidate.house_id==intent.house and candidate.id==intent.person then
            return {version=M.VERSION,house=intent.house,house_name=candidate.house_name,person=intent.person,
                person_name=candidate.name,appointed=w.meta.year,revision=1}
        end
    end
end
-- Check the actor before a paid phase and identify them from the simulated
-- resident roster, never the displayed name or the player's proposal string.
function M.worker(w,project)
    local r=project.house_duty
    if not (enabled(w) and families[project.family] and type(r)=="table" and r.version==M.VERSION
        and key(r.person) and key(r.house)) then return end
    local line=line_at(w,project,r.house)
    if not line then return end
    local actor,index
    for i,p in active_members(line,w.meta.year) do
        if p.id==r.person then
            if actor then return end
            actor,index=p,i
        end
    end
    if actor then return actor,line,index end
end
-- Read the last saved handoff only while the live holder and their
-- documented ancestor are still identifiable. Appointment is not a handoff,
-- and neither event is evidence that any work has been paid.
local function handoff_readout(w,p,line,index,known,parent_of,journal)
    local r=p.house_duty
    if not (type(journal)=="table" and key(p.id) and pos(r.revision) and r.revision>1 and pos(r.appointed)
        and pos(line.origin_year) and r.appointed>=line.origin_year and r.appointed<=w.meta.year) then return end
    local prefix=p.id.."/strategic_duty_handoff/"
    local row
    for i=#journal,1,-1 do
        local e=journal[i]
        if type(e)=="table" and e.kind=="strategic_duty_handoff" and
            ((type(e.data)=="table" and e.data.id==p.id) or
                (type(e.ref)=="string" and e.ref:sub(1,#prefix)==prefix)) then
            row=e;break
        end
    end
    local d=row and row.data
    local m=type(d)=="table" and d.measure
    if not (type(m)=="table" and row.year==r.appointed and row.region_id==p.region and row.civilization_id==p.actor
        and d.stage==row.kind and d.id==p.id and d.family==p.family and d.town==p.town and d.actor==p.actor
        and d.destination==p.destination and d.partner==p.partner and d.other==p.other and d.field==p.field
        and type(d.completed)=="number" and d.completed%1==0 and d.completed>=0 and d.completed<=p.completed
        and m.house==line.id and m.to==r.person and key(m.from) and m.from~=m.to and key(row.ref)
        and (m.same_year_revision==nil or m.same_year_revision==r.revision)
        and row.ref==M.handoff_ref(p.id,row.year,m.same_year_revision)) then return end
    local count=0
    for _,e in ipairs(journal) do
        if type(e)=="table" and e.ref==row.ref then
            count=count+1
            if count>1 then return end
        end
    end
    local person=known(index)
    if not (person and person.id==r.person and person.name==r.person_name
        and pos(person.adult_year) and person.first_seen<=person.adult_year and person.adult_year<=row.year) then return end
    local i=parent_of(index)
    while i do
        local from=known(i)
        if from and from.id==m.from then
            if key(from.name) and pos(from.adult_year) and from.first_seen<=from.adult_year and from.adult_year<=row.year
                and require("scripts.figure_observation_end").paid_by(from,row.year) and (not from.death_year or from.death_year>row.year) then
                return {from=folk(from),to=folk(person),year=row.year}
            end
            return
        end
        i=parent_of(i)
    end
end
function M.management(w,p,journal)
    local r=p.house_duty
    if not (r and enabled(w) and families[p.family] and pos(p.deadline)
        and p.deadline>=w.meta.year and p.completed<p.work) then return end
    local member,line,index=M.worker(w,p)
    local view={id=p.id,family=p.family,region=p.region,town=p.town,house=r.house,
        house_name=r.house_name,person=r.person,person_name=r.person_name,deadline=p.deadline,title=p.title,
        completed=p.completed,work=p.work,status=member and "active" or "missing_actor",handoffs={}}
    local function action(command,target)
        local token=table.concat({p.id,r.revision,command,target and target.id or "-"},"/")
        return {id=p.id,region=p.region,command=command,key=token,target=target and target.id,
            target_name=target and target.name,target_first_seen=target and target.first_seen,
            target_birth_year=target and target.birth_year}
    end
    view.withdraw=action("withdraw")
    if line then
        local known,parent_of=Kin.links(line,w.meta.year)
        view.inherited=handoff_readout(w,p,line,index,known,parent_of,journal)
        for i,k in active_members(line,w.meta.year) do
            if i~=index and known(i)==k then
                local j=parent_of(i)
                while j and j~=index do j=parent_of(j) end
                if j==index then view.handoffs[#view.handoffs+1]=action("handoff",k) end
            end
        end
    end
    return view
end
-- Keep the original identifier for a single transfer in a year.
-- Further transfers on the same paused turn carry the exact role revision.
function M.handoff_ref(project,year,revision)
    local ref=project.."/strategic_duty_handoff/"..year
    if revision==nil then return ref end
    if pos(revision) and revision>=3 then return ref.."/"..revision end
end
function M.handoff(w,p,target)
    local view=M.management(w,p)
    for _,q in ipairs(view and view.handoffs or {}) do
        if q.target==target then
            local r=p.house_duty
            local previous=r.person
            local repeated=r.revision>1 and r.appointed==w.meta.year
            r.person,r.person_name,r.revision,r.appointed=q.target,q.target_name,r.revision+1,w.meta.year
            return {from=previous,to=q.target,same_year_revision=repeated and r.revision or nil}
        end
    end
end
-- Only called in the successful, already-measured normal work branch.
function M.work(p,actor,line)
    if not (p.house_duty and actor and line) then return end
    return {version=M.VERSION,house=line.id,person=actor.id,name=actor.name,project=p.id,stage=p.completed,
        remaining=p.work-p.completed,town=p.town,society=p.actor,family=families[p.family]}
end
function M.evidence(e)
    local d=type(e)=="table" and e.data
    local v=type(d)=="table" and d.measure
    local a=type(v)=="table" and v.house_work
    if not (type(a)=="table" and a.version==M.VERSION and e.source=="strategy" and e.kind=="strategic_work"
        and d.stage==e.kind and pos(e.id) and pos(e.year) and pos(e.region_id) and key(d.id) and a.project==d.id
        and e.ref==d.id.."/"..e.kind.."/"..e.year and d.actor==e.society_id and a.society==d.actor
        and a.town==d.town and a.family==families[d.family] and a.stage==d.completed and pos(a.stage)
        and key(a.house) and key(a.person) and key(a.name) and finite(v.materials) and v.materials>0) then return end
    if a.family=="craft" then
        if a.stage~=1 or a.remaining~=0 or not finite(v.material_before) or not finite(v.material_after)
            or math.abs(v.material_before-v.material_after-v.materials)>1e-8
            or not finite(v.industry_added) or v.industry_added<=0 then return end
    elseif a.family=="pact" then
        local r=v.route
        if (a.stage~=1 and a.stage~=2) or a.remaining~=2-a.stage or type(r)~="table" or not finite(r.amount)
            or r.amount<=0 or r.year~=e.year or not pos(d.destination)
            or not (r.from==d.town and r.from_region==e.region_id and r.to==d.other and r.to_region==d.destination
                or r.from==d.other and r.from_region==d.destination and r.to==d.town and r.to_region==e.region_id) then return end
    else return end
    return a
end
return M
