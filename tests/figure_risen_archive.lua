-- Genuine cultural record before death, not a reconstruction dated to death.
local E,W,T=require "scripts.eon",require "scripts.world_slots",require "scripts.civilization_turn"
local R,P,S=require "scripts.figures_reader",require "hybrid.figure_portrait",require "scripts.figure_epoch_style"
local function yes() return true end
for _,c in ipairs{
    {3874973,1,2,"Шелун",1837343459,119,142,125},
    {1865790641,1,2,"Реиай",1454771154,117,126,127},
    {69651375,2,3,"Шелет",1755334490,159,132,168},
} do
    local seed,li,i,name,key,year,source,death=unpack(c)
    local w=assert(W.new_standard(seed,true,true))
    local function step()
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
        if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
    end
    local function view()
        local v=assert(R.select(w,li,i))
        assert(v.person.name==name and v.person.portrait.k==key)
        return v.line,v.person
    end
    while w.meta.year<year do step() end
    local l,p=view();local live,gear,arch=S.personal_look(w,l,p)
    assert(live.live and not arch and gear.source==source and P.civic_image(l,p,gear)=="citizen_filter_risen_net")
    while w.meta.year<death do step() end
    l,p=view();assert(p.status=="dead" and p.death_year==death and year<death)
    local stamp=E.Save.boundary_stamp(w)
    -- Same API used by the normal personal card and the focus in the tree.
    for _,tree in ipairs{false,true} do
        local archived,look,old=S.personal_look(w,l,p,nil,tree)
        assert(old and archived.id==source and archived.year==year and look.year==year
            and look.source==source and P.civic_image(l,p,look)=="citizen_filter_risen_net")
    end
    local Tree=require "scripts.figure_family_tree"
    local function draw(world,width)
        local v=assert(R.select(world,li,i));local pane=assert(Tree.view(v.line,i,world.meta.year))
        local labels,main={},0
        local ui={colors={},button=yes,box=function()return {} end,
            text=function(_,_,_,label)labels[label]=true end,
            portrait=function(line,person,_,_,diam,era,fit,shown_year)
                if diam>75 and not fit.tree_large then
                    assert(person==v.person and line==v.line and person.portrait.k==key)
                    assert(fit.citizen and era.year==year and era.source==source and shown_year==year)
                    assert(P.civic_image(line,person,era)=="citizen_filter_risen_net");main=main+1
                end
                return {}
            end}
        Tree.draw({world=world,nodes={},buttons={}},{width=width,height=540,margin=15},v,pane,ui)
        assert(main==1 and labels["Облик из архива"] and labels["Реконструкция · "..year.." г."])
    end
    draw(w,960);draw(w,1200)
    local prior_sys=sys;local data={}
    local function copy(t)
        if type(t)~="table" then return t end
        local out={};for k,v in pairs(t) do out[k]=copy(v) end;return out
    end
    sys={save=function(path,v)data[path]=copy(v);return true end,load=function(path)return copy(data[path] or {})end}
    assert(E.Save.save(w,"archived_net"));local restored=assert(E.Save.load("archived_net"));sys=prior_sys
    draw(restored,1200);assert(E.Save.boundary_stamp(restored)==stamp)
    local explicit,linked,old=S.personal_look(w,l,p,source)
    assert(not old and explicit.id==source and linked.year==year)
    local d=S.date(w,l,p);assert(d.year==death and not P.civic_image(l,p,S.resolve(w,l,p,d)))
    local function refuse(tab,k,bad)
        local orig=tab[k];tab[k]=bad
        local _,_,fallback=S.personal_look(w,l,p);assert(not fallback,k)
        tab[k]=orig
    end
    refuse(p.portrait,"k",key+1);refuse(l.portrait_base,"body",nil)
    refuse(p,"species_id","grazer");refuse(l,"untraced",year)
    refuse(p,"death_year",year);refuse(p,"adult_year",death)
    assert(stamp==E.Save.boundary_stamp(w))
    print("RISEN ARCHIVE",seed,p.id,name,year,source,death)
end
