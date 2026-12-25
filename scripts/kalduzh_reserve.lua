-- An opted-in local reserve. Lots age only on an applied season tick.
-- No stored food is put back into the map or counted as Creator capture.
local M={}
local LIFE=8 -- experiment: food spoils after eight applied seasons
local LOW_MATS=.36
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
local function real_tick(year,season)
    if finite(year) and year>=1 and year%1==0 and finite(season)
        and season>=1 and season<=4 and season%1==0 then return (year-1)*4+season end
end
local function active(world)
    local p=world.planet
    local o=p and p.kalduzh_origin
    local w=type(o)=="table" and o.supply_work
    local q=type(w)=="table" and w.perishable
    if type(o)~="table" or o.version~=1 or o.model~="k2:experimental-timeline-v1"
        or type(w)~="table" or w.version~=1 or w.model~="k2:local-supply-v1"
        or o.kind~=w.kind or o.site~=w.region_id or type(q)~="table" or q.version~=1
        or type(q.lots)~="table" or #q.lots>2 or not finite(q.open_tick) or not finite(q.last_deposit_tick)
        or not finite(q.deposited) or q.deposited<0 or not finite(q.used) or q.used<0
        or not finite(q.spoiled) or q.spoiled<0 or (q.renewals~=0 and q.renewals~=1) then return end
    for _,lot in ipairs(q.lots) do
        if type(lot)~="table" or not finite(lot.remaining) or lot.remaining<=0 or lot.remaining>.0131
            or not finite(lot.expires) or lot.expires<=q.open_tick or lot.expires%1~=0
            or lot.expires>q.open_tick+LIFE then return end
    end
    return q,o
end
local function current(world,season)
    local c=world.planet.climate
    local year=world.meta.year+1
    if c and c.current_season_index==season and c.season_index==season then
        return real_tick(year,season),year
    end
end
function M.new()
    return {version=1,lots={},open_tick=0,last_deposit_tick=0,deposited=0,used=0,spoiled=0,renewals=0}
end
function M.begin(world,season)
    local q=active(world)
    local tick=current(world,season)
    if not q or not tick or tick<=q.open_tick then return end
    for i=#q.lots,1,-1 do
        local lot=q.lots[i]
        if lot.expires<=tick then
            q.spoiled=q.spoiled+lot.remaining
            table.remove(q.lots,i)
        end
    end
    q.open_tick=tick
end
function M.deposit_allowed(world,tick)
    local q=active(world)
    return q and q.open_tick==tick and q.last_deposit_tick<tick and #q.lots<2
end
function M.renewal_due(world,tick)
    local q,o=active(world)
    return o and o.kind=="subglacial" and q.renewals==0 and #q.lots==0
        and q.need_tick==tick and M.deposit_allowed(world,tick)
end
function M.take_deposit(world,tick,amount,renewal)
    local q=active(world)
    assert(q and M.deposit_allowed(world,tick) and finite(amount) and amount>0 and amount<=.0131)
    if renewal then assert(M.renewal_due(world,tick)); q.renewals=1 end
    q.lots[#q.lots+1]={expires=tick+LIFE,remaining=amount}
    q.last_deposit_tick=tick
    q.deposited=q.deposited+amount
end

-- Returns only supplemental intake; it is debited directly from the reserve,
-- not the ambient stock. Baseline deficit uses the same native biomass update.
function M.deep_feed(world,c,m,native_intake,native_deaths,birth_yield)
    local q,o=active(world)
    local season=world.planet.climate.current_season_index
    local tick,year=current(world,season)
    if not q or o.kind~="subglacial" or q.open_tick~=tick or q.need_tick==tick
        or not c or c.region_id~=o.site or c.id~="kalduzh_deep_precursor" or not finite(c.population)
        or not m or m.region_id~=o.site or not finite(m.stock) or not finite(native_intake)
        or not finite(native_deaths) or not finite(birth_yield) or birth_yield<=0
        or m.stock+native_intake>=LOW_MATS then return 0 end
    local goal=math.min(native_deaths/birth_yield,c.population*.26*.25)
    local deficit=goal-native_intake
    if not finite(deficit) or deficit<=1e-12 then return 0 end
    q.need_tick=tick
    local remaining,used=deficit,0
    while remaining>0 and #q.lots>0 do
        local lot=q.lots[1]
        local taking=math.min(remaining,lot.remaining)
        used,remaining=used+taking,remaining-taking
        lot.remaining=lot.remaining-taking
        if lot.remaining<=0 then table.remove(q.lots,1) end
    end
    if used>0 then
        q.used=q.used+used
        q.last_use={year=year,season=season,region_id=o.site,amount=used,native_intake=native_intake,
            native_deficit=deficit,uncovered=remaining,native_growth=native_intake*birth_yield-native_deaths,
            assisted_growth=(native_intake+used)*birth_yield-native_deaths,ambient_before=m.stock+native_intake}
        q.first_use=q.first_use or q.last_use
    end
    return used
end
local function receipt(r)
    if not r then return nil end
    return {year=r.year,season=r.season,region_id=r.region_id,amount=r.amount,native_intake=r.native_intake,
        native_deficit=r.native_deficit,uncovered=r.uncovered,native_growth=r.native_growth,
        assisted_growth=r.assisted_growth,ambient_before=r.ambient_before}
end
function M.status(world)
    local q=active(world)
    if not q then return nil end
    local available=0
    for _,lot in ipairs(q.lots) do available=available+lot.remaining end
    return {available=available,deposited=q.deposited,used=q.used,spoiled=q.spoiled,renewals=q.renewals,
        first_use=receipt(q.first_use),last_use=receipt(q.last_use)}
end
return M
