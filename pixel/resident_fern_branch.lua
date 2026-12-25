-- Neutral nested-lineage body, not the founder as a person. Match the saved
-- plate's layered bract cone, two fan crowns, uneven leaf jaws and curled roots.
local M={}
function M.draw(p,quad,tri)
 local bark={.41,.185,.135}; local plum={.56,.275,.205}; local ochre={.79,.477,.13}
 local olive={.38,.49,.185}; local sage={.50,.59,.22}; local shade={.22,.31,.14}
 local iris={.94,.56,.11}; local dark={.12,.071,.036}
 -- A ring perpendicular to a curved axis: curls at toe height and sideways
 -- leaf-jaws retain real cross-sections instead of collapsing into panels.
 local function shoot(path,a,b,slender)
  local prev
  for i,q in ipairs(path) do
   local l,r=path[math.max(1,i-1)],path[math.min(#path,i+1)]
   local dx,dy=r[1]-l[1],r[2]-l[2]
   local d=math.sqrt(dx*dx+dy*dy); local nx,ny=-dy/d*q[4],dx/d*q[4]
   local x,y,z=q[1],q[2],q[3]
   local ring={p(x+nx,y+ny,z),p(x,y,z+q[4]),p(x-nx,y-ny,z),p(x,y,z-q[4])}
   if slender then ring={ring[1],p(x-nx*.5,y-ny*.5,z+q[4]),p(x-nx*.5,y-ny*.5,z-q[4])} end
   if prev then for j=1,#ring do local k=j%#ring+1;quad(prev[j],prev[k],ring[k],ring[j],j<=2 and b or a) end end
   prev=ring
  end
  if slender then tri(prev[1],prev[2],prev[3],a) else quad(prev[1],prev[2],prev[3],prev[4],a) end
 end
 -- Three separate toes turn back up from the bed, like the source plate.
 for _,q in ipairs({{-.60,.22},{.60,.31},{.19,-.36}}) do
  local x,z=q[1],q[2]
  shoot({{0,.72,0,.24},{x*.57,.53,z*.75,.17},{x,.17,z,.12},
   {x*.88,.069,z+.036,.055},{x*.75,.14,z+.06,.035}},bark,plum,true)
 end
 shoot({{0,.49,0,.29},{0,1.15,.01,.37},{0,1.65,.015,.29},{.025,1.98,-.06,.10}},bark,plum)
 -- Successive whorls overlap; each keel catches light on a different plane.
 for row=1,3 do
  local h=.48+(row-1)*.39; local w=.52-(row-1)*.033
  for j=0,4 do
   local t=(j*.4+(row%2)*.12)*math.pi; local x,z=math.sin(t),math.cos(t)
   local function at(rad,side,y) return p(x*rad+z*side,y,z*rad-x*side) end
   local a=at(.23,0,h);local b=at(.34,-w*.48,h+.19);local c=at(.34,w*.48,h+.19)
   local spine=at(w,0,h+.34);local tip=at(w+.14,0,h+.51)
   tri(a,b,spine,shade);tri(a,spine,c,olive);tri(b,tip,spine,sage);tri(spine,tip,c,ochre)
  end
 end
 for _,s in ipairs({-1,1}) do
  local fx=s*.17
  tri(p(fx-s*.13,1.55,.367),p(fx+s*.15,1.67,.361),p(fx,1.49,.39),iris)
  tri(p(fx-s*.03,1.55,.392),p(fx+s*.027,1.60,.382),p(fx+s*.023,1.528,.395),dark)
 end
 -- Two unequal veined fans, with a notched upper contour, not three oval
 -- leaves. The ridge and outer rim sit at different depths.
 for _,q in ipairs({{-.45,2.38,.48,.12},{.25,2.71,.70,-.12}}) do
  local x,h,w,z=q[1],q[2],q[3],q[4]
  shoot({{0,1.65,-.07,.08},{x*.55,h-.41,z-.07,.09},{x,h-.32,z,.074}},bark,ochre,true)
  local base=p(x,h-.41,z); local prev
  for j=0,8 do
   local t=-1+j*.25
   local rim=p(x+w*t,h+.20-.40*t*t-(j%2)*.075,z-.20+t*t*.19)
   if prev then tri(base,prev,rim,j%2==0 and olive or sage) end
   if j%2==0 then tri(base,rim,p(x+w*t+.034,h+.18-.40*t*t,z-.17+t*t*.19),ochre) end
   prev=rim
  end
 end
 -- The lower and upper working lobes are empty; no role or tool is implied.
 for _,q in ipairs({{-1,.97,.748},{1,1.34,1.82}}) do
  local s,y,h=q[1],q[2],q[3];local x=s*.86
  shoot({{s*.20,y,.13,.115},{s*.60,y-.05,.24,.093},{x,h,.27,.078}},bark,plum,true)
  for _,v in ipairs({-1,1}) do
   local a=p(x,h,.27);local b=p(x+s*.18,h+v*.17,.32)
   local tip=p(x+s*.43,h+v*.10,.27);local crease=p(x+s*.22,h+v*.096,.42)
   tri(a,b,crease,sage);tri(b,tip,crease,olive);tri(a,crease,tip,shade)
  end
 end
end
return M
