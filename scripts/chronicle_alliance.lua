-- Two actual societies, paid postings, and public dates. The ledger contains
-- neither signatories nor an explanation of what a particular shipment caused.
local Rules=require "scripts.situation_rule_catalog"
local Names=require "scripts.species_names"
local Art=require "scripts.chronicle_art"
local M={}
local function pos(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function pair(x,a,b)
    return x.a_civilization_id==a and x.b_civilization_id==b
        or x.a_civilization_id==b and x.b_civilization_id==a
end
local function exact(entries,e)
    if type(e)~="table" or e.source~="politics" or e.region_id~=0 or not pos(e.id) or not pos(e.year) then return end
    local kept
    for _,x in ipairs(entries) do
        if type(x)=="table" and (x.id==e.id or x.source=="politics" and x.kind==e.kind and x.year==e.year and x.ref==e.ref) then
            if kept or x~=e then return end
            kept=true
        end
    end
    return kept
end
local function native(log,e,a,b)
    local row
    for _,x in ipairs(log) do
        if type(x)=="table" and x.kind==e.kind and x.year==e.year and x.a_id==a and x.b_id==b then
            if row or x.detail~=e.detail then return end
            row=x
        end
    end
    return row
end
local function same(a,b)
    for _,k in ipairs({"treaty","trust_years","attitude","tension","trade_volume"}) do
        if a[k]~=b[k] then return false end
    end
    return true
end
local function locality(w,a)
    local r=w.planet.map.regions[a.region_id]
    return type(r)=="table" and r.id==a.region_id and Art.habitat_region(w,r) or nil
end
local function postings(w,year,a,b)
    local all,ids={},{}
    local function stamp(p)
        local k=("%d/%s/%s/%s"):format(p.year,p.resource,p.from.id,p.to.id)
        if ids[k] then return end
        ids[k]=true
        all[#all+1]=p
        return true
    end
    for _,r in ipairs(w.civilization.politics.trade_routes) do
        if type(r)=="table" and pos(r.year) and r.year<=year and pair(r,a,b) and not r.passage_id then
            for _,p in ipairs(Rules.trade_postings(r)) do
                local x,y=p.actors[1],p.actors[2]
                if not (locality(w,x) and locality(w,y)
                    and stamp({year=p.year,resource=p.resource,from=x,to=y})) then return end
            end
        end
    end
    table.sort(all,function(x,y)
        if x.year~=y.year then return x.year<y.year end
        if x.resource~=y.resource then return x.resource<y.resource end
        if x.from.region_id~=y.from.region_id then return x.from.region_id<y.from.region_id end
        return x.to.region_id<y.to.region_id
    end)
    return all
end
local function nation(w,id,year)
    local name
    for _,v in ipairs(w.civilization.societies) do
        if v.id==id then
            if name or not pos(v.origin_year) or v.origin_year>year then return end
            name=Names.society(w,v)
        end
    end
    return name and (name:gsub("^Общество: ",""))
end
local function recent_peace(h,log,e,a,b)
    local peace,war,p
    for _,x in ipairs(h) do
        if type(x)=="table" and x.source=="politics" and x.ref==e.ref and pos(x.year)
            and x.year<e.year and (x.kind=="peace" or x.kind=="war" or x.kind=="alliance") then
            if p==nil or x.year>p.year then p=x
            elseif x.year==p.year then return end
        end
    end
    if not (p and p.kind=="peace" and p.society_id==a and exact(h,p)
        and native(log,p,a,b) and p.id<e.id) then return end
    peace=p
    for _,x in ipairs(h) do
        if type(x)=="table" and x.id==peace.related_id then
            if war or x.kind~="war" or x.ref~=e.ref or x.society_id~=a or not exact(h,x)
                or x.year>=peace.year or x.id>=peace.id or not native(log,x,a,b) then return end
            war=x
        end
    end
    if not war then return end
    -- Do not skip a newly retained crisis in the native log even if the
    -- matching Chronicle card is missing.
    for _,x in ipairs(log) do
        if type(x)=="table" and x.a_id==a and x.b_id==b and x.year>war.year and x.year<e.year
            and (x.kind=="war" or x.kind=="peace" and x.year~=peace.year or x.kind=="alliance") then return end
    end
    return peace,war
end
-- Only the historical founding of this exact settlement supplies
-- descriptive geography. Current terrain is only for the labelled plate.
local established={ocean="в океане",tundra="в тундре",boreal_forest="в хвойном лесу",
    temperate_forest="в лесу",rainforest="во влажном лесу",grassland="в степи",
    savanna="в саванне",desert="в пустыне",wetland="среди болот",alpine="в высокогорье"}
local function founding_place(w,h,site,before)
    local place,card
    for _,x in ipairs(h) do
        if type(x)=="table" and x.source=="civilization" and x.region_id==site.region_id and pos(x.year) and x.year<before then
            local biome
            if x.kind=="settlement" then
                local p=Rules.observation(x)
                if p and p.rule_id=="settlement_expansion" and p.actors[2].id==site.id and p.site then biome=p.site.biome end
            elseif x.kind=="founding" then
                local p=require("scripts.society_origin").read(x)
                local reader=require "scripts.figures_reader"
                local f=p and reader.founding_target(w,x.id)
                local line=f and reader.lines(w)[f.line_index]
                if f and f.founder and line and line.settlement_id==site.id then biome=p.biome end
            end
            if established[biome] then
                if card then return end
                place,card=established[biome],x
            end
        end
    end
    if not card then return end
    for _,x in ipairs(h) do
        if type(x)=="table" and x.id==card.id and x~=card then return end
    end
    return place
end

local function cargo(p) return p.resource=="food" and "припасы" or "материалы" end
local words={"один","два","три","четыре","пять","шесть","семь","восемь","девять","десять",
    "одиннадцать","двенадцать","тринадцать","четырнадцать","пятнадцать","шестнадцать",
    "семнадцать","восемнадцать","девятнадцать","двадцать"}
local function elapsed(n)
    local decade,last=n%100,n%10
    local suffix=(decade<11 or decade>14) and (last==1 and "год" or last>=2 and last<=4 and "года") or "лет"
    return (words[n] or tostring(n)).." "..suffix
end

function M.read(w,e,proof)
    local h=w and w.chronicle and w.chronicle.entries
    local politics=w and w.civilization and w.civilization.politics
    if not (type(h)=="table" and politics and type(politics.events)=="table" and type(politics.trade_routes)=="table"
        and proof and proof.rule_id=="diplomatic_alliance" and exact(h,e) and e.year<=w.meta.year) then return end
    local a,b=proof.actors[1].id,proof.actors[2].id
    local actual=Rules.autonomous("politics",native(politics.events,e,a,b) or {})
    if not (actual and same(proof.before,actual.before) and same(proof.after,actual.after)) then return end
    local names={nation(w,a,e.year),nation(w,b,e.year)}
    local all=postings(w,e.year,a,b)
    if not (names[1] and names[2] and all and #all>0) then return end
    if names[1]==names[2] then
        local x,y=a:match("(%d+)$"),b:match("(%d+)$")
        if not (x and y and x~=y) then return end
        names={names[1].." №"..x,names[2].." №"..y}
    end
    local function record(title,body,route,mode,peace)
        return {title=title,body=body,route=route,names=names,peace=peace,mode=mode}
    end
    local peace,war=recent_peace(h,politics.events,e,a,b)
    if peace then
        local after
        for _,p in ipairs(all) do
            if p.year>peace.year and p.year<e.year then after=p;break end
        end
        if after then
            local earlier
            for _,p in ipairs(all) do
                if p.year>=war.year then break end
                if p.from.id==after.from.id and p.to.id==after.to.id and p.resource==after.resource
                    and p.from.region_id==after.from.region_id and p.to.region_id==after.to.region_id then earlier=true end
            end
            local elapsed_peace=elapsed(after.year-peace.year)
            local until_alliance=e.year-after.year==1 and "Год спустя" or ("Ещё через "..elapsed(e.year-after.year))
            local origin=founding_place(w,h,after.from,after.year)
            local arrival=origin and ("Из посёлка, основанного %s, %sпришли %s. Их приняли в регионе %d. "):format(
                origin,earlier and "снова " or "",cargo(after),after.to.region_id)
                or ("В посёлке региона %d %sприняли %s из %d-го. "):format(
                    after.to.region_id,earlier and "снова " or "",cargo(after),after.from.region_id)
            return record("После мира",arrival..
                ("С заключения мира прошло %s, но союза ещё не было. %s он появился в летописи."):format(
                    elapsed_peace,until_alliance),after,"peace",peace)
        end
    end
    for i=#all,2,-1 do
        local p=all[i]
        if p.year<e.year and p.year>=e.year-8 then
            for j=i-1,1,-1 do
                local q=all[j]
                if q.year<p.year then break end
                if p.to.id==q.to.id and p.to.region_id==q.to.region_id and p.resource==q.resource
                    and q.from.id~=p.from.id and q.from.region_id~=p.from.region_id then
                    local until_alliance=e.year-p.year==1 and "Год спустя" or ("Через "..elapsed(e.year-p.year))
                    local origin=founding_place(w,h,p.to,p.year)
                    local lead=origin and ("К посёлку, основанному %s, сходились два пути поставок. "):format(origin)
                        or ("К посёлку региона %d сходились два пути поставок. "):format(p.to.region_id)
                    return record("Поставки с двух сторон",lead..
                        ("За один год туда поступили %s и из %d-го региона, и из %d-го. %s два общества заключили союз."):format(
                            cargo(p),q.from.region_id,p.from.region_id,until_alliance),p,"two_origins")
                end
            end
        end
    end
    for i=#all,2,-1 do
        local p=all[i]
        if p.year<e.year and p.year>=e.year-8 then
            for j=i-1,1,-1 do
                local q=all[j]
                if q.year<e.year-8 then break end
                if q.year<p.year and p.from.id==q.from.id and p.to.id==q.to.id and p.resource==q.resource
                    and p.from.region_id==q.from.region_id and p.to.region_id==q.to.region_id then
                    local back=p.year==q.year+1 and "год назад" or (elapsed(p.year-q.year).." назад")
                    return record("Годы одного маршрута",
                        ("В регион %d опять пришли %s из %d-го. Оттуда же их получали %s. "..
                         "Когда два общества заключили союз, в летописи уже были записи об обмене между этими посёлками."):format(
                            p.to.region_id,cargo(p),p.from.region_id,back),p,"same_route")
                end
            end
        end
    end
end

function M.draw(s,x,y,w,h,story,u)
    local r=story.route
    local a,b=locality(s.world,r.from),locality(s.world,r.to)
    if not (a and b and w>=309 and h>=250) then return end
    local C=u.colors
    local top=y+h*.5
    local cell=(w-31)*.5
    local dx=(cell+9)*.5
    local paint=u.habitat or Art.habitat
    local frame={box=u.box,text=u.text,colors=C,panorama=true,local_climate=true}
    u.box(s,x,y,w,h,C.panel_alt)
    u.box(s,x,top-5,w-12,2,C.accent)
    u.text(s,x,top-23,"ДВА ОБЩЕСТВА  ·  СОЮЗ",.53,C.accent)
    u.text(s,x,top-43,story.names[1].."  /  "..story.names[2],.54,C.text)
    u.text(s,x,top-68,("ОДНА ИЗ ПОСТАВОК  ·  %d ГОД  ·  %s"):format(r.year,
        r.resource=="food" and "ПРИПАСЫ" or "МАТЕРИАЛЫ"),.49,C.selected)
    local cy=top-153
    if a.biome==b.biome then
        -- Similar shores do not need two interchangeable illustrations.
        -- Geographical truth goes in the recorded arrow, not a second plate.
        paint(s,b,x,cy,w-22,124,frame,false)
        u.text(s,x,top-232,("ИЗ РЕГИОНА %d  →  В РЕГИОН %d"):format(r.from.region_id,r.to.region_id),.51,C.text)
        u.text(s,x,top-263,("РЕГИОН %d СЕЙЧАС  ·  НЕ СНИМОК СОБЫТИЯ"):format(b.id),.42,C.muted)
    else
        u.box(s,x-dx,cy,cell+2,126,C.border)
        u.box(s,x+dx,cy,cell+2,126,C.border)
        paint(s,a,x-dx,cy,cell,124,frame,false)
        paint(s,b,x+dx,cy,cell,124,frame,false)
        u.text(s,x-dx,top-234,"ИЗ РЕГИОНА "..r.from.region_id,.51,C.text)
        u.text(s,x+dx,top-234,"В РЕГИОН "..r.to.region_id,.51,C.text)
        u.text(s,x,top-263,"ТЕКУЩАЯ МЕСТНОСТЬ  ·  НЕ СНИМОК СОБЫТИЯ",.42,C.muted)
    end
    return true
end
return M
