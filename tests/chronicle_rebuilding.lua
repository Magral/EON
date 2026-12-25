local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Story=require "scripts.chronicle_rebuilding"
local function copy(t)
    if type(t)~="table" then return t end
    local branch={};for k,v in pairs(t) do branch[k]=copy(v) end;return branch
end
local bundled=sys and sys.get_save_file and sys.get_config_int
if not bundled then
    local files={}
    sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,
        load=function(k)return copy(files[k])end}
end
local function yes() return true end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function find(list,predicate)
    for i,x in ipairs(list) do if predicate(x) then return x,i end end
end
local function has(s,t) return s:find(t,1,true)~=nil end
local function observe(w)
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local function latest(w,id,y)
    return find(w.chronicle.entries,function(e)
        return e.kind=="rebuilding" and e.source=="lifecycle" and e.society_id==id and e.year==y
    end)
end
local function passive(w,y)
    while w.meta.year<y do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        observe(w)
    end
end
local function one(w)
    local r=T.status(w)
    if not r or r.phase~="seeking" then r=assert(T.start(w)) end
    if r.phase=="seeking" then
        w,r=T.advance_detached(w,yes);assert(w,r)
    end
    if r.phase=="choice" and r.choice_kind=="creator" then observe(w)
    elseif r.phase=="choice" and r.choice_kind=="community" then
        w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
    else assert(r.phase=="seeking" or r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet",r.phase) end
    return w
end
local cases={
    {15050,198,"civilization_1",193,199,"среда вокруг поселений была нарушена"},
    {3874973,209,"civilization_3",202,210,"число жителей сократилось"},
}
local function scene(c)
    local seed,warm,id,began,recovered,which=unpack(c)
    local w=assert(W.new_standard(seed,true,true))
    passive(w,warm)
    local earlier
    for _=1,340 do
        if latest(w,id,recovered) then break end
        assert(w.meta.year<=recovered+6,"no matching ordinary rebuilding")
        w=one(w)
        if w.meta.year<recovered then earlier=copy(w) end
    end
    local e=assert(latest(w,id,recovered))
    assert(w.meta.year==recovered and e.region_id==0)
    local society=assert(find(w.civilization.societies,function(v)return v.id==id end))
    assert(society.lifecycle.stage=="rebuilding" and society.lifecycle.good_years==5)
    local proof=assert(Story.read(w,e))
    assert(proof.title=="Началось восстановление" and proof.previous.society_id==id and proof.previous.year==began)
    assert(has(proof.body,which) and has(proof.body,"пять лет подряд") and not has(proof.body,"расцвет"))
    assert(not Story.read(w,proof.previous) and not Story.read(earlier,e))
    local raw=assert(find(w.chronicle.lifecycle_events,function(x)return x.year==e.year and x.kind==e.kind
        and x.civilization_id==e.society_id end))
    assert(raw.detail==e.detail)
    assert(Story.subject(w,e)==require("scripts.species_names").society(w,society))
    local older=copy(e);older.subject_name="Архивное название"
    assert(Story.subject(w,older)==older.subject_name)
    local multiple=copy(w)
    local mp=find(multiple.chronicle.entries,function(x)return x.id==proof.previous.id end)
    local mr=find(multiple.chronicle.lifecycle_events,function(x)
        return x.civilization_id==id and x.year==began and x.kind=="decline"
    end)
    mp.detail=mp.detail..", голод"; mr.detail=mp.detail
    local brief=assert(Story.read(multiple,latest(multiple,id,recovered)))
    assert(brief.previous.id==mp.id and has(brief.body,"Одна из отмеченных причин") and has(brief.body,which))
    local page=E.Chronicle.page(w,0,"lifecycle",4)
    local _,row=find(page,function(x)return x.id==e.id end)
    assert(row,"real archival chapter must be on the expected first page")
    local original=stamp(w)
    assert(W.save(1,w))
    local loaded=assert(W.load(1))
    assert(stamp(loaded)==original and stamp(w)==original)
    local opened=latest(loaded,id,recovered)
    assert(Story.read(loaded,opened).body==proof.body)
    local established=seed==15050 and {93,29,"settlement_1","ocean"} or {207,93,"settlement_6","temperate_forest"}
    local place=assert(Story.present_site(loaded,opened))
    assert(place.founding_id==established[1] and place.region.id==established[2]
        and place.settlement_id==established[3] and place.region.biome==established[4] and place.year==recovered)
    local decline=Story.read(loaded,opened).previous
    assert(Story.present_site(loaded,decline).year==recovered and decline.year==began)
    assert(stamp(loaded)==original)
    for _,mode in ipairs({"dead","empty site","other town won","duplicate town","missing origin","founding species mismatch",
        "wrong map key","invalid map record","future entry","inaccurate current date","duplicate origin","no proof"}) do
        local bad=copy(loaded);local a=latest(bad,id,recovered)
        local f,fi=find(bad.chronicle.entries,function(x)return x.id==place.founding_id end)
        local v=find(bad.civilization.societies,function(x)return x.id==id end)
        local t=find(bad.civilization.settlements,function(x)return x.id==place.settlement_id end)
        if mode=="dead" then v.extinct=true
        elseif mode=="empty site" then t.population=0 -- other live towns in that society are not substitutes
        elseif mode=="other town won" then t.civilization_id="civilization_unrelated"
        elseif mode=="duplicate town" then bad.civilization.settlements[#bad.civilization.settlements+1]=copy(t)
        elseif mode=="missing origin" then table.remove(bad.chronicle.entries,fi)
        elseif mode=="founding species mismatch" then f.society_origin.species_id="other_species"
        elseif mode=="wrong map key" then
            local rr=bad.planet.map.regions
            local wrong=find(rr,function(r)return r.id~=place.region.id and r.biome==place.region.biome end)
            assert(wrong); rr[place.region.id]=wrong
        elseif mode=="invalid map record" then bad.planet.map.regions[place.region.id]=true
        elseif mode=="future entry" then f.year,f.society_origin.year=recovered+1,recovered+1
        elseif mode=="inaccurate current date" then bad.meta.year=recovered-1
        elseif mode=="duplicate origin" then bad.chronicle.entries[#bad.chronicle.entries+1]=copy(f)
        else bad.chronicle.lifecycle_events={} end
        local before=stamp(bad)
        assert(not Story.present_site(bad,a),mode)
        assert(stamp(bad)==before)
        if mode=="dead" or mode=="empty site" or mode=="other town won" or mode=="missing origin" then
            assert(Story.read(bad,a).body==proof.body,mode)
        end
    end
    print("CIVIC SITE READY",seed,opened.id,decline.id,place.founding_id,place.region.id,place.settlement_id,place.year)
    if not bundled then
        local later=copy(loaded)
        for _=1,140 do
            if later.meta.year>=recovered+6 then break end
            later=one(later)
        end
        assert(later.meta.year>=recovered+6)
        local older=latest(later,id,recovered)
        assert(Story.read(later,older).body==proof.body)
        local now=Story.present_site(later,older)
        assert(now and now.year==later.meta.year and older.year==recovered and now.year~=older.year)
        if seed==15050 then
            assert(find(later.chronicle.entries,function(x)
                return x.society_id==id and x.kind=="flourishing" and x.year==204
            end))
        end
    end
    for _,mode in ipairs({"missing current origin","duplicate current origin","duplicated page","wrong society",
        "wrong date","deleted prior","wrong cause","other lifecycle in between","claimed completed"}) do
        local bad=copy(w);local a=assert(latest(bad,id,recovered));local hist=bad.chronicle
        if mode=="missing current origin" then
            local _,i=find(hist.lifecycle_events,function(x)return x.civilization_id==id and x.year==recovered end)
            table.remove(hist.lifecycle_events,i)
        elseif mode=="duplicate current origin" then hist.lifecycle_events[#hist.lifecycle_events+1]=copy(raw)
        elseif mode=="duplicated page" then hist.entries[#hist.entries+1]=copy(a)
        elseif mode=="wrong society" then a.society_id="unknown"
        elseif mode=="wrong date" then a.year=a.year+1
        elseif mode=="deleted prior" then
            local _,i=find(hist.entries,function(x)return x.id==proof.previous.id end);table.remove(hist.entries,i)
        elseif mode=="wrong cause" then
            local p=find(hist.entries,function(x)return x.id==proof.previous.id end);p.detail="выдуманная причина"
        elseif mode=="other lifecycle in between" then
            local q=find(hist.entries,function(x)return x.id==a.id-1 end)
            assert(q);q.source,q.kind,q.society_id,q.region_id="lifecycle","flourishing",id,0
        else a.detail="всё восстановлено" end
        local note=Story.read(bad,a)
        if mode=="deleted prior" or mode=="wrong cause" or mode=="other lifecycle in between" then
            assert(note and not note.previous and not has(note.body,which),mode)
        else assert(not note,mode) end
    end
    print("REBUILDING FIXTURE READY",seed,w.meta.year,e.id,e.year,proof.previous.id,proof.previous.year,row,original,proof.body)
    if bundled then msg.post("@system:","exit",{code=0}) end
end
if bundled then return {run=function() scene(assert(cases[sys.get_config_int("eon.fixture_recovery",1)])) end} end
for _,c in ipairs(cases) do scene(c) end
print("PASS: actual society transitions, earlier page only from a linked native receipt, no completion claim, unchanged save")
