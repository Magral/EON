local E=require "scripts.eon"
local O=require "scripts.observatory"
local M=require "pixel.migration"
local function ordinary(seed,year)
    local w=E.WorldGen.generate(seed)
    while w.meta.year<year do
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"))
            E.Chronicle.collect(w)
        end
        local rng=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
    end
    return w
end
local function pose(yaw,pitch)
    return {x=333,y=268,radius=203,yaw=yaw,pitch=pitch,cam={mode="orbit",zoom=1}}
end
local function data(w,paint,focus)
    local paths,total=M.visible(w,paint,focus)
    local available=O.migration_routes(w,256,focus)
    assert(#available==total and #paths<=10)
    local list={}
    for _,r in ipairs(available) do list[r.from_region*1000+r.to_region]=r.amount end
    for _,p in ipairs(paths) do
        local r=p.row
        assert(r.amount==list[r.from_region*1000+r.to_region])
        assert(not focus or r.from_region==focus or r.to_region==focus)
        for _,q in ipairs(p.points) do
            assert(q.visible and (q.x-paint.x)^2+(q.y-paint.y)^2<=(paint.radius-7)^2+1e-8)
        end
        assert(p.arrow and #p.points>=2 and p.points[#p.points].along>=12)
        assert(math.abs(p.arrow.ux^2+p.arrow.uy^2-1)<1e-9)
    end
    return paths,total
end

-- Real timed biological events on two unmodified generated planets.
for _,p in ipairs({{87867631,222},{104729,118}}) do
    local w=ordinary(p[1],p[2])
    local stamp=assert(E.Save.boundary_stamp(w))
    local routes=O.migration_routes(w)
    assert(routes[1])
    local r=w.planet.map.regions[routes[1].from_region]
    local yaw=((r.x-.5)/w.planet.map.width-.5)*math.pi*2
    local pitch=(.5-(r.y-.5)/w.planet.map.height)*math.pi
    local paths,total=data(w,pose(yaw,pitch))
    assert(#paths>0 and total>=#paths)
    local filtered=data(w,pose(yaw,pitch),r.id)
    assert(#filtered>0)
    data(w,pose(yaw+math.pi,-pitch),r.id)
    assert(stamp==E.Save.boundary_stamp(w))
    print("PASS natural migration",p[1],p[2],r.id,#paths,#filtered,total)
end

local function fixture(events)
    local w={planet={map={width=16,height=8,regions={}},biosphere={last_migration_events=events}}}
    for y=1,8 do
       for x=1,16 do
          local id=(y-1)*16+x
          w.planet.map.regions[id]={x=x,y=y,id=id}
       end
    end
    return w
end
local wrap=fixture({{from_region=49,to_region=64,amount=3},{from_region=64,to_region=49,amount=2},
    {from_region=49,to_region=64,amount=1},{from_region=49,to_region=49,amount=10}})
local face=data(wrap,pose(math.pi,0),49)
assert(#face==2 and face[1].row.amount==4 and face[1].arrow.ux*face[2].arrow.ux<-.95)
assert(math.abs(face[1].arrow.y-face[2].arrow.y)>2)
local unseen,total=data(wrap,pose(0,0),49)
assert(#unseen==0 and total==2)
local rim=fixture({{from_region=59,to_region=60,amount=3}})
local partial=data(rim,pose(0,0),59)
assert(#partial==1 and partial[1].points[#partial[1].points].along<40)
local empty,count=data(fixture({}),pose(0,0),60)
assert(#empty==0 and count==0)
print("PASS: seam, counterflow, far side, clipped rim and no routes")
