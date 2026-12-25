-- Three observable generations. Selecting a child moves the window; selecting
-- the topmost parent moves it back. Unrelated or absent parents have no edge.
local Kin=require "scripts.figure_kin_story"
local M={}
function M.index(line,year)
    if type(line)~="table" or type(line.people)~="table" then return end
    local known,parent_of=Kin.links(line,year)
    local children,parents={},{}
    for i=1,#line.people do
        local parent=parent_of(i)
        if parent then
            parents[i]=parent
            local row=children[parent] or {};children[parent]=row;row[#row+1]=i
        end
    end
    return {line=line,year=year,size=#line.people,known=known,parents=parents,children=children}
end
function M.view(line,selected,year,graph)
    graph=graph or M.index(line,year)
    if not graph or graph.line~=line or graph.year~=year or not graph.known(selected) then return end
    local selected_parent=graph.parents[selected]
    local root=selected_parent or selected
    local children=graph.children
    local nodes,edges,leaves={},{},0
    local function layout(i,depth)
        local descendants=depth<2 and children[i] or nil
        local x
        if descendants and #descendants>0 then
            local left,right
            for _,j in ipairs(descendants) do
                local at=layout(j,depth+1)
                left=left or at;right=at
                edges[#edges+1]={i,j}
            end
            x=(left+right)*.5
        else
            leaves=leaves+1;x=leaves-.5
        end
        local person=line.people[i]
        -- The parent was validated by Kin; a first observation alone is
        -- never a birth, even for the oldest named resident of a house.
        local birth=graph.parents[i] and person.birth_year==person.first_seen and person.birth_year or nil
        nodes[#nodes+1]={index=i,person=person,depth=depth,x=x,birth=birth}
        return x
    end
    layout(root,0)
    local by_index={}
    for _,n in ipairs(nodes) do n.x=n.x/leaves;by_index[n.index]=n end
    return {nodes=nodes,edges=edges,by_index=by_index,selected=selected,leaves=leaves,root=root,
        parent=selected_parent}
end

-- Cache the validated links and each displayed focus until a different
-- observation replaces the open tree. The map has no per-frame genealogy pass.
function M.page(state,year)
    local line=state.line
    if not line then return end
    local graph=state.graph
    if not graph or graph.line~=line or graph.year~=year or graph.size~=#line.people then
        graph=M.index(line,year)
        state.graph,state.window,state.history=graph,nil,{}
    end
    if state.window and state.window.selected==state.focus then return state.window end
    local p=M.view(line,state.focus,year,graph)
    if p then
        p.shortcuts=require("scripts.figures_reader").navigation(line,state.focus,year)
        p.previous=state.history[#state.history]
    end
    state.window=p
    return p
end
function M.choose(state,year,index)
    local p=M.page(state,year)
    if not p or not index or state.focus==index or not (p.by_index[index]
        or index==p.shortcuts.first or index==p.shortcuts.live) then return false end
    local history=state.history
    if #history==32 then table.remove(history,1) end
    history[#history+1]=state.focus
    state.focus,state.window=index,nil
    return true
end
function M.previous(state,year)
    local p=M.page(state,year)
    if not p or not p.previous or not state.graph.known(p.previous) then return false end
    state.focus,state.window=table.remove(state.history),nil
    return true
end

function M.draw(self,g,v,view,ui)
    local C=ui.colors
    local span=math.min(1080,g.width-2*g.margin)
    local cx=g.width*.5
    local top=g.height-78
    ui.text(self,cx,top,"ДЕРЕВО РОДА «"..v.line.name.."»",.77,C.selected)
    local w=self.world
    local current=v.line.people[view.selected]
    local legend=#view.nodes==1 and "Других подтверждённых связей пока нет"
        or "Золотые линии: родитель и дети выбранного. Под именем — год первой записи."
    local names=require "scripts.species_names"
    local species=w and current.lineage_id==v.line.id and current.species_id==v.line.species_id
        and names.find(w,v.line.species_id)
    local species_label=species and names.display(w.meta.seed,species)
    if species_label and species_label~="" then
        ui.text(self,cx,top-29,"ВИД РОДА  ·  "..species_label,.51,C.accent)
    end
    local parent=view.parent and v.line.people[view.parent]
    -- Names can repeat across confirmed generations. Put each person's
    -- first recorded year in the relationship strip, not a birth claim.
    local stamp_y=top-52
    local stamp_w=math.min(330,(span-48)*.5)
    local function identity(x,person,caption,tone)
        ui.box(self,x,stamp_y,stamp_w,29,C.border)
        ui.box(self,x,stamp_y,stamp_w-2,27,C.panel_alt)
        ui.text(self,x,stamp_y+6,caption,.37,tone)
        ui.text(self,x,stamp_y-6,person.name.."  ·  первая запись: "..person.first_seen.." г.",.49,C.text)
    end
    if parent then
        local shift=(stamp_w+28)*.5
        identity(cx-shift,parent,"ПОДТВЕРЖДЁННЫЙ РОДИТЕЛЬ",C.accent)
        ui.text(self,cx,stamp_y,"→",.70,C.selected)
        identity(cx+shift,current,"ВЫБРАННЫЙ ПЕРСОНАЖ",C.selected)
    else
        identity(cx,current,"ВЫБРАННЫЙ ПЕРСОНАЖ  ·  РОДИТЕЛЬ НЕ ПОДТВЕРЖДЁН",C.muted)
    end
    local shortcuts=view.shortcuts or {}
    if shortcuts.first then
        ui.button(self,cx-span*.36,top,152,26,"ПЕРВАЯ ЗАПИСЬ","figure_focus_first",false)
    end
    if shortcuts.live then
        ui.button(self,cx+span*.36,top,152,26,"ЖИВОЙ ПОТОМОК","figure_focus_live",false)
    end
    -- The focus portrait uses this person's saved anatomy and era, not the
    -- current world's best technology or a generic image of its wildlife.
    local rail=w and ui.portrait and span>=810 and math.min(200,span*.20,span-view.leaves*145) or 0
    if rail<158 then rail=0 end
    -- A node is a member of this house, not an atlas thumbnail.  Use the
    -- same as-of-person record as the detail plate (death clips the date).
    -- Cache only the small visible window; never store art state in a save.
    local function likeness(person,index)
        if not (w and w.meta and person and person.lineage_id==v.line.id
            and person.species_id==v.line.species_id and v.line.people[index]==person) then return end
        local looks=view.node_looks
        if not looks or looks.world~=w or looks.year~=w.meta.year then
            looks={world=w,year=w.meta.year};view.node_looks=looks
        end
        if ui.local_look then
            if not looks[index] then looks[index]=ui.local_look(person,index) or {eligible=false} end
            return looks[index]
        end
        if not looks[index] then
            local style=require "scripts.figure_epoch_style"
            local art=require "hybrid.figure_portrait"
            local when,era,archived=style.personal_look(w,v.line,person,nil,true)
            -- These cultural plates depict working equipment; a young member
            -- can retain their recorded face without an adult outfitting.
            local body=art.reconstructed_body(v.line,person)
            local civic=art.civic_frame(v.line,person,era)
            looks[index]={era=era,body=body,civic=civic,eligible=body or civic,archived=archived,year=when and when.year}
        end
        return looks[index]
    end
    local stamp=rail>0 and likeness(current,view.selected)
    if rail>0 then view.focus_look=stamp end
    if rail>0 and not (stamp and stamp.eligible) then rail=0 end
    local graph_span,graph_cx=span-rail,cx+rail*.5
    local max_depth=0
    for _,node in ipairs(view.nodes) do max_depth=math.max(max_depth,node.depth) end
    -- Preserve every node and edge; use otherwise empty page height for
    -- sparse natural windows. Dense trees keep their existing navigation.
    local roomy=w and ui.portrait and span>=810 and view.leaves<=4 and max_depth>0
        and graph_span/view.leaves-12>=145
    if roomy then legend="Золотые линии: родитель и дети выбранного. Рожд. — рождение; запись — первая фиксация. Облики — реконструкции." end
    if species_label and species_label~="" then ui.text(self,cx,104,legend,roomy and .44 or .48,C.muted)
    else ui.text(self,cx,top-29,legend,roomy and .44 or .48,C.accent) end
    local function recorded_age(n)
        local p=n.person
        if not n.birth then return end
        local end_year=p.death_year or p.status=="resident" and w.meta.year
        if type(end_year)=="number" and end_year>=n.birth then return end_year-n.birth end
    end
    local function born_label(n)
        local p=n.person
        if not n.birth then return "Запись "..p.first_seen.." г." end
        local age=recorded_age(n)
        return "Рожд. "..n.birth..(age and (" · "..age.." л.") or " г.")
    end
    local function fit_text(value,width,scale)
        local n=0 for _ in value:gmatch("[^\128-\191]") do n=n+1 end
        return math.min(scale,(width-2)/math.max(1,n*10.84375*1.3))
    end
    if rail>0 then
        local x=cx-span*.5+rail*(ui.local_look and .50 or .46)
        local y=top-184
        local rh=roomy and 232 or 166
        ui.box(self,x,y,rail-12,rh,C.border)
        ui.box(self,x,y,rail-15,rh-3,C.panel)
        local portrait,recipe=ui.portrait(v.line,current,x,y+(roomy and 13 or 6),rail-31,stamp.era,{w=rail-23,h=roomy and (stamp.body and 141 or 123) or (stamp.body and 99 or 86),
            citizen=stamp.civic,frond_focus=stamp.body=="plant_mobile_frond" or stamp.body=="fern_branch_walker",nornik_focus=stamp.body=="burrow_upright" and "face"},stamp.year)
        if portrait then self.nodes[#self.nodes+1]=portrait end
        ui.text(self,x,y+(roomy and 95 or 62),current.name,roomy and fit_text(current.name,rail-25,.70) or .62,C.selected)
        ui.text(self,x,y-(roomy and 75 or stamp.body and 49 or 46),portrait and (recipe and recipe.young and "Молодой облик" or stamp.archived and "Облик из архива" or stamp.civic and "Облик эпохи" or "Облик поселенца")
            or "Облик не установлен",.45,C.muted)
        if portrait and stamp.civic then
            ui.text(self,x,y-(roomy and 90 or 63),"Реконструкция · "..stamp.era.year.." г.",.40,C.accent)
        elseif portrait and stamp.body then
            ui.text(self,x,y-(roomy and 90 or 64),"Реконструкция",.40,C.accent)
        end
        if roomy then
            local record=born_label(view.by_index[view.selected])
            ui.text(self,x,y-104,record,fit_text(record,rail-24,.45),C.text)
        end
    end
    local nodew=math.min(roomy and (max_depth==1 and 232 or 218) or 194,graph_span/view.leaves-12)
    local nodeh=roomy and (max_depth==1 and 112 or 78) or 64
    local y0=roomy and top-70-nodeh*.5 or top-102
    local spacing=roomy and (max_depth==1 and 148 or 94) or math.min(92,math.max(65,(y0-120)/2))
    local function point(n)
        return graph_cx-graph_span*.5+graph_span*n.x,y0-spacing*n.depth
    end
    -- Orthogonal connectors on their own layer, behind every nameplate.
    local nearby={}
    local function connector(link,ink,size)
        local ax,ay=point(view.by_index[link[1]])
        local bx,by=point(view.by_index[link[2]])
        local a,b=ay-nodeh/2,by+nodeh/2
        local mid=(a+b)*.5
        ui.box(self,ax,(a+mid)*.5,size,a-mid,ink)
        if math.abs(bx-ax)>1 then ui.box(self,(ax+bx)*.5,mid,math.abs(bx-ax),size,ink) end
        ui.box(self,bx,(mid+b)*.5,size,mid-b,ink)
    end
    -- Draw secondary branches first, so an immediate relative stays clear
    -- when the two connectors share a short trunk. Highlight only real edges.
    for _,link in ipairs(view.edges) do
        if link[1]==view.selected or link[2]==view.selected then nearby[#nearby+1]=link
        else connector(link,C.muted,2) end
    end
    for _,link in ipairs(nearby) do connector(link,C.selected,4) end
    for _,n in ipairs(view.nodes) do
        local p=n.person;local x,y=point(n);local on=n.index==view.selected
        ui.box(self,x,y,nodew,nodeh,on and C.selected or C.border)
        local hit=ui.box(self,x,y,nodew-3,nodeh-3,C.panel)
        local state=p.death_year and ("ум. "..p.death_year)
            or p.status=="untraced" and "след потерян" or "в поселении"
        local label=p.first_seen.." г. · "..state
        -- Never dress a descendant in the active person's era.  An empty
        -- nameplate is preferable to a miniature prehistoric atlas body.
        local base=v.line.portrait_base
        local cheap=type(base)=="table" and (not base.parts or #base.parts*#view.nodes<=120)
        local look=ui.portrait and nodew>=130 and cheap and likeness(p,n.index)
        local tx=x
        local pictured=false
        if look and look.eligible then
            local size=roomy and math.min(max_depth==1 and 94 or 68,math.floor(nodew*.43),nodeh-10)
                or math.min(56,math.floor(nodew*.32))
            local px=x-nodew*.5+4+size*.5
            local before_stamp=#self.nodes
            ui.box(self,px,y,size+2,size+2,on and C.selected or C.border)
            ui.box(self,px,y,size,size,C.panel_alt)
            local confirmed=look.body=="filter_a_risen" or look.body=="filter_branch_upright"
            local swimming=look.body=="filter_b_swimming" or confirmed and (roomy or not look.civic) and type(p.adult_year)=="number"
                and p.adult_year<=(look.year or w.meta.year) and (not p.death_year or p.death_year>p.adult_year)
            local grazing=look.body=="grazer_upright" or look.body=="grazer_hump"
            -- An identity stamp, not a second outfit. The selected figure's
            -- side plate and paired epochs still show its supported gear.
            local portrait=ui.portrait(v.line,p,px,y,size,look.era,{w=size-2,h=size-2,
                citizen=not swimming and not grazing and look.civic,swimmer_thumb=swimming,grazer_thumb=grazing,tree_large=roomy or nil,
                frond_focus=look.body=="plant_mobile_frond" or look.body=="fern_branch_walker",nornik_focus=look.body=="burrow_upright" and "face"},look.year)
            if portrait then self.nodes[#self.nodes+1]=portrait;pictured=true
            elseif roomy then
                for i=#self.nodes,before_stamp+1,-1 do gui.delete_node(self.nodes[i]);self.nodes[i]=nil end
            end
            if not roomy or pictured then tx=x+size*.5+1 end
        end
        if roomy then
            local avail=tx==x and nodew-10 or math.max(1,nodew-2*(tx-x)-12)
            local age=recorded_age(n)
            local split=pictured and age and (max_depth==2 or avail<120)
            local name_y=split and 22 or max_depth==1 and 24 or 16
            local status_y=split and -24 or pictured and (max_depth==1 and -25 or -20) or -15
            ui.text(self,tx,y+name_y,p.name,fit_text(p.name,avail,max_depth==1 and .75 or .66),on and C.selected or C.text)
            if split then
                local rec="Рожд. "..n.birth.." г."
                ui.text(self,tx,y+4,rec,fit_text(rec,avail,.46),C.text)
                local age_label=age.." л."
                ui.text(self,tx,y-10,age_label,fit_text(age_label,avail,.44),C.text)
            else
                local rec=born_label(n)
                ui.text(self,tx,y-1,rec,fit_text(rec,avail,max_depth==1 and .50 or .46),C.text)
            end
            if not p.death_year and p.status=="resident" and type(p.adult_year)=="number" and p.adult_year>w.meta.year then state="до взросления" end
            ui.text(self,tx,y+status_y,state,fit_text(state,avail,.45),C.muted)
            if not pictured then ui.text(self,tx,y-28,"Облик не установлен",fit_text("Облик не установлен",avail,.36),C.muted) end
        else
        ui.text(self,tx,y+13,p.name,.64,on and C.selected or C.text)
        if look and not look.eligible then
            ui.text(self,tx,y-3,label,.44,C.text)
            ui.text(self,tx,y-19,"Облик не установлен",.40,C.muted)
        elseif tx~=x then
            -- One narrow column remains beside a portrait on a phone.
            ui.text(self,tx,y-4,p.first_seen.." г.",.46,C.text)
            ui.text(self,tx,y-19,state,.43,C.muted)
        else
            ui.text(self,tx,y-13,label,.44,C.muted)
        end
        end
        self.buttons[#self.buttons+1]={node=hit,action="figure_tree_node_"..n.index}
    end
    local button=math.min(245,(span-26)/3)
    local shift=view.previous and button+13 or span*.22
    ui.button(self,cx-shift,59,button,34,"К РОДУ","figure_tree_back",false)
    if view.previous then
        ui.button(self,cx,59,button,34,"НАЗАД ПО ПРОСМОТРУ","figure_tree_previous",false)
    end
    ui.button(self,cx+shift,59,button,34,"ИСТОРИЯ · "..current.name,"figure_tree_story",true)
end
return M
