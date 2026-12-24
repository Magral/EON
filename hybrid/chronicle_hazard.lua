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
function M.draw(self,x,y,w,h,d,ui)
    local footer=18
    local u=M.recipe(d,w/(h-footer))
    if not u then return end
    local node=ui.box(self,x,y+footer*.5,w,h-footer,vmath.vector4(1,1,1,1))
    gui.set_material(node,"chronicle_hazard")
    gui.set(node,"hazard_view",vmath.vector4(u[1],u[2],u[3],u[4]))
    ui.box(self,x,y-h*.5+footer*.5,w,footer,ui.colors.panel_alt)
    ui.text(self,x,y-h*.5+footer*.5,"ИЛЛЮСТРАЦИЯ ЯВЛЕНИЯ",.40,ui.colors.muted)
    return true
end
return M
