local E=require "scripts.eon"
local S=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local A=require "scripts.figure_archive"
local K=require "scripts.figure_kin_story"
local Tree=require "scripts.figure_family_tree"
local Portrait=require "hybrid.figure_portrait"
local function yes() return true end
local function copy(t) if type(t)~="table" then return t end;local r={};for k,v in pairs(t) do r[k]=copy(v) end;return r end
local function divergence(a,b,path)
 if type(a)~=type(b) then return path end
 if type(a)~="table" then if a~=b then return path end;return end
 for k,v in pairs(a) do
     local diff=divergence(v,b[k],path.."."..tostring(k));if diff then return diff end
 end
 for k in pairs(b) do if a[k]==nil then return path.."."..tostring(k) end end
end
local function same(a,b) return not divergence(a,b,"") end
local function stored(w)
    local old=sys
    if not sys or not sys.get_save_file then
        local files={}
        sys={get_save_file=function(_,n)return "./"..n end,
            save=function(p,x)files[p]=copy(x);return true end,load=function(p)return copy(files[p] or {})end}
    end
    local name="family-archive-regression-"..w.meta.seed
    assert(E.Save.save(w,name));local z=assert(E.Save.load(name));sys=old
    assert(E.Save.boundary_stamp(w)==E.Save.boundary_stamp(z));return z
end
local function run(seed,last,start,stop_at_quote)
    local w=start or assert(S.new_standard(seed,true,true))
    local r=assert(T.start(w))
    while w.meta.year<last do
        if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r)
        else
            if stop_at_quote and w.meta.year>=stop_at_quote and r.phase=="choice" and r.choice_kind=="community" then
                return w,assert(T.community_quote(w)).id
            end
            if r.phase=="choice" and r.choice_kind=="creator" then
                assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
            elseif r.phase=="choice" and r.choice_kind=="community" then
                local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes))
            else assert(r.phase=="chapter" or r.phase=="quiet") end
            r=assert(T.start(w))
        end
    end
    return w
end
local function view(w,i,line_index)
    local line=w.civilization.figures.lines[line_index]
    local first
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="founding" and e.society_id==line.society_id then first=e.id;break end
    end
    assert(F.founding_target(w,assert(first)).founder==line.people[1].name)
    local known,parent_of=K.links(line,w.meta.year)
    local node=F.select(w,line_index,i)
    assert(node.person==known(i))
    local m=assert(Tree.view(line,i,w.meta.year))
    assert(#m.nodes<=7 and m.by_index[i] and m.by_index[m.root] and m.root==parent_of(i))
    local trace,cursor={},i
    while cursor do
        assert(not trace[cursor]);trace[cursor]=true;cursor=parent_of(cursor)
    end
    assert(trace[1],"no documented path back to founder")
    return node.person
end

local function pre_archive(seed)
    local w=assert(S.new_standard(seed,true,true))
    w.civilization.figure_birth_sampling_version=nil;w.civilization.figure_capacity_sampling_version=nil
    assert(w.civilization.figure_mortality_carry_version==1)
    return w
end
local function no_archive(fn)
    local old_enable=A.enable;A.enable=function() end
    local ok,a,b=pcall(fn);A.enable=old_enable -- another test must not inherit the temporary old implementation
    if not ok then error(a,0) end
    return a,b
end
local original_enable=A.enable
assert(not pcall(no_archive,function()error("fixture callback failed")end) and A.enable==original_enable)

local function verify(seed,line_idx,from,to)
    local before=no_archive(function() return run(seed,from,pre_archive(seed)) end)
    local old_line=before.civilization.figures.lines[line_idx]
    assert(not old_line.archive and #old_line.people==32)
    local control=no_archive(function() return run(seed,to,copy(before)) end)
    -- Opens a valid old slot without conversion from looking at its card.
    local reference=copy(before);F.select(before,line_idx,1);assert(same(reference,before))
    local new=stored(run(seed,to,stored(before)))
    local line=new.civilization.figures.lines[line_idx]
    assert(#line.people>32 and #line.archive.active<=32 and line.archive.next_ordinal==#line.people+1)
    local p=assert(view(new,33,line_idx))
    assert(p.birth_year>from and p.relation=="biological")
    local found_event
    for _,e in ipairs(new.civilization.figures.events) do
        if e.figure_id==p.id and e.kind=="birth" then found_event=e end
    end
    assert(found_event and found_event.parent_id==p.parent_id and found_event.year==p.birth_year)
    assert(p.id==line.id..".33")
    local snap=copy(new.civilization.figures)
    view(new,#line.people,line_idx)
    assert(same(snap,new.civilization.figures),"view writes archive")
    for j,b in ipairs(old_line.people) do
        local a=line.people[j]
        assert(a.id==b.id and a.name==b.name and a.parent_id==b.parent_id and a.first_seen==b.first_seen)
        assert(same(a.portrait,b.portrait), "recipe changed")
        if b.death_year then
            assert(a.status=="dead" and a.end_reason=="death" and a.death_year==b.death_year)
            assert(a.aging_year==nil and a.children==nil and a.last_birth==nil)
        end
    end
    local ix={}
    for _,j in ipairs(line.archive.active) do assert(line.people[j].status=="resident" and not ix[j]);ix[j]=true end
    for j,f in ipairs(line.people) do assert((ix[j]==true)==(f.status=="resident")) end
    local recipe=assert(Portrait.describe(line,p));assert(recipe)
    assert(#control.civilization.figures.lines[line_idx].people==32)
    local last_late,ends
    local known,parent_of=K.links(line,new.meta.year)
    for j=33,#line.people do
        local nav=F.navigation(line,j,new.meta.year)
        assert(nav.first==1)
        if nav.live then
            local k,c=nav.live,known(nav.live)
            assert(c and c.status=="resident" and c.adult_year<=new.meta.year)
            repeat k=parent_of(k) until not k or k==j
            assert(k==j,"navigation jumped to a different branch")
            last_late,ends=j,nav.live
        end
    end
    assert(last_late and ends,"long archive lacks an eligible recorded descendant")
    assert(same(snap,new.civilization.figures),"navigation writes archive")
    print("EON FAMILY ARCHIVE FOCUS PASS",seed,last_late,line.people[last_late].name,ends,line.people[ends].name)
    new.civilization.figures,control.civilization.figures=nil,nil
    for _,k in ipairs({"planet","civilization","rng_states","creator","era","outcome"}) do
        local diff=divergence(new[k],control[k],k);assert(not diff,"world data changed: "..(diff or ""))
    end
    -- A real situation quote depends on the state digest, including the
    -- person register; quote IDs across separate world states may differ.
    -- The public timeline still has the same events, sites and participants.
    local ne,ce=new.chronicle.entries,control.chronicle.entries
    assert(#ne==#ce)
    for i,e in ipairs(ne) do
        for _,k in ipairs({"id","year","season","source","kind","region_id","society_id"}) do
            assert(e[k]==ce[i][k],"chronicle ordering changed")
        end
    end
    assert(new.meta.year==control.meta.year)
    print("EON FAMILY ARCHIVE NORMAL PASS",seed,line.name,"first post-cap child",p.name,p.birth_year,p.parent_id,
        "recorded",#line.people,"active",#line.archive.active,"world state and portrait recipe preserved")
end
verify(3874973,1,159,208)
verify(69651375,2,184,236)

-- Prove the ordinary fresh census (not just the legacy experiment) retains real biological people after 32.
for _,r in ipairs{{3874973,1,208,"Реиам",160,14,76},{69651375,2,236,"Шелан",185,17,83}} do
    local seed,line_idx,year,name,born,parent,count=unpack(r);local world=stored(run(seed,year))
    local c=world.civilization;assert(c.figure_birth_sampling_version==1 and c.figure_capacity_sampling_version==1 and world.meta.year==year)
    local l=c.figures.lines[line_idx];local stamp=assert(E.Save.boundary_stamp(world));local p=view(world,33,line_idx)
    assert(#l.people==count and #l.archive.active==31 and l.archive.next_ordinal==count+1)
    assert(p.name==name and p.birth_year==born and p.relation=="biological" and p.id==l.id..".33" and p.parent_id==l.id.."."..parent)
    local residents=0;local towns=0;for _,p in ipairs(l.people)do if p.status=="resident" then residents=residents+1 end end
    for _,t in ipairs(c.settlements)do if t.id==l.settlement_id then assert(residents<=math.floor(t.population));towns=towns+1 end end
    assert(towns==1 and residents==#l.archive.active and E.Save.boundary_stamp(world)==stamp)
    print("EON FRESH ARCHIVE",seed,year,p.id,p.name,p.birth_year,p.parent_id,#l.people,residents)
end
local gone=stored(run(104729,155))
local dead=gone.civilization.figures.lines[1]
assert(dead.name=="Номам" and dead.untraced==139 and #dead.people==6 and #dead.archive.active==0)
-- The household lost its site in 139. Three members were already out of the census at 134/135;
-- that earlier endpoint is not a recorded death, migration, or retroactive loss in 139.
local sample_at={[2]=135,[4]=134,[5]=135}
local empty=0
for i,p in ipairs(dead.people) do
    if sample_at[i] then assert(p.status=="untraced" and p.end_reason=="sample_capacity" and p.sample_end_year==sample_at[i] and not p.death_year)
    elseif i==6 then assert(p.status=="untraced" and p.end_reason=="settlement_empty" and not p.death_year);empty=empty+1
    else assert(p.status=="dead" and p.death_year==({[1]=117,[3]=132})[i]) end
end
assert(empty==1)
assert(not F.follow_generation(dead,gone.meta.year))
assert(F.navigation(dead,2,gone.meta.year).first==1 and not F.navigation(dead,2,gone.meta.year).live)
print("EON FAMILY ARCHIVE LOST CONTACT PASS",dead.name,dead.untraced,#dead.people)

-- An open signed offer of an already-enrolled pre-archive world remains
-- valid through read-only family views. Archive migration happens on step.
local pending,id=no_archive(function()return run(3874973,220,pre_archive(3874973),145)end)
assert(id,"no natural pending offer")
assert(not pending.civilization.figures.lines[1].archive)
local loaded=stored(pending)
local view_stamp=assert(E.Save.boundary_stamp(loaded))
F.select(loaded,1,1);Tree.view(loaded.civilization.figures.lines[1],1,loaded.meta.year)
assert(E.Save.boundary_stamp(loaded)==view_stamp and not loaded.civilization.figures.lines[1].archive)
assert(T.community_quote(loaded).id==id)
local chosen=assert(T.resolve_community(loaded,id,"delegate",yes))
assert(not chosen.civilization.figures.lines[1].archive or chosen.meta.year>loaded.meta.year)
print("EON FAMILY ARCHIVE PENDING OFFER PASS",loaded.meta.year,id)
