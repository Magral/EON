-- Cartography of recorded live settlements only. No territorial claims,
-- invented capitals, population model, or additional texture resources.
local Names=require "scripts.species_names"
local Observations=require "pixel.observations"
local M={}
local sqrt,abs,atan2=math.sqrt,math.abs,math.atan2
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
-- Keep the existing Civilization view's society index palette.
local palette={{.27,.78,.67},{.98,.78,.36},{.34,.62,.88},{.32,.76,.88},{.79,.46,.83},{.91,.43,.33}}
local function rgb(c,a)return vmath.vector4(c[1],c[2],c[3],a or 1)end
local neutral={.65,.80,.85}
local dark={.020,.048,.071}
local white={.91,.96,.96}
local gold={.99,.78,.36}
local function population(v)return math.floor(v+.5)end
local function short(value,limit)
 local n,last=0,0
 for glyph in tostring(value):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
  n=n+1
  if n>limit then return value:sub(1,last).."…" end
  if n<limit then last=last+#glyph end
 end
 return value
end
local function countchars(s)local n=0 for _ in s:gmatch("[%z\1-\127\194-\244][\128-\191]*")do n=n+1 end return n end
local function society_label(w,society)
 if not society then return nil end
 local name=Names.society(w,society)
 return name and name:gsub("^Общество: ","")
end
local function overlap(a,b,p)
 return abs(a.x-b.x)<(a.w+b.w)*.5+p and abs(a.y-b.y)<(a.h+b.h)*.5+p
end
local function rect_inside(r,b)
 return r.x-r.w*.5>=b.left and r.x+r.w*.5<=b.right and r.y-r.h*.5>=b.bottom and r.y+r.h*.5<=b.top
end
local function route_cross(r,line)
 local x1,y1,x2,y2=line[1],line[2],line[3],line[4]
 local lo,hi=0,1
 local function axis(p,d,minimum,maximum)
  if abs(d)<1e-8 then return p>=minimum and p<=maximum end
  local a,b=(minimum-p)/d,(maximum-p)/d
  if a>b then a,b=b,a end
  lo,hi=math.max(lo,a),math.min(hi,b)
  return lo<=hi
 end
 return axis(x1,x2-x1,r.x-r.w*.5-5,r.x+r.w*.5+5) and
        axis(y1,y2-y1,r.y-r.h*.5-5,r.y+r.h*.5+5)
end
local function position(marker,width,height,bounds,paint,pins,used,lines,prefer)
 local side=marker.x>=paint.x and 1 or -1
 local dist=marker.r+8+width*.5
 local rise=marker.r+8+height*.5
 local options={{marker.x+side*dist,marker.y+9},{marker.x+side*dist,marker.y-14},
   {marker.x-side*dist,marker.y+9},{marker.x-side*dist,marker.y-14},
   {marker.x,marker.y+rise},{marker.x,marker.y-rise},
   {marker.x+side*dist*.82,marker.y+rise},{marker.x+side*dist*.82,marker.y-rise}}
 if prefer then table.insert(options,1,{prefer.x,prefer.y}) end
 local best,best_score
 for _,p in ipairs(options) do
  local r={x=clamp(p[1],bounds.left+width*.5,bounds.right-width*.5),
   y=clamp(p[2],bounds.bottom+height*.5,bounds.top-height*.5),w=width,h=height}
  local free=rect_inside(r,bounds)
  for _,q in ipairs(pins)do
   if overlap(r,{x=q.x,y=q.y,w=q.r*2,h=q.r*2},5) then free=false;break end
  end
  if free then for _,q in ipairs(used)do if overlap(r,q,6) then free=false;break end end end
  if free and not prefer then for _,l in ipairs(lines)do if route_cross(r,l) then free=false;break end end end
  if free then
   -- Prefer a label outside/near the limb, never drift far from its
   -- actual marker. Ties are deterministic and don't change the world.
   local distance=sqrt((r.x-marker.x)^2+(r.y-marker.y)^2)
   local outside=sqrt((r.x-paint.x)^2+(r.y-paint.y)^2)/paint.radius
   local score=outside*70-distance*.38+(prefer and p==options[1] and 1000 or 0)
   if distance<=width*.5+85 and (not best_score or score>best_score) then best,best_score=r,score end
  end
 end
 return best
end
local function regions(w,towns,point,selected)
 local society,index={},{}
 for i,s in ipairs(w.civilization.societies or {})do
  if not s.extinct then society[s.id]=s;index[s.id]=i end
 end
 local by,list={},{}
 for _,t in ipairs(towns)do
  local sx,sy=point(t.region_id)
  if sx then
   local id=t.region_id
   local m=by[id]
   if not m then
    m={region_id=id,x=sx,y=sy,population=0,owners={},primary=t,chosen=selected and selected.id==id}
    by[id]=m;list[#list+1]=m
   end
   m.population=m.population+t.population
   m.owners[t.civilization_id or false]=true
   if t.population>m.primary.population or t.population==m.primary.population and tostring(t.id)<tostring(m.primary.id) then m.primary=t end
  end
 end
 for _,m in ipairs(list)do
  local owner,num
  num=0
  for k in pairs(m.owners)do owner=k;num=num+1 end
  m.society_id=num==1 and owner or nil
  m.society=m.society_id and society[m.society_id]
  m.label=society_label(w,m.society)
  m.color=m.society and palette[(index[m.society_id]-1)%#palette+1] or neutral
  m.r=(24+math.min(6,sqrt(m.population)*.42)+(m.chosen and 2 or 0))*.5
 end
 for _,m in ipairs(list)do
  for _,other in ipairs(list)do if m~=other then
   -- Keep distinct true centres when projected regions get close.
   local d=sqrt((m.x-other.x)^2+(m.y-other.y)^2)
   m.r=math.max(9,math.min(m.r,(d-3)*.5))
  end end
 end
 table.sort(list,function(a,b)
  if a.chosen~=b.chosen then return not a.chosen end
  if a.population~=b.population then return a.population<b.population end
  return a.region_id<b.region_id
 end)
 return list,society
end
local function leader(self,a,m,r,ink)
 local bx=clamp(m.x,r.x-r.w*.5,r.x+r.w*.5)
 local by=clamp(m.y,r.y-r.h*.5,r.y+r.h*.5)
 local dx,dy=bx-m.x,by-m.y
 local len=sqrt(dx*dx+dy*dy)
 if len<=m.r+3 then return end
 local ax,ay=m.x+dx*m.r/len,m.y+dy*m.r/len
 local gap=len-m.r
 local angle=vmath.vector3(0,0,atan2(dy,dx)*180/math.pi)
 local shadow=a.box(self,(ax+bx)*.5,(ay+by)*.5,gap,3.2,rgb(dark,.95))
 gui.set_rotation(shadow,angle)
 local stroke=a.box(self,(ax+bx)*.5,(ay+by)*.5,gap,1.2,ink)
 gui.set_rotation(stroke,angle)
end
local function text(self,x,y,label,scale,color)
 local n=gui.new_text_node(vmath.vector3(x,y,0),label)
 gui.set_font(n,"planet");gui.set_scale(n,vmath.vector3(scale,scale,1));gui.set_color(n,color)
 self.nodes[#self.nodes+1]=n
end
local function frame(self,a,r,color)
 a.box(self,r.x,r.y,r.w,r.h,rgb(color,.87))
 a.box(self,r.x,r.y,r.w-2,r.h-2,rgb(dark,.96))
end
function M.draw(self,g,a,paint,towns,routes,point,selected)
 local w=self.world
 local markers,societies=regions(w,towns,point,selected)
 paint.settlement_targets={};paint.civic_markers=markers;paint.civic_labels={}
 local focus
 for _,m in ipairs(markers)do
  local diameter=m.r*2
  a.pie(self,m.x,m.y,diameter+4,diameter+4,rgb(dark,.98))
  local ring=a.pie(self,m.x,m.y,diameter,diameter,rgb(m.chosen and gold or m.color))
  gui.set_inner_radius(ring,m.r-2.1)
  local pin=a.box(self,m.x,m.y,diameter*.76,diameter*.76,rgb(m.chosen and gold or white))
  gui.set_texture(pin,"eon_art");gui.play_flipbook(pin,"settlement_pin")
  paint.settlement_targets[#paint.settlement_targets+1]={id=m.region_id,x=m.x,y=m.y,r=m.r+2}
  if m.chosen then focus=m end
 end
 local bounds={left=g.margin+70,right=g.map_end-10,bottom=g.layer_y+32,top=g.map_near_top-6}
 local used,lines={},{}
 for _,r in ipairs(routes)do
  local x,y=point(r.from);local bx,by=point(r.to)
  if x and bx then lines[#lines+1]={x,y,bx,by} end
 end
 local chosen_rect,chosen_rows,chosen_count,chosen_label
 if focus then
  chosen_rows=Observations.deliveries(routes,focus.primary.id)
  chosen_count=math.min(4,#chosen_rows)
  chosen_label=society_label(w,societies[focus.primary.civilization_id])
  local width,height=chosen_count>0 and 149 or 128,chosen_label and 40 or 24
  height=height+chosen_count*16
  local dist=chosen_count>0 and width*.5+63 or 76
  local bx=focus.x+dist
  if bx+width*.5>bounds.right or (chosen_count>0 and focus.x<paint.x-1 and focus.x-dist-width*.5>bounds.left) then bx=focus.x-dist end
  local prefer={x=clamp(bx,bounds.left+width*.5,bounds.right-width*.5),
   y=clamp(focus.y+(chosen_count>0 and 33 or 20),bounds.bottom+height*.5,bounds.top-height*.5)}
  chosen_rect=position(focus,width,height,bounds,paint,markers,used,lines,prefer)
   or {x=prefer.x,y=prefer.y,w=width,h=height}
  used[#used+1]=chosen_rect
 end
 -- Only one label per distinct visible, confirmed society, apart from the
 -- selected local account. This is a label anchor, NOT a capital or border.
 local seen={}
 if focus and focus.society_id then seen[focus.society_id]=true end
 local candidates={}
 for i=#markers,1,-1 do
  local m=markers[i]
  if not m.chosen and m.society_id and m.label and not seen[m.society_id] then
   candidates[#candidates+1]=m
  end
 end
 local cap=(g.width or 960)>=1100 and 3 or 2
 local shown=0
 for _,m in ipairs(candidates)do
  if shown>=cap then break end
  local scale=.51
  local label=short(m.label,16)
  local detail=("Р. %d · %d ЖИТ."):format(m.region_id,population(m.population))
  local width=clamp(math.max(countchars(label)*8.4,countchars(detail)*7.1)+16,100,144)
  local r=not seen[m.society_id] and position(m,width,35,bounds,paint,markers,used,lines)
  if r then
   seen[m.society_id]=true
   leader(self,a,m,r,rgb(m.color,.85));frame(self,a,r,m.color)
   text(self,r.x,r.y+7,label,scale,rgb(white))
   text(self,r.x,r.y-7,detail,.425,rgb(m.color))
   r.id=m.region_id;r.society_id=m.society_id;r.name=label;r.population=population(m.population);r.kind="society"
   paint.civic_labels[#paint.civic_labels+1]=r
   paint.settlement_targets[#paint.settlement_targets+1]={id=m.region_id,x=r.x,y=r.y,w=r.w,h=r.h}
   used[#used+1]=r;shown=shown+1
  end
 end
 if focus and chosen_rect then
  local r=chosen_rect
  leader(self,a,focus,r,rgb(gold,.9));frame(self,a,r,gold)
  local top=r.y+r.h*.5
  local yy=top-11
  if chosen_label then
   text(self,r.x,yy,short(chosen_label,16),.53,rgb(white));yy=yy-15
  end
  local title=chosen_count>0 and ("РЕГИОН %d"):format(focus.region_id) or "ПОСЕЛЕНИЕ"
  text(self,r.x,yy,("%s · %d ЖИТ."):format(title,population(focus.primary.population)),.50,rgb(gold))
  for i=1,chosen_count do
   yy=yy-16
   if i==chosen_count and #chosen_rows>chosen_count then
    text(self,r.x,yy,"Ещё поставок: "..(#chosen_rows-i+1),.59,rgb(neutral))
   else
    text(self,r.x,yy,chosen_rows[i].label,.59,rgb(chosen_rows[i].resource=="food" and gold or {.37,.95,1}))
   end
  end
  r.id=focus.region_id;r.society_id=focus.primary.civilization_id;r.name=chosen_label;r.population=population(focus.primary.population);r.kind="selected"
  paint.civic_labels[#paint.civic_labels+1]=r
  paint.settlement_targets[#paint.settlement_targets+1]={id=r.id,x=r.x,y=r.y,w=r.w,h=r.h}
 end
end
return M
