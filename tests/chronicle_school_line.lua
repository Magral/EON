local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Story=require "scripts.story_situation_facts"
local Line=require "scripts.chronicle_school_line"
local Rules=require "scripts.situation_rule_catalog"
local View=require "scripts.chronicle_situation_view"
local Art=require "scripts.chronicle_school_portraits"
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
local cases={{3874973,232,315,144,97},{1466206,227,283,134,75},{87867631,260,205,101,95}}
local function run(q)
    local seed,year,id,school_id,region=unpack(q)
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
    local prior,e=assert(find(w,school_id)),assert(find(w,id))
    assert(w.meta.year==year and e.year==year and e.region_id==region)
    local a,b=assert(Rules.observation(prior)),assert(Rules.observation(e))
    assert(a.actors[1].id==b.actors[1].id and a.after.institution_level==1 and b.before.institution_level==1
        and b.after.institution_level==2 and a.costs[1].amount==.8 and b.costs[1].amount==2)
    local witness=assert(Line.read(w,e))
    assert(witness.school==prior and witness.distance>=2 and witness.town==a.actors[1].id)
    local title,body=Story.describe(e,w.chronicle.entries,w)
    assert(title==witness.title and body==witness.body)
    local fallback,plain=Story.describe(e,w.chronicle.entries)
    assert(title~=fallback and plain~=body and Story.describe(prior,w.chronicle.entries,w)=="Научная школа")
    local stamp=assert(E.Save.boundary_stamp(w))
    assert(W.save(1,w))
    local fresh=assert(W.load(1))
    local f=assert(find(fresh,id))
    assert(stamp==E.Save.boundary_stamp(fresh) and Line.read(fresh,f).body==body)
    local card=assert(View.read(f,fresh))
    if seed==3874973 then
        assert(not Art.read(fresh,f),"never substitute an ecological atlas image for a society portrait")
    else
        local pair=assert(Art.read(fresh,f))
        assert(pair[1].person.id==witness.ancestor and pair[2].person.id==witness.descendant)
        assert(pair[1].year==prior.year and pair[2].year==e.year and pair.wide==(seed==1466206))
        assert(pair[1].body==pair[2].body and pair[1].person.portrait.k~=pair[2].person.portrait.k)
        local changed=copy(fresh)
        local proof=assert(Line.read(changed,find(changed,id)))
        local people=changed.civilization.figures.lines[proof.line_index].people
        local first,last=people[proof.ancestor_index],people[proof.descendant_index]
        local saved=first.portrait
        first.portrait=nil
        assert(not Art.read(changed,find(changed,id)))
        first.portrait=saved;first.portrait.k=last.portrait.k
        assert(not Art.read(changed,find(changed,id)))
        local drawn,labels={},{}
        local ui={colors={},box=yes,text=function(_,_,_,line) labels[#labels+1]=line end,
            portrait=function(line,p,x,y,d,epoch,fit)
                assert(line==pair.line and epoch==nil and fit.w>0 and fit.h>0)
                drawn[#drawn+1]={id=p.id,x=x,y=y}
                return true
            end}
        View.draw({world=fresh,nodes={}},300,200,396,287,card,ui)
        assert(#drawn==2 and drawn[1].id==witness.ancestor and drawn[2].id==witness.descendant)
        assert(pair.wide and drawn[1].y>drawn[2].y or not pair.wide and drawn[1].x<drawn[2].x)
        assert(table.concat(labels," "):find("РЕКОНСТРУКЦИЯ ОБЛИКА",1,true))
        drawn={}
        View.draw({world=fresh,nodes={}},100,100,200,140,card,ui);assert(#drawn==0)
        assert(E.Save.boundary_stamp(fresh)==stamp)
        print("EON SCHOOL PORTRAITS READY",seed,id,pair[1].body,pair[1].person.portrait.k,pair[2].person.portrait.k)
    end
    assert(not Line.read(fresh,copy(f)))
    for _,mode in ipairs({"missing older page","forged old settlement","duplicate current ID","moved town","unlinked people","school lost"}) do
        local world=copy(fresh)
        local old,now=assert(find(world,school_id)),assert(find(world,id))
        local line=world.civilization.figures.lines[1]
        local t=world.civilization.settlements[1]
        assert(line.id==witness.line and t.id==witness.town)
        if mode=="missing older page" then old.situation=nil
        elseif mode=="forged old settlement" then old.situation.actors[1].id="settlement_unrelated"
        elseif mode=="duplicate current ID" then world.chronicle.entries[#world.chronicle.entries+1]=copy(now)
        elseif mode=="moved town" then t.region_id=t.region_id+1
        elseif mode=="school lost" then t.science.institute=1
        else
            local known=require("scripts.figure_kin_story").links(line,world.meta.year)
            for i=1,#line.people do local p=known(i);if p then p.relation="unrelated" end end
        end
        assert(not Line.read(world,now),mode)
    end
    print("EON SCHOOL LINE READY",seed,year,id,school_id,witness.ancestor,witness.descendant,witness.distance,stamp,body)
end
if bundled then return {run=function(i) run(assert(cases[i])) end} end
for _,q in ipairs(cases) do run(q) end
