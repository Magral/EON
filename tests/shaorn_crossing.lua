-- Active choice, true official season, physical balances and native Save/Load.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local X=E.ShaornCrossing
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local function same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local path=assert(os.getenv("EON_NEW_SLOT_TEST_DIR")); local files={}
    sys={get_save_file=function(_,n) return path.."/"..n end,
        save=function(p,w) files[p]=copy(w);return true end,load=function(p) return copy(files[p] or {}) end}
end
local function step(w)
    local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
end
local function population(w)
    for _,s in ipairs(w.planet.biosphere.species) do
        if s.id=="burrower" and s.lineage_id=="burrower" then return s.populations end
    end
end
local function origin(w) return w.planet.shaorn_origin end
local function near(a,b) return math.abs(a-b)<1e-12 end
local w=assert(Slots.create_from_preview(2,assert(Slots.preview_shaorn_world(47128050))))
assert(not X.offer(w) and not X.status(w))
step(w)
local spring=assert(X.offer(w))
local held=copy(w)
assert(X.choose(held,spring.choice_id,"carry",function()return true end))
local baseline=copy(w)
step(held);step(baseline)
local stopped=assert(X.status(held))
assert(stopped.phase=="held" and stopped.reason=="window_too_short" and not stopped.depart and not stopped.arrival)
assert(stopped.checked.year==1 and stopped.checked.season==2)
origin(held).crossing=nil
assert(same(held,baseline)) -- no debits, wild population or silent resource differences
w=baseline
step(w)
local offer=assert(X.offer(w))
assert(offer.year==1 and offer.season==4 and offer.from==21 and offer.to==20 and offer.species_id=="burrower")
assert(not X.choose(w,spring.choice_id,"carry",function() error("stale must not write") end))
local fact=copy(w)
assert(select(2,X.choose(w,offer.choice_id,"carry",function() error("save fixture") end))=="save_failed")
assert(same(w,fact))
local old=copy(w);origin(old).crossing_enabled=nil
assert(not X.offer(old))
local observe=copy(w)
assert(X.choose(observe,offer.choice_id,"observe",function()return true end))
step(observe)
assert(X.status(observe).phase=="observed" and not X.status(observe).arrival)
assert(X.choose(w,offer.choice_id,"carry",function(real)return Slots.save(2,real)end))
assert(X.status(w).phase=="queued" and not X.status(w).depart and not X.offer(w))
assert(origin(w).potable.amount==origin(fact).potable.amount and same(population(w),population(fact)))
local reloaded=assert(Slots.load(2))
step(w);step(reloaded);step(fact)
assert(same(w,reloaded))
local a=assert(X.status(w));local d,r=a.depart,a.arrival
assert(a.phase=="arrived" and d.year==1 and r.season==4 and a.from==21 and a.to==20)
assert(d.biomass==.1 and r.biomass==d.biomass and d.water_taken==.008 and r.carried==d.water_taken)
assert(near(r.used+r.delivered,r.carried) and near(r.delivered,.0049554108908099))
assert(near(d.source_before-d.source_after,d.biomass) and near(r.destination_after-r.destination_before,r.biomass))
assert(population(w)[21]==d.source_after and population(w)[20]==r.destination_after
    and population(fact)[21]==d.source_before and population(fact)[20]==r.destination_before)
assert(origin(fact).potable.amount==d.fresh_before and origin(w).potable.amount==d.fresh_after
    and near(d.fresh_before-d.fresh_after,d.water_taken) and same(origin(w).raw,origin(fact).raw))
assert(a.cohort_water.region_id==20 and a.cohort_water.kind=="carried_in_group" and a.cohort_water.remaining==r.delivered)
assert(not X.offer(w) and #w.civilization.societies==0 and E.Civilization.region(w,20)==nil)
assert(Slots.save(2,w) and same(w,assert(Slots.load(2))))
a.arrival.delivered=99;assert(X.status(w).arrival.delivered==r.carried-r.used)
step(w)
local after=X.status(w)
assert(after.phase=="arrived" and after.arrival.delivered==r.carried-r.used
    and after.cohort_water.remaining==0 and after.cohort_water.retention_ended)
print(("EON SHAORN CROSS PASS 47128050 y1 winter %d→%d; wild moved %.9f; potable paid %.12f, on the way %.12f, arrived in group %.12f; natural summer held before paying"):
    format(a.from,a.to,d.biomass,d.water_taken,r.used,after.arrival.delivered))
