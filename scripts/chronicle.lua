-- Bounded causal chronicle and autonomous historical cycles.
local TidalSurvey=require "scripts.kalduzh_tidal_survey"
local ShaornCrossing=require "scripts.shaorn_crossing"
local Projects=require "scripts.strategic_projects"
local Passages=require "scripts.passage_contracts"
local FamilyArchive=require "scripts.figure_evidence_archive"
Projects.install_handoff_retention(FamilyArchive.strategy_eviction)
local M={}
M.need_history=require("scripts.settlement_needs").history
local function n(x,d) return tonumber(x) or d or 0 end
local function unit(x) return math.max(0,math.min(1,n(x))) end
local function bounded(list,v,limit)
    list[#list+1]=v
    if #list>limit then table.remove(list,1) end
end
-- Session-only facts for consumers of the chronicle. Never part of a save.
function M.confirm(run,event)
    assert(event.before and event.after and event.region and event.actor)
    event.year=run.year
    local line=event.line or event.actor
    local previous=run.links[line]
    local signature=table.concat({event.action,event.reason,event.result,event.other or "",event.via or ""},"/")
    local topic=line.."/"..(event.topic or event.action)
    local repeat_of=run.recent[topic]
    if repeat_of and repeat_of.signature==signature and run.year-repeat_of.year<5
        and not (run.retain and run.retain(event)) then return end
    run.sequence=run.sequence+1
    event.id=run.sequence
    event.previous=previous and previous.id
    run.links[line]={year=run.year,id=event.id,signature=signature}
    run.recent[topic]=run.links[line]
    event.line,event.topic=line,topic
    local discarded=#run.events==256 and run.events[1]
    bounded(run.events,event,256)
    if discarded then
        local link=run.links[discarded.line]
        if link and link.id==discarded.id then run.links[discarded.line]=nil end
        local seen=run.recent[discarded.topic]
        if seen and seen.id==discarded.id then run.recent[discarded.topic]=nil end
    end
    local expired=run.events[1].id
    if previous and previous.id<expired then event.previous=nil end
    return event.id
end
local names={passage_signed="Подписан договор",passage_refused="В договоре отказано",
    passage_ended="Договор прекращён",passage_traded="Заказ материалов выполнен",
    passage_trained="Исследователи вернулись с результатом",passage_unused="Действие по договору не состоялось",
    strategic_support="Поддержан проект",strategic_finished="Проект завершён",
    strategic_failed="Проект не состоялся",shaorn_wild_crossing_arrived="Вода дошла до низины",k2_tidal_survey_measured="Что показала зима у двух берегов",k2_civic_reserve_used="Община достала корм из запаса",kalduzh_dispersal_sustained="Первый корм в новой подлёдной нише",microshield_inherited="Мелкие щитки передались потомкам",planetary_outcome="Итог планетарной стадии",founding="Возникновение общества",settlement="Новое поселение",abandoned="Покинутое поселение",
    collapse="Крах общества",revival="Возрождение общества",fragmentation="Разделение общества",
    government="Смена власти",war="Начало войны",peace="Заключение мира",alliance="Союз",
    technology="Открытие технологии",era_transition="Новая технологическая эпоха",school="Научная школа",
    university="Университет",scientific_discovery="Научное открытие",energy_crisis="Энергетический кризис",
    energy_recovery="Восстановление энергетики",green_movement="Экологическое движение",green_decline="Ослабление движения",
    urban_majority="Рост крупных поселений",ruralization="Рассредоточение населения",disaster="Природная катастрофа",
    extinction="Вымирание вида",speciation="Новый вид",biome="Изменение биома",recovery="Экологическое восстановление",
    offered="Знак Создателя",chosen="Решение Создателя",observed="Отказ от вмешательства",expired="Знак истёк",
    effect_complete="Последствия завершены",capture_observation="Последний сезон подо льдом",tidal_observation="Четыре сезона защиты берега",effect_lost="Цель вмешательства утрачена",
    flourishing="Расцвет",decline="Упадок",rebuilding="Восстановление общества",formation="Становление",
    collapse_record="Наследие погибшего народа",planet_era="Историческая эпоха планеты"}
local eras={"Биологическая эпоха","Возникновение обществ","Региональные сети","Планетарные системы","Научное преобразование","Информационная интеграция","Орбитальная зрелость"}

local BIOME_NAMES = {
    ocean="океан", tundra="тундра", boreal_forest="хвойный лес",
    temperate_forest="умеренный лес", rainforest="влажный лес",
    grassland="луга", savanna="саванна", desert="пустыня",
    wetland="болотистые земли", alpine="горные области"
}
local EVENT_NAMES = {
    wildfire="лесной пожар", drought="засуха", flood="наводнение",
    volcanic_winter="вулканическая зима", impact_winter="ударная зима",
    disease="эпидемия", famine="голод", storm="сильный шторм"
}
local function display_names(world)
    local names_by_id = {}
    for _, species in ipairs(world.planet.biosphere.species or {}) do
        names_by_id[species.id] = species.name or "неизвестный вид"
    end
    for _, society in ipairs(world.civilization.societies or {}) do
        local species_name = names_by_id[society.species_id]
        names_by_id[society.id] = society.name or
            (species_name and ("общество вида «" .. species_name .. "»") or "неизвестное общество")
    end
    return names_by_id
end
local function localize_detail(detail, world, names_by_id)
    detail = tostring(detail or "")
    local replacements = {}
    for id, name in pairs(names_by_id) do replacements[#replacements + 1] = { id, name } end
    for id, name in pairs(BIOME_NAMES) do replacements[#replacements + 1] = { id, name } end
    for id, name in pairs(EVENT_NAMES) do replacements[#replacements + 1] = { id, name } end
    table.sort(replacements, function(a, b) return #a[1] > #b[1] end)
    for _, pair in ipairs(replacements) do
        detail = detail:gsub(pair[1], function() return pair[2] end)
    end
    return detail
end
function M.initialize(world)
    local h=world.chronicle or {}
    world.chronicle=h
    h.entries=h.entries or {}
    h.cursors=h.cursors or {}
    h.sequence=n(h.sequence)
    h.last_year=n(h.last_year,world.meta.year)
    h.era=math.max(1,math.min(#eras,n(h.era,1)))
    h.era_history=h.era_history or {}
    h.lifecycle_events=h.lifecycle_events or {}
    for _,v in ipairs(world.civilization.societies) do
        v.lifecycle=v.lifecycle or {stage=v.extinct and "decline" or "formation",peak=math.max(0,n(v.population)),stress_years=0,good_years=0}
    end
    return h
end
local function record(world,year,v,kind,detail)
    bounded(world.chronicle.lifecycle_events,{year=year,kind=kind,civilization_id=v and v.id or "",
        detail=detail},128)
end
local function archive(world,v,year)
    local t=v.technology or {}
    local s=v.science or {}
    local culture,research,sites={},{},{}
    for _,k in ipairs({"cooperation","curiosity","conservation","reverence"}) do culture[k]=unit((v.culture or {})[k]) end
    for _,k in ipairs({"energy","engineering","biology","information"}) do research[k]=math.max(0,n((s.progress or {})[k])) end
    for _,town in ipairs(world.civilization.settlements) do
        if town.civilization_id==v.id then sites[#sites+1]=town.region_id end
    end
    v.heritage={year=year,knowledge=math.max(0,n(v.knowledge)),literacy=unit(t.literacy),
        culture=culture,research=research,sites=sites,peak=v.lifecycle.peak,era=n(t.era)}
    v.lifecycle.stage="collapsed"
    record(world,year,v,"collapse_record","Сохранены знания, культурные признаки и следы поселений")
end
local function pressures(world,v)
    local count,food,disturbance,pollution=0,0,0,0
    for _,town in ipairs(world.civilization.settlements) do
        if town.civilization_id==v.id and town.population>0 then
            local r=world.planet.map.regions[town.region_id]
            count=count+1
            food=food+unit(n(town.food_security,1))
            disturbance=disturbance+unit(r.disturbance)
            pollution=pollution+unit(r.pollution)
        end
    end
    local d=math.max(1,count)
    local reasons={}
    if food/d<.65 then reasons[#reasons+1]="голод" end
    if disturbance/d>.30 then reasons[#reasons+1]="разрушение среды" end
    if pollution/d>.55 then reasons[#reasons+1]="загрязнение" end
    if v.science and v.science.crisis then reasons[#reasons+1]="энергетический кризис" end
    if n(v.unrest)>.65 or n(v.stability,.5)<.30 then reasons[#reasons+1]="социальная нестабильность" end
    if v.population< v.lifecycle.peak*.60 and (food/d<.85 or n(v.stability,.5)<.60) then reasons[#reasons+1]="сокращение населения" end
    return reasons,food/d
end
function M.step(world,year,civilization)
    local h=M.initialize(world)
    if year<=h.last_year then return false end
    h.last_year=year
    local c=world.civilization
    local initial=#c.societies
    local changed=false
    for i=1,initial do
        local v=c.societies[i]
        local l=v.lifecycle
        l.peak=math.max(n(l.peak),n(v.population))
        if v.extinct or v.population<=0 then
            if not v.heritage then archive(world,v,year) end
        else
            local causes,food=pressures(world,v)
            if #causes>0 then l.stress_years=n(l.stress_years)+1; l.good_years=0
            elseif food>=.85 and n(v.stability,.5)>=.60 then l.good_years=n(l.good_years)+1; l.stress_years=0
            else l.good_years=0; l.stress_years=0 end
            local old=l.stage
            if l.stress_years>=3 then l.stage="decline"
            elseif l.good_years>=5 and old=="decline" then l.stage="rebuilding"
            elseif l.good_years>=10 and v.population>=80 then l.stage="flourishing" end
            if l.stage~=old then
                record(world,year,v,l.stage,#causes>0 and table.concat(causes,", ") or "устойчивое снабжение и стабильность")
            end
            if l.stage=="decline" and l.stress_years>=8 and n(v.unrest)>.75 and n(v.stability)<.35
                and year>=n(l.last_fragment_year,-100)+20 then
                local child=civilization.fragment(world,v,year)
                if child then l.last_fragment_year=year; l.stress_years=0; changed=true end
            end
        end
    end
    for i=1,initial do
        local v=c.societies[i]
        if v.extinct and v.heritage and not v.successor_id then
            local child=civilization.revive(world,v,year)
            if child then changed=true end
        end
    end
    local current=1
    for _,v in ipairs(c.societies) do
        if not v.extinct and v.population>0 then
            local era=n((v.technology or {}).era)
            current=math.max(current,era>0 and era+3 or (v.tech_level>=3 and 3 or 2))
        end
    end
    if current~=h.era then
        local previous=h.era
        h.era=current
        bounded(h.era_history,{year=year,from=previous,to=current},64)
        record(world,year,nil,"planet_era",eras[previous].." → "..eras[current])
    end
    return changed
end
-- Normalize existing logs without altering the legacy history field.
local SituationRules=require "scripts.situation_rule_catalog"
local CivicFounding=require "scripts.civic_founding"
local SocietyOrigin=require "scripts.society_origin"
local CivicArrival=require "scripts.civic_arrival"
local DisasterImpact=require "scripts.disaster_impact"
M.disaster_impact=DisasterImpact.read
M.civic_arrival=CivicArrival.read
M.civic_founding=CivicFounding.read
local function normalize(world,source,e)
    local names_by_id = display_names(world)
    local item={source=source,year=n(e.year),kind=e.kind,region_id=n(e.region_id),
        society_id=e.civilization_id or e.a_id or "",species_id=e.species_id or "",
        detail=tostring(e.detail or ""),predecessor_id=e.predecessor_id}
    if source=="disaster" then
        item.kind="disaster"; item.detail=tostring(e.kind).." · ущерб "..string.format("%.0f%%",n(e.severity)*100)
        item.extinctions={}
        for _,id in ipairs(e.extinctions or {}) do item.extinctions[#item.extinctions+1]=id end
        item.region_id=(e.region_ids or {})[1] or 0
        item.ref=tostring(e.id or "")
    elseif source=="extinction" then item.kind="extinction"; item.detail=item.species_id
    elseif source=="speciation" then
        item.kind="speciation"; item.species_id=e.child_species_id or ""
        item.detail=tostring(e.parent_species_id).." → "..item.species_id.." · "..tostring(e.reason or "")
        item.region_id=(e.region_ids or {})[1] or 0
    elseif source=="biome" then item.kind="biome"; item.detail=tostring(e.from).." → "..tostring(e.to)
    elseif source=="recovery" then item.kind="recovery"; item.detail=tostring(e.cause or "")
    elseif source=="civilization" and e.kind=="technology" then item.ref=e.ref
    elseif source=="strategy" or source=="passage" then item.ref=e.ref;item.data=e.data
    elseif source=="creator" then item.ref=tostring(e.event_id or "")
    elseif source=="politics" then item.ref=tostring(e.a_id or "").."|"..tostring(e.b_id or "")
    elseif source=="k2_civic" and e.kind=="k2_civic_reserve_used" then
        item.source="civilization"
        item.ref=e.ref
        item.data=e.data
    elseif source=="k2_tidal_survey" and e.kind=="k2_tidal_survey_measured" then
        item.source="civilization"
        item.ref=e.ref
        item.data=e.data
    elseif source=="shaorn_wild_crossing" and e.kind=="shaorn_wild_crossing_arrived" then
        item.source="adaptation"
        item.ref=e.ref
        item.data=e.data
    elseif source=="adaptation" and e.kind=="kalduzh_dispersal_sustained" then
        item.ref=e.ref
        item.data=e.data -- newly made scalar snapshot, no reference to the simulation receipts
    end
    item.situation=SituationRules.autonomous(source,e)
    item.kind=item.kind or "legacy"
    item.subject_name=names_by_id[item.society_id] or names_by_id[item.species_id] or ""
    item.detail=localize_detail(item.detail,world,names_by_id)
    if e.civic then item.civic=CivicFounding.normalize(item,e.civic) end
    if source=="civilization" and e.society_origin then
        item.society_origin=SocietyOrigin.normalize(item,e.society_origin)
    end
    item.title=names[item.kind] or "Событие мира"
    return item
end
local function signature(e)
    return table.concat({e.kind,e.society_id,e.species_id,tostring(e.region_id),e.detail,e.ref or "",e.predecessor_id or ""},"\31")
end
-- A brief pre-sapient development fact, not a second species or a
-- retrospective reading of the current colony's appearance.
local function local_microshield_event(world)
    local p=world.planet
    local o=p.kalduzh_origin
    local c=type(o)=="table" and o.deep_precursor
    local m=type(c)=="table" and c.microshield
    if type(o)~="table" or o.version~=1 or o.kind~="subglacial"
        or o.model~="k2:experimental-timeline-v1" or o.site==o.shelter
        or type(c)~="table" or c.version~=1 or c.model~="k2:deep-precursor-v1"
        or c.id~="kalduzh_deep_precursor" or c.region_id~=o.site
        or type(m)~="table" or m.version~=1 or m.id~="kalduzh_microshield"
        or m.region_id~=o.site or m.stage~="inherited" then return end
    local year,first=m.first_inherited_year,m.origin_year
    local season,origin_season=m.first_inherited_season,m.origin_season
    local region=p.map.regions[o.site]
    if type(year)~="number" or type(first)~="number" or not (year>=first and first>=1 and year<=world.meta.year)
        or year~=math.floor(year) or first~=math.floor(first)
        or type(season)~="number" or not (season>=1 and season<=4 and season==math.floor(season))
        or type(origin_season)~="number" or not (origin_season>=1 and origin_season<=4 and origin_season==math.floor(origin_season))
        or (year==first and season<=origin_season)
        or type(m.cumulative_birth)~="number" or not (m.cumulative_birth>0 and m.cumulative_birth<math.huge)
        or not region or region.id~=o.site then return end
    return {year=year,region_id=o.site,kind="microshield_inherited",
        detail="Подо льдом выросли потомки, сохранившие мелкоячеистые щитки родительской ветви."}
end
local function positive_mass(m)
    return type(m)=="number" and m>0 and m<=1
end

local function season_stamp(v,max_year)
    if type(v)=="table" and type(v.year)=="number" and type(v.season)=="number"
        and v.year>=1 and v.year<=max_year and v.year%1==0
        and v.season>=1 and v.season<=4 and v.season%1==0 then
        return (v.year-1)*4+v.season
    end
end

-- Publish the first confirmed feeding that supported net growth, not
-- a projected route, a mere arrival, or a promise of permanent settlement.
-- This remains history if the formerly occupied destination later empties.
local function local_dispersal_event(world)
    local p=world.planet
    local o=p.kalduzh_origin
    local d=type(o)=="table" and o.deep_dispersal
    if type(o)~="table" or o.version~=1 or o.kind~="subglacial"
        or o.model~="k2:experimental-timeline-v1" or o.site==o.shelter
        or type(d)~="table" or d.version~=1 or d.model~="k2:direct-seasonal-passage-v1"
        or d.from~=o.site or d.to~=o.shelter
        or (d.phase~="settled" and d.phase~="lost") then return end
    local from,to=p.map.regions[d.from],p.map.regions[d.to]
    if not from or from.id~=d.from or not to or to.id~=d.to then return end
    local depart,arrive,first=d.departure,d.arrival,d.sustained
    local year=world.meta.year
    local left,reached,fed=season_stamp(depart,year),season_stamp(arrive,year),season_stamp(first,year)
    if not left or not reached or not fed or (depart.duration~=1 and depart.duration~=2)
        or reached-left~=depart.duration or fed<=reached
        or not positive_mass(depart.mass) or arrive.mass~=depart.mass
        or not positive_mass(first.mass) or not positive_mass(first.intake) then return end
    if d.phase=="lost" then
        local failed=season_stamp(d.failure,math.huge)
        if not failed or failed<=fed or d.failure.reason~="local_sustenance_failed" then return end
    end
    return {year=first.year,region_id=d.to,kind="kalduzh_dispersal_sustained",
        ref="kalduzh_dispersal:"..d.from..":"..d.to,
        detail="Часть колонии добралась до соседней подлёдной ниши. Позже она получила корм из местных матов, и её биомасса за сезон выросла.",
        data={source_region_id=d.from,target_region_id=d.to,
            departure_year=depart.year,departure_season=depart.season,departure_mass=depart.mass,
            departure_duration=depart.duration,arrival_year=arrive.year,arrival_season=arrive.season,
            arrival_mass=arrive.mass,sustained_season=first.season,sustained_mass=first.mass,
            consumed=first.intake}}
end

local function civic_reserve_event(world)
    local p=world.planet
    local o=p.kalduzh_origin
    local r=type(o)=="table" and o.civic_reserve_first_use
    if type(o)~="table" or o.version~=1 or o.kind~="subglacial"
        or o.model~="k2:experimental-timeline-v1" or type(r)~="table" or r.version~=1
        or r.region_id~=o.site or r.society_id~=o.community_id or type(r.society_id)~="string"
        or type(r.settlement_id)~="string" or r.source_id~="kalduzh_dark_mats" then return end
    local now=season_stamp(r,world.meta.year)
    local place=p.map.regions[o.site]
    if not now or not place or place.id~=o.site or type(r.lot_tick)~="number" or r.lot_tick<1
        or r.lot_tick%1~=0 or r.lot_tick>=now or r.expires_tick~=r.lot_tick+12
        or now>=r.expires_tick or not positive_mass(r.requested) or not positive_mass(r.spent)
        or not positive_mass(r.reserve_before) or r.spent>r.reserve_before
        or type(r.reserve_left)~="number" or r.reserve_left~=r.reserve_before-r.spent
        or type(r.local_amount)~="number" or not (r.local_amount>=0 and r.local_amount<r.requested)
        or r.covered~=r.local_amount+r.spent or r.covered>r.requested+1e-12 then return end
    local function percent(amount)
        return amount>=r.requested and 100 or math.min(99,math.floor(amount/r.requested*100+.5))
    end
    local before,after=percent(r.local_amount),percent(r.covered)
    local season=({"Весной","Летом","Осенью","Зимой"})[r.season]
    local actor=type(r.actor_id)=="string" and r.actor_id~="" and type(r.actor_name)=="string" and r.actor_name~=""
        and type(r.lineage_id)=="string" and r.lineage_id~="" and r.actor_name or nil
    local detail=actor and ("%s местных матов хватало на %d%% пайка. %s выдал корм из общего запаса; вместе с ним хватило на %d%%."):format(
        season,before,actor,after)
        or ("%s местных матов хватало на %d%% пайка. Община достала корм из запаса; вместе с ним хватило на %d%%."):format(season,before,after)
    return {year=r.year,region_id=r.region_id,civilization_id=r.society_id,kind="k2_civic_reserve_used",
        ref="k2_civic_reserve:"..r.settlement_id..":"..r.lot_tick,
        detail=detail,
        data={season=r.season,settlement_id=r.settlement_id,source_id=r.source_id,lot_tick=r.lot_tick,
            local_amount=r.local_amount,requested=r.requested,spent=r.spent,reserve_before=r.reserve_before,
            reserve_left=r.reserve_left,covered=r.covered,actor_id=actor and r.actor_id,
            actor_name=actor,lineage_id=actor and r.lineage_id}}
end

-- A winter fact is not a forecast or a route. Freeze only the witnesses
-- from the completed local autumn+winter transaction, never today's coast.
local function tidal_survey_event(world)
    local r=TidalSurvey.status(world)
    if not r or r.status~="measured" then return end
    local o=world.planet.kalduzh_origin
    local a,b=r.autumn,r.winter
    local regions=world.planet.map.regions
    local home,other=regions[r.region_id],regions[r.target_region_id]
    if not home or home.id~=r.region_id or not other or other.id~=r.target_region_id
        or o.site~=r.region_id or r.society_id~=o.community_id
        or type(r.society_id)~="string" or r.society_id==""
        or type(r.settlement_id)~="string" or r.settlement_id==""
        or not a.home.water_condition or not season_stamp(b,world.meta.year) then return end
    local ref=table.concat({"k2-shore",world.meta.seed,r.settlement_id,r.region_id,r.target_region_id,a.year,a.season},":")
    if r.choice_id~=ref then return end
    return {year=b.year,region_id=r.region_id,civilization_id=r.society_id,
        kind="k2_tidal_survey_measured",ref=ref,
        data={model=r.model,settlement_id=r.settlement_id,target_region_id=r.target_region_id,
            autumn_season=a.season,winter_season=b.season,
            autumn_home_in_range=a.home.water_condition,autumn_other_in_range=a.refuge.water_condition,
            winter_home_in_range=b.home.water_condition,winter_other_in_range=b.refuge.water_condition,
            autumn_home_index=a.home.water_index,autumn_other_index=a.refuge.water_index,
            winter_home_index=b.home.water_index,winter_other_index=b.refuge.water_index,
            source_id=r.payment.source_id,food_spent=r.payment.food,mineral_spent=r.payment.minerals}}
end

-- Arrived is written only after the actual cool-window check and both
-- ecological ledgers were updated. Availability might expire, but the
-- historical amount is what arrived, not today's carried reserve.
local function shaorn_crossing_event(world)
    local r=ShaornCrossing.status(world)
    if not r or r.phase~="arrived" or type(r.species_id)~="string" or r.species_id==""
        or type(r.lineage_id)~="string" or r.lineage_id=="" then return end
    local d,a=r.depart,r.arrival
    local left,arrived=season_stamp(d,world.meta.year),season_stamp(a,world.meta.year)
    local map=world.planet.map.regions
    local home,other=map[r.from],map[r.to]
    if not left or not arrived or left~=arrived or left~=r.tick
        or r.year~=a.year or r.season~=a.season or r.from==r.to or not home or home.id~=r.from
        or not other or other.id~=r.to then return end
    local witness=world.planet.shaorn_origin.precursor_observation
    if type(witness.tick)~="number" or witness.tick>=r.tick or witness.species_id~=r.species_id
        or witness.lineage_id~=r.lineage_id then return end
    local ref=table.concat({"shaorn-wild-crossing",world.meta.seed,r.from,r.to,r.species_id,r.tick},":")
    if r.choice_id~=ref or not positive_mass(d.biomass) or d.biomass>.1 or a.biomass~=d.biomass
        or type(d.source_before)~="number" or not (d.source_before>=1 and d.source_before<math.huge)
        or d.biomass~=math.min(.1,d.source_before*.06) or d.source_after~=d.source_before-d.biomass
        or type(a.destination_before)~="number" or not (a.destination_before>=.35 and a.destination_before<math.huge)
        or a.destination_after~=a.destination_before+d.biomass
        or not positive_mass(d.water_taken) or d.water_taken~=d.biomass*.08
        or not positive_mass(d.fresh_before) or d.fresh_after~=d.fresh_before-d.water_taken
        or type(d.fresh_after)~="number" or d.fresh_after<.015
        or a.carried~=d.water_taken or not positive_mass(a.used) or not positive_mass(a.delivered)
        or a.delivered~=a.carried-a.used then return end
    local held=r.cohort_water
    if type(held)~="table" or held.region_id~=r.to or held.kind~="carried_in_group"
        or held.valid_through_tick~=r.tick
        or (held.remaining~=a.delivered and not (held.remaining==0 and held.retention_ended==true)) then return end
    return {year=a.year,region_id=r.to,species_id=r.species_id,kind="shaorn_wild_crossing_arrived",ref=ref,
        data={model=r.model,from_region_id=r.from,to_region_id=r.to,season=a.season,
            species_id=r.species_id,lineage_id=r.lineage_id,biomass=a.biomass,
            carried=a.carried,used=a.used,delivered=a.delivered}}
end

function M.collect(world,native_disaster)
    local h=M.initialize(world)
    local b,cl,c=world.planet.biosphere,world.planet.climate,world.civilization
    local sources={
        {"disaster",cl.disaster_log},{"extinction",b.extinction_log},{"speciation",b.speciation_log},
        {"biome",cl.biome_change_log},{"recovery",(b.recovery_state or {}).events},
        {"civilization",c.events},{"politics",(c.politics or {}).events},
        {"creator",world.creator.log},{"lifecycle",h.lifecycle_events}
    }
    if Projects.enabled(world) then
        local reports={}
        for _,e in ipairs(Projects.journal(world)) do
            if e.kind=="strategic_finished" or e.kind=="strategic_failed"
                or (e.kind=="strategic_work" and e.data.measure.house_work) then reports[#reports+1]=e end
        end
        if #reports>0 then sources[#sources+1]={"strategy",reports} end
    end
    local passage_reports={}
    for _,e in ipairs(Passages.journal(world)) do
        if e.kind~="passage_planned" then passage_reports[#passage_reports+1]=e end
    end
    if #passage_reports>0 then sources[#sources+1]={"passage",passage_reports} end
    local civic=civic_reserve_event(world)
    if civic then sources[#sources+1]={"k2_civic",{civic}} end
    local survey=tidal_survey_event(world)
    if survey then sources[#sources+1]={"k2_tidal_survey",{survey}} end
    local crossing=shaorn_crossing_event(world)
    if crossing then sources[#sources+1]={"shaorn_wild_crossing",{crossing}} end
    local microshield,dispersal=local_microshield_event(world),local_dispersal_event(world)
    if microshield or dispersal then
        local adaptation={}
        if microshield then adaptation[#adaptation+1]=microshield end
        if dispersal then adaptation[#adaptation+1]=dispersal end
        sources[#sources+1]={"adaptation",adaptation}
    end
    local pending={}
    for order,source in ipairs(sources) do
        local key,list=source[1],source[2] or {}
        local cursor=h.cursors[key] or {year=-1,counts={}}
        local newest,counts=cursor.year,{}
        local seen={}
        for index,e in ipairs(list) do
            local year=n(e.year)
            if year>=cursor.year then
                local item=normalize(world,key,e)
                local sig=signature(item)
                if year>newest then newest=year; counts={} end
                local token=tostring(year).."\30"..sig
                seen[token]=(seen[token] or 0)+1
                if year==newest then counts[sig]=seen[token] end
                if year>cursor.year or seen[token]>n(cursor.counts[sig]) then
                    -- Only the object just produced by the official climate
                    -- step. Loading/recollecting an old raw log never adds proof.
                    if key=="disaster" and e==native_disaster and e.year==world.meta.year and e.id==cl.event_sequence then
                        item.disaster_impact=DisasterImpact.project(e,world.planet.map.regions,b.species)
                    end
                    item.order=order; item.index=index
                    pending[#pending+1]=item
                end
            end
        end
        if newest==cursor.year then
            for sig,count in pairs(cursor.counts) do counts[sig]=math.max(count,n(counts[sig])) end
        end
        h.cursors[key]={year=newest,counts=counts}
    end
    table.sort(pending,function(a,b)
        if a.year~=b.year then return a.year<b.year end
        if a.order~=b.order then return a.order<b.order end
        return a.index<b.index
    end)
    for _,e in ipairs(pending) do
        h.sequence=h.sequence+1
        e.id=h.sequence
        e.order=nil; e.index=nil
        -- Only link actual logged relationships, not guessed correlations.
        local applied=e.source=="strategy" and e.kind=="strategic_finished" and e.data
            and e.data.family=="workshop_practical" and e.data.measure and e.data.measure.last
        if applied and type(applied.native_ref)=="string" then
            for i=#h.entries,1,-1 do
                local p=h.entries[i]
                if p.source=="civilization" and p.kind=="technology" and p.ref==applied.native_ref
                    and p.society_id==e.society_id then e.related_id=p.id;break end
            end
        end
        if e.source=="creator" or e.kind=="peace" or e.predecessor_id or e.kind=="extinction" or e.kind=="collapse_record" or e.kind=="k2_civic_reserve_used" or e.kind=="k2_tidal_survey_measured" then
        for i=#h.entries,1,-1 do
            local p=h.entries[i]
            local related=false
            if e.source=="creator" and p.source=="creator" and e.ref==p.ref then related=true
            elseif e.kind=="peace" and p.kind=="war" and e.ref==p.ref then related=true
            elseif e.predecessor_id and p.society_id==e.predecessor_id and
                (p.kind=="collapse_record" or p.kind=="decline" or p.kind=="founding") then related=true
            elseif e.kind=="extinction" and p.kind=="disaster" and p.year==e.year then
                for _,id in ipairs(p.extinctions or {}) do if id==e.species_id then related=true end end
            elseif e.kind=="collapse_record" and p.kind=="collapse" and p.society_id==e.society_id then related=true
            elseif (e.kind=="k2_civic_reserve_used" or e.kind=="k2_tidal_survey_measured")
                and p.kind=="founding" and p.society_id==e.society_id and p.region_id==e.region_id then related=true end
            if related then e.related_id=p.id; break end
        end
        end
        FamilyArchive.append(world,e)
    end
    return #pending
end
-- Use only the authoritative completed normal transaction, after all native
-- events for this season have their IDs. This row is not a new run/cursor.
local function same_value(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not same_value(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
function M.commit_civic_arrival(world,quote,command,key,event)
    local row=CivicArrival.capture(quote,command,key,event)
    if not row then return nil,"invalid_civic_arrival" end
    local h=world.chronicle
    local existing
    for i=#h.entries,1,-1 do
        local e=h.entries[i]
        if e.kind==CivicArrival.KIND and e.ref==row.ref then
            if existing or not CivicArrival.read(e) or e.region_id~=row.region_id or e.year~=row.year
                or e.society_id~=row.society_id or not same_value(e.arrival,row.arrival) then
                return nil,"conflicting_civic_arrival"
            end
            existing=e.id
        end
    end
    if existing then return existing end
    if row.year~=world.meta.year then return nil,"civic_arrival_not_current" end
    row.subject_name=display_names(world)[row.society_id] or ""
    h.sequence=h.sequence+1
    row.id=h.sequence
    FamilyArchive.append(world,row)
    return row.id
end

local biosphere_sources={speciation=true,extinction=true,biome=true,recovery=true,adaptation=true}
function M.page(world,offset,filter,limit)
    local h=world.chronicle
    local out,total={},0
    offset=math.max(0,math.floor(n(offset)))
    limit=math.max(1,math.min(30,math.floor(n(limit,8))))
    if filter=="prologue" then
        local rows=require("scripts.chronicle_prologue").read(world)
        for i=offset+1,math.min(#rows,offset+limit) do out[#out+1]=rows[i] end
        return out,#rows,eras[h.era]
    end
    for i=#h.entries,1,-1 do
        local e=h.entries[i]
        if not filter or filter=="all" or e.source==filter or
            (filter=="biosphere" and biosphere_sources[e.source]) or
            (filter=="observed" and e.situation and SituationRules.observation(e)) then
            total=total+1
            if total>offset and #out<limit then out[#out+1]=e end
        end
    end
    return out,total,eras[h.era]
end
return M
