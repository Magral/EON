-- Immutable archive facts from the exact native event, not a second
-- observation of present-day terrain or a re-interpretation of severity.
local M={MODEL="eon:disaster-impact-v1"}
local kinds={drought=true,heatwave=true,cold_snap=true,flood=true,wildfire=true,storm=true,volcanic_winter=true}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function positive_integer(n) return finite(n) and n>0 and n%1==0 end
local function species_id(s) return type(s)=="string" and s~="" end
local function array(values,valid,not_empty)
    if type(values)~="table" then return end
    local n=#values
    if n>4096 or not_empty and n==0 then return end
    for k in pairs(values) do
        if not positive_integer(k) or k>n then return end
    end
    local out,seen={},{}
    for i=1,n do
        local x=values[i]
        if not valid(x) or seen[x] then return end
        seen[x]=true
        out[i]=x
    end
    return out
end
local function same(a,b)
    if not (a and b and #a==#b) then return false end
    for i=1,#a do if a[i]~=b[i] then return false end end
    return true
end
local function proof(id,year,kind,intensity,loss,region_ids,extinctions)
    if not positive_integer(id) or not positive_integer(year) or not kinds[kind]
        or not finite(intensity) or intensity<=0 or intensity>1 or not finite(loss) or loss<0 then return end
    local area=array(region_ids,positive_integer,true)
    local gone=array(extinctions,species_id,false)
    if not area or not gone then return end
    return {model=M.MODEL,version=1,id=id,year=year,kind=kind,intensity=intensity,
        wild_population_loss=loss,region_ids=area,extinctions=gone}
end

function M.project(raw,regions,species)
    if type(raw)~="table" or type(regions)~="table" then return end
    local recorded=proof(raw.id,raw.year,raw.kind,raw.severity,raw.population_loss,raw.region_ids,raw.extinctions)
    if not recorded then return end
    for _,r in ipairs(recorded.region_ids) do
        local site=regions[r]
        if type(site)~="table" or site.id~=r then return end
    end
    if #recorded.extinctions>0 then
        if type(species)~="table" then return end
        local known={}
        for _,s in ipairs(species) do
            if type(s)=="table" and species_id(s.id) then
                if known[s.id]~=nil then known[s.id]=false else known[s.id]=s.extinct==true end
            end
        end
        for _,id in ipairs(recorded.extinctions) do if known[id]~=true then return end end
    end
    return recorded
end

function M.read(e)
    local p=type(e)=="table" and e.disaster_impact
    if not (type(p)=="table" and p.model==M.MODEL and p.version==1 and e.source=="disaster" and e.kind=="disaster"
        and e.ref==tostring(p.id) and e.year==p.year) then return end
    local fact=proof(p.id,p.year,p.kind,p.intensity,p.wild_population_loss,p.region_ids,p.extinctions)
    if not fact or e.region_id~=fact.region_ids[1] or not same(fact.extinctions,array(e.extinctions,species_id,false)) then return end
    return fact
end
return M
