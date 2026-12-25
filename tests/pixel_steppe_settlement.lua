local E=require "scripts.eon"
local Patch=require "pixel.patch"
local Towns=require "pixel.towns"
local last_buffer
hash=function(s) return s end
buffer={VALUE_TYPE_FLOAT32=0,create=function(n) return {n=n,position={},color={}} end,get_stream=function(b,s) return b[s] end}
resource={set_buffer=function(_,b) last_buffer=b end}
local W,T=require "scripts.world_slots",require "scripts.civilization_turn"
local Civic,Observe=require "scripts.civic_illustration",require "pixel.observations"
local seed=3874973
local w=assert(W.new_standard(seed,true,true))
local turns=0
repeat
 local r=assert(T.start(w)); turns=turns+1;assert(turns<=24)
 while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r) end
 if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
 elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
 else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet",r.phase) end
until w.meta.year>=182
assert(w.meta.year==182 and w.planet.climate.season_index==1 and turns==24 and E.Save.boundary_stamp(w)=="6a8da41c")
local id=101;local site=w.planet.map.regions[id]
local t,s=E.Civilization.region(w,id)
assert(t and s and s.species_id=="burrower" and Civic.nornik_settlement_ratio(w,site,t,s))
print("REAL",site.biome,t.id,t.population,s.id,s.technology.era,Civic.nornik_settlement_ratio(w,site,t,s))
local xx,yy,zz=Observe.xyz(w.planet.map,site)
vmath={vector3=function(x,y,z) return {x=x,y=y,z=z} end}
local climate=require "pixel.surface_climate"
local ctx=Patch.context(seed,vmath.vector3(xx,yy,zz),climate.snapshot(w,true))
local grid={}
local mesh,facts=Patch.chunk(ctx,0,0)
print("CENTER",facts.bed(0,0));grid["0:0"]={facts=facts}
local live={x=0,z=0,mode="down",stream={ready=true,revision=1,ctx=ctx,grid=grid}}
Towns.step(live,w);assert(live.stream.town_resident_vertices==0);local foundations=last_buffer
live.mode="ground";Towns.step(live,w);local combined=last_buffer
assert(live.stream.town_resident_vertices==1422 and combined.n<8000)
for i,v in ipairs(foundations.position) do assert(combined.position[i]==v) end
for i,v in ipairs(foundations.color) do assert(combined.color[i]==v) end
local m=live.stream.town_resident_vertices;print("ACTUAL BUFFER",m,foundations.n,combined.n,E.Save.boundary_stamp(w))
assert(E.Save.boundary_stamp(w)=="6a8da41c")
local pos=combined.position;local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
for i=foundations.n*3+1,#pos do local k=(i-1)%3+1;lo[k]=math.min(lo[k],pos[i]);hi[k]=math.max(hi[k],pos[i]) end
print("resident extent",table.concat(lo,","),table.concat(hi,","))
assert(hi[2]-lo[2]>2.5 and hi[1]-lo[1]>2.0,"clear, larger nornik relief")
local line
for _,v in ipairs(w.civilization.figures.lines) do if v.society_id==s.id then line=v;break end end
assert(line and line.founding.region_id==101)
local original=line.portrait_base.body
line.portrait_base.body=false
live.stream.town_world=nil
Towns.step(live,w)
assert(live.stream.town_resident_vertices==0 and last_buffer.n==foundations.n)
for i,v in ipairs(foundations.position) do assert(last_buffer.position[i]==v) end
for i,v in ipairs(foundations.color) do assert(last_buffer.color[i]==v) end
line.portrait_base.body=original
sys={get_config_int=function(_,v)return v end}
package.loaded.socket={gettime=function()return 0 end}
local Camera=require "pixel.approach"
local cam=Camera.new({facts={yaw=0,pitch=0}})
assert(Camera.toggle(cam,w,site,climate.snapshot(w,true)) and cam.close_zoom==2.45)
-- Reuse the actual terrain facts here. No native engine aspect or timing
-- claim: this isolates the optical transition and preserves its bookmark.
cam.stream.ready=true;cam.stream.grid["0:0"]={facts=facts};cam.stream.queue={}
for i=1,160 do Camera.step(cam,.06,true);if cam.mode=="ground" then break end end
assert(cam.mode=="ground" and cam.lzoom==2.45)
assert(Camera.toggle(cam,w,site) and cam.return_site.close_zoom==2.45)
Camera.step(cam,.0001,true)
assert(math.abs(cam.lzoom-2.45)<.001,"ascent begins at ground zoom")
for i=1,80 do Camera.step(cam,.06,true);if cam.mode=="orbit" then break end end
assert(cam.mode=="orbit")
assert(Camera.toggle(cam,w,site) and cam.close_zoom==2.45 and cam.x==0 and cam.z==0)
-- Explicit history focus away resets the framing. An unsigned body can
-- never activate the close portrait on the same geographic site.
Camera.focus(cam,w,site);line.portrait_base.body=false
assert(Camera.toggle(cam,w,site) and cam.close_zoom==1.52)
line.portrait_base.body=original
assert(E.Save.boundary_stamp(w)=="6a8da41c")
print("STEPPE SETTLEMENT ACTUAL: stable 24-turn world, supported forecourt, original architecture behind provenance rejection, exact 2.45 bookmark and 1.52 unsigned fallback")
