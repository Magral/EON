-- A current paid research receipt can point to existing work choices.
-- This is not a transfer receipt or an exception to ResearchSource's chronology.
local ProjectResult=require "scripts.chronicle_project_result"
local ResearchSource=require "scripts.research_provenance"
local M={}
local function present(x) return type(x)=="string" and x~="" end
local function finite(x) return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function index(x) return finite(x) and x>0 and x%1==0 end

function M.chapter(w,id,ref,project)
    if not (index(id) and present(ref) and present(project)) then return end
    local found
    for _,e in ipairs(w.chronicle.entries) do
        if e.id==id or e.ref==ref or e.source=="strategy" and e.kind=="strategic_finished"
            and type(e.data)=="table" and e.data.id==project then
            if found or e.id~=id or e.ref~=ref or e.year~=w.meta.year
                or e.source~="strategy" or e.kind~="strategic_finished" then return end
            found=e
        end
    end
    local d=found and found.data
    if type(d)=="table" and d.id==project and d.family=="research"
        and type(d.measure)=="table" and d.measure.funded_access_opened==true
        and ProjectResult.read(found) then return found end
end
local function town(w,id,r,actor)
    local site=index(r) and w.planet.map.regions[r]
    if not (site and site.id==r and present(id) and present(actor)) then return end
    local found,owner
    for _,t in ipairs(w.civilization.settlements) do
        if t.id==id then
            if found or t.region_id~=r or t.civilization_id~=actor or t.k2_local
                or not finite(t.population) or t.population<=0 then return end
            found=t
        end
    end
    for _,v in ipairs(w.civilization.societies) do
        if v.id==actor then
            if owner or v.extinct or not finite(v.population) or v.population<=0 then return end
            owner=v
        end
    end
    if owner then return found end
end
local function known(w,e)
    local d=e.data
    local t=town(w,d.town,e.region_id,d.actor)
    local sc=t and t.science
    local domains=sc and sc.funded_fields
    local origins=sc and sc.funded_origins
    local o=type(origins)=="table" and origins[d.field]
    if not (type(domains)=="table" and domains[d.field]==true and type(o)=="table"
        and o.model==ResearchSource.MODEL and o.project_id==d.id and o.ref==e.ref and o.family==d.family
        and o.year==e.year and o.town==d.town and o.region==t.region_id and o.actor==d.actor
        and o.field==d.field and o.teacher==nil and o.teacher_region==nil) then return end
    for k,v in pairs(origins) do
        if k~=d.field and type(v)=="table" and (v.project_id==d.id or v.ref==e.ref) then return end
    end
    return t
end
local function same(a,b)
    return a and b and a.family==b.family and a.field==b.field and a.key==b.key and a.stamp==b.stamp
        and a.town==b.town and a.region==b.region and a.actor==b.actor
        and a.other==b.other and a.destination==b.destination and a.partner==b.partner
        and a.cost==b.cost and a.materials==b.materials
end
function M.matches(target,q)
    return type(q)=="table" and q.available==true and same(q,target.quotes[q.key])
end
function M.same(a,b)
    if not (a and b and a.region==b.region and a.count==b.count) then return false end
    for k,q in pairs(a.quotes) do if not same(q,b.quotes[k]) then return false end end
    return true
end
function M.resolve(w,e,read)
    local d=type(e)=="table" and e.data
    if not (type(d)=="table" and type(read)=="function" and M.chapter(w,e.id,e.ref,d.id)==e) then return end
    local t=known(w,e)
    if not t then return end
    local qset,keys,sites,n={},{},{},0
    for _,q in ipairs(read(w,e.region_id) or {}) do
        if type(q)=="table" and q.family=="dissemination" and q.field==d.field then
            if q.region~=e.region_id or q.town~=d.town or q.actor~=d.actor or q.destination==q.region
                or not present(q.key) or not present(q.stamp) or not finite(q.cost) or q.cost<0
                or not finite(q.materials) or q.materials<=0
                or not town(w,q.other,q.destination,q.partner) or keys[q.key] or sites[q.destination] then return end
            keys[q.key],sites[q.destination]=true,true
            if q.available==true and q.cost<=w.creator.influence then
                qset[q.key]={family=q.family,field=q.field,key=q.key,stamp=q.stamp,town=q.town,region=q.region,
                    actor=q.actor,other=q.other,destination=q.destination,partner=q.partner,cost=q.cost,materials=q.materials}
                n=n+1
            end
        end
    end
    if n>0 then return {region=e.region_id,count=n,quotes=qset} end
end
return M
