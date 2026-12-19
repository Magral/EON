-- Reader of confirmed facts. The book is optional and belongs to the world.
local Runtime=require "scripts.situation_runtime"
local Refuge=require "scripts.story_refuge_evidence"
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
    if e.action=="resettle" and e.moved and e.moved>0 and e.destination
        and e.destination.id==e.other and e.destination.region==e.other_region then
        local target=w.planet.map.regions[e.other_region]
        if target then
            c.arrival={id=e.destination.id,region=e.destination.region,biome=target.biome,
                food=e.destination.food}
        end
    end
    if e.route then c.route=copy(e.route) end
    if e.refuge_alternative then c.refuge_alternative=copy(e.refuge_alternative) end
    c.species,c.era=portrait(w,e)
    if e.action=="fragmentation" and e.after.society then
        local heir=find(w.civilization.societies,e.after.society)
        local old=heir and find(w.civilization.societies,heir.predecessor_id)
        if old and old.id==e.actor and old.name then
            c.continuity={id=old.id,name=old.name,holder=heir.id,predecessor=old.id}
        end
    end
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

local Editor=require "scripts.story_editor"
local Facts=require "scripts.story_facts"
local Planner=require "scripts.story_plan"
local Russian=require "scripts.story_ru"

-- Public entry point for observations from any source. No save or RNG access.
local function name_fact(fact,seed)
    if seed==nil or not fact then return fact end
    local display={}
    for k,v in pairs(fact) do display[k]=v end
    display.name_seed=seed
    return display
end

function M.describe(fact,known,seed)
    return Russian.render(Planner.build(name_fact(fact,seed),known))
end

function M.scene(book,c,seed,curated_pages)
    if c.observation then
        local known={}
        for i,past in ipairs(c.known or {}) do known[i]=name_fact(past,seed) end
        return Planner.build(name_fact(c.observation,seed),known)
    end
    local fact=name_fact(Facts.from_chapter(c),seed)
    local selected=fact.daily and Editor.select(book)
    local known,daily_history={},{}
    for _,chapter in ipairs(book.chapters) do
        if chapter.id==c.id then break end
        if chapter.id<c.id then
            local earlier=name_fact(Facts.from_chapter(chapter),seed)
            known[#known+1]=earlier
            if selected and selected[chapter] and earlier.daily then
                daily_history[#daily_history+1]=earlier
            end
        end
    end
    if fact.continuity and fact.continuity.predecessor then
        -- A previous chapter whose confirmed society is the predecessor can
        -- anchor this transition. Do not equate settlements with families.
        for _,previous in ipairs(known) do
            local holder=(previous.after or {}).society or (previous.before or {}).society
            if not previous.continuity and holder==fact.continuity.predecessor then
                previous.continuity={id=holder,holder=holder,name=fact.continuity.name}
            end
        end
    end
    local plan=Planner.build(fact,known,daily_history)
    plan.refuge_alternative=Refuge.select(c,fact.refuge_alternative,curated_pages)
    return plan
end

-- Explicit diagnostic switch. Read the same plan that produced the displayed text.
function M.read(book,c,diagnose,seed,curated_pages,site_specific)
    local plan=M.scene(book,c,seed,curated_pages)
    plan.site_specific=site_specific==true
    if diagnose then diagnose(plan.trace,plan.fact,plan) end
    return Russian.render(plan)
end

-- Keep measurements and coordinates separate from both paragraphs.
local function decimal(n)
    return (string.format("%.3f",n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
function M.card(c)
    if c.observation then return c.measurements or "" end
    local b,z=c.before,c.after
    local items={}
    local function add(label) items[#items+1]=label end
    if c.delivered then
        local route=c.other_region..(c.via and " → "..c.via or "").." → "..c.region
        add("Путь "..route)
        if c.via then add("Отправлено "..decimal(c.cost)) end
        add("Получено "..decimal(c.delivered).." ед. пищи")
    elseif c.moved then
        add("Переезд "..c.region.." → "..c.other_region)
        add("Переселились "..c.moved)
        if c.cost then add("Материалы "..decimal(c.cost)) end
    elseif c.action=="migration" then
        add("Путь "..c.region.." → "..c.other)
        add("Миграция "..decimal(c.amount))
    elseif c.other_region then
        add("Соседи "..c.region.." и "..c.other_region)
        if c.cost then add("Материалы "..decimal(c.cost)) end
    end
    if z.hunger then add("Питание "..math.floor(z.security*100).."%") end
    if z.food and not c.delivered then add("Запас "..decimal(z.food).." ед. пищи") end
    if z.producers then add("Биомасса "..decimal(b.producers).." → "..decimal(z.producers)) end
    return table.concat(items,"    ·    ")
end

-- Keep separate settlement and species threads. An outpost can anchor its own branch.
function M.threads(book,selected)
    local function visible(c) return c and (not selected or selected[c]) end
    local source=book.chapters
    if selected then
        source={}
        for _,c in ipairs(book.chapters) do if visible(c) then source[#source+1]=c end end
    end
    local lines,by_actor={},{}
    for _,c in ipairs(source) do
        local line=by_actor[c.actor]
        if not line then
            line={actor=c.actor,region=c.region,pages={}}
            by_actor[c.actor]=line
            lines[#lines+1]=line
        end
        local p=line.pages
        if selected and c.action=="settlement" and not line.founding then line.founding=c end
        if c.enabled_by and find(book.chapters,c.enabled_by) then
            local origin=find(book.chapters,c.enabled_by)
            local arrival
            for _,e in ipairs(p) do
                if e.action=="receive" and e.other==origin.other then arrival=e end
            end
            if arrival and visible(origin) then
                local start=find(book.chapters,origin.previous)
                if not visible(start) then start=nil end
                -- If consumption recovered before the return shipment, show that
                -- turn instead of retelling the opening shortage twice. The
                -- resettlement and recovery pages still recall it from the book.
                local turn=p[#p]
                if start and start.action=="shortfall" and start.actor==c.actor
                    and start.region==c.region and start.year==origin.year
                    and c.delivered and c.delivered>0 and origin.action=="resettle"
                    and origin.actor==c.actor and origin.other and origin.other==c.other
                    and origin.region==c.region and arrival.region==c.region
                    and turn.id==c.previous and turn.action=="recovery"
                    and turn.actor==c.actor and turn.region==c.region
                    and turn.before.hunger and turn.after.hunger==false and c.before.hunger==false
                    and origin.id<arrival.id and arrival.id<turn.id and turn.id<c.id
                    and origin.year<=arrival.year and arrival.year<=turn.year and turn.year<c.year then
                    p={origin,arrival,turn}
                else
                    p=start and {start,origin,arrival} or {origin,arrival}
                end
                line.pages=p
            end
        end
        append(p,c,4)
        line.last=c.id
        line.species=c.action=="migration"
    end
    for _,line in ipairs(lines) do
        if line.founding and line.pages[1]~=line.founding then
            table.insert(line.pages,1,line.founding)
        end
        line.founding=nil
    end
    table.sort(lines,function(a,b)
        if a.species~=b.species then return not a.species end
        if #a.pages~=#b.pages then return #a.pages>#b.pages end
        return a.last>b.last
    end)
    return lines
end
return M
