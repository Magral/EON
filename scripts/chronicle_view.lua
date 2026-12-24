local SpeciesNames=require "scripts.species_names"
-- Read-only presentation of the retained causal log, including old saves.
local M={}
local SocietyOrigin=require "scripts.society_origin"
local ProjectResult=require "scripts.chronicle_project_result"
local PassageResult=require "scripts.chronicle_passage_result"
function M.project_result(event,entries,world)
    local result=ProjectResult.read(event,entries) or PassageResult.read(event,entries)
    if result then
        if result.exchange_credential then
            result.signed_contract=PassageResult.project_pair(event,entries)
            if result.signed_contract then result.body=result.body.." По этому проекту подписали договор." end
        elseif event.kind=="passage_signed" then
            result.support_project=PassageResult.project_pair(event,entries)
        elseif world and result.contract then
            local legacy=require("scripts.chronicle_house_legacy").read(world,event,result)
            if legacy and result.legacy_facts then
                result.body,result.record_note=legacy,result.legacy_facts
            end
        end
    end
    if result and world and event.source=="passage" and not result.record_note then
        local story=PassageResult.order_scene(world,event,entries,result)
        if story then
            result.body,result.contract,result.record_note=story.body,story.contract,story.record_note
            result.previous_delivery=story.previous_delivery
        end
    end
    if result and world and event.source=="strategy" and event.kind=="strategic_finished"
        and (event.data.family=="workshop_retool" or event.data.family=="workshop_practical") then
        local story=require("scripts.chronicle_workshop_story").read(world,event,result)
        if story then
            result.body=story
            if event.data.family=="workshop_retool" and result.applied_training then
                result.applied_caption="Запись прикладной работы"
            end
        end
    end
    if result and world and event.source=="strategy" and event.kind=="strategic_finished" and result.paid_entry
        and (event.data.family=="workshop_retool" or event.data.family=="partnership") then
        local continuation=require("scripts.chronicle_house_continuity").read(world,event,result)
        if continuation then
            result.body,result.record_note=continuation.body,continuation.note
            result.continued_shipment=continuation.shipment
        end
    end
    return result
end
function M.passage_links(event,project,cause,effect,is_list)
    if project then
        if not cause then
            if is_list or not event.related_id then cause=project.contract end
            if not cause and not event.related_id then cause=project.support_project end
        end
        if not effect then effect=project.execution or project.signed_contract end
    end
    return cause,effect
end
-- The native opening is stored earlier in the same year's ledger.
-- Label the witnessed workshop chain in player order, not row order.
function M.workshop_links(project,cause,effect)
    if project then
        if project.prepared_by and project.technology_opening==cause and not effect then
            return project.prepared_by,project.technology_opening
        end
        if not effect then effect=project.applied_training end
    end
    return cause,effect
end
local category={
    disaster="Бедствия", extinction="Биосфера", speciation="Биосфера", biome="Биосфера",
    adaptation="Биосфера", recovery="Биосфера", creator="Создатель", politics="Политика", civilization="Общество",
    lifecycle="Эпохи", passage="Договоры"
}
local artwork={
    disaster="famine", extinction="disease", speciation="evolution", biome="insight",
    recovery="recovery", creator="insight", politics="war", civilization="agriculture",
    lifecycle="space"
}
local creator_scene={
    recovery="Раненая биосфера", disease="Болезнь среди живых видов", famine="Поселение на грани голода",
    war="Общества на грани разрушения", insight="Время открытий", evolution="Выживание эволюционной линии"
}
local creator_choice={
    restore="Восстановление среды", adapt="Поддержка выживших", heal="Ослабление болезни",
    immunity="Усиление иммунитета", relief="Дар пищи", conserve="Охрана природы",
    mediate="Знак мира", shelter="Защита жителей", inspire="Дар вдохновения", diversify="Новая ниша"
}
local creator_art={
    heal="disease", immunity="disease", restore="recovery", adapt="evolution",
    relief="famine", conserve="recovery", mediate="war", shelter="war",
    inspire="insight", diversify="evolution"
}
local biome_by_name={
    ["океан"]="ocean", ["тундра"]="tundra", ["хвойный лес"]="boreal_forest",
    ["умеренный лес"]="temperate_forest", ["влажный лес"]="rainforest", ["луга"]="grassland",
    ["саванна"]="savanna", ["пустыня"]="desert", ["болотистые земли"]="wetland",
    ["горные области"]="alpine"
}
function M.biomes(event)
    if event.source~="biome" or type(event.region_id)~="number" or event.region_id%1~=0
        or event.region_id<1 or type(event.detail)~="string" then return end
    local from,to=event.detail:match("^(.-) → (.-)$")
    return biome_by_name[from],biome_by_name[to]
end
local function creator_effect(event)
    return event.kind=="effect_complete" or event.kind=="effect_lost"
end
function M.art(event)
    if event.source=="civilization" and event.kind=="k2_tidal_survey_measured" then return "insight" end
    if event.source=="creator" then
        local v=event.detail
        if creator_scene[v] then return v end
        if creator_art[v] then return creator_art[v] end
    end
    return artwork[event.source] or "insight"
end
function M.category(event)
    return category[event.source] or "Событие мира"
end
local civilization_detail={
    expansion="Освоена новая территория", resettlement="Переселение", ["population collapse"]="Численность населения резко сократилась"
}
-- Historical actor and dates come from the retained witnessed action, not
-- a lookup of who holds the duty today. This also survives a lost town.
local scene_seasons={"Весной","Летом","Осенью","Зимой"}
function M.civic_reserve_scene(world,event)
    if not world or not event or event.kind~="k2_civic_reserve_used" or event.source~="civilization" then return end
    local d=event.data
    local o=world.planet.kalduzh_origin
    local r=type(o)=="table" and o.civic_reserve_first_use
    if type(d)~="table" or type(r)~="table" or r.version~=1
        or o.kind~="subglacial" or o.site~=event.region_id or o.community_id~=event.society_id
        or r.region_id~=event.region_id or r.society_id~=event.society_id or r.year~=event.year
        or r.settlement_id~=d.settlement_id or r.season~=d.season or r.lot_tick~=d.lot_tick
        or r.actor_id~=d.actor_id or r.actor_name~=d.actor_name or r.lineage_id~=d.lineage_id
        or type(d.actor_id)~="string" or d.actor_id=="" or type(d.actor_name)~="string" or d.actor_name==""
        or not scene_seasons[d.season] or type(d.lot_tick)~="number" or d.lot_tick%1~=0
        or d.lot_tick<1 or d.lot_tick>=(event.year-1)*4+d.season
        or r.source_id~="kalduzh_dark_mats" or d.source_id~=r.source_id
        or type(d.spent)~="number" or not (d.spent>0 and d.spent==r.spent)
        or type(d.requested)~="number" or not (d.requested>0 and d.requested==r.requested)
        or type(d.covered)~="number" or d.covered~=r.covered or d.reserve_left~=r.reserve_left then return end
    local saved_year=math.floor((d.lot_tick-1)/4)+1
    local saved_season=(d.lot_tick-1)%4+1
    local who=d.actor_name
    local beginning=("Матов в подлёдной нише становилось меньше. На паёк их пока хватало. %s %d-го года %s отложил часть корма для общины."):format(
        scene_seasons[saved_season],saved_year,who)
    local issued=d.reserve_left==0 and "выдал всё, что оставалось в запасе" or "выдал часть запасённого корма"
    local outcome=d.covered<d.requested and "Корма стало больше, но полного пайка не вышло." or "Вместе со свежим кормом этого хватило на полный паёк."
    local ending=("%s %d-го года сбор подо льдом снова не дотянул до пайка. %s %s. %s"):format(
        scene_seasons[d.season],event.year,who,issued,outcome)
    return {title=who.." открывает запас",actor_name=who,region_id=event.region_id,
        prepared_year=saved_year,prepared_season=saved_season,issued_year=event.year,issued_season=d.season,
        text=beginning.."\n\n"..ending}
end

-- Lay text uses only the saved comparison, not conditions visible today.
local function survey_detail(event)
    local d=event.data
    if type(d)~="table" or d.model~="k2:local-shore-survey-v1"
        or d.autumn_season~=3 or d.winter_season~=4 or d.autumn_home_in_range~=true
        or type(d.autumn_other_in_range)~="boolean" or type(d.winter_home_in_range)~="boolean"
        or type(d.winter_other_in_range)~="boolean" then return "Сравнение берегов не сохранилось." end
    local autumn=d.autumn_other_in_range and "Осенью замеры воды у двух берегов укладывались в один диапазон."
        or "Осенью замер воды у своего берега уложился в диапазон, у соседнего — нет."
    local winter
    if d.winter_home_in_range and d.winter_other_in_range then
        winter=d.autumn_other_in_range and "Зимой показатели обоих берегов остались в этих пределах."
            or "К зимнему замеру показатель соседнего берега тоже вошёл в этот диапазон."
    elseif d.winter_other_in_range then
        winter="К зиме у своего берега показатель вышел за пределы, у соседнего оказался в них."
    elseif d.winter_home_in_range then
        winter=d.autumn_other_in_range and "К зиме в этих пределах остался только свой берег."
            or "Зимний замер не изменил картину: в пределах диапазона остался только свой берег."
    else
        winter="К зиме ни один из двух берегов не остался в пределах диапазона."
    end
    return autumn.." Община выделила корм и минералы на зимнюю проверку. "..winter
end

local function crossing_story_data(event)
    if not event or event.source~="adaptation" or event.kind~="shaorn_wild_crossing_arrived" then return end
    local d=event.data
    if type(d)~="table" or d.model~="shaorn:wild-water-crossing-v1" or not scene_seasons[d.season]
        or d.to_region_id~=event.region_id or type(d.from_region_id)~="number" or d.from_region_id<1
        or type(d.to_region_id)~="number" or d.to_region_id<1 or d.from_region_id==d.to_region_id
        or type(d.carried)~="number" or type(d.used)~="number" or type(d.delivered)~="number"
        or not (d.used>0 and d.delivered>0 and d.carried<=1 and d.delivered==d.carried-d.used) then return end
    return d
end

-- Map consumers may link the two actual regions, but never infer a still
-- open connection or a fresh water reserve from this historical receipt.
function M.shaorn_crossing_sites(world,event)
    local d=crossing_story_data(event)
    if not d then return end
    local map=world.planet.map.regions
    local src,dest=map[d.from_region_id],map[d.to_region_id]
    if not src or src.id~=d.from_region_id or not dest or dest.id~=d.to_region_id then return end
    return {from_region_id=src.id,to_region_id=dest.id}
end

function M.founding_body(event,world)
    return SocietyOrigin.body(event,world and function(id) return SpeciesNames.display(world.meta.seed,id) end)
end

-- A refounding is not a family reunion. Names may match; link history by IDs.
local function revival_detail(e,w)
    local fallback="В Хронике отмечено новое общество. Подробности его связи с прежним не сохранились."
    local function pos(n) return type(n)=="number" and n>=1 and n%1==0 end
    if not w or type(e.society_id)~="string" or e.society_id=="" or type(e.predecessor_id)~="string"
        or e.predecessor_id=="" or e.society_id==e.predecessor_id or not pos(e.year) or not pos(e.region_id)
        or not w.meta or not pos(w.meta.year) or e.year>w.meta.year then return fallback end
    local prev,next_society
    for _,s in ipairs((w.civilization or {}).societies or {}) do
        if s.id==e.predecessor_id then prev=s elseif s.id==e.society_id then next_society=s end
    end
    local lost=prev and type(prev.heritage)=="table" and prev.heritage.year
    if not (prev and next_society and prev.extinct==true and prev.successor_id==next_society.id
        and next_society.predecessor_id==prev.id and type(prev.species_id)=="string" and prev.species_id~=""
        and prev.species_id==next_society.species_id and next_society.origin_year==e.year
        and pos(lost) and lost<e.year) then return fallback end
    -- A region belongs to the event, not to the successor's current capital.
    return ("В %d-м году прежняя община распалась. В %d-м в регионе %d появилось новое поселение того же вида."):format(lost,e.year,e.region_id)
end

function M.detail(event,world)
    if event.source=="politics" and event.kind=="government" then
        local prose=require("scripts.chronicle_government").read(world,event)
        if prose then return prose end
    end
    if event.source=="passage" and event.kind=="passage_ended" then
        local expiry=PassageResult.expiry_prose(world,event)
        if expiry then return expiry end
    end
    if event.source=="civilization" and event.kind=="revival" then return revival_detail(event,world) end
    local founding=M.founding_body(event,world)
    if founding then return founding end
    if M.is_disaster(event) then return "Сохранилась запись о бедствии." end
    if event.source=="adaptation" and event.kind=="shaorn_wild_crossing_arrived" then
        local d=crossing_story_data(event)
        if not d then return "Запись о переходе не сохранилась полностью." end
        return scene_seasons[d.season].." прохлады хватило, чтобы дикая группа спустилась с полки в низину. "..
            "Часть пресной воды ушла в пути. Остаток дошёл вместе с группой."
    end
    if event.source=="civilization" and event.kind=="k2_tidal_survey_measured" then return survey_detail(event) end
    local detail=event.detail or ""
    if event.source=="creator" then
        if creator_effect(event) then return creator_choice[detail] or detail end
        return creator_scene[detail] or detail
    end
    if event.source=="civilization" then detail=civilization_detail[detail] or detail end
    local subject=event.subject_name or ""
    if world then
        local seed=world.meta.seed
        if event.source=="extinction" and event.species_id and event.species_id~="" then
            return SpeciesNames.display(seed,event.species_id)
        elseif event.source=="speciation" and event.species_id and event.species_id~="" then
            local child=SpeciesNames.find(world,event.species_id)
            local parent=child and child.parent_species_id or event.species_id:match("^(.-)_s%d+$")
            if parent then
                local reason=detail:match("^.* · (.*)$")
                return SpeciesNames.display(seed,parent).." → "..SpeciesNames.display(seed,event.species_id)
                    ..(reason and " · "..reason or "")
            end
        elseif event.society_id and event.society_id~="" then
            for _,society in ipairs(world.civilization.societies or {}) do
                if society.id==event.society_id and society.name==subject then
                    local name=SpeciesNames.society(world,society)
                    local taxon=event.kind=="founding" and SpeciesNames.find(world,society.species_id)
                    if taxon and detail==taxon.name then
                        detail=SpeciesNames.role(taxon)
                    else
                        local a,b=detail:find(subject,1,true)
                        if a and name and name~=subject then detail=detail:sub(1,a-1)..name..detail:sub(b+1) end
                    end
                    subject=name or subject
                    break
                end
            end
        end
    end
    if detail=="" then return subject end
    if subject~="" and not detail:find(subject,1,true) then return subject.." · "..detail end
    return detail
end
-- Only a retained observation can open a historical site. Today's biomass
-- may be zero: it is not evidence for or against the earlier inheritance.
function M.microshield_site(world,event)
    if not event or event.source~="adaptation" or event.kind~="microshield_inherited" then return end
    local p=world.planet
    local o=p.kalduzh_origin
    local c=require("scripts.kalduzh_food_view").colony(p)
    local m=c and o.deep_precursor.microshield
    if not c or c.region_id~=event.region_id or type(m)~="table"
        or m.version~=1 or m.id~="kalduzh_microshield" or m.region_id~=c.region_id
        or m.stage~="inherited" or m.first_inherited_year~=event.year
        or type(event.year)~="number" or not (event.year>=1 and event.year<=world.meta.year)
        or type(m.cumulative_birth)~="number" or not (m.cumulative_birth>0 and m.cumulative_birth<math.huge)
        then return end
    return c
end

function M.index(world)
    local by_id,effect_by_cause={},{}
    for _,event in ipairs(world.chronicle.entries) do
        if event.id then by_id[event.id]=event end
        local cause_id=event.related_id
        if cause_id and not effect_by_cause[cause_id] then
            effect_by_cause[cause_id]=event
        end
    end
    return { by_id=by_id,effect_by_cause=effect_by_cause }
end

function M.links(world,id,index)
    index=index or M.index(world)
    local event=index.by_id[id]
    if not event then return end
    -- Only explicit links are shown. The older end may have aged out of the log.
    return event,index.by_id[event.related_id],index.effect_by_cause[id]
end


-- One optional archival cross-reference, not a cause, a task or an invented scene.
function M.editorial_link(world,e)
    if type(e)~="table" or type(world)~="table" or type(world.chronicle)~="table" then return end
    local id=e.id
    local function pos(n) return type(n)=="number" and n>=1 and n%1==0 end
    local function protected(r) return r.civic or r.decision or r.explicit_outcome end
    local function anchor(r) return r.source=="civilization" and (r.kind=="school" or r.kind=="university" or r.kind=="settlement") end
    if not pos(id) or not pos(e.year) or not anchor(e) or protected(e) or type(e.society_id)~="string"
        or not e.society_id:match("^civilization_%d+$") then return end
    local observe=require("scripts.situation_rule_catalog").observation
    local function obs(r) local ok,v=pcall(observe,r);return ok and v end
    local h=obs(e);if not h then return end
    local first=math.max(1,id-64)
    local ix={}
    for _,r in pairs(world.chronicle.entries or {}) do
        if type(r)=="table" and pos(r.id) and r.id>=first and r.id<=id then
            if ix[r.id] then return end
            ix[r.id]=r
        end
    end
    if ix[id]~=e then return end
    for i=first,id-1 do if not ix[i] then return end end
    local function same(a,b) return a.kind=="settlement" and b.kind=="settlement" and a.id==b.id and a.region_id==b.region_id end
    local function caption(p,q,n)
        if p.rule_id=="settlement_expansion" and same(p.actors[2],q.actors[1]) then
            return q.rule_id=="education_institution" and "Основание этого посёлка" or "Основание посёлка отправления"
        elseif p.rule_id=="education_institution" and q.rule_id=="settlement_expansion" and same(p.actors[1],q.actors[1]) then
            return n=="school" and "Школа в посёлке отправления" or "Университет в посёлке отправления"
        elseif p.rule_id=="education_institution" and q.kind=="university" and n=="school" and same(p.actors[1],q.actors[1]) then
            return "Школа в этом же посёлке"
        end
    end
    local prior,polity={},nil
    for i=id-1,first,-1 do
        local r=ix[i]
        if r.society_id==e.society_id then
            if anchor(r) then
                local p=obs(r)
                if not p or not pos(r.year) or r.year>e.year then break end
                if not protected(r) then
                    local note=caption(p,h,r.kind)
                    if note and r.year<e.year then
                        for _,q in ipairs(prior) do if caption(p,q,r.kind) then note=nil;break end end
                        if note then return r,"СВЯЗАНО С МЕСТОМ",note end
                    end
                end
                prior[#prior+1]=p
            elseif not polity and #prior==0 and not protected(r) and r.region_id==0 and pos(r.year)
                and r.year<=e.year and e.year-r.year<=24 and type(r.detail)=="string" and r.detail~=""
                and #r.detail<=180 and not r.detail:find("%c") and r.detail~="legacy" then
                local note=r.source=="civilization" and (r.kind=="technology" and "Освоена технология"
                    or r.kind=="scientific_discovery" and "Научное открытие")
                    or r.source=="politics" and r.kind=="government" and r.ref==r.society_id.."|"
                    and r.detail:find(" → ",1,true) and "Смена формы правления"
                if note then polity={r,"В ЛЕТОПИСИ ОБЩЕСТВА",note} end
            end
        end
    end
    if polity then return unpack(polity) end
end

local society_milestones={
    era_transition="ТЕХНОЛОГИИ ОБЩЕСТВА",
    energy_crisis="ЭНЕРГИЯ ОБЩЕСТВА",
    energy_recovery="ЭНЕРГИЯ ОБЩЕСТВА",
}
local energy_detail={energy_crisis="Энергетический кризис",energy_recovery="Энергоснабжение восстановлено"}
local energy_title={energy_crisis="Начался энергетический кризис",energy_recovery="Энергоснабжение восстановилось"}
local era_names=require("scripts.technology").eras()

function M.society_milestone_kind(event)
    return type(event)=="table" and event.source=="civilization" and society_milestones[event.kind] or nil
end

-- These are whole-society entries, never a place. Archive text has to agree
-- with the same society's retained era ledger; today's technology/energy
-- values are not a historical measurement.
function M.society_milestone(world,event,proof)
    local caption=M.society_milestone_kind(event)
    if not caption or event.region_id~=0 or type(event.society_id)~="string" or event.society_id==""
        or type(event.year)~="number" or event.year%1~=0 or event.year<1 or event.year>world.meta.year then return end
    -- The caller may supply a verified durable receipt from the shared
    -- turn controller. Do not require that the older native event remains.
    local archived=event.kind=="era_transition" and type(proof)=="table"
        and proof.model=="eon:ordinary-era-proof-v1" and proof.version==1
        and proof.event_id==event.id and proof.society_id==event.society_id and proof.year==event.year
        and type(proof.from)=="number" and type(proof.to)=="number"
        and proof.from%1==0 and proof.from>=0 and proof.to==proof.from+1 and proof.to<#era_names
    local society
    for _,v in ipairs(world.civilization.societies or {}) do
        if v.id==event.society_id then
            if society then return end
            society=v
        end
    end
    if not archived and (not society or type(society.origin_year)~="number" or society.origin_year>event.year) then return end
    local number=event.society_id:match("^civilization_(%d+)$")
    local name=SpeciesNames.society(world,society) or event.subject_name
    if not name or name=="" then name=number and "Общество "..number or "Общество" end
    local plate={caption=caption,society=name,year=event.year,kind=event.kind}
    if event.kind=="era_transition" then
        local dest,witness
        if archived then
            dest=proof.to
        else
            for _,row in ipairs(society.technology and society.technology.history or {}) do
                if row.year==event.year then
                    if witness then return end
                    witness=row
                end
            end
            dest=witness and witness.era
            if type(dest)~="number" or dest%1~=0 or dest<1 or dest>=#era_names then return end
        end
        local from,to=era_names[dest].name,era_names[dest+1].name
        if not archived and (witness.name~=to or event.detail~=from.." → "..to) then return end
        plate.archived=not not archived
        plate.from,plate.to=from,to
        plate.title="Новая технологическая эпоха"
        plate.body="Эпоха «"..from.."» сменилась эпохой «"..to.."». Изменение относится ко всему обществу."
    else
        if event.detail~=energy_detail[event.kind] then return end
        plate.title=energy_title[event.kind]
        plate.body=event.kind=="energy_crisis" and "В хронике общества отмечено начало перебоев с энергоснабжением."
            or "В хронике общества отмечено восстановление энергоснабжения."
    end
    return plate
end

-- A generic map link follows only the archive's own numeric region.
-- Records with dedicated multi-site / physical proof readers must not fall
-- back to a lone region number when that proof is missing.
local dedicated_sites={kalduzh_dispersal_sustained=true,microshield_inherited=true,
    k2_tidal_survey_measured=true,k2_civic_reserve_used=true,shaorn_wild_crossing_arrived=true}
local function grid_index(v,min,max)
    return type(v)=="number" and type(max)=="number" and v%1==0 and v>=min and v<=max
end

local hazard_name={
    drought="Засуха",heatwave="Волна жары",cold_snap="Резкое похолодание",flood="Наводнение",
    wildfire="Природный пожар",storm="Буря",volcanic_winter="Вулканическая зима"
}

-- Older normalized rows already localized a subset of hazard names.
local legacy_hazard={
    ["засуха"]="drought",["наводнение"]="flood",
    ["лесной пожар"]="wildfire",["вулканическая зима"]="volcanic_winter"
}

function M.is_disaster(e)
    return type(e)=="table" and e.source=="disaster" and e.kind=="disaster"
end

local function exact_grid(map,id)
    if type(map)~="table" or type(map.regions)~="table" or not grid_index(map.width,1,math.huge)
        or not grid_index(map.height,1,math.huge) or not grid_index(id,1,#map.regions) then return end
    local r=map.regions[id]
    if type(r)=="table" and r.id==id and grid_index(r.x,1,map.width) and grid_index(r.y,1,map.height)
        and (r.y-1)*map.width+r.x==id then return r end
end

M.map_region=exact_grid

-- The spotlight is only the current persisted turn, not a promotion or
-- reordering of journal rows. A historical group is not the current group.
function M.turn_focus(world,status,group,index)
    if not (type(status)=="table" and status.phase=="chapter" and grid_index(status.event_id,1,math.huge)) then return end
    local year,season=world.meta.year,world.planet.climate.season_index
    if not (grid_index(year,0,math.huge) and grid_index(season,1,4)
        and status.stop_tick==year*4+season-1) then return end
    local by_id=(index or M.index(world)).by_id
    local function retained(id)
        local e=grid_index(id,1,math.huge) and by_id[id]
        return type(e)=="table" and e.id==id and grid_index(e.year,0,year)
            and type(e.source)=="string" and type(e.kind)=="string" and type(e.title)=="string" and e or nil
    end
    local primary=retained(status.event_id)
    if not primary then return end
    local related={}
    if type(status.related_ids)=="table" and type(group)=="table" and group.primary_id==primary.id
        and grid_index(group.tick,0,status.stop_tick) and type(group.related_ids)=="table" then
        local witnessed={}
        for _,id in ipairs(group.related_ids) do if retained(id) then witnessed[id]=true end end
        for _,id in ipairs(status.related_ids) do
            if id~=primary.id and witnessed[id] then related[id]=true end
        end
    end
    return {id=primary.id,year=primary.year,related=related}
end

function M.turn_role(focus,event)
    if not focus or not event then return end
    if event.id==focus.id then return "current" end
    if focus.related[event.id] then return "related" end
end

-- Compact editorial headings, using a validated observation already read
-- for the existing Facts plate. An older bare title remains a bare title.
function M.timeline_edit(world,event,observed,biomes)
    if observed then
        if observed.origin=="creator" and observed.rule=="society_knowledge" and observed.title
            and event.source=="creator" and event.kind=="chosen" then
            return {title=observed.title,family=observed.family,recap=observed.place}
        elseif observed.origin=="creator" and observed.rule=="settlement_shortage" and observed.title
            and event.source=="creator" and event.kind=="chosen" and observed.region==event.region_id
            and exact_grid(world.planet.map,observed.region) then
            return {title=observed.title,region=observed.region,family=observed.family}
        end
        local title
        if observed.rule=="education_institution" then
            title=observed.short_after=="Школа" and "Открылась школа"
                or observed.short_after=="Университет" and "Школа стала университетом"
        elseif observed.rule=="settlement_expansion" or observed.rule=="community_shortage_response" then
            title="Основан посёлок"
        elseif observed.rule=="civic_arrival" then
            title="Приняты переселенцы"
        end
        local region=title and observed.region
        if region==event.region_id and exact_grid(world.planet.map,region) then
            local recap=observed.rule=="education_institution" and observed.short_before and observed.short_after
                and (observed.short_before.." → "..observed.short_after) or observed.metric
            return {title=title,region=region,family=observed.family,recap=recap}
        end
    end
    local from,to=M.biomes(event)
    if from and to and from~=to and biomes and biomes[from] and biomes[to] then
        local region=exact_grid(world.planet.map,event.region_id) and event.region_id or nil
        return {title=biomes[from].name.." → "..biomes[to].name,region=region,recap="Смена биома"}
    end
end

local function read_disaster(e)
    if not M.is_disaster(e) then return end
    local read=require("scripts.chronicle").disaster_impact
    if read then return read(e) end
end

local function number_label(v,precision)
    return (("%."..precision.."f"):format(v)):gsub("%.",",")
end

local function range_label(ids)
    if #ids==0 then return "" end
    local sorted,parts={},{}
    for _,id in ipairs(ids) do sorted[#sorted+1]=id end
    table.sort(sorted)
    local begin,last=sorted[1],sorted[1]
    for i=2,#sorted+1 do
        local id=sorted[i]
        if id~=last+1 then
            parts[#parts+1]=begin==last and tostring(begin) or begin.."–"..last
            begin=id
        end
        last=id
    end
    return table.concat(parts,", ")
end

-- Regional coordinates belong to the immutable grid, not today's climate
-- or settlements. Missing geometry never turns one observed cell into a map.
function M.disaster(world,e)
    if not M.is_disaster(e) then return end
    local row=read_disaster(e)
    local legacy_prefix=type(e.detail)=="string" and e.detail:match("^(.-) ·")
    local legacy_type=legacy_hazard[legacy_prefix] or legacy_prefix
    local title=hazard_name[row and row.kind or legacy_type] or "Природное бедствие"
    if not row then
        return {title=title,body="Сохранилась запись о бедствии. Подтверждённые данные о зоне и потерях недоступны."}
    end

    local map=world.planet.map
    local grid,points=nil,{}
    for _,id in ipairs(row.region_ids) do
        local r=exact_grid(map,id)
        if r then points[#points+1]={x=r.x,y=r.y} end
    end
    if #points==#row.region_ids then grid={width=map.width,height=map.height,points=points} end
    local names={}
    for _,id in ipairs(row.extinctions) do names[#names+1]=SpeciesNames.display(world.meta.seed,id) end
    local loss=row.wild_population_loss
    return {
        title=title,confirmed=true,native_id=row.id,region_count=#row.region_ids,region_labels=range_label(row.region_ids),grid=grid,
        intensity=row.intensity>0 and row.intensity<.0005 and "< 0,001" or number_label(row.intensity,3),
        wild_loss=loss>0 and loss<.005 and "< 0,01" or number_label(loss,2),
        extinctions=names,
        body=loss>0 and "В момент бедствия учёт диких популяций показал сокращение."
            or "В момент бедствия учёт диких популяций не показал сокращения."
    }
end

function M.recorded_site(world,id,role)
    local map=type(world.planet)=="table" and world.planet.map
    local h=type(world.chronicle)=="table" and world.chronicle.entries
    if type(map)~="table" or type(map.regions)~="table" or type(h)~="table" or type(world.meta)~="table" then return end
    for i=#h,1,-1 do
        local e=h[i]
        if type(e)=="table" and e.id==id then
            if dedicated_sites[e.kind] or M.society_milestone_kind(e) or not grid_index(e.id,1,math.huge)
                or not grid_index(e.year,0,world.meta.year)
                or not grid_index(e.region_id,1,#map.regions) then return end
            if role=="recipient" then
                local project=ProjectResult.read(e)
                local region=project and project.recipient
                if not (region and exact_grid(map,e.region_id) and exact_grid(map,region)) then return end
                return {event_id=e.id,region_id=region,year=e.year}
            end
            if role then return end
            if M.is_disaster(e) then
                local row=read_disaster(e)
                if not row or #row.region_ids~=1 or row.region_ids[1]~=e.region_id then return end
            end
            local r=exact_grid(map,e.region_id)
            if not r then return end
            local record={event_id=e.id,region_id=r.id,year=e.year}
            if e.source=="speciation" and e.kind=="speciation"
                and type(e.species_id)=="string" and e.species_id~="" then
                local biosphere=world.planet.biosphere
                for index,s in ipairs(biosphere and biosphere.species or {}) do
                    -- The chapter points to a new branch, not the current
                    -- dominant resident at the archived site.
                    if s.id==e.species_id and s.origin_year==e.year and
                        type(s.parent_species_id)=="string" and s.parent_species_id~="" then
                        record.species_index=index
                        break
                    end
                end
            end
            return record
        end
    end
end

return M
