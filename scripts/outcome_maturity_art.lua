-- The award ledger proves the year, not a local power station or an actor.
-- A dated contemporary is admitted only by the saved first-outcome receipt,
-- an exact archived era transition and their own retained birth register.
local Figures=require "scripts.figures_reader"
local Kin=require "scripts.figure_kin_story"
local End=require "scripts.figure_observation_end"
local Epoch=require "scripts.figure_epoch_style"
local Portrait=require "hybrid.figure_portrait"
local View=require "scripts.chronicle_view"
local Turn=require "scripts.civilization_turn"
local M={}
local function int(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function one(rows,p)
 if type(rows)~="table"then return end
 local out
 for _,r in ipairs(rows)do if type(r)=="table" and p(r)then if out then return end;out=r end end
 return out
end
function M.read(w,m)
 if not(w and w.meta and int(w.meta.year) and m and int(m.year) and m.year<=w.meta.year
    and w.planetary and w.planetary.achievements and w.planetary.achievements[m.id]==m.year)then return end
 if m.id=="clean"then return {kind="clean_award"} end
 if m.id~="balance"then return end
 local f=w.planetary.outcome;local b=f and f.stats and f.stats.best
 if not(f and f.kind=="sustainable" and f.year==m.year+9 and f.achievements and f.achievements.balance==m.year
    and b and b.ready and b.passed==6 and type(b.checks)=="table" and #b.checks==6 and type(b.id)=="string")then return end
 local remaining={era=true,population=true,education=true,energy=true,society=true,nature=true}
 for _,c in ipairs(b.checks)do
  if type(c)~="table" or not remaining[c.id] or c.ok~=true then return end
  remaining[c.id]=nil
 end
 if next(remaining)then return end
 local entries=w.chronicle and w.chronicle.entries
 local outcome=one(entries,function(r)return r.source=="civilization" and r.kind=="planetary_outcome" and r.year==f.year and r.society_id==b.id end)
 local era=one(entries,function(r)return r.source=="civilization" and r.kind=="era_transition" and r.year==m.year and r.society_id==b.id end)
 if not(outcome and outcome.detail==f.title and era and int(era.id) and int(outcome.id) and era.id<outcome.id
    and one(entries,function(r)return r.id==era.id end)==era
    and one(entries,function(r)return r.id==outcome.id end)==outcome)then return end
 local proof=View.society_milestone(w,era,Turn.observation(w,era.id))
 if not(proof and proof.archived and proof.to=="Орбитальные технологии")then return end
 local line=one(Figures.lines(w),function(l)return l.society_id==b.id and l.founding~=nil end)
 local reg=w.civilization.figures
 if not(line and reg and type(reg.events)=="table")then return end
 local known,parent_of=Kin.links(line,w.meta.year)
 local chosen
 for j=#reg.events,1,-1 do
  local r=reg.events[j]
  if r.kind=="birth" and r.lineage_id==line.id and r.society_id==b.id and r.settlement_id==line.settlement_id
     and int(r.id) and int(r.year) and r.year<m.year and type(r.figure_id)=="string" then
   local i=tonumber(r.figure_id:sub(#line.id+2))
   local p=int(i) and known(i)
   if p and p.id==r.figure_id and p.birth_year==r.year and p.first_seen==r.year and p.parent_id==r.parent_id and parent_of(i)
     and int(p.adult_year) and p.adult_year<m.year and (not p.death_year or p.death_year>m.year) and End.before(p,m.year)
     and (not chosen or r.year>chosen.record.year)then
    local same=one(reg.events,function(q)return q.id==r.id or q.kind=="birth" and q.figure_id==r.figure_id end)
    if same==r then
     local when=Epoch.date(w,line,p,era.id)
     -- No renderer-authoritative costume for this recorded orbital epoch.
     -- Only the actual adult likeness is admissible, never a speculative
     -- suit or the older society equipment presented as the new invention.
     local art=when and when.year==m.year and Portrait.describe(line,p)
     if art and art.body and art.file==art.body and not art.plan then
      chosen={line=line,person=p,art=art.file,record=r};break
     end
    end
   end
  end
 end
 if chosen then return {kind="balance_person",fact=chosen,era=era,year=m.year,outcome=outcome}end
end
return M
