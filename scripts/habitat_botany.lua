-- Dryland plant architecture. The caller projects and paints reusable
-- buds on the endpoints; no whole specimen or landscape is precomposed.
local M={}
local function unit(x) return math.max(0,math.min(1,x)) end
-- Forest specimens share a small library of trunks and crowns.
-- Vary the profile in world space while holding the root fixed.
function M.woodland(random,moisture,life,bank,wind)
    local wet=unit(moisture*.77+life*.35)
    local exposed=unit(.33+(1-wet)*.45+wind*.24)
    local bend=random:float(-.28,.28)+bank*exposed*.21
    return {
        bend=bend,
        shoulder=random:float(-.28,.42)+wet*.17,
        pull=random:float(.14,.43)*exposed,
        stretch=random:float(.79,1.19)+wet*.08,
        mirror=random:integer(0,1)==1,
        shade=random:float(.84,1.06),
    }
end

function M.dryland(random,moisture,life,temperature)
    local wet=unit(moisture*.84+life*.35)
    local sides=random:integer(0,1)==0 and -1 or 1
    local bend=sides*random:float(.025,.25)
    local wood,leaves={},{}
    local function limb(x,y,tx,ty,width,curve,fade)
        wood[#wood+1]={x,y,tx,ty,width,curve,fade}
    end
    local function bud(x,y,h,spread,flip)
        leaves[#leaves+1]={x=x,y=y,h=h,w=spread,mirror=flip,tint=random:float(.81,1.14)}
    end
    local trunk=.049+life*.028
    local top=random:float(.57,.76)
    local growth=.72+wet*.38
    limb(0,0,bend,top,trunk,-bend*.28,.85)
    limb(0,.034,-sides*random:float(.14,.25),-.013,trunk*.66,-bend*.13,.96)
    limb(.02,.034,sides*random:float(.074,.21),-.025,trunk*.46,bend*.11,.96)
    local arms=random:integer(2,3)+(wet>.53 and 1 or 0)
    for i=1,arms do
        local sign=i%2==1 and sides or -sides
        local y=random:float(.36,top*.98)
        local x=(y/top)^1.55*bend
        local t=top+random:float(.033,.22)+wet*.064
        local spread=sign*random:float(.14,.35)*growth*(i==1 and 1.15 or .90)
        local flare=spread*.37+sign*.057
        limb(x,y,x+spread,t,trunk*random:float(.37,.58),flare*.80,.86)
        limb(x+spread*.65,t-.08,x+spread+flare*.85,t+.025,trunk*.22,flare*.26,.91)
        local h=random:float(.183,.264)*growth
        local width=random:float(.97,1.55)*(.96+.16*temperature)
        bud(x+spread+flare*.69,t-.013,h,width,sign<0)
        if i==1 or wet>.42 then
            bud(x+spread*.65,t+.035,h*random:float(.77,.96),width*.91,sign>0)
        end
    end
    -- Taller interior leaves bridge the forks, leaving lower windows
    -- where a legible trunk silhouette remains visible.
    bud(bend,top+.035,random:float(.184,.251)*growth,random:float(1.05,1.39),sides==1)
    table.sort(leaves,function(a,b) return a.y<b.y or a.y==b.y and a.x<b.x end)
    return wood,leaves
end
return M
