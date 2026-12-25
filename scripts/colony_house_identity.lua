-- Shared, read-only identity checks for a locally observed house. Never infer
-- a transfer of an origin-house founder, office or appearance.
local M={}
local function positive_integer(n) return type(n)=="number" and n%1==0 and n>0 and n<math.huge end
function M.observation(reg,l,p,proof,region)
    if not (p and p.id==l.id..".1" and p.lineage_id==l.id and p.species_id==l.species_id
        and p.first_seen==l.origin_year and not p.parent_id and not p.birth_year) then return end
    local eid=proof and proof.event_id
    if proof and not (proof.version==1 and proof.person_id==p.id and positive_integer(eid)) then return end
    local seen
    for _,e in ipairs(reg.events or {}) do
        if (eid and e.id==eid) or (e.kind=="observed" and e.figure_id==p.id) then
            if seen or not (positive_integer(e.id) and (not eid or e.id==eid) and e.kind=="observed"
                and e.figure_id==p.id and e.lineage_id==l.id and e.year==l.origin_year
                and e.region_id==region and e.settlement_id==l.settlement_id and e.society_id==l.society_id) then return end
            seen=true
        end
    end
    if seen then return true end
    local z=reg.events or {};return eid and #z==144 and positive_integer(reg.sequence)
        and z[1].id==reg.sequence-143 and z[#z].id==reg.sequence and eid<z[1].id
end
local function unique(rows,k,id)
    local found
    for _,v in ipairs(rows or {}) do
        if v[k]==id then if found then return end;found=v end
    end
    return found
end
-- The settlement record can outlive its actual community. Historical
-- evidence may still be read; asking about a job additionally checks a live town.
function M.site(w,line)
    local c=w and w.civilization;local reg=c and c.figures;local q=reg and reg.colonies
    local site=line and line.colony;local h=site and site.observer
    if not(c and c.colony_houses_version==1 and q and q.version==1 and type(line)=="table" and not line.founding
        and type(line.id)=="string" and type(line.society_id)=="string" and type(line.species_id)=="string"
        and type(line.settlement_id)=="string" and type(line.people)=="table" and type(site)=="table" and type(h)=="table"
        and positive_integer(site.year) and site.year==line.origin_year and site.year<=w.meta.year
        and positive_integer(site.region_id) and positive_integer(site.source_region_id) and site.source_region_id~=site.region_id
        and type(site.source_settlement)=="string" and site.source_settlement~=line.settlement_id and positive_integer(site.cohort)
        and unique(q.lines,"id",line.id)==line and unique(q.lines,"settlement_id",line.settlement_id)==line) then return end
    for _,o in ipairs(reg.lines or {}) do if o.id==line.id or o.settlement_id==line.settlement_id then return end end
    local source=unique(reg.lines,"society_id",line.society_id)
    local society=unique(c.societies,"id",line.society_id)
    if not (source and source.founding and source.founding.version==1 and source.species_id==line.species_id
        and source.founding.society_id==line.society_id and source.founding.settlement_id==source.settlement_id
        and positive_integer(source.founding.year) and source.founding.year<=site.year
        and society and society.species_id==line.species_id
        and M.observation(q,line,line.people[1],h,site.region_id)) then return end
    return site
end
-- Reject duplicates, dangling links and imported unrelated people. This
-- starts with the verified register, never a substring of the proposal ID.
function M.members(line,year)
    local known,up=require("scripts.figure_kin_story").links(line,year)
    local memo={}
    local function member(i)
        local k=i;local pending={}
        while type(k)=="number" and k>0 do
            if memo[k]~=nil then break end
            local p=known(k)
            if not (p and p.id==line.id.."."..k) then memo[k]=false;break end
            if k==1 then memo[k]=true;break end
            local j=up(k);if not j or j>=k then memo[k]=false;break end
            pending[#pending+1]=k;k=j
        end
        for _,n in ipairs(pending) do memo[n]=memo[k]==true end
        return memo[i] and known(i) or nil
    end
    return member
end
return M
