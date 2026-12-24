local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Personal=require "scripts.figure_personal_duties"
local Scene=require "scripts.figure_duty_scene"
local Context=require "scripts.figure_settlement_context"
local Reader=require "scripts.figures_reader"
local T=require "scripts.civilization_turn"
local function dup(x)
    if type(x)~="table" then return x end
    local o={};for k,v in pairs(x) do o[k]=dup(v) end;return o
end
local Biography=require "scripts.figure_biography"
if not sys or not sys.get_save_file then
    local f={};sys={get_save_file=function(_,n)return n end,save=function(k,w)f[k]=dup(w);return true end,
        load=function(k)return dup(f[k] or {})end}
end
local function save(w) return Slots.save(1,w) end
local function yes() return true end
local function no() return false,"controlled_save_failure" end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function find(list,k,v)
    for _,q in ipairs(list) do if q[k]==v then return q end end
end
local function observe(w)
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local function season(w)
    local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state();observe(w)
end
local function resolve(w,r)
    if r.phase=="choice" then
        if r.choice_kind=="creator" then observe(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
    end
    return w
end
local function next_boundary(w,resolve_now)
    local r=assert(T.start(w))
    while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
    if resolve_now then w=resolve(w,r) end
    return w,r
end
local function until_year(w,y)
    for i=1,28 do
        if w.meta.year>=y then return w end
        w=next_boundary(w,true)
    end
    error("normal time did not advance to "..y)
end
local function get(w,r,f)
    return assert(find(T.strategic_offers(w,r),"family",f))
end
local function intent(a)
    return {house=a.house_id,person=a.id}
end

-- Real workshop, no forged actor, and an independently declined variant.
local craft=assert(Slots.new_standard(1466206,true,true))
while #craft.civilization.settlements==0 and craft.meta.year<118 do season(craft) end
for _=1,5 do craft=next_boundary(craft,true) end
craft=until_year(assert(T.support_project(craft,get(craft,75,"workshop_program"),yes)),120)
local q=get(craft,75,"workshop_retool")
local adult=assert(find(T.house_duty_candidates(craft,q),"id","lineage.civilization_1.4"))
local civic=assert(T.support_project(craft,q,yes))
local w=assert(T.support_project(craft,q,save,intent(adult)))
local choice=assert(find(T.house_duties(w,75)[1].handoffs,"target","lineage.civilization_1.8"))
w=assert(T.act_on_house_duty(w,choice,save))
local select_for=function(world, i) return assert(Reader.select(world,1,i)) end
local pending={world=w,world_index=1,figure_person=8}
assert(#Personal.rows(pending,select_for(w,8))==0
    and not Personal.action(pending,select_for(w,8),"figure_personal_open")
    and not Personal.house_summary(pending,select_for(w,8))
    and not Personal.house_action(pending,select_for(w,8),"figure_house_receipt_open"))
local ordinary=until_year(civic,121)
local ordinary_host={world=ordinary,world_index=1}
assert(#Personal.rows(ordinary_host,select_for(ordinary,8))==0
    and not Personal.house_summary(ordinary_host,select_for(ordinary,8)),
    "communal result must not become a house deed")
w=until_year(assert(Slots.load(1)),121)
local parent,v=select_for(w,4),select_for(w,8)
local before=stamp(w)
local self={world=w,world_index=1,figure_person=8}
assert(#Personal.rows(self,parent)==0 and not Personal.action(self,parent,"figure_personal_open"))
local alias={line=v.line,person={id=parent.person.id,name=v.person.name}}
assert(#Personal.rows(self,alias)==0,"using name instead of exact ID")
local house={world=w,world_index=1,figure_line=1,figure_person=4}
local recent=assert(Personal.house_summary(house,parent))
assert(recent.actor.person==v.person and recent.row.chapter_id==146 and recent.row.year==121
    and recent.label:find("расход: 0,2 ед.",1,true) and recent.label:find("Производство усилено",1,true))
assert(Personal.house_summary(house,v)==recent,"switching displayed person must reuse exact house archive")
assert(Personal.house_action(house,parent,"figure_house_receipt_open"))
assert(Personal.house_active(house,parent)==recent and not Personal.house_active(house,v))
house.world_index=2;assert(not Personal.house_active(house,parent));house.world_index=1
assert(Personal.house_action(house,parent,"figure_house_receipt_back"))
assert(house.figure_line==1 and house.figure_person==parent.person_index and not Personal.house_active(house,parent))
assert(#Context.snapshot(self,v.line).records==1,"separate communal record missing")
assert(Context.action(self,v,"figure_context_open") and not Personal.action(self,v,"figure_personal_open"))
assert(Context.action(self,v,"figure_context_back"))
assert(Personal.action(self,v,"figure_personal_open"))
assert(not Personal.active(self,parent) and not Personal.action(self,v,"figure_personal_older"))
local state,rows=Personal.active(self,v)
assert(rows and #rows==1 and rows[1].holder_id==v.person.id and rows[1].holder_name==v.person.name
    and rows[1].chapter_id==146 and rows[1].year==121)
local doc=assert(Personal.document(w,v,rows[1]))
assert(Biography.transfer(self,v,rows[1])==parent.person)
assert(not Biography.transfer(self,parent,rows[1]) and not Biography.transfer(self,alias,rows[1]))
local wrong_scope=dup(rows[1]);wrong_scope.scope="settlement"
assert(not Biography.transfer(self,v,wrong_scope))
local wrong_place=dup(rows[1]);wrong_place.region_id=76
assert(not Biography.transfer(self,v,wrong_place))
assert(doc.place and doc.place.region.id==75 and doc.did:find("переоснащение",1,true)
    and doc.effect:find("Производство общества усилилось",1,true)
    and not doc.effect:match("%d"),"personal facts and place must come from the paid work")
local Project=require "scripts.chronicle_project_result"
local entries=w.chronicle.entries
local paid,finish=find(entries,"id",146),find(entries,"id",147)
for _,e in ipairs({paid,finish}) do
    local actual,row=Personal.chapter(self,Project.read(e,entries))
    assert(actual and actual.person==v.person and row.chapter_id==paid.id)
end
local shadow=dup(finish);shadow.data.measure.last.house_work.society="different"
assert(not Personal.chapter(self,Project.read(shadow,entries)))
local duplicates={paid,dup(paid),finish}
assert(not Project.read(finish,duplicates).paid_entry)
local communal=find(ordinary.chronicle.entries,"kind","strategic_finished")
assert(not Personal.chapter({world=ordinary,world_index=1},Project.read(communal,ordinary.chronicle.entries)))
assert(not require("scripts.figure_biography").prior_stage(self,v,rows[1]),"handing over an unpaid workshop is not a prior paid stage")
local tampered=dup(rows[1]);tampered.receipt_ref="fake"
assert(not Personal.document(w,v,tampered) and not Personal.document(w,parent,rows[1]))
local scene=assert(Scene.read(w,doc))
assert(scene.kind=="workshop" and scene.region==75 and scene.year==121 and scene.from==nil)
local compact=dup(doc)
compact.paid_fact.compact_evidence=true
assert(not Scene.read(w,compact),"no embellished scene for a compact-only record")
local unverified=dup(doc)
assert(not Scene.read(w,unverified),"an equal but unattached record does not authorize painting")
local located=assert(find(w.civilization.settlements,"id",doc.paid_fact.data.town))
located.region_id=76
assert(not Scene.read(w,doc),"contradictory location")
located.region_id=75
w.meta.year=120
assert(not Scene.read(w,doc),"no future paid scene")
w.meta.year=121
w.chronicle.entries[#w.chronicle.entries+1]=dup(doc.paid_fact)
assert(not Scene.read(w,doc),"duplicate canonical receipt")
table.remove(w.chronicle.entries)
local site=w.planet.map.regions[75]
w.planet.map.regions[75]=nil
assert(not assert(Personal.document(w,v,rows[1])).place and not Scene.read(w,doc),"missing terrain cannot be guessed")
w.planet.map.regions[75]=site
for _,g in ipairs({{width=960,height=540,margin=30},{width=1200,height=540,margin=30}}) do
    local visible={}
    local ui={colors={},box=function()end,transfer=Biography.transfer,
        text=function(_,x,y,s)assert(x>=0 and x<=g.width and y>=0 and y<=g.height);visible[s]=true end,
        wrap=function(_,x,y,b,s)assert(x>=0 and y>90 and b<g.width);visible[s]=true end,
        button=function(_,x,y,b,h,s,action)assert(x>0 and y>0 and b<g.width and h>0);visible[s]=action end,
        portrait=function(_,who,x,y,d,epoch,fit)
            assert(who.person.id==v.person.id and x-d*.5>0 and y-d*.5>90 and d>=220)
            if fit.citizen then
                local R=require "hybrid.figure_portrait"
                assert(who.person.portrait.k==2127151570 and epoch.year==121 and epoch.source==133
                    and R.civic_image(who.line,who.person,epoch)=="citizen_filter_swimming_bed"
                    and fit.h==219 and fit.w>=300)
            end
            return true
        end,
        habitat=function(_,region,x,y,ww,hh)
            error("a workshop diagram must not paint a generic place or a literal workshop")
        end}
    Personal.draw(self,v,g,state,rows,ui)
    assert(visible["ЛИЧНЫЕ ДЕЛА"] and visible["К ПЕРСОНАЖУ"]=="figure_personal_back" and visible[doc.title]
        and visible["ЗА ЧТО ОТВЕЧАЛ"] and visible["ЧТО ИЗМЕНИЛОСЬ"] and visible["РЕГИОН 75 · СХЕМА РАБОТЫ"]
        and visible["МЕСТНЫЕ ЗАПАСЫ"] and visible["ОСНАЩЕНИЕ МАСТЕРСКОЙ"] and not visible["ЧТО СДЕЛАЛ"]
        and visible["КТО ПЕРЕДАЛ ДЕЛО: Ориэ"]
        and visible["ЛИЧНАЯ ЗАПИСЬ · №146"] and visible["ОСНАСТКА ОБЩЕСТВА · НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"]
        and visible["РЕКОНСТРУКЦИЯ · ХРОНИКА №133 · 114 Г."])
    -- A receipt without the canonical technology remains readable, but
    -- cannot acquire an illustrated wardrobe or a newer appearance.
    local source=assert(find(entries,"id",133))
    entries[#entries+1]=dup(source)
    visible={};Personal.draw(self,v,g,state,rows,ui)
    assert(not visible["ЛИЧНАЯ ЗАПИСЬ · №146"] and not visible["ОСНАСТКА ОБЩЕСТВА · НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"]
        and visible[doc.title] and visible["К ПЕРСОНАЖУ"]=="figure_personal_back")
    table.remove(entries)
    local missing={}
    for _,e in ipairs(entries) do
        if e.source=="civilization" and e.kind=="technology" and e.society_id==v.line.society_id then
            missing[e]=e.detail;e.detail="unknown technology"
        end
    end
    visible={};Personal.draw(self,v,g,state,rows,ui)
    assert(not visible["ОСНАСТКА ОБЩЕСТВА · НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"] and visible[doc.title])
    for e,detail in pairs(missing) do e.detail=detail end
    -- A compact-only payment does not acquire a new detailed scene.
    local compact_row=dup(rows[1]);compact_row.compact_evidence=true
    visible={};Personal.draw(self,v,g,state,{compact_row},ui)
    assert(not visible["ОСНАСТКА ОБЩЕСТВА · НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"] and visible[doc.title])
    -- A renderer rejecting the exact likeness cannot leave a provenance claim.
    local portrait=ui.portrait;ui.portrait=function()return nil end
    visible={};Personal.draw(self,v,g,state,rows,ui)
    assert(not visible["ОСНАСТКА ОБЩЕСТВА · НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"] and visible["ЛИЧНЫЙ ПОРТРЕТ НЕ СОХРАНИЛСЯ"])
    ui.portrait=portrait
end
self.world_index=2;assert(not Personal.active(self,v));self.world_index=1
assert(Personal.action(self,v,"figure_personal_back") and self.figure_person==8 and not self.figure_personal_duties)
local authored, place=Biography.read(self,v)
assert(place==75 and authored:find("Ориэ передал поручение",1,true)
    and authored:find("Нарош принял его",1,true) and authored:find("производство общества усилилось",1,true)
    and not authored:find("121",1,true))
assert(Biography.read(self,parent)==authored,"the transferor must not be made the performer")
local unknown=Biography.read(self,select_for(w,1))
assert(unknown=="О делах этого жителя в Хронике нет подтверждённых записей.")
assert(Biography.read(ordinary_host,select_for(ordinary,8))==unknown,"communal work is not a personal act")
assert(Biography.read(pending,select_for(pending.world,8))==unknown,"unpaid transfer is not a completed act")
local detached=dup(w)
for _,e in ipairs(detached.chronicle.strategic_projects.journal) do
    if e.kind=="strategic_duty_handoff" then e.data.town="foreign_town" end
end
local lost={world=detached,world_index=1}
local lost_actor=select_for(detached,8)
local own=Biography.read(lost,lost_actor)
assert(not Biography.transfer(lost,lost_actor,assert(Personal.rows(lost,lost_actor)[1])))
local unborn_stage=select_for(pending.world,8)
assert(not Biography.transfer(pending,unborn_stage,rows[1]),"a live transfer without paid work must not appear")
assert(own:find("отвечал Нарош",1,true) and not own:find("Ориэ",1,true))
assert(Biography.read(lost,select_for(detached,4))==unknown)
assert(stamp(w)==before)
local Bridge=require "scripts.figure_deed_outcome"
assert(not Bridge.read(w,paid),"paid retooling alone does not prove a later application")
local earlier=until_year(w,130)
assert(not Bridge.read(earlier,find(earlier.chronicle.entries,"id",paid.id)),
    "even years later a named paid work does not imply opening")
local later=until_year(earlier,141)
local verified=assert(find(later.chronicle.entries,"id",paid.id))
local practice=assert(Bridge.read(later,verified))
assert(practice.entry.id==187 and practice.entry.year==141 and practice.label=="К ПРИКЛАДНОЙ РАБОТЕ")
local applied=assert(Project.read(practice.entry,later.chronicle.entries))
assert(applied.technology_opening.detail=="Металлургия" and not applied.paid_entry,
    "later institutional work does not become the person's second deed")
local actor=select_for(later,8)
local host={world=later,world_index=1,figure_line=1,figure_person=8,view="history",turn_clock=true}
assert(Personal.action(host,actor,"figure_personal_open"))
local source_state=host.figure_personal_duties
local later_before=stamp(later)
assert(Bridge.open(host)==practice.entry and not host.figure_line and host.history_reading_site==practice.entry.id)
assert(not require("scripts.civilization_turn_ui").can_continue_chapter(host))
host.world_index=2
assert(not Bridge.close(host),"not another slot")
host.world_index=1
local back=assert(Bridge.close(host))
assert(back.actor==actor.person.id and host.figure_line==1 and host.figure_person==8
    and host.figure_personal_duties==source_state and not host.history_event
    and select(2,Personal.active(host,actor))[source_state.index].chapter_id==paid.id)
assert(stamp(later)==later_before)
local bad=dup(later)
local broken=assert(find(bad.chronicle.entries,"id",paid.id))
broken.data.measure.industry_added=broken.data.measure.industry_added+.01
assert(not Bridge.read(bad,broken),"mismatched payment must not be joined to a true opening")
print("PERSONAL WORKSHOP OUTCOME",later.meta.seed,paid.id,practice.entry.id,actor.person.id,applied.technology_opening.detail)
print("EON PERSONAL DUTIES",w.meta.seed,w.meta.year,v.person.id,rows[1].chapter_id,"owner only, separate from settlement, return/no save write")
if sys.get_application_path then assert(Slots.save(1,w)) end
