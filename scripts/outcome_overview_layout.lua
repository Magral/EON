-- Display-only placement for a completed planetary story. Keeps all actions
-- and the detailed six-condition readout in the original screen.
local M={}
function M.geometry(margin,width,screen_width,heading)
 local pw=width*.327;local dw=width*.655
 return {world_x=margin+pw*.5,world_w=pw,world_top=heading+12,world_bottom=158,
  world_y=329,world_d=math.min(282,pw-24),world_label=173,
  story_x=screen_width-margin-dw*.5,story_w=dw}
end
function M.draw(self,view,stats,final,layout,timeline,ui,tint)
 local c,x,w=ui.colors,layout.story_x,layout.story_w
 local shown=timeline.highlight(view.milestones)
 local count=#shown
 ui.box(self,x,172,w,218,c.panel)
 ui.box(self,x,281,w,1,tint)
 local caption=final and "ИТОГОВАЯ ХРОНОЛОГИЯ" or "ВЕХИ СЕЙЧАС"
 ui.text(self,x,269,caption.."  ·  "..count.." ИЗ "..#view.milestones..
  (count<#view.milestones and "  ·  ВСЕ В ПОДРОБНОСТЯХ" or ""),.43,tint)
 if count>0 then
  local cw=math.min(244,(w-16)/count)
  ui.box(self,x,89,(count-1)*cw+cw*.75,1,tint)
  for i,m in ipairs(shown)do
   local cx=x+(i-(count+1)*.5)*cw;local inner=cw-9
   ui.box(self,cx,171,inner+2,166,c.border)
   ui.box(self,cx,171,inner,164,c.panel_alt)
   timeline.draw(self,m,cx,188,inner-4,124,ui)
   local label=ui.text(self,cx,107,m.name,.42,c.text)
   gui.set_line_break(label,true)
   gui.set_size(label,vmath.vector3((inner-7)/(.42*1.3),35,0))
   ui.pie(self,cx,89,6,6,tint)
   ui.text(self,cx,76,"ГОД "..ui.integer(m.year),.42,tint)
  end
 else
  ui.text(self,x,172,"ПОДТВЕРЖДЁННЫХ ВЕХ НЕТ",.50,c.muted)
 end
 x,w=layout.world_x,layout.world_w
 ui.box(self,x,110,w,94,c.panel)
 ui.box(self,x,157,w,1,tint)
 ui.text(self,x,146,"СВОДКА МИРА",.48,c.accent)
 for i,fact in ipairs({{"Поселений",stats.settlements},{"Открытий",stats.discoveries},{"Пик населения",stats.peak_population}})do
  local yy=134-i*20
  local label=ui.text(self,x-w*.5+14,yy,fact[1],.43,c.muted)
  gui.set_pivot(label,gui.PIVOT_W)
  local num=ui.text(self,x+w*.5-14,yy,ui.integer(fact[2]),.57,tint)
  gui.set_pivot(num,gui.PIVOT_E)
 end
end
return M
