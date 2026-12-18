-- Historical costume is a visual reconstruction, not another stored trait.
-- Society capabilities never establish ownership or a person's occupation.
local Civic=require "scripts.civic_technology_rules"
local Technology=require "scripts.technology"
local M={}
local stages={
    tools={level=1,kit=1,material="local_stock"},
    agriculture={level=2,kit=2,material="worked_stock"},
    managed_filtration={level=2,kit=2,material="worked_stock"},
    seasonal_ranges={level=2,kit=2,material="worked_stock"},
    metallurgy={level=3,kit=3,material="metal_available"},
    urbanism={level=4,kit=3,material="metal_available"},
}
local function natural(n) return type(n)=="number" and n%1==0 and n>=1 and n<math.huge end
local function shape(b)
    if type(b)~="table" or b.v~=1 then return end
    if b.kind=="filter_swimmer" or b.f=="filter_a" or b.f=="filter_b" then return 1 end
    if b.f=="grazer_a" or b.f=="grazer_b" then return 2 end
    -- Flat burrower only. Multipart plans have different bearing surfaces.
    if b.s=="burrower" and b.f=="burrow" and b.kind==nil and b.parts==nil then return 3 end
    -- Flat fronds have a single known load-bearing base. Rosette/canopy
    -- plans need dedicated anchors instead of inheriting this overlay.
    if b.f=="plant" and b.kind==nil and b.parts==nil then return 4 end
end

-- A dated chapter is resolved by its original ID, not by the active
-- world year. Ordinary life views clip to death or the last known trace.
function M.date(w,line,p,event_id)
    if not (w and w.meta and natural(w.meta.year) and line and p and natural(p.first_seen)) then return end
    if event_id~=nil then
        local match
        for _,e in ipairs(w.chronicle.entries) do
            if e.id==event_id then
                if match then return end
                match=e
            end
        end
        if not (match and match.society_id==line.society_id and natural(match.year)
            and match.year>=p.first_seen and match.year<=w.meta.year
            and (not p.death_year or match.year<=p.death_year)
            and (not line.untraced or match.year<line.untraced)) then return end
        return {year=match.year,id=match.id}
    end
    if natural(p.death_year) then return {year=p.death_year} end
    if p.status=="untraced" or line.untraced then return {year=p.first_seen} end
    if p.status=="resident" then return {year=w.meta.year,live=true} end
end
local function as_of(e,when,first)
    if not (natural(e.id) and natural(e.year) and e.year>=first) then return false end
    return e.year<when.year or e.year==when.year and (when.live or natural(when.id) and e.id<=when.id)
end

function M.resolve(w,line,p,when)
    if not (w and line and p and when and natural(when.year)
        and (not when.live or when.year==w.meta.year) and natural(p.first_seen) and when.year>=p.first_seen
        and when.year<=w.meta.year and (not p.death_year or when.year<=p.death_year)
        and (not line.untraced or when.year<line.untraced)
        and line.founding and line.founding.version==1 and natural(line.origin_year)
        and line.founding.year==line.origin_year and line.founding.society_id==line.society_id
        and line.founding.settlement_id==line.settlement_id and line.species_id==p.species_id
        and p.lineage_id==line.id and p.portrait and p.portrait.v==1) then return end
    local form=shape(line.portrait_base)
    if not form then return end
    local society
    for _,s in ipairs(w.civilization.societies) do
        if s.id==line.society_id then
            if society then return end
            society=s
        end
    end
    if not (society and society.species_id==line.species_id and society.origin_year==line.origin_year) then return end
    local facts={}
    for i,tech in ipairs(Civic.list) do
        local id,name=Civic.native_outcome(society,tech)
        if society.technologies and society.technologies[i]==id then facts[name]=stages[id] end
    end
    local best,fact,mechanical
    local eras=Technology.eras()
    local t=society.technology
    for _,e in ipairs(w.chronicle.entries) do
        if e.source=="civilization" and e.society_id==society.id and e.region_id==0
            and as_of(e,when,line.origin_year) then
            local proof=e.kind=="technology" and facts[e.detail]
            if proof and (not best or proof.level>best.level) then best,fact=proof,e end
            if e.kind=="era_transition" and e.detail==eras[1].name.." → "..eras[2].name then
                for _,h in ipairs(t and t.history or {}) do
                    if h.era==1 and h.year==e.year and h.name==eras[2].name then mechanical=e;break end
                end
            end
        end
    end
    if not best then return end
    local use_machines=mechanical and best.kit==3
    return {form=form,kit=use_machines and 4 or best.kit,material=best.material,
        source=use_machines and mechanical.id or fact.id,material_source=fact.id,
        year=when.year,style=use_machines and eras[2].name or fact.detail}
end
return M
