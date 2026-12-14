-- Production seasonal path, including the suspended choice and real save validator.
local E=require "scripts.eon"
local N=require "scripts.narrator"
local View=require "scripts.story_view"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local files={}
sys={save=function(path,value) files[path]=copy(value) return true end,
     load=function(path) return copy(files[path] or {}) end}
local function session(w,active)
    local s={world=w,rng=E.RNG.for_biosphere(w),season_duration=.65}
    View.connect(s,active)
    return s
end
local function advance(s,goal)
    while s.world.meta.year<goal do
        if not View.advance(s) then return false end
        s.world.rng_states.biosphere=s.rng:get_state()
    end
    return true
end
local function read(s,region,actions)
    local w=s.world
    local time,rng=w.meta.year,s.rng:get_state()
    View.action(s,"story_open")
    for i=1,#s.story_lines do
        local l=s.story_lines[s.story_line]
        if l.region==region and not l.species then break end
        View.action(s,"story_branch")
    end
    local l=s.story_lines[s.story_line]
    assert(l.region==region and #l.pages==#actions)
    local text={}
    for j,c in ipairs(l.pages) do
        assert(s.story_page==j and c.action==actions[j] and c.species.name and c.land.id==region)
        local title,body,link=N.read(w.chronicle.book,c)
        assert(not (title..body..(link or "")):find("[%d%%]") and not body:find("сектор") and #N.card(c)>0)
        if j>1 then assert(link) end
        text[j]=table.concat({c.id,c.year,title,body,link or "",c.land.biome,c.species.name},"/")
        View.action(s,"story_map")
        assert(s.selected_region==region and s.view=="map")
        View.action(s,"story_open")
        assert(s.story_page==j and s.view=="history")
        View.action(s,"story_next")
    end
    assert(w.meta.year==time and s.rng:get_state()==rng)
    return table.concat(text,"\n")
end
local function check(seed,year,r,actions)
    local w=E.WorldGen.generate(seed)
    local s=session(w,nil)
    assert(not s.story_run and not w.chronicle.book)
    View.connect(s,true)
    assert(advance(s,year))
    local prose=read(s,r,actions)
    assert(E.Save.save(w,"story"))
    local restored=session(assert(E.Save.load("story")))
    assert(read(restored,r,actions)==prose)
    print("PASS",seed,year,prose)
    return restored
end
check(87867631,255,59,{"settlement","detour","growth"})
local s=check(3874973,194,101,{"shortfall","resettle","receive","send_food"})
local function choice(state,intervene)
    View.action(state,"story_list")
    assert(not advance(state,195))
    local offer=state.story_wait
    assert(offer.fact.region==93 and #offer.actions>1)
    local index=1
    for i,a in ipairs(offer.actions) do
        if (a.count~=nil)~=(offer.actions[1].count~=nil) then index=i break end
    end
    assert(index>1)
    View.action(state,intervene and "story_pick_"..index or "story_skip")
    assert(View.advance(state))
    local book=state.world.chronicle.book
    local selected=book.choices[#book.choices]
    assert(selected.key==(intervene and offer.actions[index].key or "observe"))
    for _,c in ipairs(book.chapters) do
        if c.id==selected.outcome then
            assert(c.action==selected.selected and c.decision==selected.key)
            return c.action
        end
    end
    error("unconfirmed choice")
end
local a=choice(s,false)
local b=choice(session(assert(E.Save.load("story"))),true)
assert(a~=b)
print("PASS",195,a,b)
