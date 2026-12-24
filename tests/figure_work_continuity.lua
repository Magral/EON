local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local B=require "scripts.figure_biography"
local P=require "scripts.figure_personal_duties"
local H=require "scripts.house_duties"
local Scene=require "scripts.figure_duty_scene"

local function copy(t)
    if type(t)~="table" then return t end
    local o={};for k,v in pairs(t) do o[k]=copy(v) end;return o
end
local bundled=sys and sys.get_save_file and sys.get_config_int
if not bundled then
    local files={}
    sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,
        load=function(k)return copy(files[k] or {})end}
end
local function yes() return true end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function go(w,y)
    for i=1,1200 do
        if w.meta.year>=y then assert(w.meta.year==y);return w end
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
        if r.phase=="choice" and r.choice_kind=="creator" then
            assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.phase=="choice" and r.choice_kind=="community" then
            w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
        else assert(r.phase=="chapter" or r.phase=="limit") end
    end
    error("ordinary turn did not reach "..y)
end
local function reload(w,slot)
    slot=slot or 1
    assert(W.save(slot,w))
    local loaded=assert(W.load(slot))
    assert(stamp(loaded)==stamp(w))
    return loaded
end
local function quote(w,kind,dst)
    for _,q in ipairs(T.strategic_offers(w,11)) do
        if q.available and q.family==kind and (not dst or q.destination==dst) then return q end
    end
    error("ordinary project unavailable: "..kind)
end
local function choose(w,kind,actor,dst)
    local q=quote(w,kind,dst)
    local intent
    if actor then
        for _,k in ipairs(T.house_duty_candidates(w,q)) do
            if k.id==actor.id then intent={house=k.house_id,person=k.id};break end
        end
        assert(intent)
    end
    local next,receipt=T.support_project(w,q,yes,intent)
    assert(next and next.meta.year==w.meta.year and next.creator.influence==w.creator.influence-q.cost)
    assert((receipt.data.measure.house_duty~=nil)==(actor~=nil))
    return reload(next),receipt
end
local function actor(w) return assert(F.select(w,3,5)) end
local function report(w)
    local v=actor(w)
    local host={world=w,world_index=1}
    local before=stamp(w)
    local prose,site=B.read(host,v)
    local rows=P.rows(host,v)
    assert(stamp(w)==before)
    return prose,site,rows
end
local function entry(w,id)
    for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end
end
local function has(s,key) return s:find(key,1,true)~=nil end
local function room()
    local w=go(assert(W.new_standard(15050,true,true)),459)
    local v=actor(w)
    assert(v.person.id=="lineage.civilization_3.5" and v.person.parent_id=="lineage.civilization_3.2"
        and v.line.people[1].death_year==437 and v.line.people[v.parent].death_year==441
        and v.person.adult_year==433 and v.person.status=="resident")
    return w,v.person
end

local function test()
    local start,person=room()
    local original=stamp(start)
    local ready=reload(go(choose(start,"workshop_program"),461))
    local none="О делах этого жителя в Хронике нет подтверждённых записей."
    assert(report(ready)==none,"the completed course was communal, not an actor's deed")
    local craft=reload(go(choose(ready,"workshop_retool",person),462))
    local work,region,rows=report(craft)
    assert(region==11 and #rows==1 and rows[1].chapter_id==417 and rows[1].holder_id==person.id)
    assert(H.evidence(entry(craft,417)) and has(work,"В 461-м община закончила курс.")
        and has(work,"отвечал "..person.name) and not has(work,"металлург"))
    print("WORKSHOP PROSE",work)
    print("WORKSHOP SAVE",stamp(craft),rows[1].receipt_ref)

    local begin=choose(start,"partnership",person,12)
    local first=go(begin,460)
    assert(not has(report(first),"В оба года за поддержку обмена"),"one stage cannot imply the second")
    local trade=reload(go(first,461),2)
    local journey,where,deeds=report(trade)
    local signed=T.passage_rights(trade)
    assert(where==11 and #deeds==2 and #signed==0 and deeds[1].chapter_id==416 and deeds[2].chapter_id==413)
    assert(has(journey,"В 460-м прибыл первый груз пищи.") and has(journey,"Год спустя пришёл второй")
        and has(journey,"напряжение между обществами снова спало") and has(journey,"В оба года за поддержку обмена отвечал "..person.name)
        and not has(journey,"договор") and not has(journey,"передал"))
    print("EXCHANGE PROSE",journey)
    print("EXCHANGE SAVE",stamp(trade),deeds[2].receipt_ref,deeds[1].receipt_ref)
    assert(stamp(start)==original)

    local tv=actor(trade)
    local current=assert(P.document(trade,tv,deeds[1]))
    local arr=assert(Scene.read(trade,current))
    assert(arr.kind=="delivery" and arr.year==461 and arr.goods=="food" and arr.from.region.id==12 and arr.to.region.id==11,
        "an inbound delivery must not follow the outgoing project proposal")
    local first_pic=assert(Scene.read(trade,P.document(trade,tv,deeds[2])))
    assert(first_pic.year==460 and first_pic.from.region.id==12 and first_pic.to.region.id==11)
    local bands={}
    local function geography(_,region,x,y,width,height)
        assert(x>0 and y-height*.5>120 and width>100 and height>=45)
        bands[#bands+1]=region.id
        return true
    end
    for _,width in ipairs({960,1200}) do
        local texts={}
        local function text(_,x,y,s) if s then texts[s]=true end assert(x>0 and x<width and y>40 and y<540) end
        local host={world=trade,world_index=1}
        P.draw(host,tv,{width=width,height=540,margin=30},{index=1},deeds,
            {colors={},text=text,wrap=function() end,box=function() end,button=function() end,
                portrait=function(_,who,x,y,d,epoch,fit)
                    assert(who.person==tv.person and who.person.portrait.k==539596487
                        and epoch.year==461 and epoch.source==389 and fit.citizen and fit.h==219
                        and require("hybrid.figure_portrait").civic_image(who.line,who.person,epoch)=="citizen_filter_branch_bed")
                    return true
                end,habitat=geography})
        assert(texts["ЛИЧНАЯ ЗАПИСЬ · №416"] and texts["ОСНАСТКА ОБЩЕСТВА · НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"]
            and texts["РЕКОНСТРУКЦИЯ · ХРОНИКА №389 · 434 Г."] and texts["ЗА ЧТО ОТВЕЧАЛ"] and texts["ПИЩА"] and texts["ИЗ РЕГИОНА 12"] and texts["В РЕГИОН 11"]
            and texts["ПОСТАВКА · СХЕМА ПО ТЕКУЩЕЙ МЕСТНОСТИ"])
        assert(bands[#bands-1]==12 and bands[#bands]==11)
    end
    local bad_route=entry(trade,416).data.measure.route
    bad_route.goods="unknown"
    assert(not Scene.read(trade,current),"untyped cargo cannot receive a decorative good")
    bad_route.goods="food"
    bad_route.from_region=27
    assert(not Scene.read(trade,current),"foreign route cannot use the project initiative's site")
    bad_route.from_region=12
    local saved_region=trade.planet.map.regions[12]
    trade.planet.map.regions[12]=nil
    assert(not Scene.read(trade,current),"two genuine grounded endpoints are mandatory")
    trade.planet.map.regions[12]=saved_region
    trade.chronicle.entries[#trade.chronicle.entries+1]=copy(entry(trade,416))
    assert(not Scene.read(trade,current),"duplicate retained delivery is not art evidence")
    table.remove(trade.chronicle.entries)
    assert(stamp(trade)~=nil and Scene.read(trade,current))

    if bundled then
        -- Export only the two exact ordinary save states for the separate
        -- uninstrumented Defold binary; each run uses a throwaway home.
        local mode=sys.get_config_int("eon.fixture_story",1)
        assert(W.save(1,mode==1 and craft or trade))
        print("EON STORY FIXTURE READY",mode,mode==1 and craft.meta.year or trade.meta.year,
            person.id,mode==1 and stamp(craft) or stamp(trade))
        msg.post("@system:","exit",{code=0})
        return
    end

    local function course_fallback(c)
        local text,at,paid=report(c)
        assert(at==11 and #paid==1 and has(text,"отвечал "..person.name) and not has(text,"община закончила"))
    end
    for _,mode in ipairs({"missing course","changed place","duplicate course","foreign actor","future course","wrong course pointer"}) do
        local c=copy(craft)
        local journal=c.chronicle.strategic_projects.journal
        for i,j in ipairs(journal) do
            if j.ref=="project_1/strategic_finished/461" then
                if mode=="missing course" then table.remove(journal,i)
                elseif mode=="changed place" then j.data.town="settlement_99"
                elseif mode=="duplicate course" then table.insert(journal,i,copy(j))
                elseif mode=="foreign actor" then j.data.actor="civilization_20"
                elseif mode=="future course" then j.year=463;j.ref="project_1/strategic_finished/463"
                else entry(c,417).data.measure.school_program="some_other_course" end
                break
            end
        end
        course_fallback(c)
    end
    local no_receipt=copy(craft)
    for i,e in ipairs(no_receipt.chronicle.entries) do if e.id==417 then table.remove(no_receipt.chronicle.entries,i);break end end
    assert(report(no_receipt)==none,"a complete course or named assignment cannot substitute for a personal paid record")
    for _,mode in ipairs({"missing stage","misplaced cargo","different commodity"}) do
        local c=copy(trade)
        for i,e in ipairs(c.chronicle.entries) do if e.id==413 then
            if mode=="missing stage" then table.remove(c.chronicle.entries,i)
            elseif mode=="misplaced cargo" then e.data.measure.route.from_region=27
            else e.data.measure.route.goods="materials" end
            break
        end end
        local text,at,paid=report(c)
        assert(at==11 and #paid>=1 and has(text,person.name) and not has(text,"В оба года за поддержку обмена") and not has(text,"договор"))
    end
    print("PASS: ordinary confirmed course and two trade postings; loss, contradiction and owner-only attribution")
end
if bundled then return {run=test} end
test()
