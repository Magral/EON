-- Two clocks: a verified birth in the register and a dated observation of its
-- town. Never infer that the newborn or parent ate, worked or carried a load.
local Kin=require "scripts.figure_kin_story"
local Needs=require "scripts.settlement_needs"
local Origin=require "scripts.society_origin"
local Rules=require "scripts.situation_rule_catalog"
local M={}

local function home(w,l)
    local f=l.founding
    if not (type(f)=="table" and f.version==1 and f.society_id==l.society_id and f.settlement_id==l.settlement_id
        and f.year==l.origin_year and f.region_id and type(l.name)=="string" and l.name~="") then return end
    local site
    for _,e in ipairs(w.chronicle.entries) do
        if e.source=="civilization" and e.kind=="founding" and e.society_id==l.society_id then
            local s=Origin.read(e)
            if site or not s or s.species_id~=l.species_id or s.region_id~=f.region_id or s.year~=f.year then return end
            site=s
        end
    end
    return site
end

local function birth(reg,l,p)
    if type(p.name)~="string" or p.name=="" or not p.birth_year then return end
    local found
    for _,e in ipairs(reg.events) do
        if e.figure_id==p.id and (e.kind=="birth" or e.kind=="observed") then
            if found or e.kind~="birth" or e.year~=p.birth_year or e.lineage_id~=l.id or e.parent_id~=p.parent_id
                or e.society_id~=l.society_id or e.settlement_id~=l.settlement_id or e.region_id~=l.founding.region_id then return end
            found=e
        end
    end
    return found
end

local function food_recovery(w,l,old,new)
    local match
    for _,e in ipairs(Needs.history(w)) do
        if e.kind=="confirmed_recovery" and e.actor==l.settlement_id and e.society==l.society_id and e.region==l.founding.region_id
            and (e.first_shortfall.year==old or e.sustained_shortfall.year==old or e.last_shortfall.year==old)
            and (e.first_full.year==new or e.confirmed_full.year==new) then
            if match then return end
            match=e
        end
    end
    return match
end

-- Distinct actual payers, not the number of rows or routes drawn on the map.
local function suppliers(w,l,year)
    local places,sites,total,empty={},{},0,false
    local politics=w.civilization.politics
    for _,r in ipairs(politics and politics.trade_routes or {}) do
        if r.year==year then
            for _,p in ipairs(Rules.trade_postings(r)) do
                local a,b=p.actors[1],p.actors[2]
                if p.resource=="food" and b.id==l.settlement_id and b.region_id==l.founding.region_id then
                    if places[a.id] and places[a.id]~=a.region_id or sites[a.region_id] and sites[a.region_id]~=a.id then return end
                    if not places[a.id] then total=total+1 end
                    if p.before.recipient==0 then empty=true end
                    places[a.id],sites[a.region_id]=a.region_id,a.id
                end
            end
        end
    end
    return total,empty
end

function M.read(w,v)
    local l,p=v.line,v.person
    local reg=w.civilization.figures
    if not (reg and type(reg.events)=="table" and reg.lines[v.line_index]==l and l.people[v.person_index]==p) then return end
    for i,other in ipairs(reg.lines) do
        if i~=v.line_index and (other.id==l.id or other.settlement_id==l.settlement_id) then return end
    end
    local _,parent_of=Kin.links(l,w.meta.year)
    local j=parent_of(v.person_index)
    local parent=j and l.people[j]
    if not parent or type(parent.name)~="string" or parent.name=="" or parent.name==p.name or not birth(reg,l,p) then return end
    local site=home(w,l)
    if not site or p.birth_year<=site.year then return end
    if parent.birth_year and birth(reg,l,parent) then
        local e=food_recovery(w,l,parent.birth_year,p.birth_year)
        if e then
            local who=site.subsistence=="pastoral" and "пастбищникам" or "поселению"
            local close=p.birth_year==e.first_full.year and "В год рождения ребёнка и год спустя хватило."
                or "К рождению ребёнка еды хватало уже второй год."
            return ("%s рождается в %d-м, %s в %d-м. В год рождения родителя %s не хватало еды. %s"):
                format(parent.name,parent.birth_year,p.name,p.birth_year,who,close)
        end
    end
    local n,empty=suppliers(w,l,p.birth_year)
    if not n or n<2 then return end
    local start,group
    if site.subsistence=="aquatic" then
        start=site.species_id=="filter_feeder" and "Предки отцеживали пищу из воды." or "Предки добывали пищу в воде."
        group=site.species_id=="filter_feeder" and "у фильтраторов" or "в водной общине"
    elseif site.subsistence=="pastoral" then
        start,group="Предки кормились с пастбищ.","у пастбищников"
    else return end
    local count=n==2 and "два других посёлка" or "несколько других посёлков"
    if empty then
        return ("В %d-м %s рождается %s. Еду прислали %s. Перед одной из поставок запас был пуст."):
            format(p.birth_year,group,p.name,count)
    end
    return ("%d-й. %s и %s, родитель и ребёнок. %s В тот год еду прислали %s."):
        format(p.birth_year,parent.name,p.name,start,count)
end

return M
