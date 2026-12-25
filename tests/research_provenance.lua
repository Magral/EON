local inspect=...
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local P=require "scripts.research_provenance"
local View=require "scripts.chronicle_project_result"

local function copy(t)
    if type(t)~="table" then return t end
    local v={} for k,x in pairs(t) do v[k]=copy(x) end return v
end
local function yes() return true end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function has(w,r,family,other)
    for _,q in ipairs(T.strategic_offers(w,r)) do
        if q.family==family and q.available and (not other or q.destination==other) then return q end
    end
end
local function item(w,id,kind)
    for _,e in ipairs(T.strategic_journal(w)) do
        if e.data.id==id and e.kind==kind then return e end
    end
end
local function chapter(w,id)
    for _,e in ipairs(w.chronicle.entries) do
        if e.source=="strategy" and e.kind=="strategic_finished" and e.data.id==id then return e end
    end
end
local function observe(w)
    assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
end
local function decide(w,r)
    if r.phase=="choice" and r.choice_kind=="creator" then observe(w)
    elseif r.phase=="choice" and r.choice_kind=="community" then
        local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes))
    else assert(r.phase~="outcome") end
    return w
end
local function next(w)
    local r=assert(T.start(w))
    while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
    return decide(w,r)
end
local function until_year(w,year)
    local r=assert(T.start(w))
    while w.meta.year<year do
        if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r)
        else w=decide(w,r);r=assert(T.start(w)) end
    end
    assert(w.meta.year==year)
    return w
end
local function prelude(seed,year)
    local w=assert(W.new_standard(seed,true,true))
    while w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then observe(w) end
    end
    return w
end
local function roundtrip(w)
    local sys_backup=sys
    if not sys or not sys.get_save_file then
        local files={}
        sys={get_save_file=function(_,n)return "./"..n end,
            save=function(path,x)files[path]=copy(x);return true end,
            load=function(path)return copy(files[path] or {})end}
    end
    local key="research-provenance-test-"..tostring(w.meta.seed)
    local stamp=assert(E.Save.boundary_stamp(w))
    assert(E.Save.save(w,key))
    local z=assert(E.Save.load(key))
    sys=sys_backup
    assert(E.Save.boundary_stamp(z)==stamp)
    return z
end
-- Exercise the ordinary map Projects button and its normal confirmation
-- from the exact world that offered the paid transfer; reading cannot save.
local function verify_project_entry(w,region,quote,origin)
    local Panel=require "scripts.strategic_project_panel"
    local old_gui,old_vmath=gui,vmath
    gui={set_size=function(node,size)node.size=size end,set_line_break=function()end}
    vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
    local function draw(host,width)
        local g={width=width,height=540,margin=18,side_width=width==960 and 268 or 326}
        g.side_left=width-g.side_width-18
        local buttons,words,active,shapes,footer={},{},{},{},nil
        host.buttons={}
        Panel.draw(host,g,{
            box=function()return {}end,colors={},
            text=function(_,x,y,v,scale)
                local node={y=y,scale=scale};shapes[#shapes+1]=node
                words[#words+1]=v;return node end,
            button=function(_,x,y,w,h,label,id,primary)
                buttons[id],active[id]=label,primary==true
                if id=="projects_list" then footer=y+h/2 end
                if id:match("^projects_choice_next_") then shapes[#shapes+1]={y=y,height=h} end
            end,
        })
        if host.projects_sheet and host.projects_sheet.choice_card_open then
            assert(footer)
            for _,n in ipairs(shapes) do
                local height=n.height or n.size and n.size[2]*n.scale or 12
                assert(n.y-height/2-footer>=6)
            end
        end
        return buttons,table.concat(words," | "),active
    end
    local function host(world)
        return {world=world,world_index=1,selected_region=region,view="map",layer="biome",turn_clock=true,
            pixel_paint={cam={mode="orbit"}}}
    end
    local function press(s,action)
        assert(Panel.action(s,action,function()error("reading must not save")end))
    end
    local stamp=E.Save.boundary_stamp(w)
    for _,width in ipairs({1200,960}) do
        local h=host(w)
        local nav,_,active=draw(h,width)
        assert(active.projects_open and (nav.projects_open=="ПЕРЕДАЧА ЗНАНИЙ" or nav.projects_open=="ЗНАНИЯ  •"))
        press(h,"projects_open")
        draw(h,width)
        assert(draw(h,width).projects_choice_card)
        press(h,"projects_choice_card")
        local nav,body=draw(h,width)
        for i=1,3 do
            if body:find("Исследование и передача знаний",1,true) then break end
            assert(nav.projects_choice_other);press(h,"projects_choice_other");nav,body=draw(h,width)
        end
        assert(body:find("Исследование и передача знаний",1,true) and nav.projects_choice_next_1)
        press(h,"projects_choice_next_1")
        assert(h.projects_sheet.quote.family=="dissemination" and h.projects_sheet.quote.field==quote.field)
        assert(h.projects_sheet.quote.stamp==quote.stamp and E.Save.boundary_stamp(w)==stamp)
        press(h,"projects_list")
        h.projects_sheet.page=1;draw(h,width)
        local picked
        for i,row in ipairs(h.projects_sheet.visible) do
            if row.funded and row.quote.key==quote.key then picked=i end
        end
        assert(picked and picked<=2)
        press(h,"projects_pick_"..picked)
        assert(h.projects_sheet.quote.key==quote.key and h.projects_sheet.quote.stamp==quote.stamp)
        local detail,words=draw(h,width)
        assert(detail.projects_confirm and detail.projects_confirm:find("6 ЭХО",1,true)
            and words:find(("Исследование %d-го года открыло передачу"):format(origin.year),1,true)
            and words:find(("поселение региона %d"):format(quote.destination),1,true))
        press(h,"projects_list")
        assert(not h.projects_sheet.quote and draw(h,width).projects_close)
        press(h,"projects_close")
        assert(h.world==w and E.Save.boundary_stamp(w)==stamp)
    end
    local legacy=copy(w)
    E.Civilization.region(legacy,region).science.funded_origins=nil
    assert(has(legacy,region,"dissemination",quote.destination))
    local old,_,old_active=draw(host(legacy),1200)
    assert(old.projects_open=="ПРОЕКТЫ" and old_active.projects_open==false)
    local poor=copy(w)
    poor.creator.influence=0
    local empty,_,empty_active=draw(host(poor),1200)
    assert(empty.projects_open=="ПРОЕКТЫ" and empty_active.projects_open==false)
    local expired=host(copy(w));draw(expired,1200)
    expired.world.creator.influence=0
    press(expired,"projects_open")
    draw(expired,1200)
    assert(expired.projects_sheet and not expired.projects_sheet.quote)
    for _,row in ipairs(expired.projects_sheet.visible) do assert(not row.funded) end
    gui,vmath=old_gui,old_vmath
    print("FUNDED NEXT ACTION",w.meta.seed,w.meta.year,quote.region,quote.destination,quote.field,origin.year,quote.key,stamp)
end
local function choice_summary(w,r)
    local C=require "scripts.project_choice_card"
    local items={}
    for _,q in ipairs(T.strategic_offers(w,r)) do items[#items+1]={flow="project",quote=q} end
    for _,c in ipairs(C.cards(w,r,T.strategic_journal(w),T.passage_journal(w),items,T.running_projects(w,r))) do
        if c.label=="Исследование и передача знаний" then return c end
    end
end
local function project_projection(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do
        if k~="research_source" and k~="funded_origins" and k~="funded_access_opened" then out[k]=project_projection(v) end
    end
    return out
end

local function one(seed,first,train,src,dst,offer,done,field,source_id,child_id,knowledge,test_edges)
    local w=prelude(seed,first)
    local q
    while w.meta.year<=train do w=next(w);q=has(w,src,"research");if q then break end end
    assert(q and w.meta.year==train and q.field==field)
    local original=assert(E.Save.boundary_stamp(w))
    local granted,author=assert(T.support_project(w,q,yes))
    assert(granted.meta.year==train and near(w.creator.influence-granted.creator.influence,10))
    assert(E.Save.boundary_stamp(w)==original)
    if test_edges then
        local failed=copy(granted)
        E.Civilization.region(failed,src).science.knowledge=12
        failed=until_year(failed,train+3)
        assert(item(failed,author.data.id,"strategic_failed") and not item(failed,author.data.id,"strategic_finished"))
        local expired
        for _,e in ipairs(failed.chronicle.entries) do
            if e.kind=="strategic_failed" and e.data.id==author.data.id then expired=e;break end
        end
        assert(expired and expired.data.measure.reason=="deadline" and not View.read(expired))
        local science=E.Civilization.region(failed,src).science
        assert(not science.funded_origins and not (science.funded_fields or {})[field])
    end
    local r
    repeat
        granted=next(granted)
        r=has(granted,src,"dissemination",dst)
    until (r and granted.meta.year>=offer) or granted.meta.year>offer
    assert(r and granted.meta.year==offer and r.actor~=r.partner and r.field==field)
    local completed=assert(item(granted,author.data.id,"strategic_finished"))
    assert(completed.data.measure.funded_access_opened and completed.year==train+2
        and completed.data.town==q.town and r.town==q.town)
    granted=roundtrip(granted)
    local source=assert(P.for_transfer(E.Civilization.region(granted,src),field,offer))
    assert(source.ref==completed.ref and source.family=="research" and source.town==r.town)
    verify_project_entry(granted,src,r,source)
    local summary=assert(choice_summary(granted,src));assert(summary.nexts[1])
    print("STUDY CARD QUOTE",seed,granted.meta.year,summary.nexts[1].heading,summary.nexts[1].body)
    local prior=assert(E.Save.boundary_stamp(granted))
    local forbidden,error_reason=T.support_project(granted,r,function()return false end)
    assert(not forbidden and error_reason=="strategic_save_failed" and E.Save.boundary_stamp(granted)==prior)
    local funded,transfer=assert(T.support_project(granted,r,yes))
    assert(funded.meta.year==offer and near(granted.creator.influence-funded.creator.influence,6) and transfer.data.measure.research_source==nil)
    funded=until_year(funded,done)
    local result=assert(item(funded,transfer.data.id,"strategic_finished"))
    local learned=result.data.measure.last
    assert(near(learned.knowledge,knowledge) and near(learned.materials,.05))
    assert(learned.research_source.ref==completed.ref and result.data.other==r.other)
    funded=roundtrip(funded)
    local a,b=assert(chapter(funded,author.data.id)),assert(chapter(funded,transfer.data.id))
    assert(a.id==source_id and b.id==child_id and not b.related_id)
    local chapter_result=assert(View.read(a,funded.chronicle.entries))
    assert(chapter_result.title=="Исследование завершилось" and not chapter_result.recipient
        and not chapter_result.research_source and chapter_result.body:find("оба этапа исследования",1,true)
        and chapter_result.body:find("0,16 ед. местных материалов",1,true)
        and chapter_result.body:find("для передачи нужно отдельное решение",1,true)
        and not chapter_result.body:find("открыли технологию",1,true))
    print("FUNDED CHAPTER",seed,a.id,a.year,chapter_result.body)
    assert(P.witness(b).ref==a.ref and P.source_chapter(b,funded.chronicle.entries)==a)
    local read=assert(P.transfer(b))
    assert(read.from.town==r.town and read.from.actor==r.actor and read.from.region==src
        and read.to.town==r.other and read.to.actor==r.partner and read.to.region==dst
        and read.field==field and near(read.knowledge,knowledge) and near(read.materials,.05))
    local result=assert(choice_summary(funded,src))
    local words={}
    for _,v in ipairs(result.rows) do words[#words+1]=v.heading.." | "..v.body end
    local lines=table.concat(words,"\n")
    assert(lines:find("ПЕРЕДАЧА СОСТОЯЛАСЬ",1,true) and lines:find("Регион "..dst,1,true))
    print("STUDY CARD",seed,funded.meta.year,lines);io.flush()
    local further=has(funded,src,"dissemination")
    if result.nexts[1] and further then
        local active_origin=assert(P.for_transfer(E.Civilization.region(funded,src),field,funded.meta.year))
        verify_project_entry(funded,src,further,active_origin)
    end
    local corrupt=copy(funded)
    local transfer_chapter=assert(chapter(corrupt,transfer.data.id))
    transfer_chapter.data.measure.last.research_source=nil
    local guarded=assert(choice_summary(corrupt,src))
    for _,v in ipairs(guarded.rows) do assert(not v.heading:find("ПЕРЕДАЧА СОСТОЯЛАСЬ",1,true)) end
    local cut_raw=copy(funded)
    for i=#cut_raw.chronicle.strategic_projects.journal,1,-1 do
        if cut_raw.chronicle.strategic_projects.journal[i].data.id==author.data.id then
            table.remove(cut_raw.chronicle.strategic_projects.journal,i)
        end
    end
    assert(P.source_chapter(b,cut_raw.chronicle.entries).id==a.id)
    for i=#cut_raw.chronicle.entries,1,-1 do
        if cut_raw.chronicle.entries[i].id==a.id then table.remove(cut_raw.chronicle.entries,i) end
    end
    assert(P.witness(b) and not P.source_chapter(b,cut_raw.chronicle.entries))
    print("FUNDED SOURCE",seed,a.id,a.ref,b.id,b.ref,learned.research_source.town,
        learned.research_source.actor,learned.research_source.field,learned.knowledge)

    if type(inspect)=="function" then inspect(funded,b,"shared")end
    if not test_edges then return end
    local no_access=copy(a);no_access.data.measure.funded_access_opened=nil
    assert(not assert(View.read(no_access)).body:find("поделиться",1,true))
    local damaged=copy(a);damaged.data.measure.last=nil
    assert(not View.read(damaged))
    damaged=copy(a);damaged.data.measure.knowledge=damaged.data.measure.last.knowledge
    assert(not View.read(damaged))
    damaged=copy(a);damaged.data.measure.materials=damaged.data.measure.last.materials
    assert(not View.read(damaged))
    damaged=copy(a);damaged.data.completed=1
    assert(not View.read(damaged))
    damaged=copy(a);damaged.data.destination=336
    assert(not View.read(damaged))
    local stale=copy(b);stale.data.measure.last.research_source.model="unknown"
    assert(not P.witness(stale))
    stale=copy(b);stale.data.measure.last.research_source.actor=b.data.partner
    assert(not P.witness(stale))
    assert(not P.source_chapter(b,{a,copy(a),b}))
    stale=copy(b);stale.id=a.id
    assert(not P.source_chapter(b,{a,stale,b}))
    stale=copy(a);stale.data.measure.funded_access_opened=nil
    assert(not P.source_chapter(b,{stale,b}))
    stale=copy(a);stale.data.actor=b.data.partner
    assert(not P.source_chapter(b,{stale,b}))
    stale=copy(a);stale.ref=a.ref.."/wrong";stale.id=a.id+1
    assert(not P.source_chapter(b,{a,stale,b}))
    local donor=copy(E.Civilization.region(granted,src))
    donor.science.focus=field=="energy" and "biology" or "energy"
    assert(P.for_transfer(donor,field,offer).ref==completed.ref)
    donor.civilization_id=r.partner;assert(not P.for_transfer(donor,field,offer))
    donor.civilization_id=r.actor;donor.id="settlement_999"
    assert(not P.for_transfer(donor,field,offer))
    donor.id=r.town;donor.science.funded_origins[donor.science.focus]=source
    assert(not P.for_transfer(donor,field,offer))

    local legacy=copy(granted)
    local town=E.Civilization.region(legacy,src)
    town.science.funded_origins=nil
    assert(town.science.funded_fields[field]==true and not P.for_transfer(town,field,offer))
    assert(not has(legacy,src,"research") or has(legacy,src,"research").field~=field)
    local legacy_q=assert(has(legacy,src,"dissemination",dst))
    assert(legacy_q.key==r.key and legacy_q.cost==r.cost and legacy_q.materials==r.materials)
    local n,rr=assert(T.support_project(legacy,legacy_q,yes))
    n=until_year(n,done)
    local ordinary=assert(item(n,rr.data.id,"strategic_finished"))
    local old_chapter=assert(chapter(n,rr.data.id))
    assert(not ordinary.data.measure.last.research_source and not P.witness(old_chapter))
    assert(near(P.transfer(old_chapter).knowledge,knowledge))
    assert(near(ordinary.data.measure.last.knowledge,knowledge) and near(ordinary.data.measure.last.materials,.05))
    assert(E.Save.boundary_stamp(project_projection(n))==E.Save.boundary_stamp(project_projection(funded)))
    print("LEGACY same result, prices, clock, resources and checksum after dropping only new evidence")
end

one(69651375,188,189,51,52,319,320,"biology",166,338,.047095999828506,true)
one(3874973,170,171,101,100,434,435,"information",225,598,.05376,false)
