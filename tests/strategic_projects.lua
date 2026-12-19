local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local P=require "scripts.strategic_projects"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function annual_setup(w,year)
    while w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    return w
end
local function locate(list,family,destination)
    for _,q in ipairs(list) do
        if q.family==family and (not destination or q.destination==destination) then return q end
    end
end
local function until_year(w,year,settle)
    for _=1,120 do
        local r=T.status(w)
        if w.meta.year>=year and (not settle or not r or r.phase~="seeking") and not w.creator.pending then return w,r end
        if not r or r.phase~="seeking" then
            if w.creator.pending then
                assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
            elseif r and r.phase=="choice" and r.choice_kind=="community" then
                w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
            end
            r=assert(T.start(w))
        end
        if r.phase=="seeking" then w=assert(T.advance_detached(w,function()return true end)) end
    end
    error("no ordinary turn boundary")
end
local function row(w,name,family)
    for _,e in ipairs(T.strategic_journal(w)) do
        if e.kind==name and e.data.family==family then return e end
    end
end
local files={}
if not sys or not sys.get_save_file then
    sys={get_save_file=function(_,n)return n end,
        save=function(file,data) files[file]=copy(data); return true end,
        load=function(file)return copy(files[file] or {})end}
end
local View=require "scripts.strategic_project_panel"
local function wording(w,q,width,list)
    local height=540
    local h={world=w,world_index=1,selected_region=q.region,turn_clock=true,view="map",layer="biome",buttons={}}
    h.projects_sheet={world=w,slot=1,region=q.region,page=1,quote=not list and q or nil,flow="project"}
    local lines,buttons={},{}
    vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
    gui={set_size=function()end,set_line_break=function()end}
    local u={
        colors={},box=function()return {}end,button=function(_,_,_,_,_,_,action) buttons[action]=true end,
        text=function(_,x,y,t)
            assert(x>=0 and x<=width and y>=0 and y<=height)
            lines[#lines+1]=t
            return {}
        end
    }
    for page=1,list and 5 or 1 do
        h.projects_sheet.page=page
        lines={}
        View.draw(h,{width=width,height=height,margin=18},u)
        if not list then return table.concat(lines," "),buttons end
        for _,offer in ipairs(h.projects_sheet.visible) do
            if offer.quote.key==q.key then return table.concat(lines," ") end
        end
    end
    error("live quote missing from the list")
end

do
    local Ready=require "scripts.research_readiness"
    for _,pair in ipairs({{1865790641,74},{3874973,97}}) do
        -- The local focus is saved from the year that met the already
        -- existing information limit. Its next real work changes subject.
        local seed,region=unpack(pair)
        local w=annual_setup(assert(Slots.new_standard(seed,true,true)),165)
        local _,earlier=E.Civilization.region(w,region)
        local live=assert(locate(T.strategic_offers(w,region),"research"))
        assert(not Ready.information_paused(earlier) and live.available and live.field=="information" and live.cost==10)
        w=annual_setup(w,166)
        local town,v=E.Civilization.region(w,region)
        assert(v.technology.era==0 and town.science.focus=="information" and Ready.information_paused(v))
        assert(town.science.knowledge<Ready.TOWN_KNOWLEDGE_CAP and town.materials>=.08 and w.creator.influence>=10)
        local q=assert(locate(T.strategic_offers(w,region),"research"))
        assert(q.field=="information" and not q.available and q.unavailable=="research_information_paused")
        local before=assert(E.Save.boundary_stamp(w))
        local amount=w.creator.influence
        local stale,reason=T.support_project(w,live,function() error("stale offer must not be charged or saved") end)
        assert(not stale and reason=="stale_strategic_quote" and E.Save.boundary_stamp(w)==before)
        local rejected,why=T.support_project(w,q,function() error("paused information must not be charged or saved") end)
        assert(not rejected and why=="strategic_unavailable" and E.Save.boundary_stamp(w)==before
            and w.meta.year==166 and w.creator.influence==amount
            and #T.strategic_active(w)==0 and #T.strategic_journal(w)==0)
        for _,width in ipairs({960,1200}) do
            local text,buttons=wording(w,q,width)
            assert(text:find("Работа по информатике приостановлена",1,true)
                and text:find("Планетарная энергетика",1,true)
                and not text:find("может открыть передачу знаний",1,true) and not buttons.projects_confirm)
        end
        local newer=until_year(w,167,true)
        local later,later_society=E.Civilization.region(newer,region)
        assert(later.science.focus~="information" and later_society.technology.era==0)
        if seed==3874973 then
            local next_quote=assert(locate(T.strategic_offers(newer,region),"research"))
            assert(next_quote.available and next_quote.field=="engineering" and not next_quote.unavailable)
        end
        print("INFORMATION WAIT",seed,region,v.science.progress.information,amount,later.science.focus,newer.meta.year)
    end
end

-- Stable generated case, not a fixture in EON: school on r95.
local w=annual_setup(assert(Slots.new_standard(87867631,true,true)),147)
local q=assert(locate(T.strategic_offers(w,95),"research"))
assert(q.available and q.cost==10 and q.field=="information")
for _,width in ipairs({1200,960}) do
    local text=wording(w,q,width)
    assert(text:find("Информатика",1,true) and text:find("Научная школа · регион 95",1,true)
        and text:find("может открыть передачу знаний по этой теме соседям",1,true))
    assert(not text:find("регион 111",1,true),"research does not already promise a recipient")
end
do
    -- Change only the measured local knowledge pool on an otherwise live offer.
    -- Near-cap work remains a normal decision; exact cap cannot gain anything.
    local capped=copy(w)
    local town=E.Civilization.region(capped,95)
    local cap=require("scripts.research_readiness").TOWN_KNOWLEDGE_CAP
    town.science.knowledge=cap-.001
    assert(locate(T.strategic_offers(capped,95),"research").available)
    town.science.knowledge=cap
    local quote=assert(locate(T.strategic_offers(capped,95),"research"))
    assert(not quote.available and quote.unavailable=="research_knowledge_full" and quote.cost==q.cost)
    local snapshot=assert(E.Save.boundary_stamp(capped))
    local denied,why=T.support_project(capped,quote,function() error("ineligible research must not save") end)
    assert(not denied and why=="strategic_unavailable" and E.Save.boundary_stamp(capped)==snapshot
        and #T.strategic_active(capped)==0 and #T.strategic_journal(capped)==0)
    for _,width in ipairs({1200,960}) do
        local text,buttons=wording(capped,quote,width)
        assert(text:find("В поселении уже достигнут предел знаний. Эта работа их не прибавит.",1,true)
            and not text:find("может открыть передачу знаний",1,true) and not buttons.projects_confirm)
    end
end
assert(not locate(T.strategic_offers(w,95),"dissemination"))
local before=copy(w)
local x,reason=T.support_project(w,q,function() return false,"test_failure" end)
assert(not x and reason=="strategic_save_failed" and equal(w,before))
x,reason=T.support_project(w,q,function() error("test failure") end)
assert(not x and reason=="strategic_save_failed" and equal(w,before))
local forged=copy(q); forged.cost=0
x,reason=T.support_project(w,forged,function() error("must not save") end)
assert(not x and reason=="stale_strategic_quote" and equal(w,before))
local candidate,paid=assert(T.support_project(w,q,function(c)return E.Save.save(c,"project-candidate")end))
assert(paid.data.measure.echo==q.cost and equal(w,before))
assert(near(candidate.creator.influence,w.creator.influence-q.cost))
assert(candidate.creator.accounting.chosen==w.creator.accounting.chosen+1
    and near(candidate.creator.accounting.spent,w.creator.accounting.spent+q.cost))
assert(equal(w.meta,candidate.meta) and equal(w.planet,candidate.planet)
    and equal(w.rng_states,candidate.rng_states) and equal(w.civilization,candidate.civilization))
local funded=assert(E.Save.load("project-candidate"))
assert(equal(candidate,funded))
x,reason=T.support_project(funded,q,function() error("stale after adoption") end)
assert(not x and reason=="stale_strategic_quote")
local control=until_year(copy(w),149,false)
funded=until_year(funded,149,true)
local follow=assert(locate(T.strategic_offers(funded,95),"dissemination",111))
assert(follow.available and control.meta.year==funded.meta.year)
assert(follow.actor==follow.partner and follow.field==q.field and follow.route==nil)
for _,r in ipairs(funded.civilization.politics.trade_routes) do
    assert(not ((r.from==follow.town and r.to==follow.other) or (r.from==follow.other and r.to==follow.town)),
        "intra-society school evidence needs no trade posting between its towns")
end
for _,width in ipairs({1200,960}) do
    local text=wording(funded,follow,width)
    assert(text:find("Информатика",1,true) and text:find("Школа региона 95 → поселение региона 111",1,true)
        and text:find("Общий запас знаний получателя",1,true) and text:find("место для новых знаний",1,true)
        and text:find("Торговый путь не нужен",1,true))
    assert(not text:find("При действующем обмене",1,true) and not text:find("подходящие отношения",1,true))
    local list=wording(funded,follow,width,true)
    assert(list:find("Информатика → регион 111",1,true) and list:find("6 ЭХО",1,true))
end
local broken=copy(follow);broken.other="not-the-receiving-settlement"
assert(not wording(funded,broken,1200):find("поселение региона 111",1,true))
assert(not locate(P.offers(control,95),"dissemination"),"control unlocked a grant")
assert(row(funded,"strategic_finished","research").data.completed==2)
local recorded=false
for _,e in ipairs(funded.chronicle.entries) do
    if e.kind=="strategic_finished" and e.region_id==95 and e.data.family=="research" then recorded=true end
end
assert(recorded)
local withheld=annual_setup(copy(funded),150)
local supported=assert(T.support_project(funded,follow,function(c)return E.Save.save(c,"project-transfer")end))
supported=until_year(assert(E.Save.load("project-transfer")),150,true)
local work=assert(row(supported,"strategic_work","dissemination"))
local m=work.data.measure
assert(m.knowledge>0 and m.materials==follow.materials and m.from==follow.town and m.to==follow.other)
local target
for _,t in ipairs(supported.civilization.settlements) do if t.id==m.to then target=t end end
assert(target and target.region_id==111 and target.science.knowledge>=m.knowledge
    and target.science.received_studies[m.from.."/"..follow.field])
local baseline
for _,town in ipairs(withheld.civilization.settlements) do if town.id==follow.other then baseline=town end end
assert(withheld.meta.year==supported.meta.year and withheld.planet.climate.season_index==supported.planet.climate.season_index)
assert(baseline and near(target.science.knowledge-baseline.science.knowledge,m.knowledge))
assert(not (baseline.science.received_studies and baseline.science.received_studies[m.from.."/"..follow.field]))
assert(not locate(P.offers(supported,95),"dissemination",111))
local ChronicleView=require "scripts.chronicle_view"
local entry
for _,e in ipairs(supported.chronicle.entries) do
    if e.kind=="strategic_finished" and e.data.family=="dissemination" then entry=e;break end
end
assert(entry)
local stamp=E.Save.boundary_stamp(supported)
local result=assert(ChronicleView.project_result(entry,supported.chronicle.entries))
assert(result.title=="Знания переданы соседям" and result.recipient==111
    and result.body:find("от соседей из региона 95",1,true)
    and result.body:find("К общему запасу добавилось 0,02652",1,true)
    and result.body:find("0,05 ед. материалов",1,true)
    and not result.body:find("технолог",1,true) and not result.body:find("договор",1,true)
    and not result.lesson)
local origin=assert(result.research_source)
assert(origin.kind=="strategic_finished" and origin.year==149 and origin.region_id==95
    and origin.data.family=="research" and origin.data.field==follow.field
    and origin.data.town==follow.town and origin.data.actor==follow.actor)
-- A legacy record can still describe the same verified transfer, but cannot
-- link an earlier research chapter without the committed source evidence.
local without_source=copy(entry)
without_source.data.measure.last.research_source=nil
local legacy_result=assert(ChronicleView.project_result(without_source,supported.chronicle.entries))
assert(not legacy_result.research_source and legacy_result.body==result.body and legacy_result.recipient==result.recipient)
local site=assert(ChronicleView.recorded_site(supported,entry.id,"recipient"))
assert(site.event_id==entry.id and site.region_id==111 and site.year==150)
assert(E.Save.boundary_stamp(supported)==stamp)
-- Older or inconsistent entries never gain a confirmed result/recipient.
local bad={
    function(e) e.data.measure.last=nil end,
    function(e) e.data.measure.last.to="settlement_999" end,
    function(e) e.data.measure.last.from=e.data.other end,
    function(e) e.society_id="civilization_999" end,
    function(e) e.data.field="not-a-field" end,
    function(e) e.data.measure.last.knowledge=0 end,
    function(e) e.data.measure.materials=e.data.measure.last.materials+1 end,
}
for _,damage in ipairs(bad) do
    local broken=copy(entry);damage(broken)
    assert(not ChronicleView.project_result(broken,supported.chronicle.entries))
    local historic={meta=supported.meta,planet=supported.planet,chronicle={entries={broken}}}
    assert(not ChronicleView.recorded_site(historic,broken.id,"recipient"))
end
print(("EON KNOWLEDGE CHRONICLE #%d y%d: transfer r%d→r%d verified, recipient map exact, malformed legacy data not promoted"):
    format(entry.id,entry.year,entry.region_id,result.recipient))
print(("EON PROJECTS: seed=%d start=%d r%d funded twice; control no dissemination; r%d received %.8f knowledge y%d"):
    format(w.meta.seed,w.meta.year,q.region,follow.destination,m.knowledge,work.year))
local old=annual_setup(E.WorldGen.generate(87867631),147)
local snapshot=copy(old)
assert(#T.strategic_offers(old,95)==0 and not P.enable(old) and equal(snapshot,old))
assert(#T.strategic_journal(old)==0 and #T.strategic_active(old)==0)
print("EON PROJECTS: exact echo debit, stale and failed saves reject; old slot stayed off")

-- Two real cases of the same family. A trade scar is not a forecast.
local function partnership(year)
    local market=annual_setup(assert(Slots.new_standard(87867631,true,true)),year)
    local q=assert(locate(T.strategic_offers(market,60),"partnership",59))
    assert(q.available and q.route.amount>0 and q.route.year<=year and q.partner~=q.actor)
    assert(#T.strategic_journal(market)==0)
    local sponsored=assert(T.support_project(market,q,function()return true end))
    return q,until_year(sponsored,year+4,true)
end
local _,stalled=partnership(222)
local stalled_end=assert(row(stalled,"strategic_failed","partnership"))
assert(stalled_end.data.measure.reason=="deadline" and stalled_end.data.completed==0)
assert(not row(stalled,"strategic_work","partnership"))

local market,connected=partnership(488)
local finished=assert(row(connected,"strategic_finished","partnership"))
assert(finished.data.completed==2 and near(finished.data.measure.materials,market.materials*2))
local count=0
for _,e in ipairs(T.strategic_journal(connected)) do
    if e.kind=="strategic_work" and e.data.family=="partnership" then
        local m=e.data.measure
        assert(m.route.year==e.year and m.route.amount>0 and m.route.from~=m.route.to)
        assert(m.route.from_region==60 and m.route.to_region==59 or m.route.from_region==59 and m.route.to_region==60)
        assert(m.attitude_after>=m.attitude_before and m.tension_after<=m.tension_before)
        assert(m.attitude_after>m.attitude_before or m.tension_after<m.tension_before)
        count=count+1
        print(("EON PROJECTS: real exchange y%d r%d→r%d %.8f; attitude +%.5f; tension -%.5f"):
            format(e.year,m.route.from_region,m.route.to_region,m.route.amount,
                m.attitude_after-m.attitude_before,m.tension_before-m.tension_after))
    end
end
assert(count==2)

-- A community's ordinary outcome can illustrate its latest exact journal
-- shipment without a new Chronicle event, a personal role, or a permit.
local Sites=require "scripts.chronicle_passage_sites"
local community
for _,e in ipairs(connected.chronicle.entries) do
    if e.ref==finished.ref then community=e;break end
end
assert(community and community.kind=="strategic_finished")
local community_prose=assert(ChronicleView.project_result(community,connected.chronicle.entries))
assert(not community_prose.paid_entry and not community_prose.signed_contract)
local before=assert(E.Save.boundary_stamp(connected))
local actual=community.data.measure.last.route
local sites=assert(Sites.read_paid_exchange(connected,community,community_prose))
assert(sites.last_shipment and sites[1].region.id==actual.from_region and sites[2].region.id==actual.to_region
    and sites[1].role=="ОТПРАВИЛИ" and sites[2].role=="ПОЛУЧИЛИ")
local DeliveryMap=require "scripts.chronicle_delivery_map"
local c=assert(DeliveryMap.read(connected,community))
assert(c.entry==community.id and c.year==actual.year and c.goods==actual.goods and c.amount==actual.amount
    and c.sites[1].id==59 and c.sites[2].id==60)
local visit={world=connected,world_index=1,view="map",layer="biome",history_visit=community.id,
    history_reading_site=community.id,history_visit_kind="CHRONICLE REGION",
    history_visit_delivery={world=connected,slot=1,receipt=c}}
assert(DeliveryMap.active(visit)==c)
local TurnUI=require "scripts.civilization_turn_ui"
local _,link=TurnUI.label(visit)
assert(not TurnUI.ready(visit) and link=="history_return")
visit.world_index=2
assert(not DeliveryMap.active(visit))
visit.world_index=1
require("scripts.k2_history_view").clear_focus(visit)
assert(not DeliveryMap.active(visit) and not visit.history_visit_delivery)
local Scene=require "scripts.chronicle_exchange_scene"
local prose,voice=Scene.read({world=connected,world_index=1},community,community_prose)
assert(voice=="community_repeat" and prose:find("Через два года после первой поставки",1,true)
    and prose:find("от тех же соседей пришли новые материалы",1,true)
    and prose:find("снова выделило часть своих запасов",1,true) and prose:find("напряжение между обществами ослабло",1,true))
assert(community_prose.body==ChronicleView.project_result(community,connected.chronicle.entries).body)
assert(not Sites.read_paid_exchange(connected,row(connected,"strategic_supported","partnership"),community_prose))
assert(not Sites.read_paid_exchange(stalled,community,community_prose))
for _,e in ipairs(connected.chronicle.entries) do
    assert(not (e.kind=="strategic_work" and e.data.id==community.data.id),"no extra community stage chapter")
end
local damaged_ledger=copy(connected)
local chapter
for _,e in ipairs(damaged_ledger.chronicle.entries) do
    if e.id==community.id then chapter=e;break end
end
assert(Sites.read_paid_exchange(damaged_ledger,chapter,community_prose))
assert(not Sites.read_paid_exchange(damaged_ledger,chapter,{signed_contract=true}),"a linked treaty keeps its own art")
local original=copy(connected)
local first,stored
for _,e in ipairs(original.chronicle.entries) do
    if e.id==community.id then stored=e end
end
for i,j in ipairs(original.chronicle.strategic_projects.journal) do
    if j.kind=="strategic_work" and j.data.id==community.data.id and j.data.completed==1 then first=i;break end
end
assert(first and stored)
table.remove(original.chronicle.strategic_projects.journal,first)
local old_text=assert(ChronicleView.project_result(stored,original.chronicle.entries))
assert(Sites.read_paid_exchange(original,stored,old_text),"last cargo was preserved")
assert(not Scene.read({world=original,world_index=1},stored,old_text),
    "do not narrate a previous delivery that was not retained")

local journal=damaged_ledger.chronicle.strategic_projects.journal
local retained
for _,e in ipairs(journal) do
    if e.kind=="strategic_work" and e.year==actual.year and e.data.id==community.data.id then retained=e;break end
end
assert(retained)
local amount=retained.data.measure.route.amount
retained.data.measure.route.amount=amount+.1
assert(not Sites.read_paid_exchange(damaged_ledger,chapter,community_prose),"do not mix conflicting shipment values")
retained.data.measure.route.amount=amount
journal[#journal+1]=copy(retained)
assert(not Sites.read_paid_exchange(damaged_ledger,chapter,community_prose),"duplicate raw work is ambiguous")
journal[#journal]=nil
for i=#journal,1,-1 do
    if journal[i].kind=="strategic_work" and journal[i].year==actual.year then table.remove(journal,i) end
end
assert(not Sites.read_paid_exchange(damaged_ledger,chapter,community_prose),"conclusion alone is not the journal witness")
assert(E.Save.boundary_stamp(connected)==before)
print("COMMUNITY PAID EXCHANGE SITE",community.id,community.year,actual.year,actual.from_region,actual.to_region,actual.goods,actual.amount)
