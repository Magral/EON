local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local CivicTech=require "scripts.civic_technology_rules"
local Projects=require "scripts.strategic_projects"
local function copy(t)
 if type(t)~="table" then return t end
 local r={} for k,v in pairs(t) do r[k]=copy(v) end return r
end
local function persist()return true end
local function reply(w,r)
 if r.phase=="choice" and r.choice_kind=="creator" then
  assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.phase=="choice" and r.choice_kind=="community" then
  w=assert(T.resolve_community(w,r.choice_id,'delegate',persist))
 end
 return w
end
local function stop(w)
 local r=assert(T.start(w))
 local dates=0
 while r.phase=="seeking" do
  w,r=T.advance_detached(w,persist)
  assert(w,r)
  dates=dates+1;assert(dates<400)
 end
 return reply(w,r),r
end
local function founding(seed,expected)
 local w=assert(W.new_standard(seed,true,true))
 while #w.civilization.settlements==0 and w.meta.year<expected do
  local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w) end
 end
 local rn
 for i=1,5 do w,rn=stop(w) end
 assert(w.meta.year==expected)
 return w
end
local function select_project(w,r,key)
 for _,q in ipairs(T.strategic_offers(w,r)) do
  if q.family==key and q.available then return q end
 end
end

local function card(world,region,label)
    local C=require "scripts.project_choice_card"
    local Panel=require "scripts.strategic_project_panel"
    local items={}
    for _,q in ipairs(T.strategic_offers(world,region)) do items[#items+1]={flow="project",quote=q} end
    local stamp=assert(E.Save.boundary_stamp(world))
    local cards=C.cards(world,region,T.strategic_journal(world),T.passage_journal(world),items,T.running_projects(world,region))
    local selected
    for _,c in ipairs(cards) do if c.label==label then selected=c end end
    assert(selected,label)
    local lines={}
    for _,r in ipairs(selected.rows) do lines[#lines+1]=r.heading.." | "..r.body end
    for _,q in ipairs(selected.nexts) do lines[#lines+1]=q.heading.." | "..q.body end
    local old_gui,old_vmath=gui,vmath
    gui={set_size=function(node,size)node.size=size end,set_line_break=function()end}
    vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
    for _,width in ipairs{960,1200} do
        local s={world=world,world_index=1,selected_region=region,view="map",layer="biome",turn_clock=true,buttons={}}
        local buttons,words,shapes,footer
        local function draw()
            buttons,words,shapes,footer={},{},{},nil;s.buttons={}
            Panel.draw(s,{width=width,height=540,margin=17,side_left=654,side_width=280},{
                colors={},box=function()return {}end,text=function(_,x,y,line,scale)
                    assert(y>0 and y<540);words[#words+1]=line
                    local node={y=y,scale=scale};shapes[#shapes+1]=node;return node end,
                button=function(_,x,y,w,h,caption,action)
                    assert(y-h/2>=0 and y+h/2<=540);buttons[action]=true
                    if action=="projects_list" then footer=y+h/2 end
                    if action:match("^projects_choice_next_") then shapes[#shapes+1]={y=y,height=h} end
                    return {} end})
        end
        local function press(a) assert(Panel.action(s,a,function()error("read only")end)) end
        draw();press("projects_open");draw();assert(buttons.projects_choice_card);press("projects_choice_card");draw()
        for i=1,#cards do
            if table.concat(words,"|"):find(label,1,true) then break end
            assert(buttons.projects_choice_other);press("projects_choice_other");draw()
        end
        assert(table.concat(words,"|"):find(label,1,true))
        assert(footer)
        local min=540
        for _,n in ipairs(shapes) do
            local height=n.height or n.size and n.size[2]*n.scale or 12
            min=math.min(min,n.y-height/2-footer)
        end
        assert(min>=6,("choice card collides with footer (%g)"):format(min))
        if selected.nexts[1] then
            assert(buttons.projects_choice_next_1)
            press("projects_choice_next_1")
            assert(s.projects_sheet.quote and s.projects_sheet.quote.key==selected.nexts[1].key)
            assert(s.projects_sheet.quote.stamp==selected.nexts[1].stamp)
        end
        press("projects_list");press("projects_close")
        assert(s.world==world and E.Save.boundary_stamp(world)==stamp)
    end
    gui,vmath=old_gui,old_vmath
    local result=table.concat(lines,"\n")
    print("CHOICE CARD",world.meta.seed,world.meta.year,region,result);io.flush()
    return selected,result
end

local function record(w,family,kind)
    for _,event in ipairs(T.strategic_journal(w)) do
        if event.kind==kind and event.data.family==family then return event end
    end
end
local function native(w,actor)
    for _,event in ipairs(w.civilization.events) do
        if event.kind=="technology" and event.civilization_id==actor and event.detail=="Металлургия" then
            return event
        end
    end
end
local function run_until(w,predicate,max)
    for i=1,max do
        local r
        w,r=stop(w)
        local e=predicate(w)
        if e then return w,i,e end
    end
    error("no qualifying real turn")
end
local function equal(a,b)return math.abs(a-b)<1e-10 end
local specialized={tech_level=1,subsistence="aquatic"}
local sid,sname=CivicTech.native_outcome(specialized,CivicTech.next(specialized))
assert(sid=="managed_filtration" and sname==CivicTech.subsistence.aquatic.technology)
local cases={{87867631,150,95,174,175},{1466206,118,75,141,142}}
for _,item in ipairs(cases) do if not arg or not arg[1] or tonumber(arg[1])==item[1] then
    local seed,year,region,with_year,without_year=unpack(item)
    local base=founding(seed,year)
    local _,v=E.Civilization.region(base,region)
    local actor=v.id
    local program=assert(select_project(base,region,"workshop_program"))
    local w=assert(T.support_project(base,program,persist))
    w=stop(w)
    local before=E.Save.boundary_stamp(w)
    local q=assert(select_project(w,region,"workshop_retool"))
    local summary=card(w,region,"Практическая мастерская");assert(summary.nexts[1] and summary.nexts[1].key==q.key)
    assert(q.technology_target and q.technology_target.id==CivicTech.next(v).id and q.technology_target.fee==.10)
    local bad,reason=T.support_project(w,q,function() return false end)
    assert(not bad and reason=="strategic_save_failed" and E.Save.boundary_stamp(w)==before
        and not next(T.strategic_technology_preparations(w)))
    w=assert(T.support_project(w,q,persist))
    assert(w.meta.year==year+2 and not next(T.strategic_technology_preparations(w)))
    w=stop(w)
    local reserved=assert(T.strategic_technology_preparations(w)[actor])
    assert(w.meta.year==year+3 and reserved.start_year==w.meta.year and reserved.target.id==q.technology_target.id)
    assert(not record(w,"workshop_practical","strategic_finished"))
    local pruned=copy(w)
    local no_practice=copy(pruned)
    no_practice.chronicle.strategic_projects.applied[actor]=nil
    local compared,_,no_practice_native=run_until(no_practice,function(x)return native(x,actor) end,15)
    local ordinary,_,ordinary_native=run_until(copy(base),function(x)return native(x,actor) end,15)
    assert(ordinary_native.year==without_year and no_practice_native.year==without_year and native(compared,actor))
    local not_close=copy(pruned)
    local local_town,still=E.Civilization.region(not_close,region)
    local next_technology=CivicTech.next(still)
    still.knowledge=next_technology.knowledge-.225
    local stock=local_town.materials
    assert(not Projects.applied_training(not_close,still,not_close.meta.year+1,next_technology,.30,10))
    assert(local_town.materials==stock and T.strategic_technology_preparations(not_close)[actor])
    local improved,count,new=run_until(w,function(x)return record(x,"workshop_practical","strategic_finished") end,12)
    local o=assert(native(improved,actor))
    local m=new.data.measure.last
    assert(new.year==with_year and o.year==with_year and native(ordinary,actor).year>o.year and 2+count<=12)
    assert(m.native_opened and m.native_technology==q.technology_target.id and equal(m.material_before-m.material_after,.10)
      and equal(m.knowledge,m.ordinary_knowledge*.5) and m.knowledge_before<q.technology_target.knowledge
      and m.knowledge_after>=q.technology_target.knowledge)
    local linked
    for _,e in ipairs(improved.chronicle.entries) do
        if e.ref==new.ref then linked=e.related_id end
    end
    assert(linked and m.native_ref==o.ref and m.native_name==o.detail)
    local correct
    for _,e in ipairs(improved.chronicle.entries) do
        if e.id==linked then correct=e.ref==m.native_ref and e.kind=="technology" end
    end
    assert(correct and not next(T.strategic_technology_preparations(improved)))
    local View=require "scripts.chronicle_view"
    local native_view=assert(View.links(improved,linked))
    local applied,refu
    for _,e in ipairs(improved.chronicle.entries) do
        if e.ref==new.ref then applied=e
        elseif e.data and e.data.family=="workshop_retool" and e.data.id==m.project then refu=e end
    end
    assert(applied and refu)
    local all=improved.chronicle.entries
    local stamp=E.Save.boundary_stamp(improved)
    local from=assert(View.project_result(refu,all))
    local to=assert(View.project_result(applied,all))
    assert(from.applied_training==applied and from.body:find("Металлургия",1,true))
    assert(to.prepared_by==refu and to.technology_opening==native_view)
    local done,desc=card(improved,region,"Практическая мастерская")
    assert(#done.nexts==0 and desc:find("Металлургия",1,true) and desc:find("Не новый заказ",1,true))
    local damaged=copy(improved)
    for _,entry in ipairs(damaged.chronicle.entries) do
        if entry.ref==refu.ref then entry.data.measure.last.school_program="project_999" end
    end
    local C=require "scripts.project_choice_card"
    for _,c in ipairs(C.cards(damaged,region,T.strategic_journal(damaged),T.passage_journal(damaged),{},T.running_projects(damaged,region))) do
        assert(c.label~="Практическая мастерская")
    end
    local before,after=View.workshop_links(to,native_view)
    assert(before==refu and after==native_view)
    assert(select(2,View.workshop_links(from,nil))==applied)
    local Provenance=require "scripts.technology_provenance"
    local Readout=require "scripts.era_panel_readout"
    local select_actor
    for i,person in ipairs(Provenance.societies(improved)) do
        if person.id==actor then select_actor=i end
    end
    local society=assert(Provenance.societies(improved)[select_actor])
    local tech,label=Readout.mastered(society)
    assert(tech==m.native_technology and label==native_view.detail)
    local host={world=improved,world_index=1,view="technology",technology_selected=select_actor}
    assert(not Provenance.open(host),"cannot follow an undrawn effect")
    local evidence=assert(Provenance.target(host,society))
    assert(evidence.chapter==applied and evidence.opened==native_view and evidence.prepared==refu)
    host.technology_selected=0
    assert(not Provenance.open(host) and host.view=="technology","selection changed")
    host.technology_selected=select_actor
    host.world_index=2
    assert(not Provenance.open(host),"world slot changed")
    host.world_index=1
    assert(Provenance.open(host).chapter==applied)
    assert(host.view=="history" and host.history_event==applied.id and host.history_reading_site==applied.id)
    assert(Provenance.back_at(host,applied) and not Provenance.back_at(host,copy(applied)))
    host.history_event=native_view.id
    assert(Provenance.back_at(host,native_view) and Provenance.close(host)==actor)
    assert(host.view=="technology" and host.technology_selected==select_actor and not host.history_reading_site)
    assert(E.Save.boundary_stamp(improved)==stamp)
    local control_actor
    for _,v in ipairs(Provenance.societies(ordinary)) do if v.id==actor then control_actor=v end end
    assert(Readout.mastered(assert(control_actor))==tech and not Provenance.read(ordinary,control_actor))
    local damaged=copy(improved)
    local damaged_actor=assert(Provenance.societies(damaged)[select_actor])
    local entries=damaged.chronicle.entries
    for i=#entries,1,-1 do if entries[i].id==refu.id then table.remove(entries,i) end end
    assert(not Provenance.read(damaged,damaged_actor),"no unproven cause when the workshop receipt aged out")

    assert(not View.project_result(refu,{refu,applied}).applied_training)
    assert(not View.project_result(refu,{refu,copy(refu),applied,native_view}).applied_training)
    assert(not View.project_result(refu,{refu,applied,copy(applied),native_view}).applied_training)
    local bad_data={kind="strategic_finished",id=50000,data=23}
    assert(View.project_result(refu,{bad_data,refu,applied,native_view}).applied_training==applied)
    assert(View.project_result(applied,{bad_data,refu,applied,native_view}).prepared_by==refu)
    local false_retool=copy(refu)
    false_retool.data.measure.last.industry_after=false_retool.data.measure.last.industry_before
    assert(not View.project_result(false_retool,{false_retool,applied,native_view}))
    assert(not View.project_result(applied,{false_retool,applied,native_view}).prepared_by)
    for _,damage in ipairs({
        function(x) x.data.measure.last.project="project_999" end,
        function(x) x.data.measure.last.technology_target.id="other" end,
        function(x) x.data.measure.last.material_after=x.data.measure.last.material_before end,
        function(x) x.data.measure.last.native_opened=false end,
        function(x) x.related_id=linked+1 end,
    }) do
        local false_application=copy(applied);damage(false_application)
        assert(not View.project_result(refu,{refu,false_application,native_view}).applied_training)
    end
    assert(E.Save.boundary_stamp(improved)==stamp)
    local sys_backup=sys
    if not sys then
        local files={}
        sys={get_save_file=function(_,n)return "./"..n end,
            save=function(path,x)files[path]=copy(x);return true end,
            load=function(path)return copy(files[path] or {})end}
    end
    local slot="workshop-chain-"..seed
    assert(E.Save.save(improved,slot))
    local loaded=assert(E.Save.load(slot))
    assert(E.Save.boundary_stamp(loaded)==stamp)
    local again=View.links(loaded,refu.id)
    assert(View.project_result(again,loaded.chronicle.entries).applied_training.id==applied.id)
    sys=sys_backup
    print("WORKSHOP CHAIN",seed,refu.id,refu.year,applied.id,applied.year,native_view.id,native_view.detail)
    -- Controlled blocker cloned from the same natural state. Already-qualified
    -- knowledge bypasses preparation; the ordinary civic gate can still run.
    local fake=copy(pruned)
    local _,participant=E.Civilization.region(fake,region)
    participant.knowledge=q.technology_target.knowledge
    local bad=run_until(fake,function(x)return native(x,actor) end,12)
    local unused=assert(record(bad,"workshop_practical","strategic_preparation_ended"))
    assert(unused.data.measure.reason=="requirements_already_met" and unused.data.measure.materials==0
        and not record(bad,"workshop_practical","strategic_finished")
        and not next(T.strategic_technology_preparations(bad)))
    -- Old worlds do not have a writable project plan nor read-generated state.
    local old=copy(pruned)
    old.chronicle.strategic_projects=nil
    assert(not next(T.strategic_technology_preparations(old)) and #T.strategic_offers(old,region)==0
      and old.chronicle.strategic_projects==nil)
    print(("APPLIED A/B seed=%d field=%s r%d ordinary y%d → real civic gate y%d, strategic stop %d; practice %.8f (normal %.8f), paid %.2f materials; preexisting qualification and stale save no debit"):
        format(seed,m.native_technology,region,without_year,with_year,2+count,m.knowledge,m.ordinary_knowledge,m.materials))
end end
