-- Session-only observation of ordinary predation, plus one sealed optional fact.
-- This does not seed a species, make an individual, grant water or move a group.
local M={MODEL="shaorn:local-feeding-witness-v1"}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function number(n) return finite(n) and n>=0 end
local function positive(n) return number(n) and n>0 end

function M.begin(world,season)
    local p=world.planet
    local o=p.shaorn_origin
    local s=type(o)=="table" and o.last
    -- Only a fresh opt-in with both local stores and a *completed climate
    -- application* for this season. The probe does not consume either store.
    if type(o)~="table" or o.model~="shaorn:pan-water-v1" or o.kind~="salt_pan" or o.seed~=world.meta.seed
        or o.precursor_watch_enabled~=true or o.precursor_observation~=nil
        or type(s)~="table" or s.phase~="open_cooling" or s.season~=season
        or p.climate.current_season_index~=season or p.climate.season_index~=season
        or p.biosphere.current_season_index~=season or s.year~=world.meta.year+1
        or s.tick~=(s.year-1)*4+season or o.home_id==o.pan_id
        or not number(s.fresh_after) or s.fresh_after<.015 or not number(s.raw_after) or s.raw_after<.02 then return end
    return {origin=o,stamp=s,sites={[o.home_id]={},[o.pan_id]={}}}
end

function M.feed(probe,predator,site,pop,prey,stock,share)
    local rows=probe.sites[site]
    local habitat=predator.habitats or {}
    -- A grounded dry-land herbivore, not a renaming of a normal species as
    -- Shaorn. Counts are ordinary wild model biomass, not adult individuals.
    if not rows or predator.role~="herbivore" or predator.extinct
        or type(predator.id)~="string" or type(predator.lineage_id)~="string"
        or not number(habitat.desert) or habitat.desert<.50
        or not number(habitat.grassland) or habitat.grassland<.55
        or not number(pop) or pop<.35
        or prey.role~="producer" or type(prey.id)~="string"
        or not positive(stock) or not positive(share) or share>stock then return end
    local row=rows[predator.id]
    if not row then
        row={species_id=predator.id,lineage_id=predator.lineage_id,biomass=pop,shares={}}
        rows[predator.id]=row
    end
    local prior=row.shares[prey.id]
    if prior and prior.stock==stock then prior.paid=prior.paid+share
    else row.shares[prey.id]={stock=stock,paid=share} end
end

local function strongest(row,losses,by_id,site)
    local out
    for prey_id,share in pairs(row.shares) do
        local prey=by_id[prey_id]
        local all=losses[prey_id] and losses[prey_id][site]
        local after=prey and prey.populations[site]
        -- The old engine clips total depletion at zero. Don't attribute a
        -- particular predator's booked share when that cap was exceeded.
        if number(all) and all<=share.stock and share.paid<=all and share.paid>=.001
            and number(after) and after==share.stock-all
            and (not out or share.paid>out.paid or (share.paid==out.paid and prey_id<out.prey_id)) then
            out={region_id=site,prey_id=prey_id,prey_before=share.stock,
                prey_after=after,total_prey_debit=all,paid=share.paid,wild_biomass=row.biomass}
        end
    end
    return out
end

function M.finish(world,probe,losses,by_id)
    local o,s=probe.origin,probe.stamp
    if world.planet.shaorn_origin~=o or o.last~=s or o.precursor_observation~=nil then return end
    local home,pan=probe.sites[o.home_id],probe.sites[o.pan_id]
    local chosen
    for species_id,h in pairs(home) do
        local q=pan[species_id]
        if q and q.lineage_id==h.lineage_id then
            local paid_a=strongest(h,losses,by_id,o.home_id)
            local paid_b=strongest(q,losses,by_id,o.pan_id)
            if paid_a and paid_b then
                local score=paid_a.paid+paid_b.paid
                if not chosen or score>chosen.score or (score==chosen.score and species_id<chosen.species_id) then
                    chosen={version=1,model=M.MODEL,year=s.year,season=s.season,tick=s.tick,
                        species_id=species_id,lineage_id=h.lineage_id,score=score,home=paid_a,pan=paid_b,
                        potable_after_evaporation=s.fresh_after,saline_after_evaporation=s.raw_after}
                end
            end
        end
    end
    o.precursor_observation=chosen
end
return M
