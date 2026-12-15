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
session.story_raw=true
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
land_session.story_raw=true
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
-- A rear house used to project a solid artificial foundation down to
-- the shared lane. The next front lot appears only as the real town grows.
local function alpha(px,py,pixels)
    local n=Close.HERO_SIZE
    return pixels:byte((math.floor(py*n/96)*n+math.floor(px*n/96))*4+4)
end
local rooted=Close.rasterize(seed,early.land,early.era,7,early.land.light,true,early.after.population,true)
local rooted_later=Close.rasterize(seed,late.land,late.era,7,late.land.light,true,late.after.population,true)
assert(alpha(23,31,same)>220 and alpha(23,31,rooted)<20)
assert(alpha(18,30,rooted)<20 and alpha(18,30,rooted_later)>220)
local ocean={id=59,biome="ocean"}
assert(Close.rasterize(seed,ocean,0,5,9,true,60)==Close.rasterize(seed,ocean,0,5,9,true,60,true))
print("PASS settlement illustration",early.year,late.year,#initial,#expanded)

-- The book's camera composition reserves the same bank at both dates. Its
-- building/sprite footprint must never intersect the procedural wet channel.
local Map=require "scripts.planet_map"
local function verify_bank(land,dims,other_seed)
    local w,h=dims[1],dims[2]
    local placement=assert(V.shore_frame(land,other_seed,w,h))
    local _,_,_,salt=Map.landscape_light(other_seed,land.id,land.light)
    local half=math.min(w,h*1.65)*placement.scale/w*.5
    for row=0,h-1 do
        -- Maximal wetness tests the wide bank envelope, not selected frames.
        local water=Map.forest_channel(salt,land.elevation,1,row/(h-1),placement)
        if water then
            local edge=water.half+1/water.shore+.002
            if placement.center<.5 then assert(placement.center+half<water.center-edge)
            else assert(placement.center-half>water.center+edge) end
        end
    end
    return placement
end
local left=verify_bank(early.land,{768,320},seed)
local same_bank=verify_bank(late.land,{768,320},seed)
assert(left.center==same_bank.center and left.channel==same_bank.channel and left.scale==same_bank.scale)
local right=verify_bank(early.land,{768,320},seed+1)
assert(left.center~=right.center)
verify_bank(late.land,{640,400},seed)
verify_bank({id=97,biome="rainforest",elevation=1,light=10},{768,320},3874973)
assert(not V.shore_frame({id=41,biome="grassland"},seed,768,320))
assert(not V.shore_frame({id=97,biome="ocean"},seed,768,320))
assert(not Map.forest_channel(10,.2,.3,.04,left),"dry forest must not gain invented water")
local extinct=assert(V.chapter_shore({land=late.land,after={population=0}},seed,768,320))
assert(extinct.center==same_bank.center and extinct.channel==same_bank.channel)
assert(not V.chapter_shore({land=late.land,observation=true},seed,768,320))
print("PASS chronicle bank",left.center,same_bank.center,right.center)

-- A natural same-year habitat page without a census and a later recorded
-- delivery show the same forest bank, not two different maps of the site.
local forest_world=E.WorldGen.generate(3874973)
local forest_session={world=forest_world,rng=E.RNG.for_biosphere(forest_world),season_duration=.65}
V.connect(forest_session,true)
while forest_world.meta.year<300 do
    if not V.advance(forest_session) then V.action(forest_session,"story_skip") end
end
V.action(forest_session,"story_open")
local habitat,recovery,delivery
for _,c in ipairs(forest_world.chronicle.book.chapters) do
    if c.region==93 and c.id==120 then habitat=c
    elseif c.region==93 and c.id==121 then recovery=c
    elseif c.region==93 and c.id==123 then delivery=c end
end
assert(habitat and delivery and habitat.year==281 and habitat.year==delivery.year)
assert(habitat.action=="habitat_change" and not habitat.after.population and delivery.after.population>0)
assert(recovery and recovery.year==delivery.year and delivery.previous==recovery.id)
assert(recovery.before.hunger and not recovery.after.hunger)
assert(delivery.before.food==recovery.after.food and delivery.delivered>delivery.before.food)
local forest_book=forest_world.chronicle.book
local prose=N.scene(forest_book,delivery)
assert(prose.trace.recovery_delivery==recovery.id)
local title,body,last=N.read(forest_book,delivery)
assert(prose.repeated.id==109 and prose.repeated.biome=="grassland")
assert(title=="На том же месте" and body:find("присылали еду в степь",1,true))
assert(body:find("на том же месте умеренный лес",1,true) and body:find("от тех же соседей",1,true) and not body:find("столько же",1,true))
assert(last:find("Пастбищникам уже хватало еды",1,true) and last:find("запас всё ещё был скудным",1,true))
-- A link alone is insufficient if the recipient snapshot no longer matches.
local missing={}
for k,v in pairs(delivery) do missing[k]=v end
missing.before={}
for k,v in pairs(delivery.before) do missing.before[k]=v end
missing.before.food=missing.before.food+.001
assert(not N.scene(forest_book,missing).trace.recovery_delivery)
print("PASS",title,body,last)
local before_bank=assert(V.chapter_shore(habitat,3874973,768,320))
local after_bank=assert(V.chapter_shore(delivery,3874973,768,320))
assert(before_bank.center==after_bank.center and before_bank.channel==after_bank.channel)

-- Residents stay on the same side of the water as their actual
-- settlement. Producers remain recognizable producers; no walkers are added.
local Residents=require "scripts.story_resident_layout"
local fern=assert(Residents.forest(late,same_bank))
assert(late.species.id=="spore_fern_s12" and late.species.role=="producer")
assert(#fern==2 and fern[1].size>fern[2].size)
assert(Residents.caption(late):find("Жители: Споровый папоротник",1,true))
local animal=assert(Residents.forest(delivery,after_bank))
assert(delivery.species.id:match("^grazer") and late.species.id~=delivery.species.id)
assert(not Residents.forest(habitat,before_bank))
for _,pair in ipairs{{fern,same_bank},{animal,after_bank}} do
    local points,frame=pair[1],pair[2]
    for _,q in ipairs(points) do
        assert(q.x-q.span*.5>.0 and q.x+q.span*.5<1 and q.y>0)
        assert(math.abs(q.x-frame.channel)>q.span*.5+.145)
    end
end
print("PASS residents",late.species.id,delivery.species.id)

-- A finished slice never advances the world; leaving the reader drops
-- an unfinished worker instead of allowing an old page to alter the view.
local s={view="history",story_open=true,world=land_world}
local year=land_world.meta.year
local function now() return 1 end
s.story_scenery_job={key="earlier",worker=coroutine.create(function()
    coroutine.yield()
    return "pixels"
end)}
V.tick_art(s,now)
assert(s.story_scenery_job and not s.scene_dirty)
V.tick_art(s,now)
assert(not s.story_scenery_job and s.scene_dirty and s.story_scenery.pixels=="pixels")
s.story_scenery_job={worker=coroutine.create(function() error("stale worker ran") end)}
s.view,s.scene_dirty="map",false
V.tick_art(s,now)
assert(not s.story_scenery_job and not s.scene_dirty and land_world.meta.year==year)

-- Reading is presentation state only. It never advances the calendar,
-- changes the selected evidence, or answers an open Creator offer.
local reading={world=forest_world,story_open=true,story_line=1,story_page=1,
    story_lines={{pages={delivery,recovery}}}}
local current_year=forest_world.meta.year
assert(V.action(reading,"story_reading") and reading.story_reading and reading.story_page==1)
assert(V.action(reading,"story_next") and reading.story_reading and reading.story_page==2)
assert(V.action(reading,"story_reading") and not reading.story_reading)
reading.story_wait={actions={{key="observe"}}}
assert(V.action(reading,"story_reading") and not reading.story_reading and reading.story_wait)
reading.story_wait=nil
assert(V.action(reading,"story_reading") and reading.story_reading)
assert(V.action(reading,"story_list") and not reading.story_reading and not reading.story_open)
assert(forest_world.meta.year==current_year)

-- Only occupied lots gain a module; redraw the same settlement at two
-- recorded sizes, without relocating or stretching a single surviving pier.
local function compare_quays(seed,smaller,larger,a_count,b_count)
    assert(smaller.land.biome=="ocean" and larger.land.biome=="ocean")
    assert(smaller.region==larger.region and smaller.era==larger.era)
    assert(smaller.after.population<larger.after.population)
    local A,B=smaller.after.population,larger.after.population
    local site,era,light=smaller.land,smaller.era,smaller.land.light
    local old=Close.story_sites(seed,site,era,A)
    local new=Close.story_sites(seed,site,era,B)
    local low=Close.story_quays(seed,site,era,A)
    local high=Close.story_quays(seed,site,era,B)
    assert(#old==a_count and #new==b_count and #low==#old and #high==#new)
    local sparse=Close.rasterize(seed,site,era,6,light,true,A,false,true)
    local dense=Close.rasterize(seed,site,era,6,light,true,B,false,true)
    assert(sparse~=dense)
    local lanes={{},{}}
    for _,c in ipairs(new) do
        lanes[c.row][#lanes[c.row]+1]=high[c.id]
        local q=high[c.id]
        assert(q.post_left>q.left and q.post_right<q.right and q.post_left<c.x and q.post_right>c.x)
        for t=.10,.94,.13 do
            local yy=q.top+(c.base-q.top)*t
            assert(alpha(q.post_left,yy,dense)>220 and alpha(q.post_right,yy,dense)>220,
                "both house posts must reach the deck")
        end
        if c.id<=#old then
            for k,v in pairs(c) do assert(old[c.id][k]==v,"remaining house moved") end
            for k,v in pairs(q) do assert(low[c.id][k]==v,"remaining quay moved") end
            if c.row==2 then
                -- Front-row modules cannot occlude one another. Keep the
                -- surface plank pixels identical on every surviving deck.
                local function rgba_at(pixels)
                    local n=Close.HERO_SIZE
                    local i=(math.floor((q.top-.25)*n/96)*n+math.floor(c.x*n/96))*4+1
                    return pixels:sub(i,i+3)
                end
                assert(rgba_at(sparse)==rgba_at(dense),"existing deck changed pixels")
            end
        else
            local added=0
            for xx=q.left+.33,q.right-.33,.34 do
                for yy=q.top-q.fascia,q.top+.34,.34 do
                    if alpha(xx,yy,sparse)<60 and alpha(xx,yy,dense)>220 then added=added+1 end
                end
            end
            assert(added>28,"the added deck must appear in formerly open water")
        end
    end
    for _,lane in ipairs(lanes) do
        table.sort(lane,function(a,b) return a.left<b.left end)
        for i=2,#lane do assert(lane[i].left-lane[i-1].right>=1.8,"quay bridged the water gap") end
    end
    local water=0
    for x=4,92,.5 do
        if alpha(x,21,dense)<60 then water=water+1 end
    end
    assert(water>40,"the artificial continuous hull returned")
end

local dock_early,dock_late
for _,entry in ipairs(forest_book.chapters) do
    if entry.id==149 then dock_early=entry
    elseif entry.id==151 then dock_late=entry end
end
assert(dock_early.region==75 and dock_late.region==75 and dock_late.action=="resettle")
compare_quays(3874973,dock_late,dock_early,7,8)
assert(Close.rasterize(seed,early.land,0,6,9,true,60,false,true)==
    Close.rasterize(seed,early.land,0,6,9,true,60,false,false))
print("PASS ocean posts",dock_early.id,dock_late.id)

local growth_world=E.WorldGen.generate(1466206)
local growth_view={world=growth_world,rng=E.RNG.for_biosphere(growth_world),season_duration=.65}
V.connect(growth_view,true)
while growth_world.meta.year<194 do
    if not V.advance(growth_view) then V.action(growth_view,"story_skip") end
end
local small,large
for _,page in ipairs(growth_world.chronicle.book.chapters) do
    if page.id==1 then small=page
    elseif page.id==30 then large=page end
end
assert(small.year==81 and small.region==75 and large.year==169 and large.region==75 and large.action=="growth")
compare_quays(1466206,small,large,7,9)
local _,_,founder_ending=N.read(growth_world.chronicle.book,small)
assert(founder_ending=="Своих припасов у новосёлов было в обрез.")
print("PASS modular ocean growth",small.id,large.id,small.after.population,large.after.population)

-- A population rebound recalls the same society before its recorded decline.
local own_decline
for _,page in ipairs(growth_world.chronicle.book.chapters) do
    if page.id==9 then own_decline=page end
end
local arc=N.scene(growth_world.chronicle.book,large)
assert(arc.trace.growth=="beyond_decline" and arc.trace.growth_prior==9)
assert(own_decline.before.population>own_decline.after.population
    and large.after.population>own_decline.before.population)
local arc_title,arc_text,arc_end=N.read(growth_world.chronicle.book,large)
assert(arc_title=="Больше, чем прежде" and arc_text:find("своих припасов у них было в обрез",1,true))
assert(arc_end:find("до той убыли",1,true))
local other={}
for k,v in pairs(own_decline) do other[k]=v end
other.region=76
local other_arc=N.scene({chapters={small,other,large}},large)
assert(other_arc.trace.growth=="near_double" and other_arc.trace.growth_prior==small.id)
local other_title,other_text,other_end=N.read({chapters={small,other,large}},large)
assert(other_title=="Со дня основания" and other_text:find("почти вдвое",1,true) and not other_end)
assert(N.scene({chapters={other,large}},large).trace.growth==nil)
print("PASS settlement memory",arc_title,arc_text,arc_end)

-- Several deliveries on the same road, with the same amount, during a
-- worsening and then easing shortage. None of them ended the shortage.
local ocean_repeats={}
for _,page in ipairs(forest_book.chapters) do
    if page.region==97 and page.delivered then ocean_repeats[page.id]=page end
end
local prior
for _,pair in ipairs{{119,115,"new","уже иссякли"},{128,119,"deeper","стала острее"},{139,128,"easing","уже была меньше"}} do
    local page=assert(ocean_repeats[pair[1]])
    local plan=N.scene(forest_book,page)
    assert(plan.trace.repeated==pair[2] and plan.trace.shortage_repeat==pair[3])
    assert(page.before.hunger and page.after.hunger and page.before.security==page.after.security)
    local title,body,ending=N.read(forest_book,page)
    assert(title~=prior and body:find(pair[4],1,true) and ending:find("по-прежнему не хватало",1,true))
    prior=title
    print("PASS repeat",page.id,title,body,ending)
end

-- A second world has a slow recovery that stalls below enough food. It must
-- not receive three identical "easing" chapters or claim eventual recovery.
local reef_world=E.WorldGen.generate(1466206)
local reef_session={world=reef_world,rng=E.RNG.for_biosphere(reef_world),season_duration=.65}
V.connect(reef_session,true)
while reef_world.meta.year<300 do
    if not V.advance(reef_session) then V.action(reef_session,"story_skip") end
end
local reef_book=reef_world.chronicle.book
local expected={[61]="new",[67]="easing",[71]="slight",[76]="lasting"}
local verified=0
for _,page in ipairs(reef_book.chapters) do
    if page.region==75 and expected[page.id] then
        local plan=N.scene(reef_book,page)
        assert(plan.trace.shortage_repeat==expected[page.id])
        assert(page.after.hunger and page.after.security==page.before.security)
        print("PASS second repeat",page.id,N.read(reef_book,page))
        verified=verified+1
    end
end
assert(verified==4)

-- Both the departure and the destination remained in the ocean; a new
-- settlement is not a departure from the biome, even in old saves.
assert(dock_late.arrival and dock_late.arrival.id==dock_late.other)
assert(dock_late.arrival.biome=="ocean" and dock_late.arrival.region==76)
assert(dock_late.arrival.food==0 and dock_late.before.food==0 and dock_late.after.food==0)
local old_dock={}
for k,v in pairs(dock_late) do if k~="arrival" then old_dock[k]=v end end
local _,draft,after=N.read(forest_book,dock_late)
assert(draft:find("в тех же водах",1,true) and not draft:find("из океана",1,true))
assert(after:find("припасов нет ни в одном",1,true))
local _,legacy,detail=N.read(forest_book,old_dock)
assert(not legacy:find("в тех же водах",1,true) and not legacy:find("из океана",1,true))
assert(not detail:find("припасов нет ни в одном",1,true))
print("PASS ocean movement",draft,after)
