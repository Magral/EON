-- Editorial illustration of a verified shift from one-way instruction to
-- joint work. No witness, historic workbench or particular research
-- apparatus is attested by these receipts.
local Project=require "scripts.chronicle_project_result"
local M={}
local fields={engineering="ИНЖЕНЕРИЯ",biology="БИОЛОГИЯ",energy="ЭНЕРГЕТИКА",information="ОБМЕН ЗНАНИЯМИ"}
local function n(v)return type(v)=="number" and v>0 and v<math.huge end
local function int(v)return n(v) and v%1==0 end
local function equal(a,b)
 if type(a)~=type(b) then return false end
 if type(a)~="table" then return a==b end
 for k,v in pairs(a)do if not equal(v,b[k])then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end
 return true
end
local function exact(entries,e)
 local m
 for _,r in ipairs(entries or {})do
  if r.id==e.id or r.ref==e.ref or r.kind==e.kind and r.data and r.data.id==e.data.id then
   if m or r~=e then return end
   m=r
  end
 end
 return m==e
end
local function raw(w,e)
 local s=w.chronicle.strategic_projects
 local seen
 for _,r in ipairs(s and s.journal or {})do
  if r.ref==e.ref or r.kind==e.kind and r.data and r.data.id==e.data.id then
   if seen or r.ref~=e.ref or r.kind~=e.kind or r.year~=e.year or r.region_id~=e.region_id
    or r.civilization_id~=e.society_id or r.detail~=e.detail or not equal(r.data,e.data)then return end
   seen=r
  end
 end
 if not seen then return end
 local paid
 for _,r in ipairs(s.journal)do
  if r.kind=="strategic_work" and r.data and r.data.id==e.data.id then
   if paid or r.ref~=e.data.id.."/strategic_work/"..e.year or r.year~=e.year
    or r.region_id~=e.region_id or r.civilization_id~=e.society_id
    or r.data.stage~="strategic_work" or r.data.completed~=1
    or not equal(r.data.measure,e.data.measure.last)then return end
   for _,k in ipairs{"family","actor","town","other","destination","partner","field"}do
    if r.data[k]~=e.data[k]then return end
   end
   paid=r
  end
 end
 return paid
end
local function region(w,r)
 local map=w.planet and w.planet.map
 local p=map and map.regions and map.regions[r]
 return int(r) and p and p.id==r
end
function M.read(w,e)
 local h=w and w.chronicle
 local d=type(e)=="table" and e.data
 if not(h and w.meta and int(w.meta.year) and type(d)=="table" and d.family=="joint_research"
   and d.completed==1 and e.source=="strategy" and e.kind=="strategic_finished"
   and int(e.id) and int(e.year) and e.year<=w.meta.year and fields[d.field]
   and exact(h.entries,e))then return end
 local p=Project.read(e,h.entries)
 local lesson=p and p.lesson
 if not(lesson and raw(w,e) and exact(h.entries,lesson) and raw(w,lesson)
  and region(w,e.region_id) and region(w,d.destination) and d.destination~=e.region_id)then return end
 local m=d.measure.last
 if not(n(m.teacher_work) and n(m.learner_work) and n(m.knowledge) and n(m.materials) and n(m.partner_materials)
  and m.knowledge<=.6*(m.learner_work+m.teacher_work)+1e-8
  and n(d.measure.materials) and math.abs(d.measure.materials-m.materials)<1e-8)then return end
 return {year=e.year,lesson_year=lesson.year,teacher=d.destination,learner=e.region_id,
  field=d.field,label=fields[d.field],gain=m.knowledge,teacher_paid=m.partner_materials,learner_paid=m.materials}
end
function M.draw(s,e,x,y,w,h,ui)
 if w<350 or h<270 then return false end
 local q=M.read(s.world,e);if not q then return false end
 local c=ui.colors;local top,bottom=y+h*.5,y-h*.5
 ui.box(s,x,y,w,h,c.panel_alt)
 ui.text(s,x,top-12,"СНАЧАЛА УРОК · "..q.lesson_year.." Г.",.51,c.accent)
 ui.text(s,x,top-30,("Регион %d → регион %d"):format(q.teacher,q.learner),.51,c.text)
 ui.box(s,x,top-42,w-16,1,c.border)
 ui.text(s,x,top-55,("ТЕПЕРЬ ВМЕСТЕ · %d Г."):format(q.year),.53,c.selected)
 -- One shared editorial picture. Its two sides are not inventory, the
 -- particular apparatus of either institution, or a historical scene.
 local ph=h-119;local pw=math.min(w-18,ph*2)
 local node=ui.box(s,x,top-65-ph*.5,pw,pw*.5,vmath.vector4(1,1,1,1))
 gui.set_texture(node,"editorial_joint_study")
 gui.play_flipbook(node,"joint_study")
 ui.text(s,x,bottom+39,q.label.." · РАБОТАЛИ ОБА ПОСЕЛЕНИЯ",.48,c.text)
 ui.text(s,x,bottom+15,"СОВМЕСТНОЕ ИССЛЕДОВАНИЕ · УСЛОВНЫЙ ОБРАЗ",.47,c.muted)
 return true
end
return M
