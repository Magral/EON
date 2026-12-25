local inspect=...
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local R=require "scripts.situation_rule_catalog"
local Map=require "pixel.observations"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function stamp(w) return E.Save.boundary_stamp(w) end
local function persist() return true end
local files={}
if not sys or not sys.get_save_file then
    sys={get_save_file=function(_,name)return name end,
        save=function(file,data) files[file]=copy(data);return true end,
        load=function(file)return copy(files[file] or {})end}
end
local function round_trip(w,slot)
    assert(E.Save.save(w,slot))
    local loaded=assert(E.Save.load(slot))
    assert(stamp(loaded)==stamp(w))
    return loaded
end
local function seek(w,year)
    for _=1,140 do
        if w.meta.year>=year and not w.creator.pending then
            local r=T.status(w)
            if not r or r.phase~="seeking" then return w end
        end
        local r=T.status(w)
        if not r or r.phase~="seeking" then
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
            elseif r and r.phase=="choice" and r.choice_kind=="community" then
                w=assert(T.resolve_community(w,r.choice_id,"delegate",persist))
            end
            r=assert(T.start(w))
        end
        if r.phase=="seeking" then w=assert(T.advance_detached(w,persist)) end
    end
    error("ordinary turn did not reach requested stop")
end
local function generate(year,seed)
    local w=assert(W.new_standard(seed or 87867631,true,true))
    while w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    return w
end
local function find(list,key,value)
    for _,row in ipairs(list) do if row[key]==value then return row end end
end
local w=generate(488)
assert(#T.passage_offers(w,60)==0 and #T.passage_actions(w,60)==0)
local offer=assert(find(T.strategic_offers(w,60),"family","partnership"))
assert(offer.destination==59)
w=seek(assert(T.support_project(w,offer,persist)),492)
assert(w.meta.year==492)
local base=assert(stamp(w))
local quoted=assert(E.Save.civic_quote_stamp(w))
if w.chronicle.local_nornik_cohort~=nil then assert(quoted~=base) end
local options=T.passage_offers(w,60)
local materials=assert(find(options,"kind","materials"))
local school=assert(find(options,"kind","schools"))
assert(school.field=="energy" and school.stamp==quoted and materials.stamp==quoted)
assert(not school.consent and not materials.consent and #T.passage_actions(w,60)==0)
local View=require "scripts.passage_project_view"
local guest=assert(E.Civilization.region(w,60))
local host=assert(E.Civilization.region(w,59))
assert(materials.work_possible and materials.current_amount>0 and school.work_possible)
do
    local Panel=require "scripts.strategic_project_panel"
    local UI=require "scripts.civilization_turn_ui"
    local Chronicle=require "scripts.chronicle_view"
    local function host(world)
        local s={world=world,world_index=1,selected_region=1,turn_clock=true,view="map",layer="biome",buttons={}}
        UI.restore(s)
        return s,Chronicle.links(world,s.history_event)
    end
    local function enter(s,r) s.view,s.selected_region,s.layer="map",r,"biome" end
    local function no_save() error("opening or closing the contract list is read-only") end
    local s,e=host(w)
    assert(e.id==372 and e.kind=="strategic_finished" and e.data.family=="partnership" and e.region_id==60)
    assert(not Panel.contract_target(s,copy(e))) -- identity, not a copied matching record
    local scope=assert(Panel.contract_target(s,e))
    assert(scope.region==60 and scope.destination==59 and scope.stamp==materials.stamp)
    s.world_index=2
    assert(not Panel.open_contract(s,e,enter))
    s.world_index=1
    assert(Panel.open_contract(s,e,enter) and s.view=="map" and s.selected_region==60 and not s.projects_sheet.quote)
    local gpio,math3=gui,vmath
    gui={set_size=function()end,set_line_break=function()end}
    vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
    local labels,buttons={},{}
    local function draw()
        Panel.draw(s,{width=960,height=540,margin=17,side_left=654,side_width=280},{
            colors={},box=function()return {}end,
            text=function(_,_,_,line) labels[line]=true;return {}end,
            button=function(_,_,_,_,_,_,action) buttons[action]=true end,
        })
    end
    draw()
    assert(labels["ДОГОВОРЫ   /   РЕГИОН 60"] and labels["Обучение: Энергетика"]
        and buttons.projects_close and not buttons.projects_confirm)
    local choices=s.projects_sheet.visible
    assert(#choices==2 and choices[1].quote.kind=="materials" and choices[2].quote.kind=="schools"
        and choices[1].quote.project==scope.project and choices[2].quote.project==scope.project)
    assert(Panel.action(s,"projects_pick_2",no_save) and s.projects_sheet.quote.kind=="schools")
    assert(Panel.action(s,"projects_list",no_save) and not s.projects_sheet.quote)
    assert(Panel.action(s,"projects_close",no_save) and not s.projects_sheet and s.history_event==e.id
        and s.view=="history" and UI.can_continue_chapter(s) and stamp(s.world)==base)
    gui,vmath=gpio,math3
    local blocked=copy(w)
    local _,soc=E.Civilization.region(blocked,60)
    soc.treasury=0; soc.science.energy_supply=0
    local b,be=host(blocked)
    assert(#T.passage_offers(blocked,60)==2 and not Panel.contract_target(b,be))
    s.history_event=e.id-1
    assert(not Panel.contract_target(s,e) and not Panel.open_contract(s,e,enter))
    print("CURRENT CONTRACT CHOICES",w.meta.seed,w.meta.year,e.id,scope.region,scope.destination,#choices,"read-only return")
end
local mv=View.describe(materials,"passage_sign",guest,host)
local sv=View.describe(school,"passage_sign",guest,host,"Энергетика")
assert(mv.aim:find("Сейчас можно заказать",1,true)
    and mv.note:find("только один договор",1,true)
    and sv.aim:find("назначить занятия",1,true)
    and sv.evidence:find("0,08",1,true) and sv.evidence:find("0,04",1,true))
local cold=copy(w)
local _,payer=E.Civilization.region(cold,60)
payer.treasury=0
local cold_before=stamp(cold)
local cash=assert(find(T.passage_offers(cold,60),"kind","materials"))
assert(cash.work_possible==false and cash.work_reason=="buyer_treasury" and not cash.current_amount)
assert(View.available("passage_sign",cash) and View.work_limit(cash):find("казне",1,true))
local cold_signed=assert(T.sign_passage(cold,cash,persist))
local use=assert(find(T.passage_actions(cold_signed,60),"command","use"))
assert(not use.available and use.work_reason==cash.work_reason and stamp(cold)==cold_before)
local record=assert(T.passage_journal(cold_signed)[1])
assert(not record.data.work_reason and not record.data.measure.work_reason)
for _,rights in pairs(cold_signed.civilization.politics.passage_contracts.active) do
    assert(rights.work_possible==nil and rights.work_reason==nil and rights.current_amount==nil)
end
local short=copy(w)
local town=assert(E.Civilization.region(short,59))
town.materials=.03
local short_offers=T.passage_offers(short,60)
assert(find(short_offers,"kind","materials").work_reason=="supplier_stock" and
    find(short_offers,"kind","schools").work_reason=="host_stock")
assert(stamp(w)==base)
-- The right can be signed today for later use. A school teaching an ordinary
-- subject is not a university, and a visiting society need not have either.
do
    assert(guest.science.institute==0 and host.science.institute==2)
    for _,reason in ipairs({"guest_energy_grid","host_energy_university"}) do
        local world=copy(w)
        local h,hv=E.Civilization.region(world,59)
        local g,gv=E.Civilization.region(world,60)
        local supply=gv.science.energy_supply
        if reason=="guest_energy_grid" then gv.science.energy_supply=0 else h.science.institute=1 end
        -- Control topic: an ordinary school may still host a field it knows.
        hv.science.discoveries.biology=491
        gv.science.discoveries.biology=nil
        local quotes=T.passage_offers(world,60)
        local quote=assert(find(quotes,"field","energy"))
        assert(find(quotes,"field","biology").work_possible and find(quotes,"kind","materials").work_possible)
        assert(not quote.work_possible and quote.work_reason==reason and View.available("passage_sign",quote))
        local why=View.work_limit(quote)
        assert(why and View.describe(quote,"passage_sign",g,h).aim==why)
        local signed=assert(T.sign_passage(world,quote,persist))
        local use=assert(find(T.passage_actions(signed,60),"command","use"))
        local before=stamp(signed)
        assert(not View.available("passage_act",use) and use.work_reason==reason)
        local no,err=T.act_on_passage(signed,use,function() error("unexpected save") end)
        assert(not no and err=="passage_unavailable" and stamp(signed)==before)
        assert(#T.passage_journal(signed)==1 and not T.passage_rights(signed)[1].planned)
        local sh=E.Civilization.region(signed,59)
        local sg,sv=E.Civilization.region(signed,60)
        assert(sh.materials==h.materials and sg.materials==g.materials)
        if reason=="guest_energy_grid" then sv.science.energy_supply=supply else sh.science.institute=2 end
        assert(find(T.passage_actions(signed,60),"command","use").available)
    end
end
local function passage_only_sites(world)
    -- Separate the actually permitted contract and the actual available use
    -- from ordinary paid projects, even if those exist at the same site.
    local local_state=copy(world)
    local_state.creator.influence=0
    local stamp=E.Save.boundary_stamp
    E.Save.boundary_stamp=function() error("locator attempted to hash its candidates") end
    local start=os.clock()
    local sites=T.available_plan_regions(local_state)
    local elapsed=(os.clock()-start)*1000
    E.Save.boundary_stamp=stamp
    return sites,elapsed
end
local loc,loc_cost=passage_only_sites(w)
assert(loc[60])
local no,why=T.sign_passage(w,materials,function()return false end)
assert(not no and why=="passage_save_failed" and stamp(w)==base)
local m,mo=assert(T.sign_passage(w,materials,persist))
local s,so=assert(T.sign_passage(w,school,persist))
assert(mo.kind=="passage_signed" and so.kind=="passage_signed")
assert(#T.passage_offers(m,60)==0 and #T.passage_offers(s,60)==0 and stamp(w)==base)
local right=assert(T.passage_rights(m)[1])
assert(right.mode=="materials" and right.from==59 and right.to==60 and not right.planned and #T.passage_rights(w)==0)
local ma=assert(find(T.passage_actions(m,60),"command","use"))
local sa=assert(find(T.passage_actions(s,60),"command","use"))
assert(ma.kind=="materials" and ma.available and ma.amount==materials.current_amount
    and sa.kind=="schools" and sa.available)
assert(sa.host_price>0 and not sa.amount and ma.price>0)
assert(m.meta.year==w.meta.year and s.meta.year==w.meta.year)
assert(m.creator.influence==w.creator.influence and s.creator.influence==w.creator.influence)
local cancel=assert(find(T.passage_actions(m,60),"command","close"))
local annulled,ended=assert(T.act_on_passage(m,cancel,persist))
assert(ended.data.measure.reason=="cancelled" and #T.passage_actions(annulled,60)==0 and #T.passage_rights(annulled)==0)
no,why=T.act_on_passage(annulled,ma,persist)
assert(not no and why=="stale_passage_quote")
local refused=copy(w)
local _,a=E.Civilization.region(refused,60);local _,b=E.Civilization.region(refused,59)
-- Controlled negative, not claimed as a naturally occurring refusal.
local rel=assert(E.Politics.relation(refused,a.id,b.id));rel.attitude=.1
local rq=assert(find(T.passage_offers(refused,60),"kind","materials"))
local r,denial=assert(T.sign_passage(refused,rq,persist))
assert(denial.kind=="passage_refused" and denial.data.measure.reason=="no_consent"
    and r.creator.influence==refused.creator.influence and #T.passage_actions(r,60)==0)
assert(not passage_only_sites(r)[60] and not passage_only_sites(annulled)[60],
    "no plans are advertised for refusal or cancellation alone")
local m_order=round_trip(assert(T.act_on_passage(m,ma,persist)),"material-contract")
local s_order=round_trip(assert(T.act_on_passage(s,sa,persist)),"academic-contract")
assert(passage_only_sites(m)[60] and not passage_only_sites(m_order)[60],
    "a usable contract is a plan but existing scheduled work is not")
assert(not T.running_project_regions(m)[60] and not T.running_project_regions(s)[60]
    and T.running_project_regions(m_order)[60] and T.running_project_regions(s_order)[60],
    "a signed right without an order remains a plan, not ongoing work")
print(("PROJECT LOCATOR late seed87867631 y492: permit/use present, refusal/close-only/planned absent; %.3f ms for one rebuild"):
    format(loc_cost))
local contested=copy(m_order)
local cr=assert(E.Politics.relation(contested,a.id,b.id))
cr.treaty="war" -- controlled invalidation; the game must not fulfil this order
contested=seek(contested,493)
local ended_by_war=assert(find(T.passage_journal(contested),"kind","passage_ended"))
assert(ended_by_war.data.measure.reason=="war" and not find(T.passage_journal(contested),"kind","passage_traded")
    and #T.passage_rights(contested)==0)
m=seek(m_order,493)
s=seek(s_order,493)
assert(m.meta.year==493 and s.meta.year==493)
assert(not T.running_project_regions(m)[60] and not T.running_project_regions(s)[60],
    "fulfilled orders leave the work locator")
local shipment=assert(find(T.passage_journal(m),"kind","passage_traded"))
local class=assert(find(T.passage_journal(s),"kind","passage_trained"))
assert(not find(T.passage_journal(s),"kind","passage_traded") and not find(T.passage_journal(m),"kind","passage_trained"))
local paid,trained=shipment.data.measure,class.data.measure
assert(paid.amount>0 and near(paid.posting.from_before-paid.posting.from_after,paid.amount))
assert(near(paid.posting.to_after-paid.posting.to_before,paid.amount)
    and paid.price==ma.price and paid.posting.from_region==59 and paid.posting.to_region==60)
local _,mv=E.Civilization.region(m,60)
local _,sv=E.Civilization.region(s,60)
assert(near(sv.science.progress.energy-mv.science.progress.energy,trained.work))
assert(near(sv.treasury-mv.treasury,paid.price))
assert(trained.guest_paid==sa.price and trained.host_paid==sa.host_price and trained.field=="energy")
local posting
for _,route in ipairs(m.civilization.politics.trade_routes) do
    if route.passage_id==shipment.data.id then posting=R.trade_postings(route)[1]
    end
end
assert(posting and posting.resource=="materials" and near(posting.amount,paid.amount))
local old=E.WorldGen.generate(87867631);local original=stamp(old)
assert(#T.passage_offers(old,60)==0 and #T.passage_actions(old,60)==0 and #T.passage_journal(old)==0)
local function projected(world,region)
    local before=assert(stamp(world))
    local towns,routes=Map.live(world)
    local rights=Map.unused_passages(world,region,towns)
    assert(stamp(world)==before)
    return rights,routes
end
local unsig,previous=projected(w,60)
local permits,current=projected(m_order,60)
assert(#unsig==0 and #previous==#current and #permits==1)
for i,p in ipairs(previous) do
    local q=current[i];assert(p.source==q.source and p.recipient==q.recipient
        and p.resource==q.resource and p.amount==q.amount and p.year==q.year)
end
assert(permits[1].source==right.source and permits[1].recipient==right.recipient
    and permits[1].from==59 and permits[1].to==60 and permits[1].planned==493)
assert(#projected(m_order,59)==1 and #projected(m_order,58)==0)
assert(assert(projected(s_order,60)[1]).mode=="schools")
local lost=copy(m_order)
for _,town in ipairs(lost.civilization.settlements) do
    if town.id==right.source then town.region_id=58 end
end
assert(#projected(lost,60)==0)
local no_evidence=copy(m_order)
no_evidence.civilization.politics.passage_contracts.journal={}
assert(#T.passage_rights(no_evidence)==1 and #projected(no_evidence,60)==0)
local expired=copy(m_order)
expired.meta.year=right.until_year
assert(#projected(expired,60)==0)
assert(#projected(annulled,60)==0 and #projected(contested,60)==0
    and #projected(r,60)==0 and #projected(old,60)==0)
local used,settled=projected(m,60)
assert(#T.passage_rights(m)==1 and #used==0)
assert(find(settled,"resource","materials") and #projected(s,60)==0)
print("GLOBE: unused signed permit only; current postings unchanged by signature/order; fulfilled, expired, disputed, or unconfirmed permit stays hidden")

assert(stamp(old)==original and old.civilization.politics.passage_contracts==nil)
print(("EON PASSAGE A/B %s, y492 r60↔r59: paid %.5f treasury, delivered %.5f materials vs %.5f energy research after two real costs"):
    format(base,paid.price,paid.amount,trained.work))
print("save/reload kept orders; cancel -> stale; war -> no cargo; no consent -> no permit; no clock/Echo change at signing; old worlds have no contract state")

-- The ordinary Chronicle reads completed contracts, not current balances,
-- and opens only the actual matching signature if it is still retained.
local Chronicle=require "scripts.chronicle_view"
local Sites=require "scripts.chronicle_passage_sites"
local function exact_sites(world,event,info,first,second)
    local pair=assert(Sites.read(world,event,info))
    assert(pair[1].region==world.planet.map.regions[first] and pair[2].region==world.planet.map.regions[second])
    return pair
end

for _,case in ipairs({{m,"passage_traded","Договор принёс материалы","0,3 ед. материалов","0,12 из казны"},
    {s,"passage_trained","Договор дал доступ к обучению","0,1426 очка исследований по энергетике","0,08 ед. материалов у гостей и 0,04 у хозяев"}}) do
    local world,kind,title,effect,cost=unpack(case)
    E.Chronicle.collect(world)
    local before=assert(stamp(world))
    local entries=world.chronicle.entries
    local event=assert(find(entries,"kind",kind))
    local signature=assert(find(entries,"kind","passage_signed"))
    local prose=assert(Chronicle.project_result(event,entries))
    local dangling=copy(event);dangling.related_id=9876543
    assert(not Chronicle.passage_links(dangling,prose))
    assert(Chronicle.passage_links(dangling,prose,nil,nil,true)==signature)
    assert(prose.title==title and prose.contract==signature and prose.body:find(effect,1,true)
        and prose.body:find(cost,1,true) and not prose.body:find("открыли технологию",1,true))
    local signed=assert(Chronicle.project_result(signature))
    assert(signed.body:find("работу ещё не назначили",1,true))
    local remembered=round_trip(world,kind.."-chronicle")
    local saved_entries=remembered.chronicle.entries
    local start=assert(find(saved_entries,"id",signature.id))
    local finish=assert(find(saved_entries,"id",event.id))
    local forward=assert(Chronicle.project_result(start,saved_entries))
    local source=assert(forward.support_project)
    assert(source.kind=="strategic_finished" and source.data.family=="partnership"
        and source.data.id==start.data.project and source.id<start.id and source.year==start.year)
    local completed=assert(Chronicle.project_result(source,saved_entries))
    local _,contract=Chronicle.passage_links(source,completed)
    local prior,worked=Chronicle.passage_links(start,forward)
    assert(completed.signed_contract==start and contract==start and prior==source and worked==finish)
    for _,chapter in ipairs({source,start,finish}) do
        exact_sites(remembered,chapter,Chronicle.project_result(chapter,saved_entries),60,59)
    end
    local DeliveryMap=require "scripts.chronicle_delivery_map"
    assert(not DeliveryMap.read(remembered,start),"a signed right is not a paid delivery, even if later used")
    local Scene=require "scripts.chronicle_exchange_scene"
    assert(not Scene.read({world=remembered,world_index=1},start,forward),"signing is not a scene of work")
    assert(not Scene.read({world=remembered,world_index=1},finish,Chronicle.project_result(finish,saved_entries)),
        "contract delivery and school visit are different narrative families")
    assert(not DeliveryMap.read(remembered,source),"do not mix a paired treaty chapter with the separate delivery")
    if type(inspect)=="function" then inspect(remembered,finish,"pact")end
    if kind=="passage_traded" then
        local c=assert(DeliveryMap.read(remembered,finish))
        assert(c.entry==finish.id and c.year==493 and c.goods=="materials"
            and c.amount==finish.data.measure.amount and c.sites[1].id==59 and c.sites[2].id==60)
        local bad=copy(finish)
        assert(not DeliveryMap.read(remembered,bad),"detached receipt")
        saved_entries[#saved_entries+1]=bad
        assert(not DeliveryMap.read(remembered,finish),"ambiguous archive receipt")
        saved_entries[#saved_entries]=nil
        local r=remembered.planet.map.regions[59]
        local x=r.x;r.x=-1
        assert(not DeliveryMap.read(remembered,finish),"missing exact Globe coordinate")
        r.x=x
        local posted=finish.data.measure.posting
        local original=posted.to_after;posted.to_after=posted.to_before
        assert(not DeliveryMap.read(remembered,finish),"no receipt without the two matching debits")
        posted.to_after=original
    else
        assert(not DeliveryMap.read(remembered,finish),"an actual school visit is not a shipment")
    end
    assert(not Sites.read(remembered,start,Chronicle.project_result(start,{start,finish})))
    local pruned={planet=remembered.planet,chronicle={entries={start,finish}}}
    assert(not Sites.read(pruned,finish,Chronicle.project_result(finish,pruned.chronicle.entries)))
    assert(not Sites.read(remembered,source,Chronicle.project_result(source,{source,finish})))
    local grid=remembered.planet.map.regions
    local actual=grid[59]
    grid[59]={id=999,biome=actual.biome}
    assert(not Sites.read(remembered,start,forward),"archive records do not permit guesses for a missing/mismatched map site")
    grid[59]=actual

    assert(not Chronicle.project_result(source,{source,finish}).signed_contract)
    assert(Chronicle.project_result(start,{start,source}).support_project==source
        and not Chronicle.project_result(start,{start,source}).execution)
    local wrong_source=copy(source);wrong_source.data.other="wrong-id"
    assert(not Chronicle.project_result(start,{start,wrong_source}).support_project)
    assert(not Chronicle.project_result(start,{start,source,copy(source)}).support_project)
    assert(not Chronicle.project_result(source,{source,start,copy(start)}).signed_contract)
    local refused=copy(start);refused.kind="passage_refused";refused.data.phase=refused.kind
    refused.ref=refused.data.id.."/"..refused.kind.."/"..refused.year
    assert(not Chronicle.project_result(source,{source,refused}).signed_contract)
    local late=copy(start);late.year=source.year+7;late.data.measure.until_year=late.year+3
    late.ref=late.data.id.."/"..late.kind.."/"..late.year
    assert(not Chronicle.project_result(late,{late,source}).support_project)
    print("PASSAGE PROJECT CHAIN",world.meta.seed,source.id,start.id,finish.id,kind)
    assert(forward.execution==finish and forward.body:find("На момент подписания",1,true)
        and forward.body:find(kind=="passage_traded" and "пришла поставка" or "прошли занятия",1,true))
    local later=copy(finish)
    later.id,later.year=later.id+800,later.year+1
    later.ref=later.data.id.."/"..later.kind.."/"..later.year
    assert(later.year<=start.data.measure.until_year)
    assert(Chronicle.project_result(start,{later,finish,start}).execution==finish)
    assert(Chronicle.project_result(start,{finish,start,later}).execution==finish)
    assert(Chronicle.project_result(finish,saved_entries).contract==start)
    assert(not Chronicle.project_result(start,{start}).execution)
    local planned=assert(find(T.passage_journal(remembered),"kind","passage_planned"))
    assert(not Chronicle.project_result(start,{start,planned}).execution)
    local bogus=copy(finish);bogus.data.partner="unrelated"
    assert(not Chronicle.project_result(start,{start,bogus}).execution)
    bogus=copy(finish);bogus.year=start.data.measure.until_year+1
    bogus.ref=bogus.data.id.."/"..bogus.kind.."/"..bogus.year
    assert(not Chronicle.project_result(start,{start,bogus}).execution)
    assert(not Chronicle.project_result(start,{start,finish,copy(finish)}).execution)
    assert(not Chronicle.project_result(start,{start,finish,copy(start)}).execution)
    assert(stamp(remembered)==before)
    print("PASSAGE FOLLOW-THROUGH",start.id,finish.id,forward.body)
    local without=assert(Chronicle.project_result(event,{}))
    assert(without.body==prose.body and not without.contract)
    local wrong,duplicate=copy(signature),copy(signature)
    wrong.data.partner="unrelated"
    assert(not assert(Chronicle.project_result(event,{wrong})).contract)
    assert(not assert(Chronicle.project_result(event,{signature,duplicate})).contract)
    local damaged=copy(event)
    if kind=="passage_traded" then damaged.data.measure.posting.from_region=event.region_id
    else damaged.data.measure.field="biology" end
    assert(not Chronicle.project_result(damaged,entries))
    assert(not Chronicle.project_result(signature,{signature,damaged}).execution)
    assert(stamp(world)==before)
    print("PASSAGE CHRONICLE",world.meta.seed,event.id,event.year,event.region_id,kind,"signed",signature.id,signature.year,prose.body)
end

-- Another natural pair: the first real shipment improves the relation,
-- but the second never happens before the clock reaches the deadline.
local partial=generate(403,15050)
local qualified=assert(find(T.strategic_offers(partial,12),"family","partnership"))
assert(qualified.destination==11 and #T.passage_offers(partial,12)==0)
local before=stamp(partial)
local failed=seek(assert(T.support_project(partial,qualified,persist)),407)
assert(stamp(partial)==before and #T.passage_offers(failed,12)==0 and #T.passage_rights(failed)==0)
E.Chronicle.collect(failed)
local e
for _,event in ipairs(failed.chronicle.entries) do
    if event.kind=="strategic_failed" and event.data.family=="partnership" then e=event end
end
assert(e and e.year==407 and e.data.completed==1)
local proof=assert(Chronicle.project_result(e))
assert(proof.title=="Обмен поддержали только один раз" and proof.body:find("В 404-м году из региона 12 в регион 11",1,true)
    and proof.body:find("До конца срока второй работы не было",1,true) and proof.body:find("0,04 ед.",1,true))
local altered=copy(e)
altered.data.measure.last.route.to_region=12
assert(not Chronicle.project_result(altered))
local stable=assert(round_trip(failed,"partial-partnership"))
assert(stable.chronicle.entries[#stable.chronicle.entries].id==failed.chronicle.entries[#failed.chronicle.entries].id)
local success
for _,event in ipairs(w.chronicle.entries) do
    if event.kind=="strategic_finished" and event.data.family=="partnership" then success=event end
end
assert(success and success.data.completed==2)
local success_prose=assert(Chronicle.project_result(success))
assert(success_prose.body:find("0,08 ед.",1,true) and success_prose.body:find("Договор оформляется отдельно.",1,true)
    and #T.passage_offers(w,60)==2)
print("PARTNERSHIP TWO WORLDS",e.id,proof.body,success.id,success_prose.body)

-- An ordinary supplier who cannot fill an order is not rewritten into a
-- shipment. The signing was still real and remains linked to its project.
local dry=generate(619,3874973)
assert(#T.passage_offers(dry,92)==0)
local d_quote=assert(find(T.strategic_offers(dry,92),"family","partnership"))
dry=seek(assert(T.support_project(dry,d_quote,persist)),623)
local d_right=assert(find(T.passage_offers(dry,92),"kind","materials"))
assert(d_right.work_possible==false and d_right.work_reason=="supplier_stock" and not d_right.consent)
dry=round_trip(assert(T.sign_passage(dry,d_right,persist)),"low-stock-signed")
E.Chronicle.collect(dry)
local d_signed=assert(find(dry.chronicle.entries,"kind","passage_signed"))
local d_story=assert(Chronicle.project_result(d_signed,dry.chronicle.entries))
local d_use=assert(find(T.passage_actions(dry,92),"command","use"))
assert(d_story.support_project and d_story.support_project.data.id==d_signed.data.project and not d_story.execution
    and d_use.available==false and d_use.work_reason=="supplier_stock")
local pair=exact_sites(dry,d_signed,d_story,92,93)
for _,width in ipairs({398,456}) do
    local order,labels,spans={}, {}, {}
    Sites.draw({world=dry},pair,width*.5+4,200,width,287,{
        colors={},box=function() end,
        text=function(_,x,y,caption) assert(x>=0 and x<=width+8 and y>=56 and y<=344);labels[#labels+1]=caption end,
        habitat=function(_,region,x,y,w,h,layout,caption)
            assert(x-w*.5>0 and x+w*.5<width+8 and h>=88 and caption==false and layout.panorama)
            order[#order+1]=region.id;spans[#spans+1]={y-h*.5,y+h*.5}
        end,
    })
    assert(order[1]==92 and order[2]==93 and spans[1][1]>spans[2][2])
    assert(labels[1]=="ВИДЫ МЕСТ" and labels[2]:find("РЕГИОН 92",1,true)
        and labels[3]:find("РЕГИОН 93",1,true) and labels[4]=="ПО ТЕКУЩИМ БИОМАМ · НЕ СНИМОК СОБЫТИЯ")
end
print("PASSAGE SIGNED WITHOUT SHIPMENT",dry.meta.seed,d_story.support_project.id,d_signed.id,d_signed.year,d_use.work_reason)


-- A normal expiry can follow repeated paid work or an unused permission.
-- These are two ordinary worlds, not artificial result records.
local function repeat_visit(world,year)
    local q=find(T.passage_actions(world,60),"command","use")
    assert(q and q.available and q.field=="energy")
    return seek(assert(T.act_on_passage(world,q,persist)),year)
end
local used_up=repeat_visit(repeat_visit(s,494),495)
local dry_end=seek(dry,626)
local function ending(world)
    local result
    for _,x in ipairs(world.chronicle.entries) do
        if x.source=="passage" and x.kind=="passage_ended" then
            assert(not result);result=x
        end
    end
    return assert(result)
end
local expiry_default="Срок договора истёк."
local function check_text(world,part)
    local e=ending(world);local unchanged=stamp(world)
    local body=Chronicle.detail(e,world)
    assert(body:find(part,1,true) and not Chronicle.project_result(e,world.chronicle.entries,world))
    assert(stamp(world)==unchanged)
    return body
end
local visit=check_text(used_up,"Соседи трижды приняли исследователей.")
assert(visit:find("Последнее занятие прошло в год, когда истёк договор.",1,true))
local zero=check_text(dry_end,"ни одного заказа так и не назначили.")
assert(not zero:find("запас",1,true))
assert(check_text(round_trip(used_up,"visits-ended"),visit)==visit)
assert(check_text(round_trip(dry_end,"unused-right-ended"),zero)==zero)

local function ledger(w) return w.civilization.politics.passage_contracts.journal end
local function expire_variant(w,edit,want)
    local x=copy(w);local e=ending(x);edit(x,ledger(x),e)
    assert(Chronicle.detail(e,x)==(want or expiry_default))
end
local function drop(a,k)
    for i,r in ipairs(a) do if r.kind==k then return table.remove(a,i) end end
    error(k)
end
expire_variant(used_up,function(_,j) drop(j,"passage_planned") end)
expire_variant(used_up,function(w) drop(w.chronicle.entries,"passage_trained") end)
expire_variant(used_up,function(_,j)
    local p=assert(find(j,"kind","passage_trained"));p.data.measure.guest_paid=.081
end)
expire_variant(used_up,function(_,j)
    local p=assert(find(j,"kind","passage_planned"));p.kind="unknown"
end)
expire_variant(dry_end,function(_,j) drop(j,"passage_signed") end)
expire_variant(dry_end,function(w,_,endrow) table.insert(w.chronicle.entries,copy(endrow)) end)
expire_variant(dry_end,function(w) w.civilization.politics.passage_contracts=nil end)
-- The size limit alone is not proof of truncation inside retained anchors.
local function at_limit(_,j)
    assert(find(j,"kind","passage_signed")==j[1])
    while #j<96 do
        table.insert(j,1,{year=0,kind="other-fixture",ref="unrelated/"..#j})
    end
end
expire_variant(dry_end,at_limit,zero)
expire_variant(dry_end,function(w,j) at_limit(w,j);drop(j,"passage_signed") end)
print("PASSAGE EXPIRY STORIES",used_up.meta.seed,ending(used_up).id,dry_end.meta.seed,ending(dry_end).id)

local Choice=require "scripts.project_choice_card"
local Panel=require "scripts.strategic_project_panel"
local function card(world,region)
    local before=assert(stamp(world))
    local c=assert(Choice.read(world,region,T.strategic_journal(world),T.passage_journal(world),View.entries(world,region),T.running_projects(world,region)))
    assert(stamp(world)==before)
    local all={}
    for _,row in ipairs(c.rows) do all[#all+1]=row.heading.." | "..row.body end
    for _,q in ipairs(c.nexts) do all[#all+1]=q.heading.." | "..q.body end
    all[#all+1]=c.note or ""
    local fulltext=table.concat(all,"\n")
    print("CHOICE CARD",world.meta.seed,world.meta.year,region,fulltext)
    return c,fulltext
end
local _,available=card(w,60)
assert(available:find("ИСПОЛНЕНО",1,true) and available:find("0,08",1,true)
    and available:find("Материалы",1,true) and available:find("Обучение: энергетика",1,true))
local mc,mt=card(m,60);local sc,st=card(s,60)
assert(mt:find("Получено",1,true) and mt:find("казны",1,true) and not mt:find("Исследования +",1,true))
assert(st:find("Исследования +",1,true) and not st:find("Получено",1,true))
local _,ft=card(failed,12)
assert(ft:find("НЕ ЗАВЕРШЕНО",1,true) and ft:find("1 из 2",1,true) and ft:find("0,04",1,true) and ft:find("Договор по этой поддержке не открыт",1,true))
local visited,summary=card(used_up,60)
local total="Исследования +0,4278. Материалы: гости −0,24; хозяева −0,12."
assert(#visited.rows==5 and visited.rows[4].heading=="ЗАНЯТИЙ: 3 • 493–495 ГГ."
    and visited.rows[4].body==total and not summary:find("Исследования +0,1426",1,true))
local partial_log=copy(used_up)
find(ledger(partial_log),"kind","passage_trained").data.measure.work=.5
local _,partial_text=card(partial_log,60)
assert(not partial_text:find("ЗАНЯТИЙ:",1,true) and partial_text:find("ИСПОЛНЕНА РАБОТА • 495 ГОД",1,true))
local _,dt=card(dry_end,92)
assert(dt:find("ПРАВО УТРАЧЕНО",1,true) and not dt:find("ИСПОЛНЕНА РАБОТА",1,true))
E.Chronicle.collect(r)
local _,rf=card(r,60);assert(rf:find("ОТКАЗ",1,true) and rf:find("Право не получено",1,true))
-- Malformed or evicted origin, corrupted raw receipt, duplicate signature:
-- the card fails closed rather than inventing the player's choice.
local function no_card(world,region)
    assert(not Choice.read(world,region,T.strategic_journal(world),T.passage_journal(world),View.entries(world,region),T.running_projects(world,region)))
end
local corrupt=copy(m);local bad=assert(find(ledger(corrupt),"kind","passage_traded"));bad.data.measure.amount=bad.data.measure.amount+1
no_card(corrupt,60)
corrupt=copy(w);drop(corrupt.chronicle.strategic_projects.journal,"strategic_supported");no_card(corrupt,60)
corrupt=copy(m);table.insert(ledger(corrupt),copy(assert(find(ledger(corrupt),"kind","passage_signed"))));no_card(corrupt,60)
-- Controlled denial above changes attitude deliberately; it is NOT a natural denial.
-- Check read-only opening and a concrete quote through the real ordinary list.
local function ui_card(world,region,width)
    local s={world=world,world_index=1,selected_region=region,view="map",layer="biome",turn_clock=true,buttons={}}
    local before=stamp(world)
    local texts,buttons={},{}
    local function draw()
        texts,buttons={},{};s.buttons={}
        Panel.draw(s,{width=width,height=540,margin=17,side_left=654,side_width=280},{
            colors={},box=function()return {}end,
            text=function(_,x,y,line) assert(y>0 and y<540);texts[#texts+1]=line;return {}end,
            button=function(_,x,y,ww,hh,line,action) assert(y-hh/2>=0 and y+hh/2<=540);buttons[action]=true;return {}end})
    end
    local function no_save() error("read only") end
    draw();assert(buttons.projects_open);Panel.action(s,"projects_open",no_save);draw()
    assert(buttons.projects_choice_card);Panel.action(s,"projects_choice_card",no_save);draw()
    assert(buttons.projects_list and table.concat(texts,"|"):find("ПОСЛЕДСТВИЯ МОЕГО ВЫБОРА",1,true))
    if world==used_up then
        local shown=table.concat(texts,"|")
        assert(shown:find("ЗАНЯТИЙ: 3 • 493–495 ГГ.",1,true) and shown:find(total,1,true))
    end
    if buttons.projects_choice_next_1 then
        Panel.action(s,"projects_choice_next_1",no_save)
        assert(s.projects_sheet.quote and s.projects_sheet.quote.project==mc.id)
    end
    Panel.action(s,"projects_list",no_save);draw();assert(buttons.projects_choice_card)
    assert(stamp(world)==before)
end
gui={set_size=function()end,set_line_break=function()end};vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
for _,width in ipairs{960,1200} do
    ui_card(w,60,width);ui_card(m,60,width);ui_card(s,60,width);ui_card(failed,12,width);ui_card(dry_end,92,width);ui_card(used_up,60,width)
end
print("CHOICE CARD VERIFIED", "two ordinary widths, material/education branches, failure/expiry/refusal, read-only quote navigation")

require("tests.project_choice_card_layout")(w,60,59)
