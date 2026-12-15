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

-- Continue the same generated world: successive reverse deliveries can
-- leave a hungry town, mere subsistence or a proper reserve. The delivery
-- recorded after recovery must not take credit for ending the shortage.
while world.meta.year<250 do
    if not V.advance(session) then V.action(session,"story_skip") end
end
V.action(session,"story_open")
local visits,diet={}
book=world.chronicle.book
for _,l in ipairs(session.story_lines) do
    if l.region==41 and not l.species then
        for _,c in ipairs(l.pages) do visits[c.id]=c end
    elseif l.source=="diet" then
        for _,c in ipairs(l.pages) do if c.id=="diet37" then diet=c end end
    end
end
local f113,f119,f120,f126=assert(visits[113]),assert(visits[119]),assert(visits[120]),assert(visits[126])
assert(f113.year==237 and f119.year==243 and f120.year==243 and f126.year==249)
local a,b,c=N.scene(book,f113),N.scene(book,f120),N.scene(book,f126)
assert(a.connection=="reverse" and b.connection=="reverse" and c.connection=="reverse")
assert(a.fact.before.food==0 and a.fact.after.hunger)
assert(b.previous.id==f119.id and not b.fact.before.hunger and b.fact.after.low)
assert(c.repeated.id==f120.id and c.fact.before.low and not c.fact.after.low and not c.fact.after.hunger)
assert(c.fact.before.food>c.fact.transfer.received and c.repeated.transfer.received==c.fact.transfer.received)
local text1=table.concat({N.read(book,f113)}," ")
local text2=table.concat({N.read(book,f120)}," ")
local text3=table.concat({N.read(book,f126)}," ")
assert(text1~=text2 and text2~=text3 and text1~=text3)
assert(text1:find("по-прежнему не хватало",1,true))
assert(text2:find("уже хватало еды",1,true))
assert(text3:find("столько же",1,true) and text3:find("запас уже не был скудным",1,true))
assert(not text3:find("голод",1,true))
assert(diet and diet.year==210 and diet.observation.diet_swap.same_family)
assert(diet.observation.diet_swap.from.id=="cyanobacteria_s15")
assert(diet.observation.diet_swap.to.id=="cyanobacteria_s9_s17")
assert(diet.was:find("Сине-зелёные маты · экотип 15",1,true))
assert(diet.now:find("Сине-зелёные маты · экотип 17",1,true))
assert(select(2,N.read(book,diet)):find("одна разновидность сменила другую",1,true))
print("PASS",text1,text2,text3)

-- Grow a real settlement in the Chronicle without re-rolling houses already
-- visible in chapter 35. A later census may occupy more of the same view.
local Close=require "scripts.settlement_close_art"
local seed=87867631
local land_world=E.WorldGen.generate(seed)
local land_session={world=land_world,rng=E.RNG.for_biosphere(land_world),season_duration=.65}
V.connect(land_session,true)
while land_world.meta.year<255 do
    if not V.advance(land_session) then V.action(land_session,"story_skip") end
end
V.action(land_session,"story_open")
local early,late
for _,l in ipairs(land_session.story_lines) do
    if l.region==59 and not l.species then
        for _,c in ipairs(l.pages) do
            if c.id==35 then early=c elseif c.id==46 then late=c end
        end
    end
end
assert(early and late and early.year==222 and late.year==255)
assert(early.actor==late.actor and early.era==late.era and early.land.id==late.land.id)
assert(early.after.population==60 and late.after.population>111 and late.after.population<112)
local initial=Close.story_sites(seed,early.land,early.era,early.after.population)
local expanded=Close.story_sites(seed,late.land,late.era,late.after.population)
assert(#initial==7 and #expanded==9 and #Close.story_sites(seed,late.land,late.era,0)==0)
for i,p in ipairs(initial) do
    for field,v in pairs(p) do assert(expanded[i][field]==v,"growth relocated "..field) end
end
local same=Close.rasterize(seed,early.land,early.era,7,early.land.light,true,early.after.population)
local grown=Close.rasterize(seed,early.land,early.era,7,early.land.light,true,late.after.population)
assert(#same==#grown and same~=grown,"historical population must change the visible silhouette")
print("PASS settlement illustration",early.year,late.year,#initial,#expanded)
