-- Defold GUI primitives and unrelated paint/particle jobs are stubs. The dispatch,
-- dirty-frame update, render and archive-event functions themselves come from production.
return function(w,e,width,view,archive,expected)
 local f=assert(io.open("main/eon.gui_script"));local ui=f:read("*a");f:close()
 local function span(a,b)local i=assert(ui:find(a,1,true));local j=b and assert(ui:find(b,i+#a,true));return ui:sub(i,j and j-1 or -1)end
 local function noop()end
 local function no()return false end
 local c=0;local state;local btn="chronicle_house_arc"
 local host={world=w,world_index=1,history_event=e.id,nodes={},view='history',paused=true,turn_clock=true,refresh_accumulator=0,scene_dirty=true}
 local env=setmetatable({hash=function(x)return x end,socket={gettime=noop},COLORS={},gui={get_width=function()return width end,get_height=function()return 540 end,set_pivot=noop,pick_node=function(node,x,y)return node==x and y==1 end},
 get_geometry=function()return {width=width,height=540,margin=18}end,clear_scene=function(s)s.buttons={}end,
 clear_planet_controls=noop,release_hidden_illustrations=noop,add_box=noop,add_text=noop,draw_header=noop,clear_particles=noop,draw_creator_decision_modal=noop,
 TurnUI={tick=no,inline_decline=no,status_text=function()return "ход"end},Story={tick_art=noop},update_migration_particles=noop,advance_biome_refresh=noop,advance_clouds=noop,advance_forest_detail=noop,window={WINDOW_EVENT_FOCUS_LOST=7},
 draw_history=function(s)
 c=c+1;state="closed";if s.history_event~=e.id or s.creator_modal or s.figure_line then return end
 local ink,buttons=view(w,e,width,archive,s)
 for _,x in ipairs(ink)do if x.text==expected then state="open" end end
 for a in buttons:gmatch("[^|]+")do s.buttons[#s.buttons+1]={node=a,action=a}end
 end},{__index=_G})
 env.require=function(k)if k=="pixel.scene"then return {input=no,tick=noop} end;return require(k)end
 local src=span("local function render(self)","local function save_world(self)")..span("local function apply_action(self, action)","function init(self)")..span("function update(self, dt)").."\nreturn on_input,update"
 local tap,update=setfenv(assert(loadstring(src)),env)()
 local function input()return tap(host,"touch",{pressed=true,x=btn,y=1})end
 local function frame()update(host,1/60)end
 local function opens()local n=c;assert(state=="closed" and input() and host.scene_dirty and c==n);frame();assert(state=="open" and c==n+1 and not host.scene_dirty);end
 frame();opens();assert(input() and host.scene_dirty and state=="open");frame();assert(state=="closed");opens()
 local real_window=_G.window;_G.window=env.window;require("scripts.chronicle_house_arc").window_event(host,7);_G.window=real_window;assert(not host.house_arc_read and host.scene_dirty);frame();assert(state=="closed")
 for _,key in ipairs{"chapter","slot","world","modal","genealogy"}do
  opens();local old=host.world
  if key=="chapter"then host.history_event=e.id-1 elseif key=="slot"then host.world_index=2 elseif key=="world"then host.world={meta=w.meta,creator=w.creator} elseif key=="modal"then host.creator_modal=true else host.figure_line=1 end
  -- Same button against a stale frame cannot change old or new chapter.
  assert(input() and not host.scene_dirty);host.scene_dirty=true
  if key=="world"then host.history_event=e.id-1 end
  frame();assert(not host.house_arc_read and state~="open",key)
  host.history_event=e.id;host.world_index=1;host.world=old;host.creator_modal=nil;host.figure_line=nil;host.scene_dirty=true;frame();assert(state=="closed",key.." reopened")
 end
 assert(ui:find('window.set_listener(require("scripts.chronicle_house_arc").window_event)',1,true))
 print("PASS INPUT/UPDATE/RENDER",w.meta.seed,e.id,width,c)
end
