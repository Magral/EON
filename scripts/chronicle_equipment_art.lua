-- Historical reconstructions of society equipment. A dated adult likeness
-- can illustrate what the society knew, never who invented/used an object.
local Epoch=require "scripts.figure_epoch_style"
local Portrait=require "hybrid.figure_portrait"
local Art=require "scripts.chronicle_art"
local Kin=require "scripts.figure_kin_story"
local Reader=require "scripts.figures_reader"
local End=require "scripts.figure_observation_end"
local M={}
local function positive(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function one(rows,p)
 local out
 for _,v in ipairs(rows or {})do if type(v)=="table" and p(v) then if out then return end;out=v end end
 return out
end
function M.pick(w,e)
 if not (e and e.source=="civilization" and e.kind=="technology" and e.region_id==0 and positive(e.year)
  and positive(e.id) and w and w.meta and e.year<=w.meta.year and type(e.society_id)=="string"
  and one(w.chronicle.entries,function(q)return q.id==e.id end)==e) then return end
 local society=one(w.civilization.societies,function(q)return q.id==e.society_id end)
 if not society or society.name~=e.subject_name then return end
 -- Cross-check independent native history, and not only the current level.
 local record=one(w.civilization.events,function(q)return q.kind=="technology" and q.civilization_id==e.society_id
    and q.year==e.year and (q.region_id or 0)==0 end)
 if not record or record.detail~=e.detail or record.ref~=e.ref then return end
 local tried=0
 for _,line in ipairs(Reader.lines(w))do
  if line.society_id==society.id and line.species_id==society.species_id
   and (not line.untraced or positive(line.untraced) and e.year<line.untraced) then
   local known=Kin.links(line,w.meta.year)
   for i=1,#line.people do
    local p=known(i)
    if p and positive(p.adult_year) and p.adult_year<e.year and p.first_seen<=p.adult_year
      and (not p.death_year or p.death_year>e.year) and End.before(p,e.year) then
     tried=tried+1
     local when=Epoch.date(w,line,p,e.id)
     local look=when and Epoch.resolve(w,line,p,when)
     local image=look and look.source==e.id and look.material_source==e.id and look.style==e.detail and Portrait.civic_image(line,p,look)
     if image then return {event=e,line=line,person=p,when=when,look=look,image=image} end
     -- Four candidates bound repeated archive scans at each open card.
     if tried>=4 then return end
    end
   end
  end
 end
end
function M.draw(self,e,x,y,w,h,ui)
 local s=M.pick(self.world,e);if not s then return false end
 local compact=h<180
 local foot=compact and 34 or 44
 local ph=h-foot
 -- Neutral study ground. It is not a map, settlement or historical place.
 Art.draw(self,{source="archived_equipment",region_id=0},"study",x,y+foot*.5,w,ph,nil,ui)
 local node=Portrait.draw(s.line,s.person,x,y+foot*.5,ph-8,s.look,
    {w=w-15,h=ph-8,citizen=true},e.year)
 if not node then return false end
 self.nodes[#self.nodes+1]=node
 ui.box(self,x,y-h*.5+foot*.5,w,foot,ui.colors.panel_alt)
 ui.text(self,x,y-h*.5+foot*.70,"ОСНАСТКА ОБЩЕСТВА",compact and .41 or .54,ui.colors.text)
 ui.text(self,x,y-h*.5+foot*.31,"РЕКОНСТР. · АВТОР НЕИЗВЕСТЕН",compact and .34 or .43,ui.colors.muted)
 return true
end
return M
