-- Only projects the shared rule catalog. These labels do not invent triggers,
-- calculate effects, select options, or turn a promise into a result.
local M={}
local Names=require "scripts.species_names"
local names={environment="СРЕДА",relations="ОТНОШЕНИЯ",subsistence="ПРОПИТАНИЕ",
    health="ЗДОРОВЬЕ",knowledge="ЗНАНИЯ",adaptation="АДАПТАЦИЯ"}
local labels={
    disturbance="Разрушение",fertility="Плодородие",resilience="Устойчивость",efficiency="Эффективность",
    infection="Заражение",parasites="Паразиты",conservation="Охрана природы",cooperation="Сотрудничество",
    reverence="Почитание",knowledge="Знания",tension="Напряжённость",attitude="Отношения",
    stability="Устойчивость общества",tolerance="Климатическая устойчивость",immunity="Иммунитет"
}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function number(n,d)
    return ((("%."..(d or 2).."f"):format(n)):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
function M.header(q)
    local family=q and names[q.family]
    return family and ("ЗНАК СОЗДАТЕЛЯ  ·  "..family) or "ЗНАК СОЗДАТЕЛЯ"
end
function M.context(q,fallback,world)
    local actor=q and q.actors and q.actors[1]
    local f=q and q.facts
    if not (actor and f) then return fallback end
    if actor.kind=="region" and finite(actor.region_id) and finite(f.disturbance) and finite(f.fertility) then
        return ("Регион %d  ·  Разрушение %s%%  ·  Плодородие %s%%"):format(actor.region_id,
            number(f.disturbance*100,1),number(f.fertility*100,1))
    elseif q.family=="knowledge" and actor.kind=="society" and world and finite(f.knowledge) and finite(f.technology_level) then
        for _,v in ipairs(world.civilization.societies) do
            if v.id==actor.id then
                local name=Names.society(world,v)
                if name then
                    return ("%s  ·  Знания %s  ·  Технологический уровень %d"):format(name,
                        number(f.knowledge),f.technology_level)
                end
            end
        end
    end
    return fallback
end
function M.options(q,fallback)
    if not q or not q.actions or #q.actions==0 then return fallback end
    local out={}
    for _,a in ipairs(q.actions) do
        local echo=0
        for _,c in ipairs(a.costs) do
            if c.resource=="echo" and finite(c.amount) then echo=echo+c.amount end
        end
        out[#out+1]={id=a.key,label=a.label,cost=echo,duration=a.duration,description=a.description,
            available=a.available,effects=a.effects}
    end
    return out
end
function M.delta_rows(o)
    local out={}
    for _,e in ipairs(o.effects or {}) do
        local caption=labels[e.metric]
        if not (caption and finite(e.amount)) then return end
        local value
        if e.operation=="multiply_per_application" then
            value="×"..number(e.amount)
        elseif e.operation=="add_per_application" then
            local sign=e.amount>=0 and "+" or "-"
            if e.unit=="index" then
                value="до "..sign..number(math.abs(e.amount)*100).." п. п."
            elseif e.unit=="game_knowledge" or e.metric=="knowledge" then
                value=sign..number(math.abs(e.amount)).." ед."
            end
        end
        if not value then return end
        out[#out+1]=caption.." "..value
    end
    if #out>0 then return out end
end
function M.delta_line(o)
    local out=M.delta_rows(o)
    return out and table.concat(out," · ").." за год действия." or nil
end
function M.span(n)
    if not finite(n) or n<1 then return end
    return n..(n==1 and " ГОД" or n>=2 and n<=4 and " ГОДА" or " ЛЕТ")
end
return M
