local E=require "scripts.eon"
local Tree=require "scripts.figure_family_tree"
local Kin=require "scripts.figure_kin_story"
local w=E.WorldGen.generate(3874973)
local rng=E.RNG.for_biosphere(w)
while w.meta.year<138 do
    E.Biosphere.season_step(w,rng)
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe")) end
end
local l=w.civilization.figures.lines[1]
local _,parent=Kin.links(l,w.meta.year)
local reachable={[1]=true}
local function tree(i)
    local m=assert(Tree.view(l,i,w.meta.year));assert(m.by_index[i] and m.root==(parent(i) or i))
    local pos={}
    for _,n in ipairs(m.nodes) do
        assert(n.x>0 and n.x<1 and n.depth<=2)
        local k=n.depth..":"..n.x;assert(not pos[k]);pos[k]=true
        reachable[n.index]=true
    end
    for _,edge in ipairs(m.edges) do
        assert(parent(edge[2])==edge[1] and m.by_index[edge[1]].depth==m.by_index[edge[2]].depth-1)
    end
    return m
end
local first=tree(1);assert(#first.nodes>=4 and #first.edges==#first.nodes-1)
for i=1,#l.people do assert(reachable[i]);tree(i) end
local state={line=l,focus=1}
local year=w.meta.year
local before=assert(E.Save.boundary_stamp(w))
local initial=assert(Tree.page(state,year))
local graph=state.graph
assert(Tree.page(state,year)==initial and not initial.previous and not initial.parent)
local child
for _,edge in ipairs(initial.edges) do if edge[1]==1 then child=edge[2];break end end
assert(child and Tree.choose(state,year,child))
local close=assert(Tree.page(state,year))
assert(state.graph==graph and close.parent==1 and close.previous==1 and not Tree.choose(state,year,99999))
local view={nodes={},buttons={}}
local colors={selected="selected",accent="accent",muted="muted",text="text",border="border",panel="panel"}
local actual,highlight={},0
Tree.draw(view,{width=1200,height=540,margin=30},{line=l},close,{
    colors=colors,
    text=function(_,x,y,s) actual[s]={x=x,y=y} end,
    box=function(_,x,y,ww,hh,ink)
        if ink=="selected" and (ww==4 or hh==4) then highlight=highlight+1 end
        return {}
    end,
    button=function(_,x,y,w,h,caption,action) actual[action]=caption end,
})
local function record_name(p)
    return p.name.."  ·  первая запись: "..p.first_seen.." г."
end
local known,focus=actual["ПОДТВЕРЖДЁННЫЙ РОДИТЕЛЬ"],actual["ВЫБРАННЫЙ ПЕРСОНАЖ"]
local left,right=actual[record_name(l.people[1])],actual[record_name(l.people[child])]
assert(highlight>=2 and known and focus and left and right and known.x<focus.x and actual["→"])
assert(left.x==known.x and right.x==focus.x and left.y<known.y and right.y<focus.y)
assert(actual["Золотые линии: родитель и дети выбранного. Под именем — год первой записи."])
-- At the root, both direct children are gold even though there is no
-- incoming edge. Their children stay muted; layout and action IDs are fixed.
local rendered={nodes={},buttons={}}
local marks,root_labels={},{}
Tree.draw(rendered,{width=960,height=540,margin=18},{line=l},first,{
    colors=colors,
    text=function(_,x,y,s) root_labels[s]=true end,
    box=function(_,x,y,ww,hh,ink)
        if (ink=="selected" and ww==4) or (ink=="muted" and ww==2) then
            marks[#marks+1]={x=x,y=y,ink=ink}
        end
        return {}
    end,
    button=function() end,
})
local node_y0=540-78-102
local step=92
local function child_end(n,ink)
    local x=18+924*n.x
    local mid=node_y0-step*(n.depth-.5)
    local b=node_y0-step*n.depth+32
    for _,m in ipairs(marks) do
        if math.abs(m.x-x)<.00001 and math.abs(m.y-(mid+b)*.5)<.00001 and m.ink==ink then return true end
    end
end
for _,edge in ipairs(first.edges) do
    assert(child_end(first.by_index[edge[2]],edge[1]==first.selected and "selected" or "muted"))
end
assert(#rendered.buttons==#first.nodes)
assert(root_labels["ВЫБРАННЫЙ ПЕРСОНАЖ  ·  РОДИТЕЛЬ НЕ ПОДТВЕРЖДЁН"]
    and root_labels[record_name(l.people[1])] and not root_labels["ПОДТВЕРЖДЁННЫЙ РОДИТЕЛЬ"] and not root_labels["→"])

assert(actual.figure_tree_previous=="НАЗАД ПО ПРОСМОТРУ" and actual.figure_tree_back=="К РОДУ")
assert(Tree.previous(state,year) and Tree.page(state,year).selected==1 and not Tree.previous(state,year))
-- A browsing shortcut may jump across several true links, not a new
-- immediate edge. Keep its reversible origin separate from the parent.
local live=Tree.page(state,year).shortcuts.live
if live then
    assert(Tree.choose(state,year,live))
    local p=Tree.page(state,year)
    assert(p.parent==parent(live) and p.previous==1)
    assert(Tree.previous(state,year))
end
assert(E.Save.boundary_stamp(w)==before)
local p=l.people[2];p.relation="apprentice"
assert(not tree(1).by_index[2] and tree(2).root==2)
print("EON FAMILY TREE PASS",#l.people,#first.nodes,#first.edges,"all members reachable; uncertain edges absent")
