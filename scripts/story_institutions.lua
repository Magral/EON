-- The school and the university are real upgrades in Science.step. Older
-- records carry only a sector; this reader never uses the current occupant
-- of that sector to supply a missing identity.
local M={}
local fields={energy="энергетикой",engineering="инженерией",biology="биологией",
    information="способами передачи знаний"}
local function positive(n) return type(n)=="number" and n>0 and n<math.huge end
local function read(e)
    local i=e.institution
    if not (e.domain=="science" and i and type(i.settlement)=="string" and i.settlement~=""
        and positive(e.year) and positive(e.region_id) and positive(i.paid)
        and type(e.civilization_id)=="string") then return end
    if not (e.kind=="school" and i.from==0 and i.to==1
        or e.kind=="university" and i.from==1 and i.to==2) then return end
    return {kind=e.kind,id="institution/"..e.kind.."/"..e.year.."/"..i.settlement,
        settlement=i.settlement,region=e.region_id,society=e.civilization_id,year=e.year,
        paid=i.paid,field=positive(i.work) and fields[i.field] and i.field or nil}
end
function M.pages(events)
    local schools,pages={},{}
    for _,e in ipairs(events or {}) do
        local row=read(e)
        if row then
            local subject=row.kind=="school" and "научная школа" or "университет"
            local verb=row.kind=="school" and "открылась" or "появился"
            local key=row.society.."/"..row.settlement
            local branch=schools[key]
            if row.kind=="school" then
                schools[key]=row
            elseif branch and branch.year<row.year and branch.region==row.region then
                row.school=branch
            end
            local f={id=row.id,where=row.region,year=row.year,subject=row.settlement,institution=row,
                participants={{id=row.settlement}},acts={{subject=subject,verb=verb}}}
            local c={id=row.id,year=row.year,region=row.region,observation=f,before={},after={},
                was=row.kind=="school" and "Без научной школы" or "Научная школа",
                now=row.kind=="school" and "Научная школа" or "Университет"}
            pages[#pages+1]=c
        end
    end
    return pages
end

function M.render(e)
    if e.kind=="school" then
        local body="В посёлке открылась научная школа. На её открытие жители выделили часть запаса материалов."
        if fields[e.field] then body=body.." В тот же год здесь занялись "..fields[e.field].."." end
        return "Научная школа",body
    end
    local school=e.school
    local body=school and ("Научную школу в этом посёлке открыли в "..school.year.." году. Теперь она стала университетом.")
        or "В посёлке уже действовала научная школа. Теперь она стала университетом."
    if fields[e.field] and school and fields[school.field] and school.field~=e.field then
        return "От школы к университету",body,"В год открытия школы здесь занимались "..fields[school.field]
            ..". В год перехода к университету работали уже над другой темой: "..fields[e.field].."."
    end
    if fields[e.field] then body=body.." В год перехода к университету здесь занимались "..fields[e.field].."." end
    return "От школы к университету",body
end
return M

