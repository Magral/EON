-- Dated, symbolic compositions. A duty receipt does not say who handled a
-- shipment or how a workshop was furnished, so neither is depicted literally.
local House=require "scripts.house_duties"
local Sites=require "scripts.chronicle_passage_sites"
local Art=require "scripts.chronicle_art"
local M={}

local function retained(w,e)
    if not (w.meta and type(w.meta.year)=="number" and e.year<=w.meta.year
        and w.chronicle and type(w.chronicle.entries)=="table") then return end
    local found
    for _,r in ipairs(w.chronicle.entries) do
        if type(r)=="table" and (r.id==e.id or r.ref==e.ref) then
            if found or r~=e then return end
            found=true
        end
    end
    return found
end
local function site_town(w,e)
    -- Historical sites do not require a surviving town. A contradictory
    -- location for the same stable town ID does prevent a composition.
    local found
    for _,town in ipairs(w.civilization and w.civilization.settlements or {}) do
        if town.id==e.data.town then
            if found or town.region_id~=e.region_id then return false end
            found=true
        end
    end
    return true
end
function M.read(w,document)
    local e=document and document.paid_fact
    local work=House.evidence(e)
    if not work or e.compact_evidence or not w then return end
    if work.family=="craft" then
        local r=document.place and document.place.region
        local map=w.planet and w.planet.map
        if r and r.id==e.region_id and map and map.regions and map.regions[r.id]==r
            and retained(w,e) and site_town(w,e) then
            return {kind="workshop",region=e.region_id,year=e.year}
        end
    else
        local p=Sites.read_paid_exchange(w,e)
        if p then return {kind="delivery",from=p[1],to=p[2],goods=p.goods,year=p.shipment_year} end
    end
end

-- Crisp authored marks at display resolution, not an enlarged small texture.
-- Small fixed number of nodes, no new textures, assets, simulations, or scans
-- per mark. The two optional landscape plates are current place impressions.
function M.draw(self,d,x,y,w,h,ui)
    local C=ui.colors
    local B=ui.box
    local function bar(cx,cy,l,a,ink)
        local node=B(self,cx,cy,l,2,ink)
        if a and node then gui.set_rotation(node,vmath.vector3(0,0,a)) end
    end
    local function end_arrow(cx,cy,ink)
        bar(cx-4,cy+3.5,10,-44,ink)
        bar(cx-4,cy-3.5,10,44,ink)
    end
    local floor=y-h*.5
    local line=y+6
    B(self,x,y,w,h,C.border)
    B(self,x,y,w-2,h-2,C.background)
    if d.kind=="workshop" then
        local reach=math.min(w*.248,118)
        local sx,wx=x-reach,x+reach
        local function plate(cx)
            B(self,cx,line,126,h-23,C.panel_alt)
            B(self,cx,line-14,101,2,C.border)
            B(self,cx,line-16,81,1,C.background)
        end
        plate(sx);plate(wx)
        -- Grouped pieces represent charged stock, not an identified material.
        for i,k in ipairs({{-27,-4,17},{-7,-3,20},{15,-5,18},{-19,9,16},{3,10,19}}) do
            local cx,cy=sx+k[1],line+k[2]
            B(self,cx,cy,k[3],8,i%2==0 and C.season or C.border)
            B(self,cx,cy+4,k[3],2,C.selected)
            B(self,cx+k[3]*.5-2,cy-1,2,5,C.background)
        end
        -- A work surface in side elevation; no actor, tools or specific technology.
        B(self,wx,line+9,69,7,C.accent_dark)
        B(self,wx,line+12,69,2,C.accent)
        B(self,wx-26,line,5,21,C.accent_dark)
        B(self,wx+26,line,5,21,C.accent_dark)
        bar(wx,line-2,50,13,C.border)
        B(self,wx,line-11,58,2,C.accent_dark)
        local span=math.max(24,reach-66)
        bar(x,line,span*2,nil,C.border)
        for i=-1,1 do
            B(self,x+i*11,line,5,5,i==1 and C.selected or C.season)
        end
        end_arrow(x+span,line,C.selected)
        ui.text(self,sx,floor+10,"МЕСТНЫЕ ЗАПАСЫ",.44,C.text)
        ui.text(self,wx,floor+10,"ОСНАЩЕНИЕ МАСТЕРСКОЙ",.44,C.text)
    else
        local reach=w*.334
        local width=w*.310
        local left,right=x-reach,x+reach
        local hh=h-23
        local art={box=B,text=ui.text,colors=C,panorama=true,civic=true,local_climate=true}
        local terrain=ui.habitat or Art.habitat
        if not (terrain(self,d.from.region,left,line,width,hh,art,false)
            and terrain(self,d.to.region,right,line,width,hh,art,false)) then return end
        B(self,left,line-hh*.5,width,2,C.migration)
        B(self,right,line-hh*.5,width,2,C.accent)
        local span=w*.166
        bar(x,line-5,span*2,nil,C.border)
        end_arrow(x+span,line-5,C.migration)
        local food=d.goods=="food"
        local ink=food and C.selected or C.accent
        for i=-1,1 do
            local gx=x+12*i
            if food then
                bar(gx,line+4,11,i*23+90,ink)
                B(self,gx,line+4,5,5,C.season)
                bar(gx-1,line+1,7,i*23+90,ink)
            else
                B(self,gx,line+1,8,7,C.accent_dark)
                B(self,gx,line+4,8,1,ink)
            end
        end
        ui.text(self,x,floor+10,food and "ПИЩА" or "МАТЕРИАЛЫ",.44,ink)
        ui.text(self,left,floor+10,"ИЗ РЕГИОНА "..d.from.region.id,.44,C.text)
        ui.text(self,right,floor+10,"В РЕГИОН "..d.to.region.id,.44,C.text)
    end
    return true
end
return M
