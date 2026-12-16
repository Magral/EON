-- Real ordinary worlds; the material giver is not recoverable from the
-- legacy route.from. A second commodity is not automatically a payment.
local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local Rules=require "scripts.situation_rule_catalog"
local Map=require "pixel.observations"

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local files={}
    sys={save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function through(seed,year)
    local w=E.WorldGen.generate(seed)
    while w.meta.year<year do
        local t=assert(T.start(w))
        while t.phase=="seeking" and w.meta.year<year do t=assert(T.advance(w,4)) end
        assert(t.phase~="outcome" and w.meta.year<=year)
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
        end
    end
    assert(not E.Situations.session(w))
    local slot="directed-trade-"..seed
    assert(E.Save.save(w,slot))
    local fresh=assert(E.Save.load(slot))
    assert(E.Save.boundary_stamp(fresh)==E.Save.boundary_stamp(w))
    return fresh.civilization.politics.trade_routes,fresh
end
local function find(routes,year,from,to)
    for _,r in ipairs(routes) do
        if r.year==year and r.from=="settlement_"..from and r.to=="settlement_"..to then return r end
    end
    error("missing directed trade "..year)
end
local function fact(row,source,target,resource,amount,from,to)
    assert(row.channel=="society" and row.family=="trade" and row.rule_id=="adjacent_transfer")
    assert(row.actors[1].region_id==source and row.actors[2].region_id==target)
    assert(row.costs[1].payer_id==row.actors[1].id and row.costs[1].resource==resource)
    assert(row.resource==resource and near(row.amount,amount) and row.amount==row.costs[1].amount)
    assert(near(row.before.source,from) and near(row.after.source,from-amount))
    assert(near(row.before.recipient,to) and near(row.after.recipient,to+amount))
end
local forest=through(87867631,223)
local food=Rules.trade_postings(find(forest,222,6,7))
assert(#food==1)
fact(food[1],60,59,"food",.25633825406815,1.50633825406815,.3)

local coast=through(1466206,266)
local mixed=find(coast,238,1,2)
assert(mixed.food==0 and mixed.materials==.2)
local one=Rules.trade_postings(mixed)
assert(#one==1 and one[1].actors[1].id==mixed.to)
fact(one[1],76,75,"materials",.2,16.023407903618097,.35284439732828538)
one[1].actors[1].region_id=0
one[1].before.source=0
fact(Rules.trade_postings(mixed)[1],76,75,"materials",.2,16.023407903618097,.35284439732828538)
local later=Rules.trade_postings(find(coast,261,2,1))
assert(#later==1)
fact(later[1],76,75,"materials",.2,9.5595585118002369,.35528664828190726)
local double=Rules.trade_postings(find(coast,266,2,1))
assert(#double==2)
fact(double[1],76,75,"food",.35,3.0094048415300185,.08948449451892726)
fact(double[2],76,75,"materials",.2,8.3788852584381548,.34436593801115178)
local next_drop=Rules.trade_postings(find(coast,266,3,1))
assert(near(next_drop[1].before.recipient,double[1].after.recipient))
assert(not near(next_drop[1].after.recipient,double[1].after.recipient))
local old=copy(mixed);old.postings=nil
assert(#Rules.trade_postings(old)==0)
local broken=copy(mixed);broken.postings.materials.from_after=0
assert(#Rules.trade_postings(broken)==0)
broken=copy(mixed);broken.postings.materials.to="unrelated"
assert(#Rules.trade_postings(broken)==0)
local routes,world=through(1047290,536)
local split=find(routes,536,2,1)
local different=Rules.trade_postings(split)
assert(#different==2)
fact(different[1],109,93,"food",.35,10.61539111100145,0)
fact(different[2],93,109,"materials",.063799969584482,1.8637999695844825,.28303202542523631)
assert(different[1].actors[1].id==different[2].actors[2].id)
-- The actual map sees two directions plus two unrelated deliveries to/from
-- another neighbour. Never infer the material source from a legacy food row.
local _,lines=Map.live(world)
assert(#lines==4)
local function labels(target,source)
    local names={}
    for _,v in ipairs(Map.deliveries(source,target)) do names[#names+1]=v.label end
    return table.concat(names," | ")
end
assert(labels(split.to,lines)=="Пища из 109 | Материалы в 109")
assert(labels(split.from,lines)=="Пища в 93 | Материалы из 93 | Материалы из 110 | Пища в 108")
assert(labels("settlement_3",lines)=="Материалы в 109")
assert(labels("settlement_4",lines)=="Пища из 109")
assert(labels("settlement_5",lines)=="")
lines[1].source="changed"
local _,again=Map.live(world)
assert(again[1].source==split.from)
local function check(want)
    local _,shown=Map.live(world)
    assert(labels(split.to,shown)==want)
end
local town=world.civilization.settlements[1]
assert(town.id==split.to)
local pop,region,proof=town.population,town.region_id,split.postings
town.population=0; check("")
town.population,town.region_id=pop,region-1; check("")
town.region_id=region
split.postings=copy(proof);split.postings.materials.from_after=0; check("Пища из 109")
split.postings=nil;check("")
local legacy=assert(Map.latest_food(world,town.id))
assert(legacy.received and legacy.year==536 and legacy.region==109)
split.postings=proof
world.meta.year=537;check("")
print("EON MAP POSTINGS PASS: current, opposite, independent, moved, dead, damaged, historical, no duplicates")
print("EON POSTINGS PASS: actual food, reversed legacy direction, same-tick credits, independent opposite transfers, reload, old/invalid evidence")
return true
