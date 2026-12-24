-- Only a paid stage with the latest exact prior handoff can become a memory.
-- Phase ordering comes from the actual journal, never from residence today.
local House=require "scripts.house_duties"
local Kin=require "scripts.figure_kin_story"
local M={}
local function key(s) return type(s)=="string" and #s>0 and #s<=256 end
local function adult(p,y)
    return type(p.adult_year)=="number" and p.first_seen<=p.adult_year and p.adult_year<=y
        and require("scripts.figure_observation_end").paid_by(p,y) and (not p.death_year or p.death_year>y)
end
function M.people(w,line)
    local known,parent_of=Kin.links(line,w.meta.year)
    local by_id={}
    for i=1,#line.people do
        local p=known(i)
        if p and key(p.name) then by_id[p.id]={person=p,index=i} end
    end
    return by_id,parent_of
end
local function descendant(child,parent,parent_of)
    local i=parent_of(child)
    while i do
        if i==parent then return true end
        i=parent_of(i)
    end
end
local function exact_line(line,e,a)
    local f=line.founding
    return f and f.version==1 and line.id==a.house and line.settlement_id==a.town
        and line.society_id==a.society and f.society_id==a.society and f.settlement_id==a.town
        and f.region_id==e.region_id and type(f.year)=="number" and e.year>=f.year
end
-- Independently revalidate the compact link against the saved relationships.
function M.source(line,e,x,people,parent_of)
    local a=House.evidence(e)
    if not (a and exact_line(line,e,a) and type(x)=="table" and key(x.from)
        and type(x.year)=="number" and x.year%1==0 and x.year>=line.founding.year and x.year<=e.year
        and (not line.untraced or e.year<line.untraced)) then return end
    local old,new=people[x.from],people[a.person]
    if not (old and new and new.person.name==a.name and adult(old.person,x.year) and adult(new.person,x.year)
        and adult(new.person,e.year)) then return end
    if descendant(new.index,old.index,parent_of) then return old.person end
end
local function same_project(j,e,line)
    local d,f=j.data,e.data
    if not (type(d)=="table" and d.id==f.id and d.family==f.family and d.stage==j.kind
        and d.town==f.town and d.actor==f.actor and j.civilization_id==e.society_id
        and j.region_id==e.region_id and d.other==f.other and d.partner==f.partner and d.destination==f.destination
        and type(j.year)=="number" and j.year%1==0 and j.year>=line.founding.year and j.year<=e.year) then return end
    if j.kind=="strategic_duty_handoff" then
        local m=d.measure
        local ref=type(m)=="table" and House.handoff_ref(d.id,j.year,m.same_year_revision)
        return ref and j.ref==ref
    end
    return j.ref==d.id.."/"..j.kind.."/"..j.year
end
local function same_stage(j,e,a)
    local m=j.data.measure
    local proof=type(m)=="table" and m.house_work
    if not (type(proof)=="table" and j.data.completed==a.stage and m.materials==e.data.measure.materials) then return end
    for _,k in ipairs({"version","house","person","name","project","stage","remaining","town","society","family"}) do
        if proof[k]~=a[k] then return end
    end
    if a.family=="pact" then
        local r,f=m.route,e.data.measure.route
        if type(r)~="table" then return end
        for _,k in ipairs({"from","to","from_region","to_region","year","amount","goods"}) do
            if r[k]~=f[k] then return end
        end
    elseif m.material_before~=e.data.measure.material_before or m.material_after~=e.data.measure.material_after
        or m.industry_added~=e.data.measure.industry_added then return end
    return true
end
function M.positions(journal)
    local p={}
    for i,e in ipairs(journal) do
        if type(e)=="table" and key(e.ref) then if p[e.ref]==nil then p[e.ref]=i else p[e.ref]=false end end
    end
    return p
end
-- Second return: reject a contradictory live match rather than falling back.
function M.confirm(line,e,journal,positions,people,parent_of)
    local a=House.evidence(e)
    if not (a and exact_line(line,e,a)) then return nil,true end
    local at=positions[e.ref]
    if at==false then return nil,true end
    if not at then return end
    local work=journal[at]
    if not (work.kind=="strategic_work" and same_project(work,e,line) and work.year==e.year and same_stage(work,e,a)) then return nil,true end
    for i=at-1,1,-1 do
        local j=journal[i]
        if type(j)=="table" and j.kind=="strategic_duty_handoff" and type(j.data)=="table"
            and j.data.id==e.data.id and j.data.completed==a.stage-1 then
            local m=j.data.measure
            if not same_project(j,e,line) or positions[j.ref]~=i or type(m)~="table"
                or m.house~=line.id or m.to~=a.person then return nil,true end
            local x={from=m.from,year=j.year}
            if M.source(line,e,x,people,parent_of) then return x,false,j.ref end
            return nil,true
        end
    end
end

-- Link two paid stages only through the intervening, still retained transfers.
-- A surviving final signature alone cannot reconstruct an evicted earlier hop.
function M.between(line,first,last,journal,positions,people,parent_of)
    local a,b=House.evidence(first),House.evidence(last)
    if not (a and b and a.family=="pact" and b.family=="pact" and a.stage==1 and b.stage==2
        and a.project==b.project and first.id<last.id and first.year<last.year
        and exact_line(line,first,a) and exact_line(line,last,b)) then return end
    local left,right=positions[first.ref],positions[last.ref]
    if not (left and right and left<right and right-left>=3) then return end
    local start,finish=journal[left],journal[right]
    if not (start.kind=="strategic_work" and same_project(start,last,line) and same_stage(start,first,a)
        and finish.kind=="strategic_work" and same_project(finish,last,line) and same_stage(finish,last,b)) then return end
    local actor,year,revision,count=a.person,first.year,nil,0
    for i=left+1,right-1 do
        local j=journal[i]
        local d=type(j)=="table" and j.data
        if type(d)=="table" and d.id==a.project then
            local m=d.measure
            if not (j.kind=="strategic_duty_handoff" and d.completed==1 and positions[j.ref]==i
                and same_project(j,last,line) and j.year>=year and j.year<last.year
                and type(m)=="table" and m.house==line.id and m.from==actor
                and (count==0 or j.year~=year or m.same_year_revision and
                    (not revision or m.same_year_revision==revision+1))) then return end
            local from,to=people[actor],people[m.to]
            if not (from and to and adult(from.person,j.year) and adult(to.person,j.year)
                and descendant(to.index,from.index,parent_of)) then return end
            actor,year,revision,count=m.to,j.year,m.same_year_revision,count+1
        end
    end
    return count>1 and actor==b.person
end
return M
