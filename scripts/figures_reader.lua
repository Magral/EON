-- Read-only Chronicle presentation. Stable lineage/member IDs, not name matching.
local M={PAGE_SIZE=5}

function M.lines(world)
    local managed=world.civilization and world.civilization.figures
    return managed and managed.lines or {}
end

function M.select(world,line_index,person_index)
    local lines=M.lines(world)
    if #lines==0 then return end
    line_index=math.max(1,math.min(#lines,line_index or 1))
    local line=lines[line_index]
    if #line.people==0 then return end
    person_index=math.max(1,math.min(#line.people,person_index or 1))
    local p=line.people[person_index]
    local parent,child
    for i,relative in ipairs(line.people) do
        if p.relation=="biological" and relative.id==p.parent_id then parent=i end
        if not child and relative.relation=="biological" and relative.parent_id==p.id then child=i end
    end
    local h=world.civilization.figures
    local region
    for _,e in ipairs(h.events) do
        if e.lineage_id==line.id and e.figure_id==p.id and (e.kind=="birth" or e.kind=="observed") then
            region=e.region_id
            break
        end
    end
    return {line=line,person=p,person_index=person_index,page_first=person_index-(person_index-1)%M.PAGE_SIZE,
        line_index=line_index,line_count=#lines,parent=parent,child=child,region=region}
end

function M.story(v)
    local p=v.person
    local work=v.line and v.line.reserve
    if work and p.reserve_opened and work.created.person_id==p.id then
        local closing=p.death_year and (" Жизнь заканчивается в "..p.death_year.."-м году.") or ""
        return "В "..p.reserve_opened.."-м году "..p.name.." отделяет часть излишка на случай нехватки еды. Первые припасы берутся из общего запаса."..closing
    elseif work and p.reserve_taken then
        local joined="В "..p.reserve_taken.year.."-м году "..p.name.." берёт на себя запас рода."
        if p.reserve_first_used and p.reserve_first_used.settlement_id==p.reserve_taken.settlement_id then
            local use=p.reserve_first_used
            local elapsed=use.year-p.reserve_taken.year
            local when=elapsed==0 and "В том же году" or elapsed==1 and "Год спустя" or
                elapsed==2 and "Два года спустя" or "В "..use.year.."-м году"
            return joined.." "..when.." поселению не хватает еды, и "..p.name..
                " возвращает часть отложенных припасов в общий запас."
        end
        return joined
    end
    local open
    if p.birth_year then
        open=p.birth_year.."-й год. В роду «"..v.line.name.."» появляется "..p.name.."."
    else
        open=p.first_seen.."-й год. В летописи впервые появляется имя: "..p.name..". Более ранних записей об этой жизни нет."
    end
    if p.death_year then
        return open.." Жизнь заканчивается в "..p.death_year.."-м году."
    elseif p.status=="untraced" then
        return open.." Позже связь с поселением потерялась. Что произошло дальше, Хроника не знает."
    end
    return open
end

return M
