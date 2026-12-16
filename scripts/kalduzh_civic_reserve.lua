-- Optional bounded communal reserve. Policy queues no food transfer.
-- Only the next real local ration may consume part of a paid stored lot.
local M={}
local LOT,WORK,LIFE=.007,.001,12
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function tick(year,season)
    if finite(year) and year>=1 and year%1==0 and finite(season)
        and season>=1 and season<=4 and season%1==0 then return (year-1)*4+season end
end
local function date(t)
    return math.floor((t-1)/4)+1,(t-1)%4+1
end
local function usable(town)
    local k=town and town.k2_local
    local q=k and k.choice_reserve
    if town and town.population>0 and k and k.habitat=="k2:subglacial-community-v1"
        and type(q)=="table" and q.version==1 and finite(q.left) and q.left>=0 and q.left<=LOT
        and finite(q.last_tick) and finite(q.shortfall_streak)
        and finite(q.spent) and q.spent>=0 and finite(q.spoiled) and q.spoiled>=0
        and (q.deposit==nil or (type(q.deposit)=="table" and finite(q.deposit.tick)
            and q.deposit.expires==q.deposit.tick+LIFE and q.deposit.region_id==town.region_id)) then return q,k end
end
local function city(world)
    local o=world.planet.kalduzh_origin
    if type(o)~="table" or o.kind~="subglacial" or not o.community_id then return end
    for _,town in ipairs(world.civilization.settlements) do
        if town.civilization_id==o.community_id and town.region_id==o.site and usable(town) then return town end
    end
end
function M.new()
    return {version=1,left=0,last_tick=0,shortfall_streak=0,spent=0,spoiled=0}
end
function M.offer(world)
    local town=city(world)
    local q,k=usable(town)
    if not q or not q.deposit or q.left<=0 or q.shortfall_streak<2 then return end
    local prior=k.last_upkeep
    local last=prior and tick(prior.year,prior.season)
    local current=world.planet.climate
    local due=current and tick(world.meta.year+1,current.season_index)
    if not last or q.last_tick~=last or due~=last+1
        or q.deposit.expires<=due or prior.amount>=prior.requested then return end
    local active=world.creator.k2_reserve_intent
    if active and active.status=="queued" then return end
    local expires_year,expires_season=date(q.deposit.expires)
    return {settlement_id=town.id,region_id=town.region_id,kind="subglacial",available=q.left,
        current_local=prior.amount,required=prior.requested,measured_year=prior.year,measured_season=prior.season,
        expires_year=expires_year,expires_season=expires_season,due=due,
        choice_id=table.concat({"k2-mats",world.meta.seed,town.id,town.region_id,q.deposit.tick,due},":")}
end
function M.choose(world,id,choice)
    if choice~="use" and choice~="hold" then return nil,"invalid_choice" end
    local offer=M.offer(world)
    if not offer or offer.choice_id~=id then return nil,"stale_choice" end
    local q=usable(city(world))
    world.creator.k2_reserve_intent={version=1,status="queued",choice=choice,id=id,settlement_id=offer.settlement_id,
        region_id=offer.region_id,lot_tick=q.deposit.tick,due=offer.due}
    return true
end
function M.after_local(world,town,normal,previous,m,key,floor)
    local q=usable(town)
    if not q then return 0 end
    local now=tick(normal.year,normal.season)
    if not now or now<=q.last_tick then return 0 end
    q.last_tick=now
    local gap=math.max(0,normal.requested-normal.amount)
    q.shortfall_streak=gap>1e-10 and math.min(2,q.shortfall_streak+1) or 0
    if q.deposit and now>=q.deposit.expires and q.left>0 then
        q.spoiled=q.spoiled+q.left
        q.left=0
    end
    local p=world.creator.k2_reserve_intent
    local used=0
    if p and p.version==1 and p.status=="queued" and p.settlement_id==town.id and p.region_id==town.region_id
        and finite(p.due) and p.due<=now then
        local matched=p.due==now and q.deposit and p.lot_tick==q.deposit.tick and q.deposit.expires>now
        if matched and p.choice=="use" then
            local before=q.left
            used=math.min(before,gap)
            q.left=before-used
            q.spent=q.spent+used
            -- Permanent evidence, independent of the UI intent slot or
            -- the later lifetime of this settlement and its stores.
            local o=world.planet.kalduzh_origin
            if used>0 and not o.civic_reserve_first_use then
                o.civic_reserve_first_use={version=1,year=normal.year,season=normal.season,
                    region_id=town.region_id,settlement_id=town.id,society_id=town.civilization_id,
                    source_id=normal.source_id,lot_tick=q.deposit.tick,expires_tick=q.deposit.expires,
                    local_amount=normal.amount,requested=normal.requested,spent=used,
                    reserve_before=before,reserve_left=q.left,covered=normal.amount+used}
            end
        end
        p.status=matched and "resolved" or "expired"
        p.applied={year=normal.year,season=normal.season,local_amount=normal.amount,requested=normal.requested,
            reserve_used=used,reserve_left=q.left,covered=normal.amount+used}
    end

    -- One conservation action, not an automatic endless buffer. It is
    -- paid above the ecological floor only with a falling local stock,
    -- leaving at least two ordinary rations after the store and labor debit.
    local before=m and m[key]
    if not q.deposit and m and floor and previous and normal.source_id=="kalduzh_dark_mats"
        and finite(before) and finite(previous.stock_after) and gap<=1e-10
        and before<previous.stock_after and before-floor<=normal.requested*4
        and before-floor-LOT-WORK>=normal.requested*2 then
        m[key]=before-LOT-WORK
        q.left=LOT
        q.deposit={tick=now,year=normal.year,season=normal.season,expires=now+LIFE,region_id=town.region_id,
            source_id=normal.source_id,stock_before=before,stock_after=m[key],left_initial=LOT,work=WORK}
    end
    return used
end
return M
