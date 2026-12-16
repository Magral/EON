-- Creator: optional contextual decisions, finite influence, deterministic annual effects.
local DarkMats=require "scripts.kalduzh_dark_mats"
local Tidal=require "scripts.kalduzh_tidal_stress"
local M={}
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function number(x,d) return tonumber(x) or d or 0 end
local cadence={low=28,medium=16,high=8}
local choices={
    recovery={
        {id="restore",label="Восстановить среду",cost=12,duration=5,description="Снижает разрушение и восстанавливает плодородие 5 лет."},
        {id="adapt",label="Укрепить выживших",cost=8,duration=4,description="Повышает устойчивость обитателей 4 года, снижая эффективность."}},
    disease={
        {id="heal",label="Ослабить болезнь",cost=10,duration=4,description="Снижает заражение и паразитарную нагрузку 4 года."},
        {id="immunity",label="Усилить иммунитет",cost=12,duration=5,description="Наследуемая защита усиливается, но эффективность снижается."}},
    famine={
        {id="relief",label="Дар пищи",cost=10,duration=3,description="Помогает пережить голод 3 года; усиливает почитание Создателя."},
        {id="conserve",label="Открыть путь к сохранению",cost=9,duration=6,description="Усиливает бережливость и сотрудничество, но не создаёт пищу."}},
    war={
        {id="mediate",label="Послать знак мира",cost=12,duration=5,description="Снижает напряжённость и улучшает отношения; мир не гарантирован."},
        {id="shelter",label="Защитить жителей",cost=10,duration=4,description="Укрепляет устойчивость обществ, не прекращая войну напрямую."}},
    insight={
        {id="inspire",label="Даровать вдохновение",cost=12,duration=5,description="Ускоряет накопление знаний 5 лет; усиливает почитание."},
        {id="conserve",label="Вдохновить на бережливость",cost=9,duration=6,description="Повышает охрану природы и сотрудничество 6 лет."}},
    evolution={
        {id="adapt",label="Укрепить выживших",cost=8,duration=4,description="Усиливает наследуемую устойчивость; эффективность снижается."},
        {id="diversify",label="Открыть новую нишу",cost=10,duration=5,description="Расширяет климатическую толерантность, снижая эффективность."}}
}
local titles={recovery="Раненая биосфера",disease="Болезнь среди живых видов",famine="Поселение на грани голода",
    war="Общества на грани разрушения",insight="Время открытий",evolution="Выживание эволюционной линии"}
local function log(c,year,kind,id,detail,cost,region_id)
    local key=({chosen="chosen",observed="observed",expired="expired",effect_complete="completed",effect_lost="lost"})[kind]
    if key and c.accounting then c.accounting[key]=(c.accounting[key] or 0)+1 end
    if cost and c.accounting then c.accounting.spent=c.accounting.spent+cost end
    c.log[#c.log+1]={year=year,kind=kind,event_id=id,detail=detail,cost=cost,region_id=region_id}
    if #c.log>128 then table.remove(c.log,1) end
end
local function species(world,id)
    for _,s in ipairs(world.planet.biosphere.species) do if s.id==id then return s end end
end
local function society(world,id)
    for _,v in ipairs(world.civilization.societies) do if v.id==id and not v.extinct and v.population>0 then return v end end
end
local function settlement(world,id)
    for _,s in ipairs(world.civilization.settlements) do if s.id==id and s.population>0 and not s.k2_local then return s end end
end
local function relation(world,key)
    local p=world.civilization.politics
    return p and p.relations[key]
end
local function valid(world,e)
    if e.kind=="recovery" then return world.planet.map.regions[e.region_id]~=nil end
    if e.kind=="disease" or e.kind=="evolution" then
        local s=species(world,e.species_id)
        return s and not s.extinct and (s.populations[e.region_id] or 0)>0
    end
    if e.kind=="famine" then return settlement(world,e.settlement_id) and society(world,e.society_id) end
    if e.kind=="insight" then return society(world,e.society_id) end
    if e.kind=="war" then
        local r=relation(world,e.relation_key)
        return r and society(world,r.a_id) and society(world,r.b_id)
    end
    return false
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
            local key=({chosen="chosen",observed="observed",expired="expired",effect_complete="completed",effect_lost="lost"})[e.kind]
            if key then a[key]=a[key]+1 end
            if e.kind=="chosen" then
                local cost=e.cost
                if not cost then
                    for _,options in pairs(choices) do
                        for _,o in ipairs(options) do if o.label==e.detail then cost=o.cost end end
                    end
                end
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
-- Select the most urgent actual observed situation. No prediction of unrolled RNG.
local function candidate(world)
    local best,best_score=nil,0
    local function offer(score,e)
        if score>best_score then best,best_score=e,score end
    end
    local map,b=world.planet.map,world.planet.biosphere
    for i,r in ipairs(map.regions) do
        if number(r.disturbance)>.18 then
            offer(80+40*r.disturbance,{kind="recovery",region_id=i,
                context="Регион "..i..": разрушение "..math.floor(r.disturbance*100).."%. Помощь изменит восстановление, но не отменит вымирания."})
        end
    end
    local p=world.civilization.politics
    local keys={}
    for k in pairs(p and p.relations or {}) do keys[#keys+1]=k end
    table.sort(keys)
    for _,k in ipairs(keys) do
        local r=p.relations[k]
        local a,z=society(world,r.a_id),society(world,r.b_id)
        if a and z and (r.treaty=="war" or number(r.tension)>.75) then
            offer(95+20*number(r.tension),{kind="war",relation_key=k,
                context=a.name.." / "..z.name..": напряжённость "..math.floor(number(r.tension)*100).."%."})
        end
    end
    for _,s in ipairs(world.civilization.settlements) do
        local v=society(world,s.civilization_id)
        if s.population>0 and not s.k2_local and v and number(s.food_security,1)<.75 then
            offer(88+25*(1-s.food_security),{kind="famine",settlement_id=s.id,society_id=v.id,region_id=s.region_id,
                context=v.name..": регион "..s.region_id..", обеспеченность пищей "..math.floor(s.food_security*100).."%."})
        end
    end
    for _,s in ipairs(b.species) do
        if not s.extinct then
            local region,maximum=nil,0
            for i,n in ipairs(s.populations) do
                if n>0 then
                    local pressure=number(s.infection and s.infection[i])+number(s.parasites and s.parasites[i])
                    if pressure>maximum then region,maximum=i,pressure end
                end
            end
            if region and maximum>.18 then
                offer(60+30*maximum,{kind="disease",species_id=s.id,region_id=region,
                    context=s.name..": болезнь и паразиты в регионе "..region.."."})
            end
        end
    end
    for _,v in ipairs(world.civilization.societies) do
        if society(world,v.id) then
            offer(35+10*number(v.culture.curiosity),{kind="insight",society_id=v.id,
                context=v.name..": знания "..math.floor(number(v.knowledge))..", технологии "..v.tech_level..", почитание "..math.floor(number(v.culture.reverence)*100).."%."})
        end
    end
    for _,s in ipairs(b.species) do
        if not s.extinct and s.role~="producer" then
            local region,n=nil,0
            for i,pop in ipairs(s.populations) do if pop>n then region,n=i,pop end end
            if region and n>=.5 then
                offer(20+10*(1-number(s.mean_fitness,.5)),{kind="evolution",species_id=s.id,region_id=region,
                    context=s.name..": адаптация к среде региона "..region..". Изменения наследуются."})
            end
        end
    end
    return best
end
local function apply(world,e)
    local action=e.choice_id
    local r=world.planet.map.regions[e.region_id or 0]
    local s=species(world,e.species_id)
    local v=society(world,e.society_id)
    if action=="restore" then
        r.disturbance=clamp(number(r.disturbance)-.045,0,1)
        r.fertility=clamp(number(r.fertility)+.018,.04,1)
        r.capacity=30+r.fertility*70
    elseif action=="adapt" and e.kind=="recovery" then
        for _,sp in ipairs(world.planet.biosphere.species) do
            if not sp.extinct and (sp.populations[e.region_id] or 0)>0 then
                sp.traits.resilience=clamp(number(sp.traits.resilience)+.012,0,1)
                sp.traits.efficiency=clamp(number(sp.traits.efficiency)-.004,0,1)
            end
        end
    elseif action=="adapt" or action=="diversify" or action=="immunity" then
        local trait=action=="adapt" and "resilience" or (action=="diversify" and "tolerance" or "immunity")
        s.traits[trait]=clamp(number(s.traits[trait],.5)+.025,0,1)
        s.traits.efficiency=clamp(number(s.traits.efficiency)-.008,0,1)
    elseif action=="heal" then
        s.infection[e.region_id]=clamp(number(s.infection[e.region_id])*.65,0,1)
        s.parasites[e.region_id]=clamp(number(s.parasites[e.region_id])*.75,0,1)
    elseif action=="relief" then
        local town=settlement(world,e.settlement_id)
        town.food=math.min(town.population/100*2+1,number(town.food)+town.population/100*.65)
        v.culture.reverence=clamp(number(v.culture.reverence)+.025,0,1)
    elseif action=="conserve" then
        v.culture.conservation=clamp(number(v.culture.conservation)+.018,0,1)
        v.culture.cooperation=clamp(number(v.culture.cooperation)+.009,0,1)
    elseif action=="inspire" then
        v.knowledge=number(v.knowledge)+.22
        v.culture.reverence=clamp(number(v.culture.reverence)+.018,0,1)
    elseif action=="mediate" or action=="shelter" then
        local rel=relation(world,e.relation_key)
        if action=="mediate" then
            rel.tension=clamp(number(rel.tension)-.045,0,1)
            rel.attitude=clamp(number(rel.attitude)+.04,-1,1)
        else
            for _,id in ipairs({rel.a_id,rel.b_id}) do
                local side=society(world,id)
                side.stability=clamp(number(side.stability)+.025,0,1)
                side.culture.cooperation=clamp(number(side.culture.cooperation)+.01,0,1)
            end
        end
    end
end
function M.set_level(world,level)
    if not cadence[level] then return false end
    local c=world.creator
    c.intervention_level=level
    return true
end
function M.options(world)
    local e=world.creator.pending
    if not e then return {} end
    -- Return fresh display records, not shared mutable definitions.
    local out={}
    for _,o in ipairs(choices[e.kind] or {}) do
        out[#out+1]={id=o.id,label=o.label,cost=o.cost,duration=o.duration,description=o.description}
    end
    out[#out+1]={id="observe",label="Не вмешиваться",cost=0,duration=0,description="Мир продолжит самостоятельное развитие."}
    return out
end
function M.choose(world,event_id,choice_id)
    local c=world.creator
    local e=c.pending
    local year=world.meta.year
    if not e or e.id~=event_id then return false,"stale_event" end
    if year>=e.expires_year or not valid(world,e) then return false,"expired_or_invalid" end
    if choice_id=="observe" then
        log(c,year,"observed",e.id,e.kind)
        c.pending=nil
        return true
    end
    local chosen
    for _,o in ipairs(choices[e.kind] or {}) do if o.id==choice_id then chosen=o end end
    if not chosen then return false,"unknown_choice" end
    if c.influence<chosen.cost then return false,"insufficient_influence" end
    if #c.effects>=16 then return false,"effect_limit" end
    local effect={}
    for k,v in pairs(e) do effect[k]=v end
    effect.choice_id=chosen.id
    effect.remaining=chosen.duration-1
    effect.next_year=year+1
    c.influence=c.influence-chosen.cost
    apply(world,effect)
    if effect.remaining>0 then c.effects[#c.effects+1]=effect end
    log(c,year,"chosen",e.id,chosen.label,chosen.cost)
    c.pending=nil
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
        if not valid(world,e) then
            log(c,year,"effect_lost",e.id,e.choice_id)
        else
            if year>=e.next_year then
                apply(world,e)
                e.remaining=e.remaining-1
                e.next_year=year+1
                if e.remaining<=0 then log(c,year,"effect_complete",e.id,e.choice_id) end
            end
            if e.remaining>0 then remaining[#remaining+1]=e end
        end
    end
    c.effects=remaining
    if c.pending and (year>=c.pending.expires_year or not valid(world,c.pending)) then
        log(c,year,"expired",c.pending.id,c.pending.kind)
        c.pending=nil
    end
    if not c.pending and year>=c.next_offer_year then
        local e=candidate(world)
        if e then
            c.sequence=c.sequence+1
            e.id=c.sequence
            e.year=year
            e.expires_year=year+6
            e.title=titles[e.kind]
            c.pending=e
            c.next_offer_year=year+cadence[c.intervention_level]
            log(c,year,"offered",e.id,e.kind)
        else c.next_offer_year=year+3 end
    end
    return true
end
return M
