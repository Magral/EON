-- Real ordinary turn stops. A cultural outfit is not a personal fishing deed.
local E,W,T=require "scripts.eon",require "scripts.world_slots",require "scripts.civilization_turn"
local P,G,R,S=require "hybrid.figure_portrait",require "scripts.figure_epoch_gallery",require "scripts.figures_reader",require "scripts.figure_epoch_style"
local function copy(t)
    if type(t)~="table" then return t end
    local out={};for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local function yes() return true end
for _,c in ipairs{
    {3874973,10,119,"25b33ba1",1,2,"Шелун",1837343459,108,142},
    {1865790641,9,117,"7d068370",1,2,"Реиай",1454771154,104,126},
    {69651375,13,159,"2b72b041",2,3,"Шелет",1755334490,147,132},
} do
    local seed,turns,year,stamp,li,pi,name,key,early,id=unpack(c)
    local w=assert(W.new_standard(seed,true,true))
    for _=1,turns do
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
        if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
    end
    assert(w.meta.year==year and E.Save.boundary_stamp(w)==stamp)
    local function confirm(z)
        local v=assert(R.select(z,li,pi))
        local l,p=v.line,v.person
        local s={world=z,world_index=1}
        local rows=G.rows(s,v)
        assert(p.name==name and p.portrait.k==key and P.reconstructed_body(l,p)=="filter_a_risen")
        assert(#rows==2 and rows[1].kin_id and not rows[1].event_id and rows[1].year==early)
        assert(rows[2].event_id==id and rows[2].year==year and rows[2].outfit.style=="Управляемые фильтрационные угодья")
        assert(P.civic_image(l,p,rows[1].outfit)=="citizen_filter_risen_tools")
        assert(P.civic_image(l,p,rows[2].outfit)=="citizen_filter_risen_net")
        assert(G.action(s,v,"figure_epoch_gallery_open") and G.active(s,v)==rows and G.action(s,v,"figure_epoch_gallery_back"))
        assert(E.Save.boundary_stamp(z)==stamp)
        return l,p,rows[2].outfit,rows[1].kin_id
    end
    local l,p,e,kin=confirm(w)
    local data,original={},sys
    -- Exercise the game serializer/loader through a table-copy backend, no native I/O claim.
    sys={save=function(path,v) data[path]=copy(v);return true end,load=function(path)return copy(data[path] or {})end}
    assert(E.Save.save(w,"filter-net"));confirm(assert(E.Save.load("filter-net")));sys=original
    local function refuse(owner,field,bad)
        local old=owner[field];owner[field]=bad;assert(not P.civic_image(l,p,e),field);owner[field]=old
    end
    refuse(p,"adult_year",year);refuse(p,"death_year",year);refuse(p.portrait,"k",key+1)
    refuse(e,"style","Сезонные маршруты выпаса");refuse(e,"material","metal_available")
    refuse(l.portrait_base,"body","filter_b_swimming");refuse(l.portrait_base,"body",nil)
    local entries=w.chronicle.entries
    for _,x in ipairs(entries) do
        if x.id==id then entries[#entries+1]=copy(x); break end
    end
    assert(not S.resolve(w,l,p,{year=year,id=id}))
    entries[#entries]=nil
    assert(E.Save.boundary_stamp(w)==stamp)
    print("RISEN NET",seed,turns,stamp,p.id,name,key,"registry",kin,early,"society",id,year)
end
