-- Actual world/TurnUI, Chronicle list, selection and touch dispatch.
-- GUI drawing and sys disk transport are test doubles, not engine frames.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local UI=require "scripts.civilization_turn_ui"
local T=require "scripts.civilization_turn"
local N=require "scripts.ui_navigation"
local V=require "scripts.chronicle_view"
local F=require "scripts.figures_reader"
local P=require "scripts.prologue_pace"
local R=require "scripts.chronicle_prologue"
local Names=require "scripts.species_names"
local function copy(t) if type(t)~="table" then return t end;local o={};for k,v in pairs(t) do o[k]=copy(v) end;return o end
local f=assert(io.open("main/eon.gui_script"));local ui=f:read("*a");f:close()
local function span(a,b)local i=assert(ui:find(a,1,true));local j=b and assert(ui:find(b,i+#a,true));return ui:sub(i,j and j-1 or -1)end
local blank=function()return {}end
local none=function()return false end
local env=setmetatable({hash=function(x)return x end,HISTORY_PAGE_SIZE=4,EON=E,TurnUI=UI,Navigation=N,ChronicleView=V,FiguresReader=F,
  integer=tostring,vmath={vector4=blank},gui={set_pivot=blank,pick_node=function(n,x)return n==x end},COLORS={},
  current_chronicle_focus=function(s) return V.turn_focus(s.world,T.status(s.world)) end,
  add_box=blank,add_text=blank,history_wrap=blank,draw_society_milestone=blank,read_society_milestone=blank,
  history_landscape=function()end,history_site=function()end,draw_disaster_impact=blank,ChronicleArt={record=blank},
  Story={names=Names,action=none},sync_audio=blank,SETTINGS_ACTIONS={},HISTORY_REGION_FOCUS="CHRONICLE REGION",
  add_button=function(s,x,y,w,h,t,a) s.buttons[#s.buttons+1]={node=a,action=a,label=t,x=x,y=y,w=w};end,
  draw_history_event=function(s,g,e) s.drawn=e.id end}, {__index=_G})
local portraits={}
env.require=function(k)
  if k=="hybrid.figure_portrait" then
    return setmetatable({draw=function(line,person,x,y,diameter,epoch,fit,year)
      assert(line.people[1].id==person.id and year==line.origin_year and fit.w>0 and fit.h>0 and not epoch)
      portraits[#portraits+1]={line=line.id,person=person.id,year=year}
      return {} end},{__index=require(k)})
  end
  if k=="pixel.scene" then return {enabled=none,input=none,terrain_ground=none} end
  if k=="scripts.chronicle_situation_view" then return setmetatable({draw=blank},{__index=require(k)}) end
  return require(k) end
local source=span("local function draw_history(self, g)","local ARCHIVE_PORTRAIT_SIZE")..span("local function apply_action(self, action)","function final(self)")..span("function on_input(self, action_id, action)").."\nreturn draw_history,on_input"
local draw,tap=setfenv(assert(loadstring(source)),env)()
local function screen(s,width) portraits={};s.buttons={};s.nodes={};s.scene_dirty=false;s.drawn=nil;draw(s,{width=width,height=540,margin=18}) end
local function press(s,action)
 local button;for _,b in ipairs(s.buttons) do if b.action==action then button=b end end
 assert(button,action);assert(tap(s,"touch",{pressed=true,x=action,y=1}));assert(s.scene_dirty,action)
end
local function browse(w,width)
 local s={world=w,world_index=1,turn_clock=true,view="history",paused=true,history_filter="all"}
 local before=assert(E.Save.boundary_stamp(w))
 screen(s,width);press(s,"history_filter_prologue");screen(s,width)
 local found={};local entries,total=E.Chronicle.page(w,0,"prologue",4)
 local expected={}
 for _,e in ipairs(entries) do
  if e.source=="civilization" and e.kind=="founding" then
   local line,person=F.founding_portrait(w,e.id)
   if line then expected[#expected+1]={line=line.id,person=person.id,year=e.year} end
  end
 end
 assert(#portraits==#expected,"legend must not substitute a different person")
 for i,p in ipairs(portraits) do assert(p.line==expected[i].line and p.person==expected[i].person and p.year==expected[i].year) end
 for _,e in ipairs(entries) do
  assert(not found[e.id]);found[e.id]=true
  press(s,"history_event_"..e.id);screen(s,width);assert(s.drawn==e.id);s.history_event=nil;screen(s,width)
 end
 local e=P.founding_entry(w)
 if e and R.is_first(w,e) then
  -- Paint the real founding detail with production GUI layout and stub art;
  -- the direct back-to-prologue button must be live, not a string in a file.
  local _,paint,_,draw_event=require("tests.chronicle_literary_view_probe")(E,V,F,"deep",true)
  local host={world=w,world_index=1,turn_clock=true,view="history",paused=true,history_event=e.id,nodes={}}
  local portrait=require("hybrid.figure_portrait");local paint_portrait=portrait.draw;portrait.draw=blank
  local _,actions=paint(w,e,width,draw_event,host)
  portrait.draw=paint_portrait
  assert(actions:find("history_filter_prologue",1,true))
  host.buttons={}
  for a in actions:gmatch("[^|]+") do host.buttons[#host.buttons+1]={node=a,action=a} end
  press(host,"history_filter_prologue");screen(host,width);assert(host.history_filter=="prologue" and not host.history_event)
 end
 press(s,"history_filter_all");screen(s,width);assert(s.history_filter=="all" and not s.history_event)
 assert(before==E.Save.boundary_stamp(w) and #entries==total)
end
local function route(seed,read)
 local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k])end}
 local w=assert(Slots.new_standard(seed,true,true))
 local s={turn_clock=true,world=w,world_index=1,view="map",paused=true}
 local trace,records={},{}
 for _=1,40 do
    N.show(s,"map");UI.go(s,function(h)return Slots.save(1,h.world)end)
    local frames=0
    while s.turn_driving do assert(UI.tick(s));frames=frames+1;assert(frames<=130) end
    w=s.world;local r=assert(T.status(w));local stamp=assert(E.Save.boundary_stamp(w))
    trace[#trace+1]=table.concat({r.phase,r.choice_kind or "",r.choice_id or "",r.event_id or "",r.stop_tick,stamp},":")
    if w.creator.pending then
      assert(s.creator_modal and r.phase=="choice" and r.choice_kind=="creator")
      if read then
        local pending=w.creator.pending.id;local balance=w.creator.influence
        local a=R.read(w);assert(not UI.tick(s) and w.creator.pending.id==pending and w.creator.influence==balance and stamp==E.Save.boundary_stamp(w))
      end
      assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w);N.close_creator(s,w)
      if read and #trace<=2 then browse(w,960) end
    elseif r.phase=="chapter" and P.founding_entry(w) then
      assert(s.history_event==r.event_id)
      local e=P.founding_entry(w)
      if read then
        local a=R.read(w);assert(#a>=2 and #a<=4 and a[#a]==e);local prev=-1
        for _,p in ipairs(a) do assert(p.year>=prev and (p==e or p.year<e.year));prev=p.year;records[#records+1]=p.kind.."#"..p.id.."/"..p.year end
        for _,width in ipairs{960,1200}do browse(w,width) end
        local after=assert(Slots.load(1));assert(stamp==E.Save.boundary_stamp(after))
        local b=R.read(after);assert(#a==#b);for i=1,#a do assert(b[i].id==a[i].id) end
        local lost=copy(w);local rows=lost.chronicle.entries
        for i=#rows,1,-1 do if rows[i].id==e.id then table.remove(rows,i) end end
        assert(#R.read(lost)==0)
        local unknown=copy(w);unknown.civilization.societies={};unknown.civilization.sequence=0;unknown.civilization.legacy_population=5
        assert(#R.read(unknown)==0)
      end
      return table.concat(trace,";"),records,w.meta.year,#trace
    elseif r.phase~="quiet" then error("unexpected "..r.phase) end
 end
 error("no ordinary founding")
end
if arg and arg[1]=="smoke" then
 local w=assert(Slots.new_standard(1466206,true,true));local rng=E.RNG.for_biosphere(w)
 for i=1,380 do E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
 end
 browse(w,960);print("DIRECT GUI SMOKE PASS",#R.read(w));return
end
if arg and arg[1]=="audit" then
 -- Additional measured natural starts. Uses the same turn adapter; no second
 -- comparative run for these seeds. Do not equate transport here with a phone.
 for _,seed in ipairs{1780393,3874973,69651375} do
    local b,ids,year,stops=route(seed,true);print("ADDITIONAL START",seed,year,stops,table.concat(ids,","),b);io.flush()
 end
 return
end
local chosen=tonumber(arg and arg[1])
for _,seed in ipairs(chosen and {chosen} or {1466206,1047290,1865790641}) do
 local a=route(seed,false);local b,ids,year,stops=route(seed,true);assert(a==b,"different stops/state/choices")
 print("PROLOGUE PASS",seed,year,stops,table.concat(ids,","),b);io.flush()
end
