local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Supply=require "scripts.kalduzh_settlement_supply"

local function eq(x,y)
    assert(type(x)==type(y))
    if type(x)~="table" then assert(x==y); return end
    for k,v in pairs(x) do eq(v,y[k]) end
    for k in pairs(y) do assert(x[k]~=nil) end
end
local function copy(t)
    if type(t)~="table" then return t end
    local v={}
    for k,item in pairs(t) do v[k]=copy(item) end
    return v
end

local function season(w)
    local r=E.RNG.for_biosphere(w)
    E.Biosphere.season_step(w,r)
    w.rng_states.biosphere=r:get_state()
    if w.creator.pending then
        local pending=w.creator.pending
        assert(E.Creator.choose(w,pending.id,"observe"))
        E.Chronicle.collect(w)
    end
end
local function local_stock(w,receipt)
    if receipt.kind=="tidal" then
        for _,food in ipairs(w.planet.biosphere.species) do
            if food.id==receipt.source_id then return food.populations[receipt.region_id] end
        end
    else
        local source=w.planet.kalduzh_origin.dark_mats
        if source and source.region_id==receipt.region_id then return source.stock end
    end
end

local function verify_receipt(w,current,receipt)
    assert(receipt and receipt.amount>0 and receipt.stock_after<receipt.stock_before)
    assert(math.abs(receipt.stock_after+receipt.amount-receipt.stock_before)<1e-10)
    assert(receipt.region_id==current.region_id and receipt.kind==current.kind)
    assert(receipt.season==w.planet.climate.current_season_index)
    local display_year=w.meta.year+(w.planet.climate.season_index==1 and 0 or 1)
    assert(receipt.year==display_year)
    local o=w.planet.kalduzh_origin
    if current.kind=="subglacial" then
        local target=o.dark_mats_target
        assert(o.deep_dispersal.sustained and o.deep_dispersal.to==target.region_id
            and receipt.region_id==o.deep_dispersal.from and receipt.region_id~=target.region_id)
    end
    local stock=local_stock(w,receipt)
    assert(stock and math.abs(stock-receipt.stock_after)<1e-10,
        "receipt has no matching resource change in the real seasonal result")
end

local function run(seed,kind,slot)
    local ticket,card=Slots.preview_kalduzh_world(seed,kind)
    assert(ticket and card.seed==seed and card.preview.kalduzh_origin.kind==kind)
    local w=assert(Slots.create_from_preview(slot,ticket))
    assert(w.meta.seed==seed)
    assert(Supply.status(w).paid==0 and Supply.status(w).reserve==0)
    local baseline=copy(w)
    baseline.planet.kalduzh_origin.supply_work=nil
    assert(E.Save.save(baseline,"no_supply_"..kind))
    baseline=assert(E.Save.load("no_supply_"..kind))
    local first
    local c
    local first_step
    for n=1,240 do
        season(w)
        season(baseline)
        assert(not Supply.status(baseline) and baseline.planet.kalduzh_origin.supply_work==nil)
        c=assert(Supply.status(w))
        if not first and c.paid==1 then
            first_step=n
            first=c.first
            verify_receipt(w,c,first)
            assert(math.abs(local_stock(baseline,first)-first.stock_before)<1e-10)
            assert(c.reserve==first.amount and not c.second)
            assert(Slots.save(slot,w))
            local resumed=assert(Slots.load(slot))
            eq(c,Supply.status(resumed))
            w=resumed
        elseif c.paid==2 then
            assert(first and n>first_step)
            eq(first,c.first)
            verify_receipt(w,c,c.second)
            assert(math.abs(c.reserve-c.first.amount-c.second.amount)<1e-10)
            assert(c.second.year*4+c.second.season>first.year*4+first.season)
            break
        end
    end
    assert(c.paid==2,kind.." had no two real paid seasons")
    local wcopy=copy(w)
    season(w)
    eq(c,Supply.status(w))
    assert(Slots.save(slot,wcopy))
    eq(c,Supply.status(assert(Slots.load(slot))))
    print(("EON K2 SUPPLY ENTRY %s seed=%d region=%d first=%d:%d amount=%.8f second=%d:%d amount=%.8f reserve=%.8f"):
        format(kind,seed,c.region_id,c.first.year,c.first.season,c.first.amount,c.second.year,c.second.season,c.second.amount,c.reserve))
end

return function()
    run(1152019,"tidal",2)
    run(15050,"subglacial",3)
end

