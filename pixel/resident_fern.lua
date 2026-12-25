-- Distant model of the signed mobile-frond population plate. Roots, curls,
-- fronds and bud occupy different depths; the figure is not a billboard.
local M={}
function M.draw(p,quad,tri)
 local wood={.38,.182,.065}
 local bark={.67,.395,.126}
 local edge={.88,.595,.156}
 local leaf={.29,.49,.254}
 local fold={.405,.595,.307}
 local moss={.177,.327,.205}
 local wine={.38,.148,.135}
 local bud={.15,.095,.044}
 local gold={.97,.69,.19}
 local core={.108,.066,.028}
 local function cell(a,b,ar,br,ink,light)
  local function at(v,r,ix,iz)
   return p(v[1]+ix*r,v[2],v[3]+iz*r)
  end
  local A,B,C,D=at(a,ar,-1,-1),at(a,ar,1,-1),at(a,ar,1,1),at(a,ar,-1,1)
  local E,F,G,H=at(b,br,-1,-1),at(b,br,1,-1),at(b,br,1,1),at(b,br,-1,1)
  quad(A,B,F,E,ink);quad(B,C,G,F,light);quad(C,D,H,G,light);quad(D,A,E,H,ink)
  quad(E,F,G,H,light)
 end
 local function strand(path,ink,light)
  for i=1,#path-1 do
   local a,b=path[i],path[i+1]
   if math.abs(a[2]-b[2])<.009 then
    -- Moving buds and bent roots still need thickness in the resting model.
    b={b[1],b[2]+.016,b[3],b[4]}
   end
   cell(a,b,a[4],b[4],ink,light)
  end
 end
 -- Three separate rhizome feet support the growth bud. Both nearest
 -- feet are offset in depth, never an anthropomorphic knee or a skirt.
 strand({{-.56,.014,.31,.095},{-.55,.30,.32,.118},{-.24,.64,.147,.175},{-.08,.80,0,.24}},wood,bark)
 strand({{.48,.014,.39,.105},{.42,.28,.40,.119},{.232,.52,.161,.167},{.03,.79,0,.23}},wood,edge)
 strand({{.17,.014,-.34,.075},{.17,.28,-.35,.105},{.02,.58,-.192,.165},{-.03,.81,-.02,.23}},wood,bark)
 strand({{-.015,.64,.02,.252},{.02,1.26,.025,.296},{0,1.86,.013,.233},{0,2.00,-.05,.069}},wood,wine)
 -- Rostrum of protective bracts with a dark forward sensory pocket.
 local tip,left,right,base=p(0,2.06,.22),p(-.34,1.54,.22),p(.34,1.54,.22),p(0,1.18,.27)
 local eye_plane=p(0,1.59,.396)
 tri(tip,left,eye_plane,moss);tri(tip,eye_plane,right,fold)
 tri(left,base,eye_plane,wine);tri(right,eye_plane,base,wood)
 quad(p(-.213,1.51,.399),p(.213,1.51,.399),p(.171,1.72,.358),p(-.171,1.72,.358),bud)
 for _,x in ipairs({-.125,.125}) do
  quad(p(x-.085,1.533,.41),p(x+.085,1.533,.41),p(x+.069,1.68,.383),p(x-.069,1.68,.383),gold)
  quad(p(x-.031,1.559,.417),p(x+.053,1.559,.417),p(x+.051,1.632,.410),p(x-.031,1.632,.410),core)
 end
 -- Three broad, folded fronds radiate above the gaze without masking it.
 -- Each leaf darkens across its fold; the thin rib follows the curved spine.
 local function frond(x,z,top,width)
  local root=p(x*.19,1.78,-.095)
  local spine=p(x*.82,top-.24,z+.15)
  local tip=p(x,top+.035,z)
  local near1,near2=p(x*.88-width,top-.23,z+.37),p(x+width*.64,top-.25,z+.51)
  local far1,far2=p(x*.90-width*.88,top-.23,z-.26),p(x+width*.77,top-.31,z-.28)
  tri(root,near1,spine,fold);tri(root,spine,near2,leaf)
  tri(near1,tip,spine,fold);tri(spine,tip,near2,leaf)
  tri(root,far1,spine,moss);tri(root,spine,far2,leaf)
  tri(far1,spine,tip,moss);tri(spine,far2,tip,leaf)
  tri(root,tip,p(x*.83+.055,top-.22,z+.155),edge)
 end
 frond(-.80,-.12,2.49,.50)
 frond(.74,.13,2.46,.51)
 frond(-.06,-.17,2.86,.58)
 -- Native leaf pincers: two entirely open silhouettes, no tool or gesture
 -- implied. The near tissues reach laterally at two distinct heights.
 strand({{-.19,1.26,.21,.115},{-.47,1.19,.30,.085},{-.73,.97,.45,.082},{-1.10,.95,.50,.073}},
  wood,bark)
 strand({{.19,1.32,.15,.106},{.50,1.36,.27,.078},{.82,1.59,.44,.074},{1.08,1.70,.47,.060}},
  wood,edge)
 local function pinch(x,y,z,sg)
  for _,u in ipairs({-.1,.1}) do
   local top=p(x+sg*.27,y+u*1.6,z+.01)
   local outside=p(x+sg*.48,y+u*1.42,z-.012)
   local inside=p(x+sg*.383,y+u*.44,z+.13)
   local first=p(x,y,z)
   tri(first,top,inside,leaf);tri(top,outside,inside,fold)
   tri(first,inside,p(x+sg*.21,y+u*.5,z-.089),edge)
  end
 end
 pinch(-1.04,.95,.50,-1)
 pinch(1.02,1.70,.47,1)
end
return M
