-- Rules used by the live simulation, not authored episodes. A rule enumerates
-- genuine subjects, scores eligible conditions and owns allowed actions.
-- External views receive snapshots, never mutable world references.
local SpeciesNames=require "scripts.species_names"
local M={}
local function num(x,d) return tonumber(x) or d or 0 end
local function clamp(x,lo,hi) return math.max(lo,math.min(hi,x)) end
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function species(w,id)
    for _,s in ipairs(w.planet.biosphere.species) do if s.id==id and not s.extinct then return s end end
end
local function society(w,id)
    for _,s in ipairs(w.civilization.societies) do if s.id==id and not s.extinct and s.population>0 then return s end end
end
local function town(w,id)
    for _,s in ipairs(w.civilization.settlements) do if s.id==id and s.population>0 and not s.k2_local then return s end end
end
local function relation(w,key)
    local p=w.civilization.politics
    return p and p.relations[key]
end
local function region(w,id) return w.planet.map.regions[id or 0] end
local function actor(kind,id,region_id)
    return {kind=kind,id=id,region_id=region_id}
end
local function delta(metric,unit,operation,amount)
    return {metric=metric,unit=unit,operation=operation,amount=amount}
end
local function action(key,label,cost,duration,description,effects,apply)
    return {key=key,label=label,cost=cost,duration=duration,description=description,effects=effects,apply=apply}
end
local function culture(field,change)
    return delta(field,"index","add_per_application",change)
end
local function nurture(v,d1,d2)
    v.culture[d1.metric]=clamp(num(v.culture[d1.metric])+d1.amount,0,1)
    v.culture[d2.metric]=clamp(num(v.culture[d2.metric])+d2.amount,0,1)
end
local function coastfield(w,e,d)
    local r=region(w,e.region_id)
    r.disturbance=clamp(num(r.disturbance)+d[1].amount,0,1)
    r.fertility=clamp(num(r.fertility)+d[2].amount,.04,1)
    r.capacity=30+r.fertility*70
end
local function herbtrait(w,e,d)
    local s=species(w,e.species_id)
    s.traits[d[1].metric]=clamp(num(s.traits[d[1].metric],.5)+d[1].amount,0,1)
    s.traits.efficiency=clamp(num(s.traits.efficiency)+d[2].amount,0,1)
end
local conserve=function(w,e,d) nurture(society(w,e.society_id),d[1],d[2]) end
local function care(w,e,d)
    local s=species(w,e.species_id)
    s.infection[e.region_id]=clamp(num(s.infection[e.region_id])*d[1].amount,0,1)
    s.parasites[e.region_id]=clamp(num(s.parasites[e.region_id])*d[2].amount,0,1)
end
local function restore_field(w,e,d)
    for _,s in ipairs(w.planet.biosphere.species) do
        if not s.extinct and (s.populations[e.region_id] or 0)>0 then
            s.traits.resilience=clamp(num(s.traits.resilience)+d[1].amount,0,1)
            s.traits.efficiency=clamp(num(s.traits.efficiency)+d[2].amount,0,1)
        end
    end
end
local function inspire(w,e,d)
    local v=society(w,e.society_id)
    v.knowledge=num(v.knowledge)+d[1].amount
    v.culture.reverence=clamp(num(v.culture.reverence)+d[2].amount,0,1)
end
local function relief_stock(population,food,rate)
    return math.min(population/100*2+1,num(food)+population/100*rate)
end
-- Read-only quote of the same capped stock calculation used by relief.
-- Not a proposed ration or reward. No annual projection.
function M.relief_stock_now(population,food,rate)
    if type(population)~="number" or population<=0 or population>=math.huge
        or type(food)~="number" or food<0 or food>=math.huge or population~=population or food~=food then return end
    if type(rate)~="number" or rate~=rate or rate<0 or rate>=math.huge then return end
    return relief_stock(population,food,rate)
end
local function relief(w,e,d)
    local t=town(w,e.settlement_id)
    local v=society(w,e.society_id)
    t.food=relief_stock(t.population,t.food,d[1].amount)
    v.culture.reverence=clamp(num(v.culture.reverence)+d[2].amount,0,1)
end
local function mediate(w,e,d)
    local r=relation(w,e.relation_key)
    r.tension=clamp(num(r.tension)+d[1].amount,0,1)
    r.attitude=clamp(num(r.attitude)+d[2].amount,-1,1)
end
local function shelter(w,e,d)
    local r=relation(w,e.relation_key)
    for _,id in ipairs({r.a_id,r.b_id}) do
        local v=society(w,id)
        if v then
            v.stability=clamp(num(v.stability)+d[1].amount,0,1)
            v.culture.cooperation=clamp(num(v.culture.cooperation)+d[2].amount,0,1)
        end
    end
end
local function genetic_action(key,label,cost,duration,description,trait)
    return action(key,label,cost,duration,description,{culture(trait,.025),culture("efficiency",-.008)},herbtrait)
end
local function conserve_action(label,description)
    return action("conserve",label,9,6,description,{culture("conservation",.018),culture("cooperation",.009)},conserve)
end
local rules={
 {kind="recovery",family="environment",id="terrain_recovery",title="Раненая биосфера",
  actors=function(w,e) local r=region(w,e.region_id);if r then return {actor("region",r.id,r.id)},{disturbance=r.disturbance,fertility=r.fertility} end end,
  scan=function(w,emit)
    for i,r in ipairs(w.planet.map.regions) do
        if num(r.disturbance)>.18 then emit(80+40*r.disturbance,{region_id=i,
            context="Регион "..i..": разрушение "..math.floor(r.disturbance*100).."%. Помощь изменит восстановление, но не отменит вымирания."}) end
    end
  end,
  actions={
    action("restore","Восстановить среду",12,5,"Снижает разрушение и восстанавливает плодородие 5 лет.",
        {culture("disturbance",-.045),culture("fertility",.018)},coastfield),
    action("adapt","Укрепить выживших",8,4,"Повышает устойчивость обитателей 4 года, снижая эффективность.",
        {culture("resilience",.012),culture("efficiency",-.004)},restore_field)
  }},
 {kind="war",family="relations",id="society_tension",title="Общества на грани разрушения",
  actors=function(w,e)
    local r=relation(w,e.relation_key)
    if r and society(w,r.a_id) and society(w,r.b_id) then return {actor("society",r.a_id),actor("society",r.b_id)},
        {tension=r.tension,attitude=r.attitude,treaty=r.treaty} end
  end,
  scan=function(w,emit)
    local p=w.civilization.politics
    local keys={}
    for k in pairs(p and p.relations or {}) do keys[#keys+1]=k end
    table.sort(keys)
    for _,k in ipairs(keys) do
        local r=p.relations[k]
        local a,z=society(w,r.a_id),society(w,r.b_id)
        if a and z and (r.treaty=="war" or num(r.tension)>.75) then
            emit(95+20*num(r.tension),{relation_key=k,
                context=a.name.." / "..z.name..": напряжённость "..math.floor(num(r.tension)*100).."%."})
        end
    end
  end,
  actions={
    action("mediate","Послать знак мира",12,5,"Снижает напряжённость и улучшает отношения; мир не гарантирован.",
        {culture("tension",-.045),culture("attitude",.04)},mediate),
    action("shelter","Защитить жителей",10,4,"Укрепляет устойчивость обществ, не прекращая войну напрямую.",
        {culture("stability",.025),culture("cooperation",.01)},shelter)
  }},
 {kind="famine",family="subsistence",id="settlement_shortage",title="Поселение на грани голода",
  actors=function(w,e)
    local t,v=town(w,e.settlement_id),society(w,e.society_id)
    if t and v then return {actor("settlement",t.id,t.region_id),actor("society",v.id)},
        {ration_coverage=t.food_security,food=t.food} end
  end,
  scan=function(w,emit)
    for _,s in ipairs(w.civilization.settlements) do
        local v=society(w,s.civilization_id)
        if s.population>0 and not s.k2_local and v and num(s.food_security,1)<.75 then
            emit(88+25*(1-s.food_security),{settlement_id=s.id,society_id=v.id,region_id=s.region_id,
                context=v.name..": регион "..s.region_id..", обеспеченность пищей "..math.floor(s.food_security*100).."%."})
        end
    end
  end,
  actions={
    action("relief","Дар пищи",10,3,"Помогает пережить голод 3 года; усиливает почитание Создателя.",
        {delta("food","game_food","scale_population_capped",.65),culture("reverence",.025)},relief),
    conserve_action("Открыть путь к сохранению","Усиливает бережливость и сотрудничество, но не создаёт пищу.")
  }},
 {kind="disease",family="health",id="local_species_health",title="Болезнь среди живых видов",
  actors=function(w,e)
    local s=species(w,e.species_id)
    if s and (s.populations[e.region_id] or 0)>0 then return {actor("species",s.id,e.region_id)},
        {infection=num(s.infection and s.infection[e.region_id]),parasites=num(s.parasites and s.parasites[e.region_id])} end
  end,
  scan=function(w,emit)
    for _,s in ipairs(w.planet.biosphere.species) do
        if not s.extinct then
            local at,maximum=nil,0
            for i,n in ipairs(s.populations) do
                if n>0 then
                    local pressure=num(s.infection and s.infection[i])+num(s.parasites and s.parasites[i])
                    if pressure>maximum then at,maximum=i,pressure end
                end
            end
            if at and maximum>.18 then emit(60+30*maximum,{species_id=s.id,region_id=at,
                context=s.name..": болезнь и паразиты в регионе "..at.."."}) end
        end
    end
  end,
  actions={
    action("heal","Ослабить болезнь",10,4,"Снижает заражение и паразитарную нагрузку 4 года.",
        {delta("infection","index","multiply_per_application",.65),delta("parasites","index","multiply_per_application",.75)},care),
    genetic_action("immunity","Усилить иммунитет",12,5,"Наследуемая защита усиливается, но снижается эффективность.","immunity")
  }},
 {kind="insight",family="knowledge",id="society_knowledge",title="Время открытий",
  actors=function(w,e)
    local s=society(w,e.society_id)
    if s then return {actor("society",s.id)},{knowledge=s.knowledge,technology_level=s.tech_level,
        conservation=s.culture.conservation,cooperation=s.culture.cooperation,reverence=s.culture.reverence} end
  end,
  scan=function(w,emit)
    for _,v in ipairs(w.civilization.societies) do
        if society(w,v.id) then emit(35+10*num(v.culture.curiosity),{society_id=v.id,
            context=v.name..": знания "..math.floor(num(v.knowledge))..", технологии "..v.tech_level..", почитание "..math.floor(num(v.culture.reverence)*100).."%."}) end
    end
  end,
  actions={
    action("inspire","Даровать вдохновение",12,5,"Ускоряет накопление знаний 5 лет; усиливает почитание.",
        {delta("knowledge","game_knowledge","add_per_application",.22),culture("reverence",.018)},inspire),
    conserve_action("Вдохновить на бережливость","Повышает охрану природы и сотрудничество 6 лет.")
  }},
 {kind="evolution",family="adaptation",id="species_adaptation",title="Выживание эволюционной линии",
  actors=function(w,e)
    local s=species(w,e.species_id)
    if s and (s.populations[e.region_id] or 0)>0 then return {actor("species",s.id,e.region_id)},
        {fitness=s.mean_fitness,resilience=s.traits.resilience,efficiency=s.traits.efficiency,tolerance=s.traits.tolerance} end
  end,
  scan=function(w,emit)
    for _,s in ipairs(w.planet.biosphere.species) do
        if not s.extinct and s.role~="producer" then
            local at,n=nil,0
            for i,pop in ipairs(s.populations) do if pop>n then at,n=i,pop end end
            if at and n>=.5 then emit(20+10*(1-num(s.mean_fitness,.5)),{species_id=s.id,region_id=at,
                context=s.name..": адаптация к среде региона "..at..". Изменения наследуются."}) end
        end
    end
  end,
  actions={
    genetic_action("adapt","Укрепить выживших",8,4,"Усиливает наследуемую устойчивость; эффективность снижается.","resilience"),
    genetic_action("diversify","Открыть новую нишу",10,5,"Расширяет климатическую толерантность, снижая эффективность.","tolerance")
  }}
}
local by_kind={}
for _,rule in ipairs(rules) do by_kind[rule.kind]=rule end
local observe={key="observe",label="Не вмешиваться",cost=0,duration=0,description="Мир продолжит самостоятельное развитие.",effects={}}

local function scan(world,offer)
    for _,rule in ipairs(rules) do
        rule.scan(world,function(rank,e)
            e.kind,e.title=rule.kind,rule.title
            offer(rule,rank,e)
        end)
    end
end

-- Selection policy is separate from collecting eligible facts. Preserve
-- mature candidacy and ties; an alternative director can rank these same
-- eligible proposals later without changing their rules or actual outcomes.
function M.candidate(world)
    local best,score=nil,0
    scan(world,function(_,rank,e)
        if rank>score then best,score=e,rank end
    end)
    return best
end

function M.eligible(world)
    local out={}
    scan(world,function(rule,rank,e)
        local a,facts=rule.actors(world,e)
        out[#out+1]={channel="creator",family=rule.family,rule_id=rule.id,score=rank,
            source=e,actors=a,facts=facts}
    end)
    return out
end
function M.valid(world,event)
    local rule=by_kind[event.kind]
    return rule and rule.actors(world,event)~=nil
end
local function options(kind)
    local rule=by_kind[kind]
    return rule and rule.actions or {}
end
local function choice(kind,key)
    for _,a in ipairs(options(kind)) do if a.key==key then return a end end
end
function M.choice(kind,key)
    local a=choice(kind,key)
    if a then return {id=a.key,label=a.label,cost=a.cost,duration=a.duration,description=a.description} end
end
-- Migration fallback for old log entries; no match means no known debit.
function M.legacy_cost(label)
    local cost
    for _,rule in ipairs(rules) do
        for _,a in ipairs(rule.actions) do
            if a.label==label then
                if cost and cost~=a.cost then return nil end
                cost=a.cost
            end
        end
    end
    return cost
end

function M.apply(world,event)
    local a=choice(event.kind,event.choice_id)
    if a then a.apply(world,event,a.effects) end
end
function M.options(kind)
    local out={}
    for _,a in ipairs(options(kind)) do out[#out+1]=M.choice(kind,a.key) end
    out[#out+1]={id=observe.key,label=observe.label,cost=0,duration=0,description=observe.description}
    return out
end

function M.creator(world)
    local state=world.creator
    local e=state.pending
    local r=e and by_kind[e.kind]
    if not r then return end
    local actors,facts=r.actors(world,e)
    if not actors then return end
    local open=world.meta.year<e.expires_year
    local out={channel="creator",family=r.family,rule_id=r.id,id=e.id,kind=e.kind,title=r.title,year=e.year,
        expires_year=e.expires_year,actors=actors,facts=facts,actions={}}
    local function add(a,available)
        out.actions[#out.actions+1]={key=a.key,label=a.label,duration=a.duration,description=a.description,
            costs=a.cost>0 and {{resource="echo",amount=a.cost}} or {}, effects=copy(a.effects),available=available}
    end
    for _,a in ipairs(r.actions) do add(a,open and state.influence>=a.cost and #state.effects<16) end
    add(observe,open)
    return out
end

-- The same shape for an autonomous community dilemma already staged by the
-- exact Book replay. This only describes current valid proposals. Selection
-- and all material accounting remain in situation_runtime and Legacy.resolve.
local community_actions={
    aid={"Помощь","food","food"},
    exchange={"Обмен","food","food"},
    detour={"Обходной путь","food","food"},
    negotiate={"Открыть проход","materials","passage"},
    receive={"Принять переселенцев","materials","residents"},
    resettle={"Основать поселение","materials","residents"}
}
function M.community(quote)
    if type(quote)~="table" or quote.model~="eon:legacy-book-turn-v1" or quote.phase~="choice" or type(quote.fact)~="table"
        or type(quote.actor)~="string" or type(quote.actions)~="table" then return end
    local out={channel="community",family="subsistence",rule_id="community_shortage_response",id=quote.id,
        kind="shortage",year=quote.year,actors={actor("settlement",quote.actor,quote.region)},facts=copy(quote.fact),actions={}}
    for _,a in ipairs(quote.actions) do
        local def=community_actions[a.kind]
        if def then
            local payer=def[2]=="food" and a.from or a.target
            local costs=a.cost and {{resource=def[2],amount=a.cost,payer_id=payer}} or {}
            if a.payment then costs[#costs+1]={resource="materials",amount=a.payment,payer_id=a.target} end
            local unit=def[3]=="residents" and "resident_count" or def[3]=="passage" and "index" or "game_food"
            local effects=a.benefit and {delta(def[3],unit,"projected",a.benefit)} or {}
            out.actions[#out.actions+1]={key=a.key,label=def[1],kind=a.kind,duration=0,costs=costs,effects=effects,
                available=true,from=a.from,to=a.to,region_id=a.region,via_region_id=a.via}
        end
    end
    if quote.can_delegate then out.actions[#out.actions+1]={key="delegate",label="Оставить решение общине",
        available=true,duration=0,costs={},effects={}} end
    return out
end
-- Consequence records are not offers. Persist only facts already verified at
-- their simulation source; older entries without typed facts stay readable.
M.AUTONOMOUS_MODEL="eon:autonomous-situation-v1"
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function int(n) return finite(n) and n>=0 and n%1==0 end
local function present(x) return type(x)=="string" and x~="" end

-- A route may carry two independent shipments, even in opposite directions.
-- Never reconstruct one from the other or from the current settlements.
local function posting(route,key)
    local p,qty=route.postings[key],route[key]
    if type(p)~="table" or not finite(qty) or qty<=0
        or not present(p.from) or not present(p.to) or p.from==p.to
        or not int(p.from_region) or p.from_region==0 or not int(p.to_region)
        or p.to_region==0 or p.from_region==p.to_region then return end
    local same=p.from==route.from and p.to==route.to
    if not same and not (key=="materials" and p.from==route.to and p.to==route.from) then return end
    if not finite(p.from_before) or not finite(p.from_after) or not finite(p.to_before) or not finite(p.to_after)
        or p.from_after<0 or p.to_before<0 or p.from_before<=p.from_after or p.to_after<=p.to_before
        or math.abs((p.from_before-qty)-p.from_after)>1e-10
        or math.abs((p.to_before+qty)-p.to_after)>1e-10 then return end
    return {model=M.AUTONOMOUS_MODEL,channel="society",family="trade",rule_id="adjacent_transfer",
        year=route.year,kind="transfer",resource=key,amount=qty,
        actors={actor("settlement",p.from,p.from_region),actor("settlement",p.to,p.to_region)},
        before={source=p.from_before,recipient=p.to_before},after={source=p.from_after,recipient=p.to_after},
        costs={{resource=key,amount=qty,payer_id=p.from}}}
end
local trade_goods={"food","materials"}
function M.trade_postings(route)
    local out={}
    if type(route)~="table" or not int(route.year) or type(route.postings)~="table" then return out end
    for _,key in ipairs(trade_goods) do
        local fact=posting(route,key)
        if fact then out[#out+1]=fact end
    end
    return out
end
local function school(e)
    local x=e.institution
    local level=e.kind=="school" and 1 or 2
    if type(x)~="table" or x.from~=level-1 or x.to~=level or not int(e.region_id) or e.region_id<1
        or not present(e.civilization_id) or not present(x.settlement) or not finite(x.paid) or x.paid<=0 then return end
    local work=finite(x.work) and x.work>0 and x.work or nil
    return {family="knowledge",rule_id="education_institution",
        actors={actor("settlement",x.settlement,e.region_id),actor("society",e.civilization_id)},
        before={institution_level=x.from},after={institution_level=x.to,work=work,
            field=work and present(x.field) and x.field or nil},
        costs={{resource="materials",amount=x.paid,payer_id=x.settlement}}}
end
local function diplomacy_row(x)
    if type(x)~="table" or not present(x.treaty) or not int(x.trust_years)
        or not finite(x.attitude) or x.attitude < -1 or x.attitude>1
        or not finite(x.tension) or x.tension<0 or x.tension>1
        or not finite(x.trade_volume) or x.trade_volume<0 then return end
    return {treaty=x.treaty,trust_years=x.trust_years,attitude=x.attitude,tension=x.tension,trade_volume=x.trade_volume}
end
local function alliance(e)
    local x=e.agreement
    if type(x)~="table" or not present(e.a_id) or not present(e.b_id) or e.a_id==e.b_id then return end
    local b,z=diplomacy_row(x.before),diplomacy_row(x.after)
    if not b or not z or b.treaty=="alliance" or b.treaty=="war" or z.treaty~="alliance"
        or b.trust_years+1~=z.trust_years or z.trust_years<5 or z.attitude<.65 or z.trade_volume<.2 then return end
    return {family="relations",rule_id="diplomatic_alliance",
        actors={actor("society",e.a_id),actor("society",e.b_id)},before=b,after=z}
end

local function stock(x)
    if type(x)~="table" or not finite(x.population) or x.population<0 or not finite(x.food) or x.food<0
        or not finite(x.materials) or x.materials<0 then return end
    return {population=x.population,food=x.food,materials=x.materials}
end
local function expansion(e)
    local x=e.expansion
    if type(x)~="table" or not present(e.civilization_id) or not present(x.parent_id)
        or not present(x.founded_id) or x.parent_id==x.founded_id
        or not int(x.parent_region_id) or x.parent_region_id<1
        or not int(e.region_id) or e.region_id<1 or e.region_id==x.parent_region_id then return end
    local before,after,arrived=stock(x.source_before),stock(x.source_after),stock(x.founded)
    local site=x.site
    if not (before and after and arrived and type(site)=="table" and present(site.biome)
        and finite(site.habitat) and site.habitat>=.25 and site.habitat<=1
        and finite(site.producers) and site.producers>=0
        and finite(site.pollution) and site.pollution>=0 and site.pollution<=1
        and finite(site.disturbance) and site.disturbance>=0 and site.disturbance<.65
        and site.producers*site.habitat*(1-site.pollution)>=3) then return end
    local security=x.source_before.food_security
    if not finite(security) or security<.85 or security>1 or before.population<110 or before.materials<1
        or arrived.population~=math.floor(before.population*.24) or arrived.food~=before.food*.24
        or arrived.materials~=.5 or before.population-arrived.population~=after.population
        or before.food-arrived.food~=after.food or before.materials-1~=after.materials then return end
    before.food_security=security
    return {family="settlements",rule_id="settlement_expansion",society_id=e.civilization_id,
        actors={actor("settlement",x.parent_id,x.parent_region_id),actor("settlement",x.founded_id,e.region_id)},
        before={source=before},after={source=after,founded=arrived},
        site={biome=site.biome,habitat=site.habitat,producers=site.producers,pollution=site.pollution,disturbance=site.disturbance},
        costs={{resource="materials",amount=before.materials-after.materials,payer_id=x.parent_id}}}
end

function M.autonomous(source,e)
    if type(e)~="table" or not int(e.year) then return end
    local r
    if source=="civilization" and e.domain=="science" and (e.kind=="school" or e.kind=="university") then r=school(e)
    elseif source=="politics" and e.kind=="alliance" then r=alliance(e)
    elseif source=="civilization" and e.domain=="civilization" and e.kind=="settlement"
        and e.detail=="expansion" then r=expansion(e) end
    if not r then return end
    r.model,r.channel,r.year,r.kind=M.AUTONOMOUS_MODEL,"society",e.year,e.kind
    return r
end

function M.observation(entry)
    local r=type(entry)=="table" and entry.situation
    if type(r)~="table" or r.model~=M.AUTONOMOUS_MODEL or r.channel~="society"
        or r.year~=entry.year or r.kind~=entry.kind or type(r.actors)~="table" then return end
    local a,b=r.actors[1],r.actors[2]
    if type(a)~="table" or type(b)~="table" or r.actors[3]~=nil then return end
    local seen
    if r.rule_id=="education_institution" and a.kind=="settlement" and b.kind=="society"
        and a.region_id==entry.region_id and b.id==entry.society_id and type(r.costs)=="table"
        and type(r.before)=="table" and type(r.after)=="table" then
        local c=r.costs[1]
        if type(c)=="table" and c.resource=="materials" and c.payer_id==a.id and r.costs[2]==nil then
            seen=M.autonomous(entry.source,{year=entry.year,kind=entry.kind,domain="science",
                region_id=entry.region_id,civilization_id=b.id,institution={settlement=a.id,paid=c.amount,
                from=r.before.institution_level,to=r.after.institution_level,work=r.after.work,field=r.after.field}})
        end
    elseif r.rule_id=="diplomatic_alliance" and a.kind=="society" and b.kind=="society"
        and present(a.id) and present(b.id) and a.id==entry.society_id and entry.ref==a.id.."|"..b.id then
        seen=M.autonomous(entry.source,{year=entry.year,kind=entry.kind,a_id=a.id,b_id=b.id,
            agreement={before=r.before,after=r.after}})
    elseif r.rule_id=="settlement_expansion" and a.kind=="settlement" and b.kind=="settlement"
        and r.society_id==entry.society_id and b.region_id==entry.region_id and entry.detail=="expansion"
        and type(r.costs)=="table" and type(r.before)=="table" and type(r.after)=="table" then
        local c=r.costs[1]
        if type(c)=="table" and c.resource=="materials" and c.payer_id==a.id and c.amount==1 and r.costs[2]==nil then
            seen=M.autonomous(entry.source,{year=entry.year,kind=entry.kind,domain="civilization",detail=entry.detail,
                region_id=entry.region_id,civilization_id=entry.society_id,
                expansion={parent_id=a.id,parent_region_id=a.region_id,founded_id=b.id,site=r.site,
                    source_before=r.before.source,source_after=r.after.source,founded=r.after.founded}})
        end
    end
    if seen and seen.family==r.family then return seen end
end
-- Observed first application of an existing Creator choice, not its later
-- effects, an incident forecast, or a request for another action.
M.CREATOR_OUTCOME_MODEL="eon:creator-outcome-v1"
local function probability(n) return finite(n) and n>=0 and n<=1 end
local function society_outcome(s)
    if type(s)=="table" and present(s.id) and probability(s.stability) and probability(s.cooperation) then
        return {id=s.id,stability=s.stability,cooperation=s.cooperation}
    end
end
local function terrain_outcome(r)
    if type(r)=="table" and int(r.id) and r.id>0 and present(r.biome)
        and probability(r.disturbance) and probability(r.fertility) and finite(r.capacity) and r.capacity>=0 then
        return {id=r.id,biome=r.biome,disturbance=r.disturbance,fertility=r.fertility,capacity=r.capacity}
    end
end
local function diplomacy_outcome(r,a,b)
    if type(r)=="table" and present(r.key) and present(r.treaty) and finite(r.attitude) and r.attitude>=-1
        and r.attitude<=1 and probability(r.tension) and type(a)=="table" and type(b)=="table"
        and a.id~=b.id then
        local low,high=a.id,b.id
        if high<low then low,high=high,low end
        if r.key==low.."|"..high then
            return {key=r.key,treaty=r.treaty,tension=r.tension,attitude=r.attitude}
        end
    end
end
local insight_fields={
    inspire={knowledge=true,reverence=true},
    conserve={conservation=true,cooperation=true},
}
local function insight_outcome(s,action_key)
    local fields=insight_fields[action_key]
    if not fields or type(s)~="table" or not present(s.id)
        or (s.name~=nil and (not present(s.name) or #s.name>256)) then return end
    local out={id=s.id,name=s.name}
    for metric in pairs(fields) do
        local n=s[metric]
        if metric=="knowledge" then
            if not finite(n) or n<0 then return end
        elseif not probability(n) then return end
        out[metric]=n
    end
    return out
end
local function insight_step(action_key,b,z,cost)
    local chosen=choice("insight",action_key)
    if not chosen or chosen.cost~=cost or b.id~=z.id or b.name~=z.name then return false end
    for _,effect in ipairs(chosen.effects) do
        local metric=effect.metric
        local value=b[metric]+effect.amount
        if metric~="knowledge" then value=clamp(value,0,1) end
        if math.abs(z[metric]-value)>1e-10 then return false end
    end
    return true
end
local famine_fields={relief={reverence=true},conserve=insight_fields.conserve}
local function famine_outcome(t,v,action_key)
    local fields=famine_fields[action_key]
    if not fields or type(t)~="table" or type(v)~="table" or not present(v.id)
        or not present(t.id) or t.society_id~=v.id or not int(t.region_id) or t.region_id==0
        or not finite(t.population) or t.population<=0 or not finite(t.food) or t.food<0 then return end
    local record={id=v.id}
    for metric in pairs(fields) do
        if not probability(v[metric]) then return end
        record[metric]=v[metric]
    end
    return {id=t.id,region_id=t.region_id,society_id=t.society_id,population=t.population,food=t.food},record
end
local function famine_step(action_key,b,z,cost)
    local chosen=choice("famine",action_key)
    local t,w=b.settlement,z.settlement
    if not chosen or chosen.cost~=cost or t.id~=w.id or t.region_id~=w.region_id
        or t.society_id~=w.society_id or t.population~=w.population then return false end
    local food=t.food
    for _,effect in ipairs(chosen.effects) do
        local metric=effect.metric
        if metric=="food" then
            food=relief_stock(t.population,t.food,effect.amount)
        elseif math.abs(z.society[metric]-clamp(b.society[metric]+effect.amount,0,1))>1e-10 then
            return false
        end
    end
    return math.abs(w.food-food)<=1e-10
end
function M.creator_outcome_snapshot(world,event,action_key)
    local echo=world.creator.influence
    if not finite(echo) then return end
    if event.kind=="war" and (action_key=="mediate" or action_key=="shelter") then
        local r=relation(world,event.relation_key)
        if not r then return end
        local function read_society(id)
            local s=society(world,id)
            return s and society_outcome({id=s.id,stability=s.stability,cooperation=s.culture.cooperation})
        end
        local a,b=read_society(r.a_id),read_society(r.b_id)
        local binding=diplomacy_outcome({key=event.relation_key,treaty=r.treaty,tension=r.tension,attitude=r.attitude},a,b)
        if binding then return {echo=echo,relation=binding,societies={a,b}} end
    elseif event.kind=="recovery" and action_key=="restore" then
        local land=terrain_outcome(region(world,event.region_id))
        if land and land.id==event.region_id then return {echo=echo,region=land} end
    elseif event.kind=="famine" and famine_fields[action_key] then
        local t,v=town(world,event.settlement_id),society(world,event.society_id)
        if not (t and v and t.region_id==event.region_id and type(v.culture)=="table") then return end
        local native={id=v.id}
        for metric in pairs(famine_fields[action_key]) do
            local value=v.culture[metric]
            if value==nil then value=0 end -- same default as the applied effect
            native[metric]=value
        end
        local site,measured=famine_outcome({id=t.id,region_id=t.region_id,society_id=t.civilization_id,
            population=t.population,food=t.food},native,action_key)
        if site then return {echo=echo,settlement=site,society=measured} end
    elseif event.kind=="insight" and insight_fields[action_key] then
        local v=society(world,event.society_id)
        if not (v and type(v.culture)=="table") then return end
        local display=present(v.name) and SpeciesNames.society(world,v)
        -- The name seen in the live offer, not the legacy ecological role.
        -- If the display falls back to the original label, retain only the ID.
        local snapshot={id=v.id,name=display~=v.name and display or nil}
        for metric in pairs(insight_fields[action_key]) do
            local value
            if metric=="knowledge" then value=v.knowledge else value=v.culture[metric] end
            -- Newly founded societies do not have a reverence field until
            -- the first use. Both existing effects read unset metrics as 0.
            -- Bad non-numeric data still fails the typed reader below.
            if value==nil then value=0 end
            snapshot[metric]=value
        end
        local data=insight_outcome(snapshot,action_key)
        if data then return {echo=echo,society=data} end
    end
end

local function committed_facts(kind,action_key,t)
    if type(t)~="table" or not finite(t.echo) or t.echo<0 or t.echo>100 then return end
    if kind=="war" and (action_key=="mediate" or action_key=="shelter") and type(t.societies)=="table" then
        local a,b=society_outcome(t.societies[1]),society_outcome(t.societies[2])
        local link=diplomacy_outcome(t.relation,a,b)
        if link then return {echo=t.echo,relation=link,societies={a,b}} end
    elseif kind=="recovery" and action_key=="restore" then
        local r=terrain_outcome(t.region)
        if r then return {echo=t.echo,region=r} end
    elseif kind=="famine" then
        local site,v=famine_outcome(t.settlement,t.society,action_key)
        if site then return {echo=t.echo,settlement=site,society=v} end
    elseif kind=="insight" then
        local v=insight_outcome(t.society,action_key)
        if v then return {echo=t.echo,society=v} end
    end
end

function M.creator_outcome(event_id,year,kind,action_key,cost,before,after)
    local rule=by_kind[kind]
    if not rule or not int(event_id) or event_id<1 or not int(year) or not finite(cost) or cost<=0 then return end
    local b,z=committed_facts(kind,action_key,before),committed_facts(kind,action_key,after)
    if not b or not z or math.abs(b.echo-z.echo-cost)>1e-10 then return end
    local actors
    if kind=="war" then
        if b.relation.key~=z.relation.key or b.societies[1].id~=z.societies[1].id or b.societies[2].id~=z.societies[2].id then return end
        actors={actor("society",b.societies[1].id),actor("society",b.societies[2].id)}
    elseif kind=="famine" then
        if not famine_step(action_key,b,z,cost) then return end
        actors={actor("settlement",b.settlement.id,b.settlement.region_id),actor("society",b.society.id)}
    elseif kind=="insight" then
        if not insight_step(action_key,b.society,z.society,cost) then return end
        actors={actor("society",b.society.id)}
    else
        if b.region.id~=z.region.id then return end
        actors={actor("region",b.region.id,b.region.id)}
    end
    return {model=M.CREATOR_OUTCOME_MODEL,channel="creator",phase="initial",event_id=event_id,year=year,
        family=rule.family,rule_id=rule.id,kind=kind,action=action_key,actors=actors,
        costs={{resource="echo",amount=cost}},before=b,after=z}
end

function M.read_creator_outcome(log)
    local r=type(log)=="table" and log.kind=="chosen" and log.outcome
    if type(r)~="table" or r.model~=M.CREATOR_OUTCOME_MODEL or r.channel~="creator" or r.phase~="initial"
        or r.event_id~=log.event_id or r.year~=log.year then return end
    local x=M.creator_outcome(log.event_id,log.year,r.kind,r.action,log.cost,r.before,r.after)
    if not x or x.family~=r.family or x.rule_id~=r.rule_id then return end
    if r.kind=="famine" then
        local site=type(r.actors)=="table" and r.actors[1]
        local subject=type(r.actors)=="table" and r.actors[2]
        local paid=type(r.costs)=="table" and r.costs[1]
        if type(site)~="table" or site.kind~="settlement" or site.id~=x.actors[1].id
            or site.region_id~=log.region_id or site.region_id~=x.actors[1].region_id
            or type(subject)~="table" or subject.kind~="society" or subject.id~=log.society_id
            or subject.id~=x.actors[2].id or subject.region_id~=nil or r.actors[3]~=nil
            or type(paid)~="table" or paid.resource~="echo" or paid.amount~=log.cost or r.costs[2]~=nil then return end
    elseif r.kind=="insight" then
        local subject=type(r.actors)=="table" and r.actors[1]
        local paid=type(r.costs)=="table" and r.costs[1]
        if type(subject)~="table" or subject.kind~="society" or subject.id~=log.society_id
            or subject.id~=x.actors[1].id or subject.region_id~=nil or r.actors[2]~=nil
            or type(paid)~="table" or paid.resource~="echo" or paid.amount~=log.cost or r.costs[2]~=nil then return end
    end
    return x
end
return M
