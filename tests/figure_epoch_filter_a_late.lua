-- Two unrelated standard campaigns: living native filter_a settlers, not an
-- injected gallery pair. Both dates have the same material/kit but different
-- eligible equipment. Mature apparatus never creates a personal deed.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local Reader=require "scripts.figures_reader"
local S=require "scripts.figure_epoch_style"
local P=require "hybrid.figure_portrait"
local c=require "scripts.civic_technology_rules"
local function step(w,year)
    while w.meta.year<year do
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
end
local function read(w,idx,person)
    local v=assert(Reader.select(w,idx,person))
    local stamp=E.Save.boundary_stamp(w)
    local p,l=v.person,v.line
    local when=S.date(w,l,p)
    local era=assert(S.resolve(w,l,p,when))
    assert(l.portrait_base.f=="filter_a" and P.describe(l,p).file=="filter_a_risen")
    assert(stamp==E.Save.boundary_stamp(w))
    return l,p,era,v
end
local function change(t,k,x)
    local o={};for key,val in pairs(t) do o[key]=val end;o[k]=x;return o
end
for _,args in ipairs({
    {3874973,176,1,17,873500867,178,227,142},
    {69651375,219,2,31,1230831388,160,195,132}
}) do
    local seed,year,li,pi,key,metal,city,wet=unpack(args)
    local w=assert(W.new_standard(seed,true,true));step(w,year)
    local l,p,prior,v=read(w,li,pi)
    local id,parent=p.id,p.parent_id;local pigment=P.describe(l,p)
    assert(v.parent and p.status=="resident" and p.adult_year<=year and p.portrait.k==key)
    assert(prior.year==year and prior.style==c.list[3].name and prior.kit==3 and prior.source==metal and prior.material_source==metal)
    assert(P.civic_frame(l,p,prior))
    step(w,year+1)
    local l2,p2,now=read(w,li,pi)
    assert(p2.status=="resident" and p2.id==id and p2.parent_id==parent and p2.portrait.k==key)
    local current=P.describe(l2,p2);assert(pigment.flip==current.flip and pigment.pose==current.pose and pigment.ink==current.ink)
    assert(now.style==c.list[4].name and now.kit==prior.kit and now.material==prior.material and now.source==city
        and now.material_source==city and now.filtration_source==wet and P.civic_frame(l2,p2,now))
    assert(not P.civic_frame(l,p,change(now,"filtration_source",nil)))
    assert(not P.civic_frame(l,p,change(now,"source",metal)))
    assert(not P.civic_frame(l,p,change(now,"form",2)))
    assert(not P.civic_frame(l,p,change(prior,"style","unknown")))
    assert(not P.civic_frame(l,change(p,"adult_year",year+2),now))
    assert(not P.civic_frame(l,change(p,"first_seen",year+2),now))
    assert(not P.civic_frame(l,change(p,"death_year",year),now))
    local stamp=E.Save.boundary_stamp(w)
    assert(#require("scripts.figure_personal_duties").rows({world=w,world_index=1},Reader.select(w,li,pi))==0)
    -- Same-year terminal date without chronicle ordering must not grant city equipment.
    local clipped=S.resolve(w,l,p,{year=year+1})
    assert(clipped.source==metal)
    assert(S.resolve(w,l,p,{year=year+1,id=city}).source==city)
    for _,row in ipairs(S.history(w,l,p)) do
        if row.year==p.first_seen then error("fabricated historic appearance") end
        if row.outfit.source==metal and not row.kin_id then assert(not P.civic_frame(l,p,row.outfit)) end -- minor on the opening, adult on an attested later date
    end
    assert(stamp==E.Save.boundary_stamp(w))
    print("FILTER A LATE PASS",seed,p.name,id,key,year,metal,year+1,city,"wet proof",wet)
    if seed==3874973 then
        step(w,208)
        local d,dead,after=read(w,li,pi);assert(dead.status=="dead" and dead.death_year==178
            and after.year==178 and after.source==227 and P.civic_frame(d,dead,after))
        local count={[178]=0,[227]=0};local total={}
        for i,who in ipairs(d.people) do
            local era=S.resolve(w,d,who,S.date(w,d,who))
            if era and count[era.source]~=nil then
                total[era.source]=(total[era.source] or 0)+1
                if P.civic_frame(d,who,era) then count[era.source]=count[era.source]+1 end
            end
        end
        assert(total[178]==12 and total[227]==59 and count[178]==12 and count[227]==49)
        print("FILTER A CENSUS",#d.people,total[178],count[178],total[227],count[227])
    end
end
