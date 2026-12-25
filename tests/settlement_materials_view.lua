local V=require "scripts.settlement_materials_view"
local function run()
    local w={meta={year=123},civilization={last_year=123}}
    local r={id=4,minerals=24.375}
    local t={region_id=4,civilization_id="a",population=26,materials=.5,mined=0,deaths=0}
    local v={id="a"}
    local row=assert(V.read(w,r,t,v))
    assert(row.ground=="Залежь региона: 24,38" and row.stock=="Склад посёлка: 0,5"
        and row.mined=="Добыча: нет замера" and row.heading:find("УСЛ. ЕД.",1,true))
    t.mined,t.materials,t.deaths=.061,100,.9
    row=assert(V.read(w,r,t,v))
    assert(row.mined=="Добыто за 123 год: 0,06" and row.stock=="Склад посёлка: 100")
    t.mined=.00001
    assert(V.read(w,r,t,v).mined=="Добыто за 123 год: <0,01")
    t.mined,r.minerals=0,0
    row=assert(V.read(w,r,t,v))
    assert(row.mined=="Добыто за 123 год: 0" and row.ground=="Залежь региона: 0")
    t.mined,r.minerals,t.materials=nil,"0",-.2
    assert(not V.read(w,r,t,v)) -- legacy/invalid readings are not zero
    t.mined,t.materials=.1,0
    w.civilization.last_year=122
    row=assert(V.read(w,r,t,v))
    assert(row.ground=="Залежь региона: нет данных" and row.mined=="Добыча: нет замера" and row.stock=="Склад посёлка: 0")
    t.k2_local=true; assert(not V.read(w,r,t,v)); t.k2_local=nil
    v.k2_community=true; assert(not V.read(w,r,t,v)); v.k2_community=nil
    r.id=5; assert(not V.read(w,r,t,v)); r.id=4
    v.extinct=true; assert(not V.read(w,r,t,v))
    assert(w.meta.year==123 and w.civilization.last_year==122 and t.materials==0 and r.minerals=="0")
end
return {run=run}
