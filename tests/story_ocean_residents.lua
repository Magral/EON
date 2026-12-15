local E=require "scripts.eon"
local V=require "scripts.story_view"
local O=require "scripts.story_ocean_residents"

local function page(seed)
    local world=E.WorldGen.generate(seed)
    local view={world=world,story_raw=true,rng=E.RNG.for_biosphere(world),season_duration=.65}
    V.connect(view,true)
    while world.meta.year<300 do
        if not V.advance(view) then V.action(view,"story_skip") end
    end
    V.action(view,"story_open")
    for _,line in ipairs(view.story_lines) do
        if not line.source and not line.species and line.region==75 then
            return line.pages[4],line.pages[1],world
        end
    end
    error("no Chronicle ocean settlement in fixture")
end

local departure,empty,world=page(3874973)
local exchange=page(1466206)
assert(departure.id==151 and departure.action=="resettle" and departure.species.id=="filter_feeder_s13")
assert(exchange.id==76 and exchange.action=="aid" and exchange.species.id=="filter_feeder")
assert(departure.after.population>65 and departure.after.population<66)
assert(exchange.after.population>203 and exchange.after.population<204)
assert(empty.id==143 and not O.layout(empty,3874973),"an empty ocean is not a census of residents")
for _,pair in ipairs{{departure,3874973},{exchange,1466206}} do
    local c,seed=pair[1],pair[2]
    local a,b=assert(O.layout(c,seed)),assert(O.layout(c,seed))
    assert(a.file=="filter_b" and #a.nodes==2 and #b.nodes==#a.nodes)
    for i,q in ipairs(a.nodes) do
        assert(q.x==b.nodes[i].x and q.y==b.nodes[i].y)
        assert(q.x-q.span*.5>=0 and q.x+q.span*.5<=1)
        assert(q.y-q.size*.5>0 and q.y+q.size*.5<.24,"organisms must remain beneath the quay")
    end
end

local c={land=exchange.land,after={society=exchange.after.society,population=1},species=exchange.species}
assert(#O.layout(c,1466206).nodes==1)
for _,field in ipairs{"terrain","observation","reserve_scene","portrait"} do
    c[field]=true
    assert(not O.layout(c,1466206),"must not reuse the settlement treatment in "..field)
    c[field]=nil
end
c.land={biome="wetland"}
assert(not O.layout(c,1466206))
c.land=exchange.land
c.species={id="grazer",habitats={ocean=.3}}
assert(not O.layout(c,1466206))
c.species={id="unknown_atlas_family",habitats={ocean=.99}}
assert(not O.layout(c,1466206))
c.species=exchange.species
c.after.society=nil
assert(not O.layout(c,1466206))

local w,h=133,97
local flat=string.rep(string.char(57,147,168,255),w*h)
local phase=O.layout(departure,3874973).phase
local section=O.section(flat,w,h,phase)
local shore=math.ceil(.298*(h-1))*w*4+1
assert(#section==#flat and section~=flat)
assert(section:sub(shore)==flat:sub(shore),"water section must not change the surface or sky")
assert(O.section(flat,w,h,phase)==section)
-- Render the existing panorama and the same chapter with the underwater
-- callback. Compare the upper art and the complete serialized world state,
-- not merely the chapter count. An empty chapter never invokes the callback.
local function clone(x)
    if type(x)~="table" then return x end
    local out={}
    for k,v in pairs(x) do out[k]=clone(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local previous_sys,previous_gui,previous_vmath,previous_socket=sys,gui,vmath,socket
local saves={}
sys={load=function(path) return clone(saves[path] or {}) end,
    save=function(path,record) saves[path]=clone(record); return true end}
gui={set_texture=function() end}
vmath={vector4=function() return {} end}
socket={gettime=function() return 0 end}

local rendered,marked=0,0
local function render(chapter,water)
    local pixels
    local ui={box=function() end,text=function() end,colors={},upload=function(_,name,width,height,p)
        assert(#p==width*height*4)
        pixels=p
        rendered=rendered+1
        return true
    end}
    if water then
        ui.water_residents=function(_,shown,_,_,_,_,layout)
            assert(shown==departure and #layout.nodes==2)
            marked=marked+1
        end
    end
    local session={world=world,dynamic_textures={},view="history",story_open=true}
    V.picture(session,ui,chapter,0,0,506,296)
    if session.story_scenery_job then
        assert(not pixels,"a partly painted image must not be uploaded")
        V.tick_art(session,socket.gettime)
        V.picture(session,ui,chapter,0,0,506,296)
    end
    return pixels
end
assert(E.Save.save(world,"story_ocean"))
local old=clone(saves)
local normal=render(departure,false)
local underwater=render(departure,true)
local no_residents=render(empty,true)
saves={} -- Compare independent snapshots, not the extra backup file.
assert(E.Save.save(world,"story_ocean"))
gui,vmath,sys,socket=previous_gui,previous_vmath,previous_sys,previous_socket
assert(equal(old,saves),"showing a chapter changes the save")
assert(normal~=underwater and no_residents and rendered==3 and marked==1)
local first_surface=math.ceil(.298*(320-1))*768*4+1
assert(normal:sub(first_surface)==underwater:sub(first_surface),
    "quay and part of the foreground above the water section are unchanged")
print("Story ocean residents: real positive/empty chapters; measured underwater bounds; unchanged upper art")

-- Compare the painter separately: household counts, chapter number and
-- neighbouring land in the current world cannot move the historic sky.
local Sea=require "scripts.story_seascape"
local archive=clone(departure.land)
local function paint(r,seed)
    return Sea.rasterize(r,seed or 3874973,187,94,506/296)
end
local art=paint(archive)
assert(#art==187*94*4 and art==paint(archive))
assert(art~=paint(archive,1466206))
assert(equal(archive,departure.land),"the artist changed a historical record")
local horizon=math.floor(.42*94+.5)*187*4
local other=clone(archive)
other.biomass=.99
assert(art:sub(horizon+1)==paint(other):sub(horizon+1))
assert(art:sub(1,horizon)~=paint(other):sub(1,horizon))
other=clone(archive)
other.moisture=.90
assert(art:sub(1,horizon)==paint(other):sub(1,horizon))
assert(art:sub(horizon+1)~=paint(other):sub(horizon+1))
other=clone(archive)
other.light=13
assert(art~=paint(other))
print("Story ocean light: seeded banks, surface bands, historical moisture and biomass")

-- Real ocean page bytes are unaffected by suspending and resuming its painter.
local view=require "scripts.story_view"
local steps=0
local job={key="real ocean",worker=coroutine.create(function()
    return Sea.rasterize(archive,3874973,187,94,506/296,function()
        steps=steps+1
        coroutine.yield()
    end)
end)}
local state={view="history",story_open=true,story_scenery_job=job}
local function time() return 0 end
for i=1,23 do
    view.tick_art(state,time)
    assert(steps==i and state.story_scenery_job==job and not state.story_scenery)
end
view.tick_art(state,time)
assert(state.story_scenery.pixels==art and state.scene_dirty and not state.story_scenery_job)
local stale={view="planet",story_open=true,story_scenery_job={worker=coroutine.create(function() error("stale render") end)}}
view.tick_art(stale,time)
assert(not stale.story_scenery_job and not stale.story_scenery and not stale.scene_dirty)
print("Story ocean light: interrupted background is byte-exact and leaving cancels pending work")
