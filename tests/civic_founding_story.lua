assert(require "tests.civic_founding_provenance") -- two real saved histories, not sample strings
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Story=require "scripts.story_situation_facts"
local function clone(t)
    if type(t)~="table" then return t end
    local out={} for k,v in pairs(t) do out[k]=clone(v) end; return out
end
local function word(s,w) return s:find(w,1,true) end
local w=assert(Slots.load(1));assert(w.meta.year==137)
local first,later
for _,e in ipairs(w.chronicle.entries) do
    if e.id==111 then first=e elseif e.id==120 then later=e end
end
assert(first and later and first.year==127 and later.year==137)
local before=assert(E.Save.boundary_stamp(w))
local first_title,first_text=Story.describe(first,w.chronicle.entries)
local title,story=Story.describe(later,w.chronicle.entries)
local lone_title,lone=Story.describe(later)
assert(first_title=="Свой посёлок" and not word(first_text,"спустя"))
assert(title=="Снова в путь" and lone_title=="Свой посёлок" and not word(lone,"спустя"))
assert(word(story,"Десять лет спустя из того же посёлка снова ушли переселенцы") and word(story,"Их было меньше, чем тогда")
    and word(story,"Новый посёлок они основали в другом месте") and word(story,"по-прежнему не хватало еды"))
for _,false_word in ipairs({"потомки","род","Создатель","спаслись","голод закончился","сектор"}) do
    assert(not word(story,false_word),false_word)
end
local alt=clone(first);alt.society_id="civilization_other"
assert(E.Chronicle.civic_founding(alt) and select(2,Story.describe(later,{alt}))==lone)
alt=clone(first);alt.civic=nil
assert(select(2,Story.describe(later,{alt}))==lone and not Story.describe(alt))
assert(select(2,Story.describe(later,{first,clone(first)}))==lone)
alt=clone(first);alt.year=later.year;alt.civic.quote_id=alt.civic.quote_id:gsub(":127:",":137:")
assert(E.Chronicle.civic_founding(alt) and select(2,Story.describe(later,{alt}))==lone)
assert(select(2,Story.describe(later,{later,first}))==story and E.Save.boundary_stamp(w)==before)
assert(select(2,Story.describe(E.Chronicle.civic_founding(later),w.chronicle.entries))==lone) -- live modal remains standalone
print("EON CIVIC ARCHIVE STORY #111 y127:",first_text)
print("EON CIVIC ARCHIVE STORY #120 y137:",story)
print("EON CIVIC ARCHIVE STORY PASS: same-town two real chapters; time and outcome contrast; old/duplicate/unrelated histories safe; zero ticks")
return true
