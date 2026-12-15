local E=require "scripts.eon"
local V=require "scripts.story_view"
local N=require "scripts.narrator"
local Editor=require "scripts.story_editor"

local function run(seed,goal)
    local world=E.WorldGen.generate(seed)
    local s={world=world,rng=E.RNG.for_biosphere(world),season_duration=.65}
    V.connect(s,true)
    while world.meta.year<goal do
        if not V.advance(s) then V.action(s,"story_skip") end
    end
    return s
end

local function page(state, id)
    for i,thread in ipairs(state.story_lines) do
        for j,c in ipairs(thread.pages) do
            if c.id==id then return c,i,j end
        end
    end
end

local function raw(book,id)
    for _,c in ipairs(book.chapters) do if c.id==id then return c end end
end

local function fingerprint(x)
    if type(x)~="table" then return type(x)..":"..tostring(x) end
    local items={}
    for k,v in pairs(x) do items[#items+1]=fingerprint(k).."="..fingerprint(v) end
    table.sort(items)
    return "{"..table.concat(items,";").."}"
end

local pre=run(7600199,19)
V.action(pre,"story_open")
assert(#pre.story_lines==0,"the early biosphere is not a sequence of literary chapters")
V.action(pre,"story_notes")
assert(#pre.story_lines>0,"observations must remain available before the first society")
local entry=pre.story_lines[1].pages[1]
assert(entry.observation and entry.region and entry.portrait and entry.land,
    "lead the optional notebook with a verified illustrated species")
local observations=0
for _,l in ipairs(pre.story_lines) do observations=observations+#l.pages end
assert(observations<=6,"the optional notebook is an overview, not a second lengthy prologue")
V.action(pre,"story_map")
V.action(pre,"story_open")
assert(pre.story_notes_mode and pre.story_lines[1].pages[1].id==entry.id)
V.action(pre,"story_list")
V.action(pre,"story_open")
assert(not pre.story_notes_mode and #pre.story_lines==0)

local plain=run(1466206,194)
local book=plain.world.chronicle.book
local snapshot=fingerprint(book)
local c=assert(raw(book,30))
assert(c.year==169 and c.action=="growth" and c.region==75)
local decline=assert(raw(book,9))
assert(decline.action=="decline")
for _=1,2 do
    V.action(plain,"story_open")
    assert(page(plain,1),"the real founding should stay")
    assert(not page(plain,30) and not page(plain,9),"demography alone is not a chapter")
end
assert(fingerprint(book)==snapshot,"an editorial pass changed stored records")
local former={story_lines=N.threads(book)}
assert(page(former,30) and page(former,9),"full evidence was discarded")
plain.story_raw=true
V.action(plain,"story_open")
assert(page(plain,30) and page(plain,9),"debug replay must keep the original archive")

local transit=run(210086374,320)
local route=transit.world.chronicle.book
local chosen=Editor.select(route)
assert(chosen[assert(raw(route,14))],"first verified shipment on the route should stay")
assert(chosen[assert(raw(route,21))],"verified recovery of stock should stay")
assert(not chosen[assert(raw(route,32))],"repeated unchanged shipment should not replace a turning point")
assert(not chosen[assert(raw(route,188))],"repeated observer offers cannot turn routine deliveries into chapters")
V.action(transit,"story_open")
assert(page(transit,1) and not page(transit,188),"founding lost to late routine deliveries")

local split=run(3874973,300)
local saved=fingerprint(split.world.chronicle.book)
local year,season,rng=split.world.meta.year,split.world.planet.climate.season_index,split.rng:get_state()
V.action(split,"story_open")
local move,line,index=page(split,151)
assert(move and move.action=="resettle" and move.region==75 and move.other_region==76)
assert(move.before and move.after and move.after.population>move.moved and move.arrival.food==0)
split.story_line,split.story_page=line,index
local title,body=N.read(split.world.chronicle.book,move)
assert(title~="" and body~="")
V.action(split,"story_reading")
V.action(split,"story_reading")
V.action(split,"story_map")
assert(split.selected_region==move.region)
V.action(split,"story_open")
assert(not split.story_notes_mode and split.story_lines[split.story_line].pages[split.story_page].id==151)
assert(fingerprint(split.world.chronicle.book)==saved and split.world.meta.year==year
    and split.world.planet.climate.season_index==season and split.rng:get_state()==rng)
print("Story editor: short prologue; notes stay reachable; #30 skipped; consequential aid and #151 kept; raw history, clock and RNG intact")
