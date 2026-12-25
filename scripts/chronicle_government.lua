-- Two records of the same polity, not a hereditary link between named people.
-- Both chronological journals must agree. Neither today's ruler, tax rate,
-- settlements nor culture is evidence for one of these historical transitions.
local Names=require "scripts.species_names"
local M={}
local council,city="Совет старейшин","Город-государство"
local republic,crown="Городская республика","Наследственная монархия"
local forms={["Племенной совет"]=true,[council]=true,[city]=true,[republic]=true,[crown]=true}
local function pos(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
-- Display only. A long lineage name must not push the next action off the
-- reading panel. Match evidence against the complete saved name and ID.
local function compact_name(name,id)
    local glyphs="[%z\1-\127\194-\244][\128-\191]*"
    local function take(s,n)
        local at,chars=0,{}
        for c in s:gmatch(glyphs) do
            at=at+1
            if at>n then return table.concat(chars).."…",true end
            chars[#chars+1]=c
        end
        return s,false
    end
    local _,long=take(name,24)
    if not long then return name end
    local base=name:gsub("^Общество: ",""):match("^(.-) · преемник %d+") or name:gsub("^Общество: ","")
    local code=id:match("^civilization_(%d+)$")
    if code and #code<=8 then return take(base,math.min(14,20-#code)).." №"..code end
    return (take(base,23))
end
local function transition(detail)
    if type(detail)~="string" then return end
    local a,b=detail:match("^(.-) → (.+)$")
    if forms[a] and forms[b] and a~=b then return a,b end
end
local function interval(n)
    local d,t=n%10,n%100
    return n..(t>=11 and t<=14 and " лет" or d==1 and " год" or d>=2 and d<=4 and " года" or " лет")
end
local function resolve(w,e)
    if type(e)~="table" or e.source~="politics" or e.kind~="government" or not pos(e.id)
       or not pos(e.year) or e.region_id~=0 or type(e.society_id)~="string" or e.society_id==""
       or e.ref~=e.society_id.."|" or not (w and w.meta and pos(w.meta.year) and w.meta.year>=e.year) then return end
    local entries=w.chronicle and w.chronicle.entries
    local native=w.civilization and w.civilization.politics and w.civilization.politics.events
    if type(entries)~="table" or type(native)~="table" then return end
    local a,b=transition(e.detail)
    if not (a==council and b==city or a==city and (b==republic or b==crown)
        or a==republic and b==crown) then return end
    local id=e.society_id
    -- Keep the same society label as the original detail view; do not identify
    -- the individual ruler or join polities by their display names.
    local who,owner
    for _,v in ipairs(w.civilization.societies or {}) do
        if v.id==id then
            if who or not pos(v.origin_year) or v.origin_year>e.year or e.subject_name~=v.name then return end
            who,owner=Names.society(w,v),v
            if type(who)~="string" or who=="" then return end
        end
    end
    if not who then return end
    local prefix=compact_name(who,id).." · "
    local taken,duplicate,notes,rows={},{},{},{}
    for _,x in ipairs(entries) do
        if type(x)=="table" then
            if pos(x.id) then if taken[x.id] then duplicate[x.id]=true end;taken[x.id]=true end
            if x.source=="politics" and x.kind=="government" and (x.society_id==id or x.ref==id.."|") then
                if x.society_id~=id or x.ref~=id.."|" or x.region_id~=0 or not pos(x.id) or not pos(x.year)
                    or x.year>w.meta.year or notes[x.year] then return end
                notes[x.year]=x
            end
        end
    end
    for _,x in ipairs(native) do
        if type(x)=="table" and x.a_id==id and x.kind=="government" then
            if x.b_id~="" or not pos(x.year) or x.year>w.meta.year or rows[x.year] then return end
            rows[x.year]=x
        end
    end
    local function verified(y)
        local x=notes[y]
        -- Both ends must be complete historical records of this same polity.
        -- Do not let a valid selected page authenticate a contradictory linked
        -- page (or a legacy row with no identifying label) in either direction.
        if not (x and rows[y] and y>=owner.origin_year and x.subject_name==owner.name
            and type(x.subject_name)=="string" and x.subject_name~="" and x.detail==rows[y].detail
            and not duplicate[x.id]) then return end
        return x
    end
    if verified(e.year)~=e then return end
    local function adjacent(d)
        local y
        for _,list in ipairs({rows,notes}) do
            for k in pairs(list) do
                if (k-e.year)*d>0 and (not y or (k-y)*d<0) then y=k end
            end
        end
        if not y then return end
        local x=verified(y)
        if not x or (x.id-e.id)*d<=0 then return end
        local before,after=transition(x.detail)
        if not before or (d>0 and before~=b) or (d<0 and after~=a) then return end
        return x,before,after
    end
    return prefix,a,b,adjacent
end
-- A dated scene may use the previous change, never the next one.
function M.past(w,e)
    local prefix,a,b,adjacent=resolve(w,e);if not prefix then return end
    local prev,from=adjacent(-1)
    if prev then return {label=prefix:sub(1,-5):gsub("^Общество: ",""),prior=prev,from=from,was=a,now=b} end
end
function M.read(w,e)
    local prefix,a,b,adjacent=resolve(w,e);if not prefix then return end
    local function end_of_city(form,year)
        if form==crown then return ("В %d-м право на престол стало наследственным."):format(year)
        elseif form==republic then return ("В %d-м эта же община стала городской республикой."):format(year) end
    end
    if b==city then
        local next,_,form=adjacent(1)
        local endline=next and end_of_city(form,next.year)
        if endline then
            return prefix..("Совет старейшин уступил место городу-государству. %s"):format(endline)
        end
    else
        local prior,from=adjacent(-1)
        if not prior then return end
        local gap=interval(e.year-prior.year)
        if a==city and from==council then
            local line=b==crown and "Прежде власть принадлежала совету старейшин. Его сменил город-государство, а через %s право на престол стало наследственным."
                or "После совета старейшин община прожила %s как город-государство. Теперь она стала республикой."
            return prefix..line:format(gap)
        elseif a==republic and b==crown and from==city then
            return prefix..("В %d-м город стал республикой. Через %s порядок сменился вновь: право на престол стало наследственным."):format(prior.year,gap)
        end
    end
end
return M
