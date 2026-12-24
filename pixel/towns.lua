-- Only draws visible settlements. The module never changes the world or its RNG.
local Patch=require "pixel.patch"
local Observe=require "pixel.observations"
local PlanetMap=require "scripts.planet_map"
local Filter=require "pixel.resident_filter"
local Reef=require "pixel.reef"
local Civic=require "scripts.civic_illustration"
local Placement=require "pixel.resident_placement"
local Grazer=require "pixel.resident_grazer"
local GrazerHump=require "pixel.resident_grazer_hump"
local FernBranch=require "pixel.resident_fern_branch"
local Fern=require "pixel.resident_fern"
local open_bed={temperate_forest=true,boreal_forest=true,rainforest=true,grassland=true,savanna=true}
-- Scenery only: a few anatomy cues for supported land residents, not agents.
local function resident_shape(species,seed,world,region,town,society)
 if not species or species.extinct then return end
 local source=species.lineage_id or species.id
 local root=type(source)=="string" and source:match("^[^/]+")
 if root=="grazer" and species.role=="herbivore" then
  -- Never use the earlier natural grazer_a silhouette as a person for
  -- an unsigned or disconnected registry. The other textures are unchanged.
  if Civic.is_grazer_a(species,seed) then
   if Civic.grazer_settlement_ratio(world,region,town,society,species) then return "grazer_upright" end
   return
  end
  -- The broad-backed form uses the same local registry as its picture.
  -- Never replace a missing confirmed grazer_b with the wild quadruped
  -- on registered worlds. Preserve the existing unregistered route.
  if Civic.is_grazer_b(species,seed) and world.civilization.founding_families_version==1 then
   if Civic.grazer_hump_settlement_ratio(world,region,town,society,species) then return "grazer_hump" end
   return
  end
  return "grazer"
 end
 if root=="burrower" then
  -- The field-guide quadruped is not a resident proxy. A signed local
  -- formation recipe is shared with the close panorama and the map card.
  if species.id=="burrower" and species.role=="herbivore" and open_bed[region.biome]
     and Civic.nornik_settlement_ratio(world,region,town,society) then return "burrow_upright" end
  return
 end
 if root=="spore_fern" and Civic.is_nested_fern(species) then
  if Civic.local_resident_plate(world,region,town,society,species)=="fern_branch_walker" then return "fern_branch" end
  return
 end
 if root=="spore_fern" and Civic.fern_settlement_ratio(world,region,town,society,species) then
  return "fern_mobile"
 end
end
local function rooted_lineage(species,region)
 local lineage=species and (species.lineage_id or species.id)
 return species and species.role=="producer" and lineage and lineage:match("^[^/]+")=="spore_fern"
  and (region.biome=="rainforest" or region.biome=="temperate_forest")
end
local M={}
local floor,sin,cos,sqrt=math.floor,math.sin,math.cos,math.sqrt
local function paint(c,k)
 return {c[1]*k,c[2]*k,c[3]*k}
end
local FIGURE_RANGE=28
local function season(world)
 local climate=world.planet.climate
 return climate and climate.current_season_index
end
function M.ice_blocked(cam,world,region)
 local s=cam.stream
 if cam.mode~="ground" or not s or not s.ready or s.town_revision~=s.revision
    or s.town_world~=world or s.town_year~=world.meta.year or s.town_season~=season(world)
    or s.site_world~=world or s.site_year~=world.meta.year or s.site_season~=season(world) then return end
 local proof=s.town_ice and s.town_ice[region]
 if proof and (cam.x-proof.x)^2+(cam.z-proof.z)^2<=FIGURE_RANGE^2 then
  return proof.id
 end
end
local FIGURE_LIMIT=8
local FACING={{1,0},{.8660254,-.5},{.8660254,.5},{.7071068,-.7071068},{.7071068,.7071068}}
function M.step(cam,world)
 local s=cam.stream
 if not s or not s.ready then return end
 local figures=cam.mode=="ground"
 local current_season=season(world)
 if s.town_world==world and s.town_year==world.meta.year and s.town_season==current_season
    and (s.town_figures==figures or not s.town_ground_supported) then
  if s.town_revision==s.revision then return end
  -- A streamed chart has an immutable bed for each coordinate. Rebuild only
  -- when a bed queried by the previous placement becomes available or goes away.
  local unchanged=s.town_beds~=nil
  for k,loaded in pairs(s.town_beds or {}) do
   if loaded~=(s.grid[k]~=nil) then unchanged=false;break end
  end
  if unchanged then s.town_revision=s.revision;return end
 end
 local beds={}
 local function bed(x,z,wants_crown)
  local dt,size=Patch.STEP,Patch.SIZE
  local i,j=floor((x-dt)/size+.5),floor((z-dt)/size+.5)
  local k=i..":"..j
  local tile=s.grid[k]
  beds[k]=tile~=nil
  if tile then return tile.facts.bed(x,z,wants_crown) end
 end
 s.town_figures=figures
 s.town_ground_supported=false
 local vertices={}
 local function tri(a,b,c,ink)
  for _,p in ipairs({a,b,c}) do vertices[#vertices+1]={p,ink} end
 end
 local function quad(a,b,c,d,ink) tri(a,b,c,ink);tri(a,c,d,ink) end
 local function slab(x,z,y,w,d,h,top,side)
  local a,b,c,e={x-w,y,z-d},{x+w,y,z-d},{x+w,y,z+d},{x-w,y,z+d}
  local A,B,C,E={x-w,y+h,z-d},{x+w,y+h,z-d},{x+w,y+h,z+d},{x-w,y+h,z+d}
  quad(A,B,C,E,top);quad(a,b,B,A,paint(side,.85));quad(b,c,C,B,paint(side,.69))
  quad(c,e,E,C,side);quad(e,a,A,E,paint(side,1.08))
 end
 -- Deterministic silhouettes fitted to the same three-dimensional bed as
 -- houses. Primitive groups keep coherent contact, highlights and shade.
 local function illustration(kind,x,z,y,scale,face,ink,facing)
  local a,b=facing[1],facing[2]
  local function p(u,v,w) return {x+(face*u*a-w*b)*scale,y+v*scale,z+(face*u*b+w*a)*scale} end
  local dark=paint(ink,.55)
  local sun=paint(ink,1.14)
  if kind=="grazer" then
   -- Tall shoulder, sloping barrel, dropped browsing muzzle, four supports.
   -- Offset far hooves so the paired legs do not collapse into one stripe.
   for _,d in ipairs({-.29,.25}) do
    for _,q in ipairs({{-.60,-.70,.47},{.48,.57,.53}}) do
     local a,b,k=q[1],q[2],q[3]
     local shift=d<0 and .17 or 0
     local c=d<0 and dark or paint(ink,.74)
     quad(p(a-.118,.93,d),p(a+.14,.93,d),p(b+.10+shift,k,d),p(b-.09+shift,k,d),c)
     quad(p(b-.09+shift,k,d),p(b+.10+shift,k,d),p(b+.19+shift,.025,d+.035),
          p(b-.004+shift,.025,d+.035),c)
     tri(p(b-.004+shift,.025,d+.035),p(b+.28+shift,.025,d+.035),p(b+.16+shift,.115,d),dark)
    end
   end
   local a,b,c,d,e,f={-.91,1.01},{-.76,1.53},{-.02,1.78},{.55,1.57},{.75,1.14},{.46,.92}
   local g={-.43,.87}
   local loop={a,b,c,d,e,f,g}
   for i,q in ipairs(loop) do
    local v=loop[i%#loop+1]
    tri(p(q[1],q[2],.34),p(v[1],v[2],.34),p(-.11,1.26,.43),paint(ink,.83+i*.037))
    quad(p(q[1],q[2],-.29),p(v[1],v[2],-.29),p(v[1],v[2],.34),p(q[1],q[2],.34),
         q[2]>1.39 and sun or paint(ink,.80))
   end
   quad(p(.31,1.53,-.25),p(.65,1.56,-.22),p(1.11,.63,-.17),p(.88,.52,-.16),dark)
   quad(p(.31,1.53,.34),p(.65,1.56,.31),p(1.17,.65,.16),p(.88,.52,.19),ink)
   quad(p(.65,1.56,-.22),p(.65,1.56,.31),p(1.17,.65,.16),p(1.11,.63,-.17),sun)
   quad(p(.88,.52,.19),p(1.26,.64,.14),p(1.44,.42,.14),p(1.09,.34,.19),paint(ink,.87))
   quad(p(.88,.52,-.16),p(1.26,.64,-.14),p(1.26,.64,.14),p(.88,.52,.19),sun)
   quad(p(1.26,.64,-.14),p(1.26,.64,.14),p(1.44,.42,.14),p(1.44,.42,-.14),dark)
   tri(p(1.05,.61,.144),p(.94,.81,.19),p(1.23,.65,.15),paint(ink,1.21))
  elseif kind=="fern_branch" then
   FernBranch.draw(p,quad,tri)
  elseif kind=="fern_mobile" then
   Fern.draw(p,quad,tri)
  elseif kind=="grazer_upright" then
   Grazer.draw(p,quad,tri,ink,paint)
  elseif kind=="grazer_hump" then
   GrazerHump.draw(p,quad,tri,ink,paint)
  elseif kind=="burrow_upright" then
   -- Standing reconstruction of the local founding form: compact legs,
   -- broad digging claws, long muzzle and three overlapping dorsal plates.
   -- Tapered closed-depth cells, not upright planes; fixed resting pose.
   local shell={.84,.53,.27}
   local rim={.99,.74,.44}
   local claw={.94,.83,.57}
   local shade={.20,.135,.108}
   local function cell(a0,a1,w0,w1,y0,y1,b0,b1,k0,k1,c)
    local A,B,C,D=p(a0,y0,w0),p(a1,y0,w0),p(a1,y0,w1),p(a0,y0,w1)
    local E,F,G,H=p(b0,y1,k0),p(b1,y1,k0),p(b1,y1,k1),p(b0,y1,k1)
    quad(E,F,G,H,paint(c,1.17))
    quad(A,B,F,E,paint(c,.61));quad(B,C,G,F,paint(c,.75))
    quad(C,D,H,G,c);quad(D,A,E,H,paint(c,.84))
   end
   -- Both rear supports meet the bed. The nearer foot is offset forward
   -- so legs read as a pair even in the orthographic slope view.
   cell(-.36,.06,-.31,-.055,.019,.77,-.34,.04,-.27,-.054,dark)
   cell(-.13,.37,.036,.34,.019,.80,-.25,.13,.025,.27,paint(ink,.79))
   cell(-.42,.19,-.29,.29,.69,1.67,-.31,.27,-.31,.31,ink)
   -- The pelvis and tail stay behind the two small upright front arms.
   cell(-.97,-.39,-.115,.11,.14,.78,-.60,-.28,-.18,.19,paint(ink,.76))
   cell(.13,.41,-.43,-.24,.94,1.55,-.03,.22,-.41,-.23,paint(ink,.72))
   cell(.15,.43,.22,.46,.91,1.59,-.02,.23,.22,.43,paint(ink,1.01))
   -- Flat digging muzzle projects forwards; brow and black tip are
   -- visible without human-like eye whites or clothing.
   cell(-.18,.37,-.25,.25,1.60,2.14,-.27,.39,-.21,.21,shell)
   cell(.25,.68,-.18,.18,1.64,1.91,.25,.59,-.20,.20,paint(ink,1.15))
   quad(p(.679,1.66,-.13),p(.679,1.66,.13),p(.652,1.77,.13),p(.652,1.77,-.13),shade)
   tri(p(.30,1.92,.221),p(.42,1.89,.221),p(.34,1.82,.239),shade)
   -- Three stepped plate faces wrap over the spine. No extra physics or
   -- character bones; folds are already visible below a full house's roof.
   local steps={{-.58,.85,.27},{-.56,1.13,.30},{-.52,1.38,.33},{-.39,1.62,.29}}
   for i=1,3 do
    local h,k=steps[i],steps[i+1]
    quad(p(h[1],h[2],-h[3]),p(k[1],k[2],-k[3]),p(k[1],k[2],k[3]),p(h[1],h[2],h[3]),
        paint(shell,i%2==0 and .91 or 1.07))
    quad(p(h[1],h[2],h[3]),p(k[1],k[2],k[3]),p(k[1]+.20,k[2]-.07,k[3]+.025),
        p(h[1]+.18,h[2]-.12,h[3]+.035),paint(rim,.82+i*.045))
   end
   for _,w in ipairs({-.34,.32,.412}) do
    tri(p(.23,.99,w),p(.40,.98,w),p(.49,.81,w),claw)
    tri(p(.30,.99,w+.025),p(.40,.98,w+.025),p(.53,.87,w+.025),paint(claw,.78))
   end
  end
 end
 local function footprint(shape,mark,size)
  local x,z=mark.x,mark.z
  local _,_,_,ground=bed(x,z)
  if not ground then return end
  local w,d=((shape=="fern_mobile" or shape=="fern_branch") and .68 or shape=="grazer" and .85 or shape=="grazer_upright" and .61 or shape=="grazer_hump" and .63 or .75)*size,
    ((shape=="fern_mobile" or shape=="fern_branch") and .51 or shape=="grazer" and .48 or shape=="grazer_upright" and .46 or shape=="grazer_hump" and .47 or .43)*size
  local center={x,mark.y+.022,z}
  local ring={}
  for i=0,5 do
   local a=i*math.pi/3
   local u,v=cos(a)*w,sin(a)*d
   local px,pz=x+u*mark.facing[1]-v*mark.facing[2],z+u*mark.facing[2]+v*mark.facing[1]
   local y=bed(px,pz)
   if not y or y<.4 then return end
   ring[i+1]={px,y+.026,pz}
  end
  local dark=paint(ground,.73)
  for i=1,6 do tri(ring[i],ring[i%6+1],center,dark) end
 end
 local function vault(x,z,y,w,d,h,ink,profile)
  local bark=profile==1 and {.505,.369,.223} or profile==2 and {.445,.337,.227}
     or profile==3 and {.567,.405,.261} or {.55,.38,.235}
  local top=profile==1 and {.44,.52,.245} or profile==2 and {.29,.43,.207}
     or profile==3 and {.45,.46,.29} or paint(ink,1.04)
  local width=(profile==1 and .45 or profile==2 and .29 or .33)*w
  local entry_h=(profile==1 and .61 or profile==3 and .49 or .56)*h
  local front=z+d+.018
  local crown=profile==1 and .72 or profile==3 and 1.24 or 1
  local function at(a,q)
   local s=math.max(0,sin(a))
   local c=cos(a)
   local r=profile==2 and (1-.12*q*s) or 1
   local drift=profile==2 and (.16+.12*q)*s or 0
   return {x+w*(c*r+drift),y+h*s^crown*(1+(profile==2 and .09*q or 0)),z+q*d}
  end
  -- Solid rear cut and a recessed, readable opening on the sunlit face.
  for i=0,11 do
   local a,b=i*math.pi/12,(i+1)*math.pi/12
   local p,q=at(a,-1),at(b,-1)
   tri(p,q,{x,y,z-d},paint(bark,.83))
  end
  for i=0,19 do
   local a,b=i*math.pi/20,(i+1)*math.pi/20
   local p,q=at(a,1),at(b,1)
   local lo=(math.abs((p[1]+q[1])*.5-x)<width) and y+entry_h or y
   quad(p,q,{q[1],math.min(q[2],lo),front},{p[1],math.min(p[2],lo),front},paint(bark,.82+.16*sin(a)+.045*(i%3)))
  end
  slab(x,z+d-.22,y,width,.025,entry_h,{.12,.10,.069},{.12,.10,.069})
  for i=0,7 do
   local a,b=i*math.pi/8,(i+1)*math.pi/8
   local k=.66+.47*sin(a+.28)+.09*(i%2)
   quad(at(a,-1),at(b,-1),at(b,1),at(a,1),paint((i>=2 and i<=5) and top or ink,k))
   if i>=2 and i<=5 then
    local j0=.11+(i%3)*.10
    local p1,p2,p3,p4=at(a,-.52),at(b,-.52),at(b,j0),at(a,j0)
    for _,p in ipairs({p1,p2,p3,p4}) do p[2]=p[2]+.025 end
    quad(p1,p2,p3,p4,paint(top,k*1.24))
   end
  end
  for _,q in ipairs({-.86,.69}) do
   for i=0,7 do
    local a,b=i*math.pi/8,(i+1)*math.pi/8
    local band=profile==2 and .042 or .07
    local p1,p2,p3,p4=at(a,q-band),at(b,q-band),at(b,q+band),at(a,q+band)
    for _,p in ipairs({p1,p2,p3,p4}) do p[2]=p[2]+.07 end
    quad(p1,p2,p3,p4,paint(ink,1.18))
   end
  end
  slab(x,z+d+.36,y-.08,width+.10,.35,.12,{.59,.48,.30},{.40,.33,.23})
  for _,side in ipairs({-1,1}) do
   slab(x+side*width,z+d+.045,y,.077,.085,entry_h*.92,paint(ink,1.07),paint(ink,.71))
   local wx=x+side*w*.58
   local k=profile==1 and .16 or .105
   local light=profile==2 and {.75,.79,.43} or {.90,.74,.34}
   slab(wx,z+d+.055,y+h*.35,k,.043,profile==3 and .28 or .19,light,{.67,.43,.20})
  end
 end
 local function platform(p)
  local _,_,_,ground=bed(p.x,p.z)
  ground=ground or {.52,.40,.25}
  local stone={ground[1]*.70+.14,ground[2]*.74+.10,ground[3]*.71+.078}
  local y=p.hi+.09
  local border={{-1,-1},{1,-1},{1,1},{-1,1}}
  for j,pt in ipairs(border) do
   local nxt=border[j%4+1]
   for i=0,3 do
    local function point(f)
     local x=p.x+(pt[1]+(nxt[1]-pt[1])*f)*p.w
     local z=p.z+(pt[2]+(nxt[2]-pt[2])*f)*p.d
     local h=bed(x,z) or p.lo
     return {x,math.min(y-.03,h-.09),z},{x,y,z}
    end
    local a,b=point(i/4)
    local c,d=point((i+1)/4)
    quad(a,c,d,b,paint(stone,({.72,.59,.85,.96})[j]*(.89+.10*((i+j)%3))))
   end
  end
  local x,z,w,d=p.x,p.z,p.w,p.d
  quad({x-w,y,z-d},{x+w,y,z-d},{x+w,y,z+d},{x-w,y,z+d},stone)
  return y,stone
 end
 local function dwelling(p,y,stone,h,i)
  local x,z,w,d=p.x,p.z,p.w,p.d
  w,d=w*.90,d*.91
  local lintel=y+h*.68
  local rise=h*(.28+(i%3)*.035)
  local ridge=x+w*((i%3)-1)*.12
  local front=z+d
  local door=w*.25
  local entrance=y+h*.41
  local plaster={.79,.65,.44}
  local side=paint(plaster,.71)
  local function frontwall(lo,hi,B,T,ink)
   if hi>lo then quad({lo,B,front},{hi,B,front},{hi,T,front},{lo,T,front},ink) end
  end
  frontwall(x-w,x-door,y,lintel,plaster)
  frontwall(x+door,x+w,y,lintel,plaster)
  frontwall(x-door,x+door,entrance,lintel,plaster)
  quad({x-door,y,front-.05},{x+door,y,front-.05},{x+door,entrance,front-.05},{x-door,entrance,front-.05},{.159,.113,.075})
  quad({x-w,y,z-d},{x+w,y,z-d},{x+w,lintel,z-d},{x-w,lintel,z-d},side)
  quad({x-w,y,z-d},{x-w,y,front},{x-w,lintel,front},{x-w,lintel,z-d},paint(plaster,.82))
  quad({x+w,y,front},{x+w,y,z-d},{x+w,lintel,z-d},{x+w,lintel,front},paint(plaster,.68))
  local cap=lintel+rise
  for _,zz in ipairs({z-d,front}) do
   tri({x-w,lintel,zz},{x+w,lintel,zz},{ridge,cap,zz},paint(plaster,.79))
  end
  local roof=i%3==0 and {.56,.324,.183} or i%3==1 and {.65,.358,.196} or {.56,.413,.244}
  for edge=-1,1,2 do
   local far=x+edge*w*1.14
   for j=0,5 do
    local a=z-d-.15+(2*d+.30)*j/6
    local b=z-d-.15+(2*d+.30)*(j+1)/6
    local tint=paint(roof,(edge==-1 and .85 or 1.07)*(.94+.05*((j+i)%3)))
    quad({ridge,cap+.07,a},{far,lintel-.07,a},{far,lintel-.07,b},{ridge,cap+.07,b},tint)
   end
  end
  local wx0,wx1,wz=x-w*.76,x-w*.49,front+.013
  quad({wx0,y+h*.32,wz},{wx1,y+h*.32,wz},{wx1,y+h*.44,wz},{wx0,y+h*.44,wz},paint(stone,.55))
  local dx=door+.085
  local z1=front+.39
  local z2=front+.10
  local lo=math.max(y-.52,math.min(y-.045,bed(x,z1) or p.lo))
  slab(x,(z1+z2)*.5,lo-.07,dx,(z1-z2)*.5,y-lo+.06,stone,paint(stone,.80))
 end
 local function footway(from,to)
  local ax,az=from.x,from.z+from.d+.38
  local bx,bz=to.x,to.z+to.d+.38
  local dx,dz=bx-ax,bz-az
  local distance=sqrt(dx*dx+dz*dz)
  if distance<.1 then return end
  local steps=math.max(1,math.ceil(distance/.31))
  local ox,oz=-dz/distance*.28,dx/distance*.28
  for j=0,steps-1 do
   local s,e=j/steps,(j+1)/steps
   local x,z=ax+dx*s,az+dz*s
   local xx,zz=ax+dx*e,az+dz*e
   local y,_,level=bed((x+xx)*.5,(z+zz)*.5)
   local yl,_,left=bed((x+xx)*.5+ox,(z+zz)*.5+oz)
   local yr,_,right=bed((x+xx)*.5-ox,(z+zz)*.5-oz)
   if y and yl and yr and y>0 and (left or yl)==(level or y) and (right or yr)==(level or y) then
    local h1,h2,h3,h4=y,y,y,y
    local offset=.028
    if (level and y~=level) or (left and yl~=left) or (right and yr~=right) then
     offset=.038
     h1=bed(x+ox,z+oz) or y
     h2=bed(xx+ox,zz+oz) or y
     h3=bed(xx-ox,zz-oz) or y
     h4=bed(x-ox,z-oz) or y
    end
    if math.max(h1,h2,h3,h4)-math.min(h1,h2,h3,h4)<=.96 then quad({x+ox,h1+offset,z+oz},{xx+ox,h2+offset,zz+oz},{xx-ox,h3+offset,zz-oz},{x-ox,h4+offset,z-oz},
     paint({.60,.50,.29},.88+.037*(j%4))) end
   end
  end
 end
 local towns=Observe.live(world)
 local societies,species={},{}
 for _,v in ipairs(world.civilization.societies or {}) do societies[v.id]=v end
 for _,v in ipairs(world.planet.biosphere.species or {}) do species[v.id]=v end
 local map=world.planet.map
 local illustrated,figure_vertices=0,0
 local pending,swimmers={},{}
 local sea_sites={}
 for _,t in ipairs(towns) do sea_sites[t.region_id]=(sea_sites[t.region_id] or 0)+1 end
 local marine_ice,seen_sites={},{}
 for _,t in ipairs(towns) do
  local region=map.regions[t.region_id]
  local X,Y,Z=Observe.xyz(map,region)
  local x,z=Patch.coordinates(s.ctx,X,Y,Z)
  local resident= societies[t.civilization_id]
  local unique=not seen_sites[t.region_id]
  seen_sites[t.region_id]=true
  if not unique then marine_ice[t.region_id]=nil end
  -- A local food/work receipt is not a forecast of the occupied architecture.
  local surface=not Observe.k2_habitat(t,resident)
  if surface and x and bed(x,z) and region.biome=="ocean" then
   local ice_rejected,other_rejected=false,false
   local function water(px,pz)
    local y,_,_,_,ice=bed(px,pz)
    if y~=0 then other_rejected=true
    elseif (ice or 0)>=.35 then ice_rejected=true end
    return y==0 and (ice or 0)<.35
   end
   local count=math.max(1,floor(math.sqrt(t.population)*.93+.01))
   local body
   if resident and sea_sites[t.region_id]==1 and Civic.is_aquatic_filter(resident.species_id)
      and PlanetMap.sea_ice_strength(region)<.53 then
    body=Civic.local_resident_plate(world,region,t,resident,species[resident.species_id])
   end
   local layout=figures and body and {bridges={}} or nil
   local modules,links=Reef.draw(x,z,count,world.meta.seed,t.region_id,water,quad,layout)
   if body and modules>0 then
    s.town_ground_supported=true
    if layout then
     swimmers[#swimmers+1]={body=body,nodes=layout.nodes,bridges=layout.bridges,id=t.id,
      distance=(x-(s.cx or 0)*Patch.SIZE)^2+(z-(s.cz or 0)*Patch.SIZE)^2}
    end
   end
   if unique and modules==0 and ice_rejected and not other_rejected then
    marine_ice[t.region_id]={id=t.id,x=x,z=z}
   end
   if s.town_logged_year~=world.meta.year then
    print(("EON PIXEL REEF seed=%d year=%d sector=%d id=%s pop=%.3f modules=%d links=%d"):format(
      world.meta.seed,world.meta.year,t.region_id,t.id,t.population,modules,links))
   end
  elseif surface and x and bed(x,z) then
   local rooted=rooted_lineage(resident and species[resident.species_id],region)
   local count=math.min(24,math.max(1,floor(math.sqrt(t.population)*.93+.01)))
   local placed={}
   local function build(i,p,compact)
     placed[#placed+1]=p
     local ink=rooted and paint({.67,.45,.245},.89+.08*(i%3)) or {.80,.68,.44}
     local y,stone=platform(p)
     local h=i==1 and 2.92 or 1.94+(i%4)*.26
     if compact then
      -- Reserve the front of this enclosed foundation for the entrance.
      -- Even the rooted vault's overhanging lip stays above the footing.
      p={x=p.x,z=p.z-.38,w=p.w,d=p.d-.38,lo=p.lo,hi=p.hi}
      h=h*.84
     end
     if rooted then
      -- A dominant wide arch and two smaller silhouettes from the same
      -- rooted lineage. Growth retains earlier profiles and plot positions.
      local profile=i==1 and 1 or 2+(i+t.region_id+world.meta.seed)%2
      local rise=profile==2 and h*1.14 or profile==3 and h*.75 or h
      vault(p.x,p.z,y,p.w,p.d,rise,ink,profile)
     else
      dwelling(p,y,stone,h,i)
     end
   end
   local bias=(t.region_id%19)*.132
   for i=1,count do
    local radius=i==1 and 0 or 4.28*sqrt(i-1)
    local a=i*2.39996323+bias
    local px,pz=x+radius*cos(a),z+radius*sin(a)
    local best
    for j=0,24 do
     local rr=j==0 and 0 or .60*math.sqrt(j)
     local sx,sz=px+rr*cos(j*2.39996323),pz+rr*sin(j*2.39996323)
     local w,d=i==1 and 2.05 or 1.14+(i%3)*.14,i==1 and 1.88 or 1.27+(i%2)*.24
     local lo,hi,trees=math.huge,-math.huge,0
     local surface_lo,surface_hi=math.huge,-math.huge
     for _,dx in ipairs({-w,0,w}) do for _,dz in ipairs({-d,0,d}) do
      local y,tree,level=bed(sx+dx,sz+dz)
      if y and y>0 then
       level=level or y
       lo,hi=math.min(lo,level),math.max(hi,level)
       surface_lo,surface_hi=math.min(surface_lo,y),math.max(surface_hi,y)
      else lo,hi=-1,99 end
      if tree then trees=trees+1 end
     end end
     local fits=lo>=.4 and hi-lo<=.68
     for _,p in ipairs(placed) do
      if math.abs(p.x-sx)<p.w+w+.55 and math.abs(p.z-sz)<p.d+d+.55 then fits=false;break end
     end
     local cost=(hi-lo)*2+trees*3+rr*.45
     if fits and (not best or cost<best.cost) then
      best={x=sx,z=sz,w=w,d=d,lo=surface_lo,hi=surface_hi,cost=cost}
     end
    end
    if best then build(i,best,false) end
   end
   if #placed==0 then
    local compact=require("pixel.slope_plots").find(function(px,pz) return bed(px,pz) end,
       x,z,t.region_id,count,Patch.STEP)
    for _,p in ipairs(compact) do build(p.index,p,true) end
   end
   -- Decorative paths, not a record of trade or constructed roads.
   for i=2,#placed do
    local best,d=placed[1],math.huge
    for j=1,i-1 do
     local a,b=placed[i],placed[j]
     local v=(a.x-b.x)^2+(a.z-b.z)^2
     if v<d then best,d=b,v end
    end
    if d<125 then footway(best,placed[i]) end
   end
   local token=resident and not resident.extinct and species[resident.species_id]
   local shape=resident_shape(token,world.meta.seed,world,region,t,resident)
   local one=shape=="fern_branch" or shape=="fern_mobile" or shape=="burrow_upright" or shape=="grazer_upright" or shape=="grazer_hump"
   local shown={}
   local near=x*x+z*z<FIGURE_RANGE^2
   local function draw_residents()
    local want=figures and math.min(one and 1 or t.population>=40 and 3 or 2,FIGURE_LIMIT-illustrated) or 0
    local before=#vertices
    local lo,hi=math.huge,0
    for i=1,want do
     local found
     if one then
      local form=shape=="fern_branch" and "fern_branch" or shape=="grazer_upright" and "grazer" or shape=="fern_mobile" and "fern"
        or shape=="grazer_hump" and "hump" or shape=="burrow_upright"
      found=Placement.find(bed,placed,x,z,(world.meta.seed+t.region_id)%16,form,not near)
     end
     -- Try distinct visible door approaches first, then open soil. Avoid
     -- placing a resident inside roofs, against trees or where the bed jumps.
     for j=1,one and 0 or 48 do
      local px,pz
      if j<=24 then
       local plot=placed[1+((i*3+j-4)%#placed)]
       local side=(j%2==0 and -1 or 1)
       local dx=side*(plot.w+.93+((j-1)%3)*.51)
       local dz=plot.d+1.54+((j+i)%2)*.75
       px,pz=plot.x+dx,plot.z+dz
      else
       local plot=placed[1]
       local angle=(i*8+j-25)*2.39996323
       local d=5.45+(j-25)%8*1.17
       px,pz=plot.x+cos(angle)*d,plot.z+sin(angle)*d
      end
      local r=sqrt(px*px+pz*pz)
      if r<=FIGURE_RANGE then
       local okay=true
       for _,q in ipairs(placed) do
        if math.abs(q.x-px)<q.w+1.52 and math.abs(q.z-pz)<q.d+.65 then okay=false;break end
       end
       for _,q in ipairs(shown) do
        if (q.x-px)^2+(q.z-pz)^2<10 then okay=false;break end
       end
       if okay then
        local foot=1.11
        -- This is only the unchanged grazer path; the single-mark forms
        -- use the bounded orthographic dry-footing and visibility search.
        do
         local c,d=FACING[1][1],FACING[1][2]
         local y0,y1=math.huge,-math.huge
         local land=true
         for _,ex in ipairs({-foot,0,foot}) do for _,ez in ipairs({-.49,0,.49}) do
          local y,tree,_,_,ice=bed(px+c*ex-d*ez,pz+d*ex+c*ez)
          if not y or y<.4 or tree or (ice or 0)>=.35 then land=false
          else y0,y1=math.min(y0,y),math.max(y1,y) end
         end end
         if land and y1-y0<=.19 then
          found={x=px,z=pz,y=y0+.013,r=r,facing=FACING[1]}
         end
        end
        if found then break end
       end
      end
     end
     if not found then break end
     shown[#shown+1]=found
     local shade=((world.meta.seed+t.region_id+i*13)%7-3)*.023
     local ink=shape=="grazer" and {.79+shade,.44+shade,.18+shade}
          or shape=="grazer_upright" and {.82+shade,.455+shade,.232+shade}
          or shape=="grazer_hump" and {.83+shade,.464+shade,.219+shade}
         or {.63+shade,.37+shade,.23+shade}
     local size=(shape=="fern_mobile" or shape=="fern_branch") and .94 or shape=="grazer" and (1.09-.085*((i-1)%3))
          or 1.02
     footprint(shape,found,size)
     illustration(shape,found.x,found.z,found.y,size,(i%2==0 and -1 or 1),ink,found.facing)
     lo,hi=math.min(lo,found.r),math.max(hi,found.r)
    end
    illustrated=illustrated+#shown
    figure_vertices=figure_vertices+#vertices-before
    if #shown>0 and s.resident_log_key~=world.meta.year..":"..t.id then
     s.resident_log_key=world.meta.year..":"..t.id
     print(("EON PIXEL LAND RESIDENTS seed=%d year=%d sector=%d id=%s species=%s pop=%.3f shape=%s marks=%d vertices=%d range=%.2f-%.2f"):
      format(world.meta.seed,world.meta.year,t.region_id,t.id,token.id,t.population,shape,#shown,#vertices-before,lo,hi))
    end
   end
   if shape and #placed>0 and (one or near) then
    s.town_ground_supported=true
    if near then draw_residents()
    elseif figures then
     -- Do not rebuild a town mesh when the camera moves. Pre-place only
     -- confirmed founding forms in loaded settlements; direct-landing
     -- residents retain priority and the original topology.
     pending[#pending+1]={draw=draw_residents,distance=(x-(s.cx or 0)*Patch.SIZE)^2+
         (z-(s.cz or 0)*Patch.SIZE)^2,id=t.id}
    end
   end
   if s.town_logged_year~=world.meta.year then
    print(("EON PIXEL TOWN seed=%d year=%d sector=%d id=%s pop=%.3f modules=%d rooted=%s x=%.3f z=%.3f"):format(
      world.meta.seed,world.meta.year,t.region_id,t.id,t.population,#placed,tostring(not not rooted),x,z))
   end
  end
 end
 table.sort(pending,function(a,b) return a.distance<b.distance or (a.distance==b.distance and a.id<b.id) end)
 for i=1,math.min(FIGURE_LIMIT,#pending) do
  if illustrated>=FIGURE_LIMIT then break end
  pending[i].draw()
 end
 -- Aquatic occupants never displace a previously supported land silhouette.
 table.sort(swimmers,function(a,b)return a.distance<b.distance or a.distance==b.distance and a.id<b.id end)
 for _,v in ipairs(swimmers) do
  if illustrated>=FIGURE_LIMIT then break end
  local px,pz=Filter.locate(v.nodes,v.bridges,bed)
  if px then
   local before=#vertices;Filter.draw(v.body,px,pz,tri)
   illustrated=illustrated+1;figure_vertices=figure_vertices+#vertices-before
  end
 end
 s.town_logged_year=world.meta.year
 s.town_resident_vertices=figure_vertices
 if #vertices==0 then tri({0,-10000,0},{0,-10000,0},{0,-10000,0},{0,0,0}) end
 local data=buffer.create(#vertices,{{name=hash("position"),type=buffer.VALUE_TYPE_FLOAT32,count=3},
  {name=hash("color"),type=buffer.VALUE_TYPE_FLOAT32,count=4}})
 local pos,col=buffer.get_stream(data,"position"),buffer.get_stream(data,"color")
 for i,v in ipairs(vertices) do
  local j,k=(i-1)*3,(i-1)*4
  pos[j+1],pos[j+2],pos[j+3]=v[1][1],v[1][2],v[1][3]
  col[k+1],col[k+2],col[k+3],col[k+4]=v[2][1],v[2][2],v[2][3],1
 end
 resource.set_buffer(hash("/pixel/towns.bufferc"),data)
 s.town_draw_revision=(s.town_draw_revision or 0)+1
 s.town_world,s.town_year,s.town_revision=world,world.meta.year,s.revision
 s.town_beds,s.town_season,s.town_ice=beds,current_season,marine_ice
end
return M
