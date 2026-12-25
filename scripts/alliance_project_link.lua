-- Navigation only. A recorded alliance is not a passage credential.
local Alliance=require "scripts.chronicle_alliance"
local Rules=require "scripts.situation_rule_catalog"
local Politics=require "scripts.politics"
local M={}
local function present(x) return type(x)=="string" and x~="" end
local function finite(x) return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function index(x) return finite(x) and x>0 and x%1==0 end

function M.chapter(w,id,ref)
    local found
    for _,e in ipairs(w.chronicle.entries) do
        if e.id==id or e.source=="politics" and e.kind=="alliance" and e.ref==ref and e.year==w.meta.year then
            if found or e.id~=id or e.ref~=ref or e.year~=w.meta.year
                or e.source~="politics" or e.kind~="alliance" or e.region_id~=0 then return end
            found=e
        end
    end
    return found
end
local function town(w,site)
    local region=index(site.region_id) and w.planet.map.regions[site.region_id]
    if not (region and region.id==site.region_id and present(site.id)) then return end
    local found
    for _,t in ipairs(w.civilization.settlements) do
        if t.id==site.id then
            if found or t.region_id~=site.region_id or not present(t.civilization_id)
                or not finite(t.population) or t.population<=0 or t.k2_local then return end
            found=t
        end
    end
    return found
end
local function society(w,id)
    local found
    for _,v in ipairs(w.civilization.societies) do
        if v.id==id then
            if found or v.extinct or not finite(v.population) or v.population<=0 then return end
            found=v
        end
    end
    return found
end
function M.resolve(w,event,read)
    if type(event)~="table" or not index(event.id) or not present(event.ref) or type(read)~="function"
        or M.chapter(w,event.id,event.ref)~=event then return end
    local proof=Rules.observation(event)
    if not (proof and proof.rule_id=="diplomatic_alliance") then return end
    local a,b=proof.actors[1].id,proof.actors[2].id
    local rel=Politics.relation(w,a,b)
    if not rel or rel.treaty~="alliance" or not (society(w,a) and society(w,b)) then return end
    local story=Alliance.read(w,event,proof)
    local route=story and story.route
    if not route then return end
    local from,to=town(w,route.from),town(w,route.to)
    if not (from and to and from.region_id~=to.region_id
        and (from.civilization_id==a and to.civilization_id==b
            or from.civilization_id==b and to.civilization_id==a)) then return end
    local found
    for _,q in ipairs(read(w,to.region_id) or {}) do
        if type(q)=="table" and q.family=="partnership" and q.town==to.id and q.region==to.region_id and q.actor==to.civilization_id
            and q.other==from.id and q.destination==from.region_id and q.partner==from.civilization_id then
            if found then return end
            found=q
        end
    end
    local p=found and found.route
    -- The chapter's recorded posting may precede the current posting. Match its
    -- exact direction and commodity, not the historic year or quantity.
    if not (type(p)=="table" and p.from==from.id and p.to==to.id and p.from_region==from.region_id
        and p.to_region==to.region_id and p.goods==route.resource and index(p.year)
        and p.year>=route.year and p.year<=w.meta.year and finite(p.amount) and p.amount>0) then return end
    if found.available==true and present(found.key) and present(found.stamp) and finite(found.cost)
        and found.cost>=0 and found.cost<=w.creator.influence then return found end
end
return M
