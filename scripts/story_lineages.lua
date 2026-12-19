local SpeciesNames=require "scripts.species_names"
-- Read immutable origin records, not the current, possibly mutated traits.
local M={}
local function index(log)
    local by_actor={}
    for _,change in ipairs(log or {}) do
        if change.year and change.species_id and change.trait and change.to then
            local key=change.year.."/"..change.species_id
            local row=by_actor[key] or {}
            row[change.trait]=change.to
            by_actor[key]=row
        end
    end
    return by_actor
end

local comparisons={
    {key="thermal_optimum",subject="ему",up="лучше подходит более тёплая среда",
        down="лучше подходит более прохладная среда",weight=3},
    {key="moisture_optimum",subject="ему",up="лучше подходит более влажная среда",
        down="лучше подходит более сухая среда",weight=2}
}

function M.pages(bio,profiles,seed)
    local records=index(bio.mutation_log)
    local pages={}
    for _,e in ipairs(bio.speciation_log or {}) do
        local parent,child=profiles[e.parent_species_id],profiles[e.child_species_id]
        if parent and child and e.region_ids and e.region_ids[1] then
            local context=records[e.year.."/"..parent.id] or {}
            local f={id="origin/"..child.id,year=e.year,where=e.region_ids[1],subject=parent.id,
                axis="lineage/"..parent.id,
                participants={{id=parent.id,species=parent},{id=child.id,species=child}},
                acts={{subject="@group",verb="дала",object="начало новому виду",source="speciation_log"}},
                before=context,after=e,scales=comparisons,reason=e.reason}
            pages[#pages+1]={id=f.id,region=f.where,year=e.year,raw=e,observation=f,
                before={},after={},was=seed~=nil and SpeciesNames.display(seed,parent) or parent.name,
                now=seed~=nil and SpeciesNames.display(seed,child) or child.name,
                measurements="Область возникновения   ·   "..table.concat(e.region_ids,", ")}
        end
    end
    return pages
end
return M
