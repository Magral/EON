-- Reader of confirmed facts. The book is optional and belongs to the world.
local Runtime=require "scripts.situation_runtime"
local M={}
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function append(list,item,limit)
    list[#list+1]=item
    if #list>limit then table.remove(list,1) end
end
local function find(list,id)
    for _,v in ipairs(list) do if v.id==id then return v end end
end

function M.attach(w,enabled,choose)
    local h=w.chronicle
    if enabled then
        h.book=h.book or {chapters={},choices={},sequence=0}
        h.book.active=true
    elseif enabled==false and h.book then h.book.active=false end
    if not h.book or not h.book.active then
        if enabled==false then Runtime.configure(w,"off") end
        return
    end
    local book=h.book
    local run=Runtime.configure(w,"active",function(out)
        local key=choose and choose(out)
        local pick=out.actions[1]
        for _,a in ipairs(out.actions) do if a.key==key then pick=a end end
        append(book.choices,{year=out.year,actor=out.fact.id,region=out.fact.region,
            key=key or "observe",selected=pick.kind,route=pick.region},24)
        return key
    end)
    -- A repeated transfer can still be the outcome of an explicit decision.
    run.retain=function(e)
        local d=book.choices[#book.choices]
        return d and d.year==e.year and d.actor==e.actor and d.selected==e.action
    end
    run.sequence,run.last_offer=book.sequence,book.last_offer
    run.founded=copy(book.founded or {})
    run.links=copy(book.links or {})
    run.recent=copy(book.recent or {})
    run.contacts=copy(book.contacts)
    return run
end

local function portrait(w,e)
    local v=find(w.civilization.societies,e.after.society or e.before.society)
    local species=find(w.planet.biosphere.species,v and v.species_id or e.actor)
    if species then
        local p={id=species.id,name=species.name,role=species.role,lineage_id=species.lineage_id,
            mutation_count=species.mutation_count,traits={},habitats={ocean=species.habitats.ocean}}
        for _,k in ipairs{"thermal_optimum","defense","attack","senses","mobility","resilience"} do
            p.traits[k]=species.traits[k]
        end
        return p,v and v.technology and v.technology.era or 0
    end
end

local function chapter(w,e)
    local r=w.planet.map.regions[e.region]
    local c={id=e.id,actor=e.actor,year=e.year,region=e.region,action=e.action,
        previous=e.previous,enabled_by=e.enabled_by,other=e.other,other_region=e.other_region,
        via=e.via,moved=e.moved,delivered=e.delivered,amount=e.amount,reason=e.reason,result=e.result,
        before=copy(e.before),after=copy(e.after),cost=e.cost,
        land={id=r.id,biome=r.biome,elevation=r.elevation,pollution=r.pollution,
              biomass=r.biomass,moisture=r.moisture,climate_mean_moisture=r.climate_mean_moisture,
              light=math.floor((w.planet.climate.insolation or .8)*12+.5)}}
    c.species,c.era=portrait(w,e)
    return c
end

local function collect(w,book,e)
    local last
    for i=#book.chapters,1,-1 do
        local c=book.chapters[i]
        if c.actor==e.actor then last=c break end
    end
    local choice=book.choices[#book.choices]
    local decided=choice and choice.year==e.year and choice.actor==e.actor and
        choice.selected==e.action and not choice.outcome
    if decided then choice.outcome=e.id end
    if not decided and last and last.action==e.action and last.other==e.other and
        last.region==e.region and last.result==e.result and last.via==e.via then
        last.repeated=(last.repeated or 0)+1
        last.through=e.year
        return
    end
    if e.action=="decline" or e.action=="shortfall" or e.action=="close_passage"
        or e.action=="habitat_change" and e.result=="below_threshold" then book.warning=e.year end
    if e.action=="migration" and last and e.year-last.year<20 then return end
    if e.action=="treaty_change" and e.result=="neutral" then return end
    local c=chapter(w,e)
    if e.via then
        -- Confirm the transit settlement by identity, not just reuse of its sector.
        for _,s in ipairs(w.civilization.settlements) do
            if s.region_id==e.via and s.population>0 then
                for _,p in ipairs(book.chapters) do
                    if p.action=="settlement" and p.actor==s.id and p.region==e.via then c.transit=p.id end
                end
            end
        end
    end
    c.prior=last and last.id
    if decided then c.decision=choice.key end
    append(book.chapters,c,96)
end

function M.collect(w,run)
    local book=w.chronicle.book
    for _,e in ipairs(run.events) do
        if e.id>book.sequence then collect(w,book,e) end
    end
    -- Only retain the kernel's live window across repeated reloads.
    for _,index in ipairs{run.links,run.recent} do
        for k,r in pairs(index) do if r.id<=run.sequence-256 then index[k]=nil end end
    end
    book.sequence,book.last_offer=run.sequence,run.last_offer
    book.founded,book.links,book.recent,book.contacts=run.founded,run.links,run.recent,run.contacts
end

local function number(n)
    return (string.format("%.3f",n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function people(n)
    local a,b=n%10,n%100
    return n..(a==1 and b~=11 and " житель" or
        a>=2 and a<=4 and (b<12 or b>14) and " жителя" or " жителей")
end
local function direction(c)
    return "Из сектора "..c.region.." в сектор "..c.other_region
end
local function delivery(c)
    if c.action=="detour" then
        return "Путь через сектор "..c.via,
            "Соседи из сектора "..c.other_region.." отправили "..number(c.cost).." ед. пищи. Через сектор "..c.via..
            " дошло "..number(c.delivered)..". В секторе "..c.region.." запас вырос с "..number(c.before.food).." до "..number(c.after.food).."."
    end
    local title=c.action=="exchange" and "Пища в обмен на материалы" or "Поставка из сектора "..c.other_region
    if c.enabled_by then title="Обратный путь" end
    local body="Из сектора "..c.other_region.." в сектор "..c.region.." поступило "..number(c.delivered).." ед. пищи."
    if c.action=="exchange" then body=body.." За них отдали 0,1 ед. материалов." end
    return title,body..(c.after.low and " Запас всё ещё мал." or " Запас вышел из зоны нехватки.")
end

local function scene(c)
    local a,b,z=c.action,c.before,c.after
    if c.delivered then return delivery(c) end
    if a=="settlement" then
        return "Первые запасы","В секторе "..c.region.." возникло поселение. Здесь живут "..people(math.floor(z.population))..
            ". В общем запасе "..(z.low and "всего " or "")..number(z.food).." ед. пищи."
    elseif a=="growth" then
        return "Поселение растёт","В секторе "..c.region.." теперь "..people(math.ceil(z.population))..
            ". В запасе осталось "..number(z.food).." ед. пищи."
    elseif a=="shortfall" then
        return "Пища на исходе","В секторе "..c.region.." удалось покрыть лишь "..math.floor(z.security*100)..
            "% потребности в пище. В поселении осталось около "..math.ceil(z.population).." жителей."
    elseif a=="resettle" then
        return "Новый дом в секторе "..c.other_region,direction(c).." переселились "..people(c.moved)..
            ". Они основали поселение. На прежнем месте осталось около "..math.ceil(z.population).." жителей."
    elseif a=="receive" then
        return "Приём в секторе "..c.other_region,"В секторе "..c.region.." еды не хватило. Соседи из сектора "..
            c.other_region.." приняли переселенцев. На новое место перебрались "..people(c.moved).."."
    elseif a=="migration" then
        return "За пределы сектора "..c.region,"Часть популяции переместилась из сектора "..c.region.." в сектор "..c.other..
            ". За сезон её численность на прежнем участке изменилась с "..number(b.source).." до "..number(z.source).."."
    elseif a=="habitat_change" then
        if b.biome~=z.biome then
            local biomes=require("scripts.eon").Biomes
            return "Смена биома","Сектор "..c.region..". Прежний биом — "..biomes[b.biome].name..
                ". Теперь здесь другой биом — "..biomes[z.biome].name.."."
        end
        return "Перемены в среде","В секторе "..c.region.." биомасса продуцентов изменилась с "..number(b.producers).." до "..number(z.producers).."."
    elseif a=="recovery" then
        return "Еды снова хватает","В секторе "..c.region.." за год удалось полностью покрыть потребность в пище."
    elseif a=="decline" or a=="abandoned" then
        return a=="decline" and "Поселение редеет" or "Последний год поселения",
            "В секторе "..c.region.." численность сократилась с "..math.ceil(b.population).." до "..math.ceil(z.population).."."
    elseif a=="isolation" then
        return "Без поддержки","В секторе "..c.region.." не хватает еды. В этом году не нашлось ни поставщика, ни доступного места для переселения."
    elseif a=="collapse" then
        return "Распад общества","Общество потеряло всё население. В его владения входил сектор "..c.region.."."
    elseif a=="fragmentation" then
        return "Разделение","В секторе "..c.region.." часть прежнего общества образовала самостоятельное сообщество."
    elseif a=="negotiate" then
        return "Проход снова открыт","На переговоры с сектором "..c.other_region.." ушло "..number(c.cost).." ед. материалов. Поставка пока не подтверждена."
    end
    local status=({war="началась война",peace="заключён мир",alliance="заключён союз",trade="началась торговля"})[c.result]
    return "Соседи на границе","Между секторами "..c.region.." и "..c.other_region.." "..
        (a=="open_passage" and "открылся проход" or a=="close_passage" and "закрылся проход" or status or "изменились отношения").."."
end

function M.read(book,c)
    local title,body=scene(c)
    local prior=find(book.chapters,c.enabled_by) or find(book.chapters,c.previous) or find(book.chapters,c.prior)
    local link
    local transit=find(book.chapters,c.transit)
    if transit then
        link="В "..transit.year.." году в секторе "..transit.region.." появилось поселение. Теперь через него проходит поставка."
    end
    if c.action=="growth" and prior and prior.delivered then
        body="Когда в "..prior.year.." году из сектора "..prior.other_region.." пришла пища, здесь было около "..
            math.ceil(prior.after.population).." жителей. Теперь их "..math.ceil(c.after.population)..". Запас пищи — "..number(c.after.food).." ед."
    end
    if c.delivered and c.enabled_by and prior and prior.other==c.other and prior.actor==c.actor then
        body="В секторе "..c.other_region.." появился излишек пищи. В родное поселение переселенцев отправили "..
            number(c.delivered).." ед."..(c.after.low and " Даже с этой помощью запас остаётся мал." or " Запас пополнен.")
    end
    if c.action=="receive" then
        for _,past in ipairs(book.chapters) do
            if past.action=="resettle" and past.other==c.other and past.actor==c.actor and past.id<c.id then prior=past end
        end
    end
    if prior and not link then
        if prior.action=="resettle" and prior.other_region==c.other_region then
            link="Год "..prior.year..". Выходцы из сектора "..prior.region.." основали поселение в секторе "..prior.other_region.."."
        else
            link="Ранее в этой истории · "..prior.year.." · "..scene(prior)
        end
        if prior.repeated and prior.through<=c.year then link=link.." Повторы до "..prior.through.." г." end
    end
    return title,body,link
end

-- Keep separate settlement and species threads. An outpost can anchor its own branch.
function M.threads(book)
    local lines,by_actor={},{}
    for _,c in ipairs(book.chapters) do
        local line=by_actor[c.actor]
        if not line then
            line={actor=c.actor,region=c.region,pages={}}
            by_actor[c.actor]=line
            lines[#lines+1]=line
        end
        local p=line.pages
        if c.enabled_by and find(book.chapters,c.enabled_by) then
            local origin=find(book.chapters,c.enabled_by)
            local arrival
            for _,e in ipairs(p) do
                if e.action=="receive" and e.other==origin.other then arrival=e end
            end
            if arrival then
                local start=find(book.chapters,origin.previous)
                p=start and {start,origin,arrival} or {origin,arrival}
                line.pages=p
            end
        end
        append(p,c,4)
        line.last=c.id
        line.species=c.action=="migration"
    end
    table.sort(lines,function(a,b)
        if a.species~=b.species then return not a.species end
        if #a.pages~=#b.pages then return #a.pages>#b.pages end
        return a.last>b.last
    end)
    return lines
end
return M
