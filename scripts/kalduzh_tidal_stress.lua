-- No tide or disaster is invented here. Buffer only the part of the ordinary
-- consumer habitat loss that exceeds its measured mean-climate baseline.
local Fit=require "scripts.species_habitat_fit"
local M={EVENT_ID="k2-origin-tidal-stress-v1",SEASONS=4,OFFER_MIN=.015}
local SPECIES_ID="kalduzh_precursor"
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function origin_site(world)
    local p=world.planet
    local o=p.kalduzh_origin
    if type(o)~="table" or o.version~=1 or o.model~="k2:experimental-timeline-v1" or o.kind~="tidal"
        or o.site==o.shelter or not p.map.regions[o.shelter] or type(o.witness)~="table" then return end
    local site=p.map.regions[o.site]
    if site and site.biome=="ocean" then return o.site,site end
end

local function excess(species,region,fit)
    local temp,moisture=region.climate_mean_temperature,region.climate_mean_moisture
    if not finite(temp) or not finite(moisture) then return 0 end
    return math.max(0,Fit.fitness(species,region,temp,moisture)-fit)
end

function M.measure(world)
    local site,r=origin_site(world)
    if not site or not finite(r.temperature) or not finite(r.moisture) then return end
    for _,s in ipairs(world.planet.biosphere.species) do
        if s.id==SPECIES_ID and s.lineage_id==SPECIES_ID and not s.extinct then
            local population=s.populations[site]
            if not finite(population) or population<=.05 then return end
            -- Access to a refuge is not proof of a localized viable colony.
            for index,n in ipairs(s.populations) do if index~=site and n>.0001 then return end end
            return site,s,population,excess(s,r,Fit.fitness(s,r))
        end
    end
end

function M.season(world)
    local r=world.creator and world.creator.kalduzh_tidal_stress
    if type(r)~="table" or r.version~=1 or r.event_id~=M.EVENT_ID or r.choice~="buffer_stress"
        or r.species_id~=SPECIES_ID or r.lineage_id~=SPECIES_ID or not finite(r.remaining)
        or r.remaining<1 or r.remaining>M.SEASONS or r.remaining~=math.floor(r.remaining)
        or not finite(r.avoided_mortality) then return end
    -- Count actual seasonal simulation steps even if the rough spell ends.
    r.remaining=r.remaining-1
    if r.region_id==origin_site(world) then return r end
end

function M.relief(receipt,species,region,fit,population,scale)
    -- Same mortality coefficient as the consumer step; never remove
    -- permanent mismatch, background mortality, hunger or competition.
    local loss=excess(species,region,fit)*.045*.40
    receipt.avoided_mortality=receipt.avoided_mortality+population*loss*scale
    receipt.mortality_measured=true
    return loss
end
return M
