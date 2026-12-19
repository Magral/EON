local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Style=require "scripts.figure_epoch_style"
local Personal=require "scripts.figure_personal_duties"
local Reader=require "scripts.figures_reader"
local T=require "scripts.civilization_turn"
local Archive=require "scripts.figure_evidence_archive"
local Biography=require "scripts.figure_biography"
local Projects=require "scripts.strategic_projects"
local function copy(t) if type(t)~="table" then return t end local o={} for k,v in pairs(t) do o[k]=copy(v) end return o end
if not (sys and sys.get_save_file and sys.save and sys.load) then
    local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k] or {})end}
end
local function season(w)
    local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local function seek(w,y) while w.meta.year<y do season(w) end end
local function untilseq(w,n) while w.chronicle.sequence<n and w.meta.year<800 do season(w) end;assert(w.chronicle.sequence>=n) end
local function save(w) return Slots.save(1,w) end
local function round(w,expected_base)
    assert(save(w));local x=assert(Slots.load(1))
    local stamp=assert(E.Save.boundary_stamp(x))
    assert(stamp==E.Save.boundary_stamp(w))
    local legacy=assert(E.Save.boundary_stamp(x,"figure_evidence"))
    if os.getenv("EON_RETENTION_AB")=="1" then assert(legacy==expected_base,legacy.." != "..expected_base) end
    return x
end
local function check(w,paid)
    local l=w.civilization.figures.lines[1];local v=Reader.select(w,1,paid and 8 or 1)
    if paid then
        local rows=Personal.rows({world=w,world_index=1},v)
        assert(#rows==1 and rows[1].chapter_id==146 and rows[1].receipt_ref=="project_2/strategic_work/121")
        local doc=assert(Personal.document(w,v,rows[1]))
        assert(doc.materials==.2 and doc.industry>0 and doc.place.region.id==75)
        assert(not Personal.document(w,Reader.select(w,1,4),rows[1]))
        return rows[1].compact_evidence
    else
        local h=Style.history(w,l,v.person)
        assert(v.person.portrait.k==1931601191 and #h==2)
        assert(h[1].event_id==82 and h[1].year==128 and h[1].outfit.kit==1)
        assert(h[2].event_id==100 and h[2].year==147 and h[2].outfit.kit==2)
        assert(Style.date(w,l,v.person,82).id==82)
        assert(Style.resolve(w,l,v.person,h[2].when).source==100)
    end
end
local function count(w)
    local epochs,paid=0,0
    for _,g in pairs(w.chronicle.figure_evidence.societies) do
        for _ in pairs(g.epochs) do epochs=epochs+1 end
        paid=paid+#g.paid
    end
    return epochs,paid
end
local function full(w,id) for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end end
local function idcount(w,sid,id)
    local n=0
    for e in Archive.reader(w,sid,true,true) do if e.id==id then n=n+1 end end
    return n
end
local function check_legacy(w,paid)
    local old=copy(w);old.chronicle.figure_evidence=nil
    assert(Slots.save(2,old));old=assert(Slots.load(2))
    local v=Reader.select(old,1,paid and 8 or 1)
    assert(not old.chronicle.figure_evidence)
    assert(paid and #Personal.rows({world=old},v)==0 or not paid and #Style.history(old,v.line,v.person)==0)
    assert(not old.chronicle.figure_evidence,"reading old saves must not infer the missing past")
end
local function plant()
    local w=assert(Slots.new_standard(87867631,true,true));seek(w,148);w=round(w,"07399a22")
    assert(not w.chronicle.figure_evidence and full(w,82) and full(w,100));check(w)
    untilseq(w,466);w=round(w,"1b2fbbf8");assert(not full(w,82) and full(w,100));check(w)
    local sid=w.civilization.figures.lines[1].society_id
    assert(idcount(w,sid,82)==1 and idcount(w,sid,100)==1)
    print("RETAIN MIXED",w.meta.year,w.chronicle.sequence,count(w))
    untilseq(w,484);w=round(w,"69b5fa8d");assert(not full(w,82) and not full(w,100));check(w)
    assert(#w.chronicle.entries==384 and idcount(w,sid,82)==1 and idcount(w,sid,100)==1)
    print("RETAIN BOTH",w.meta.year,w.chronicle.sequence,count(w));check_legacy(w,false)
    return w
end
-- Exercise real accepted player quotes until the 128-entry journal rolls
-- over. No injected events, cursor advancing or direct changes to stocks.
local function roll_journal(w)
    local year=-1
    while w.meta.year<180 do
        if w.meta.year~=year then
            year=w.meta.year
            local regions={}
            for r in pairs(T.available_plan_regions(w)) do regions[#regions+1]=r end
            table.sort(regions)
            local tasks=0
            for _,r in ipairs(regions) do
                for _,q in ipairs(T.strategic_offers(w,r)) do
                    if q.available then
                        local next_w=T.support_project(w,q,function() return true end)
                        if next_w then w=next_w;tasks=tasks+1 end
                        break
                    end
                end
                if tasks>=3 then break end
            end
        end
        local rows=Projects.journal(w)
        if #rows==Projects.MAX_JOURNAL then
            local present=false
            for _,e in ipairs(rows) do if e.ref=="project_2/strategic_duty_handoff/120" then present=true;break end end
            if not present then return w end
        end
        season(w)
    end
    error("ordinary strategic journal did not turn over")
end
local function biography(w)
    local person=assert(Reader.select(w,1,8))
    local host={world=w,world_index=1}
    local row=assert(Personal.rows(host,person)[1])
    local from=Biography.transfer(host,person,row)
    return Biography.read(host,person),from and from.id
end
local function keep_handoff(w)
    assert(biography(w):find("Ориэ передал",1,true))
    local late=roll_journal(copy(w))
    local sid=late.civilization.figures.lines[1].society_id
    assert(full(late,146) and idcount(late,sid,146)==1)
    assert(biography(late):find("Ориэ передал",1,true))
    assert(select(2,biography(late))=="lineage.civilization_1.4")
    local packed=assert(late.chronicle.figure_evidence.societies[sid].paid[1])
    assert(packed.i==146 and packed.x.from=="lineage.civilization_1.4" and packed.x.year==120)
    -- Remains the same after the full paid chapter is naturally evicted too.
    untilseq(late,531)
    assert(save(late));late=assert(Slots.load(1))
    assert(not full(late,146) and not full(late,147) and idcount(late,sid,146)==1)
    local seal=E.Save.boundary_stamp(late)
    assert(biography(late):find("Ориэ передал",1,true) and E.Save.boundary_stamp(late)==seal)
    assert(select(2,biography(late))=="lineage.civilization_1.4")
    for _,x in ipairs({{from="lineage.civilization_2.4",year=120},{from="lineage.civilization_1.4",year=122}}) do
        local damaged=copy(late)
        damaged.chronicle.figure_evidence.societies[sid].paid[1].x=x
        local text,transfer=biography(damaged)
        assert(not transfer and text:find("Нарош",1,true) and not text:find("передал",1,true))
    end
    local old=copy(late)
    old.chronicle.figure_evidence.societies[sid].paid[1].x=nil
    assert(not biography(old):find("передал",1,true) and not select(2,biography(old)),
        "older compact row must not recover an absent handoff")
    print("RETAIN HANDOFF",late.meta.year,late.chronicle.sequence,"both retention boundaries, bad owners/dates, no read mutation")
end
local function craft()
    local function yes() return true end
    local function find(l,k,v) for _,x in ipairs(l) do if x[k]==v then return x end end end
    local function advance(w)
        local r=assert(T.start(w));while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
        if r.phase=="choice" and r.choice_kind=="creator" then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
        elseif r.phase=="choice" and r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
        return w
    end
    local w=assert(Slots.new_standard(1466206,true,true))
    while #w.civilization.settlements==0 and w.meta.year<118 do season(w) end
    for i=1,5 do w=advance(w) end
    w=assert(T.support_project(w,find(T.strategic_offers(w,75),"family","workshop_program"),yes))
    while w.meta.year<120 do w=advance(w) end
    local q=find(T.strategic_offers(w,75),"family","workshop_retool")
    local adult=find(T.house_duty_candidates(w,q),"id","lineage.civilization_1.4")
    w=assert(T.support_project(w,q,save,{house=adult.house_id,person=adult.id}))
    local h=find(T.house_duties(w,75)[1].handoffs,"target","lineage.civilization_1.8")
    w=assert(T.act_on_house_duty(w,h,save));w=assert(Slots.load(1))
    while w.meta.year<121 do w=advance(w) end
    w=round(w,"124d4af0");assert(not check(w,true));keep_handoff(w)
    untilseq(w,530);w=round(w,"31c10322");assert(not full(w,146) and not full(w,147));assert(check(w,true))
    local sid=w.civilization.figures.lines[1].society_id
    assert(idcount(w,sid,146)==1 and idcount(w,sid,147)==0 and idcount(w,"unknown",146)==0)
    print("RETAIN NAROSH",w.meta.year,w.chronicle.sequence,count(w));check_legacy(w,true)
    return w
end
if ...==nil then plant();craft() end
return {plant=plant,craft=craft}
