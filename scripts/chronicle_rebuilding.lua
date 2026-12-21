-- Civic lifecycle evidence, not a population graph or a scene invented
-- from the current state. "Rebuilding" is the beginning, not completion.
local M={}
local stable="устойчивое снабжение и стабильность"
local causes={
    ["голод"]="пищи не хватало",
    ["разрушение среды"]="среда вокруг поселений была нарушена",
    ["загрязнение"]="поселения жили в загрязнённой среде",
    ["энергетический кризис"]="продолжался энергетический кризис",
    ["социальная нестабильность"]="общество теряло устойчивость",
    ["сокращение населения"]="число жителей сократилось",
}
local function natural(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function occurrence(h,e)
    if type(e)~="table" or e.source~="lifecycle" or e.region_id~=0 or not natural(e.id)
        or not natural(e.year) or type(e.society_id)~="string" or e.society_id=="" then return end
    local entry
    for _,x in ipairs(h.entries) do
        if type(x)=="table" and x.id==e.id then
            if entry or x~=e then return end
            entry=x
        end
    end
    if not entry then return end
    local native
    for _,x in ipairs(h.lifecycle_events) do
        if type(x)=="table" and x.year==e.year and x.kind==e.kind and x.civilization_id==e.society_id then
            if native or x.detail~=e.detail then return end
            native=x
        end
    end
    return native
end
-- Require adjacency in both journals. Missing older cards are fine for the
-- initial chapter; a missing intermediate state must not invent a sequel.
local function adjacent(h,e,direction)
    local nearest,ties
    for _,x in ipairs(h.lifecycle_events) do
        if type(x)=="table" and x.civilization_id==e.society_id then
            if not natural(x.year) or (x.year==e.year and x.kind~=e.kind) then return end
            local gap=(x.year-e.year)*direction
            if gap>0 then
                if not nearest or gap<nearest then nearest,ties=gap,1
                elseif gap==nearest then ties=ties+1 end
            end
        end
    end
    if not nearest or ties~=1 then return end
    local match
    for _,x in ipairs(h.entries) do
        if type(x)=="table" and x.society_id==e.society_id and
            (x.source=="lifecycle" or x.source=="civilization" and x.kind=="collapse") then
            if not natural(x.year) or not natural(x.id) then return end
            local gap=(x.year-e.year)*direction
            if gap==0 and x~=e then return end
            if gap>0 and gap<=nearest then
                if gap<nearest or match or (x.id-e.id)*direction<=0 then return end
                match=x
            end
        end
    end
    if match and occurrence(h,match) then return match end
end

local function describe_pressure(e)
    if type(e.detail)~="string" then return end
    local ordered,seen,keys={},{},{}
    for key in e.detail:gmatch("[^,]+") do
        key=key:gsub("^%s+",""):gsub("%s+$","")
        if not causes[key] or seen[key] then return end
        ordered[#ordered+1]=causes[key];seen[key]=true;keys[#keys+1]=key
    end
    if #ordered==0 or table.concat(keys,", ")~=e.detail then return end
    return ordered[1],#ordered
end
local function rebuilding_origin(h,e)
    if e.kind~="rebuilding" or e.detail~=stable then return end
    local prior=adjacent(h,e,-1)
    if not prior or prior.kind~="decline" or prior.year>e.year-5
        or e.related_id and e.related_id~=prior.id then return end
    local why,count=describe_pressure(prior)
    if why then return prior,why,count end
end

local function sequel(earlier,later)
    if not (later and later~=earlier and later.year>earlier.year and later.id>earlier.id
        and (not later.related_id or later.related_id==earlier.id)) then return end
    local years=later.year-earlier.year
    if later.kind=="flourishing" and later.detail==stable and years>=5 then return true end
    if later.kind=="decline" and years>=3 and describe_pressure(later) then return true end
end

local function interval(n)
    local small={[5]="пять",[6]="шесть",[7]="семь",[8]="восемь",[9]="девять",[10]="десять"}
    local band=n%100
    local last=n%10
    local unit=(band<11 or band>14) and (last==1 and "год" or last>=2 and last<=4 and "года") or "лет"
    return (small[n] or tostring(n)).." "..unit
end

function M.read(w,e)
    local h=w and w.chronicle
    if not (type(h)=="table" and type(h.entries)=="table" and type(h.lifecycle_events)=="table"
        and type(e)=="table" and (e.kind=="rebuilding" or e.kind=="flourishing" or e.kind=="decline") and w.meta
        and natural(w.meta.year) and natural(e.year) and e.year<=w.meta.year and occurrence(h,e)) then return end
    if e.kind=="rebuilding" then
        if e.detail~=stable then return end
        local prior,why,count=rebuilding_origin(h,e)
        local opening=""
        if prior then
            local line=count==1 and "В %d-м летопись отметила упадок: %s. "
                or "В %d-м общество переживало упадок. Одна из отмеченных причин: %s. "
            opening=line:format(prior.year,why)
        end
        local later=prior and adjacent(h,e,1)
        if not (sequel(e,later) and later.year<=w.meta.year and adjacent(h,later,-1)==e) then later=nil end
        return {kind=e.kind,title="Началось восстановление",previous=prior,next=later,
            body=opening..("К %d-му году общество пять лет подряд сохраняло устойчивость, а снабжение держалось. Тогда началось восстановление."):format(e.year)}
    end

    local earlier=adjacent(h,e,-1)
    if not (earlier and rebuilding_origin(h,earlier) and sequel(earlier,e) and adjacent(h,earlier,1)==e) then return end
    local opening=("В %d-м общество начало оправляться от упадка. "):format(earlier.year)
    local elapsed=interval(e.year-earlier.year)
    if e.kind=="flourishing" then
        local endline=e.year-earlier.year<=10 and "Через %s, в %d-м, летопись уже отметила расцвет."
            or "Лишь в %d-м летопись отметила расцвет. С начала восстановления прошло %s."
        local body=e.year-earlier.year<=10 and endline:format(elapsed,e.year) or endline:format(e.year,elapsed)
        return {kind=e.kind,title="От упадка к расцвету",previous=earlier,body=opening..body}
    end
    local why,count=describe_pressure(e)
    local endline=count==1 and ("В %d-м упадок вернулся: %s."):format(e.year,why)
        or ("В %d-м упадок вернулся. Одна из отмеченных причин: %s."):format(e.year,why)
    return {kind=e.kind,title="Упадок вернулся",previous=earlier,body=opening..endline}
end
-- An illustration of the site today is not proof of where the civic crisis
-- happened. Use only a retained founding and a living town of that exact
-- society at that site; never borrow a later successor or another settlement.
function M.present_site(w,e)
    local h=w and w.chronicle
    local c=w and w.civilization
    local map=w and w.planet and w.planet.map
    local year=w and w.meta and w.meta.year
    if not (type(h)=="table" and type(h.entries)=="table" and type(h.lifecycle_events)=="table"
        and type(c)=="table" and type(c.societies)=="table" and type(c.settlements)=="table"
        and type(map)=="table" and type(map.regions)=="table" and natural(year) and type(e)=="table"
        and (e.kind=="rebuilding" or e.kind=="decline") and occurrence(h,e) and e.year<=year) then return end
    local society
    for _,v in ipairs(c.societies) do
        if type(v)=="table" and v.id==e.society_id then
            if society then return end
            society=v
        end
    end
    if not (society and society.extinct==false and type(society.population)=="number"
        and society.population>0 and society.population<math.huge and natural(society.origin_year)
        and society.origin_year<e.year) then return end
    local origin,anchor
    for _,entry in ipairs(h.entries) do
        if type(entry)=="table" and entry.source=="civilization" and entry.kind=="founding"
            and entry.society_id==society.id then
            if origin then return end
            origin=entry
            anchor=require("scripts.society_origin").read(entry)
            if not (anchor and natural(entry.id) and entry.id<e.id
                and anchor.year==society.origin_year and anchor.species_id==society.species_id) then return end
        end
    end
    if not anchor then return end
    local town
    for _,t in ipairs(c.settlements) do
        if type(t)=="table" and t.region_id==anchor.region_id and type(t.population)=="number" and t.population>0 then
            if town or t.civilization_id~=society.id or t.population>=math.huge then return end
            town=t
        end
    end
    if not (town and type(town.id)=="string" and town.id~="") then return end
    local entry=map.regions[anchor.region_id]
    if type(entry)~="table" or entry.id~=anchor.region_id then return end
    local region=require("scripts.chronicle_art").habitat_region(w,entry)
    if not region then return end
    return {region=region,year=year,founding_id=origin.id,settlement_id=town.id}
end

function M.subject(w,e)
    local recorded=e.subject_name
    if type(recorded)~="string" or recorded=="" then return e.title end
    -- Use the same names as other archive text, but never replace a different
    -- archived name with today's. This is display normalization, not renaming.
    for _,v in ipairs(w.civilization.societies or {}) do
        if v.id==e.society_id and v.name==recorded then
            return require("scripts.species_names").society(w,v) or recorded
        end
    end
    return recorded
end
return M
