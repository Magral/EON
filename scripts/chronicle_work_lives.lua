-- Structured historical reading. Birthplace is dated, names are identities, a
-- recorded duty is not an inferred career. Optional pages only on proved chains.
local V=require "scripts.chronicle_view"
local O=require "scripts.society_origin"
local N=require "scripts.species_names"
local F=require "scripts.figures_reader"
local R=require "scripts.situation_rule_catalog"
local M={}
local fields={biology="биологии",energy="энергетике",information="информационным системам",engineering="инженерии"}
local function pos(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function one(t,p)local h;for _,v in ipairs(t or {})do if type(v)=="table" and p(v)then if h then return end;h=v end end;return h end
local function kept(w,e)return e and pos(e.id) and pos(e.year) and e.year<=w.meta.year and one(w.chronicle.entries,function(q)return q.id==e.id or e.ref and e.ref==q.ref end)==e end
local function same(a,b)return type(a)=="number" and type(b)=="number" and a>0 and b>0 and math.abs(a-b)<.0000001 end
local function title(w,id)
 local s=one(w.civilization.societies,function(q)return q.id==id end)
 local t=s and N.society(w,s);return t and (t:gsub("^Общество: ",""))
end
local function chain(w,mode,title,...)
 local p={...};local n=#p;local ids={};local seen={}
 for i=1,n-3 do local e=p[i];if not kept(w,e) or seen[e.id] or (i>1 and (p[i-1].id>=e.id or p[i-1].year>e.year))then return end;seen[e.id]=true;ids[i]=e.id end
 local prose={p[n-2],p[n-1],p[n]};for _,s in ipairs(prose)do if type(s)~="string" or s=="" then return end end
 return {family=mode,title=title,ids=ids,paragraphs=prose}
end
function M.kind(e)
 return type(e)=="table" and (e.source=="civilization" and e.kind=="university" or e.source=="strategy" and e.kind=="strategic_finished" and type(e.data)=="table" and
   (e.data.family=="workshop_practical" or e.data.family=="partnership" or e.data.family=="dissemination") or e.source=="passage" and (e.kind=="passage_traded" or e.kind=="passage_trained"))
end
local function university(w,e)
 local q=require("scripts.chronicle_school_line").read(w,e);if not q then return end
 local l=F.lines(w)[q.line_index];local a=l and l.people[q.ancestor_index];local b=l and l.people[q.descendant_index]
 local f=one(w.chronicle.entries,function(x)return x.source=="civilization" and x.kind=="founding" and x.society_id==e.society_id and x.region_id==e.region_id end)
 local origin=f and O.read(f);local place=origin and O.place(f);local home=origin and F.founding_target(w,f.id)
 local s=R.observation(q.school);local u=R.observation(e)
 if not(a and b and a.id==q.ancestor and b.id==q.descendant and place and home and home.line_id==l.id and s and u and s.actors[1].id==u.actors[1].id
     and a.death_year and b.birth_year>a.death_year and s.costs[1] and u.costs[1] and s.costs[1].amount>0 and u.costs[1].amount>0)then return end
 local period=e.year-q.school.year
 local last=period%10;local teens=period%100
 local age=period>100 and "больше века" or period.." "..(teens>=11 and teens<=14 and "лет" or last==1 and "год" or last>=2 and last<=4 and "года" or "лет")
 local areas={biology="биологией",energy="энергетикой",information="работой со сведениями",engineering="инженерным делом"}
 local early,late=s.after.work and areas[s.after.field],u.after.work and areas[u.after.field]
 if not (early and late)then return end
 local continuation=s.after.field==u.after.field and ("И в это время в посёлке занимались "..late..".")
   or ("На этот раз в посёлке занимались "..late..".")
 return chain(w,"institution","Две жизни одного посёлка",f,q.school,e,
  ("История рода «%s» началась %s. Когда здесь открылась первая школа, %s уже был взрослым. Община выделила материалы на учебное заведение. В то время в посёлке занимались %s."):format(l.name,place,a.name,early),
  ("%s умер ещё до того, как родился %s. Они не могли знать друг друга, однако родословная позволяет проследить связь между этими двумя именами."):format(a.name,b.name),
  ("С открытия школы прошло %s. В том же посёлке община снова выделила материалы — теперь на университет. К тому времени вырос и %s. %s Так школа и университет оказались на страницах двух разных жизней одного рода."):format(age,b.name,continuation))
end
local function workshop(w,e,r)
 local x=require("scripts.chronicle_founders_work").read(w,e,r);if not x then return end
 local site=O.place(x.founding);local a=x.who;local parent=F.founding_target(w,x.founding.id)
 local s=x.paid.data.measure;local endm=e.data.measure.last
 if not(site and a and parent and parent.founder and parent.line_id==x.line.id and r.prepared_by and x.opening.detail=="Металлургия"
    and s and s.ordinary_town_spend and s.ordinary_town_spend>0 and same(s.material_before-s.material_after,s.materials)
    and s.industry_after>s.industry_before and endm and endm.native_technology=="metallurgy" and endm.materials>0)then return end
 local p2=("%s отвечал не за изобретение металла, а за оснастку мастерской. Из общего запаса уже брали материалы на обычные дела посёлка. На мастерскую отложили ещё одну долю. После этой работы община могла производить больше; металлургией она пока не владела."):format(a.name)
 local died=a.status=="dead" and a.death_year and a.death_year>x.paid.year and a.death_year<e.year
 local p3=died and ("%s не застал новой работы. Материалы на неё выделяли уже после его смерти. Именно тогда общество освоило металлургию. В истории мастерской остались два разных дела: за оснастку отвечал %s, а новый способ обработки металла освоила община."):format(a.name,a.name)
  or "Для следующего шага община выделила материалы ещё раз. На этот раз их потратили уже не на оснастку, а на практическое освоение нового ремесла. Именно тогда в посёлке научились обрабатывать металл."
 local o=O.read(x.founding);local life=o and o.subsistence=="aquatic" and "Пищу первые поселенцы добывали в воде." or o and o.subsistence=="pastoral" and "Первые жители питались растительным кормом." or "Тогда здесь был только первый посёлок общины."
 return chain(w,"workshop","Мастерская раньше металла",x.founding,x.paid,r.prepared_by,x.opening,e,
  ("Поселение, в котором много позже научились обрабатывать металл, начиналось %s. %s Одного из первых поселенцев звали %s. Этим именем открывается родословная «%s». У одного из потомков в летописи сохранилось и поручение."):format(site,life,parent.founder,x.line.name),p2,p3)
end
local function successor(w,e,r)
 local arc=require("scripts.chronicle_house_arc").read(w,e,r);if not(arc and arc.role=="handoff")then return end
 local f,onework,twowork=arc.events[1],arc.events[2],arc.events[3]
 local a,b=require("scripts.house_duties").evidence(onework),require("scripts.house_duties").evidence(twowork)
 local site=O.place(f);local p=onework.data.measure.route;local q=twowork.data.measure.route
 if not(a and b and site and arc.chain[#arc.chain-1].id==a.person and arc.chain[#arc.chain].id==b.person and p and q and p.amount>0 and q.amount>0)then return end
 local goods={food="пищу",materials="материалы"}
 local function act(v)if not goods[v.goods] then return end
  if v.to_region==e.region_id then return "посёлок получил от соседей "..goods[v.goods] end
  if v.from_region==e.region_id then return "посёлок передал соседям "..goods[v.goods] end
 end
 local first,last=act(p),act(q);if not(first and last)then return end
 local prev=arc.chain[#arc.chain-1];local ending="Первая запись об обмене не стала последней."
 if prev.status=="dead" and prev.death_year==e.year then ending=("В том же году умер %s. Одной датой отмечены и утрата для рода, и дело, которое его потомок успел довести до конца."):format(a.name)end
 return chain(w,"inheritance","Вторая поставка",f,onework,twowork,e,
  ("История рода «%s» начинается с тех времён, когда %s жил среди первых поселенцев %s. Позднейшее дело рода началось с груза, а не с новой записи в родословной: %s. За эту часть работы отвечал %s."):format(arc.line,arc.chain[1].name,site,first,a.name),
  ("После первой поставки оставалось ещё одно дело: поддержать обмен во второй раз. Поручение перешло к представителю следующего поколения: за работу взялся %s. Для родословной он уже был продолжателем ветви. Для посёлка же второй груз ещё предстояло получить или отправить."):format(b.name),
  ("Ответ сохранился в следующей записи: %s. За этот груз отвечал уже %s. %s"):format(last,b.name,ending))
end
local function sharing(w,e,r)
 local p=require "scripts.research_provenance";local v=p.transfer(e);local o=p.source_chapter(e,w.chronicle.entries)
 local d=e.data;local a=title(w,d.actor);local b=title(w,d.partner)
 if not(o and v and r.research_source==o and o.data.family=="research" and o.data.completed==2 and o.data.measure.funded_access_opened and v.field and fields[v.field] and a and b and a~=b and d.actor==e.society_id and o.year<e.year and v.materials>0 and v.knowledge>0)then return end
 local first=one(w.chronicle.entries,function(x)return x.kind=="strategic_work" and x.source=="strategy" and x.data and x.data.id==o.data.id and x.data.completed==1 and x.data.actor==o.data.actor and x.data.town==o.data.town and x.data.field==v.field end)
 -- Long intervals can prune the initial paid step. Both paid stages are then
 -- still certified by the archived completion; don't invent a third dated page.
 local dur=e.year-o.year
 local lead=("Знания, которыми впоследствии поделилось общество «%s», появились не в год их передачи. В посёлке уже завершили исследование по %s. Работа потребовала материалов из собственных запасов и двух оплаченных этапов."):format(a,fields[v.field])
 local middle=dur>100 and "Больше века спустя результат снова появляется в летописи. Точная ссылка на завершённое исследование сохранилась, несмотря на время, разделившее две записи. Теперь части этих знаний предстояло выйти за пределы посёлка."
 or "Продолжение этой работы появилось за пределами посёлка. До соседей должны были дойти знания, уже полученные и сохранённые после исследования, а не обещание будущего открытия."
 local close=("Из местных запасов вновь выделили материалы, но потратили их на другую задачу: передачу знаний обществу «%s». У тех, кто принял результаты, прибавилось знаний по %s. Новая запись отмечает передачу, а не повторное открытие."):format(b,fields[v.field])
 if first and kept(w,first) and first.id<o.id then return chain(w,"transfer","Второй путь знания",first,o,e,lead,middle,close)end
 return chain(w,"transfer","Второй путь знания",o,e,lead,middle,close)
end
local function agreement(w,e,r)
 local log=w.chronicle.entries;local C=require "scripts.chronicle_passage_result";local z=C.read(e,log);local sig=z and z.contract
 if not(sig and r.contract==sig)then return end
 local prior=C.project_pair(sig,log);local d=e.data;local a,b=title(w,d.actor),title(w,d.partner)
 if not(prior and prior.data.family=="partnership" and a and b and a~=b and prior.data.measure and prior.data.measure.last and prior.data.measure.last.route)then return end
 local route=prior.data.measure.last.route;local oldcargo=({food="пище",materials="материалах"})[route.goods]
 if not(oldcargo and type(route.amount)=="number" and route.amount>0)then return end
 local work=require("scripts.chronicle_project_result").read(prior);if not(work and work.exchange_credential and kept(w,prior) and prior.year<=sig.year)then return end
 local relation=("Прежде чем между обществами «%s» и «%s» появился договор, их посёлки уже имели дело друг с другом. В последней записи об обмене до договора речь шла о %s. Это была состоявшаяся передача, а не обещание следующей."):format(a,b,oldcargo)
 if e.kind=="passage_traded"then
  local m=d.measure;local booked=C.order_scene(w,e,log,r);if not(booked and booked.contract==sig and m.posting and same(m.posting.to_after-m.posting.to_before,m.amount) and same(m.posting.from_before-m.posting.from_after,m.amount) and m.price>0)then return end
  return chain(w,"order","Когда груз оказался на складе",prior,sig,e,relation,
   "Теперь посёлок получил право покупать у соседей материалы. Договор уже был заключён, а на складе покупателя от него ещё ничего не прибавилось. Пока дело ограничивалось правом на заказ, материал оставался у соседей.",
   ("Позже за заказ заплатили из казны общества «%s». Материал поступил на склад посёлка. У соседей убыло ровно столько, сколько здесь прибавилось: договор превратился в груз не в день подписания, а в день поставки."):format(a))
 end
 if e.kind=="passage_trained" and fields[d.field] and d.measure.host_paid>0 and d.measure.guest_paid>0 and d.measure.work>0 then
  return chain(w,"visit","Что привезли с собой гости",prior,sig,e,relation,
   ("Новое соглашение касалось уже не груза. Оно дало исследователям общества «%s» возможность учиться у соседей. Само разрешение ничего не прибавило к тому, что они знали: для занятия нужны были материалы и у гостей, и у хозяев."):format(a),
   ("Когда встреча состоялась, обе стороны внесли свою долю. В обществе «%s» после занятия стало больше знаний по %s. Это был результат работы вместе, а не открытие новой технологии в момент, когда стороны договорились встретиться."):format(a,fields[d.field]))
 end
end
function M.read(w,e)
 if not(M.kind(e) and w and w.meta and w.civilization and w.chronicle and kept(w,e) and type(e.society_id)=="string" and e.society_id~="")then return end
 if e.kind=="university"then return university(w,e)end
 if not(e.data and e.data.actor==e.society_id)then return end
 local r=V.project_result(e,w.chronicle.entries,w);if not r then return end
 if e.data.family=="workshop_practical"then return workshop(w,e,r)elseif e.data.family=="partnership"then return successor(w,e,r)elseif e.data.family=="dissemination"then return sharing(w,e,r)else return agreement(w,e,r)end
end
return M
