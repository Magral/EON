-- Optional K2 food allocation experiment. A reserved ration is a resource
-- debit, not an adult, a job, civilization, storage lifetime, or proof of reason.
local Tidal=require "scripts.kalduzh_tidal_stress"
local DarkMats=require "scripts.kalduzh_dark_mats"
local Reserve=require "scripts.kalduzh_reserve"
local Practice=require "scripts.kalduzh_practice"
local M={}
local MODEL="k2:local-supply-v1"
-- Design calibration: two seasons at 20/100 biomass × .26 uptake / 4.
-- The minimum donor does not convert an organism into a counted individual.
local RATION, DONOR_MIN=20/100*.26/4,.25
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
local function positive(n) return finite(n) and n>0 end

local function origin(world)
    local p=type(world)=="table" and world.planet
    local o=p and p.kalduzh_origin
    if type(o)~="table" or o.version~=1 or o.model~="k2:experimental-timeline-v1"
        or (o.kind~="tidal" and o.kind~="subglacial")
        or o.site==o.shelter or not p.map.regions[o.site] or not p.map.regions[o.shelter] then return end
    return o
end

local function work(o)
    local w=o and o.supply_work
    if type(w)=="table" and w.version==1 and w.model==MODEL
        and w.kind==o.kind and w.region_id==o.site and finite(w.paid)
        and w.paid%1==0 and w.paid>=0 and w.paid<=2 and w.reserve==w.paid*RATION then return w end
end

function M.enable(world,tidal_profile)
    local o=origin(world)
    if not o or world.meta.year~=0 or o.supply_work~=nil then return false end
    if o.kind=="tidal" then
        local region=Tidal.measure(world)
        if region~=o.site then return false end
    elseif not o.deep_precursor or not DarkMats.destination_supply(world)
        or type(o.deep_dispersal)~="table" or o.deep_dispersal.phase~="waiting" then return false end
    local calibration
    if o.kind=="tidal" and type(tidal_profile)=="table" and finite(tidal_profile.water)
        and tidal_profile.water>=0 and tidal_profile.water<=1 and finite(tidal_profile.surface_warmth)
        and tidal_profile.surface_warmth>=0 and tidal_profile.surface_warmth<=1 then
        calibration={version=1,water=tidal_profile.water,surface_warmth=tidal_profile.surface_warmth}
    end
    o.supply_work={version=1,model=MODEL,kind=o.kind,region_id=o.site,paid=0,reserve=0,perishable=Reserve.new(),practice=Practice.new(o.kind,o.site),
        community_enabled=o.kind=="subglacial" or nil,tidal_community_enabled=o.kind=="tidal" or nil,
        tidal_survey_enabled=calibration and true or nil,tidal_survey_calibration=calibration,
        civic_reserve_enabled=o.kind=="subglacial" or nil,
        civic_keeper_enabled=o.kind=="subglacial" or nil}
    return true
end

local function stamp(year,season)
    if finite(year) and year>=1 and year%1==0 and finite(season)
        and season>=1 and season<=4 and season%1==0 then return (year-1)*4+season end
end

local function applied_stamp(world,season)
    local c,b=world.planet.climate,world.planet.biosphere
    local year=(world.meta.year or 0)+1
    if not c or not b or c.current_season_index~=season or c.season_index~=season
        or b.current_season_index~=season or not stamp(year,season) then return end
    return year,stamp(year,season)
end

local function tidal_food(world,o,require_coast)
    local map=world.planet.map
    local site=map.regions[o.site]
    if not site or site.biome~="ocean" then return end
    local coast=false
    for _,id in ipairs(site.neighbors or {}) do
        if map.regions[id] and map.regions[id].biome~="ocean" then coast=true;break end
    end
    if require_coast and not coast then return end
    for _,s in ipairs(world.planet.biosphere.species) do
        if s.id=="cyanobacteria" and s.role=="producer" and not s.extinct
            and type(s.populations)=="table" then
            return s.populations,o.site,s.id,1
        end
    end
end

local function tide_source(world,o)
    local id,donor,amount=Tidal.measure(world)
    if id~=o.site or not finite(amount) or amount<DONOR_MIN then return end
    local mats_in_diet=false
    for _,prey in ipairs(donor.diet or {}) do if prey=="cyanobacteria" then mats_in_diet=true; break end end
    if not mats_in_diet then return end
    return tidal_food(world,o)
end

local function deep_source(world,o,now)
    local d,t,m=o.deep_precursor,o.deep_dispersal,o.dark_mats
    if type(d)~="table" or d.version~=1 or d.model~="k2:deep-precursor-v1"
        or d.id~="kalduzh_deep_precursor" or d.region_id~=o.site or not finite(d.population)
        or d.population<DONOR_MIN or not finite(d.capacity) or d.population>d.capacity then return end
    local f=d.microshield
    if f then
        if type(f)~="table" or f.id~="kalduzh_microshield" or f.region_id~=o.site
            or not finite(f.population) or f.population<0 or d.population-f.population<DONOR_MIN then return end
    end
    if type(t)~="table" or t.version~=1 or t.model~="k2:direct-seasonal-passage-v1"
        or t.from~=o.site or t.to~=o.shelter or t.phase~="settled"
        or not positive(t.population) or not positive(t.last_consumed) or not DarkMats.destination_supply(world) then return end
    local departed,arrived,fed=t.departure,t.arrival,t.sustained
    if type(departed)~="table" or type(arrived)~="table" or type(fed)~="table"
        or (departed.duration~=1 and departed.duration~=2)
        or not positive(departed.mass) or arrived.mass~=departed.mass
        or not positive(fed.mass) or not positive(fed.intake) then return end
    local left,reached,fed_at=stamp(departed.year,departed.season),
        stamp(arrived.year,arrived.season),stamp(fed.year,fed.season)
    if not left or not reached or not fed_at or reached-left~=departed.duration
        or fed_at<=reached or fed_at>now then return end
    if type(m)~="table" or m.version~=1 or m.model~="k2:local-chemical-supply-v1"
        or m.region_id~=o.site or not finite(m.capacity) or not finite(m.stock) or m.stock>m.capacity then return end
    return m,"stock","kalduzh_dark_mats",.25
end

local function receipt_copy(r)
    if type(r)~="table" then return nil end
    return {year=r.year,season=r.season,kind=r.kind,region_id=r.region_id,source_id=r.source_id,
        stock_before=r.stock_before,amount=r.amount,stock_after=r.stock_after}
end

local function matches(r,w)
    if type(r)~="table" or r.kind~=w.kind or r.region_id~=w.region_id
        or r.source_id~=(w.kind=="tidal" and "cyanobacteria" or "kalduzh_dark_mats")
        or r.amount~=RATION or not finite(r.stock_before) or not finite(r.stock_after)
        or r.stock_after~=(r.stock_before-RATION) then return end
    return stamp(r.year,r.season)
end

local function receipts(w)
    if w.paid==0 then return not w.first and not w.second,-1 end
    local a,b=matches(w.first,w),matches(w.second,w)
    if w.paid==1 then return a~=nil and not w.second,a end
    return a~=nil and b~=nil and b>a,b
end

-- Engine entry: after this season's ordinary food use, before its clock is
-- advanced. An ordinary load/preview and the next pending season cannot pay.
function M.season(world,season)
    local o=origin(world)
    local w=work(o)
    if not w then return nil,"not_enabled" end
    local year,when=applied_stamp(world,season)
    if not year then return nil,"wrong_season" end
    local valid,last=receipts(w)
    if not valid then return nil,"invalid_receipts" end
    if when<=last then return nil,"already_paid" end
    local renewing=w.paid==2 and Reserve.renewal_due(world,when)
    if w.paid>=2 and not renewing then return nil,"limit" end
    local stock,key,id,floor
    if o.kind=="tidal" then stock,key,id,floor=tide_source(world,o)
    else stock,key,id,floor=deep_source(world,o,when) end
    if not stock then return nil,"source_unavailable" end
    local before=stock[key]
    if not finite(before) or before-RATION<floor then return nil,"retain_floor" end
    if w.perishable and not Reserve.deposit_allowed(world,when) then return nil,"storage_unavailable" end
    local after=before-RATION
    local r={year=year,season=season,kind=o.kind,region_id=o.site,source_id=id,
        stock_before=before,amount=RATION,stock_after=after}
    if w.perishable then Reserve.take_deposit(world,when,RATION,renewing) end
    stock[key]=after
    if renewing then
        w.renewal=r
    else
        w.paid=w.paid+1
        w.reserve=w.paid*RATION -- historical first two deposits, not currently usable food
        w[w.paid==1 and "first" or "second"]=r
    end
    return receipt_copy(r)
end

function M.status(world)
    local w=work(origin(world))
    if not w or not receipts(w) then return nil end
    return {version=w.version,kind=w.kind,region_id=w.region_id,paid=w.paid,reserve=w.reserve,
        first=receipt_copy(w.first),second=receipt_copy(w.second),renewal=receipt_copy(w.renewal),
        storage=Reserve.status(world)}
end

-- Uses the same real local source/retain gate as food allocation. No upkeep
-- or new action is run in worlds without an explicit fresh practice state.
function M.practice_season(world,season)
    local o=origin(world)
    local w=work(o)
    if not w or type(w.practice)~="table" then return end
    local year,when=applied_stamp(world,season)
    if not year then return end
    local stock,key,id,floor
    local region=world.planet.map.regions[o.site]
    local trigger=false
    if o.kind=="tidal" then
        stock,key,id,floor=tide_source(world,o)
        if stock and w.paid==2 then
            local _,_,_,loss=Tidal.measure(world)
            trigger=finite(loss) and loss>=Tidal.OFFER_MIN
        end
    else
        stock,key,id,floor=deep_source(world,o,when)
        trigger=stock~=nil and w.paid==2
    end
    Practice.season(w.practice,{kind=o.kind,site=o.site,tick=when,year=year,season=season,
        trigger=trigger,available=stock~=nil,stock=stock and stock[key],floor=floor,source_id=id,
        minerals=region.minerals,debit=function(food,mineral)
            stock[key]=stock[key]-food
            if mineral>0 then region.minerals=region.minerals-mineral end
        end})
end
-- A native society may only form on a new opted branch after the same
-- local practice was taught and repeated. Neither ecology is a fallback
-- for the other; founders and their food are taken from distinct ledgers.
function M.community_founder(world,year)
    local o=origin(world)
    local w=work(o)
    if not w or o.community_id or world.meta.year~=year then return end
    local tidal=o.kind=="tidal"
    if (tidal and w.tidal_community_enabled~=true)
        or (not tidal and w.community_enabled~=true) then return end
    local source_id=tidal and "cyanobacteria" or "kalduzh_dark_mats"
    local method=tidal and "braced_shore_cache" or "screened_mats_cache"
    local p=w.practice
    if type(p)~="table" or p.version~=1 or p.kind~=o.kind or p.region_id~=o.site
        or p.method~=method or p.phase~="confirmed" then return end
    local a,b,transfer=p.first_trial,p.repeat_trial,p.lesson
    if type(a)~="table" or type(b)~="table" or type(transfer)~="table"
        or type(a.start)~="table" or type(a.proof)~="table"
        or type(b.start)~="table" or type(b.proof)~="table"
        or type(p.groups)~="table" or type(p.groups[2])~="table"
        or p.groups[2].known~=true or a.start.lead~=1 or b.start.lead~=2
        or a.start.region_id~=o.site or b.start.region_id~=o.site or transfer.region_id~=o.site
        or a.proof.region_id~=o.site or b.proof.region_id~=o.site
        or a.start.source_id~=source_id or b.start.source_id~=source_id
        or transfer.source_id~=source_id or transfer.lead~=1 or transfer.receiver~=2
        or not positive(a.proof.gain) or not positive(b.proof.gain)
        or not positive(transfer.food_cost)
        or (tidal and (not positive(a.start.mineral_cost) or not positive(b.start.mineral_cost))) then return end
    local a_start,a_proof,share,b_start,b_proof=stamp(a.start.year,a.start.season),
        stamp(a.proof.year,a.proof.season),stamp(transfer.year,transfer.season),
        stamp(b.start.year,b.start.season),stamp(b.proof.year,b.proof.season)
    local now=stamp(year,4)
    if not a_start or not a_proof or not share or not b_start or not b_proof
        or not (a_start<a_proof and a_proof<share and share<b_start and b_start<b_proof and b_proof<=now) then return end
    local stock,key,id,floor
    local donor,donor_key,protected
    if tidal then
        local _,species=Tidal.measure(world)
        if not species then return end
        stock,key,id,floor=tide_source(world,o)
        if not tidal_food(world,o,true) then return end
        donor,donor_key,protected=species.populations,o.site,0
    else
        stock,key,id,floor=deep_source(world,o,now)
        local d=o.deep_precursor
        if not stock then return end
        donor,donor_key,protected=d,"population",(d.microshield and d.microshield.population) or 0
    end
    if not stock then return end
    return o,stock,key,id,floor,p.method,b.proof.year,b.proof.season,donor,donor_key,protected
end

-- Returns only compatible local food, including after the wild donor has
-- been debited. A shoreline collects live cyanobacteria, not any nearby
-- surface producer; a sheltered deep community uses its independent mats.
function M.community_source(world,site,habitat)
    local o=origin(world)
    if not o or o.site~=site or not o.community_id or world.planet.map.regions[site].biome~="ocean" then return end
    if o.kind=="tidal" and habitat=="k2:tidal-community-v1" then return tidal_food(world,o,true) end
    if o.kind~="subglacial" or habitat~="k2:subglacial-community-v1" then return end
    local m=o.dark_mats
    if type(m)=="table" and m.version==1 and m.model=="k2:local-chemical-supply-v1"
        and m.region_id==site and finite(m.stock) and finite(m.capacity)
        and m.stock>=0 and m.stock<=m.capacity then return m,"stock","kalduzh_dark_mats",.25 end
end
return M
