-- Autonomous civilization simulation, population counts are people;
-- one biosphere population unit corresponds to 100 individuals at founding.
local M = {}
local CivicTech=require "scripts.civic_technology_rules"
local SocietyOrigin=require "scripts.society_origin"
local Projects=require "scripts.strategic_projects"
local K2Supply = require "scripts.kalduzh_settlement_supply"
local K2Reserve = require "scripts.kalduzh_civic_reserve"
M.k2_reserve_offer=K2Reserve.offer
M.choose_k2_reserve=K2Reserve.choose
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function positive(x) return math.max(0,tonumber(x) or 0) end
local function unit(x) return clamp(tonumber(x) or 0,0,1) end
local function event(world, kind, year, civ, region, detail, expansion)
    local e = {domain="civilization",kind=kind,year=year,civilization_id=civ.id,
        region_id=region or 0,detail=detail or "",expansion=expansion}
    local log = world.civilization.events
    log[#log+1] = e
    if #log > 128 then table.remove(log,1) end
    -- Preserve existing Genesis history; do not truncate records of other domains.
    return e
end
local function noise(seed,id)
    return ((math.abs(math.floor(seed or 1)) % 100003 * 48271 + id*7919) % 100003)/100003
end
local function species_by_id(world,id)
    for _, s in ipairs(world.planet.biosphere.species) do if s.id==id then return s end end
end
local SUBSISTENCE=CivicTech.subsistence

local function founding_subsistence(species, biome)
    if SUBSISTENCE.aquatic.biomes[biome] and (species.habitats.ocean or 0) >= .60 then
        return "aquatic"
    end
    if SUBSISTENCE.pastoral.biomes[biome] and species.role == "herbivore"
        and unit(species.traits.mobility) >= .40 then
        return "pastoral"
    end
    return "general"
end

local function subsistence_profile(society)
    return SUBSISTENCE[society.subsistence] or SUBSISTENCE.general
end

function M.subsistence_summary(society)
    local profile = subsistence_profile(society)
    return profile.name, profile.technology
end

local COGNITIVE_FACTORS = {
    { key="communication", label="сигнальный обмен", weight=.20 },
    { key="memory", label="память", weight=.18 },
    { key="learning", label="обучение", weight=.18 },
    { key="sociality", label="координация", weight=.17 },
    { key="manipulation", label="изменение среды", weight=.15 },
    { key="senses", label="восприятие", weight=.12 }
}
function M.sapience_profile(world, species_or_id)
    local species = species_or_id
    if type(species_or_id) == "string" then species = species_by_id(world, species_or_id) end
    if not species then return nil end
    local traits = species.traits or {}
    local factors, cognitive = {}, 0
    local eligible = true
    local minimums = {communication=.16, memory=.16, learning=.16, sociality=.14, manipulation=.10, senses=.18}
    for _, factor in ipairs(COGNITIVE_FACTORS) do
        local value = unit(traits[factor.key])
        factors[#factors+1] = {key=factor.key,label=factor.label,value=value}
        cognitive = cognitive + value * factor.weight
        if value < minimums[factor.key] then eligible = false end
    end
    local population = math.max(0, tonumber(species.total_population) or 0)
    local support = clamp(math.sqrt(population / 80), 0, 1)
    local occupied, biomes, habitat, disturbance = 0, {}, 0, 0
    local regions = world.planet.map.regions
    for index, amount in ipairs(species.populations or {}) do
        if amount > .01 then
            local region = regions[index]
            if region then
                occupied = occupied + 1
                biomes[region.biome] = true
                habitat = habitat + ((species.habitats or {})[region.biome] or .05)
                disturbance = disturbance + unit(region.disturbance)
            end
        end
    end
    local biome_count = 0
    for _ in pairs(biomes) do biome_count = biome_count + 1 end
    local habitat_fit = occupied > 0 and habitat / occupied or 0
    local stability = occupied > 0 and clamp(1 - disturbance / occupied * .65, 0, 1) or 0
    local diversity = clamp((biome_count - 1) / 3, 0, 1)
    local climate = world.planet.climate or {}
    local climate_challenge = climate.orbit and unit((climate.orbit.amplitude or 0) / .45) or 0
    local complexity = clamp(diversity * .55 + unit(species.competition_index) * .30 +
        climate_challenge * .15, 0, 1)
    local readiness = cognitive * (.42 + support * .22 + habitat_fit * .15 + stability * .08 + complexity * .13)
    local cognitive_ready = eligible and cognitive >= .40
    return {
        factors=factors, cognition=cognitive, population_support=support,
        habitat_fit=habitat_fit, habitat_stability=stability,
        ecological_complexity=complexity, climate_challenge=climate_challenge, readiness=readiness,
        cognitive_ready=cognitive_ready,
        eligible=cognitive_ready and support >= .25 and habitat_fit >= .20 and population >= 12
    }
end


local function occupied(c)
    local out = {}
    for _, s in ipairs(c.settlements) do if s.population>0 then out[s.region_id]=s end end
    return out
end
local function local_food(world,r)
    local n=0
    for _,s in ipairs(world.planet.biosphere.species) do
        if s.role=="producer" and not s.extinct then n=n+positive(s.populations[r]) end
    end
    return n
end
local function aggregate(c)
    local p,k,count=positive(c.legacy_population),positive(c.legacy_knowledge),0
    local weighted, living=0,0
    local best=0
    for _, v in ipairs(c.societies) do
        v.population=0
        for _, s in ipairs(c.settlements) do
            if s.civilization_id==v.id and s.population>0 then
                v.population=v.population+s.population
                count=count+1
            end
        end
        p=p+v.population
        k=math.max(k,v.knowledge)
        if v.population>0 then
            weighted=weighted+v.population*v.stability
            living=living+v.population
            best=math.max(best,v.tech_level)
        end
    end
    c.population,c.knowledge,c.settlement_count,c.living_societies=p,k,count,0
    for _,v in ipairs(c.societies) do if v.population>0 then c.living_societies=c.living_societies+1 end end
    c.social=c.social or {stability=0.5}
    if living>0 then c.social.stability=weighted/living end
    if #c.societies>0 and (c.legacy_population or 0)==0 then
        c.era_name=({"Доисторическая эпоха","Ранние орудия","Организованное хозяйство","Металлургия","Ранние города"})[best+1]
    end
end
function M.initialize(world)
    local c=world.civilization or {}
    world.civilization=c
    if c.societies==nil then
        c.legacy_population=positive(c.population)
        c.legacy_knowledge=positive(c.knowledge)
        c.societies={}
    end
    -- Legacy fixtures or older saves can carry a population without settlement records.
    if #c.societies==0 and positive(c.population)>positive(c.legacy_population) then
        c.legacy_population=positive(c.population)
        c.legacy_knowledge=positive(c.knowledge)
    end
    c.settlements=c.settlements or {}
    c.events=c.events or {}
    c.candidates=c.candidates or {}
    c.sequence=positive(c.sequence)
    c.settlement_sequence=positive(c.settlement_sequence)
    c.last_year=tonumber(c.last_year) or (world.meta.year or 0)
    c.legacy_population=positive(c.legacy_population)
    c.legacy_knowledge=positive(c.legacy_knowledge)
    c.era_name=c.era_name or "Доисторическая эпоха"
    local seed=tonumber(world.meta.seed) or 1
    for i,r in ipairs(world.planet.map.regions) do
        if r.minerals==nil then r.minerals=20+80*noise(seed,i)*(.35+.65*(r.elevation or .5)) end
        r.minerals=positive(r.minerals)
        r.pollution=unit(r.pollution)
    end
    local climate=world.planet.climate
    climate.civilization_warming=unit(climate.civilization_warming)
    aggregate(c)
    return c
end
local function new_settlement(c,v,r,p,food,materials)
    c.settlement_sequence=c.settlement_sequence+1
    local s={id="settlement_"..c.settlement_sequence,civilization_id=v.id,region_id=r,
        population=p,food=food or 0,materials=materials or 0,food_security=1,
        harvest=0,mined=0,births=0,deaths=0}
    c.settlements[#c.settlements+1]=s
    return s
end
local function founding_site(world,s,used,include_funnel)
    local best,score=nil,0
    local funnel=include_funnel and {density=0,habitat=0,food=0,viable=0,free=0} or nil
    for i,r in ipairs(world.planet.map.regions) do
        local n=positive(s.populations[i])
        if n>=1 and (funnel or not used[i]) then
            if funnel then funnel.density=funnel.density+1 end
            local habitat=(s.habitats or {})[r.biome] or .05
            if habitat>=.25 then
                if funnel then funnel.habitat=funnel.habitat+1 end
                local food=local_food(world,i)
                if food>=3 then
                    if funnel then funnel.food=funnel.food+1 end
                    local value=math.min(n,8)*food*habitat*(.5+.5*r.fertility)*(1-r.disturbance)
                    if value>0 then
                        if funnel then funnel.viable=funnel.viable+1 end
                        if not used[i] then
                            if funnel then funnel.free=funnel.free+1 end
                            if value>score then best,score=i,value end
                        end
                    end
                end
            end
        end
    end
    return best,funnel
end
local function founding_threshold(world,index)
    return .72+.88*noise(world.meta.seed,index+500)
end

local function living_count(c)
    local count=0
    for _,v in ipairs(c.societies) do if not v.extinct and v.population>0 then count=count+1 end end
    return count
end
local function room(c)
    if #c.settlements<64 then return true end
    for i=1,#c.settlements do
        if c.settlements[i].population<=0 then table.remove(c.settlements,i); return true end
    end
    return false
end
local function can_found(c)
    return living_count(c)<4 and #c.societies<32
end
-- Read-only explanation for balance probes. Uses the simulation's actual gates
-- instead of a second approximate implementation of founding.
function M.founding_diagnostic(world,species_id,include_funnel)
    local c=world.civilization
    for index,species in ipairs(world.planet.biosphere.species) do
        if species.id==species_id then
            local progress=positive(c.candidates[species_id])
            local threshold=founding_threshold(world,index)
            local society
            for _,v in ipairs(c.societies) do
                if v.species_id==species_id then society=v; break end
            end
            local profile=M.sapience_profile(world,species)
            if society then
                return profile,nil,"founded",progress,threshold
            end
            if species.extinct then
                return profile,nil,"extinct",progress,threshold
            end
            local site,funnel=founding_site(world,species,occupied(c),include_funnel)
            local reason
            if not profile.cognitive_ready then reason="cognition"
            elseif positive(species.total_population)<12 then reason="population"
            elseif not profile.eligible then reason="habitat"
            elseif not site then reason="site"
            elseif not can_found(c) then reason="capacity"
            elseif progress<threshold then reason="time"
            else reason="qualified" end
            return profile,site,reason,progress,threshold,funnel
        end
    end
end

function M.found(world,species_id,region_id,year,predecessor)
    local c=world.civilization
    if not can_found(c) then return nil,"civilization_limit" end
    if predecessor and (not predecessor.extinct or predecessor.species_id~=species_id or
        not predecessor.heritage or year<predecessor.heritage.year+15 or predecessor.successor_id) then
        return nil,"heritage_unavailable"
    end
    local s=species_by_id(world,species_id)
    if not s or s.extinct then return nil,"invalid_species" end
    for _,v in ipairs(c.societies) do
        if v.species_id==species_id and (not predecessor or not v.extinct) then return nil,"already_founded" end
    end
    local used=occupied(c)
    local r=world.planet.map.regions[region_id]
    if not r or used[region_id] or positive(s.populations[region_id])<1 or local_food(world,region_id)<3
        or ((s.habitats or {})[r.biome] or .05)<.25 then return nil,"unsuitable_site" end
    local founders=math.min(60,math.floor(s.populations[region_id]*25))
    if founders<20 then return nil,"insufficient_founders" end
    if not room(c) then return nil,"settlement_limit" end
    s.populations[region_id]=s.populations[region_id]-founders/100
    c.sequence=c.sequence+1
    local v={id="civilization_"..c.sequence,species_id=s.id,name="Общество: "..s.name,
        origin_year=year, population=founders, knowledge=0,tech_level=0,
        subsistence=founding_subsistence(s,r.biome),
        technologies={},culture={cooperation=.45+unit(s.traits.resilience)*.2,
            curiosity=.35+unit(s.traits.efficiency)*.3, conservation=.35+unit(s.traits.tolerance)*.3},
        stability=.7,extinct=false}
    c.societies[#c.societies+1]=v
    s.sapient=true
    local town=new_settlement(c,v,region_id,founders,founders/100*.5,0)
    local origin=event(world,"founding",year,v,region_id,s.id)
    origin.society_origin=SocietyOrigin.capture(origin,town,v,r.biome)
    if not predecessor then require("scripts.figures").at_founding(world,v,town,origin) end
    if predecessor then
        local heritage=predecessor.heritage
        v.predecessor_id=predecessor.id
        predecessor.successor_id=v.id
        v.knowledge=math.min(12,heritage.knowledge*.45)
        for _,k in ipairs({"cooperation","curiosity","conservation","reverence"}) do
            v.culture[k]=unit((v.culture[k] or 0)*.5+(heritage.culture[k] or 0)*.5)
        end
        v.technology={literacy=math.min(.40,heritage.literacy*.45)}
        v.science={progress={}}
        for _,k in ipairs({"energy","engineering","biology","information"}) do
            v.science.progress[k]=math.min(.65,(heritage.research[k] or 0)*.30)
        end
        local revived=event(world,"revival",year,v,region_id,predecessor.id)
        revived.predecessor_id=predecessor.id
        require("scripts.figures").at_revival(world,v,town,origin,revived,predecessor)
    end
    aggregate(c)
    return v
end
local function emerge(world,year)
    local c=world.civilization
    if year<25 or not can_found(c) then return end
    local used=occupied(c)
    local best,site,best_score=nil,nil,0
    local founded={}
    for _,v in ipairs(c.societies) do founded[v.species_id]=true end
    for i,s in ipairs(world.planet.biosphere.species) do
        if not s.extinct and not founded[s.id] then
            local progress=positive(c.candidates[s.id])
            local profile=M.sapience_profile(world,s)
            if profile and profile.eligible then
                local support=profile.population_support
                progress=math.min(2,progress+profile.readiness*(.014+.020*support+.006*profile.climate_challenge))
            else
                progress=math.max(0,progress-.012)
            end
            c.candidates[s.id]=progress
            local threshold=founding_threshold(world,i)
            if progress>=threshold and progress/threshold>best_score then
                local location=founding_site(world,s,used)
                if location then best,site,best_score=s,location,progress/threshold end
            end
        end
    end
    if best then M.found(world,best.id,site,year) end
end
-- Annual harvest evidence lives only until the next sample. The live
-- town/physics/save fields are untouched; a confirmed chronicle entry
-- may copy this value into its archival snapshot.
local harvest_notes=setmetatable({}, {__mode="k"})
function M.harvest_note(s)
    local h=harvest_notes[s]
    if h and h.settlement==s.id and h.region==s.region_id and h.society==s.civilization_id then
        local copy={}
        for k,v in pairs(h) do copy[k]=v end
        return copy
    end
end
local function harvest(world,r,amount)
    local best_source,best_name,best_taken
    local total=local_food(world,r)
    local taken=math.min(total*.12,positive(amount))
    if total>0 then
        for _,s in ipairs(world.planet.biosphere.species) do
            if s.role=="producer" and not s.extinct then
                local n=positive(s.populations[r])
                local removed=taken*n/total
                s.populations[r]=math.max(0,n-removed)
                if removed>0 and (not best_taken or removed>best_taken) then
                    best_source,best_name,best_taken=s.id,s.name,removed
                end
            end
        end
    end
    return taken,best_source,best_name,best_taken,total*.12
end
M.TECHS=CivicTech.list
-- One evaluator for native ranking and the optional exact civic quote.
local function expansion_site(world,i,used,source,profile)
    local r=world.planet.map.regions[i]
    local habitat=source and ((source.habitats or {})[r.biome] or .05) or .5
    if not (not used[i] and habitat>=.25 and r.disturbance<.65) then return end
    local producers=local_food(world,i)
    local score=producers*habitat*(1-r.pollution)
    if not (score>=3) then return end
    return score*(profile.biomes and profile.biomes[r.biome] and 1.2 or 1),
        {biome=r.biome,habitat=habitat,producers=producers,pollution=r.pollution,disturbance=r.disturbance}
end

local function expansion_fork(world,v,year,parent,best,best_score,best_site,used,source,profile)
    -- Optional civic growth is not another response to an empty food store.
    if parent.food_security~=1 then return end
    local sites={}
    for _,i in ipairs(world.planet.map.regions[parent.region_id].neighbors) do
        local score,site=expansion_site(world,i,used,source,profile)
        if score then sites[#sites+1]={region=i,score=score,site=site} end
    end
    local function dominated(target)
        for _,r in ipairs(sites) do
            if r.region~=target.region and r.score>=target.score and r.site.habitat>=target.site.habitat
                and (r.score>target.score or r.site.habitat>target.site.habitat) then return true end
        end
        return false
    end
    local preferred={region=best,score=best_score,site=best_site}
    if dominated(preferred) then return end
    local alt
    for _,r in ipairs(sites) do
        if r.region~=best and r.site.biome~=best_site.biome and r.site.habitat>best_site.habitat
            and r.site.producers<best_site.producers and r.score<best_score and not dominated(r)
            and (not alt or r.score>alt.score) then alt=r end
    end
    if not alt then return end
    return {year=year,fact={id=parent.id,region=parent.region_id,society_id=v.id,population=parent.population,
        food_security=parent.food_security,food=parent.food,materials=parent.materials},sites={preferred,alt},
        people=math.floor(parent.population*.24),provisions=parent.food*.24,material_cost=1,material_arrival=.5}
end
local function develop(world,v,year,choose_expansion,record_intake)
    local c=world.civilization
    local total,secure,materials,population=0,0,0,0
    local map=world.planet.map
    local source=species_by_id(world,v.species_id)
    local profile=subsistence_profile(v)
    local specialized=v.tech_level>=2 and profile.innovation~=nil and v.technologies[2]==profile.innovation
    for _,s in ipairs(c.settlements) do
        if s.civilization_id==v.id and s.population>0 then
            local r=map.regions[s.region_id]
            local demand=s.population/100
            local habitat=source and ((source.habitats or {})[r.biome] or .05) or .5
            local target=demand*(1.2+.18*v.tech_level)
            local discoveries=v.science and v.science.discoveries or {}
            local efficiency=(1+.35*v.tech_level)*(discoveries.biology and 1.15 or 1)
            local baseline=efficiency
            local reserve,method=2,nil
            if specialized and profile.biomes[r.biome] then
                method=profile.innovation
                if v.subsistence=="aquatic" then
                    -- Managed filtration improves yield while drawing from the existing biomass.
                    efficiency=efficiency*(1+.22*unit(source and source.traits.efficiency))
                else
                    -- Route networks sustain production in drier regions and build larger reserves.
                    efficiency=efficiency*(1+.25*(1-unit(r.moisture))*unit(source and source.traits.mobility))
                    reserve=3
                end
            end
            local collected,food_id,food_name,food_taken,limit=harvest(world,s.region_id,target/efficiency)
            s.harvest=collected
            local production=s.harvest*efficiency
            -- Name a method only when it increased realized production,
            -- not when the unmodified output already met the target.
            local method_gain=method and production-math.min(limit,target/baseline)*baseline
            if method_gain and method_gain<1e-8 then method,method_gain=nil,nil end
            if food_id then
                harvest_notes[s]={year=year,settlement=s.id,society=v.id,species=v.species_id,
                    region=s.region_id,biome=r.biome,source=food_id,name=food_name,
                    amount=math.min(food_taken,collected),total=collected,food=production,demand=demand,method=method,method_gain=method_gain}
            else harvest_notes[s]=nil end
            local available=s.food+production
            local consumed=math.min(demand,available)
            if record_intake then record_intake(s,demand,consumed) end
            s.food_security=clamp(consumed/math.max(.001,demand),0,1)
            s.food=math.min(math.max(0,available-consumed),demand*reserve+1)
            s.mined=math.min(r.minerals,demand*(.14+.08*v.tech_level))
            r.minerals=r.minerals-s.mined
            s.materials=math.min(100,s.materials+s.mined)
            local stress=unit(r.disturbance)*.10+unit(r.pollution)*.04+(1-habitat)*.035
            local births=s.population*.045*s.food_security*(.75+.25*v.culture.cooperation)
            local deaths=s.population*(.018+(1-s.food_security)*.22+stress)
            s.births,s.deaths=births,math.min(s.population+births,deaths)
            s.population=math.max(0,s.population+s.births-s.deaths)
            if s.population<1 then
                s.population=0
                event(world,"abandoned",year,v,s.region_id,"population collapse")
            end
            local impact=clamp((s.harvest+s.mined*.5)/math.max(1,r.capacity),0,1)
            r.pollution=unit(r.pollution+impact*(.22+.13*v.tech_level)*(1-.5*v.culture.conservation))
            r.fertility=clamp(r.fertility-impact*.025*(1-.6*v.culture.conservation),.04,1)
            r.capacity=30+r.fertility*70
            total=total+1
            secure=secure+s.food_security
            materials=materials+s.materials
            population=population+s.population
        end
    end
    if population<=0 then
        if not v.extinct then event(world,"collapse",year,v,0,"population collapse") end
        v.extinct=true
        return
    end
    local security=secure/math.max(1,total)
    v.stability=unit(v.stability+.025*(security-.65)-.012*(1-security))
    v.culture.cooperation=unit(v.culture.cooperation+.008*(.7-security))
    v.culture.curiosity=unit(v.culture.curiosity+.006*(security-.4))
    v.culture.conservation=unit(v.culture.conservation+.004*(1-security)-.001*security)
    local regular=CivicTech.annual_knowledge(v.culture.curiosity,security,population)
    v.knowledge=v.knowledge+regular
    local tech=CivicTech.next(v)
    local application=Projects.applied_training(world,v,year,tech,regular,materials)
    if application then
        v.knowledge=v.knowledge+application.knowledge
        materials=materials-application.materials
    end
    local opened,native_name,native_ref
    if tech and v.knowledge>=tech.knowledge and materials>=tech.materials then
        local left=tech.materials
        for _,s in ipairs(c.settlements) do
            if s.civilization_id==v.id and s.population>0 then
                local cost=math.min(left,s.materials); s.materials=s.materials-cost; left=left-cost
            end
        end
        v.tech_level=v.tech_level+1
        opened,native_name=CivicTech.native_outcome(v,tech)
        v.technologies[#v.technologies+1]=opened
        local native=event(world,"technology",year,v,0,native_name)
        if application then
            native_ref=application.p.id.."/native/"..year
            native.ref=native_ref
        end
    end
    if application then Projects.confirm_applied_training(world,application,opened,native_name,native_ref) end
    if v.tech_level<1 then return end
    local used=occupied(c)
    local parent,best,best_score,best_site=nil,nil,0,nil
    for _,s in ipairs(c.settlements) do
        if s.civilization_id==v.id and s.population>=110 and s.food_security>=.85 and s.materials>=1 then
            for _,i in ipairs(map.regions[s.region_id].neighbors) do
                local score,site=expansion_site(world,i,used,source,profile)
                if score and score>best_score then parent,best,best_score,best_site=s,i,score,site end
            end
        end
    end
    if parent and room(c) then
        local civic
        if choose_expansion then
            local fork=expansion_fork(world,v,year,parent,best,best_score,best_site,used,source,profile)
            if fork then
                local pick,accepted=choose_expansion(fork)
                if pick then
                    civic=accepted
                    local matched
                    for _,option in ipairs(fork.sites) do
                        if option.region==pick then best,best_site=option.region,option.site;matched=true;break end
                    end
                    assert(matched,"stale expansion site")
                end
            end
        end
        local moved=math.floor(parent.population*.24)
        local food=parent.food*.24
        local before={population=parent.population,food=parent.food,materials=parent.materials,
            food_security=parent.food_security}
        parent.population=parent.population-moved
        parent.food=parent.food-food
        parent.materials=parent.materials-1
        local child=new_settlement(c,v,best,moved,food,.5)
        -- Snapshot at the posting: trade and migration can change either town
        -- later in the same year. Only the founded site is archived.
        local posted=event(world,"settlement",year,v,best,"expansion",{parent_id=parent.id,parent_region_id=parent.region_id,
            founded_id=child.id,site=best_site,source_before=before,
            source_after={population=parent.population,food=parent.food,materials=parent.materials},
            founded={population=child.population,food=child.food,materials=child.materials}})
        if civic then civic.destination_id=child.id;posted.civic=civic end
        if c.colony_houses_version==1 then require("scripts.figures").at_colony(world,v,parent,child,posted) end
    end
end
-- Called only after the situation resolver rechecks the site and resources.
M.local_food=local_food
function M.resettle(world,year,v,parent,region,host,count,cost)
    if parent.k2_local or (host and host.k2_local) then return end
    local c=world.civilization
    if not host and not room(c) then return end
    parent.population=parent.population-count
    parent.materials=parent.materials-cost
    local posted
    if host then
        host.population=host.population+count
    else
        local supplies=parent.food*count/(parent.population+count)
        parent.food=parent.food-supplies
        host=new_settlement(c,v,region,count,supplies,0)
        posted=event(world,"settlement",year,v,region,"resettlement")
    end
    aggregate(c)
    return host,posted
end

-- One bounded subglacial community. Population conversion uses the same
-- game census convention as ordinary founders; the food budget stays in
-- K2's existing per-season uptake units, not generic surface agriculture.
local K2_PERSONS,K2_WILD_REMAINDER,K2_RATION=20,.05,.26/100/4
local K2_HABITAT="k2:subglacial-community-v1"
local K2_TIDAL="k2:tidal-community-v1"
local function k2_payment(m,key,source_id,floor,amount,year,season,site)
    local before=m and positive(m[key]) or 0
    local taken=math.min(amount,math.max(0,before-(floor or 0)))
    if m then m[key]=before-taken end
    return {year=year,season=season,region_id=site,source_id=source_id,
        stock_before=before,amount=taken,stock_after=before-taken,requested=amount}
end
local function found_k2(world,year)
    local c=world.civilization
    local raw=world.planet.kalduzh_origin
    if type(raw)~="table" or raw.community_id then return end
    local o,m,key,id,floor,method,learn_year,learn_season,donor,donor_key,protected=K2Supply.community_founder(world,year)
    if not o or not can_found(c) or occupied(c)[o.site] then return end
    local tidal=o.kind=="tidal"
    local habitat=tidal and K2_TIDAL or K2_HABITAT
    local headcount=K2_PERSONS
    local biomass=headcount/100
    local before=positive(donor[donor_key])
    local remainder=before-protected-biomass
    local demand=headcount*K2_RATION
    if remainder<K2_WILD_REMAINDER or positive(m[key])-floor<demand or not room(c) then return end
    donor[donor_key]=before-biomass -- existing wild mass, not a population grant
    local paid=k2_payment(m,key,id,floor,demand,year,4,o.site)
    c.sequence=c.sequence+1
    local v={id="civilization_"..c.sequence,species_id=tidal and "kalduzh_precursor" or "kalduzh_deep_precursor",
        name=tidal and "Приливная община кальдужей" or "Подлёдная община кальдужей",
        origin_year=year,population=headcount,knowledge=0,tech_level=0,subsistence=tidal and "kalduzh_tidal" or "kalduzh_subglacial",
        technologies={},culture={cooperation=.55,curiosity=.45,conservation=.55},stability=.7,extinct=false,
        k2_community={version=1,habitat=habitat,site=o.site,technique=method,
            technique_year=learn_year,technique_season=learn_season}}
    c.societies[#c.societies+1]=v
    local town=new_settlement(c,v,o.site,headcount,0,0)
    town.k2_local={version=1,habitat=habitat,founding={year=year,season=4,region_id=o.site,
        count=headcount,wild_before=before,wild_after=donor[donor_key],biomass=biomass},
        founding_food=paid,last_upkeep=paid,total_local_food=paid.amount,loss_carry=0,
        choice_reserve=not tidal and o.supply_work.civic_reserve_enabled==true
            and K2Reserve.new(o.supply_work.civic_keeper_enabled==true) or nil}
    town.food_security=paid.amount/demand
    town.harvest=paid.amount
    o.community_id=v.id
    local founded=event(world,"founding",year,v,o.site,tidal
        and "Приливная община основана после самостоятельной повторной постройки берегового упора."
        or "Община основана подо льдом после передачи и самостоятельного повторения местного приёма хранения.")
    require("scripts.figures").at_founding(world,v,town,founded)
end

function M.k2_season(world,season)
    local o=world.planet.kalduzh_origin
    local climate=world.planet.climate
    if type(o)~="table" or not o.community_id or not climate
        or climate.current_season_index~=season or climate.season_index~=season then return end
    local year=world.meta.year+1
    local c=world.civilization
    for _,town in ipairs(c.settlements) do
        local k=town.k2_local
        if town.civilization_id==o.community_id and town.region_id==o.site and town.population>0
            and k and k.version==1 and (k.habitat==K2_HABITAT or k.habitat==K2_TIDAL) then
            local prior=k.last_upkeep
            if type(prior)~="table" or prior.year>year or (prior.year==year and prior.season>=season) then return end
            local need=town.population*K2_RATION
            local m,key,id,floor=K2Supply.community_source(world,o.site,k.habitat)
            local now=k2_payment(m,key,id or (k.habitat==K2_TIDAL and "cyanobacteria" or "kalduzh_dark_mats"),
                floor,need,year,season,o.site)
            k.total_local_food=k.total_local_food+now.amount
            k.last_upkeep=now
            local reserved=k.choice_reserve and K2Reserve.after_local(world,town,now,prior,m,key,floor) or 0
            town.food_security=clamp((now.amount+reserved)/need,0,1)
            town.harvest=now.amount
            -- Whole census losses only; no fabricated births in this slice.
            k.loss_carry=k.loss_carry+town.population*(1-town.food_security)*.02
            local loss=math.min(town.population,math.floor(k.loss_carry))
            k.loss_carry=k.loss_carry-loss
            town.deaths,town.births=loss,0
            town.population=town.population-loss
            for _,v in ipairs(c.societies) do
                if v.id==town.civilization_id and v.k2_community then
                    if town.population==0 and not v.extinct then
                        event(world,"abandoned",year,v,town.region_id,k.habitat==K2_TIDAL
                            and "Исчерпан местный береговой корм." or "Исчерпан местный подлёдный корм.")
                        event(world,"collapse",year,v,town.region_id,"Община не пережила нехватку корма.")
                        v.extinct=true
                    end
                    break
                end
            end
            aggregate(c)
            return
        end
    end
end

function M.step(world,year,choose_expansion,record_intake)
    local c=world.civilization
    if year<=c.last_year then return false end
    c.last_year=year
    for _,r in ipairs(world.planet.map.regions) do r.pollution=unit(r.pollution*.97) end
    for _,v in ipairs(c.societies) do if not v.extinct and not v.k2_community then develop(world,v,year,choose_expansion,record_intake) end end
    emerge(world,year)
    found_k2(world,year)
    aggregate(c)
    local pollution=0
    for _,r in ipairs(world.planet.map.regions) do pollution=pollution+r.pollution end
    pollution=pollution/math.max(1,#world.planet.map.regions)
    local climate=world.planet.climate
    climate.civilization_warming=clamp(climate.civilization_warming*.99+pollution*.018,0,.18)
    c.pollution= pollution
    return true
end
function M.revive(world,predecessor,year)
    if not predecessor or not predecessor.extinct or not predecessor.heritage or predecessor.successor_id
        or year<predecessor.heritage.year+15 or not can_found(world.civilization) then return nil end
    local s=species_by_id(world,predecessor.species_id)
    if not s or s.extinct or positive(s.total_population)<8 then return nil end
    local site=founding_site(world,s,occupied(world.civilization))
    if not site or world.planet.map.regions[site].disturbance>.35 then return nil end
    return M.found(world,s.id,site,year,predecessor)
end
function M.fragment(world,parent,year)
    local c=world.civilization
    if not can_found(c) or parent.extinct or parent.population<80 then return nil end
    local towns={}
    for _,s in ipairs(c.settlements) do
        if s.civilization_id==parent.id and s.population>=20 then towns[#towns+1]=s end
    end
    if #towns<2 then return nil end
    table.sort(towns,function(a,b)
        if a.food_security==b.food_security then return a.id<b.id end
        return a.food_security<b.food_security
    end)
    local town=towns[1]
    c.sequence=c.sequence+1
    local culture={}
    for _,k in ipairs({"cooperation","curiosity","conservation","reverence"}) do culture[k]=unit(parent.culture[k]) end
    culture.cooperation=unit(culture.cooperation-.12)
    local tech=math.max(0,parent.tech_level-1)
    local v={id="civilization_"..c.sequence,species_id=parent.species_id,name=parent.name.." · преемник "..c.sequence,
        origin_year=year,predecessor_id=parent.id,population=town.population,knowledge=parent.knowledge*.65,
        tech_level=tech,technologies={},culture=culture,subsistence=parent.subsistence,stability=.48,extinct=false}
    for i=1,tech do v.technologies[i]=parent.technologies[i] end
    if parent.technology then v.technology={era=math.max(0,parent.technology.era-1),
        literacy=unit(parent.technology.literacy*.8),industry=unit(parent.technology.industry*.65),
        infrastructure=unit(parent.technology.infrastructure*.65)} end
    v.science={progress={}}
    for _,k in ipairs({"energy","engineering","biology","information"}) do
        v.science.progress[k]=math.min(1,((parent.science or {}).progress or {})[k] or 0)*.6
    end
    town.civilization_id=v.id
    c.societies[#c.societies+1]=v
    event(world,"fragmentation",year,v,town.region_id,parent.id)
    c.events[#c.events].predecessor_id=parent.id
    aggregate(c)
    return v
end
function M.region(world,id)
    local c=world.civilization
    local settlement
    for _,s in ipairs(c.settlements) do
        if s.region_id==id and s.population>0 then settlement=s end
    end
    if not settlement then return nil,nil end
    for _,v in ipairs(c.societies) do if v.id==settlement.civilization_id then return settlement,v end end
end
return M
