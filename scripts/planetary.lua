-- Planetary outcomes. First ending is immutable; simulation never stops in the core.
local M={}
local function n(x,d) return tonumber(x) or d or 0 end
local function unit(x) return math.max(0,math.min(1,n(x))) end
local function copy(x)
    if type(x)~="table" then return x end
    local out={}
    for k,v in pairs(x) do out[k]=copy(v) end
    return out
end
local OUTCOMES={
    sustainable="Устойчивая планетарная зрелость",
    fragile="Хрупкая технологическая зрелость",
    collapse="Закат цивилизаций",
    extinction="Безжизненная планета",
    unrealized="Долгий путь без цивилизации"
}
local ACHIEVEMENTS={
    {id="life",name="Разнообразие жизни"},
    {id="sapience",name="Первые разумные"},
    {id="cities",name="Первые города"},
    {id="alliance",name="Союз народов"},
    {id="science",name="Научное открытие"},
    {id="clean",name="Чистая энергетика"},
    {id="heritage",name="Наследники истории"},
    {id="prespace",name="Предкосмическая эпоха"},
    {id="balance",name="Баланс природы и прогресса"}
}
function M.initialize(world)
    local p=world.planetary or {}
    world.planetary=p
    p.last_year=n(p.last_year,world.meta.year)
    p.achievements=p.achievements or {}
    p.streaks=p.streaks or {}
    p.peak_population=n(p.peak_population)
    p.peak_species=n(p.peak_species)
    p.had_civilization=p.had_civilization==true or #world.civilization.societies>0
    p.no_society_years=n(p.no_society_years)
    p.no_life_years=n(p.no_life_years)
    p.observing=p.observing==true
    return p
end
-- Evaluate a coherent society, never mix the strongest metrics of different peoples.
local function metrics(world,v)
    local t,s=v.technology or {},v.science or {}
    local food,people,towns=0,0,0
    local pollution=0
    for _,town in ipairs(world.civilization.settlements) do
        if town.civilization_id==v.id and town.population>0 then
            towns=towns+1
            people=people+town.population
            food=food+town.population*unit(town.food_security)
            pollution=pollution+town.population*unit(world.planet.map.regions[town.region_id].pollution)
        end
    end
    local war=false
    for _,rel in pairs((world.civilization.politics or {}).relations or {}) do
        if rel.treaty=="war" and (rel.a_id==v.id or rel.b_id==v.id) then
            local other=rel.a_id==v.id and rel.b_id or rel.a_id
            for _,a in ipairs(world.civilization.societies) do
                if a.id==other and not a.extinct and a.population>0 then war=true end
            end
        end
    end
    local b=world.planet.biosphere
    local result={id=v.id,name=v.name,era=n(t.era),population=people,towns=towns,
        literacy=unit(t.literacy),infrastructure=unit(t.infrastructure),industry=unit(t.industry),
        power=unit(s.energy_coverage),clean=unit(s.clean_share),stability=unit(v.stability),
        food=food/math.max(1,people),pollution=pollution/math.max(1,people),war=war,
        crisis=s.crisis==true,biomass=unit(b.biomass_index),living_species=n(b.living_species),
        warming=math.max(0,n(world.planet.climate.civilization_warming))}
    local checks={
        {id="era",name="Предкосмическая эпоха",ok=result.era>=4},
        {id="population",name="100 жителей и два поселения",ok=people>=100 and towns>=2},
        {id="education",name="Грамотность 76% и инфраструктура 55%",ok=result.literacy>=.76 and result.infrastructure>=.55},
        {id="energy",name="Энергия 90%, чистая доля 50%",ok=result.power>=.90 and result.clean>=.50 and not result.crisis},
        {id="society",name="Стабильность 60%, пища 85%, мир",ok=result.stability>=.60 and result.food>=.85 and not war},
        {id="nature",name="Биомасса 30%, четыре вида, низкое загрязнение",ok=result.biomass>=.30 and result.living_species>=4 and result.pollution<=.35 and result.warming<=.12}
    }
    local passed=0
    for _,check in ipairs(checks) do if check.ok then passed=passed+1 end end
    result.checks=checks
    result.passed=passed
    result.ready=passed==#checks
    return result
end
local function current(world)
    local c,b=world.civilization,world.planet.biosphere
    local p=world.planetary
    local best,live=nil,0
    local all={}
    local discoveries,heritages,settlements=0,0,0
    local actual_population=0
    for _,town in ipairs(c.settlements) do
        if town.population>0 then settlements=settlements+1; actual_population=actual_population+town.population end
    end
    for _,v in ipairs(c.societies) do
        if v.heritage then heritages=heritages+1 end
        for _ in pairs((v.science or {}).discoveries or {}) do discoveries=discoveries+1 end
        if not v.extinct and v.population>0 then
            local m=metrics(world,v)
            if m.population>0 then
                live=live+1; all[#all+1]=m
                if not best or m.passed>best.passed or (m.passed==best.passed and
                    (m.era>best.era or (m.era==best.era and m.population>best.population))) then best=m end
            end
        end
    end
    local stats=world.creator.accounting or {}
    local chosen=n(stats.chosen)
    local completed=n(stats.completed)
    return {year=world.meta.year,seed=world.meta.seed,population=actual_population,
        peak_population=p.peak_population,peak_species=p.peak_species,
        living_societies=live,historical_societies=#c.societies,settlements=settlements,
        living_species=n(b.living_species),biomass=unit(b.biomass_index),discoveries=discoveries,
        heritages=heritages,disaster_records=#(world.planet.climate.disaster_log or {}),
        historical_records=n((world.chronicle or {}).sequence),best=best,all=all,
        creator={chosen=chosen,observed=n(stats.observed),expired=n(stats.expired),completed=completed,
            lost=n(stats.lost),spent=n(stats.spent),balance=n(world.creator.influence),
            partial=stats.partial==true,style=chosen==0 and "Наблюдатель" or
                (chosen<=n(stats.observed)+n(stats.expired) and "Избирательное вмешательство" or "Активный Создатель")}}
end
local function award(p,id,year)
    if not p.achievements[id] then p.achievements[id]=year end
end
local function achievements(world,p,s,year)
    if s.living_species>=8 then award(p,"life",year) end
    if s.living_societies>0 then award(p,"sapience",year) end
    if s.settlements>=3 then award(p,"cities",year) end
    if s.discoveries>0 then award(p,"science",year) end
    for _,rel in pairs((world.civilization.politics or {}).relations or {}) do
        if rel.treaty=="alliance" then award(p,"alliance",year) end
    end
    for _,v in ipairs(world.civilization.societies) do
        if v.predecessor_id then award(p,"heritage",year) end
    end
    for _,m in ipairs(s.all) do
        if m.era>=1 and m.clean>=.80 and m.power>=.90 then award(p,"clean",year) end
        if m.era>=4 then award(p,"prespace",year) end
        if m.ready then award(p,"balance",year) end
    end
end
function M.step(world,year)
    local p=M.initialize(world)
    if year<=p.last_year then return false end
    p.last_year=year
    local s=current(world)
    p.peak_population=math.max(p.peak_population,s.population)
    p.peak_species=math.max(p.peak_species,s.living_species)
    s.peak_population=p.peak_population; s.peak_species=p.peak_species
    achievements(world,p,s,year)
    if s.living_societies>0 then p.had_civilization=true; p.no_society_years=0
    else p.no_society_years=p.no_society_years+1 end
    if s.living_species==0 and s.living_societies==0 then p.no_life_years=p.no_life_years+1
    else p.no_life_years=0 end
    local candidate,fragile
    local streaks={}
    for _,m in ipairs(s.all) do
        local old=p.streaks[m.id] or {}
        local st={ready=m.ready and n(old.ready)+1 or 0,
            fragile=m.era>=4 and not m.ready and n(old.fragile)+1 or 0,
            prespace=m.era>=4 and n(old.prespace,math.max(n(old.ready),n(old.fragile)))+1 or 0}
        streaks[m.id]=st
        if st.ready>=10 and not candidate then candidate=m end
        -- Allow a near-complete sustainable streak to finish before the fallback.
        if (st.fragile>=15 or (st.prespace>=30 and not m.ready)) and not fragile then fragile=m end
    end
    p.streaks=streaks
    if p.outcome then return false end
    local kind,selected
    if candidate then kind,selected="sustainable",candidate
    elseif fragile then kind,selected="fragile",fragile
    elseif p.no_life_years>=10 then kind="extinction"
    elseif p.had_civilization and p.no_society_years>=25 then kind="collapse"
    elseif not p.had_civilization and year>=500 and p.no_society_years>=500 then kind="unrealized" end
    if not kind then return false end
    s.best=selected or s.best
    s.all=nil
    p.outcome={kind=kind,title=OUTCOMES[kind],year=year,stats=copy(s),achievements=copy(p.achievements)}
    local events=world.civilization.events
    events[#events+1]={domain="planetary",kind="planetary_outcome",year=year,
        civilization_id=selected and selected.id or "",region_id=0,detail=OUTCOMES[kind]}
    if #events>128 then table.remove(events,1) end
    return true
end
function M.observe(world)
    local p=world.planetary
    if not p or not p.outcome then return false end
    p.observing=true
    return true
end
function M.summary(world)
    local p=world.planetary
    local s=current(world)
    local list={}
    for _,a in ipairs(ACHIEVEMENTS) do list[#list+1]={id=a.id,name=a.name,year=p.achievements[a.id]} end
    return {current=s,outcome=copy(p.outcome),observing=p.observing,achievements=list,
        streak=p.streaks[s.best and s.best.id or ""] or {ready=0,fragile=0}}
end
return M
