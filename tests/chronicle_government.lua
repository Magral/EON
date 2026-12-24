-- Two standard worlds, authentic governance transitions, ordinary turns at the
-- institutional boundary. No fabricated officeholders or counterfactual causes.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local V=require "scripts.chronicle_view"
local R=require "scripts.chronicle_government"
local function copy(t)
    if type(t)~="table" then return t end
    local x={};for k,v in pairs(t) do x[k]=copy(v) end;return x
end
local files={}
sys={get_save_file=function(_,n)return n end,
    save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k])end}
local function save() return true end
local function run(q)
    local w=assert(W.new_standard(q.seed,true,true))
    local function choose()
        local e=assert(w.creator.pending)
        if not (q.conserve and E.Creator.choose(w,e.id,"conserve")) then
            assert(E.Creator.choose(w,e.id,"observe"))
        end
        E.Chronicle.collect(w)
    end
    while w.meta.year<q.warm do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then choose() end
    end
    local r=assert(T.start(w))
    while w.meta.year<q.stop do
        if r.phase=="seeking" then w,r=T.advance_detached(w,save);assert(w,r)
        else
            if r.phase=="choice" and r.choice_kind=="creator" then choose()
            elseif r.phase=="choice" and r.choice_kind=="community" then
                w=assert(T.resolve_community(w,r.choice_id,"delegate",save))
            else assert(r.phase=="chapter" or r.phase=="quiet" or r.phase=="limit",r.phase) end
            r=assert(T.start(w))
        end
    end
    local function event(w,id)
        for i,x in ipairs(w.chronicle.entries) do if x.id==id then return x,i end end
    end
    local start,last=assert(event(w,q.start)),assert(event(w,q.last))
    local stable=assert(E.Save.boundary_stamp(w))
    local start_text=assert(R.read(w,start))
    assert(start_text==V.detail(start,w) and start_text:find(q.future,1,true))
    local end_text=assert(R.read(w,last));assert(end_text==V.detail(last,w))
    assert(end_text:find(q.elapsed,1,true))
    if q.change then
        local change=assert(event(w,q.change));local b=assert(R.read(w,change))
        assert(b==V.detail(change,w) and b:find("Через 8 лет порядок",1,true))
        print("EON REPUBLIC LATER",q.seed,change.id,change.year,b)
    end
    assert(W.save(1,w));local reread=assert(W.load(1))
    assert(stable==assert(E.Save.boundary_stamp(w)) and stable==assert(E.Save.boundary_stamp(reread)))
    assert(V.detail(event(reread,q.start),reread)==start_text and V.detail(event(reread,q.last),reread)==end_text)
    -- Same dates in another polity can't stand in for the missing actor.
    local changes={
     function(z,n) n.detail="Совет старейшин → Наследственная монархия" end,
     function(z,n) n.society_id="civilization_unrelated" end,
     function(z,n) n.region_id=4 end,
     function(z,n) n.subject_name="different actor" end,
     function(z,n) n.ref=n.society_id.."|civilization_2" end,
     function(z,n) z.meta.year=n.year-1 end,
     function(z,n) table.insert(z.chronicle.entries,copy(n)) end,
     function(z,n) local _,i=event(z,q.last);table.remove(z.chronicle.entries,i) end,
     function(z,n) for i,x in ipairs(z.civilization.politics.events) do
         if x.kind=="government" and x.year==n.year and x.a_id==n.society_id then table.remove(z.civilization.politics.events,i);return end end;error("no row") end,
     function(z,n) table.insert(z.civilization.politics.events,{year=n.year-1,a_id=n.society_id,b_id="",kind="government",detail="unconfirmed"}) end,
     function(z,n) local earlier=copy(n);earlier.year=earlier.year-1;earlier.id=900000;table.insert(z.chronicle.entries,earlier) end,
     function(z,n) local p=event(z,q.start);p.id=n.id end,
    }
    for i,mutate in ipairs(changes) do
        local z=copy(w);local n=event(z,q.last);mutate(z,n);assert(not R.read(z,n),"unsafe cross-link "..i)
    end
    local z=copy(w);local x=assert(event(z,q.start));local y,i=event(z,q.last)
    table.remove(z.chronicle.entries,i)
    assert(not R.read(z,x) and not V.detail(x,z):find(q.future,1,true))
    -- The unselected page must stand on its own. Corrupt each endpoint in turn
    -- and read the other; the ordinary detail remains but no artistic link.
    for _,ends in ipairs{{q.start,q.last},{q.last,q.start}} do
        for _,bad_label in ipairs{"other polity","","<legacy-no-label>"} do
            local bad=copy(w);local selected,other=event(bad,ends[1]),event(bad,ends[2])
            other.subject_name=bad_label~="<legacy-no-label>" and bad_label or nil
            assert(not R.read(bad,selected))
            assert(type(V.detail(selected,bad))=="string" and V.detail(selected,bad):find(" → ",1,true))
        end
    end
    -- Corrupt both matching journals, not just one, so equality of receipts
    -- cannot authenticate a transition before the existence of the society.
    for _,ends in ipairs{{q.start,q.last},{q.last,q.start}} do
        local bad=copy(w);local selected,other=event(bad,ends[1]),event(bad,ends[2])
        local origin
        for _,v in ipairs(bad.civilization.societies) do if v.id==other.society_id then origin=v.origin_year end end
        local ny=assert(origin)-1
        for _,r in ipairs(bad.civilization.politics.events) do
            if r.kind=="government" and r.a_id==other.society_id and r.year==other.year then r.year=ny end
        end
        other.year=ny
        assert(not R.read(bad,selected))
    end
    -- Test the pre-founding boundary independently of a third intermediate
    -- government receipt. Move origin between these two unmodified records.
    for _,ends in ipairs{{q.start,q.last},{q.last,q.start}} do
        local bad=copy(w);local selected,older=event(bad,ends[1]),event(bad,q.start)
        for _,v in ipairs(bad.civilization.societies) do if v.id==older.society_id then v.origin_year=older.year+1 end end
        assert(not R.read(bad,selected) and V.detail(selected,bad):find(" → ",1,true))
    end
    -- Layout unit guard, not a native screenshot. Real names stay unchanged.
    local expected=q.seed==3874973 and "Эролир" or "Ялосир"
    assert(start_text:find(expected,1,true) and end_text:find(expected,1,true))
    local named=copy(w);local before_name
    for _,v in ipairs(named.civilization.societies) do
        if v.id==start.society_id then
            before_name=v.name
            for i=1,16 do v.name=v.name.." · преемник "..(i+20) end
            for _,x in ipairs(named.chronicle.entries) do
                if x.society_id==v.id and x.subject_name==before_name then x.subject_name=v.name end
            end
        end
    end
    local long=event(named,q.start);local raw=long.subject_name
    for _,num in ipairs{q.start,q.last} do
        local text=assert(R.read(named,event(named,num)))
        local shown=assert(text:match("^(.-) · "))
        local _,glyphs=shown:gsub("[\128-\191]","")
        assert(#shown-glyphs<=24 and shown:find(expected,1,true) and shown:find("№1",1,true))
        assert(not text:find("преемник",1,true) and raw:find("преемник 36",1,true) and long.subject_name==raw)
        print("LONG LABEL CHECK",text)
    end
    -- Today's government does not rewrite either old chapter.
    for _,v in ipairs(w.civilization.societies) do v.government="other";v.tax_rate=0 end
    assert(R.read(w,start)==start_text and R.read(w,last)==end_text)
    print("EON GOVERNMENT CHRONICLE PASS",q.seed,start.id,start.year,last.id,last.year,start.society_id,stable)
    print(start_text);print(end_text)
end
run{seed=3874973,warm=168,stop=181,start=180,last=228,elapsed="через 30 лет",future="В 177-м право"}
run{seed=1466206,warm=156,stop=180,conserve=true,start=185,last=226,change=233,elapsed="29 лет",future="В 170-м эта же община"}
