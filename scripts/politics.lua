-- Planetary institutions, diplomacy, trade and conflicts. Deterministic Lua 5.1.
local Projects=require "scripts.strategic_projects"
local Passages=require "scripts.passage_contracts"
local M = {}
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function positive(x) return math.max(0,tonumber(x) or 0) end
local function active(v) return v and not v.extinct and positive(v.population)>0 end
local function key(a,b) if a<b then return a.."|"..b end return b.."|"..a end
local function society(c,id)
    for _,v in ipairs(c.societies) do if v.id==id then return v end end
end
local function adjacent(map,a,b)
    local region=map.regions[a]
    if not region then return false end
    for _,n in ipairs(region.neighbors or {}) do if n==b then return true end end
    return false
end
local function log(p,year,kind,a,b,detail,agreement)
    p.events[#p.events+1]={year=year,kind=kind,a_id=a and a.id or "",b_id=b and b.id or "",detail=detail or "",
        agreement=agreement}
    if #p.events>128 then table.remove(p.events,1) end
end
local function pair_relation(p,a,b)
    return p.relations[key(a.id,b.id)]
end
local function ordered_relations(p)
    local keys={}
    for k in pairs(p.relations) do keys[#keys+1]=k end
    table.sort(keys)
    local out={}
    for _,k in ipairs(keys) do out[#out+1]=p.relations[k] end
    return out
end
local function set_government(world,v,year)
    local count=0
    for _,s in ipairs(world.civilization.settlements) do
        if s.civilization_id==v.id and s.population>0 then count=count+1 end
    end
    local government
    if v.tech_level>=4 and count>=3 then
        government=(v.culture.cooperation or .5)>=.58 and "Городская республика" or "Наследственная монархия"
    elseif v.tech_level>=3 and count>=2 then government="Город-государство"
    elseif v.tech_level>=2 then government="Совет старейшин"
    else government="Племенной совет" end
    if v.government~=government then
        local previous=v.government or "Без институтов"
        v.government=government
        log(world.civilization.politics,year,"government",v,nil,previous.." → "..government)
    end
    v.legitimacy=clamp((v.legitimacy or .55)+.012*((v.stability or .5)-.5)-.006*(v.unrest or 0),0,1)
    v.unrest=clamp((v.unrest or .12)+.012*(.5-(v.stability or .5))-.006*(v.culture.cooperation or .5),0,1)
    v.tax_rate=government=="Городская республика" and .055 or (government=="Наследственная монархия" and .09 or .04)
    v.treasury=positive(v.treasury)+positive(v.population)*v.tax_rate*.002
end
-- The route's legacy from/to follows food stock, not the materials debit.
-- Capture each actual transfer at the ledger, before the next pair can trade.
local function transfer(from,to,key,amount)
    local debit,credit=from[key],to[key]
    from[key]=debit-amount
    to[key]=credit+amount
    return {from=from.id,to=to.id,from_region=from.region_id,to_region=to.region_id,
        from_before=debit,from_after=from[key],to_before=credit,to_after=to[key]}
end
function M.record_trade(p,year,a,b,food_from,food_to,food,materials,rel,postings)
    local route={year=year,from=food_from.id,to=food_to.id,food=food,materials=materials,
        a_civilization_id=a.civilization_id,b_civilization_id=b.civilization_id,postings=postings}
    p.trade_routes[#p.trade_routes+1]=route
    if #p.trade_routes>128 then table.remove(p.trade_routes,1) end
    if rel then
        rel.trade_volume=(rel.trade_volume or 0)+food+materials
        rel.last_trade_year=year
        rel.attitude=clamp((rel.attitude or 0)+.012, -1,1)
    end
    return route
end
local function trade(world,p,year,managed,selected_food_route)
    local c,map=world.civilization,world.planet.map
    local settlements=c.settlements
    for i=1,#settlements do
        local a=settlements[i]
        if a.population>0 and not a.k2_local then
            for j=i+1,#settlements do
                local b=settlements[j]
                if b.population>0 and not b.k2_local and a.region_id~=b.region_id and adjacent(map,a.region_id,b.region_id) then
                    local same=a.civilization_id==b.civilization_id
                    local va,vb=society(c,a.civilization_id),society(c,b.civilization_id)
                    local rel=not same and va and vb and pair_relation(p,va,vb) or nil
                    local allowed=same or (rel and rel.treaty~="war" and (rel.attitude or 0)>-.55)
                    if allowed and (not managed or managed(world,a,b,year)) then
                        local food_from,food_to,food= nil,nil,0
                        local postings
                        if a.food>b.food then food_from,food_to=a,b else food_from,food_to=b,a end
                        local already_delivered=selected_food_route and food_from.id==selected_food_route.from
                            and food_to.id==selected_food_route.to
                        if not managed and not already_delivered and food_from.food>1.25 and food_to.food<.65 then
                            food=math.min(.35,food_from.food-1.25,1-food_to.food)
                            postings={food=transfer(food_from,food_to,"food",food)}
                        end
                        local material_from,material_to,materials=nil,nil,0
                        if a.materials>b.materials then material_from,material_to=a,b else material_from,material_to=b,a end
                        if material_from.materials>1.8 and material_to.materials<.4 then
                            materials=math.min(.20,material_from.materials-1.8,.6-material_to.materials)
                            postings=postings or {}
                            postings.materials=transfer(material_from,material_to,"materials",materials)
                        end
                        if food+materials>0 then
                            M.record_trade(p,year,a,b,food_from,food_to,food,materials,rel,postings)
                        end
                    end
                end
            end
        end
    end
end
local function border_contacts(world,a,b)
    local count=0
    for _,x in ipairs(world.civilization.settlements) do
        if x.civilization_id==a.id and x.population>0 then
            for _,y in ipairs(world.civilization.settlements) do
                if y.civilization_id==b.id and y.population>0 and adjacent(world.planet.map,x.region_id,y.region_id) then
                    count=count+1
                end
            end
        end
    end
    return count
end
local function conflict(world,p,rel,a,b,year,contacts)
    if rel.treaty=="war" then
        rel.war_years=(rel.war_years or 0)+1
        rel.tension=clamp((rel.tension or 0)-.08,0,1)
        for _,s in ipairs(world.civilization.settlements) do
            if s.population>0 and (s.civilization_id==a.id or s.civilization_id==b.id) then
                local loss=s.population*.003
                s.population=math.max(0,s.population-loss)
                s.food=positive(s.food)*.98
            end
        end
        a.stability=clamp((a.stability or .5)-.018,0,1)
        b.stability=clamp((b.stability or .5)-.018,0,1)
        if rel.war_years>=5 and rel.tension<=.30 then
            rel.treaty="peace"
            log(p,year,"peace",a,b,"истощение и прекращение войны")
        end
    elseif contacts>0 and rel.tension>=.90 and a.tech_level>=2 and b.tech_level>=2 and rel.treaty~="alliance" then
        rel.treaty="war"
        rel.war_years=0
        log(p,year,"war",a,b,"пограничное противостояние")
    end
end
function M.initialize(world)
    local c=world.civilization
    c.politics=c.politics or {}
    local p=c.politics
    p.relations=p.relations or {}
    p.trade_routes=p.trade_routes or {}
    p.events=p.events or {}
    p.last_year=tonumber(p.last_year) or tonumber(c.last_year) or 0
    for _,v in ipairs(c.societies) do
        v.government=v.government or "Племенной совет"
        v.legitimacy=clamp(v.legitimacy or .55,0,1)
        v.unrest=clamp(v.unrest or .12,0,1)
        v.treasury=positive(v.treasury)
        v.tax_rate=clamp(v.tax_rate or .04,0,.2)
    end
    for i=1,#c.societies do
        for j=i+1,#c.societies do
            local a,b=c.societies[i],c.societies[j]
            local k=key(a.id,b.id)
            if not p.relations[k] then
                p.relations[k]={a_id=a.id,b_id=b.id,attitude=0,tension=.08,treaty="neutral",
                    trade_volume=0,trust_years=0,war_years=0}
            end
        end
    end
    return p
end
function M.step(world,year,situations)
    local c=world.civilization
    local p=M.initialize(world)
    if year<=p.last_year then return false end
    p.last_year=year
    for _,v in ipairs(c.societies) do if active(v) then set_government(world,v,year) end end
    local relations=ordered_relations(p)
    for _,rel in ipairs(relations) do rel.trade_volume=0 end
    local managed,selected_food_route
    if situations then managed,selected_food_route=situations.before_trade(world,year) end
    trade(world,p,year,managed,selected_food_route)
    if situations then situations.after_trade(world,p,year) end
    Passages.procure(world,year,function(from,to,amount,rel,permit)
        local posting=transfer(from,to,"materials",amount)
        local route=M.record_trade(p,year,from,to,from,to,0,amount,rel,{materials=posting})
        route.passage_id=permit
        return posting
    end)
    for _,rel in ipairs(relations) do
        local a,b=society(c,rel.a_id),society(c,rel.b_id)
        if a and b and active(a) and active(b) then
            local contacts=border_contacts(world,a,b)
            local similarity=1-math.abs((a.culture.cooperation or .5)-(b.culture.cooperation or .5))
            rel.attitude=clamp((rel.attitude or 0)+.002*(similarity-.5)-.001*(rel.tension or 0),-1,1)
            rel.tension=clamp((rel.tension or 0)+contacts*.002+.001*(1-math.min(a.stability or .5,b.stability or .5))-
                math.max(0,rel.attitude)*.001,0,1)
            -- Coordination only counts a native directed delivery that really ran this year.
            Projects.partnership(world,rel,year)
            if rel.treaty~="war" and rel.treaty~="alliance" then
                if rel.attitude>=.65 and (rel.trade_volume or 0)>=.2 then
                    local prior_trust=rel.trust_years or 0
                    rel.trust_years=prior_trust+1
                    if rel.trust_years>=5 then
                        local before={treaty=rel.treaty,trust_years=prior_trust,attitude=rel.attitude,
                            tension=rel.tension,trade_volume=rel.trade_volume}
                        rel.treaty="alliance"
                        local after={treaty=rel.treaty,trust_years=rel.trust_years,attitude=rel.attitude,
                            tension=rel.tension,trade_volume=rel.trade_volume}
                        log(p,year,"alliance",a,b,"устойчивое сотрудничество",{before=before,after=after})
                    else rel.treaty="trade" end
                elseif rel.attitude<-.35 then rel.treaty="neutral" end
            end
            conflict(world,p,rel,a,b,year,contacts)
        end
    end
    c.population=positive(c.legacy_population)
    for _,v in ipairs(c.societies) do
        v.population=0
        for _,s in ipairs(c.settlements) do
            if s.civilization_id==v.id and s.population>0 then v.population=v.population+s.population end
        end
        c.population=c.population+v.population
        if v.population<=0 then v.extinct=true end
    end
    return true
end
function M.relation(world,a_id,b_id)
    local c=world.civilization
    local a,b=society(c,a_id),society(c,b_id)
    if not a or not b then return nil end
    return c.politics and c.politics.relations[key(a_id,b_id)] or nil
end
function M.summary(world,society_id)
    local c=world.civilization
    local v=society(c,society_id)
    if not v then return nil end
    local relations={}
    for _,r in ipairs(ordered_relations(c.politics)) do
        if r.a_id==society_id or r.b_id==society_id then relations[#relations+1]=r end
    end
    table.sort(relations,function(a,b) if a.a_id==b.a_id then return a.b_id<b.b_id end return a.a_id<b.a_id end)
    return {government=v.government,legitimacy=v.legitimacy,unrest=v.unrest,treasury=v.treasury,
        tax_rate=v.tax_rate,relations=relations}
end
return M
