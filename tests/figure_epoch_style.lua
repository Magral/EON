local E=require "scripts.eon"
local S=require "scripts.world_slots"
local Style=require "scripts.figure_epoch_style"
local Face=require "hybrid.figure_portrait"
local function step(w)
    local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
-- The retained natural recipe and the rendered body are two separate assertions.
for _,case in ipairs({{1466206,93,119,1,"filter_b","filter_b_swimming"},{104729,109,97,2,"grazer_a","grazer_upright"}}) do
    local seed,year,receipt,form,source,sprite=unpack(case)
    local w=assert(S.new_standard(seed,true,true))
    while w.meta.year<year-1 do step(w) end
    local l=w.civilization.figures.lines[1];local p=l.people[1]
    local first=assert(Face.describe(l,p));local key=p.portrait.k
    assert(l.portrait_base.f==source and first.file==sprite and not Style.resolve(w,l,p,Style.date(w,l,p)))
    local origin
    for _,e in ipairs(w.chronicle.entries) do
        if e.source=="civilization" and e.kind=="founding" and e.society_id==l.society_id then origin=e end
    end
    assert(origin and not Style.resolve(w,l,p,Style.date(w,l,p,origin.id)))
    while w.meta.year<year do step(w) end
    local stamp=assert(E.Save.boundary_stamp(w))
    local current=assert(Style.resolve(w,l,p,Style.date(w,l,p)))
    assert(current.kit==1 and current.form==form and current.source==receipt and current.material=="local_stock")
    assert(p.portrait.k==key and Face.describe(l,p).mark_x==first.mark_x and Face.describe(l,p).file==first.file)
    assert(not Style.resolve(w,l,p,Style.date(w,l,p,origin.id)),"founding cannot receive future costume")
    assert(not Style.resolve(w,l,p,{year=year,id=receipt-1}),"later event leaked into the same year")
    local known=assert(Style.resolve(w,l,p,Style.date(w,l,p,receipt)))
    assert(known.source==receipt and not Style.date(w,l,p,9e8))
    assert(E.Save.boundary_stamp(w)==stamp,"reading the wardrobe wrote to the save")
    local fact
    for _,e in ipairs(w.chronicle.entries) do if e.id==receipt then fact=e;break end end
    assert(fact)
    fact.society_id="civilization_unrelated"
    assert(not Style.resolve(w,l,p,Style.date(w,l,p)),"cannot reconstruct from another society or a missing date")
    print("EON FIGURE EPOCH PASS",seed,year-1,year,receipt,form,sprite,key)
end
