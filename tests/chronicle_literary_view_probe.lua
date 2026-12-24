return function(E,V,F,branch,paint)
local source=assert(io.open("main/eon.gui_script"));local ui=source:read("*a");source:close()
local start=assert(ui:find("    -- Retain documentary project prose/links.",1,true))
local finish=assert(ui:find("    if exchange then",start,true))
local select_for_view=assert(loadstring([[return function(self,event,project,practice,description,exchange,exchange_kind,visible_cause,visible_effect,tw)
]]..ui:sub(start,finish-1)..[[return description,exchange,exchange_kind end]]))()
gui={get_font_resource=function()return "default" end}
local function glyphs(s)local n=0 for _ in s:gmatch("[^\128-\191]")do n=n+1 end;return n end
resource={get_text_metrics=function(_,s,opt)
 local col,lines=0,1;local cap=math.floor(opt.width/10.85)
 for word in s:gmatch("%S+") do local n=glyphs(word)
  if n>cap then return {height=1e6} end
  if col>0 and col+1+n>cap then lines=lines+1;col=0 end;col=col+(col==0 and 0 or 1)+n
 end
 return {height=lines*22}
end}
-- Call the production archive event renderer twice with the same pure rendering stubs.
-- Before/after is the exact old reader body and its actions, not just V.detail.
local ink={};local actions={};local drawenv=setmetatable({},{__index=_G})
local marks={}
local blank=function()return {}end
local function mark(s)marks[#marks+1]=s end
-- Required even in prose-only probes: equipment now calls the real Art and
-- Portrait modules, which use global Defold primitives (not drawenv's stubs).
-- Track the identity transform for Portrait's screen-space fit calculation.
local function v(a,b,c,d)return {x=a or 0,y=b or 0,z=c or 0,w=d or 0} end
_G.vmath={vector3=v,vector4=v}
_G.gui.new_box_node=function(pos,size)return {pos=pos,size=size} end
_G.gui.get_screen_position=function(node)return node.pos end
_G.gui.get_size=function(node)return node.size end
_G.gui.delete_node=blank
_G.gui.set_position=function(node,pos)node.pos=pos end
_G.gui.set_size=function(node,size)node.size=size end
for _,k in ipairs{"set_texture","set_scale","set_color","set_pivot","set","set_material",
 "set_size_mode","set_parent","set_clipping_mode","set_clipping_visible","move_below",
 "set_inherit_alpha","set_rotation"}do
 _G.gui[k]=blank
end
_G.gui.play_flipbook=function(_,s)if paint then mark("sprite:"..s) end end
drawenv.gui={get_font_resource=gui.get_font_resource,set_pivot=blank}
drawenv.COLORS=setmetatable({},{__index=function()return 1 end});drawenv.ChronicleView=V
drawenv.vmath={vector3=blank,vector4=blank}
drawenv.TurnUI=require "scripts.civilization_turn_ui";drawenv.EON=E;drawenv.FiguresReader=F
drawenv.DeliveryMap=require "scripts.chronicle_delivery_map"
drawenv.K2History=require "scripts.k2_history_view"
drawenv.Prologue=require "scripts.prologue_pace"
drawenv.history_site=function(s,e)return drawenv.K2History.visit(s.world,e) or drawenv.K2History.tidal_visit(s.world,e) or V.microshield_site(s.world,e) end
drawenv.ChronicleArt={record=blank,habitat=blank};drawenv.add_box=blank;drawenv.history_landscape=blank
drawenv.compact_species_name=function(t)return t end;drawenv.add_text=function(_,_,_,t)if paint then mark("label:"..t)end;return {} end
drawenv.add_button=function(_,x,y,w,h,t,action)actions[#actions+1]=action;return {} end
drawenv.history_wrap=function(_,x,y,w,text,scale)
 ink[#ink+1]={text=text,x=x,y=y,w=w,scale=scale};return {} end
drawenv.read_society_milestone=function(w,e)
 local fn=require("scripts.civilization_turn").observation
 return V.society_milestone(w,e,e.kind=="era_transition" and fn and fn(w,e.id) or nil)
end
drawenv.draw_society_milestone=blank;drawenv.draw_disaster_impact=blank
drawenv.require=function(k)
 if (branch=="choices" or branch=="house_arc" or branch=="deep") and k=="scripts.chronicle_founders_work" then
  return setmetatable({draw=function(self,x,y,w,h,story,u)
   u.button(self,x,y,0,0,"","history_event_"..story.founding.id,false);return true end},{__index=require(k)})
 end
 if k=="scripts.chronicle_evidence_art" then
  if not paint then return {draw=function()return false end} end
  local m=require(k)
  return setmetatable({draw=function(s,e,x,y,w,h,u)
    u.portrait=function(l,p,_,_,_,_,_,year)
      mark("origin-portrait:"..l.id..":"..p.id..":"..year);return {}
    end
    return m.draw(s,e,x,y,w,h,u)
  end},{__index=m})
 end
 if (branch=="local_voice" or branch=="deep") and k=="scripts.chronicle_situation_view" then return setmetatable({draw=blank},{__index=require(k)}) end
 if k=="pixel.scene" then return {enabled=function()return true end} end
 if not paint and (k=="scripts.chronicle_inheritance" or k=="scripts.chronicle_passage_sites") then return setmetatable({draw=blank},{__index=require(k)}) end
 return require(k)
end
if paint then
 local art=require("scripts.chronicle_art")
 drawenv.ChronicleArt=setmetatable({record=function(s,e,...)mark("generic:"..e.id);return art.record(s,e,...)end},{__index=art})
end
local function make_draw(src)
 local a=assert(src:find('local function draw_history_event(',1,true))
 local b=assert(src:find('local function story_residents(',a,true))
 return setfenv(assert(loadstring(src:sub(a,b-1).."\nreturn draw_history_event")),drawenv)()
end
local a=branch=="civic" and assert(ui:find("    -- Civic past:",1,true)) or start
local b=branch=="civic" and start or finish
if branch=="equipment" then
 a=assert(ui:find('    elseif event.kind=="technology" and require("scripts.chronicle_equipment_art").draw(',1,true))
 b=assert(ui:find('    elseif grouped then',a,true))
end
if branch=="art" then a=assert(ui:find('    elseif (event.kind=="government" or event.kind=="scientific_discovery" or event.kind=="revival")',1,true));b=assert(ui:find('    elseif chapter_inheritance and require(',a,true))end
if branch=="choices" then a=assert(ui:find("    -- Separate a paid result",1,true));b=assert(ui:find("    -- Civic past:",a,true))end
if branch=="local_voice"then a=assert(ui:find("        -- Improve bare archive captions",1,true));b=assert(ui:find("        history_wrap(self,tx,society_phase",a,true))end
if branch=="deep"then
 drawenv.gui.set_size=blank
 drawenv.read_society_milestone=function(w,e)return V.society_milestone(w,e)end
 drawenv.draw_society_milestone=blank
end
local beforeDraw,afterDraw=make_draw(ui:sub(1,a-1)..ui:sub(b)),make_draw(ui)
local function archive_view(w,e,width,fn,provided)
 ink={};actions={};marks={};local g={width=width,height=540,margin=math.max(14,.018*width)}
 local _,c,f=V.links(w,e.id)
 fn(provided or {world=w,world_index=1,history_event=e.id,nodes={},view='history'},g,e,c,f,'',nil)
 return ink,table.concat(actions,'|'),table.concat(marks,'|')
end
return select_for_view,archive_view,beforeDraw,afterDraw
end
