local E=require "scripts.eon"
local N=require "scripts.narrator"
local V=require "scripts.story_view"
local R=require "scripts.story_refuge_evidence"
local Choices=require "scripts.situation_options"

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b,path)
    if a==b then return end
    assert(type(a)=="table" and type(b)=="table",path)
    for k,v in pairs(a) do equal(v,b[k],path.."."..k) end
    for k in pairs(b) do assert(a[k]~=nil,path.."."..k) end
end
local function page(book,id)
    for _,c in ipairs(book.chapters) do if c.id==id then return c end end
    error("missing chapter "..id)
end

local seen={}
local generate=Choices.generate
Choices.generate=function(w,id,year,ix)
    local result=generate(w,id,year,ix)
    if year==300 and id=="settlement_15" then
        local host=(ix or require("scripts.situation_facts").index(w)).by_id.settlement_18
        local found
        for _,a in ipairs(result.rejected) do
            if a.kind=="receive" and a.region==91 and a.to==host.id then found=a end
        end
        assert(found and found.reason=="host_shortage" and found.fit==1)
        assert(result.actions[1].region==76 and host.food<1 and host.food_security==1)
        seen[#seen+1]={food=host.food,security=host.food_security,year=year}
    end
    return result
end

local function simulate()
    local w=E.WorldGen.generate(3874973)
    local s={world=w,rng=E.RNG.for_biosphere(w),season_duration=.65}
    V.connect(s,true)
    local function advance(goal)
        while w.meta.year<goal do
            if not V.advance(s) then V.action(s,"story_skip") end
        end
    end
    advance(175)
    local c=page(w.chronicle.book,26)
    assert(c.action=="resettle" and c.region==101 and c.other_region==85)
    assert(not c.refuge_alternative,"site suitability is not host shortage")
    advance(300)
    return w,s
end

local world,state=simulate()
Choices.generate=generate
local book=world.chronicle.book
local c=page(book,151)
local a=assert(R.from_chapter(c))
assert(c.year==300 and c.actor=="settlement_15" and c.region==75
    and c.other=="settlement_19" and c.other_region==76 and c.moved==20)
assert(a.region==91 and a.host=="settlement_18" and a.reason=="host_shortage")
assert(#seen==2,"decision must be regenerated at the moment of resolution")
assert(a.food==seen[2].food and a.security==seen[2].security and a.year==seen[2].year)
assert(math.abs(a.food-.42250522151911)<1e-8 and a.security==1)
assert(N.scene(book,c).fact.refuge_alternative==a)
local _,body=N.read(book,c,nil,3874973)
local note="В соседнем посёлке было слишком мало припасов, чтобы принять переселенцев."
assert(body:find(note,1,true) and not body:find("даже своим",1,true))
assert(body:find(note,1,true)<body:find("основала",1,true))
local _,specified=N.read(book,c,nil,3874973,nil,true)
assert(specified:find("В посёлке в секторе 91",1,true) and not specified:find(note,1,true))

local time,rng=world.meta.year,state.rng:get_state()
V.action(state,"story_open")
local visible
for _,line in ipairs(state.story_lines) do
    for _,p in ipairs(line.pages) do if p==c then visible=line end end
end
assert(visible and #visible.pages==3 and visible.pages[3]==c)
state.story_named=true
local _,visible_prose=V.read_page(state,visible,c)
assert(visible_prose==body and time==world.meta.year and rng==state.rng:get_state())

local capture=R.capture
R.capture=function() end
local legacy,legacy_state=simulate()
R.capture=capture
assert(legacy_state.rng:get_state()==rng)
local legacy_book=legacy.chronicle.book
local legacy_c=page(legacy_book,151)
assert(not R.from_chapter(legacy_c))
local _,legacy_prose=N.read(legacy_book,legacy_c,nil,3874973)
assert(not legacy_prose:find(note,1,true))
local function rejects(edit)
    local p=copy(c)
    edit(p)
    assert(not R.from_chapter(p))
    local _,prose=N.read(book,p,nil,3874973)
    assert(not prose:find(note,1,true))
end
rejects(function(p) p.refuge_alternative.year=299 end)
rejects(function(p) p.refuge_alternative.region=p.other_region end)
rejects(function(p) p.refuge_alternative.host=p.other end)
rejects(function(p) p.refuge_alternative.from="wrong_town" end)
rejects(function(p) p.refuge_alternative.reason="unsuitable_site" end)
rejects(function(p) p.refuge_alternative.food=1 end)
rejects(function(p) p.arrival=nil end)

local files={}
local sys_previous=sys
sys={save=function(path,value) files[path]=copy(value) return true end,
    load=function(path) return copy(files[path] or {}) end}
assert(E.Save.save(world,"refuge"))
assert(E.Save.save(legacy,"before_refuge"))
local restored=assert(E.Save.load("refuge"))
local restored_book=restored.chronicle.book
local _,reloaded=N.read(restored_book,page(restored_book,151),nil,3874973)
assert(reloaded==body and R.from_chapter(page(restored_book,151)).food==a.food)
local old_saved=assert(E.Save.load("before_refuge"))
local old_book=old_saved.chronicle.book
assert(not R.from_chapter(page(old_book,151)))
local _,old_prose=N.read(old_book,page(old_book,151),nil,3874973)
assert(old_prose==legacy_prose)
-- Projection drops ONLY our validated optional archive field. All other
-- recorded facts, every settlement, population, map cell and RNG must match.
for _,p in ipairs(restored_book.chapters) do
    if p.refuge_alternative then
        assert(R.from_chapter(p))
        p.refuge_alternative=nil
    end
end
equal(restored,old_saved,"full saved world")
assert(E.Save.save(restored,"projected"))
local checksum=files.before_refuge.meta.integrity_checksum
assert(checksum==files.projected.meta.integrity_checksum)
assert(checksum~=files.refuge.meta.integrity_checksum)

-- Three consecutive real moves chose different sites, unavailable same host.
local repeated_world=E.WorldGen.generate(210086374)
local r={world=repeated_world,rng=E.RNG.for_biosphere(repeated_world),season_duration=.65,story_named=true}
V.connect(r,true)
while repeated_world.meta.year<130 do
    if not V.advance(r) then V.action(r,"story_skip") end
end
local before_read=copy(repeated_world.chronicle.book)
local function repeated_line(s)
    V.action(s,"story_open")
    for i,line in ipairs(s.story_lines) do
        if line.region==41 and not line.species then
            s.story_line=i
            local first,second,third=line.pages[3],line.pages[4],line.pages[5]
            assert(#line.pages==5 and first.id==8 and second.id==9 and third.id==10)
            assert(first.year==128 and second.year==129 and third.year==130)
            for _,p in ipairs{first,second,third} do
                local option=assert(R.from_chapter(p))
                assert(option.host=="settlement_2" and option.region==25 and option.food<1 and option.security==1)
            end
            return line
        end
    end
    error("missing resettlement line")
end
local line=repeated_line(r)
local function view_read(s,line,c)
    return select(2,V.read_page(s,line,c))
end
r.story_page=5
local newest=view_read(r,line,line.pages[r.story_page])
V.action(r,"story_prev")
local middle=view_read(r,line,line.pages[r.story_page])
V.action(r,"story_prev")
local first=view_read(r,line,line.pages[r.story_page])
V.action(r,"story_next")
V.action(r,"story_next")
assert(view_read(r,line,line.pages[r.story_page])==newest and first:find(note,1,true))
assert(not newest:find(note,1,true) and not middle:find(note,1,true))

-- A branch not containing an earlier offer must still explain this one.
local last=line.pages[5]
assert(view_read(r,{pages={last}},last):find(note,1,true))
local altered=copy(line.pages[4])
altered.refuge_alternative.food,altered.refuge_alternative.security=1,.7
assert(view_read(r,{pages={altered,last}},last):find(note,1,true))
altered=copy(line.pages[4]); altered.refuge_alternative.host="different_host"
assert(view_read(r,{pages={altered,last}},last):find(note,1,true))
altered=copy(line.pages[4]); altered.refuge_alternative=nil
assert(view_read(r,{pages={altered,last}},last):find(note,1,true))
equal(before_read,repeated_world.chronicle.book,"reading cannot edit the archive")
assert(repeated_world.meta.year==130 and E.Save.save(repeated_world,"refuge_repeats"))
local read_again={world=assert(E.Save.load("refuge_repeats")),story_named=true}
V.connect(read_again,true)
local line_again=repeated_line(read_again)
assert(view_read(read_again,line_again,line_again.pages[5])==newest)
assert(view_read(read_again,line_again,line_again.pages[3])==first)
print("PASS curated refuge reminders once, hidden previous and changed reason, navigation/save preserved #8/#9/#10")

sys=sys_previous
print("PASS witnessed refuge",c.id,c.year,c.region,a.region,c.other_region,c.moved,a.food,a.security,checksum,rng)
print(body)
