-- Only a scenic footprint. Search already placed roofs and streamed land.
-- The fully lowered view is orthographic (see eon_map.render_script).
local M={}
local abs,max,sqrt=math.abs,math.max,math.sqrt
local RAY_X,RAY_Y=-11/189,93/189
local rings={3.3,4.55,5.6,6.85,8.0,9.25,10.45,12.0,13.4,15.25,17.4,18.9}
local circle={}
for i=0,15 do local a=i*math.pi/8;circle[i+1]={math.cos(a),math.sin(a)} end
local probes={{-.64,-.30},{.63,-.24},{-.62,.53},{.67,.54}}
local rays={{0,1.46},{-.58,1.74},{0,2.17},{.58,1.77},{0,.48}}
-- A narrow, upright body is not a six-leaf crown. Start in the public
-- margin between plots, not against a doorway, with its own contact span
-- and head/shoulder sight samples. Both recipes reject blocked dry beds.
local upright={rings={7.35,9.25,5.60,10.45,12.0,13.4,15.25,17.4,18.9},
    probes={{-.38,-.31},{.43,-.29},{-.39,.34},{.43,.36}},
    rays={{0,2.04},{-.39,1.35},{.39,1.31},{.04,.49}},
    require=3,clear_x=1.58,clear_z=1.05,near=10.2}
-- Taller neck and forward palm have separate sight rays. First reject
-- hidden feet (the easiest ray to block); still require every ray.
-- Dry contact probes cover the unequal toe spans, not floating gestures.
-- A broad entrance is sized to the silhouette, not the other way
-- around. Try the common forecourt first, with larger feet and sight rays.
local court={rings={2.25,3.30,4.55,5.60,6.85,8.0,9.25,10.45},court=true,
    probes={{-.50,-.40},{.54,-.38},{-.50,.45},{.54,.45}},
    rays={{0,2.50},{-.49,1.66},{.49,1.62},{.05,.60}},
    require=4,clear_x=1.96,clear_z=1.30,near=7.7}
local grazer={rings={7.35,9.25,5.60,10.45,12.0,13.4,15.25,17.4,18.9},
    probes={{-.27,-.37},{.14,-.37},{-.27,-.114},{.14,-.114},
        {.125,.129},{.54,.129},{.125,.40},{.54,.40}},
    rays={{.18,.56},{.96,1.40},{.49,2.58},{-.10,1.79}},
    require=4,clear_x=1.63,clear_z=1.04,near=10.2}
-- Broad grazer: test the entire staggered footprint and four distinct
-- outline points. Seeing just its back through a house is not an occupant.
local hump={rings=grazer.rings,
    probes={{-.306,-.438},{.338,-.438},{-.306,-.127},{.338,-.127},
        {.061,.138},{.679,.138},{.061,.433},{.679,.433}},
    rays={{.27,.52},{.91,1.26},{.49,2.32},{-.51,2.45}},
    require=4,clear_x=1.63,clear_z=1.06,near=10.2}
-- Three supported rhizome pads and the bud, lower curl and two fronds.
-- Visibility of a leafy tip by itself cannot authorize a planted-looking face.
-- Finer near-plot lattice fits between root cells and tree canopy. Farther
-- rings are sparse. This changes neither the visibility rule nor its cap.
local fern_circle={}
for i=0,31 do local a=i*math.pi/16;fern_circle[i+1]={math.cos(a),math.sin(a)} end
local fern={rings={4.5,5.25,6.0,6.75,7.50,3.0,8.25,9.0,10.50,12.0,13.50,15.0,17.25,19.5},
    circle=fern_circle,
    probes={{-.64,.20},{-.44,.38},{.50,.38},{.37,.48},{.25,-.40},{.06,-.39}},
    rays={{.10,.51},{0,1.54},{-.90,2.25},{.73,2.30}},
    require=3,mandatory=2,clear_x=1.73,clear_z=1.00,near=10.2}
local branch={rings=fern.rings,circle=fern.circle,
    probes={{-.64,.20},{-.44,.32},{.59,.28},{.43,.38},{.22,-.35},{.13,-.30}},
    rays={{0,.57},{0,1.53},{-.48,2.23},{.29,2.58}},require=3,mandatory=2,
    clear_x=1.48,clear_z=.94,near=10.2}
local broad={rings=rings,probes=probes,rays=rays,require=4,clear_x=1.38,clear_z=.84,near=8.4}
local function footing(bed,x,z,form)
 local y,tree,_,_,ice=bed(x,z)
 if not y or tree or y<.4 or (ice or 0)>=.35 then return end
 local low,hi=y,y
 for _,p in ipairs(form.probes) do
  local h,leaf,_,_,cover=bed(x+p[1],z+p[2])
  if not h or h<.4 or leaf or (cover or 0)>=.35 then return end
  low,hi=math.min(low,h),math.max(hi,h)
 end
 if hi-low<=.192 then return low+.013 end
end
local function room(x,z,plots,form)
 local nearest=math.huge
 for _,p in ipairs(plots) do
  local dx,dz=abs(x-p.x)-p.w,abs(z-p.z)-p.d
  if dx<form.clear_x and dz<form.clear_z then return false end
  nearest=math.min(nearest,max(dx,0)^2+max(dz,0)^2)
 end
 return nearest<=form.near^2
end
local function clear(bed,x,y,z,plots,form)
 local clear_count,blocked=0,0
 for index,p in ipairs(form.rays) do
  local clear_ray=true
  for i=1,16 do
   local d=i*.615
   local xx,yy,zz=x+p[1]+RAY_X*d,y+p[2]+RAY_Y*d,z+d
   local h,leaf,_,_,_,tip=bed(xx,zz,true)
   if not h or h+.047>=yy or (leaf and (tip or h+4.30)>=yy) then clear_ray=false;break end
   -- Adjacent, actually drawn crowns can extend out of their root cell.
   for dx=-.48,.48,.96 do
    local height,tree,_,_,_,top=bed(xx+dx,zz,true)
    if not height or (tree and (top or height+4.30)>=yy) then clear_ray=false;break end
   end
   if not clear_ray then break end
   for _,q in ipairs(plots) do
    if abs(q.x-xx)<q.w+.27 and abs(q.z-zz)<q.d+.22 and (q.hi or y)+4.40>=yy then clear_ray=false;break end
   end
   if not clear_ray then break end
  end
  if clear_ray then
   clear_count=clear_count+1
   -- One masked tip does not hide an otherwise readable silhouette.
   if clear_count==form.require then return true end
  else
   blocked=blocked+1
   if index<=(form.mandatory or 0) or blocked>#form.rays-form.require then return false end
  end
 end
 return false
end
function M.find(bed,plots,x,z,phase,biped,local_plot,read_limit)
 if #plots==0 then return end
 local form=biped=="nornik_court" and court or biped=="fern_branch" and branch or biped=="grazer" and grazer or biped=="fern" and fern or biped=="hump" and hump
     or biped and upright or broad
 -- Bound the extra reads even if every candidate needs a long visibility test.
 local remaining=math.min(1024,read_limit or 1024)
 local function sample(a,b,crown)
  if remaining<=0 then return end
  remaining=remaining-1
  return bed(a,b,crown)
 end
 local directions=form.circle or circle
 for _,r in ipairs(form.rings) do
  for j=0,#directions-1 do
   if remaining<=0 then return end
   local p=directions[(j+(form.court and 4 or phase))%#directions+1]
   local a,b=x+p[1]*r,z+p[2]*r
   -- For an already streamed, distant settlement anchor the scenic body
   -- to its plots, not the tangent origin left behind by a walking camera.
   local d2=local_plot and ((a-x)^2+(b-z)^2) or (a*a+b*b)
   if d2<=25*25 and room(a,b,plots,form) then
    local y=footing(sample,a,b,form)
    if y and clear(sample,a,y,b,plots,form) then return {x=a,z=b,y=y,r=sqrt(d2),facing={1,0},court=form.court} end
   end
  end
 end
end
return M
