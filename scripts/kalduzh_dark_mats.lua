-- Isolated stock, not part of the surface species, food or biomass indexes.
-- K2's heat/substrate model stands for a chemical resource flux, not a
-- claim that heat alone is food. Capacity and stock are simulation units.
local M={CAPTURE_ID="k2-origin-capture-v1",CAPTURE_SEASONS=4}
local MODEL="k2:experimental-timeline-v1"
local FLUX_MODEL="k2:local-chemical-supply-v1"
local PRECURSOR_MODEL="k2:deep-precursor-v1"
local MICROSHIELD_ID="kalduzh_microshield"
local LOW_STOCK,LOW_SEASONS=.30,12
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function unit(n) return finite(n) and n>=0 and n<=1 end
local function subglacial_origin(world)
    local p=world.planet
    local o=p and p.kalduzh_origin
    if type(o)=="table" and o.version==1 and o.kind=="subglacial" and o.model==MODEL
        and o.site~=o.shelter and p.map.regions[o.site] then return o end
end

-- Pure estimate for one screened site, not an occupied stock. Flux is
-- profile-wide in v1; salts and the climate screen belong to this region.
function M.initial_supply(site,evidence)
    if not finite(site) or site<1 or site~=math.floor(site) then return nil end
    if type(evidence)~="table" or evidence.region_id~=site or evidence.window_id~="test:tick:0"
        or not unit(evidence.deep_heat) or not unit(evidence.substrate) or not unit(evidence.salts)
        or not unit(evidence.flux) or evidence.flux~=evidence.deep_heat*evidence.substrate
        or evidence.flux<.30 or evidence.salts<.24 or evidence.salts>.66 then
        return nil
    end
    local capacity=.5+evidence.flux*2.5
    local stock=capacity*.18
    return {region_id=site,salts=evidence.salts,flux=evidence.flux,
        capacity=capacity,stock=stock,can_start=stock>=.25}
end

-- Only called while preparing a freshly screened inactive slot.
function M.seed(world,evidence)
    local o=subglacial_origin(world)
    if not o or world.meta.year~=0 or o.dark_mats~=nil or o.deep_precursor~=nil then return false,"dark_mats_origin_unavailable" end
    local supply=M.initial_supply(o.site,evidence)
    if not supply then return false,"dark_mats_source_unavailable" end
    local capacity=supply.capacity
    o.dark_mats={
        version=1,model=FLUX_MODEL,region_id=o.site,
        source={window_id=evidence.window_id,deep_heat=evidence.deep_heat,substrate=evidence.substrate,
            salts=evidence.salts,initial_flux=evidence.flux},
        current_flux=evidence.flux,capacity=capacity,stock=supply.stock
    }
    -- A valid niche can support the primary stock without yet storing
    -- enough food to start the consumer. Its only site is the source;
    -- a route to shelter is not a census or a second source of food.
    if supply.can_start then
        o.deep_precursor={
            version=1,model=PRECURSOR_MODEL,id="kalduzh_deep_precursor",region_id=o.site,
            population=.12,capacity=math.min(1,capacity*.45),last_consumed=0,
            adaptation={version=1,low_food_seasons=0}
        }
    end
    return true
end

local DESTINATION_MODEL="k2:unoccupied-mat-stock-v1"

-- Empty destination: initialization is part of the fresh slot transaction,
-- never a side effect of loading, the season forecast, or the simulation tick.
function M.seed_destination(world,pair)
    local o=subglacial_origin(world)
    if not o or world.meta.year~=0 or o.dark_mats_target~=nil or not o.deep_precursor
        or type(pair)~="table" or type(pair.source)~="table" or type(pair.target)~="table"
        or pair.source.region_id~=o.site or pair.target.region_id~=o.shelter
        or pair.first_tick~=0 or pair.last_tick~=9 then return false end
    local target=pair.target
    local source=o.dark_mats
    local region=world.planet.map.regions[o.shelter]
    if not region or not source or not unit(target.flux) or target.flux~=source.current_flux
        or not unit(target.salts) or target.salts<.24 or target.salts>.66
        or target.capacity~=.5+target.flux*2.5 or target.stock~=target.capacity*.18
        or target.stock<.25 or not target.can_start then return false end
    o.dark_mats_target={version=1,model=DESTINATION_MODEL,region_id=o.shelter,
        initial_flux=target.flux,current_flux=target.flux,
        salts=target.salts,capacity=target.capacity,stock=target.stock}
    return true
end

local function destination(world,o)
    local d=o.dark_mats_target
    if type(d)=="table" and d.version==1 and d.model==DESTINATION_MODEL
        and d.region_id==o.shelter and world.planet.map.regions[d.region_id]
        and unit(d.initial_flux) and d.initial_flux>=.30 and unit(d.current_flux)
        and unit(d.salts) and d.salts>=.24 and d.salts<=.66
        and d.capacity==.5+d.initial_flux*2.5 and finite(d.stock)
        and d.stock>=0 and d.stock<=d.capacity then return d end
end

-- A stock at the target is not a consumer census, a live access test, or a
-- journey receipt. Return only supply fields, never a mutable simulation ref.
function M.destination_supply(world)
    local o=subglacial_origin(world)
    local d=o and destination(world,o)
    if d then return {region_id=d.region_id,stock=d.stock,capacity=d.capacity} end
end

local Dispersal=require "scripts.kalduzh_dispersal"
local Reserve=require "scripts.kalduzh_reserve"

function M.enable_dispersal(world,profile)
    local o=subglacial_origin(world)
    local d=o and destination(world,o)
    if world.meta.year~=0 or not d or o.deep_dispersal then return end
    Dispersal.prepare(world.planet,o,d,profile)
end

local function mats(o)
    local m=o and o.dark_mats
    if type(m)=="table" and m.version==1 and m.model==FLUX_MODEL and m.region_id==o.site
        and type(m.source)=="table" and unit(m.source.initial_flux) and unit(m.current_flux)
        and finite(m.capacity) and m.capacity>0 and m.capacity<=3
        and finite(m.stock) and m.stock>=0 and m.stock<=m.capacity then return m end
end

local function precursor(o,m)
    local c=o.deep_precursor
    if type(c)=="table" and c.version==1 and c.model==PRECURSOR_MODEL and c.id=="kalduzh_deep_precursor"
        and c.region_id==m.region_id and finite(c.capacity) and c.capacity>0 and c.capacity<=1
        and finite(c.population) and c.population>=0 and c.population<=c.capacity then return c end
end

function M.capture_site(world)
    local o=subglacial_origin(world)
    local m=mats(o)
    local c=m and precursor(o,m)
    if c and c.population>=.0005 and m.stock>=.25 then return o.site,m.stock,c.population end
end

local function active_capture(world,o)
    local r=world.creator and world.creator.kalduzh_capture
    if type(r)=="table" and r.version==1 and r.event_id==M.CAPTURE_ID and
        r.choice=="boost_capture" and r.region_id==o.site and finite(r.remaining)
        and r.remaining>0 and r.remaining<=M.CAPTURE_SEASONS and r.remaining==math.floor(r.remaining)
        and finite(r.consumed) and finite(r.extra_consumed) then return r end
end

local function capture_receipt(boost,intake,base)
    if boost then
        boost.consumed=boost.consumed+intake
        -- Local delta against normal appetite at the same population,
        -- not a statement about another world's later survival.
        boost.extra_consumed=boost.extra_consumed+(intake-base)
    end
end

local function adaptation(c)
    local a=c.adaptation
    if type(a)=="table" and a.version==1 and finite(a.low_food_seasons)
        and a.low_food_seasons>=0 and a.low_food_seasons<=LOW_SEASONS
        and a.low_food_seasons==math.floor(a.low_food_seasons) then return a end
end

local function valid_morph(f,c)
    return type(f)=="table" and f.version==1 and f.id==MICROSHIELD_ID
        and f.region_id==c.region_id and finite(f.population) and f.population>=0
        and f.population<=c.population and finite(f.cumulative_birth) and f.cumulative_birth>=0
        and (f.stage=="founded" or f.stage=="inherited")
end

local function feed_cohorts(world,c,f,m,boost)
    local plain=c.population-f.population
    local stock=m.stock
    -- Improved retention is strongest only in scarcity. In abundance both
    -- have the same capture rate but the microshields still cost maintenance.
    local poor=math.max(0,math.min(1,(.36-stock)/.06))
    local half_stock=.28-.10*poor
    local want_plain=plain*.26*.25*stock/(stock+.28)
    local want_micro=f.population*.26*.25*stock/(stock+half_stock)
    local request=want_plain+want_micro
    local base=math.min(stock,request)
    local intake=boost and math.min(stock,request*1.30) or base
    local micro_intake=request>0 and intake*(want_micro/request) or 0
    m.stock=stock-intake
    c.last_consumed,f.last_consumed=intake,micro_intake
    capture_receipt(boost,intake,base)
    -- Same total crowding term; neither cohort gets a second habitat cap.
    local birth_rate=.54*(1-c.population/c.capacity)
    local micro_birth=micro_intake*birth_rate
    local next_plain=plain+(intake-micro_intake)*birth_rate-plain*.045*.25
    local next_micro=f.population+micro_birth-f.population*.056*.25
    local total=next_plain+next_micro
    if total<.0005 then
        c.population,f.population=0,0
    else
        local fit=math.min(1,c.capacity/total)
        c.population,f.population=math.min(c.capacity,total),next_micro*fit
        -- No whole-colony extinction threshold on the small new cohort.
        -- Do not count the founder split as its own inherited offspring.
        if micro_birth>0 and f.population>0 then
            f.cumulative_birth=f.cumulative_birth+micro_birth*fit
            if f.stage=="founded" then
                f.stage="inherited"
                f.first_inherited_year=world.meta.year+1
                f.first_inherited_season=world.planet.climate.current_season_index
            end
        end
    end
    return intake
end

-- Preserve the exact existing arithmetic for all unbranched colonies,
-- including previous saves that have no adaptation opt-in.
local function feed(world,o,m,boost)
    local c=precursor(o,m)
    if not c then return end
    local a=adaptation(c)
    if a and valid_morph(c.microshield,c) then return feed_cohorts(world,c,c.microshield,m,boost) end
    local stock=m.stock
    local demand=c.population*.26*.25
    local available=demand*m.stock/(m.stock+.28)
    local base=math.min(m.stock,available)
    local intake=boost and math.min(m.stock,available*1.30) or base
    m.stock=m.stock-intake
    c.last_consumed=intake
    capture_receipt(boost,intake,base)
    local births=intake*.54*(1-c.population/c.capacity)
    local deaths=c.population*.045*.25
    local w=o.supply_work
    if type(w)=="table" and w.perishable then
        local extra=Reserve.deep_feed(world,c,m,intake,deaths,.54*(1-c.population/c.capacity))
        if extra>0 then
            c.last_consumed=intake+extra
            births=(intake+extra)*.54*(1-c.population/c.capacity)
        end
    end
    local next_population=c.population+births-deaths
    if a and not c.microshield then
        a.low_food_seasons=c.population>0 and stock>0 and stock<LOW_STOCK
            and math.min(LOW_SEASONS,a.low_food_seasons+1) or 0
        if a.low_food_seasons>=LOW_SEASONS and births>0 and next_population>c.population
            and next_population>=.0005 then
            local split=births*.20
            c.microshield={version=1,id=MICROSHIELD_ID,region_id=c.region_id,
                population=split,founder_birth=split,cumulative_birth=0,last_consumed=0,
                stage="founded",origin_year=world.meta.year+1,
                origin_season=world.planet.climate.current_season_index}
        end
    end
    c.population=next_population>=.0005 and math.min(c.capacity,next_population) or 0
    return intake
end

local function grow_stock(m,flux)
    local growth=m.stock*.40*flux*(1-m.stock/m.capacity)
    local turnover=m.stock*.085
    m.stock=math.max(0,math.min(m.capacity,m.stock+(growth-turnover)*.25))
end

-- Only a real Biosphere season consumes one slot of the existing effect.
-- A depleted colony or vanished mats cannot extend the window.
function M.season(world)
    local o=subglacial_origin(world)
    if not o then return end
    local boost=active_capture(world,o)
    if boost then boost.remaining=boost.remaining-1 end
    local d=destination(world,o)
    if d then grow_stock(d,math.min(d.initial_flux,d.current_flux)) end
    local m=mats(o)
    if not m then return end
    grow_stock(m,math.min(m.source.initial_flux,m.current_flux))
    local intake=feed(world,o,m,boost)
    if d and o.deep_dispersal then
        local c=precursor(o,m)
        local f=c and c.microshield
        local inherited_mass=c and valid_morph(f,c) and f.population or 0
        Dispersal.season(world,o,m,d,c,inherited_mass)
    end
    if boost and boost.remaining==0 and intake~=nil then
        boost.final_intake=intake
        boost.final_season=world.planet.climate.current_season_index
    end
end
return M
