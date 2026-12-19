-- A route is an actual shipment, not a predicted route or a drawn map line.
local M={}
local function positive(n) return type(n)=="number" and n>0 and n<math.huge end
local function adjacent(map,a,b)
    for _,other in ipairs(map[a] and map[a].neighbors or {}) do
        if other==b then return true end
    end
    return false
end

-- Called for the resolved detour only. The intermediate town and its
-- terrain are recorded here, not looked up in today's map by the book.
function M.capture(world,choice,from,via,to,year)
    if not (choice.kind=="detour" and via and via.population>0 and choice.transit==via.id
        and choice.via==via.region_id and choice.region==from.region_id) then return end
    local a,b,c=from.region_id,via.region_id,to.region_id
    local regions=world.planet.map.regions
    if a==c or adjacent(regions,c,a) or not adjacent(regions,c,b) or not adjacent(regions,b,a) then return end
    return {year=year,from=from.id,from_site=a,to=to.id,to_site=c,
        via=via.id,via_site=b,biome=regions[b].biome}
end

-- Plan only from existing evidence. Old chapters lack a checkpoint record;
-- do not fill it from a town which happens to stand in that sector now.
function M.from_chapter(c)
    local b,z=c.before,c.after
    if not (type(c.year)=="number" and type(c.id)=="number" and b and z
        and b.id==c.actor and z.id==c.actor and b.region==c.region and z.region==c.region
        and b.society and b.society==z.society and c.other and positive(c.other_region)) then return end
    if c.action=="resettle" then
        local x=c.arrival
        if x and x.id==c.other and x.region==c.other_region and positive(c.moved) then
            return {kind="foundation",id=c.id,year=c.year,from=c.actor,from_site=c.region,to=c.other,to_site=x.region}
        end
        return
    end
    if not (positive(c.delivered) and positive(c.cost) and c.delivered<=c.cost and b.food and z.food
        and math.abs(z.food-b.food-c.delivered)<1e-8) then return end
    local r=c.route
    if c.action=="detour" then
        if not (r and r.year==c.year and r.from==c.other and r.from_site==c.other_region
            and r.to==c.actor and r.to_site==c.region and r.via_site==c.via and positive(r.via_site)
            and r.via and r.via~=r.from and r.via~=r.to and r.via_site~=r.from_site and r.via_site~=r.to_site
            and type(r.biome)=="string") then return end
        return {kind="detour",id=c.id,year=c.year,from=r.from,from_site=r.from_site,to=r.to,to_site=r.to_site,
            via=r.via,via_site=r.via_site,biome=r.biome,enabled_by=c.enabled_by,cost=c.cost,delivered=c.delivered}
    elseif not c.via then
        return {kind="direct",id=c.id,year=c.year,from=c.other,from_site=c.other_region,to=c.actor,to_site=c.region,
            enabled_by=c.enabled_by,cost=c.cost,delivered=c.delivered}
    end
end

local function same_origin(a,r)
    return a and a.kind=="foundation" and a.from==r.to and a.from_site==r.to_site
       and a.to==(r.via or r.from) and a.to_site==(r.via_site or r.from_site)
       and a.year<r.year
end
local function older(p,r)
    return p and p.id<r.id and p.year<r.year
end
local function recenter(r,history)
    if not r.enabled_by then return end
    for _,p in ipairs(history or {}) do
        local a=p.route
        if older(a,r) and a.id==r.enabled_by and same_origin(a,r) then return a end
    end
end

-- Distinguish a recurrent route, a new stop on the same pair of endpoints,
-- and a stop that eventually sends its own shipment back to its founders.
function M.select(f,history)
    local r=f.route
    if not r or r.kind=="foundation" then return end
    local home=recenter(r,history)
    local previous,repeated
    for _,p in ipairs(history or {}) do
        local a=p.route
        if older(a,r) and a.kind=="detour" and a.to==r.to and a.to_site==r.to_site then
            if r.kind=="detour" and a.from==r.from and a.from_site==r.from_site then
                if not previous or a.id>previous.id then previous=a end
                if a.via==r.via and a.via_site==r.via_site then repeated=true end
            elseif r.kind=="direct" and a.via==r.from and a.via_site==r.from_site and home
                and a.year>home.year and a.enabled_by==home.id then
                if not previous or a.id>previous.id then previous=a end
            end
        elseif older(a,r) and r.kind=="direct" and a.kind=="direct" and a.from==r.from
            and a.from_site==r.from_site and a.to==r.to and a.to_site==r.to_site then
            repeated=true
        end
    end
    if not repeated and home and previous and r.kind=="direct" then
        return {kind="from_the_stop",current=r,previous=previous,foundation=home}
    elseif not repeated and home and previous and r.kind=="detour"
        and r.via~=previous.via and r.via_site~=previous.via_site then
        return {kind="new_stop",current=r,previous=previous,foundation=home}
    elseif not previous and r.kind=="detour" and r.biome=="alpine" then
        return {kind="mountain_stop",current=r}
    end
end
function M.render(p)
    if not p then return end
    if p.kind=="new_stop" then
        return "Те же соседи прислали припасы другим путём. На этот раз груз прошёл через посёлок, который основали переселенцы отсюда."
    elseif p.kind=="from_the_stop" then
        return "Прежде припасы приходили через посёлок переселенцев. Теперь он сам отправил еду туда, откуда вышли его основатели."
    elseif p.kind=="mountain_stop" then
        return "Припасы пришли через горный посёлок."
    end
end
return M
