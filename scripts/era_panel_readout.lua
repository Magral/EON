-- Presentation only: a tracked era, recorded capabilities and the next
-- named stage are different claims. An estimate never becomes a discovery.
local CivicTech=require "scripts.civic_technology_rules"
local Technology=require "scripts.technology"
local M={}
local function known_labels()
    local out={}
    for _,tech in ipairs(CivicTech.list) do out[tech.id]=tech.name end
    for _,profile in pairs(CivicTech.subsistence) do
        if profile.innovation then out[profile.innovation]=profile.technology end
    end
    return out
end
local labels=known_labels()
function M.mastered(v)
    local opened=v.technologies or {}
    for i=#opened,1,-1 do
        if labels[opened[i]] then return opened[i],labels[opened[i]] end
    end
end
function M.read(v,t,eras,materials,population)
    local stage=t.era+1
    local record=t.history or {}
    local year
    for i=#record,1,-1 do
        if record[i].era==t.era and type(record[i].year)=="number" then year=record[i].year; break end
    end
    local _,mastered=M.mastered(v)
    local next_stage=eras[stage+1]
    local out={stage=stage,current=eras[stage],year=year,mastered=mastered,next_stage=next_stage}
    if not next_stage then return out end
    local next_tool=(t.era==0 and CivicTech.next(v)) or nil
    if next_tool then
        local _,name=CivicTech.native_outcome(v,next_tool)
        out.target={kind="tech",name=name,
            knowledge=v.knowledge or 0,needed_knowledge=next_tool.knowledge,
            materials=materials or 0,needed_materials=next_tool.materials}
        out.target.requirements={
            {key="knowledge",value=out.target.knowledge,needed=out.target.needed_knowledge,
                met=out.target.knowledge>=out.target.needed_knowledge},
            {key="materials",value=out.target.materials,needed=out.target.needed_materials,
                met=out.target.materials>=out.target.needed_materials}
        }
    else
        -- Era zero has no research quota. At later tiers this number is
        -- research only, not a percent-complete estimate of the transition.
        out.target={kind="era",name=next_stage.name,
            research=t.era>0 and t.progress or nil,requirements=Technology.requirements(v,t,population)}
    end
    return out
end
return M
