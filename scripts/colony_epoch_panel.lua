-- Navigation state only: no write to the simulation and no time advancement.
local Epoch=require "scripts.figure_epoch_style"
local Art=require "hybrid.figure_portrait"
local M={}
function M.rows(w,page,line,p)
 local old=page.outfit_cache;local q=w.civilization.figures.colonies;local yr=w.meta.year
 if old and old.line==line and old.person==p and old.year==yr and old.kin==q.sequence and old.seq==w.chronicle.sequence then return old.rows end
 local rows=Epoch.colony_history(w,page.origin,line,p,page.p)
 page.outfit_cache={line=line,person=p,year=yr,kin=q.sequence,seq=w.chronicle.sequence,rows=rows}
 return rows
end
function M.draw(self,g,page,line,p,rows,text,button,C,box,render)
 local cx,top=g.width*.5,g.height-126;local width=math.min(880,g.width-2*g.margin)
 text(self,cx,top+47,"ОБЛИК ПО ЭПОХАМ",.83,C.selected)
 text(self,cx,top+20,p.name.."  ·  местный род «"..line.name.."»",.62,C.accent)
 local w=#rows==1 and math.min(380,width) or (width-18)/2
 local floor=123;local h=top-floor
 for i,r in ipairs(rows) do
  local x=cx+(i-(#rows+1)/2)*(w+18)
  box(self,x,top-h/2,w,h,C.border);box(self,x,top-h/2,w-3,h-3,C.panel_alt)
  text(self,x,top-20,"ГОД "..r.year,.67,C.selected)
  text(self,x,top-46,r.outfit.style,.53,C.text)
  local source=r.event_id and "Открытие общества" or r.basis=="birth" and "В роду родился ребёнок" or "Первая запись жителя"
  text(self,x,top-67,source,.46,C.accent)
  local available=h-82
  local n=(render or Art.draw_colony)(self.world,page.origin,line,p,page.p,x,floor+available*.5,
   math.min(w-20,available),{w=w-30,h=available-8,citizen=true},r.outfit)
  if n then self.nodes[#self.nodes+1]=n end
 end
 text(self,cx,99,"Оснастка показана по технологиям общества.",.51,C.text)
 text(self,cx,78,"Это реконструкция, а не свидетельство местного применения или личной работы.",.44,C.muted)
 button(self,cx,43,228,30,"К ПЕРСОНАЖУ","colony_epoch_back",true)
end
return M
