local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view';local F=require'scripts.figures_reader'
local A=require'scripts.chronicle_equipment_art'
local _,view,before,after=require("tests.chronicle_literary_view_probe")(E,V,F,"equipment",true)
local Portrait=require "hybrid.figure_portrait";local orig=Portrait.draw
local picture
local draw=A.draw
A.draw=function(self,e,x,y,w,h,ui)
 local old=picture
 picture={x=x,y=y,w=w,h=h};local ok=draw(self,e,x,y,w,h,ui)
 if not ok then picture=old end;return ok
end
Portrait.draw=function(l,p,x,y,d,look,fit,y0)assert(look and fit.citizen and look.year==y0);return {}end
local w=assert(W.new_standard(3874973,true,true));local r=E.RNG.for_biosphere(w);while w.meta.year<182 do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
 if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
end
local stamp=E.Save.boundary_stamp(w)
local function text(t)local s={}for i,v in ipairs(t)do s[i]=v.text end;return table.concat(s,"|")end
local count=0
for _,e in ipairs(w.chronicle.entries)do if A.pick(w,e) then
 for _,width in ipairs{960,1200}do
  picture=nil;local a,b,c=view(w,e,width,before);assert(not picture)
  local x,y,z=view(w,e,width,after)
  assert(#a==#x)
  for i,t in ipairs(x) do assert(t.x==a[i].x and t.y==a[i].y and t.w==a[i].w and t.scale==a[i].scale) end
  assert(text(a)==text(x) and b==y)
  if z:find("ОСНАСТКА ОБЩЕСТВА",1,true)then
   assert(picture and picture.h==287 and picture.w>390)
   local margin=math.max(14,.018*width)
   assert(picture.x-picture.w*.5>=margin and picture.x+picture.w*.5<width-margin and picture.y-picture.h*.5>100)
   local right=picture.x+picture.w*.5
   for _,t in ipairs(x)do
    if t.y>picture.y-picture.h*.5 and t.y<picture.y+picture.h*.5 then
      assert(t.x-t.w*.5>=right+8,"prose crosses image")
    end
   end
   print("DETAIL",e.id,e.year,width,z);count=count+1
  end
 end
end end
assert(count==14 and E.Save.boundary_stamp(w)==stamp);print("PASS",count)
Portrait.draw=orig;A.draw=draw
