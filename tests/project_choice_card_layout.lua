-- Targeted UI capacity regression; caller supplies the real completed exchange.
-- The four-field host is an explicitly controlled stress variant, not observed history.
local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local Panel=require "scripts.strategic_project_panel"
local Choice=require "scripts.project_choice_card"
local View=require "scripts.passage_project_view"
local function copy(t)
    if type(t)~="table" then return t end
    local out={};for k,v in pairs(t) do out[k]=copy(v) end;return out
end
return function(world,region,partner)
    local previous_gui,previous_vmath=gui,vmath
    gui={set_size=function()end,set_line_break=function()end}
    vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
    local function no_save() error("read-only choice navigation attempted a save") end
    local before=assert(E.Save.boundary_stamp(world))
    local stress=copy(world)
    local _,host=E.Civilization.region(stress,partner)
    local _,guest=E.Civilization.region(stress,region)
    for _,field in ipairs{"energy","engineering","biology","information"} do
        host.science.discoveries[field]=stress.meta.year-1;guest.science.discoveries[field]=nil
    end
    local function verify(source,width,n)
        local stamp=assert(E.Save.boundary_stamp(source))
        local card=assert(Choice.read(source,region,T.strategic_journal(source),T.passage_journal(source),
            View.entries(source,region),T.running_projects(source,region)))
        assert(#card.nexts==n)
        local s={world=source,world_index=1,selected_region=region,turn_clock=true,view="map",layer="biome",buttons={}}
        local texts,buttons
        local function draw()
            texts,buttons={},{};s.buttons={}
            Panel.draw(s,{width=width,height=540,margin=17,side_left=654,side_width=280},{
                colors={},box=function()return {}end,
                text=function(_,x,y,v,scale)local t={x=x,y=y,value=v,scale=scale};texts[#texts+1]=t;return t end,
                button=function(_,x,y,ww,hh,v,key)local b={x=x,y=y,w=ww,h=hh,v=v};buttons[key]=b;return b end})
        end
        local function open()
            draw();assert(buttons.projects_open or s.projects_sheet)
            if not s.projects_sheet then Panel.action(s,"projects_open",no_save);draw() end
            assert(buttons.projects_choice_card);Panel.action(s,"projects_choice_card",no_save);draw()
        end
        local function clean()
            local back=assert(buttons.projects_list)
            local top=back.y+back.h*.5
            for key,button in pairs(buttons) do
                if key:match("^projects_choice_next_%d+$") then
                    assert(button.y-button.h*.5>top+12)
                end
            end
            for _,label in ipairs(texts) do assert(label.y>top+12,"content reaches footer") end
        end
        local function turn_page()
            assert(buttons.projects_choice_page)
            Panel.action(s,"projects_choice_page",no_save);draw();clean()
        end
        open();clean()
        if n>3 then
            assert(buttons.projects_choice_page.v=="ВАРИАНТЫ · 1/2" and not buttons.projects_choice_next_5)
            Panel.action(s,"projects_choice_next_5",no_save)
            assert(s.projects_sheet.choice_card_open and not s.projects_sheet.quote)
            turn_page()
            assert(buttons.projects_choice_page.v=="ВАРИАНТЫ · 2/2" and not buttons.projects_choice_next_1)
            turn_page();assert(buttons.projects_choice_page.v=="ВАРИАНТЫ · 1/2")
        else assert(not buttons.projects_choice_page) end
        for i=1,n do
            if not buttons["projects_choice_next_"..i] then turn_page() end
            assert(buttons["projects_choice_next_"..i])
            Panel.action(s,"projects_choice_next_"..i,no_save)
            local q=assert(s.projects_sheet.quote)
            assert(q.key==card.nexts[i].key and q.stamp==card.nexts[i].stamp)
            Panel.action(s,"projects_list",no_save);draw();assert(not s.projects_sheet.quote and buttons.projects_choice_card)
            Panel.action(s,"projects_choice_card",no_save);draw();clean()
        end
        assert(E.Save.boundary_stamp(source)==stamp)
        if n>3 then
            -- Explicit simulated view refresh; neither reading nor page state advances time.
            turn_page()
            s.world=copy(source);s.projects_sheet.world=s.world;s.world.meta.year=s.world.meta.year+1
            local refresh_stamp=E.Save.boundary_stamp(s.world)
            draw();assert(buttons.projects_choice_page.v=="ВАРИАНТЫ · 1/2" and E.Save.boundary_stamp(s.world)==refresh_stamp)
            turn_page()
            s.selected_region=partner;draw();assert(not s.projects_sheet and not buttons.projects_choice_page)
        end
        print("CHOICE CARD FOOTER",width,n,"all keys reachable, footer clear, read-only")
    end
    for _,width in ipairs{960,1200} do verify(world,width,2);verify(stress,width,5) end
    assert(E.Save.boundary_stamp(world)==before)
    gui,vmath=previous_gui,previous_vmath
end
