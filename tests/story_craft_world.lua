-- Real-world integration. No synthetic road, age or ancestry is inserted.
local E=require "scripts.eon"
local N=require "scripts.narrator"
local V=require "scripts.story_view"
local seeds={3874973}
local found=false
for _,seed in ipairs(seeds) do
    local w=E.WorldGen.generate(seed)
    local s={world=w,rng=E.RNG.for_biosphere(w),season_duration=.65}
    V.connect(s,true)
    while w.meta.year<195 do
        if not V.advance(s) then V.action(s,"story_skip") end
        local book=w.chronicle.book
        for i=math.max(1,#book.chapters-5),#book.chapters do
            local c=book.chapters[i]
            if c and (c.action=="open_passage" or c.action=="close_passage" or c.action=="shortfall" or c.action=="recovery") then
                local scene=N.scene(book,c)
                local m=scene.craft
                if m and m.kind=="return" then
                    local t,b=N.read(book,c)
                    assert(m.prior.motif.id==scene.fact.motif.id and m.prior.motif.site==scene.fact.motif.site)
                    assert(m.prior.year<c.year and m.prior.motif.state~=scene.fact.motif.state)
                    print(seed,c.year,c.region,c.actor,c.other,m.prior.year,m.prior.motif.state,c.action)
                    assert(b:find("Семнадцать лет спустя",1,true))
                    print(t..": "..b)
                    found=true
                    break
                end
            end
        end
        if found then break end
    end
    if found then break end
end
assert(found,"no confirmed change of a recurring detail in real-world fixtures")

-- A real pair of journeys: the cost first competes with the amount delivered;
-- on the next visit the book should compare the two deliveries instead.
local world=E.WorldGen.generate(210086374)
local session={world=world,rng=E.RNG.for_biosphere(world),season_duration=.65}
V.connect(session,true)
while world.meta.year<143 do
    if not V.advance(session) then V.action(session,"story_skip") end
end
V.action(session,"story_open")
local line
for _,l in ipairs(session.story_lines) do
    if not l.species and l.region==40 then line=l break end
end
assert(line and #line.pages==2)
local book=world.chronicle.book
local first,next_trip=line.pages[1],line.pages[2]
assert(first.year==142 and next_trip.year==143)
local spent=first.cost-first.delivered
assert(spent<first.delivered and spent>=first.delivered*.90)
assert(N.scene(book,first).trace.journey=="near")
local _,_,closing=N.read(book,first)
assert(closing:find("почти столько же",1,true))
local again=N.scene(book,next_trip)
assert(again.repeated.id==first.id and not again.trace.journey)
assert(next_trip.delivered>first.delivered)
assert(select(3,N.read(book,next_trip)):find("больше припасов, чем в прошлый раз",1,true))
print("PASS",first.year,closing)
