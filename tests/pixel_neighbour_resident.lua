-- Real ordinary worlds, real chart directions and generated terrain; only
-- Defold resource writes are captured in memory. Not a screenshot test.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Turn=require "scripts.civilization_turn"
local P=require "pixel.patch"
local O=require "pixel.observations"
local S=require "pixel.surface_climate"
local T=require "pixel.towns"
vmath={vector3=function(x,y,z) return {x=x,y=y,z=z} end}
hash=function(x) return x end
local sink=setmetatable({},{__newindex=function() end})
local capture,last,writes=false,nil,0
buffer={VALUE_TYPE_FLOAT32=0,create=function(n) return {n=n,pos={},col={}} end,
 get_stream=function(b,k) return not capture and sink or k=="position" and b.pos or b.col end}
resource={set_buffer=function(_,b) last=b;writes=writes+1 end}
local function same(a,b)
 assert(a.n==b.n)
 for _,key in ipairs({"pos","col"}) do for i,v in ipairs(a[key]) do assert(b[key][i]==v) end end
end
local function standard(seed,least)
 local w=assert(Slots.new_standard(seed,true,true))
 while w.meta.year<least do
  local r=assert(Turn.start(w))
  while r.phase=="seeking" do w,r=Turn.advance_detached(w,function()return true end);assert(w,r) end
  if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
  elseif r.choice_kind=="community" then w=assert(Turn.resolve_community(w,r.choice_id,"delegate",function()return true end)) end
 end
 return w
end
local function verify(seed,year,rid,origin,n,prepared)
 local w=prepared or standard(seed,year)
 assert(w.meta.year==year, "need actual Turn boundary")
 local stamp=E.Save.boundary_stamp(w)
 local m=w.planet.map
 local t,soc=E.Civilization.region(w,rid)
 assert(t and soc and t.population>0)
 local ctx=P.context(seed,vmath.vector3(O.xyz(m,m.regions[origin])),S.snapshot(w,true))
 local x,z=P.coordinates(ctx,O.xyz(m,m.regions[rid]))
 local cx,cz=P.chunk_at(x),P.chunk_at(z)
 assert((origin==rid or math.abs(cx)+math.abs(cz)>=(n==522 and 1 or 3)) and math.abs(x)<900 and math.abs(z)<900)
 capture=false
 local _,f=P.chunk(ctx,cx,cz)
 local key=cx..":"..cz
 local s={ready=true,ctx=ctx,grid={[key]={facts=f}},cx=cx,cz=cz,revision=1}
 local c={x=x,z=z,mode="down",stream=s}
 capture=true
 T.step(c,w);local homes=last
 assert(s.town_resident_vertices==0 and homes.n>3)
 c.mode="ground";T.step(c,w);local both=last
 assert(s.town_resident_vertices==n and both.n==homes.n+n)
 for _,key in ipairs({"pos","col"}) do for i,v in ipairs(homes[key]) do assert(v==both[key][i]) end end
 -- Real ground projection and the map rectangle at the two UI widths.
 local bed=assert(f.bed(x,z))
 local hlen=math.sqrt(11^2+189^2);local elen=math.sqrt(hlen^2+93^2)
 for _,width in ipairs({960,1200}) do
  local area=width*.67;local diam=math.min(area-24,(491-68-32)*8/7)
  local hw=diam*.56;local aspect=math.max(1,math.min(1.46,(area-34)/(2*hw)))
  local hh=38/1.52
  local minx,miny,maxx,maxy=math.huge,math.huge,-math.huge,-math.huge
  for i=homes.n*3+1,#both.pos,3 do
   local dx,dy,dz=both.pos[i]-x,both.pos[i+1]-(bed+1.4),both.pos[i+2]-z
   local u=(189*dx+11*dz)/hlen;local v=(11*93*dx+hlen^2*dy-189*93*dz)/(hlen*elen)
   assert(math.abs(u)<hh*aspect and math.abs(v)<hh)
   local px,py=u*hw/hh,v*hw/hh
   minx,miny,maxx,maxy=math.min(minx,px),math.min(miny,py),math.max(maxx,px),math.max(maxy,py)
  end
  assert(maxx-minx>10 and maxy-miny>10)
  print(("Headless projected resident incl. footprint %dx540: %.1f x %.1f GUI px"):format(width,maxx-minx,maxy-miny))
 end
 local count=writes
 for _,f in ipairs({-.80,-.25,0,.60,-.12,0}) do
  c.x,c.z=x+f*P.SIZE,z-f*20;T.step(c,w);assert(writes==count)
 end
 -- Even after a real cache invalidation neither observation order nor pan
 -- moves, duplicates or replaces the resident on the same streamed bed.
 c.x,c.z=x+15,z-5;c.mode="up";T.step(c,w);same(homes,last)
 c.mode="ground";T.step(c,w);same(both,last)
 local line
 for _,v in ipairs(w.civilization.figures.lines) do if v.society_id==soc.id then line=v;break end end
 assert(line and line.founding.region_id==rid)
 local function invalid(obj,k,bad)
  local old=obj[k];obj[k]=bad;s.town_world=nil;T.step(c,w)
  assert(s.town_resident_vertices==0)
  obj[k]=old;s.town_world=nil;T.step(c,w);same(both,last)
 end
 invalid(t,"population",0);invalid(line.founding,"settlement_id","unrelated")
 invalid(line.portrait_base,"body",false)
 if m.regions[rid].biome=="ocean" then
  invalid(m.regions[rid],"climate_mean_temperature",-.5)
  local waterline,lo,hi=0,math.huge,-math.huge
  for i=homes.n*3+1,#both.pos,3 do
   local y=both.pos[i+1];local level,tr,_,_,ice,_,depth=f.bed(both.pos[i],both.pos[i+2])
   assert(level==waterline and not tr and ice<=.02 and depth<=-.012)
   lo,hi=math.min(lo,y),math.max(hi,y)
  end
  assert(lo<waterline and hi>waterline+.60,"must ride the surface, not stand in mid-air")
  local expected=assert(({filter_a_risen=1.34023657,filter_branch_upright=1.83787068})[line.portrait_base.body])
  assert(math.abs(hi-expected)<.00001,"mesh silhouette must belong to this founding recipe")
  for _,q in ipairs({{0,-.002},{.1,-.15},{.85,-.15}}) do
   local initial=f.bed
   f.bed=function(...)
    local y,tr,sub,col,ice,crown=initial(...)
    return y,tr,sub,col,q[1],crown,q[2]
   end
   s.town_world=nil;T.step(c,w);assert(s.town_resident_vertices==0)
   if q[1]<.35 then same(homes,last) end
   f.bed=initial;s.town_world=nil;T.step(c,w);same(both,last)
  end
 end
 if line.portrait_base.body=="fern_branch_walker" then
  invalid(line.portrait_base,"parent_split",0)
  invalid(line.people[1].portrait,"k",0)
  invalid(w.civilization,"founding_families_version",0)
  -- A real bed is required, not just a drawable production recipe.
  local original=f.bed
  f.bed=function(...)
   local y,tr,sub,col,ice,crown=original(...)
   return y,tr,sub,col,1,crown
  end
  s.town_world=nil;s.revision=s.revision+1;T.step(c,w);assert(s.town_resident_vertices==0)
  f.bed=original;s.town_world=nil;s.revision=s.revision+1;T.step(c,w);same(both,last)
 end
 s.grid[key]=nil;s.revision=s.revision+1;T.step(c,w)
 assert(s.town_resident_vertices==0 and last.n==3)
 s.grid[key]={facts=f};s.revision=s.revision+1;T.step(c,w);same(both,last)
 assert(E.Save.boundary_stamp(w)==stamp)
 print(("OK seed=%d y%d R%d -> R%d chunk %s town=%s vertices=%d world=%s"):format(seed,year,origin,rid,key,t.id,n,stamp))
end
verify(87867631,222,59,58,717)
verify(1047290,87,93,92,948)
-- One drawable silhouette, not the named founder. Same ordinary town from
-- its own chart and from the two neighbors. No GPU or artwork claims.
for _,o in ipairs({69,68,70}) do verify(102606106,176,69,o,783) end
-- Two different source plates, plus the same root form in a second world.
-- The two horizontal neighbors wrap *within* the map row at the date line.
for _,case in ipairs({{69651375,222,{50,80}},{3874973,196,{97}}}) do
 local w=standard(case[1],case[2]);local width=assert(w.planet.map.width)
 for _,rid in ipairs(case[3]) do
  local col=(rid-1)%width;local start=rid-col
  for _,o in ipairs({rid,start+(col-1)%width,start+(col+1)%width}) do
   verify(case[1],case[2],rid,o,522,w)
  end
 end
end
