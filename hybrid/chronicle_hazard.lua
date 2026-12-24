-- Chapter headings, not photographs of a place. Never read today's biome,
-- population, weather, local terrain or buildings to paint a past event.
local M={}
local kinds={heatwave=1,drought=2,cold_snap=3,flood=4,wildfire=5,storm=6,volcanic_winter=7}
function M.recipe(d,aspect)
    local mode=d and d.confirmed and kinds[d.hazard_kind]
    if not mode or not d.native_id or not d.incident_year or not d.strength then return end
    local phase=((d.native_id%257)*67+(d.incident_year%257)*43)%257
    return {phase/257,mode,aspect,d.strength}
end
function M.draw(self,x,y,w,h,d,ui,caption)
    local footer=18
    local u=M.recipe(d,w/(h-footer))
    if not u then return end
    local node=ui.box(self,x,y+footer*.5,w,h-footer,vmath.vector4(1,1,1,1))
    gui.set_material(node,"chronicle_hazard")
    gui.set(node,"hazard_view",vmath.vector4(u[1],u[2],u[3],u[4]))
    ui.box(self,x,y-h*.5+footer*.5,w,footer,ui.colors.panel_alt)
    ui.text(self,x,y-h*.5+footer*.5,caption or "ИЛЛЮСТРАЦИЯ ЯВЛЕНИЯ",caption and .46 or .40,ui.colors.muted)
    return true
end
-- A large chapter is an illustrated page, not a larger analytical grid.
-- The drawing above is still only a reconstruction of a kind of event.
-- The geographically exact cells are a separate archived footprint, with
-- no attempt to locate the painted sky, trees or mountains on that map.
function M.draw_detail(self,x,y,w,h,d,ui)
    if not (w>=310 and h>=250 and d and d.confirmed and M.recipe(d,1)) then return end
    local B,T,C=ui.box,ui.text,ui.colors
    local bottom=y-h*.5
    local band=math.min(119,h*.42)
    local art_h=h-band-3
    local grid=d.grid
    if not M.draw(self,x,bottom+band+3+art_h*.5,w,art_h,d,ui,
        "РЕКОНСТРУКЦИЯ ЯВЛЕНИЯ · МЕСТНОСТЬ УСЛОВНА") then return end
    B(self,x,bottom+band*.5,w,band,C.panel_alt)
    B(self,x,bottom+band,w,1,C.border)
    local gx=x-w*.255
    local tx=x+w*.245
    if grid then
        -- Draw all and only the recorded grid points, in their original
        -- coordinate system. Never reconstruct missing cells on this map.
        local cell=math.min(w*.45/grid.width,(band-35)/grid.height)
        local rw,rh=cell*grid.width,cell*grid.height
        local gy=bottom+16+rh*.5
        local left,top=gx-rw*.5,gy+rh*.5
        T(self,gx,bottom+band-11,"ГЕОГРАФИЯ ЗАПИСИ",.45,C.accent)
        B(self,gx,gy,rw,rh,C.background)
        for i=0,grid.width do B(self,left+i*cell,gy,1,rh,C.border) end
        for i=0,grid.height do B(self,gx,top-i*cell,rw,1,C.border) end
        for _,r in ipairs(grid.points) do
            B(self,left+(r.x-.5)*cell,top-(r.y-.5)*cell,cell-1,cell-1,C.season)
        end
        T(self,gx,bottom+8,"ТОЧНЫЙ ОТПЕЧАТОК",.40,C.muted)
    else
        T(self,gx,bottom+band-11,"ГЕОГРАФИЯ ЗАПИСИ",.45,C.accent)
        T(self,gx,bottom+band*.53,"КООРДИНАТЫ",.48,C.muted)
        T(self,gx,bottom+band*.37,"НЕ СОХРАНИЛИСЬ",.48,C.muted)
    end
    B(self,x,bottom+band*.5,1,band-14,C.border)
    T(self,tx,bottom+band-11,"ПОСЛЕДСТВИЯ БЕДСТВИЯ",.45,C.accent)
    T(self,tx,bottom+band-32,"ОТМЕЧЕННЫЕ РЕГИОНЫ",.44,C.muted)
    T(self,tx,bottom+band-51,tostring(d.region_count),.84,C.selected)
    T(self,tx,bottom+band-77,"ИНТЕНСИВНОСТЬ (0–1)",.44,C.muted)
    T(self,tx,bottom+band-94,d.intensity,.69,C.selected)
    return true
end
return M
