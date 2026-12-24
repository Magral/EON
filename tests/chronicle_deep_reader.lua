local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view';local F=require'scripts.figures_reader'
local function copy(t)if type(t)~="table"then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k])end}
local function years(seed,n)
 local w=assert(W.new_standard(seed,true,true));assert(w.civilization.figure_mortality_carry_version==1)
 while w.meta.year<n do local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)end end
 return w
end

local M=require"scripts.chronicle_deep_reader"
local _,view,_,draw=require("tests.chronicle_literary_view_probe")(E,V,F,"deep")
local function flat(r)local t={};for _,x in ipairs(r)do t[#t+1]=x.text end;return table.concat(t,"|")end
local function wired(w,e,width,d)
 local f=assert(io.open("main/eon.gui_script"));local ui=f:read("*a");f:close()
 local function between(a,b)local i=assert(ui:find(a,1,true));local j=b and assert(ui:find(b,i+#a,true));return ui:sub(i,j and j-1 or -1)end
 local function noop()end;local function no()return false end
 local h={world=w,history_event=e.id,world_index=1,view="history",paused=true,turn_clock=true,refresh_accumulator=0,nodes={},scene_dirty=true}
 local env=setmetatable({hash=function(x)return x end,socket={gettime=noop},TurnUI={tick=no},Story={tick_art=noop},update_migration_particles=noop,advance_biome_refresh=noop,advance_clouds=noop,advance_forest_detail=noop,gui={pick_node=function(n,x,y)return n==x and y==1 end}}, {__index=_G})
 local c,screen=0,""
 env.render=function(s)
  M.frame(s);local ink,buttons=view(w,e,width,draw,s);screen=flat(ink);s.scene_dirty=false;s.buttons={}
  for k in buttons:gmatch("[^|]+")do s.buttons[#s.buttons+1]={node=k,action=k} end;c=c+1
 end
 env.require=function(k)if k=="pixel.scene"then return {input=no,tick=noop} end;return require(k)end
 local source=between("local function apply_action(self, action)","function final(self)")..between("function update(self, dt)").."\nreturn on_input,update"
 local tap,update=setfenv(assert(loadstring(source)),env)()
 gui.pick_node=function(n,x,y)return n==h.deep_hit and type(x)=="number" and x==400 end
 local function press(a)return tap(h,"touch",{pressed=true,x=a,y=1})end
 update(h,.01);local short=screen;assert(press("deep_chapter_toggle") and h.scene_dirty and c==1);update(h,.01);assert(screen:find(d.paragraphs[1],1,true) and not h.scene_dirty)
 if h.deep_offer.pages>1 then
  assert(tap(h,"touch",{pressed=true,x=400,y=220}));assert(tap(h,"touch",{released=true,x=400,y=300}) and h.scene_dirty);update(h,.01);assert(h.deep_chapter.page==2 and screen:find(d.paragraphs[3],1,true))
 end
 assert(press("deep_chapter_toggle") and h.scene_dirty);update(h,.01);assert(screen==short)
 print("CONTROL PATH",w.meta.seed,e.id,width,c)
end
local seen={}
local paint_gui,paint_res=gui,resource
local function verify(seed,year,id,w,family)
 local saved_sys=sys;gui,resource=paint_gui,paint_res
 local slots={};sys={get_save_file=function(_,n)return n end,save=function(k,v)slots[k]=copy(v);return true end,load=function(k)return copy(slots[k])end}
 w=w or years(seed,year);local e=assert(V.links(w,id));local old=assert(E.Save.boundary_stamp(w));local d=assert(M.read(w,e),"unsupported "..id)
 local text=table.concat(d.paragraphs,"\n");assert(#d.paragraphs==3 and not seen[text]);seen[text]=true
 local count=0;for _ in text:gmatch("%S+")do count=count+1 end;assert(count>=75 and count<=160,count)
 print("EPISODE",seed,e.id,e.year,d.title,count,table.concat(d.ids,","),d.trade_year or "-",text)
 for _,width in ipairs{960,1200}do
  wired(w,e,width,d);local h={world=w,world_index=1,history_event=e.id,view="history",nodes={}}
  M.frame(h);local ink,buttons=view(w,e,width,draw,h);local ordinary=flat(ink)
  assert(buttons:find("deep_chapter_toggle",1,true) and not ordinary:find(d.paragraphs[1],1,true))
  assert(M.action(h,"deep_chapter_toggle") and h.scene_dirty)
  local paragraphs={};local n
  repeat
   h.scene_dirty=false;M.frame(h)
   local page,controls=view(w,e,width,draw,h);n=h.deep_offer.pages
   assert(controls:find("history_list",1,true) and controls:find("deep_chapter_toggle",1,true),"lost footer")
   local last
   for _,p in ipairs(page)do
    for i,expected in ipairs(d.paragraphs)do if expected==p.text then
     assert(not paragraphs[i]);paragraphs[i]=true;local sz=p.scale*1.3
     local height=resource.get_text_metrics("default",p.text,{width=p.w/sz,line_break=true,leading=1}).height*sz
     assert(p.y-height>150 and (not last or last>=p.y+5) and p.x>=0 and p.x+p.w<=width,"bounds");last=p.y-height
    end end
   end
   if h.deep_chapter.page<n then
    assert(controls:find("deep_chapter_next",1,true))
    if h.deep_chapter.page==1 then gui.pick_node=function(node,x,y)return node==h.deep_hit and x==400 end
     assert(not M.swipe(h,{pressed=true,x=1,y=500}));assert(M.swipe(h,{pressed=true,x=400,y=220}));assert(M.swipe(h,{released=true,x=400,y=290}) and h.scene_dirty)
    else assert(M.action(h,"deep_chapter_next"))end
   else break end
  until false
  assert(#paragraphs==3 and not M.action(h,"deep_chapter_next"))
  if n>1 then assert(M.action(h,"deep_chapter_prev"));M.frame(h);view(w,e,width,draw,h)end
  assert(M.action(h,"deep_chapter_toggle"));M.frame(h);local again,b2=view(w,e,width,draw,h);assert(flat(again)==ordinary and b2==buttons)
  assert(M.action(h,"deep_chapter_toggle"));local win=_G.window;_G.window={WINDOW_EVENT_FOCUS_LOST=7};require("scripts.chronicle_house_arc").window_event(h,7);_G.window=win;assert(h.deep_chapter==nil and h.deep_offer==nil and h.scene_dirty);M.frame(h);view(w,e,width,draw,h)
  h.world_index=2;assert(not M.action(h,"deep_chapter_toggle"));h.world_index=1;h.figure_line=1;assert(not M.action(h,"deep_chapter_toggle"))
  print("SIZE",id,width,n,"screens",h.world.meta.year,old)
 end
 local function bad(label,mut)local x=copy(w);local q=V.links(x,e.id);mut(x,q);assert(not M.read(x,q),"accepted "..label)end
 bad("future",function(x,q)x.meta.year=q.year-1 end)
 bad("duplicate",function(x,q)x.chronicle.entries[#x.chronicle.entries+1]=copy(q)end)
 bad("native identity",function(x,q)q.society_id="civilization_unrecorded"end)
 if family then
  bad("missing predecessor",function(x,q)local i=d.ids[#d.ids-1];for k=#x.chronicle.entries,1,-1 do if x.chronicle.entries[k].id==i then table.remove(x.chronicle.entries,k);break end end end)
  bad("wrong terminal evidence",function(x,q)if q.data then q.data.actor="elsewhere" else q.situation=nil end end)
 elseif e.kind=="revival"then
  bad("no heritage",function(x,q)q.predecessor_id=nil end)
  bad("lost old site",function(x,q)local f=V.links(x,d.ids[1]);f.society_origin=nil end)
 elseif e.kind=="era_transition"then
  bad("missing place",function(x,q)V.links(x,d.ids[1]).society_origin=nil end)
  bad("no urbanism",function(x,q)V.links(x,d.ids[3]).detail="urban?" end)
 else
  bad("unmeasured stock",function(x,q)for _,r in ipairs(x.civilization.politics.trade_routes)do r.postings=nil end end)
  bad("other counterparty",function(x,q)local war=V.links(x,d.ids[1]);war.ref=war.ref.."?"end)
 end
 assert(old==E.Save.boundary_stamp(w));assert(W.save(1,w));local x=assert(W.load(1));assert(x~=w and old==E.Save.boundary_stamp(x))
 local replay=M.read(x,V.links(x,e.id));assert(replay and table.concat(replay.paragraphs,"\n")==text)
 print("SOURCE/SAVE PASS",seed,id);sys=saved_sys
end
if ...=="shared_episode_probe" then return verify end
local routes={{"era",87867631,268,204},{"revival",1780393,254,292},{"peace",69651375,584,643}}
local want=arg and arg[1];local count=0
for _,row in ipairs(routes)do if not want or want=="all" or want==row[1]then verify(row[2],row[3],row[4]);count=count+1 end end
assert(count>0,"unknown deep-reader route")
