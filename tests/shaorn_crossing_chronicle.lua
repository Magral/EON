-- Real paid crossing, one Chronicle event, actual map endpoints.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local View=require "scripts.chronicle_view"
local X=E.ShaornCrossing
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end;return out
end
if not sys or not sys.get_save_file then
    local dir=assert(os.getenv("EON_NEW_SLOT_TEST_DIR")); local files={}
    sys={get_save_file=function(_,n) return dir.."/"..n end,
        save=function(p,w) files[p]=copy(w);return true end,load=function(p) return copy(files[p] or {}) end}
end
local function step(w)
    local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
end
local function entry(w)
    local found
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="shaorn_wild_crossing_arrived" then assert(not found);found=e end
    end
    return found
end
local w=assert(Slots.create_from_preview(2,assert(Slots.preview_shaorn_world(47128050))))
step(w)
local early=copy(w)
assert(X.choose(early,assert(X.offer(early)).choice_id,"carry",function()return true end))
step(early);step(early);step(early)
assert(X.status(early).phase=="held" and not entry(early))
step(w);step(w)
local q=assert(X.offer(w))
local plain=copy(w)
local observed=copy(w)
assert(X.choose(observed,q.choice_id,"observe",function()return true end))
assert(X.choose(w,q.choice_id,"carry",function(world)return Slots.save(2,world)end))
w=assert(Slots.load(2))
E.Chronicle.collect(w); assert(not entry(w))
step(w);step(plain);step(observed)
assert(not entry(plain) and not entry(observed))
local real=assert(X.status(w));local e=assert(entry(w))
assert(e.source=="adaptation" and e.region_id==20 and e.year==1 and e.species_id=="burrower" and e.ref==q.choice_id)
assert(not e.related_id and e.data.season==4 and e.data.from_region_id==21 and e.data.to_region_id==20)
assert(e.data.carried==.008 and e.data.used==real.arrival.used and e.data.delivered==real.arrival.delivered)
assert(e.data.biomass==real.arrival.biomass and e.data.carried-e.data.used==e.data.delivered)
local s=assert(View.shaorn_crossing_sites(w,e))
assert(s.from_region_id==21 and s.to_region_id==20)
assert(View.category(e)=="Биосфера")
local shown=E.Chronicle.page(w,0,"biosphere",384)
local found=false
for _,row in ipairs(shown) do if row.id==e.id then found=true end end
assert(found)
local base=View.detail(e,w)
assert(base:find("Зимой прохлады хватило",1,true) and base:find("Остаток дошёл вместе с группой",1,true))
for _,no in ipairs({"поселен","общин","родонач","сосуд","семь","шаорн","караван"}) do
    assert(not base:find(no,1,true))
end
local candidate=copy(plain)
candidate.planet.shaorn_origin.crossing=copy(real)
candidate.planet.shaorn_origin.crossing.arrival.delivered=0
E.Chronicle.collect(candidate);assert(not entry(candidate))
assert(Slots.save(2,w))
w=assert(Slots.load(2))
for _=1,3 do E.Chronicle.collect(w) end
step(w)
assert(X.status(w).cohort_water.remaining==0)
assert(entry(w).id==e.id and View.detail(entry(w),w)==base)
w.planet.shaorn_origin.crossing=nil
E.Chronicle.collect(w)
assert(View.detail(assert(entry(w)),w)==base)
print("EON SHAORN CROSS CHRONICLE PASS: 47128050 y1 winter 21→20, carried .008, terminal once retained after resuming/expiry, no entry from warm hold/observe/queue/bad balance")
