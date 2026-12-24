-- Real year-182 archive reached by the same 24 Turn stops as the native
-- archive of Shelun. GUI draw commands under LuaJIT, not a game screenshot.
local E=require "scripts.eon"
local W,T=require "scripts.world_slots",require "scripts.civilization_turn"
local F,R=require "scripts.figures_reader",require "scripts.figure_register"
local w=assert(W.new_standard(3874973,true,true))
for _=1,24 do
 local r=assert(T.start(w))
 while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r) end
 if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
 elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
 else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet",r.phase) end
end
assert(w.meta.year==182 and E.Save.boundary_stamp(w)=="6a8da41c")
local v=assert(F.select(w,1,2))
assert(v.person.name=="Шелун" and v.line.people[1].name=="Ориель")
local function fact(line,p,year)return table.concat(F.life_labels({line=line,person=p},year,true),"   ·   ")end
local expected=fact(v.line,v.line.people[1],182)
assert(expected=="Первая запись: 88   ·   Смерть: 119",expected)
assert(fact(v.line,v.person,182)=="Рождение: 93   ·   Смерть: 125")
assert(table.concat(F.life_labels(v,182),"|")=="Рождение: 93|Зрелость: 103|Смерть: 125")
local p={first_seen=30,birth_year=30,status="untraced",end_reason="sample_capacity",sample_last_confirmed=48,sample_end_year=49}
assert(fact({},p,182)=="Рождение: 30   ·   Учёт прерван: 49")
assert(fact({untraced=45},{first_seen=30,status="untraced"},182)=="Первая запись: 30   ·   След потерян: 45")
assert(fact({},{first_seen=30,status="dead",death_year=300},182)=="Первая запись: 30")
assert(fact({},{first_seen=300,status="dead",death_year=320},182)=="")
local c={text='text',selected='selected',panel_alt='active',muted='muted'}
gui={PIVOT_W=1,set_pivot=function(n,p)n.pivot=p end};vmath={vector4=function()return 'transparent' end}
local function glyph(s)local n=0 for _ in s:gmatch('[^\128-\191]')do n=n+1 end return n end
local function run(width,compact,linked)
 local span=math.min(1100,width-2*math.max(14,.018*width))
 local col=span*.43;local x=(width-span)/2+span*.235
 local top=462
 local stats={texts={},hits={},boxes={},buttons={}}
 local ui={colors=c,text=function(s,x,y,t,f,c)local n={x=x,y=y,t=t,f=f,c=c};table.insert(s.texts,n);return n end,
 box=function(s,x,y,w,h,c)local n={x=x,y=y,w=w,h=h,c=c};table.insert(s.boxes,n);return n end}
 local first,last=linked and 2 or 1,linked and 2 or 5
 R.draw(stats,v.line,2,first,last,182,x,top,col,compact,linked,ui)
 assert(#stats.buttons==(linked and 0 or last-first+1))
 for j=first,last do
  local ord=j-first
  local cy=top-83-ord*(compact and 35 or 49)
  local a,b=stats.texts[ord*2+1],stats.texts[ord*2+2]
  assert(a.t==v.line.people[j].name and a.c==(j==2 and "selected" or "text") and b.t==fact(v.line,v.line.people[j],182))
  assert(a.pivot==1 and b.pivot==1 and b.y<cy and a.y>cy)
  -- Mono font advance 10.84375px at 18px; rendered using 1.3x GUI scale.
  assert(b.x+glyph(b.t)*10.84375*b.f*1.3<x+col/2-5)
  assert(a.y-b.y>=14 and (ord==0 or stats.texts[ord*2].y-a.y>=20))
  if not linked then local hit=stats.buttons[ord+1];assert(hit.action=="figure_member_"..j and hit.node.x==x and hit.node.y==cy and hit.node.w==col and hit.node.h==(compact and 32 or 42))end
 end
 local active=0
 for _,b in ipairs(stats.boxes)do if b.c=="active"then active=active+1;assert(b.y==top-83-(2-first)*(compact and 35 or 49))end end
 assert(active==1)
 if os.getenv("EON_REGISTER_COMMANDS")and not linked and not compact then
  for _,b in ipairs(stats.boxes)do if b.c~='transparent'then print("BOX",width,b.x,b.y,b.w,b.h,b.c)end end
  for _,a in ipairs(stats.texts)do print("TEXT",width,a.x,a.y,a.f,a.c,a.t)end
 end
end
for _,width in ipairs{960,1200}do for _,compact in ipairs{false,true}do for _,linked in ipairs{false,true}do run(width,compact,linked)end end end
assert(E.Save.boundary_stamp(w)=="6a8da41c")
print("EON FIGURE REGISTER PASS",expected,"Шелун: 93/125",#v.line.people,"members; 960/1200, normal/compact/linked, hits and save unchanged")
