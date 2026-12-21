-- Science records a whole-society discovery. Its established capability is
-- not a dated production report or evidence that a school made the discovery.
local Names=require "scripts.species_names"
local M={}
local fields={
    ["Точное производство"]={field="engineering",body=
        "Открытие не пополнило запасы само по себе. Но если раньше из них выделяли материалы на расширение производства, теперь тот же вклад мог дать больший прирост."},
    ["Эффективные энергосети"]={field="energy",body=
        "Из тех же возобновляемых источников сеть теперь могла получить больше энергии. Если её хватало на нужды поселений, топливо можно было оставить в земле."}
}
local function ordinal(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
function M.read(w,e)
    if type(e)~="table" or e.kind~="scientific_discovery" or e.source~="civilization" or e.region_id~=0 then return end
    local p=fields[e.detail]
    if not p or not ordinal(e.year) or not ordinal(e.id) or type(e.society_id)~="string" or e.society_id==""
        or not (w and w.meta and ordinal(w.meta.year) and w.meta.year>=e.year and w.civilization and w.chronicle) then return end
    local retained,society
    for _,row in ipairs(w.chronicle.entries or {}) do
        if row.id==e.id then
            if retained or row~=e then return end
            retained=true
        end
    end
    if not retained then return end
    for _,v in ipairs(w.civilization.societies or {}) do
        if v.id==e.society_id then
            if society then return end
            society=v
        end
    end
    local known=society and society.science and society.science.discoveries
    if not (known and ordinal(society.origin_year) and society.origin_year<=e.year and known[p.field]==e.year) then return end
    return {title=e.detail,body=p.body,field=p.field,society=Names.society(w,society)}
end
return M
