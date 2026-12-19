local E=require "scripts.eon"
local Turn=require "scripts.civilization_turn"
local Community=require "scripts.civilization_turn_situations"
local Reader=require "scripts.story_situation_facts"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,
        save=function(k,w) files[k]=copy(w);return true end,
        load=function(k) return copy(files[k] or {}) end}
end
local function text(title,body,closing)
    return table.concat({title,body,closing or ""},"\n")
end
local function word(s,contains) return s:find(contains,1,true) end
local function expect(s,contains) assert(word(s,contains),s.."\nMissing: "..contains) end
local function absent(s,contains) assert(not word(s,contains),s.."\nUnexpected: "..contains) end
local function save(key) return function(w) return E.Save.save(w,key) end end
local function observe(w,r)
    assert(r.choice_kind=="creator")
    assert(E.Creator.choose(w,r.choice_id,"observe")); E.Chronicle.collect(w)
end
local function ordinary(w,year)
    while w.meta.year<year do
        local r=assert(Turn.start(w))
        if r.phase=="seeking" then r=assert(Turn.advance(w,8)) end
        if r.phase=="choice" then observe(w,r) end
        assert(r.phase~="outcome" and r.phase~="community_result" and w.meta.year<=year+1)
    end
end
local w=E.WorldGen.generate(1047290)
assert(Community.enable(w))
local r=assert(Turn.start(w))
while not (r.phase=="choice" and r.choice_kind=="community") do
    if r.phase=="seeking" then
        w,r=Turn.advance_detached(w,function(candidate)
            if Community.status(candidate) then return E.Save.save(candidate,"narrator_move_pending") end
            return true
        end); assert(w,r)
    elseif r.phase=="choice" then observe(w,r); r=assert(Turn.start(w))
    else assert(r.phase=="chapter" or r.phase=="quiet"); r=assert(Turn.start(w)) end
    assert(w.meta.year<128)
end
w=assert(E.Save.load("narrator_move_pending"))
local q=assert(Turn.community_quote(w)); assert(q.year==127 and q.region==93)
assert(not Reader.describe(q)) -- fact about an option is not a recorded deed
local initial=E.Save.boundary_stamp(w)
local texts={}
for _,kind in ipairs({"resettle","receive"}) do
    local action
    for _,a in ipairs(q.actions) do if a.kind==kind then action=a; break end end
    assert(action)
    local key="narrator_move_"..kind
    local next,result=Turn.resolve_community(w,q.id,action.key,save(key))
    assert(next and result.phase=="community_result" and result.receipt.event.action==kind)
    local reopened=assert(E.Save.load(key))
    local stop=assert(Turn.status(reopened)); assert(stop.receipt.id==q.id)
    local deed=stop.receipt
    local before=E.Save.boundary_stamp(reopened)
    local story=text(Reader.describe(deed))
    assert(story==text(Reader.describe(Community.last(reopened))) and E.Save.boundary_stamp(reopened)==before)
    absent(story,"Создатель") -- command channel is not a witnessed actor
    absent(story,"сектор")
    absent(story,"по соседству")
    absent(story,"хватило еды")
    expect(story,"Еды на всех там по-прежнему не хватало")
    assert(select(2,story:gsub("не хватало",""))==1)
    local broken=copy(deed);broken.event.after.population=deed.event.before.population
    assert(not Reader.describe(broken))
    broken=copy(deed);broken.event.after.materials=deed.event.before.materials
    assert(not Reader.describe(broken))
    local val=assert(Reader.facts(deed));val.participants[1].id="INVALID"
    assert(story==text(Reader.describe(deed)))
    texts[kind]=story
    print(("EON NARRATOR REAL MOVEMENT %s %d -> %d %d: %s"):format(kind,deed.region,deed.event.other_region,deed.event.moved,story))
end
assert(E.Save.boundary_stamp(w)==initial and texts.receive~=texts.resettle)
expect(texts.resettle,"основала новый")
absent(texts.receive,"основала")
expect(texts.receive,"в уже обжитом посёлке")
local unchanged,decline=Turn.resolve_community(w,q.id,"decline",function() return true end)
assert(unchanged and not Reader.describe(decline.receipt))

local land=E.WorldGen.generate(1466206);ordinary(land,228)
assert(E.Save.save(land,"narrator_institutions"));land=assert(E.Save.load("narrator_institutions"))
local function episode(w,kind,year,region)
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind==kind and e.year==year and e.region_id==region then return e end
    end
    error("missing actual institution "..year)
end
local school=episode(land,"school",114,75);assert(school.id==134)
local university=episode(land,"university",228,75)
local history=land.chronicle.entries
local clock=E.Save.boundary_stamp(land)
local early=text(Reader.describe(school,history))
local late=text(Reader.describe(university,history))
expect(early,"часть местного запаса материалов")
expect(early,"способами передачи знаний")
expect(late,"В год открытия школы здесь изучали способы передачи знаний")
expect(late,"Больше века спустя школа стала университетом")
expect(late,"биологией")
local another=E.WorldGen.generate(87867631);ordinary(another,147)
local foreign=episode(another,"school",147,95)
assert(Reader.describe(foreign,another.chronicle.entries))
-- A Chronicle never searches beyond its own world's records. Even in an
-- untrusted input array, coincident years/sites are not settlement identity.
local wrong=copy(school);wrong.situation.actors[1].id="other"
wrong.situation.costs[1].payer_id="other"
assert(Reader.describe(wrong))
local standalone=text(Reader.describe(university,{wrong,foreign}))
absent(standalone,"Больше века");absent(standalone,"способы передачи знаний")
expect(standalone,"В этом посёлке школа стала университетом")
local old=copy(school);old.situation=nil
assert(not Reader.describe(old))
local malformed=copy(school);malformed.situation.costs[1].payer_id="other"
assert(not Reader.describe(malformed))
assert(text(Reader.describe(university,history))==late and E.Save.boundary_stamp(land)==clock)
print(("EON NARRATOR REAL INSTITUTIONS #%d → #%d (%d), other world #%d: %s | %s"):format(school.id,university.id,
    university.year,foreign.id,early,late))
print("EON STORY SITUATION FACTS PASS: confirmed departure/hosting, paid educational continuity, detached prose, unchanged world and no forecast")
return true
