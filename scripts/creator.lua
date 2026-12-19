-- Creator: optional contextual decisions, finite influence, deterministic annual effects.
local DarkMats=require "scripts.kalduzh_dark_mats"
local Tidal=require "scripts.kalduzh_tidal_stress"
local M={}
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function number(x,d) return tonumber(x) or d or 0 end
local cadence={low=28,medium=16,high=8}
local Rules=require "scripts.situation_rule_catalog"
local function log(c,year,kind,id,detail,cost,region_id,outcome,society_id)
    local key=({chosen="chosen",strategic_support="chosen",observed="observed",expired="expired",effect_complete="completed",effect_lost="lost"})[kind]
    if key and c.accounting then c.accounting[key]=(c.accounting[key] or 0)+1 end
    if cost and c.accounting then c.accounting.spent=c.accounting.spent+cost end
    c.log[#c.log+1]={year=year,kind=kind,event_id=id,detail=detail,cost=cost,region_id=region_id,
        outcome=outcome,society_id=society_id}
    if #c.log>128 then table.remove(c.log,1) end
end
function M.initialize(world)
    world.creator=world.creator or {}
    local c=world.creator
    c.influence=clamp(number(c.influence),0,100)
    c.intervention_level=cadence[c.intervention_level] and c.intervention_level or "medium"
    c.sequence=math.max(0,math.floor(number(c.sequence)))
    c.last_year=number(c.last_year,world.meta.year or 0)
    c.next_offer_year=number(c.next_offer_year,(world.meta.year or 0)+6)
    c.log=c.log or {}
    if not c.accounting then
        local a={chosen=0,observed=0,expired=0,completed=0,lost=0,spent=0,partial=c.sequence>0}
        for _,e in ipairs(c.log) do
            local key=({chosen="chosen",strategic_support="chosen",observed="observed",expired="expired",effect_complete="completed",effect_lost="lost"})[e.kind]
            if key then a[key]=a[key]+1 end
            if e.kind=="chosen" or e.kind=="strategic_support" then
                -- Early saves recorded the displayed choice, but not its paid cost.
                local cost=e.cost or Rules.legacy_cost(e.detail)
                a.spent=a.spent+number(cost)
            end
        end
        c.accounting=a
    end
    c.effects=c.effects or {}
    for _,v in ipairs(world.civilization.societies) do
        v.culture.reverence=clamp(number(v.culture.reverence),0,1)
    end
    return c
end
function M.set_level(world,level)
    if not cadence[level] then return false end
    local c=world.creator
    c.intervention_level=level
    return true
end
function M.options(world)
    local e=world.creator.pending
    return e and Rules.options(e.kind) or {}
end

function M.situation(world)
    return Rules.creator(world)
end

-- Match the existing chosen log by both event and decision year: older
-- saves and expired history have no snapshot to reconstruct from today's map.
function M.outcome(world,event_id,year)
    event_id,year=tonumber(event_id),tonumber(year)
    if not event_id or not year then return end
    for _,e in ipairs(world.creator.log or {}) do
        if e.event_id==event_id and e.year==year and e.kind=="chosen" then return Rules.read_creator_outcome(e) end
    end
end

function M.choose(world,event_id,choice_id)
    local c=world.creator
    local e=c.pending
    local year=world.meta.year
    if not e or e.id~=event_id then return false,"stale_event" end
    if year>=e.expires_year or not Rules.valid(world,e) then return false,"expired_or_invalid" end
    if choice_id=="observe" then
        log(c,year,"observed",e.id,e.kind)
        c.pending=nil
        return true
    end
    local chosen=Rules.choice(e.kind,choice_id)
    if not chosen then return false,"unknown_choice" end
    if c.influence<chosen.cost then return false,"insufficient_influence" end
    if #c.effects>=16 then return false,"effect_limit" end
    local effect={}
    for k,v in pairs(e) do effect[k]=v end
    effect.choice_id=chosen.id
    effect.remaining=chosen.duration-1
    effect.next_year=year+1
    local before=Rules.creator_outcome_snapshot(world,e,choice_id)
    c.influence=c.influence-chosen.cost
    Rules.apply(world,effect)
    local after=before and Rules.creator_outcome_snapshot(world,e,choice_id)
    local outcome=Rules.creator_outcome(e.id,year,e.kind,choice_id,chosen.cost,before,after)
    if effect.remaining>0 then c.effects[#c.effects+1]=effect end
    local famine=outcome and e.kind=="famine"
    log(c,year,"chosen",e.id,chosen.label,chosen.cost,famine and e.region_id or nil,
        outcome,outcome and (famine or e.kind=="insight") and e.society_id or nil)
    c.pending=nil
    return true
end
-- Called on a detached world after the exact project quote has been verified.
-- Project support and random signs share the existing finite Echo pool.
function M.fund_project(world,receipt)
    local c=world.creator
    local data=receipt and receipt.data
    local cost=data and data.measure and data.measure.echo
    if type(cost)~="number" or cost~=cost or cost<=0 or cost>100 or c.influence<cost then return false end
    c.influence=c.influence-cost
    log(c,world.meta.year,"strategic_support",data.id,receipt.detail,cost,receipt.region_id)
    return true
end
local SURVEY_COST=4

function M.origin_survey(world)
    local p=world.planet
    local o=p.kalduzh_origin
    local regions=p.map.regions
    if type(o)~="table" or o.version~=1 or o.model~="k2:experimental-timeline-v1" or
       (o.kind~="tidal" and o.kind~="subglacial") or
       type(o.site)~="number" or type(o.shelter)~="number" or o.site==o.shelter or
       not regions[o.site] or not regions[o.shelter] or type(o.witness)~="table" then return nil end
    return {kind=o.kind,site=o.site,shelter=o.shelter,cost=SURVEY_COST,receipt=world.creator.kalduzh_survey}
end

function M.choose_origin_survey(world, choice_id)
    local offer=M.origin_survey(world)
    if not offer then return false,"no_origin" end
    if offer.receipt then return false,"survey_already_chosen" end
    local c=world.creator
    local event_id="k2-origin-survey-v1"
    if choice_id=="defer" then
        c.kalduzh_survey={version=1,kind=offer.kind,choice=choice_id,year=world.meta.year,cost=0}
        log(c,world.meta.year,"observed",event_id,"Создатель оставил оба участка без наблюдения")
        return true
    end
    local target=choice_id=="site" and offer.site or choice_id=="shelter" and offer.shelter
    if not target then return false,"unknown_choice" end
    if c.influence<SURVEY_COST then return false,"insufficient_influence" end
    local r=world.planet.map.regions[target]
    local climate=world.planet.climate
    local fields={r.temperature,r.moisture,r.disturbance,climate.current_season_index}
    for i=1,4 do if type(fields[i])~="number" or fields[i]~=fields[i] then return false,"survey_snapshot_unavailable" end end
    local snapshot={version=1,kind=offer.kind,choice=choice_id,region_id=target,
        year=world.meta.year,season=fields[4],temperature=fields[1],moisture=fields[2],
        disturbance=fields[3],biome=r.biome,cost=SURVEY_COST,
        influence_before=c.influence,influence_after=c.influence-SURVEY_COST}
    c.influence=snapshot.influence_after
    c.kalduzh_survey=snapshot
    local target_name=choice_id=="site" and "площадка" or "укрытие"
    local place_name=offer.kind=="tidal" and "приливная ниша" or "подлёдная ниша"
    log(c,snapshot.year,"chosen",event_id,
        "Наблюдение Создателя: "..place_name..", "..target_name,SURVEY_COST,target)
    return true
end

local CAPTURE_COST=6

-- A separate opt-in offer. It neither queues itself nor shares the existing
-- observation receipt or the planet's ordinary intervention cadence.
function M.kalduzh_capture(world)
    local c=world.creator
    local receipt=c.kalduzh_capture
    if receipt then
        local copy={}
        for k,v in pairs(receipt) do copy[k]=v end
        return {id=DarkMats.CAPTURE_ID,region_id=copy.region_id,receipt=copy}
    end
    local site,stock,population=DarkMats.capture_site(world)
    if not site then return end
    return {id=DarkMats.CAPTURE_ID,region_id=site,population=population,stock=stock,
        cost=CAPTURE_COST,seasons=DarkMats.CAPTURE_SEASONS}
end

function M.choose_kalduzh_capture(world,choice_id)
    local c=world.creator
    if c.kalduzh_capture then return false,"capture_already_chosen" end
    if choice_id~="boost_capture" and choice_id~="observe" then return false,"unknown_choice" end
    local site,stock,population=DarkMats.capture_site(world)
    if not site then return false,"capture_unavailable" end
    local cost=choice_id=="boost_capture" and CAPTURE_COST or 0
    if c.influence<cost then return false,"insufficient_influence" end
    local boost=cost>0
    local r={version=1,event_id=DarkMats.CAPTURE_ID,region_id=site,choice=choice_id,
        year=world.meta.year,start_season=world.planet.climate.season_index,cost=cost,
        influence_before=c.influence,influence_after=c.influence-cost,
        population_before=population,stock_before=stock,
        remaining=boost and DarkMats.CAPTURE_SEASONS or 0,consumed=0,extra_consumed=0}
    c.influence=r.influence_after
    c.kalduzh_capture=r
    log(c,r.year,boost and "chosen" or "observed",r.event_id,boost and
        "Создатель усилил захват матов на четыре сезона" or "Создатель не вмешался в питание колонии",
        boost and cost or nil,site)
    return true
end

local TIDAL_COST=6

function M.kalduzh_tidal_stress(world)
    local c=world.creator
    if c.kalduzh_tidal_stress then
        local copy={}
        for k,v in pairs(c.kalduzh_tidal_stress) do copy[k]=v end
        return {id=Tidal.EVENT_ID,region_id=copy.region_id,receipt=copy}
    end
    local site,species,population,stress=Tidal.measure(world)
    if not site or stress<Tidal.OFFER_MIN then return end
    return {id=Tidal.EVENT_ID,region_id=site,species_id=species.id,population=population,
        stress=stress,cost=TIDAL_COST,seasons=Tidal.SEASONS}
end

function M.choose_kalduzh_tidal_stress(world,choice_id)
    local c=world.creator
    if c.kalduzh_tidal_stress then return false,"tidal_stress_already_chosen" end
    if choice_id~="buffer_stress" and choice_id~="observe" then return false,"unknown_choice" end
    local site,species,population,stress=Tidal.measure(world)
    if not site or stress<Tidal.OFFER_MIN then return false,"tidal_stress_unavailable" end
    local buffer=choice_id=="buffer_stress"
    local cost=buffer and TIDAL_COST or 0
    if c.influence<cost then return false,"insufficient_influence" end
    local r={version=1,event_id=Tidal.EVENT_ID,region_id=site,species_id=species.id,
        lineage_id=species.lineage_id,choice=choice_id,year=world.meta.year,
        start_season=world.planet.climate.season_index,cost=cost,
        influence_before=c.influence,influence_after=c.influence-cost,
        population_before=population,stress_before=stress,
        remaining=buffer and Tidal.SEASONS or 0,avoided_mortality=0}
    c.influence=r.influence_after
    c.kalduzh_tidal_stress=r
    log(c,r.year,buffer and "chosen" or "observed",r.event_id,buffer and
        "Создатель смягчил сезонную нагрузку на приливную колонию" or "Создатель не вмешался в жизнь приливной колонии",
        buffer and cost or nil,site)
    return true
end

-- Annual projection prevents a future-dated midyear entry from advancing
-- the Chronicle's creator cursor past other choices made in that same year.
local function close_kalduzh_capture(c,year)
    local r=c.kalduzh_capture
    if type(r)~="table" or r.version~=1 or r.event_id~=DarkMats.CAPTURE_ID
        or r.choice~="boost_capture" or r.remaining~=0 or r.result_recorded
        or type(r.region_id)~="number" or type(r.final_intake)~="number"
        or not (r.final_intake>=0 and r.final_intake<math.huge) then return end
    local intake=r.final_intake
    local detail
    if intake==0 then
        detail="За последний сезон действия колония не питалась матами."
    else
        local amount=intake<.0005 and "менее 0,001" or string.format("%.3f",intake):gsub("%.",",")
        detail="За последний сезон действия колония съела "..
            amount.." усл. ед. матов."
    end
    r.result_recorded=true
    log(c,year,"capture_observation",r.event_id,detail,nil,r.region_id)
end

local function close_kalduzh_tidal_stress(c,year)
    local r=c.kalduzh_tidal_stress
    if type(r)~="table" or r.version~=1 or r.event_id~=Tidal.EVENT_ID
        or r.choice~="buffer_stress" or r.remaining~=0 or r.result_recorded
        or r.mortality_measured~=true or type(r.region_id)~="number"
        or type(r.avoided_mortality)~="number"
        or not (r.avoided_mortality>=0 and r.avoided_mortality<math.huge) then return end
    local amount=r.avoided_mortality
    local detail
    if amount==0 then
        detail="За четыре сезона защита не уменьшила потери от сезонного стресса."
    else
        local label=amount<.0005 and "менее 0,001" or string.format("%.3f",amount):gsub("%.",",")
        detail="За четыре сезона защита уменьшила расчётные потери массы от сезонного стресса на "..
            label.." усл. ед."
    end
    r.result_recorded=true
    log(c,year,"tidal_observation",r.event_id,detail,nil,r.region_id)
end

function M.step(world,year)
    local c=world.creator
    if year<=c.last_year then return false end
    c.last_year=year
    close_kalduzh_capture(c,year)
    close_kalduzh_tidal_stress(c,year)
    -- Passive accrual plus a small bonus for living societies, not a reward for disasters.
    c.influence=clamp(c.influence+.75+.10*math.min(4,number(world.civilization.living_societies)),0,100)
    local remaining={}
    for _,e in ipairs(c.effects) do
        if not Rules.valid(world,e) then
            log(c,year,"effect_lost",e.id,e.choice_id)
        else
            if year>=e.next_year then
                Rules.apply(world,e)
                e.remaining=e.remaining-1
                e.next_year=year+1
                if e.remaining<=0 then log(c,year,"effect_complete",e.id,e.choice_id) end
            end
            if e.remaining>0 then remaining[#remaining+1]=e end
        end
    end
    c.effects=remaining
    if c.pending and (year>=c.pending.expires_year or not Rules.valid(world,c.pending)) then
        log(c,year,"expired",c.pending.id,c.pending.kind)
        c.pending=nil
    end
    if not c.pending and year>=c.next_offer_year then
        local e=Rules.candidate(world)
        if e then
            c.sequence=c.sequence+1
            e.id=c.sequence
            e.year=year
            e.expires_year=year+6
            c.pending=e
            c.next_offer_year=year+cadence[c.intervention_level]
            log(c,year,"offered",e.id,e.kind)
        else c.next_offer_year=year+3 end
    end
    return true
end
return M
