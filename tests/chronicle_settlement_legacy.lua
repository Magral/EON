local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Rules=require "scripts.situation_rule_catalog"
local Story=require "scripts.story_situation_facts"
local View=require "scripts.chronicle_situation_view"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local bundled=msg and sys and sys.get_save_file
if not bundled then
    local files={}
    sys={save=function(k,t) files[k]=copy(t);return true end,load=function(k) return copy(files[k] or {}) end}
end
local cases={{1047290,199,168,117,100,93,109,110},{3874973,205,269,119,143,97,81,82},{15050,273,232,150,120,29,28,12}}
local function run(q)
    local seed,year,id,prior_year,prior_id,a,b,c=unpack(q)
    local w=assert(W.new_standard(seed,true,true))
    local function observe()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    local r=E.RNG.for_biosphere(w)
    while w.meta.year<year-1 do
        E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state();observe()
    end
    local function yes() return true end
    for _=1,80 do
        if w.meta.year>=year then break end
        local t=T.status(w)
        if not t or t.phase~="seeking" then t=assert(T.start(w)) end
        if t.phase=="seeking" then w,t=T.advance_detached(w,yes);assert(w,t) end
        if t.phase=="choice" and t.choice_kind=="creator" then observe()
        elseif t.phase=="choice" and t.choice_kind=="community" then w=assert(T.resolve_community(w,t.choice_id,"delegate",yes)) end
    end
    local function find(world,number)
        for _,e in ipairs(world.chronicle.entries) do if e.id==number then return e end end
    end
    local prior,e=assert(find(w,prior_id)),assert(find(w,id))
    assert(w.meta.year==year and e.year==year and prior.year==prior_year and e.society_id==prior.society_id)
    local old,new=assert(Rules.observation(prior)),assert(Rules.observation(e))
    assert(old.actors[1].region_id==a and old.actors[2].region_id==b and new.actors[1].region_id==b and new.actors[2].region_id==c)
    assert(old.actors[2].id==new.actors[1].id and old.actors[2].id~=new.actors[2].id)
    assert(old.after.founded.food>0 and new.after.founded.food>0)
    local stamp=assert(E.Save.boundary_stamp(w))
    local title,body=Story.describe(e,w.chronicle.entries)
    local old_title=Story.describe(prior,w.chronicle.entries)
    local short_title,short_body=Story.describe(e,{e})
    local bridge=("В %d-м году сюда пришли переселенцы с запасом еды."):format(prior_year)
    assert(title=="Теперь уходили отсюда" and old_title=="Новый посёлок" and short_title=="Новый посёлок")
    assert(body:find(bridge,1,true) and not short_body:find(bridge,1,true))
    if seed==1047290 then assert(body:find("заметно больше еды, чем тогда",1,true))
    else assert(body:find("С собой они взяли часть запасов пищи.",1,true)) end
    assert(stamp==E.Save.boundary_stamp(w) and W.save(1,w))
    local fresh=assert(W.load(1))
    local f=assert(find(fresh,id))
    local reused,reused_body=Story.describe(f,fresh.chronicle.entries)
    assert(stamp==E.Save.boundary_stamp(fresh) and reused==title and reused_body==body)
    local note=assert(View.read(f,fresh))
    local sites=assert(View.expansion_landscapes(fresh,f))
    assert(sites[1].region==fresh.planet.map.regions[b] and sites[2].region==fresh.planet.map.regions[c])
    local seen,texts={},{}
    local function step(_,_,_,line) texts[#texts+1]=line end
    local ui={colors={},box=yes,text=step,habitat=function(_,region,x,y,width,height,layout,caption)
        assert(layout.local_climate and not caption and width>0 and height>0)
        seen[#seen+1]={id=region.id,x=x}
    end}
    View.draw({world=fresh},300,200,396,287,note,ui)
    assert(#seen==2 and seen[1].id==b and seen[2].id==c and seen[1].x<seen[2].x)
    assert(table.concat(texts," "):find("ПО ТЕКУЩЕЙ СРЕДЕ",1,true))
    seen={}
    View.draw({world=fresh},100,100,200,145,note,ui);assert(#seen==0)
    assert(not View.expansion_landscapes(fresh,copy(f)))
    local altered=copy(fresh)
    local printed=assert(find(altered,id))
    printed.situation=nil
    assert(not View.expansion_landscapes(altered,printed))
    altered=copy(fresh)
    local relocated=assert(find(altered,id))
    relocated.situation.actors[2].region_id=b
    assert(not View.expansion_landscapes(altered,relocated))
    assert(stamp==E.Save.boundary_stamp(fresh))
    print("EON PROCEDURAL CHRONICLE LANDSCAPES",seed,id,b,sites[1].label,c,sites[2].label)
    -- Same region is not the same town; contradictory earlier history can
    -- never replace the weaker, independently supported present expansion.
    for _,mode in ipairs({"missing older page","duplicate earlier ID","duplicate current ID",
        "different founding town","untyped founding","future founding","different society","duplicate founding"}) do
        local p0,p1=copy(prior),copy(f)
        local history={p0,p1}
        if mode=="missing older page" then history={p1}
        elseif mode=="duplicate earlier ID" then history[3]={id=p0.id,kind="other"}
        elseif mode=="duplicate current ID" then history[3]=copy(p1)
        elseif mode=="duplicate founding" then history[3]=copy(p0);history[3].id=p0.id-1
        elseif mode=="different founding town" then p0.situation.actors[2].id="settlement_unrelated"
        elseif mode=="untyped founding" then p0.situation=nil
        elseif mode=="future founding" then p0.year,p0.situation.year=year+1,year+1
        else p0.society_id="civilization_unrelated" end
        local weak,wording=Story.describe(p1,history)
        assert(weak==short_title and wording==short_body,mode)
    end
    print("EON CASCADE FIXTURE READY",seed,year,id,prior_year,prior_id,a,b,c,old.actors[2].id,
        old.after.founded.population,old.after.founded.food,new.after.founded.population,new.after.founded.food,stamp,body)
end
if bundled then return {run=function(i) run(assert(cases[i])) end} end
for _,q in ipairs(cases) do run(q) end
