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
local p=l.people[2];p.relation="apprentice"
assert(not tree(1).by_index[2] and tree(2).root==2)
print("EON FAMILY TREE PASS",#l.people,#first.nodes,#first.edges,"all members reachable; uncertain edges absent")
