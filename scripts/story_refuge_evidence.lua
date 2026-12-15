-- One alternative explicitly refused by the situation kernel before a move.
-- This is evidence about capacity, not a neighbour's intention or a journey.
local M={}
local function stock(v)
    return type(v)=="number" and v>=0 and v<math.huge
end
local function site(v)
    return stock(v) and v>=1 and v%1==0
end
local function shortage(food,security)
    return stock(food) and stock(security) and (food<1 or security<1)
end

function M.capture(out,choice,origin,by_id)
    if choice.kind~="resettle" or not out.fact.hunger or choice.year~=out.year
        or choice.from~=origin.id or choice.target~=origin.id
        or out.fact.id~=origin.id or out.fact.region~=origin.region_id then return end
    for _,a in ipairs(out.rejected) do
        if a.kind=="receive" and a.reason=="host_shortage" and a.year==out.year
            and a.from==origin.id and a.target==origin.id and a.region~=choice.region
            and a.region~=origin.region_id then
            local host=by_id[a.to]
            if host and host.id~=origin.id and host.region_id==a.region and host.population>0
                and host.civilization_id==origin.civilization_id
                and shortage(host.food,host.food_security) then
                return {year=out.year,from=origin.id,origin=origin.region_id,
                    destination=choice.region,region=a.region,host=host.id,
                    reason=a.reason,food=host.food,security=host.food_security}
            end
        end
    end
end

-- Reads the archive only; never asks the modern map or repeats the search.
function M.from_chapter(c)
    local a,b,z,d=c.refuge_alternative,c.before,c.after,c.arrival
    if not (c.action=="resettle" and c.reason=="hunger" and stock(c.moved) and c.moved>0
        and b and z and d and a and type(a)=="table" and stock(c.year)
        and a.year==c.year and a.reason=="host_shortage" and a.from==c.actor
        and b.id==c.actor and z.id==c.actor and b.region==c.region and z.region==c.region
        and b.hunger==true and b.society and b.society==z.society
        and a.origin==c.region and site(a.origin) and a.destination==c.other_region
        and d.region==a.destination and d.id==c.other and d.id~=c.actor
        and site(a.destination) and a.destination~=a.origin
        and type(a.host)=="string" and a.host~="" and a.host~=c.actor and a.host~=d.id
        and site(a.region) and a.region~=a.origin and a.region~=a.destination
        and shortage(a.food,a.security)) then return end
    return a
end

function M.render(a)
    if type(a)~="table" or a.reason~="host_shortage" or not shortage(a.food,a.security) then return end
    if a.food<1 then
        return "В соседнем посёлке запасов было слишком мало, чтобы принять переселенцев."
    end
    return "В соседнем посёлке еды не хватало даже своим."
end
return M
