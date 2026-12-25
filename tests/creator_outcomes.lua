local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local Rules=require "scripts.situation_rule_catalog"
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
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function make_situation(seed,target,event_id,kind)
    local w=E.WorldGen.generate(seed)
    local turn=assert(T.start(w))
    while w.meta.year<=target do
        if turn.phase=="seeking" then turn=assert(T.advance(w,8))
        elseif turn.phase=="choice" then
            local q=assert(w.creator.pending)
            if w.meta.year==target and q.id==event_id and q.kind==kind then return w,q end
            assert(E.Creator.choose(w,q.id,"observe"));E.Chronicle.collect(w);turn=assert(T.start(w))
        elseif turn.phase=="outcome" then break
        else turn=assert(T.start(w)) end
    end
    error("missing natural ordinary choice "..seed.."/"..target)
end
local function find_society(w,id)
    for _,v in ipairs(w.civilization.societies) do if v.id==id then return v end end
end
local function choose(w,q,action)
    local out=copy(w)
    local old_seq=out.creator.sequence
    assert(E.Creator.choose(out,q.id,action) and not out.creator.pending)
    assert(out.creator.sequence==old_seq and out.meta.year==w.meta.year
        and out.planet.climate.season_index==w.planet.climate.season_index)
    return out,E.Creator.outcome(out,q.id,w.meta.year)
end

-- Real ordinary diplomatic prompts. The alliance case is a guard against
-- claiming warfare from a tension value or claiming an automatic new treaty.
for _,p in ipairs({
    {87867631,582,37,"neutral",.75544188829394,.36183902841188,"civilization_2","civilization_3"},
    {69651375,550,35,"neutral",.80369162405927,.093881709269936,"civilization_2","civilization_8"},
    {15050,614,39,"alliance",.77778357901488,.99993706237248,"civilization_1","civilization_3"}
}) do
    local w,q=make_situation(p[1],p[2],p[3],"war")
    assert(not E.Creator.outcome(w,q.id,w.meta.year))
    local bound=w.civilization.politics.relations[q.relation_key]
    assert(bound.treaty==p[4] and near(bound.tension,p[5]) and near(bound.attitude,p[6]))
    -- Keep these established unmarked legacy-direct natural fixtures as
    -- regression controls. Modern detached normal-path source comparisons
    -- use the same rule with their own actual participants/sites and facts.
    local plate=require "scripts.creator_relations_plate"
    local panel=require "scripts.situation_panel_view"
    local actual=assert(E.Creator.situation(w));local opts=panel.options(actual,E.Creator.options(w))
    local stamp=assert(E.Save.boundary_stamp(w))
    local scene=plate.read(w,q,actual,opts)
    if p[1]==87867631 then
        assert(not scene,"unapproved intelligent-producer art must not be used")
    else
        assert(scene and scene.first.society.id==p[7] and scene.second.society.id==p[8]
            and scene.first.region.id==scene.first.town.region_id and scene.second.region.id==scene.second.town.region_id
            and scene.tension==bound.tension and scene.attitude==bound.attitude and scene.deadline==q.expires_year
            and not q.region_id)
        local bad=copy(actual);bad.facts.treaty="war"
        assert(not plate.read(w,q,bad,opts))
        bad=copy(actual);bad.actors[1].region_id=scene.first.region.id
        assert(not plate.read(w,q,bad,opts))
        local altered=copy(opts);altered[1].effects[1].amount=-.04
        assert(not plate.read(w,q,actual,altered))
        altered=copy(opts);altered[2].effects[3]=copy(altered[1].effects[1])
        assert(not plate.read(w,q,actual,altered))
        for _,v in ipairs{scene.first,scene.second} do
            if v.wild=="gone" then
                local z=copy(w);local source
                for _,sp in ipairs(z.planet.biosphere.species)do if sp.id==v.society.species_id then source=sp end end
                assert(source and source.extinct)
                for _,n in ipairs(source.populations)do assert(n==0)end
                source.populations[v.region.id]=.001
                assert(not plate.read(z,z.creator.pending,E.Creator.situation(z),opts))
            end
        end
    end
    assert(E.Save.boundary_stamp(w)==stamp)
    local out,a=choose(w,q,"mediate")
    assert(a and a.phase=="initial" and a.channel=="creator" and a.family=="relations" and a.event_id==p[3])
    assert(a.actors[1].id==p[7] and a.actors[2].id==p[8])
    assert(a.costs[1].resource=="echo" and a.costs[1].amount==12 and a.before.echo-a.after.echo==12)
    assert(a.before.relation.key==q.relation_key and a.after.relation.key==q.relation_key)
    assert(a.before.relation.treaty==p[4] and a.after.relation.treaty==p[4])
    assert(near(a.after.relation.tension,p[5]-.045) and near(a.after.relation.attitude,math.min(1,p[6]+.04)))
    assert(equal(a.before.societies,a.after.societies))
    assert(out.creator.effects[#out.creator.effects].remaining==4)
    local shel,s=choose(w,q,"shelter")
    assert(s.costs[1].amount==10 and equal(s.before.relation,s.after.relation))
    for i=1,2 do
        local v=find_society(shel,s.actors[i].id)
        assert(v and near(s.after.societies[i].stability,v.stability)
            and near(s.after.societies[i].stability,math.min(1,s.before.societies[i].stability+.025))
            and near(s.after.societies[i].cooperation,math.min(1,s.before.societies[i].cooperation+.01)))
    end
    local plain,nothing=choose(w,q,"observe")
    assert(not nothing and plain.creator.accounting.spent==0 and equal(plain.civilization.politics.relations[q.relation_key],bound))
    -- The archive displays both actually measured first-application fields,
    -- not just one unchanged stability index. Reuse these ordinary worlds.
    local ReceiptView=require "scripts.chronicle_situation_view"
    local function archive_entry(world,kind)
        E.Chronicle.collect(world)
        local found
        for _,entry in ipairs(world.chronicle.entries) do
            if entry.source=="creator" and entry.kind==kind and entry.ref==tostring(q.id)
                and entry.year==p[2] then
                assert(not found);found=entry
            end
        end
        return assert(found)
    end
    local mediate_entry=archive_entry(out,"chosen")
    local shelter_entry=archive_entry(shel,"chosen")
    local observe_entry=archive_entry(plain,"observed")
    local mediate_receipt=assert(ReceiptView.read(mediate_entry,out).relations_receipt)
    local shelter_receipt=assert(ReceiptView.read(shelter_entry,shel).relations_receipt)
    assert(#mediate_receipt.rows==2 and #shelter_receipt.rows==2
        and mediate_receipt.rows[1].label=="Напряжение" and mediate_receipt.rows[2].label=="Отношение"
        and mediate_receipt.paid=="Потрачено: 12 Эха" and shelter_receipt.paid=="Потрачено: 10 Эха"
        and mediate_receipt.treaty==shelter_receipt.treaty)
    for i=1,2 do
        assert(shelter_receipt.rows[i].label=="Общество "..s.actors[i].id:match("(%d+)$")
            and shelter_receipt.rows[i].stability_before and shelter_receipt.rows[i].stability_after)
    end
    assert(not ReceiptView.read(observe_entry,plain))
    local forged=copy(shel);local entry
    for _,candidate in ipairs(forged.chronicle.entries)do if candidate.id==shelter_entry.id then entry=candidate end end
    assert(entry)
    forged.creator.log[#forged.creator.log].outcome.after.societies[1].cooperation=.05
    local invalid=ReceiptView.read(entry,forged)
    assert(not invalid or not invalid.relations_receipt)
    assert(E.Save.save(out,"creator-outcome"))
    local loaded=assert(E.Save.load("creator-outcome"))
    assert(equal(a,E.Creator.outcome(loaded,tostring(q.id),tostring(p[2]))))
    local got=E.Creator.outcome(loaded,q.id,p[2]);got.after.relation.treaty="fake"
    loaded.civilization.politics.relations[q.relation_key].tension=0 -- later state must not rewrite this historical snapshot
    assert(equal(a,E.Creator.outcome(loaded,q.id,p[2])))
    assert(not E.Creator.outcome(loaded,q.id,p[2]+1) and not E.Creator.outcome(loaded,q.id+1,p[2]))
    local last=loaded.creator.log[#loaded.creator.log]
    local changed=copy(last);changed.outcome.year=changed.outcome.year+1
    assert(not Rules.read_creator_outcome(changed))
    last.outcome=nil
    assert(not E.Creator.outcome(loaded,q.id,p[2])) -- old logs don't gain reconstructed facts
end

for _,p in ipairs({{1466206,150,10,110,"temperate_forest"},{87867631,182,12,52,"ocean"}}) do
    local w,q=make_situation(p[1],p[2],p[3],"recovery")
    local out,restore=choose(w,q,"restore")
    local b,z=restore.before.region,restore.after.region
    assert(restore.family=="environment" and restore.rule_id=="terrain_recovery" and restore.costs[1].amount==12)
    assert(b.id==p[4] and z.id==p[4] and b.biome==p[5] and z.biome==p[5])
    assert(near(z.disturbance,b.disturbance-.045) and near(z.fertility,b.fertility+.018))
    assert(near(z.capacity,out.planet.map.regions[p[4]].capacity))
    local changed,unrecorded=choose(w,q,"adapt")
    assert(not unrecorded and changed.creator.accounting.spent==8)
    assert(changed.planet.map.regions[p[4]].disturbance==b.disturbance)
end

local Slots=require "scripts.world_slots"
local View=require "scripts.chronicle_situation_view"
local SpeciesNames=require "scripts.species_names"
local function ordinary_choice(seed,year,event_id,kind)
    local w=assert(Slots.new_standard(seed,true,true))
    local function persist() return true end
    for _=1,28 do
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,persist);assert(w,r) end
        local q=w.creator.pending
        if q then
            if q.kind==kind and q.id==event_id and w.meta.year==year then return w,q end
            assert(E.Creator.choose(w,q.id,"observe"));E.Chronicle.collect(w)
        elseif r.phase=="choice" and r.choice_kind=="community" then
            local quote=assert(T.community_quote(w))
            local command=kind=="famine" and quote.can_decline and "decline" or "delegate"
            w=assert(T.resolve_community(w,r.choice_id,command,persist))
        end
        if w.meta.year>year then break end
    end
    error("missing "..kind.." in a fresh, normal turn: "..seed.."/"..year)
end
local function chronicle_record(w,q)
    E.Chronicle.collect(w)
    for i=#w.chronicle.entries,1,-1 do
        local e=w.chronicle.entries[i]
        if e.source=="creator" and e.kind=="chosen" and e.ref==tostring(q.id) and e.year==w.meta.year then return e end
    end
    error("missing ordinary Chronicle record")
end
local function layout(v,width,height)
    local text={}
    View.draw({},width/2,height/2,width,height,v,{
        box=function()end,
        text=function(_,_,_,line) text[#text+1]=line end,
        colors={}
    })
    return table.concat(text," ")
end
for _,p in ipairs({{1466206,86,6,"inspire",12},{87867631,118,8,"conserve",9}}) do
    local seed,year,id,action,cost=unpack(p)
    local w,q=ordinary_choice(seed,year,id,"insight")
    local v=assert(find_society(w,q.society_id))
    local display=assert(SpeciesNames.society(w,v))
    assert(display~=v.name,"native receipt must use the same procedural name as the Creator prompt")
    local no,unrecorded=choose(w,q,"observe")
    assert(not unrecorded and no.creator.influence==w.creator.influence)
    local out,r=choose(w,q,action)
    local live=assert(find_society(out,q.society_id))
    assert(r.kind=="insight" and r.action==action and r.family=="knowledge" and r.rule_id=="society_knowledge"
        and r.phase=="initial" and r.costs[1].amount==cost and r.actors[1].id==v.id and not r.actors[1].region_id
        and not r.actors[2] and w.creator.influence-out.creator.influence==cost)
    assert(r.before.society.name==display and r.before.society.id==v.id
        and r.after.society.id==v.id and r.after.society.name==display)
    assert(equal(w.rng_states,out.rng_states) and equal(v.science,live.science)
        and equal(v.technology,live.technology) and v.tech_level==live.tech_level)
    assert(out.creator.effects[#out.creator.effects].remaining==(action=="inspire" and 4 or 5))
    local b,z=r.before.society,r.after.society
    if action=="inspire" then
        assert(near(b.knowledge,v.knowledge) and near(z.knowledge,live.knowledge)
            and near(z.knowledge-b.knowledge,.22) and near(z.reverence,math.min(1,b.reverence+.018))
            and not z.conservation and v.culture.conservation==live.culture.conservation
            and v.culture.cooperation==live.culture.cooperation)
    else
        assert(not b.knowledge and not z.knowledge and z.conservation>b.conservation and z.cooperation>b.cooperation
            and near(z.conservation,math.min(1,b.conservation+.018))
            and near(z.cooperation,math.min(1,b.cooperation+.009)) and z.conservation==live.culture.conservation
            and z.cooperation==live.culture.cooperation and v.knowledge==live.knowledge)
    end
    local entry=chronicle_record(out,q)
    local view=assert(View.read(entry,out))
    assert(view.place==display and not view.region and view.caption=="НАЧАЛЬНЫЙ ЭФФЕКТ"
        and view.note:find(tostring(cost).." Эха",1,true))
    assert(not view.body:find("технолог",1,true) and not view.body:find("лет",1,true))
    local edit=assert(require("scripts.chronicle_view").timeline_edit(out,entry,view))
    assert(edit.title==(action=="inspire" and "Дар вдохновения" or "Выбор бережливости")
        and edit.recap==display and not edit.region)
    local wide,small=layout(view,456,287),layout(view,263,140)
    assert(wide:find(view.place,1,true) and wide:find(tostring(cost).." Эха",1,true)
        and small:find(tostring(cost).." Эха",1,true) and small:find("ПЕРВЫЙ ЭФФЕКТ",1,true))
    if action=="inspire" then assert(view.before:find("%%")==nil and view.after:find("%%")==nil) end
    assert(E.Save.save(out,"insight-receipt"))
    local loaded=assert(E.Save.load("insight-receipt"))
    assert(equal(r,E.Creator.outcome(loaded,id,year)))
    local changed=assert(find_society(loaded,v.id))
    changed.knowledge=123
    changed.culture.conservation,changed.culture.cooperation=0,0
    changed.name="Новое название"
    assert(equal(view,View.read(entry,loaded))) -- no lookups of subsequent actors or cultures
    local last=loaded.creator.log[#loaded.creator.log]
    local current=copy(last)
    local mutations={
        function(e)e.outcome=nil end,
        function(e)e.society_id="civilization_99" end,
        function(e)e.outcome.actors[1].region_id=1 end,
        function(e)e.outcome.costs[1].amount=1 end,
        function(e)e.outcome.after.society.id="civilization_99" end,
        function(e)e.outcome.after.society[action=="inspire" and "knowledge" or "conservation"]=-1 end,
        function(e)e.outcome.after.society[action=="inspire" and "reverence" or "cooperation"]=.001 end,
    }
    for _,patch in ipairs(mutations) do
        local damaged=copy(current);patch(damaged)
        loaded.creator.log[#loaded.creator.log]=damaged
        assert(not View.read(entry,loaded),"damaged/absent data must use the old Chronicle path")
    end
    local without_name=copy(w)
    local unnamed=assert(find_society(without_name,v.id))
    unnamed.species_id="old_missing_taxon"
    assert(SpeciesNames.society(without_name,unnamed)==v.name)
    local fallback,nil_name=choose(without_name,q,action)
    assert(not nil_name.before.society.name and not nil_name.after.society.name)
    assert(View.read(chronicle_record(fallback,q),fallback).place=="Общество "..v.id:match("%d+$"))
    -- Controls are copies of the legitimate prompt, not claimed as natural saturation.
    local capped=copy(w)
    local culture=assert(find_society(capped,v.id)).culture
    culture.conservation,culture.cooperation,culture.reverence=1,1,1
    local limit=choose(capped,q,action)
    local capped_view=assert(View.read(chronicle_record(limit,q),limit))
    assert(capped_view.body:find("уже на пределе, без изменения",1,true))
    assert((capped_view.before==capped_view.after)==(action=="conserve"))
    culture.conservation,culture.cooperation,culture.reverence=.999999,.999999,.999999
    local slight=choose(capped,q,action)
    local slight_view=assert(View.read(chronicle_record(slight,q),slight))
    assert(slight_view.body:find("рост менее 0,01 п. п.",1,true)
        and not slight_view.body:find("без изменения",1,true))
    print(("EON INSIGHT initial seed=%d y%d/s%d event=%d chronicle=%d actor=%s choice=%s echo %.2f->%.2f: %s"):
        format(seed,year,out.planet.climate.season_index,id,entry.id,v.id,action,r.before.echo,r.after.echo,display.." · "..view.body))
end

print("EON CREATOR OUTCOMES PASS: three genuine diplomacy choices, two restoration worlds, two new insight worlds, native costs and measured initial effects, no invented peace or legacy facts")

-- Two early societies in actual normal play, not a loaded quest script.
-- Relief increases inventory; conservation changes culture, not inventory or ration coverage.
for _,p in ipairs({{1047290,134,9,93,.33918097288873},{16619,166,11,46,.061624886109149}}) do
    local seed,year,event_id,region,quantity=unpack(p)
    local w,q=ordinary_choice(seed,year,event_id,"famine")
    local town,society
    for _,v in ipairs(w.civilization.settlements) do if v.id==q.settlement_id then town=v end end
    society=assert(find_society(w,q.society_id))
    assert(town and town.region_id==region and not E.Creator.outcome(w,event_id,year))
    -- The optional illustration reads this existing natural stop only.
    -- The same rule, quotes, decision order, and saved boundary remain.
    local plate=require "scripts.creator_famine_plate"
    local panel=require "scripts.situation_panel_view"
    local before_stamp=E.Save.boundary_stamp(w)
    local situation=assert(E.Creator.situation(w))
    local choices=panel.options(situation,E.Creator.options(w))
    local scene=assert(plate.read(w,q,situation,choices))
    assert(scene.town==town and scene.society==society and scene.region.id==region
        and scene.species.id==society.species_id and scene.body=="grazer_upright"
        and scene.ratio>0 and E.Save.boundary_stamp(w)==before_stamp)
    local wrong=copy(situation);wrong.facts.ration_coverage=.99
    assert(not plate.read(w,q,wrong,choices))
    wrong=copy(situation);wrong.actors[1].region_id=region-1
    assert(not plate.read(w,q,wrong,choices))
    local bad=copy(choices);bad[1].effects[1].amount=.66
    assert(not plate.read(w,q,situation,bad))
    bad=copy(choices);bad[2].effects[1].amount=.019
    assert(not plate.read(w,q,situation,bad))
    bad=copy(choices);bad[2].effects[3]=copy(bad[1].effects[1])
    assert(not plate.read(w,q,situation,bad))
    bad=copy(choices);bad[2].effects[2]=copy(bad[1].effects[1])
    assert(not plate.read(w,q,situation,bad) and E.Save.boundary_stamp(w)==before_stamp)
    local ignored,none=choose(w,q,"observe")
    assert(not none and ignored.creator.influence==w.creator.influence)
    if seed==1047290 then
        -- Controlled legacy stock above the existing cap. The choice is
        -- legal but reduces it; this is not claimed to be a natural event.
        local high=copy(w)
        local reserve
        for _,v in ipairs(high.civilization.settlements) do if v.id==town.id then reserve=v;break end end
        local cap=reserve.population/100*2+1
        reserve.food=cap+1
        local high_q=assert(E.Creator.situation(high))
        local high_scene=assert(plate.read(high,high.creator.pending,high_q,panel.options(high_q,E.Creator.options(high))))
        assert(near(high_scene.first_stock,cap) and plate.stock_quote(high_scene)=="−1,000 ед.")
        local spent,loss=choose(high,q,"relief")
        assert(loss and near(loss.before.settlement.food,cap+1) and near(loss.after.settlement.food,cap)
            and loss.costs[1].amount==10)
        local typed=assert(View.read(chronicle_record(spent,q),spent))
        assert(typed.body:find("Запас уменьшился на 1 ед. пищи",1,true))
    end
    for _,action in ipairs({"relief","conserve"}) do
        local out,r=choose(w,q,action)
        assert(r and r.before.settlement.id==town.id and r.after.settlement.id==town.id
            and r.after.settlement.region_id==region and r.after.settlement.society_id==society.id)
        assert(r.actors[1].region_id==region and r.actors[2].id==society.id)
        local changed
        for _,v in ipairs(out.civilization.settlements) do if v.id==town.id then changed=v end end
        assert(changed and changed.food_security==town.food_security)
        local first=action=="relief"
        assert(r.before.settlement.food==town.food and r.after.settlement.food==changed.food)
        assert(r.costs[1].amount==(first and 10 or 9))
        if first then
            assert(near(changed.food,scene.first_stock))
            assert(near(changed.food-town.food,quantity)
                and near(r.after.society.reverence-r.before.society.reverence,.025))
        else
            assert(changed.food==town.food and near(r.after.society.conservation-r.before.society.conservation,.018)
                and near(r.after.society.cooperation-r.before.society.cooperation,.009))
        end
        local entry=chronicle_record(out,q)
        assert(entry.region_id==region)
        assert(E.Save.save(out,"creator-famine"))
        local loaded=assert(E.Save.load("creator-famine"))
        assert(equal(r,E.Creator.outcome(loaded,event_id,year)))
        local card=assert(View.read(entry,loaded))
        local edited=assert(require("scripts.chronicle_view").timeline_edit(loaded,entry,card,E.Biomes))
        assert(edited.region==region and edited.title==(first and "Дар пищи" or "Открыть путь к сохранению"))
        assert(card.region==region and card.note:find(tostring(first and 10 or 9).." Эха",1,true))
        if first then assert(card.metric=="ЗАПАС ПИЩИ" and card.body:find("Рацион этим решением не пересчитан",1,true))
        else assert(card.metric=="БЕРЕЖЛИВОСТЬ · ШКАЛА" and card.body:find("Запас пищи не изменился",1,true)) end
        local fabricated=copy(entry);fabricated.region_id=region-1
        assert(not View.read(fabricated,loaded))
        local stored=loaded.creator.log[#loaded.creator.log]
        local bad=copy(stored);bad.outcome.after.settlement.food=bad.outcome.after.settlement.food+.1
        assert(not Rules.read_creator_outcome(bad))
        bad=copy(stored);bad.outcome.actors[1].id="settlement_99"
        assert(not Rules.read_creator_outcome(bad))
        stored.outcome=nil
        assert(not View.read(entry,loaded) and not E.Creator.outcome(loaded,event_id,year))
    end
    print("CREATOR FAMINE RECEIPTS",seed,year,region,quantity,"first measured effect, no false change of rations, old or forged absent")
end
-- The second sign already occurs on the existing normal routes of these
-- two proof worlds. The first is unaffordable, not a test-granted budget.
for _,fixture in ipairs({{1466206,20,"stalker","stalker","41fac8a3"},{3874973,82,"filter_feeder","filter_a","5d2062e9"}}) do
    local seed,region,species,file,stamp=unpack(fixture)
    local w=assert(Slots.new_standard(seed,true,true))
    local plate=require "scripts.creator_evolution_plate"
    local panel=require "scripts.situation_panel_view"
    local function step()
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r) end
        assert(r.phase=="choice" and r.choice_kind=="creator")
        return assert(w.creator.pending)
    end
    local p=step();assert(w.meta.year==6 and p.kind=="evolution" and p.id==1)
    local q=assert(E.Creator.situation(w));local opts=panel.options(q,E.Creator.options(w))
    local before=assert(E.Save.boundary_stamp(w))
    assert(w.creator.influence==4.5 and not opts[1].available and not opts[2].available and opts[3].available
        and plate.read(w,p,q,opts) and E.Save.boundary_stamp(w)==before)
    assert(E.Creator.choose(w,p.id,"observe"));E.Chronicle.collect(w)
    p=step();q=assert(E.Creator.situation(w));opts=panel.options(q,E.Creator.options(w))
    local record=assert(plate.read(w,p,q,opts))
    assert(w.meta.year==22 and p.kind=="evolution" and p.id==2 and p.region_id==region
        and record.region==w.planet.map.regions[region] and record.subject.id==species and not record.subject.sapient
        and record.file==file and record.population==record.subject.populations[region] and record.population>0
        and record.resilience==q.facts.resilience and record.tolerance==q.facts.tolerance
        and record.efficiency==q.facts.efficiency and record.fitness==q.facts.fitness
        and E.Save.boundary_stamp(w)==stamp and w.creator.influence==16.5)
    assert(opts[1].id=="adapt" and opts[1].cost==8 and opts[1].duration==4 and opts[1].available
        and opts[2].id=="diversify" and opts[2].cost==10 and opts[2].duration==5 and opts[2].available
        and opts[3].id=="observe" and opts[3].cost==0 and opts[3].duration==0 and opts[3].available)
    local bad=copy(q);bad.actors[1].region_id=region-1
    assert(not plate.read(w,p,bad,opts))
    bad=copy(q);bad.facts.tolerance=.99
    assert(not plate.read(w,p,bad,opts))
    local altered=copy(opts);altered[1].effects[1].amount=.026
    assert(not plate.read(w,p,q,altered))
    altered=copy(opts);altered[2].effects[2].amount=0
    assert(not plate.read(w,p,q,altered))
    altered=copy(opts);altered[3].effects[1]=copy(altered[1].effects[1])
    assert(not plate.read(w,p,q,altered))
    local z=copy(w);local s=assert(SpeciesNames.find(z,species));s.sapient=true
    assert(not plate.read(z,z.creator.pending,E.Creator.situation(z),opts))
    z=copy(w);s=assert(SpeciesNames.find(z,species));s.populations[region]=0
    assert(not plate.read(z,z.creator.pending,q,opts))
    for i,action in ipairs({"adapt","diversify","observe"}) do
        local out=choose(w,p,action);local after=assert(SpeciesNames.find(out,species))
        assert(out.creator.influence==w.creator.influence-opts[i].cost and after.populations[region]==record.population)
        assert(near(after.traits.resilience,record.resilience+(i==1 and .025 or 0))
            and near(after.traits.tolerance,record.tolerance+(i==2 and .025 or 0))
            and near(after.traits.efficiency,record.efficiency-(i<3 and .008 or 0)))
    end
    assert(E.Save.boundary_stamp(w)==stamp)
    print("CREATOR EVOLUTION PLATE",seed,region,file,stamp,"model indices, actual local body, unchanged terms")
end
return true
