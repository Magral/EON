-- Three observable generations. Selecting a child moves the window; selecting
-- the topmost parent moves it back. Unrelated or absent parents have no edge.
local Kin=require "scripts.figure_kin_story"
local M={}
function M.view(line,selected,year)
    if type(line)~="table" or type(line.people)~="table" then return end
    local known,parent_of=Kin.links(line,year)
    local current=known(selected)
    if not current then return end
    local root=parent_of(selected) or selected
    local children={}
    for i=1,#line.people do
        local parent=parent_of(i)
        if parent then
            local row=children[parent] or {};children[parent]=row;row[#row+1]=i
        end
    end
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
        nodes[#nodes+1]={index=i,person=line.people[i],depth=depth,x=x}
        return x
    end
    layout(root,0)
    local by_index={}
    for _,n in ipairs(nodes) do n.x=n.x/leaves;by_index[n.index]=n end
    return {nodes=nodes,edges=edges,by_index=by_index,selected=selected,leaves=leaves,root=root}
end
function M.draw(self,g,v,view,ui)
    local C=ui.colors
    local span=math.min(1080,g.width-2*g.margin)
    local cx=g.width*.5
    local top=g.height-78
    ui.text(self,cx,top,"ДЕРЕВО РОДА «"..v.line.name.."»",.77,C.selected)
    ui.text(self,cx,top-29,#view.nodes==1 and "Других подтверждённых связей пока нет"
        or "Линия связывает родителя и ребёнка. Под именем указан год первой записи.",.48,C.accent)
    local nodew=math.min(194,span/view.leaves-12)
    local nodeh=58
    local y0=top-102
    local spacing=math.min(92,math.max(65,(y0-120)/2))
    local function point(n)
        return cx-span*.5+span*n.x,y0-spacing*n.depth
    end
    -- Orthogonal connectors on their own layer, behind every nameplate.
    for _,link in ipairs(view.edges) do
        local ax,ay=point(view.by_index[link[1]])
        local bx,by=point(view.by_index[link[2]])
        local a,b=ay-nodeh/2,by+nodeh/2
        local mid=(a+b)*.5
        ui.box(self,ax,(a+mid)*.5,2,a-mid,C.accent)
        if math.abs(bx-ax)>1 then ui.box(self,(ax+bx)*.5,mid,math.abs(bx-ax),2,C.accent) end
        ui.box(self,bx,(mid+b)*.5,2,mid-b,C.accent)
    end
    for _,n in ipairs(view.nodes) do
        local p=n.person;local x,y=point(n);local on=n.index==view.selected
        ui.box(self,x,y,nodew,nodeh,on and C.selected or C.border)
        local hit=ui.box(self,x,y,nodew-3,nodeh-3,C.panel)
        local state=p.death_year and ("ум. "..p.death_year)
            or p.status=="untraced" and "след потерян" or "в поселении"
        local label=p.first_seen.." г. · "..state
        -- Keep this view bounded even when a family has many layered bodies.
        -- Never substitute a generic "face" for a missing individual record.
        local base=v.line.portrait_base
        local cheap=type(base)=="table" and (not base.parts or #base.parts*#view.nodes<=120)
        local portrait=ui.portrait and nodew>=130 and cheap and ui.portrait(v.line,p,x-nodew*.5+25,y,34)
        if portrait then self.nodes[#self.nodes+1]=portrait end
        local tx=x+(portrait and 17 or 0)
        ui.text(self,tx,y+9,p.name,.64,on and C.selected or C.text)
        ui.text(self,tx,y-13,label,.42,C.muted)
        self.buttons[#self.buttons+1]={node=hit,action="figure_tree_node_"..n.index}
    end
    ui.button(self,cx-span*.22,59,math.min(217,span*.42),34,"НАЗАД","figure_tree_back",false)
    ui.button(self,cx+span*.22,59,math.min(268,span*.50),34,"ИСТОРИЯ · "..v.line.people[view.selected].name,"figure_tree_story",true)
end
return M
