-- An optional, read-only paragraph about a selected paid duty. An assignment alone has no story.
local Personal=require "scripts.figure_personal_duties"
local Figures=require "scripts.figures_reader"
local H=require "scripts.figure_handoff_evidence"
local House=require "scripts.house_duties"
local Projects=require "scripts.strategic_projects"
local C=require "scripts.figure_work_continuity"
local Results=require "scripts.chronicle_project_result"
local M={}
local function one(t,f)
 local found
 for _,x in ipairs(t) do if f(x) then if found then return end;found=x end end
 return found
end
local function name(n)return type(n)=="string" and #n>0 and #n<100 and not n:find("%c") end
local function person(w,line_id,person_id)
 local lines=Figures.lines(w)
 local l=one(lines,function(q)return q.id==line_id end)
 if not l or not name(l.name) then return end
 local people,parent=H.people(w,l)
 local actor=people[person_id];if not actor or not name(actor.person.name) then return end
 local li
 for i,q in ipairs(lines) do if q==l then li=i end end
 local v=Figures.select(w,li,actor.index)
 if v and v.person==actor.person and v.line==l then return v,people,parent end
end
local function death(w,l,p,y)
 if p.status~="dead" or p.death_year~=y then return end
 local r=one(w.civilization.figures.events,function(e)return e.figure_id==p.id and e.kind=="death" end)
 if r and r.year==y and r.lineage_id==l.id and r.society_id==l.society_id and r.settlement_id==l.settlement_id
    and l.founding and r.region_id==l.founding.region_id then return r.id end
end
local function shipment(d)
 local r=d.paid_fact.data.measure.route
 if not r or r.year~=d.paid_fact.year then return end
 local from=d.route_from==d.paid_fact.region_id
 if not from and d.route_to~=d.paid_fact.region_id then return end
 if d.route_goods=="food" then return from and "из посёлка отправили пищу" or "в посёлок пришла пища" end
 if d.route_goods=="materials" then return from and "посёлок отправил материалы" or "в посёлок привезли материалы" end
end
function M.read(w,line_id,person_id,receipt)
 local v,people,parents=person(w,line_id,person_id)
 if not v then return end
 local self={world=w};local rows=w.chronicle.entries
 local row=one(Personal.rows(self,v),function(r)return r.chapter_id==receipt end)
 local d=row and Personal.document(w,v,row)
 if not d or d.paid_fact.compact_evidence then return end
 local e=d.paid_fact;local a=House.evidence(e)
 if not a or e.year>w.meta.year or e~=one(rows,function(r)return r.id==receipt or r.ref==e.ref end) then return end
 local j=Projects.journal(w);local pos=H.positions(j)
 local hand,bad,h_ref=H.confirm(v.line,e,j,pos,people,parents)
 if bad or not pos[e.ref] then return end
 local old=hand and H.source(v.line,e,hand,people,parents)
 if hand and (not old or not name(old.name) or old.name==v.person.name) then return end
 local out={house=line_id,person=person_id,job=a.project,paid=e.id,paid_ref=e.ref}
 if a.family=="craft" then
  local index=C.finished(j)
  local course=C.course(e,j,pos,index)
  if not course or not old or not (d.materials>0 and d.industry>0) then return end
  local fin=one(rows,function(r)return r.data and r.data.id==a.project and (r.kind=="strategic_finished" or r.kind=="strategic_failed") end)
  if not fin or fin.kind~="strategic_finished" or fin.id<=e.id or fin.year<e.year or fin.year>w.meta.year
     or fin.society_id~=a.society or fin.region_id~=e.region_id or fin.data.town~=a.town then return end
  local outcome=Results.read(fin,rows)
  if not outcome or outcome.paid_entry~=e then return end
  out.outcome=fin.id
  local program=e.data.measure.school_program
  out.course_ref=j[index[program]].ref;out.handoff_ref=h_ref;out.predecessor=old.id
  return out
 end
 if a.family~="pact" then return end
 local part=shipment(d);if not part then return end
 if a.stage==2 and old then
  local prior=one(rows,function(r)local k=House.evidence(r);return k and k.project==a.project and k.stage==1 end)
  local aa=prior and House.evidence(prior)
  if not aa or aa.person~=old.id or aa.house~=line_id or aa.town~=a.town or aa.society~=a.society then return end
  local result=Results.deed_outcome(prior,rows)
  local pay=result and Results.read(result.entry,rows)
  local chain=C.two_deliveries(prior,e)
  if not chain or not pay or pay.paid_entry~=e or result.entry.kind~="strategic_finished" then return end
  out.earlier=prior.id;out.predecessor=old.id;out.handoff_ref=h_ref;out.outcome=result.entry.id
  return out
 end
 if a.stage~=1 or a.remaining~=1 then return end
 local endnote=Results.deed_outcome(e,rows)
 local z=endnote and endnote.entry
 if not z or z.kind~="strategic_failed" or z.data.measure.reason~="deadline" or z.year<=e.year or z.year>w.meta.year then return end
 for _,r in ipairs(rows) do local k=House.evidence(r);if (k and k.project==a.project and k.stage>1)
    or (r.kind=="strategic_finished" and r.data and r.data.id==a.project) then return end end
 out.outcome=z.id;out.death_record=death(w,v.line,v.person,e.year)
 return out
end
return M
