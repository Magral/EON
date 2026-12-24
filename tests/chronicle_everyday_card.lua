local function dup(x)if type(x)~='table' then return x end local o={} for k,v in pairs(x)do o[k]=dup(v)end;return o end;local stash={};sys={get_save_file=function(a,b)return b end,load=function(k)return dup(stash[k])end,save=function(k,v)stash[k]=dup(v);return true end}
local E=require'scripts.eon';local T=require'scripts.civilization_turn';local W=require'scripts.world_slots';local M=require 'scripts.chronicle_everyday_issue'
local function save()return true end

local file=assert(io.open("main/eon.gui_script"));local gui_source=file:read("*a");file:close()
local renderer={};setmetatable(renderer,{__index=_G})
local textnodes,scenes,hits={},{},{}
renderer.vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
renderer.gui={set_pivot=function()end}
renderer.Observatory=require "scripts.observatory"
renderer.COLORS={};renderer.EON=E;renderer.Story={names={society=function()return 'Общество' end,display=function()return 'Вид' end}}
renderer.compact_species_name=function(x)return x end;renderer.integer=tostring
renderer.add_box=function()return {}end
renderer.add_button=function(self,x,y,w,h,label,action) hits[#hits+1]=action end
renderer.add_text=function(self,x,y,text,scale)textnodes[#textnodes+1]={text,x,y,scale};return {}end
renderer.draw_settlement_scene=function(self,r,t,s,x,y,w,h)scenes[#scenes+1]={y-h*.5,y+h*.5};return true end
local function component(name,following)
 local a=assert(gui_source:find("local function "..name.."(",1,true))
 local b=assert(gui_source:find(following,a+5,true))
 local fn=assert(loadstring(gui_source:sub(a,b-1).."\nreturn "..name))
 return setfenv(fn,renderer)()
end
local hero=component("draw_civilization_hero","local CIVILIZATION_EMPTY")
local close=component("draw_settlement_close","local function draw_technology_panel")
local covered={};local traces=0
local function chars(s)local k=0;for _ in s:gmatch("[^\128-\191]")do k=k+1 end;return k end
local function run(w,kind,t,width)
 textnodes,scenes,hits={},{},{}
 local margin=math.max(14,width*.018);local g={width=width,height=540,margin=margin,side_left=margin+width*.67+28}
 local subject,owner=E.Civilization.region(w,t.region_id);assert(subject==t and owner)
 local ui={world=w,settlement_region=t.region_id,view=kind=="town" and "settlement" or "civilization"}
 local region=w.planet.map.regions[t.region_id]
 if kind=="town" then close(ui,g) else hero(ui,g,region,t,owner) end
 local cw=kind=="town" and width-(margin+5)*2 or g.side_left-18-margin
 local cx=kind=="town" and width*.5 or (margin+g.side_left-18)*.5
 local card=M.card(w,kind,kind=="town" and t.id or owner.id,t.region_id,cw)
 assert(#scenes==1 and scenes[1][2]>scenes[1][1])
 local actual={};for _,n in ipairs(textnodes)do
  if n[1]:find("ЖИЗНЬ ПОСЕЛЕНИЯ",1,true) or n[1]:find("ЭНЕРГИЯ ОБЩЕСТВА",1,true) then actual[#actual+1]=n[1] end
 end
 local base=kind=="town" and 340 or 389
 assert(scenes[1][2]-scenes[1][1]==base-(card and card.h+2 or 0),"panorama reserved space without a card")
 if not card then assert(#actual==0);return "" end
 assert(#actual==1 and actual[1]==card.label and #card.rows>=1 and #card.rows<=2)
 local seen={};local high=-math.huge
 for _,str in ipairs(card.rows)do
  for _,n in ipairs(textnodes)do if n[1]==str then
   assert(not seen[str]);seen[str]=true;assert(chars(str)*12*1.3*n[4]<=cw-26 and n[2]==cx)
   assert(n[3]+7<scenes[1][1] and n[3]-7>(kind=="town" and 94 or 58));high=math.max(high,n[3])
  end end;assert(seen[str])
 end
 assert(high<scenes[1][1] and #card.rows+1<=3)
 if kind=="town" then
  assert(hits[1]=="settlement_back" and card.shape~="no_fuel")
  for _,field in ipairs({"history_visit","story_map"}) do
   ui[field]=field=="story_map" or 1;textnodes,scenes,hits={},{},{}
   close(ui,g);ui[field]=nil
   assert(hits[1]=="settlement_back" and #scenes==1 and scenes[1][2]-scenes[1][1]==base)
   for _,n in ipairs(textnodes)do assert(n[1]~=card.label,"current observation leaked into an archive visit") end
  end
 end
 local other=kind=="town" and owner.id or t.id;assert(not M.card(w,kind,other,t.region_id,cw))
 assert(not M.card(w,kind,card.proof,t.region_id,cw))
 return card.proof.."|"..card.label.."|"..table.concat(card.rows," "),card.shape
end
for _,seed in ipairs{1466206,1047290,15050}do
 local w=assert(W.new_standard(seed,true,true));local r=assert(T.start(w));local checked={};local expectations={}
 while w.meta.year<(seed==15050 and 405 or 244)do
  if r.phase=='seeking' then local nw,nr=T.advance_detached(w,save);w,r=assert(nw,nr),nr else
   local y=w.meta.year
   if not checked[y] then checked[y]=true
    -- Read current production stops, never force a simulation event, region, or rand state.
    local all=M.sample(w);local hs={}
    for _,q in ipairs(all)do
     local kind=q.family=="energy" and "society" or "town"
     local actual=q.town or q.actor
     for _,t in ipairs(w.civilization.settlements or {})do local owner=kind=="society" and t.civilization_id or t.id
      if owner==actual and t.population>0 then
       local p=M.card(w,kind,actual,t.region_id,600)
       if q.year<y then assert(not p or p.proof~=q.proof,"historical story presented as current") end
       if p and not hs[p.proof] and not expectations[p.shape] then
        expectations[p.shape]=true;hs[p.proof]=true
        local stamp=assert(E.Save.boundary_stamp(w));assert(E.Save.save(w,"ui"));local copy=assert(E.Save.load("ui"))
        for _,width in ipairs{960,1200}do
         local val,shape=run(w,kind,t,width);assert(val~="");local ct=E.Civilization.region(copy,t.region_id)
         assert(run(copy,kind,ct,width)==val and run(w,kind,t,width)==val)
         traces=traces+1;print("PANEL",seed,y,kind,width,shape,val)
        end
        local rows=M.sample(w);assert(E.Save.boundary_stamp(w)==stamp)
        covered[p.shape]=true
       end
      end
     end
    end
   end
   if r.phase=='choice' and r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
   elseif r.phase=='choice' and r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',save))
   else assert(r.phase=='quiet' or r.phase=='limit' or r.phase=='chapter')end;r=assert(T.start(w))
  end
 end
 print("WORLD",seed);io.flush()
end
assert(covered.learning_without_institution and covered.exhausted_stock and covered.no_fuel and covered.two_stores)
print("PASS",traces)
