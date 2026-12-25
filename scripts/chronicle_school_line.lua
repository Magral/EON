-- An institution and a family can share a place without any member having
-- studied or taught there. Both dates come from the town's own receipts.
local Rules=require "scripts.situation_rule_catalog"
local Kin=require "scripts.figure_kin_story"
local M={}
local function ordinal(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function name(n) return type(n)=="string" and n~="" end
local function unique(entries,target)
    local found
    for _,row in ipairs(entries) do
        if type(row)=="table" and row.id==target.id then
            if found or row~=target then return false end
            found=true
        end
    end
    return found
end
local function adult(p,y)
    return p and name(p.name) and ordinal(p.first_seen) and ordinal(p.adult_year)
        and p.first_seen<=p.adult_year and p.adult_year<y
        and require("scripts.figure_observation_end").before(p,y) and (not p.death_year or p.death_year>y)
end

function M.read(w,e)
    local entries=w and w.chronicle and w.chronicle.entries
    if not (type(entries)=="table" and w.meta and ordinal(w.meta.year) and type(e)=="table"
        and e.kind=="university" and e.source=="civilization" and ordinal(e.id) and ordinal(e.year)
        and e.year<=w.meta.year and unique(entries,e)) then return end
    local q=Rules.observation(e)
    if not (q and q.rule_id=="education_institution" and q.before.institution_level==1
        and q.after.institution_level==2) then return end
    local town,society=q.actors[1].id,q.actors[2].id
    local site
    local c=w.civilization
    for _,t in ipairs(c and c.settlements or {}) do
        if t.id==town then
            if site or t.civilization_id~=society or t.region_id~=e.region_id
                or type(t.population)~="number" or t.population<=0 or not t.science or t.science.institute~=2 then return end
            site=t
        end
    end
    if not site then return end
    local school
    for _,row in ipairs(entries) do
        if type(row)=="table" and (row.kind=="school" or row.kind=="university") and row~=e
            and row.society_id==society and row.region_id==e.region_id
            and ordinal(row.id) and row.id<e.id and ordinal(row.year) and row.year<e.year then
            local prior=Rules.observation(row)
            if prior and prior.rule_id=="education_institution" and prior.actors[1].id==town then
                if school or row.kind~="school" or prior.before.institution_level~=0
                    or prior.after.institution_level~=1 then return end
                school=row
            end
        end
    end
    if not school or not unique(entries,school) then return end
    local line,line_index
    for i,l in ipairs(c.figures and c.figures.lines or {}) do
        local f=l.founding
        if l.settlement_id==town and l.society_id==society then
            if line or (l.untraced and l.untraced<=e.year) or not name(l.name) or type(f)~="table"
                or f.version~=1 or f.society_id~=society or f.settlement_id~=town or f.region_id~=e.region_id
                or not ordinal(f.year) or f.year>=school.year or type(l.people)~="table" then return end
            line,line_index=l,i
        end
    end
    if not line then return end
    local known,parent_of=Kin.links(line,w.meta.year)
    local ancestor,descendant,distance,ancestor_index,descendant_index
    for i=1,#line.people do
        local p=known(i)
        if adult(p,e.year) and ordinal(p.birth_year) and p.birth_year>school.year then
            local j,depth=parent_of(i),1
            while j do
                local a=known(j)
                if adult(a,school.year) and a.status=="dead" and a.death_year<p.birth_year and a.name~=p.name
                    and (not distance or depth<distance or depth==distance and p.birth_year<descendant.birth_year) then
                    ancestor,descendant,distance,ancestor_index,descendant_index=a,p,depth,j,i
                    break
                end
                j,depth=parent_of(j),depth+1
            end
        end
    end
    if not ancestor then return end
    return {school=school,line=line.id,town=town,ancestor=ancestor.id,descendant=descendant.id,
        distance=distance,line_index=line_index,ancestor_index=ancestor_index,descendant_index=descendant_index,
        title="Дольше одной жизни",
        body=("В %d-м, когда открылась школа, в посёлке жил %s из рода «%s». В %d-м в том же посёлке появился университет. К тому году в той же ветви уже вырос %s. Его жизнь не пересеклась с жизнью предка."):
            format(school.year,ancestor.name,line.name,e.year,descendant.name)}
end

return M
