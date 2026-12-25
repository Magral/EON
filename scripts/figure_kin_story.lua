-- Family history is a projection of the persistent register, not the bounded
-- event log. A parent link says nothing about a job, a meeting or a bequest.
local M={}

function M.links(line,year)
    local people,by_id=line.people,{}
    for i,p in ipairs(people) do
        if p.id then
            if by_id[p.id]==nil then by_id[p.id]=i else by_id[p.id]=false end
        end
    end
    local function known(i)
        local p=people[i]
        if not p or by_id[p.id]~=i or not line.id or p.lineage_id~=line.id
            or p.species_id~=line.species_id or not p.first_seen or p.first_seen>year
            or (p.birth_year and p.birth_year~=p.first_seen) then return end
        if p.status=="dead" then
            if not p.death_year or p.death_year<=p.first_seen or p.death_year>year
                or (line.untraced and p.death_year>=line.untraced) then return end
        elseif p.death_year then return
        elseif p.status=="untraced" then
            local lost=require("scripts.figure_observation_end").last(line,p)
            if not lost or lost<=p.first_seen or lost>year then return end
        elseif p.status~="resident" or line.untraced then return end
        return p
    end
    local function parent_of(i)
        local p=known(i)
        if not p or p.relation~="biological" or not p.birth_year then return end
        local j=by_id[p.parent_id]
        local parent=j and known(j)
        if parent and parent.first_seen<p.birth_year and parent.adult_year
            and parent.adult_year<=p.birth_year and require("scripts.figure_observation_end").before(parent,p.birth_year) and (not parent.death_year or parent.death_year>p.birth_year) then
            return j
        end
    end
    return known,parent_of
end

function M.trace(line,index,year)
    local people=line.people
    local known,parent_of=M.links(line,year)
    local parent,child=parent_of(index)
    for i,p in ipairs(people) do
        if parent_of(i)==index and (not child or p.birth_year<people[child].birth_year) then child=i end
    end
    local grand=parent and parent_of(parent)
    local kin={parent=parent,child=child,grandparent=grand}
    if grand then
        local born,ended=people[index].birth_year,people[grand].death_year
        if ended and ended<born then kin.gap=true
        elseif (not ended or ended>born) and require("scripts.figure_observation_end").before(people[grand],born) then
            kin.overlap=true
            -- At the next recorded birth in this branch, is the middle
            -- generation still alive? Compare only strictly separate years.
            local next_year=child and people[child].birth_year
            local middle_end=people[parent].death_year
            if next_year and (not middle_end or middle_end>next_year) and require("scripts.figure_observation_end").before(people[parent],next_year) then
                if ended and ended<next_year then kin.turn=true
                elseif (not ended or ended>next_year) and require("scripts.figure_observation_end").before(people[grand],next_year) then kin.four=true end
            end
        end
    end
    return kin
end

function M.story(v)
    local p,k=v.person,v.kin
    if not k then return end
    local people=v.line.people
    local parent,child,grand=people[k.parent],people[k.child],people[k.grandparent]
    local body
    if grand and grand.name~=parent.name and parent.name~=p.name and grand.name~=p.name then
        local distinct=child and child.name~=p.name and child.name~=parent.name and child.name~=grand.name
        if distinct and k.turn then
            body=p.birth_year.."-й год. Рождается "..p.name..". Три поколения одной ветви: "..
                grand.name..", "..parent.name..", "..p.name..". В "..grand.death_year.."-м умирает "..grand.name..
                ". В "..child.birth_year.."-м рождается "..child.name..". И снова три поколения: "..
                parent.name..", "..p.name..", "..child.name.."."
        elseif distinct and k.four then
            body="В "..p.birth_year.."-м рождается "..p.name..". В "..child.birth_year.."-м "..p.name..
                " уже родитель. С рождением ребёнка в этой ветви живут сразу четыре поколения: "..
                grand.name..", "..parent.name..", "..p.name.." и "..child.name.."."
        elseif k.gap then
            body="В "..grand.death_year.."-м умирает "..grand.name..". В "..p.birth_year.."-м рождается "..p.name..
                ". Эти две жизни не пересеклись. В родословной их связывает "..parent.name.."."
        elseif k.overlap then
            body="В "..p.birth_year.."-м рождается "..p.name..". В тот год в роду живут сразу три поколения: "..
                grand.name..", "..parent.name.." и "..p.name.."."
        end
    end
    if not body and child and child.name~=p.name then
        if p.birth_year then
            body="В "..p.birth_year.."-м рождается "..p.name..". В "..child.birth_year.."-м это имя уже стоит в строке «Родитель». Имя ребёнка — "..child.name.."."
        elseif v.line.origin_year==p.first_seen and v.person_index==1 then
            body=p.first_seen.."-й год. С имени "..p.name.." начинается летопись рода «"..v.line.name..
                "». В "..child.birth_year.."-м в ней появляется имя ребёнка: "..child.name.."."
        end
    end
    if not body then return end
    if p.status=="dead" then return body.." В "..p.death_year.."-м "..p.name.." умирает." end
    if p.status=="untraced" then local y=require("scripts.figure_observation_end").last(v.line,p);if y and y>0 then return body.." В "..y.."-м след теряется." end end
    return body
end

return M
