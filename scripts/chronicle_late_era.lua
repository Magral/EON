-- Shared documentary chronology: a documented capability and an epoch
-- transition are different events. Never infer a specific power plant,
-- fuel saving, signer, industry output or the reason for an era transition.
local V=require "scripts.chronicle_view"
local N=require "scripts.species_names"
local D=require "scripts.chronicle_discovery"
local R=require "scripts.situation_rule_catalog"
local M={}
local function pos(n)return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function one(t,p)local h;for _,r in ipairs(t or {})do if type(r)=="table" and p(r)then if h then return end;h=r end end;return h end
local function years(n)
 local a,b=n%10,n%100
 return n.." "..(b>=11 and b<=14 and "лет" or a==1 and "год" or a>=2 and a<=4 and "года" or "лет")
end
local known={energy="Эффективные энергосети",information="Системы обмена знаниями"}
local eras={"Локальные практики","Механические сети","Планетарная энергетика","Глобальная координация"}
local transitions={}
for i=1,#eras-1 do transitions[i]=eras[i].." → "..eras[i+1] end

function M.kind(e)
 return type(e)=="table" and e.region_id==0 and (e.source=="politics" and e.kind=="alliance" or e.source=="civilization"
  and (e.kind=="scientific_discovery" and e.detail==known.energy
   or e.kind=="era_transition" and (e.detail==transitions[2] or e.detail==transitions[3])))
end

local function exact(w,e,domain)
 return e.region_id==0 and e.source=="civilization" and pos(e.year) and pos(e.id) and e.year<=w.meta.year
  and one(w.chronicle.entries,function(q)return q.id==e.id or q.source==e.source and q.society_id==e.society_id
     and q.region_id==e.region_id and q.kind==e.kind and q.year==e.year and q.detail==e.detail end)==e
  and one(w.civilization.events,function(q)return q.domain==domain and q.kind==e.kind and q.detail==e.detail
        and q.civilization_id==e.society_id and q.region_id==0 and q.year==e.year end)
end
local function chain(w,ending,s)
 local function prior(kind,detail)
  local r=one(w.chronicle.entries,function(q)return q.source=="civilization" and q.kind==kind and q.region_id==0
    and q.society_id==ending.society_id and q.detail==detail and pos(q.year) and q.year<ending.year and q.id<ending.id end)
  return r
 end
 local function era(e,i)
  if not (e and exact(w,e,"technology") and e.detail==transitions[i]) then return end
  local t=s.technology
  local h=t and one(t.history,function(q)return q.year==e.year and q.era==i and q.name==eras[i+1] end)
  local m=h and V.society_milestone(w,e)
  return m and m.from==eras[i] and m.to==eras[i+1] and e or nil
 end
 local function discovery(e,field)
  local d=s.science and s.science.discoveries
  if e and exact(w,e,"science") and e.detail==known[field] and d and d[field]==e.year then return e end
 end
 local id=s.id
 local label=N.society(w,s)
 if not label or label=="" then return end
 label=label:gsub("^Общество: ","")
 local subject="Общество «"..label.."»"
 local function compose(title,ordered,paragraphs)
  local ids={}
  for i,q in ipairs(ordered)do
   if not q or q.society_id~=id or i>1 and (ordered[i-1].id>=q.id or ordered[i-1].year>=q.year) then return end
   ids[i]=q.id
  end
  return {title=title,ids=ids,paragraphs=paragraphs}
 end
 if ending.kind=="scientific_discovery" then
  local start=era(prior("era_transition",transitions[1]),1)
  if not(start and discovery(ending,"energy") and D.read(w,ending))then return end
  return compose("Больше энергии из потока",{start,ending},{
    ("%s вступило в эпоху механических сетей в %d году. Для новых работ уже требовалась энергия, которую следовало откуда-то получить. Материалы можно было вкладывать в мощности, а часть потребностей покрывать топливом из земли."):format(subject,start.year),
    ("Через %s в летописи появляется совсем другая запись — об эффективных энергосетях. Открытие меняло возможности общества: при равных мощностях и природных условиях из возобновляемого потока теперь можно было получать больше энергии."):format(years(ending.year-start.year)),
    "Такой прирост мог оставить в недрах часть топлива, которое иначе пришлось бы извлечь. Но само открытие — ещё не запись о сэкономленном топливе или о построенной сети. Для этого нужны были работающие мощности, материалы и спрос поселений."
  })
 elseif ending.detail==transitions[2] then
  local a=era(prior("era_transition",transitions[1]),1)
  local b=discovery(prior("scientific_discovery",known.energy),"energy")
  if not(a and b and a.year<b.year and era(ending,2))then return end
  return compose("Не одно открытие",{a,b,ending},{
    ("%s вышло из эпохи локальных практик в %d году. С этого времени производство опиралось и на механические сети. Однако возможность преобразовывать энергию сама по себе ещё не была новой планетарной эпохой."):format(subject,a.year),
    ("Следующая важная запись датирована %d годом: эффективные энергосети. Та же возобновляемая мощность теперь могла удовлетворить большую долю потребностей поселений. Открытие не означало, что в тот же год было проложено больше сетей."):format(b.year),
    ("Лишь через %s общество перешло к планетарной энергетике. Для перехода уже требовались одновременно исследования, распространение грамотности и развитая инфраструктура. Летопись разделяет дату открытия и дату новой эпохи: одной возможности получить энергию стало недостаточно."):format(years(ending.year-b.year))
  })
 elseif ending.detail==transitions[3] then
  local a=era(prior("era_transition",transitions[2]),2)
  local b=discovery(prior("scientific_discovery",known.information),"information")
  if not(a and b and era(ending,3))then return end
  -- Same annual posting may record both the energy era and information
  -- discovery. Avoid inventing an intra-year order; retain both source IDs.
  if b.year<a.year or b.year>=ending.year then return end
  if b.year==a.year then
   if b.id<=a.id then return end
   return {title="Знания, которые могут передаваться",ids={a.id,b.id,ending.id},paragraphs={
    ("%s достигло эпохи планетарной энергетики в %d году. Тем же годом датировано ещё одно достижение — системы обмена знаниями. Обе записи относятся к одному году; их точная последовательность не сохранилась."):format(subject,a.year),
    "Новая возможность относилась не к отдельному университету или мастеру. В масштабах общества уже накопленные знания могли ускорять дальнейшие исследования. Но открытие не давало ни новых запасов, ни гарантии, что знаний будет достаточно для следующей эпохи.",
    ("До глобальной координации прошло %s. К её началу должны были одновременно быть достигнуты условия по исследованиям, грамотности и доступу к энергии. Название эпохи относится к целому обществу; этим ещё не подтверждается наличие сети в каждом поселении."):format(years(ending.year-a.year))
   }}
  end
  return compose("От энергии к обмену знаниями",{a,b,ending},{
    ("%s перешло к планетарной энергетике в %d году. Для работ теперь были важны не только местные запасы: общество могло развивать инфраструктуру и накапливать результаты исследований."):format(subject,a.year),
    ("Через %s появилось открытие — системы обмена знаниями. Прежние результаты можно было использовать для более быстрого развития новых исследований. Но сами знания не были запасами и не могли заменить источники энергии."):format(years(b.year-a.year)),
    ("Затем понадобилось ещё %s, чтобы наступила эпоха глобальной координации. В её основе, помимо исследовательских достижений, уже лежали необходимые уровни грамотности и доступа к энергии. Это изменение масштаба всего общества, а не свидетельство работы сети в каждом его поселении."):format(years(ending.year-b.year))
  })
 end
end

-- A ledger of specific directed supplies can support a documentary
-- chapter even when the regular alliance portrait has no route narrative.
-- The two same-year events have no asserted order or invented signatories.
local function alliance(w,e)
 local p=R.observation(e)
 local h=w.chronicle.entries
 if not(p and p.rule_id=="diplomatic_alliance" and e.detail=="устойчивое сотрудничество"
     and one(h,function(q)return q.id==e.id or q.source=="politics" and q.kind=="alliance" and q.year==e.year and q.ref==e.ref end)==e
     and not require("scripts.chronicle_alliance").read(w,e,p))then return end
 local a,b=p.actors[1].id,p.actors[2].id
 local politics=w.civilization.politics
 local native=one(politics.events,function(q)return q.kind=="alliance" and q.year==e.year and q.a_id==a and q.b_id==b and q.detail==e.detail end)
 local actual=native and R.autonomous("politics",native)
 if not actual then return end
 for _,stage in ipairs{"before","after"}do for _,k in ipairs{"treaty","trust_years","attitude","tension","trade_volume"}do
  if p[stage][k]~=actual[stage][k]then return end
 end end
 if p.before.treaty~="trade" then return end
 local sides={}
 for i,id in ipairs{a,b}do
  local s=one(w.civilization.societies,function(q)return q.id==id end)
  if not(s and pos(s.origin_year) and s.origin_year<e.year)then return end
  sides[i]=N.society(w,s):gsub("^Общество: ","")
 end
 if sides[1]==sides[2] then return end
 local function pair(x,y)return x==a and y==b or x==b and y==a end
 local function amount(q)
  local c=q.costs and q.costs[1]
  return c and type(c.amount)=="number" and c.amount>0 and c.amount<math.huge and c.amount
 end
 local function valid(p)
  local x,y=p.actors[1],p.actors[2]
  local from=one(w.civilization.settlements,function(v)return v.id==x.id and v.region_id==x.region_id end)
  local to=one(w.civilization.settlements,function(v)return v.id==y.id and v.region_id==y.region_id end)
  return from and to and pair(from.civilization_id,to.civilization_id) and x.region_id~=y.region_id and amount(p)
 end
 local before,now={}
 for _,r in ipairs(politics.trade_routes)do
  if pair(r.a_civilization_id,r.b_civilization_id) and (r.year==e.year-1 or r.year==e.year) and not r.passage_id then
   for _,q in ipairs(R.trade_postings(r))do
    if q.resource=="food" and valid(q) then
     if r.year==e.year then if now then return end;now=q else before[#before+1]=q end
    end
   end
  end
 end
 if not now then return end
 local from,to=now.actors[1],now.actors[2]
 local prev=one(before,function(q)local x,y=q.actors[1],q.actors[2];return x.id==from.id and y.id==to.id
    and x.region_id==from.region_id and y.region_id==to.region_id end)
 if not prev then return end
 local function decimal(n)return (("%.3f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))end
 return {title="Второй груз, новый договор",ids={e.id},paragraphs={
  ("За год до союза между обществами «%s» и «%s» уже существовал путь поставок. В посёлке региона %d приняли пищу из %d-го. В реестре записано количество переданного запаса — %s. Это была состоявшаяся передача, а не обещание помощи."):format(sides[1],sides[2],to.region_id,from.region_id,decimal(amount(prev))),
  ("Через год в тех же местах снова состоялся обмен: из одного посёлка в другой передали ещё %s пищи. Той же датой отмечен переход от торговых отношений к союзу. Записи не устанавливают, предшествовала ли в этом году поставка заключению договора."):format(decimal(amount(now))),
  "Договор изменил отношения целых обществ. При сохранении мирных отношений поселения союзников могли обмениваться знаниями и без общей границы. Летопись не называет человека, которому следовало бы приписать заключение союза, и ещё не сообщает о следующей передаче."
 }}
end

function M.read(w,e)
 if not(M.kind(e) and w and w.meta and w.civilization and w.chronicle and pos(e.year)
      and e.year<=w.meta.year and type(e.society_id)=="string" and e.society_id~="")then return end
 if e.kind=="alliance" then return alliance(w,e) end
 local s=one(w.civilization.societies,function(q)return q.id==e.society_id end)
 if not(s and pos(s.origin_year) and s.origin_year<=e.year)then return end
 return chain(w,e,s)
end
return M
