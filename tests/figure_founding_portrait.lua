local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local P=require "hybrid.figure_portrait"
local function yes() return true end
for _,args in ipairs{{1047290,77,87,"grazer_upright"},{1466206,93,81,"filter_b_swimming"},{1865790641,88,86}} do
    local seed,id,year,art=unpack(args)
    local w=assert(W.new_standard(seed,true,true))
    while not w.civilization.societies[1] and w.meta.year<180 do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        assert(T.start(w));w=assert(T.advance_detached(w,yes))
    end
    assert(w.meta.year==year)
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    local target=assert(F.founding_target(w,id))
    local v=assert(F.select(w,target.line_index,1))
    local stamp=E.Save.boundary_stamp(w)
    local l,p,body=F.founding_portrait(w,id)
    if art then
        assert(l==v.line and p==v.person and p.name==target.founder and body==art)
        assert(P.describe(l,p).file==body and p.adult_year==year and l.founding.person_id==p.id)
        assert(not F.founding_portrait(w,id+1) and stamp==E.Save.boundary_stamp(w))
        local function reject(row,key,bad)
            local old=row[key];row[key]=bad;assert(not F.founding_portrait(w,id),tostring(key));row[key]=old
        end
        reject(p,"adult_year",year+1)
        reject(l.portrait_base,"body",nil)
        reject(p,"portrait",nil)
        reject(p.portrait,"k",p.portrait.k+1)
        reject(l.portrait_base.t,3,"corrupt")
        reject(l.founding,"event_id",l.founding.event_id+1)
        reject(p,"death_year",year)
        reject(l,"untraced",year)
        local origin=assert(w.civilization.figures.events[1])
        assert(origin.kind=="observed" and origin.figure_id==p.id)
        reject(origin,"region_id",origin.region_id+1)
        assert(not P.founding_likeness(l,p,year+1))
        assert(stamp==E.Save.boundary_stamp(w))
        print("EON FOUNDING PORTRAIT",seed,id,year,p.id,p.name,p.portrait.k,body)
    else
        assert(target.founder==v.person.name and v.person.portrait and not l and not p and not body)
        print("EON FOUNDING PORTRAIT SAFELY UNAVAILABLE",seed,id,year,target.founder)
    end
end
