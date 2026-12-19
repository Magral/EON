-- Autonomous scientific networks, energy transitions and urban society (Lua 5.1).
local Projects=require "scripts.strategic_projects"
local Passages=require "scripts.passage_contracts"
local Ready=require "scripts.research_readiness"
local M={}
local TOWN_KNOWLEDGE_CAP=Ready.TOWN_KNOWLEDGE_CAP
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function n(x,d) return tonumber(x) or d or 0 end
local function unit(x,d) return clamp(n(x,d),0,1) end
local function positive(x) return math.max(0,n(x)) end
local FIELDS={
    {id="energy",name="Энергетика",threshold=1.8,discovery="Эффективные энергосети"},
    {id="engineering",name="Инженерия",threshold=2.0,discovery="Точное производство"},
    {id="biology",name="Биология",threshold=1.6,discovery="Устойчивая агротехника"},
    {id="information",name="Информатика",threshold=Ready.INFORMATION_THRESHOLD,discovery="Системы обмена знаниями"}
}
local function noise(seed,i,k)
    local x=(math.abs(math.floor(n(seed,1)))%2147483646+i*7919+k*104729)%2147483646+1
    x=(x*48271)%2147483647
    x=(x*48271)%2147483647
    return (x-1)/2147483646
end
local function log(world,year,kind,v,region,detail,institution)
    local c=world.civilization
    local e={domain="science",kind=kind,year=year,civilization_id=v.id,region_id=region or 0,
        detail=detail,institution=institution}
    for _,list in ipairs({c.science.events,c.events}) do
        local copy={}
        for k,value in pairs(e) do copy[k]=value end
        list[#list+1]=copy
        if #list>128 then table.remove(list,1) end
    end
end
local function society_state(world,v,index)
    local s=v.science or {}
    v.science=s
    s.bias=s.bias or {}
    s.progress=s.progress or {}
    s.discoveries=s.discoveries or {}
    for k,f in ipairs(FIELDS) do
        if s.bias[f.id]==nil then s.bias[f.id]=noise(world.meta.seed,index,k) end
        s.progress[f.id]=clamp(n(s.progress[f.id]),0,12)
    end
    s.focus=s.focus or "biology"
    s.energy_coverage=unit(s.energy_coverage,1)
    s.clean_share=unit(s.clean_share)
    s.energy_demand=positive(s.energy_demand)
    s.energy_supply=positive(s.energy_supply)
    s.fuel_used=positive(s.fuel_used)
    s.shortage_years=positive(s.shortage_years)
    s.recovery_years=positive(s.recovery_years)
    s.crisis=s.crisis==true
    s.movement=unit(s.movement)
    s.green_policy=s.green_policy==true
    s.urbanization=unit(s.urbanization)
    s.schools=positive(s.schools)
    s.universities=positive(s.universities)
    s.exchange=positive(s.exchange)
    return s
end
local function town_state(s)
    s.science=s.science or {}
    local q=s.science
    q.institute=clamp(math.floor(n(q.institute)),0,2)
    q.knowledge=clamp(n(q.knowledge),0,TOWN_KNOWLEDGE_CAP)
    q.clean_capacity=clamp(n(q.clean_capacity,.02),0,20)
    q.urban=unit(q.urban)
    q.imported=positive(q.imported)
    return q
end
function M.initialize(world)
    local c=world.civilization
    c.science=c.science or {}
    c.science.events=c.science.events or {}
    c.science.last_year=n(c.science.last_year,world.meta.year or 0)
    for i,r in ipairs(world.planet.map.regions) do
        if r.fuel_reserve==nil then r.fuel_reserve=4+28*noise(world.meta.seed,i,7) end
        r.fuel_reserve=positive(r.fuel_reserve)
    end
    for i,v in ipairs(c.societies) do society_state(world,v,i) end
    for _,s in ipairs(c.settlements) do town_state(s) end
    return c.science
end
local function spend(s,amount)
    local used=math.min(positive(s.materials),positive(amount))
    s.materials=positive(s.materials)-used
    return used
end
local function focus(v,s,r,institute,grid,mature_research)
    local t=v.technology
    local scores={
        energy=.15+.55*(1-s.energy_coverage)+.40*(v.culture.conservation or 0),
        engineering=.25+.45*t.industry+.22*(1-(v.culture.conservation or 0)),
        biology=.25+.45*(v.culture.conservation or 0)+.35*unit(r.pollution)+.25*unit(r.disturbance),
        information=.10+.48*(v.culture.curiosity or 0)+.45*t.literacy
    }
    local best,value=nil,-1
    for _,f in ipairs(FIELDS) do
        local score=scores[f.id]+s.bias[f.id]*.50
        if s.discoveries[f.id] then score=score-.35 end
        if f.id=="information" and Ready.information_paused(v) then score=score-2 end
        if (not mature_research or Ready.institution(f.id,{institute=institute},grid)) and score>value then best,value=f.id,score end
    end
    return best
end
local function adjacent(map,a,b)
    for _,id in ipairs(map.regions[a].neighbors or {}) do if id==b then return true end end
    return false
end
local function pair_key(a,b) if a<b then return a.."|"..b end return b.."|"..a end
local function exchange(world,towns,by_id)
    local c,map=world.civilization,world.planet.map
    local snapshot,delta={},{}
    local links=Projects.has_transfer(world) and {}
    for i,s in ipairs(towns) do snapshot[i]=s.science.knowledge; delta[i]=0; s.science.imported=0 end
    for i=1,#towns do
        local a=towns[i]
        for j=i+1,#towns do
            local b=towns[j]
            local va,vb=by_id[a.civilization_id],by_id[b.civilization_id]
            local same=va==vb
            local rel=not same and c.politics and c.politics.relations[pair_key(va.id,vb.id)]
            local contact=adjacent(map,a.region_id,b.region_id)
            local allowed=(same and contact) or (rel and rel.treaty~="war" and n(rel.attitude)>-.35 and
                (contact or rel.treaty=="alliance" or n(rel.trade_volume)>0))
            if allowed then
                local from,to=i,j
                if snapshot[j]>snapshot[i] then from,to=j,i end
                local gap=snapshot[from]-snapshot[to]
                -- Knowledge is copied, not consumed. Use a snapshot and cap total imports.
                delta[to]=delta[to]+Ready.ordinary_town_study(gap,same,
                    va.science.discoveries.information or vb.science.discoveries.information)
                if links and gap>=Ready.DIRECTED_STUDY_GAP then links[#links+1]={from,to,gap} end
            end
        end
    end
    if links then
        for _,link in ipairs(links) do
            local from,to,gap=link[1],link[2],link[3]
            local room=math.min(Ready.TOWN_STUDY_IMPORT_LIMIT,TOWN_KNOWLEDGE_CAP-snapshot[to])-delta[to]
            delta[to]=delta[to]+Projects.dissemination(world,towns[from],towns[to],gap,room,world.meta.year)
        end
    end
    for i,s in ipairs(towns) do
        local q=s.science
        local before=q.knowledge
        q.knowledge=math.min(TOWN_KNOWLEDGE_CAP,before+math.min(Ready.TOWN_STUDY_IMPORT_LIMIT,delta[i]))
        q.imported=q.knowledge-before
        local v=by_id[s.civilization_id]
        v.science.exchange=v.science.exchange+q.imported
    end
end
local function urban_migration(world,towns,by_id)
    local map=world.planet.map
    local moved={}
    for _,a in ipairs(towns) do
        local v=by_id[a.civilization_id]
        local best,score=nil,0
        if v.technology.era>=1 and a.population>=20 then
            for _,b in ipairs(towns) do
                if a~=b and a.civilization_id==b.civilization_id and adjacent(map,a.region_id,b.region_id)
                    and b.science.urban>a.science.urban+.18 and n(b.food_security)>.85
                    and b.population<2500 and not moved[b.id] then
                    local r=map.regions[b.region_id]
                    local value=b.science.urban*(1-unit(r.pollution))*(1-unit(r.disturbance))
                    if value>score then best,score=b,value end
                end
            end
        end
        if best and score>.15 and not moved[a.id] then
            local amount=math.min(a.population*.035,2500-best.population)
            local fraction=amount/a.population
            local food,materials=positive(a.food)*fraction,positive(a.materials)*fraction
            a.population=a.population-amount
            best.population=best.population+amount
            a.food=a.food-food; best.food=positive(best.food)+food
            a.materials=a.materials-materials; best.materials=positive(best.materials)+materials
            moved[a.id]=true; moved[best.id]=true
        end
    end
end
local SCHOOL_TECH,SCHOOL_POPULATION,SCHOOL_LITERACY,SCHOOL_SECURITY,SCHOOL_MATERIALS=2,35,.12,.75,.8

-- The preview and the annual decision use the same thresholds.
local function school_ready(tech,population,literacy,security,materials)
    return tech>=SCHOOL_TECH and population>=SCHOOL_POPULATION and literacy>=SCHOOL_LITERACY
        and security>=SCHOOL_SECURITY and materials>=SCHOOL_MATERIALS
end
function M.school_requirements(world,region)
    local c=world.civilization
    local site=world.planet.map.regions[region]
    if not site or site.id~=region then return end
    local town,society
    for _,candidate in ipairs(c.settlements) do
        if candidate.region_id==region and candidate.population>0 then
            for _,v in ipairs(c.societies) do
                if candidate.civilization_id==v.id and not v.extinct and v.population>0
                    and (not town or candidate.id<town.id) then
                    town,society=candidate,v
                end
            end
        end
    end
    if not town or n(town.science and town.science.institute)>0 then return end
    local literacy=n(society.technology and society.technology.literacy)
    local security=unit(town.food_security,1)
    local stock=n(town.materials)
    local tech=n(society.tech_level)
    return {
        ready=school_ready(tech,town.population,literacy,security,stock),
        tech=tech,population=town.population,literacy=literacy,security=security,materials=stock,
        min_tech=SCHOOL_TECH,min_population=SCHOOL_POPULATION,min_literacy=SCHOOL_LITERACY,
        min_security=SCHOOL_SECURITY,min_materials=SCHOOL_MATERIALS,
    }
end

function M.step(world,year)
    local c=world.civilization
    local state=M.initialize(world)
    if year<=state.last_year then return false end
    state.last_year=year
    -- Pre-project saves continue under their original science rules. No rules migrate on load.
    local mature_research=Projects.enabled(world)
    local by_id,towns,grid={},{},{}
    for _,v in ipairs(c.societies) do
        if not v.extinct and v.population>0 then
            if mature_research then grid[v.id]=Ready.measured_grid(v) end
            by_id[v.id]=v
            local s=v.science
            s.schools,s.universities,s.exchange=0,0,0
            s.energy_demand,s.energy_supply,s.fuel_used=0,0,0
        end
    end
    for _,town in ipairs(c.settlements) do
        if town.population>0 and by_id[town.civilization_id] then towns[#towns+1]=town end
    end
    -- Stable order; energy and institute investments draw on actual settlement stocks.
    local clean,weighted,contributions={},{},{}
    local school_work=Projects.has_joint_research(world) and {}
    for _,v in ipairs(c.societies) do
        if by_id[v.id] then clean[v.id]=0; weighted[v.id]=0; contributions[v.id]={} end
    end
    for _,town in ipairs(towns) do
        local v=by_id[town.civilization_id]
        local s,t,q=v.science,v.technology,town.science
        local r=world.planet.map.regions[town.region_id]
        local security=unit(town.food_security,1)
        local conservation=unit(v.culture.conservation)
        local institution
        if q.institute==0 and school_ready(v.tech_level,town.population,t.literacy,security,town.materials) then
            local paid=spend(town,SCHOOL_MATERIALS); q.institute=1
            q.focus=focus(v,s,r,q.institute,grid[v.id],mature_research)
            institution={settlement=town.id,from=0,to=1,paid=paid}
        elseif q.institute==1 and t.era>=1 and town.population>=80 and t.literacy>=.32
            and security>=.8 and town.materials>=2 then
            local paid=spend(town,2); q.institute=2
            institution={settlement=town.id,from=1,to=2,paid=paid}
        end
        if q.institute>=1 then s.schools=s.schools+1 end
        if q.institute==2 then s.universities=s.universities+1 end
        -- Schools remain visible when unfunded, but output scales with actual maintenance.
        if q.institute>0 then
            local need=.015*q.institute
            local funding=spend(town,need)/need
            if not q.focus or (mature_research and not Ready.institution(q.focus,q,grid[v.id]))
                or s.discoveries[q.focus] or (q.focus=="information" and Ready.information_paused(v)) then
                q.focus=focus(v,s,r,q.institute,grid[v.id],mature_research)
            end
            local gain=(.012+.035*t.literacy+.025*unit(v.culture.curiosity))*
                q.institute*security*funding*(.5+.5*s.energy_coverage)
            local before=q.knowledge
            local ordinary_gain=gain
            if school_work then
                school_work[town.id]={field=q.focus,gain=math.min(ordinary_gain,math.max(0,TOWN_KNOWLEDGE_CAP-before))}
            end
            gain=gain+Projects.research(world,town,q,gain,year,grid[v.id])
            q.knowledge=math.min(TOWN_KNOWLEDGE_CAP,q.knowledge+gain)
            if institution and q.knowledge>before then
                -- Measure the institution's own work before inter-town copying.
                institution.work=q.knowledge-before
                institution.field=q.focus
            end
            local list=contributions[v.id]
            list[q.focus]=n(list[q.focus])+gain
            Projects.school_program(world,town,ordinary_gain,year)
        end
        if institution then
            local school=institution.to==1
            log(world,year,school and "school" or "university",v,town.region_id,
                school and "Открыта научная школа" or "Основан университет",institution)
        end
        local target=clamp(t.infrastructure*.48+t.industry*.32+math.min(1,town.population/400)*.20,0,1)
        local urban_spend=spend(town,math.min(.06,math.max(0,target-q.urban)*.10)*security)
        q.urban=clamp(q.urban+urban_spend*.16-.004*(1-security),0,1)
        if t.era>=1 then
            local desire=.18+conservation*.55+s.movement*.35+(s.discoveries.energy and .35 or 0)
            local investment=spend(town,math.min(.18,desire*.10)*security)
            q.clean_capacity=clamp(q.clean_capacity+investment*.40-.002*q.clean_capacity,0,20)
            local potential=.35+.35*unit(r.moisture,.5)+.30*unit(r.temperature,.5)
            local demand=town.population/100*(.045+.15*t.industry+.05*q.urban)
            local renewable=math.min(demand,q.clean_capacity*potential*(s.discoveries.energy and 1.35 or 1))
            local efficiency=.7+t.infrastructure*.6
            local fuel=math.min(r.fuel_reserve,math.max(0,demand-renewable)/efficiency)
            r.fuel_reserve=r.fuel_reserve-fuel
            local supply=renewable+fuel*efficiency
            s.energy_demand=s.energy_demand+demand
            s.energy_supply=s.energy_supply+supply
            s.fuel_used=s.fuel_used+fuel
            clean[v.id]=clean[v.id]+renewable
            -- Local fuel use adds pollution; the main technology model is scaled next year.
            r.pollution=unit(n(r.pollution)+fuel*.0015*(1-.5*conservation))
        end
        weighted[v.id]=weighted[v.id]+unit(r.pollution)*town.population
    end
    exchange(world,towns,by_id)
    urban_migration(world,towns,by_id)
    for _,v in ipairs(c.societies) do
        if by_id[v.id] then
            local s,t=v.science,v.technology
            local old_crisis,old_policy=s.crisis,s.green_policy
            s.energy_coverage=s.energy_demand>0 and unit(s.energy_supply/s.energy_demand) or 1
            s.clean_share=s.energy_supply>0 and unit(clean[v.id]/s.energy_supply) or 0
            if t.era>=1 and s.energy_coverage<.72 then
                s.shortage_years=s.shortage_years+1; s.recovery_years=0
            elseif s.energy_coverage>=.90 then
                s.shortage_years=0; s.recovery_years=s.recovery_years+1
            else s.shortage_years=0; s.recovery_years=0 end
            if s.shortage_years>=2 then s.crisis=true end
            if s.recovery_years>=3 then s.crisis=false end
            if s.crisis~=old_crisis then
                log(world,year,s.crisis and "energy_crisis" or "energy_recovery",v,0,
                    s.crisis and "Энергетический кризис" or "Энергоснабжение восстановлено")
            end
            if s.crisis then
                v.stability=unit(n(v.stability)-.025*(1-s.energy_coverage))
                v.unrest=unit(n(v.unrest)+.04*(1-s.energy_coverage))
            end
            -- Effects are consumed by the next year's technology / food economy.
            s.movement=unit(s.movement+.025*(weighted[v.id]/math.max(1,v.population)+
                t.environmental_load+(s.crisis and .25 or 0))-.008*(1-t.literacy))
            if s.movement>=.60 then s.green_policy=true elseif s.movement<.35 then s.green_policy=false end
            if s.green_policy~=old_policy then
                log(world,year,s.green_policy and "green_movement" or "green_decline",v,0,
                    s.green_policy and "Экологическое движение получило влияние" or "Экологическое движение ослабло")
            end
            if s.green_policy then v.culture.conservation=unit(n(v.culture.conservation)+.012*s.movement) end
            local urban_pop=0
            local list=contributions[v.id]
            for _,town in ipairs(towns) do
                if town.civilization_id==v.id then
                    if town.population>=100 and town.science.urban>=.35 then urban_pop=urban_pop+town.population end
                    if town.science.institute>0 and town.science.focus then
                        local id=town.science.focus
                        if not mature_research or id~="energy" then list[id]=n(list[id])+town.science.imported*.14 end
                    end
                end
            end
            s.urbanization=unit(urban_pop/math.max(1,v.population))
            if s.urbanization>=.50 and not s.urban_majority then
                s.urban_majority=true
                log(world,year,"urban_majority",v,0,"Большинство населения живёт в городах")
            elseif s.urbanization<.40 and s.urban_majority then
                s.urban_majority=false
                log(world,year,"ruralization",v,0,"Городское население утратило большинство")
            end
            local highest=0
            for _,f in ipairs(FIELDS) do
                local gain=n(list[f.id])
                local learning=.012+.035*t.literacy+.025*unit(v.culture.curiosity)
                if not mature_research or f.id~="energy" or (grid[v.id] and s.energy_demand>0 and s.energy_supply>0) then
                    gain=gain+Passages.teach(world,v,f.id,12-s.progress[f.id]-gain,year,learning)
                end
                if school_work and not s.discoveries[f.id] and s.progress[f.id]+gain<f.threshold then
                    gain=gain+Projects.joint_research(world,v,f.id,school_work,12-s.progress[f.id]-gain,year,grid[v.id])
                end
                if gain>highest then highest=gain; s.focus=f.id end
                s.progress[f.id]=clamp(s.progress[f.id]+gain,0,12)
                if not s.discoveries[f.id] and s.progress[f.id]>=f.threshold and (f.id~="information" or t.era>=Ready.INFORMATION_RESUME_ERA)
                    and (not mature_research or f.id~="energy" or (grid[v.id] and s.energy_demand>0 and s.energy_supply>0 and s.universities>0 and gain>0)) then
                    s.discoveries[f.id]=year
                    log(world,year,"scientific_discovery",v,0,f.discovery)
                end
            end
        end
    end
    local pollution=0
    for _,r in ipairs(world.planet.map.regions) do pollution=pollution+unit(r.pollution) end
    c.pollution=pollution/math.max(1,#world.planet.map.regions)
    return true
end
function M.summary(world,id)
    for _,v in ipairs(world.civilization.societies) do
        if v.id==id then
            local s=v.science
            if not s then return nil end
            local fields={}
            for _,f in ipairs(FIELDS) do
                fields[#fields+1]={id=f.id,name=f.name,progress=unit(s.progress[f.id]/f.threshold),
                    discovery=f.discovery,year=s.discoveries[f.id]}
            end
            return {schools=s.schools,universities=s.universities,focus=s.focus,fields=fields,
                energy_coverage=s.energy_coverage,clean_share=s.clean_share,crisis=s.crisis,
                urbanization=s.urbanization,movement=s.movement,green_policy=s.green_policy,exchange=s.exchange,
                energy_demand=s.energy_demand,energy_supply=s.energy_supply,fuel_used=s.fuel_used}
        end
    end
end
return M
