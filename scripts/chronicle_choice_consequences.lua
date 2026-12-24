-- A decision may open an opportunity without paying for its later use.
-- End on the witnessed consequence; never narrate the untaken branch.
local M={}
local P=require "scripts.research_provenance"
local Contracts=require "scripts.chronicle_passage_result"
local Projects=require "scripts.chronicle_project_result"
local fields={biology="биологии",energy="энергетике",engineering="инженерии",information="информатике"}
local function unique(log,row)
 if not (type(row)=="table" and type(row.id)=="number" and type(row.ref)=="string" and row.ref~="") then return end
 local seen
 for _,v in ipairs(log) do if type(v)~="table" then return end;if v.id==row.id or v.ref==row.ref then
  if seen or v~=row then return end;seen=true
 end end
 return seen
end
local function elapsed(a,b)
 local n=b-a
 if n==1 then return "На следующий год" end
 if n==2 then return "Два года спустя" end
 local d,m=n%10,n%100
 return n.." "..(m>=11 and m<=14 and "лет" or d==1 and "год" or d>=2 and d<=4 and "года" or "лет").." спустя"
end
local function num(n,places)
 if n>0 and n<.5*10^(-places) then return "меньше "..num(10^(-places),places) end
 return (("%."..places.."f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function before(w,e,p)
 return p and p.id<e.id and p.year<=e.year and e.year<=w.meta.year and unique(w.chronicle.entries,p)
end
local function transfer(w,e,r)
 local d=P.transfer(e);local a=P.source_chapter(e,w.chronicle.entries)
 if not (d and d.from.actor~=d.to.actor and r.research_source==a and a and before(w,e,a)
     and a.year<e.year and a.data.family=="research" and fields[d.field]) then return end
 local study=Projects.read(a,w.chronicle.entries)
 if not study or not a.data.measure.funded_access_opened then return end
 local total=e.year-a.year;local body
 if total>=200 then
  body=("В %d-м посёлок закончил исследование по %s. %s у этой работы появилось продолжение за пределами общины: частью знаний поделились с соседним посёлком."):format(a.year,fields[d.field],elapsed(a.year,e.year))
 elseif total>=100 then
  body=("Между двумя записями прошло больше века. В %d-м посёлок закончил исследование по %s. В %d-м часть этих знаний вышла за пределы общины: посёлок выделил материалы, чтобы передать их соседям."):format(a.year,fields[d.field],e.year)
  if total==100 then body=body:gsub("больше века","ровно век")end
 else
  body=("В %d-м посёлок закончил исследование по %s. %s знания пересекли границу: соседи получили часть того, что прежде знали здесь."):format(a.year,fields[d.field],elapsed(a.year,e.year))
 end
 return body,("ИЗ РЕГИОНА %d В %d · ЗНАНИЯ +%s · МАТЕРИАЛЫ %s"):format(d.from.region,d.to.region,num(d.knowledge,5),num(d.materials,4)),{a,e}
end
local function treaty(w,e,r)
 local log=w.chronicle.entries
 local p=Contracts.read(e,log);local sig=p and p.contract
 if not sig or r.contract~=sig or not before(w,e,sig) or sig.year>=e.year then return end
 local src=Contracts.project_pair(sig,log)
 if not src or not before(w,sig,src) then return end
 local m=e.data.measure;local body
 if e.kind=="passage_traded" then
  local published=Contracts.order_scene(w,e,log,r)
  if not published or published.body~=r.body or r.record_note~=p.legacy_facts then return end
  body=("В %d-м после обмена с соседями посёлок получил право покупать у них материалы. %s груз лёг на склад. Со склада соседей убыло ровно столько, сколько прибыло сюда. За груз заплатили из казны."):format(sig.year,elapsed(sig.year,e.year))
 elseif e.kind=="passage_trained" and p.body==r.body and not r.record_note and fields[e.data.field] then
  body=("В %d-м договор открыл исследователям дорогу к соседям. %s хозяева приняли гостей. Обе стороны выделили материалы на занятие, а знания по %s пополнились у тех, кто пришёл учиться."):format(sig.year,elapsed(sig.year,e.year),fields[e.data.field])
 else return end
 return body,p.legacy_facts,{src,sig,e}
end
function M.read(w,e,r)
 if not(type(w)=="table" and type(w.meta)=="table" and type(w.meta.year)=="number"
     and type(w.chronicle)=="table" and type(w.chronicle.entries)=="table" and type(r)=="table"
     and type(e)=="table" and type(e.data)=="table" and type(e.year)=="number" and e.year<=w.meta.year
     and (e.kind=="passage_traded" or e.kind=="passage_trained"
         or e.kind=="strategic_finished" and e.data.family=="dissemination")) then return end
 if not unique(w.chronicle.entries,e) then return end
 if e.kind=="strategic_finished" then
  return transfer(w,e,r)
 end
 return treaty(w,e,r)
end
return M
