-- An illustrated footnote to the first outcome. A shared surname or
-- species is not kinship: walk every registered biological edge. No
-- participant caused the energy award, orbital transition, or ending here.
local Kin=require "scripts.figure_kin_story"
local Portrait=require "hybrid.figure_portrait"
local Timeline=require "scripts.outcome_timeline_art"
local M={}
local function positive(n)return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function name(n)
 if type(n)~="string" or n=="" or n:find("%c")then return end
 local _,len=n:gsub("[^\128-\191]","")
 return len>=1 and len<=16
end
local function plate(l,p)
 local d=Portrait.describe(l,p)
 return d and d.body and d.file==d.body and not d.plan
end
function M.read(w)
 local f=w and w.planetary and w.planetary.outcome
 local a=f and f.achievements
 if not(f and f.kind=="sustainable" and a and positive(a.sapience) and positive(a.balance)
  and a.sapience<a.balance and positive(f.year) and a.balance<f.year)then return end
 local early=Timeline.read(w,{id="sapience",year=a.sapience})
 local late=Timeline.read(w,{id="balance",year=a.balance})
 if not(early and early.kind=="person" and late and late.kind=="balance_person"
  and early.fact.line==late.fact.line)then return end
 local l,first,last=early.fact.line,early.fact.person,late.fact.person
 if not(l.people[1]==first and name(l.name) and name(first.name) and name(last.name))then return end
 local known,parent_of=Kin.links(l,w.meta.year)
 local i=tonumber(last.id:match("%.(%d+)$"))
 if not(positive(i) and known(i)==last)then return end
 local path={}
 while i do
  local p=known(i)
  if not(p and p.id==l.id.."."..i)then return end
  path[#path+1]=p
  if i==1 then break end
  local j=parent_of(i)
  if not(positive(j) and j<i)then return end
  i=j
 end
 if #path<4 or path[#path]~=first then return end
 -- Pick a real parental observation near the middle of the *elapsed
 -- years*, not the midpoint of the entire household registry.
 local midpoint=(a.balance+a.sapience)*.5
 local middle,child,distance
 for k=3,#path-1 do
  local p,c=path[k],path[k-1]
  local dist=math.abs(c.birth_year-midpoint)
  if (not distance or dist<distance) and name(p.name) and name(c.name) and p.name~=c.name
   and p.name~=first.name and p.name~=last.name and plate(l,p)then
   middle,child,distance=p,c,dist
  end
 end
 if not middle or not plate(l,first) or not plate(l,last) then return end
 return {line=l,edges=#path-1,span=a.balance-a.sapience,
  first=first,first_year=a.sapience,middle=middle,child=child,middle_year=child.birth_year,
  last=last,last_year=a.balance}
end
function M.draw(self,x,w,ui)
 if w<608 then return false end
 local q=M.read(self.world)
 if not q then return false end
 local c=ui.colors
 local start=#self.nodes
 local function rollback()for i=#self.nodes,start+1,-1 do gui.delete_node(self.nodes[i]);self.nodes[i]=nil end end
 local width=(w-20)/3
 local rows={
  {q.first,q.first_year,"Первая запись рода"},
  {q.middle,q.middle_year,"Ребёнок: "..q.child.name},
  {q.last,q.last_year,"В год равновесия"}}
 for j,r in ipairs(rows)do
  local cx=x+(j-2)*(width+4);local left=cx-width*.5
  ui.box(self,cx,112,width,70,c.border);ui.box(self,cx,112,width-2,68,c.panel_alt)
  local sw=math.min(100,width*.35); local sx=left+sw*.5+2
  local n=(ui.person or Portrait.draw)(q.line,r[1],sx,112,64,nil,{w=sw-5,h=64},r[2])
  if not n then rollback();return false end
  self.nodes[#self.nodes+1]=n
  local tx=left+sw+(width-sw)*.5
  ui.text(self,tx,131,r[1].name,.55,c.text)
  ui.text(self,tx,113,r[2].." г.",.46,c.accent)
  ui.text(self,tx,94,r[3],.38,c.muted)
 end
 ui.text(self,x,156,"РОД «"..q.line.name.."»  ·  "..q.span.." Г. МЕЖДУ ЗАПИСЯМИ",.49,c.accent)
 ui.text(self,x,67,"Связей родитель → ребёнок: "..q.edges..". Родство не означает вклад в зрелость. Портреты — реконструкции.",.39,c.muted)
 return true
end
return M
