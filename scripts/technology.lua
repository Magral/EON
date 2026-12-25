-- Planetary technological maturity. Independent of the legacy 0..4 civic-tech ladder.
local Industry=require "scripts.industry_growth"
local Projects=require "scripts.strategic_projects"
local M={}
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function positive(x) return math.max(0,tonumber(x) or 0) end
local ERAS={
    {id="agrarian",name="Локальные практики",energy="Потоки энергии биосферы"},
    {id="industrial",name="Механические сети",energy="Преобразованные химические и тепловые потоки"},
    {id="scientific",name="Планетарная энергетика",energy="Связанные региональные источники"},
    {id="information",name="Глобальная координация",energy="Распределённые источники энергии"},
    {id="prespace",name="Орбитальные технологии",energy="Высокоплотные смешанные источники"}
}
-- These are the simulation's existing transition gates. The UI reads the
-- same thresholds instead of treating accumulated research as overall readiness.
local transition_gates={
    [0]={{"civic",4},{"population",80},{"industry",.10},{"energy_access",.18}},
    [1]={{"research",1.8},{"literacy",.24},{"infrastructure",.12}},
    [2]={{"research",4.2},{"literacy",.52},{"energy_access",.42}},
    [3]={{"research",8.5},{"literacy",.76},{"network",.90},{"infrastructure",.55},{"industry",.40}}
}
local function gate_value(key,v,t,population,science,power)
    if key=="civic" then return v.tech_level
    elseif key=="population" then return population
    elseif key=="network" then
        if positive(science.energy_demand)>0 then return power end
    else return t[key] end
end
local function meets(value,needed) return type(value)=="number" and value>=needed end
local function transition_ready(v,t,population,science,power)
    local checks=transition_gates[t.era]
    if not checks then return false end
    for _,gate in ipairs(checks) do
        if not meets(gate_value(gate[1],v,t,population,science,power),gate[2]) then return false end
    end
    return true
end
local function energy_coverage(science)
    return science.energy_demand and science.energy_demand>0 and clamp(science.energy_coverage or 1,0,1) or 1
end
function M.requirements(v,t,population)
    local rows={}
    local science=v.science or {}
    local power=energy_coverage(science)
    for _,gate in ipairs(transition_gates[t.era] or {}) do
        local key,needed=gate[1],gate[2]
        local value=gate_value(key,v,t,population,science,power)
        rows[#rows+1]={key=key,value=value,needed=needed,met=meets(value,needed)}
    end
    return rows
end
local function event(world,year,v,from,to)
    local events=world.civilization.events
    events[#events+1]={domain="technology",kind="era_transition",year=year,
        civilization_id=v.id,region_id=0,detail=ERAS[from+1].name.." → "..ERAS[to+1].name}
    if #events>128 then table.remove(events,1) end
end
local function settlements(world,id)
    local out={}
    for _,s in ipairs(world.civilization.settlements) do
        if s.civilization_id==id and s.population>0 then out[#out+1]=s end
    end
    return out
end
local function initialize_society(v)
    local t=v.technology
    if type(t)~="table" then t={} v.technology=t end
    t.era=clamp(math.floor(positive(t.era)),0,4)
    t.research=positive(t.research)
    t.total_research=positive(t.total_research)
    t.literacy=clamp(tonumber(t.literacy) or .04,0,1)
    t.education=clamp(tonumber(t.education) or .02,0,1)
    t.energy_access=clamp(tonumber(t.energy_access) or .04,0,1)
    t.energy_reliability=clamp(tonumber(t.energy_reliability) or .05,0,1)
    t.industry=clamp(tonumber(t.industry) or .02,0,1)
    t.infrastructure=clamp(tonumber(t.infrastructure) or .03,0,1)
    t.environmental_load=clamp(tonumber(t.environmental_load) or 0,0,1)
    t.cumulative_emissions=positive(t.cumulative_emissions)
    t.technologies=t.technologies or {}
    t.history=t.history or {}
    t.last_year=tonumber(t.last_year) or 0
    t.energy_source=t.energy_source or ERAS[t.era+1].energy
    return t
end
function M.initialize(world)
    local c=world.civilization
    for _,v in ipairs(c.societies or {}) do initialize_society(v) end
    c.technology_events=c.technology_events or {}
    c.technology_last_year=tonumber(c.technology_last_year) or (world.meta.year or 0)
    return c
end
local function step_society(world,v,year)
    local t=initialize_society(v)
    if year<=t.last_year then return 0 end
    t.last_year=year
    local towns=settlements(world,v.id)
    local population,materials,treasury,security=0,0,0,0
    for _,s in ipairs(towns) do
        population=population+s.population
        materials=materials+positive(s.materials)
        treasury=treasury+positive(v.treasury)
        security=security+(tonumber(s.food_security) or 0)
    end
    if population<=0 or #towns==0 then
        t.energy_reliability=math.max(0,t.energy_reliability-.02)
        return 0
    end
    security=security/#towns
    local curiosity=clamp(v.culture.curiosity or .4,0,1)
    local conservation=clamp(v.culture.conservation or .3,0,1)
    local stability=clamp(v.stability or .5,0,1)
    local cooperation=clamp(v.culture.cooperation or .4,0,1)
    local science=v.science or {}
    local discoveries=science.discoveries or {}
    local power=energy_coverage(science)

    -- Education and infrastructure compound slowly and depend on stable food supply.
    t.education=clamp(.12+t.infrastructure*.48+curiosity*.22+stability*.12,0,1)
    local literacy_gain=(.0015+t.education*.003+curiosity*.001)*(.45+.55*security)
    t.literacy=clamp(t.literacy+literacy_gain-.0007*(1-stability),0,.98)

    -- Materials are invested rather than created: industry and infrastructure compete.
    local per_capita=math.min(.06,materials/math.max(1,population)*.12)
    local investment=math.min(materials,math.max(0,population/10000)*(.08+.12*cooperation)+per_capita)
    local infra_share=.48
    local industry_share=.52
    local invested=0
    local workshop_town=Projects.workshop_target(world,v.id,year)
    local ordinary_town_spend=0
    for _,s in ipairs(towns) do
        local share=investment*s.population/population
        local spend=math.min(positive(s.materials),share)
        s.materials=s.materials-spend
        invested=invested+spend
        if s.id==workshop_town then ordinary_town_spend=spend end
    end
    local access_factor=(.35+.65*security)*(.55+.45*stability)
    t.infrastructure=clamp(t.infrastructure+.0008+invested*infra_share*.012*access_factor,0,1)
    local industrial_factor=(t.era>=1 and 1.35 or .65)*(.40+.60*power)*(discoveries.engineering and 1.25 or 1)
    t.industry=clamp(t.industry+Industry.annual_floor+invested*industry_share*.012*industrial_factor*(1-.25*conservation),0,1)
    local workshop=Projects.workshop(world,v,.012*industrial_factor*(1-.25*conservation),1-t.industry,year,
        ordinary_town_spend,industry_share)
    t.industry=clamp(t.industry+workshop,0,1)
    local renewables=clamp(.25+t.infrastructure*.28+conservation*.20,0,.85)
    if science.energy_demand and science.energy_demand>0 then renewables=clamp(science.clean_share or 0,0,1) end
    t.energy_access=clamp(.08+t.infrastructure*.40+t.industry*.32+t.literacy*.12,0,1)
    t.energy_reliability=clamp(t.energy_reliability*.92+t.energy_access*.08*access_factor*power,0,1)
    t.energy_source=ERAS[t.era+1].energy

    local research_gain=(.008+t.literacy*.065+t.education*.025+
        math.min(2,population/5000)*.018+curiosity*.012+t.energy_reliability*.018)
        *access_factor*(.35+.65*power)*(discoveries.information and 1.25 or 1)
    if t.era==0 and v.tech_level<4 then research_gain=research_gain*.35 end
    t.research=t.research+research_gain
    t.total_research=t.total_research+research_gain

    -- Industrial energy and extraction have a real planetary cost.
    local emissions=0
    local depleted=0
    for _,s in ipairs(towns) do
        local r=world.planet.map.regions[s.region_id]
        local scale=s.population/math.max(1,population)
        local industrial_output=t.industry*(.0025+population/50000*.004)*scale*(.35+.65*power)
        local fossil_need=industrial_output*(1-renewables)
        local extraction=math.min(positive(r.minerals),fossil_need*.35)
        r.minerals=math.max(0,r.minerals-extraction)
        depleted=depleted+extraction
        local local_emissions=industrial_output*(.65+.35*(1-renewables))*(1-.62*conservation)
        r.pollution=clamp((r.pollution or 0)+local_emissions,0,1)
        r.fertility=clamp((r.fertility or .5)-local_emissions*.004,.04,1)
        r.capacity=30+r.fertility*70
        emissions=emissions+local_emissions
    end
    t.environmental_load=clamp(t.environmental_load*.985+emissions*8,0,1)
    t.cumulative_emissions=t.cumulative_emissions+emissions
    t.mineral_depletion=positive(t.mineral_depletion)+depleted

    if transition_ready(v,t,population,science,power) then
        local next_era=t.era+1
        local previous=t.era
        t.era=next_era
        t.technologies[#t.technologies+1]=ERAS[next_era+1].id
        t.history[#t.history+1]={year=year,era=next_era,name=ERAS[next_era+1].name,research=t.research}
        if #t.history>32 then table.remove(t.history,1) end
        t.research=0 -- Research progress is specific to the next technological era.
        event(world,year,v,previous,next_era)
        t.energy_source=ERAS[next_era+1].energy
    end
    return emissions
end
function M.step(world,year)
    local c=world.civilization
    if not c or year<= (c.technology_last_year or 0) then return false end
    c.technology_last_year=year
    local emissions=0
    for _,v in ipairs(c.societies or {}) do
        if not v.extinct and v.population>0 then emissions=emissions+step_society(world,v,year) end
    end
    local climate=world.planet.climate
    climate.civilization_warming=clamp((climate.civilization_warming or 0)+emissions*.006,0,.18)
    local total=0
    for _,r in ipairs(world.planet.map.regions) do total=total+(r.pollution or 0) end
    c.pollution=total/math.max(1,#world.planet.map.regions)
    return true
end
function M.summary(world,id)
    for _,v in ipairs(world.civilization.societies or {}) do
        if v.id==id then
            local t=initialize_society(v)
            local era=ERAS[t.era+1]
            return {era=t.era,name=era.name,energy_source=t.energy_source,research=t.research,
                literacy=t.literacy,education=t.education,energy_access=t.energy_access,
                energy_reliability=t.energy_reliability,industry=t.industry,
                infrastructure=t.infrastructure,environmental_load=t.environmental_load,
                cumulative_emissions=t.cumulative_emissions,mineral_depletion=t.mineral_depletion or 0,
                total_research=t.total_research,
                progress=clamp(t.research/(t.era==0 and 1.8 or (t.era==1 and 1.8 or (t.era==2 and 4.2 or 8.5))),0,1),
                history=t.history,technologies=t.technologies}
        end
    end
end
function M.eras()
    return ERAS
end
return M
