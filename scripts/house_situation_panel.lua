-- No background search, mutation, extra tab or hidden confirmation.
local Board=require "scripts.house_situation_board"
local M={}
function M.allowed(p)
 return p.quote and p.flow=="project" and not(p.result or p.duty_mode or p.house_return or p.paid_return or p.contract_origin or p.alliance_origin or p.knowledge_origin or p.house_choices)
end
local reasons={one_family="Одно общество может вести только одно такое дело одновременно.",
 last_slot="Осталось одно общее место для проекта.",echo="Эха сейчас хватит на одно из этих дел, но не на оба.",
 separate="Оба доступны сейчас. После выбора второе поручение проверится заново."}
function M.draw(s,p,g,u,scene,text,num)
 local v=p.house_compare;if not v then return false end
 local c=u.colors;local pair=v.pairs[v.i];local x,top,bottom,w=scene(s,g,u,pair and 288 or 145)
 u.text(s,x,top-23,"ДВА РОДА  /  "..(pair and (v.i.." ИЗ "..#v.pairs) or "СРАВНЕНИЕ"),.55,c.selected)
 if pair then
  for i,r in ipairs{pair.a,pair.b}do local y=top-64-(i-1)*77;local q=r.q
   text(s,u,x,y,w-52,r.title.." · "..r.person.name.." (доступно взрослых: "..r.n..")",.55,c.text)
   text(s,u,x,y-22,w-52,q.title.." · регион "..q.region..(q.destination and " → "..q.destination or ""),.50,c.accent)
   text(s,u,x,y-42,w-52,num(q.cost).." Эхо сейчас · "..(q.family=="workshop_retool" and "до " or "")..num(q.materials).." мат. при работе",.46,c.muted)
  end
  text(s,u,x,top-209,w-42,reasons[pair.why],.48,c.selected)
  if #v.pairs>1 then u.button(s,x,top-235,150,25,"ЕЩЁ ВАРИАНТ","projects_pair_next",false)end
  u.button(s,x+92,bottom+24,173,29,"КО ВТОРОМУ","projects_pair_go",true)
 else text(s,u,x,top-61,w-48,"Сейчас нет второго рода с исполнимым поручением.",.50,c.text)end
 u.button(s,x-(pair and 92 or 0),bottom+24,160,29,"К ПЕРВОМУ","projects_pair_back",false)
 return true
end
function M.action(s,p,a,T,P,focus)
 local v=p.house_compare
 if not v then
  if a~="projects_pair_open" then return false end
  if M.allowed(p) then p.house_compare={pairs=Board.find(s.world,T,P,p.quote),i=1} end
  return true
 end
 if a=="projects_pair_next" and #v.pairs>0 then v.i=v.i%#v.pairs+1
 elseif a=="projects_pair_go" and type(focus)=="function" then
  local original=v.pairs[v.i];local matches=Board.find(s.world,T,P,p.quote)
  local live;for _,r in ipairs(matches)do if Board.same(original,r)then live=r;break end end
  if live then local q=live.b.q
   s.selected_region,p.region=q.region,q.region;p.quote,p.flow=q,"project"
   s.projects_preview,p.duty_cache,p.error,p.house_compare=nil,nil,nil,nil
   focus(s,q.region)
  else p.house_compare={pairs=matches,i=1} end
 elseif a=="projects_pair_back" or a=="projects_list" or a=="projects_close" then p.house_compare=nil end
 -- Other inputs including hidden confirm cannot commission or advance time.
 return true
end
return M
