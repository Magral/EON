-- Current local figures only: the annual settlement output is neither the
-- remaining geology nor a receipt of everything available in its warehouse.
local M={}
local function quantity(n)
    return type(n)=="number" and n==n and n>=0 and n<math.huge
end
local function amount(n)
    if not quantity(n) then return "нет данных" end
    if n==0 then return "0" end
    if n<.005 then return "<0,01" end
    return (("%.2f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
function M.read(w,r,t,v)
    if not (w and r and t and v and not t.k2_local and not v.k2_community and not v.extinct
        and quantity(t.population) and t.population>0 and t.region_id==r.id and t.civilization_id==v.id) then return end
    local deposit,stock=quantity(r.minerals),quantity(t.materials)
    local year=w.civilization and w.civilization.last_year
    -- A newly founded settlement starts with mined=0 before it has done
    -- any annual work. Ordinary develop() records positive deaths on each
    -- annual population pass, even once the mineral deposit is exhausted.
    local measured=quantity(t.mined) and (t.mined>0 or quantity(t.deaths) and t.deaths>0)
        and quantity(year) and year>=1 and year%1==0 and w.meta and year==w.meta.year
    if not (deposit or stock or measured) then return end
    local balance={heading="МИНЕРАЛЫ И МАТЕРИАЛЫ · УСЛ. ЕД.",
        ground="Залежь региона: "..amount(r.minerals),stock="Склад посёлка: "..amount(t.materials)}
    if measured then
        balance.mined=("Добыто за %d год: %s"):format(year,amount(t.mined))
    else
        balance.mined="Добыча: нет замера"
    end
    return balance
end
return M
