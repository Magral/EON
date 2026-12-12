local M = {}

M.WIDTH = 320
M.HEIGHT = 176

-- Only the active full-resolution globe retains seed-dependent noise fields.
-- Archive thumbnails and custom grids never replace this bounded cache.
local globe_noise

local function clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function M.sea_ice_strength(region)
    if region.biome ~= "ocean" then return 0 end
    -- Mean climate matches the globe's refresh cadence. Seasonal snapshots
    -- can change without invalidating the cached raster.
    local temperature = region.climate_mean_temperature or region.temperature or .55
    return clamp((.41 - temperature) * 7.1, 0, 1)
end

local function noise_sample(ix, iy, salt)
    local hash = (ix * 374761 + iy * 668265 + salt) % 65521
    return ((hash * (hash + 7919)) % 65521) / 65521
end

local function smooth_noise(x, y, salt, with_slope)
    local gx, gy = math.floor(x / 8), math.floor(y / 8)
    local tx, ty = (x / 8) - gx, (y / 8) - gy
    local raw_x, raw_y = tx, ty
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)

    local nw, ne = noise_sample(gx, gy, salt), noise_sample(gx + 1, gy, salt)
    local sw, se = noise_sample(gx, gy + 1, salt), noise_sample(gx + 1, gy + 1, salt)
    local a = nw * (1 - tx) + ne * tx
    local b = sw * (1 - tx) + se * tx
    local value = a * (1 - ty) + b * ty
    if not with_slope then return value end

    local dx = ((ne - nw) * (1 - ty) + (se - sw) * ty) * raw_x * (1 - raw_x)
    local dy = (b - a) * raw_y * (1 - raw_y)
    return value, dx - dy
end

-- Angular pack-ice plates in the detailed orbital scene. Distances to
-- the two closest locally seeded floes create branching leads, not rings.
local function ice_plate(x,y,salt)
    local gx,gy=math.floor(x),math.floor(y)
    local first,second,grain=10,10,.5
    for j=gy-1,gy+1 do
        for i=gx-1,gx+1 do
            local mark=noise_sample(i,j,salt)
            local dx=x-i-.5-(mark-.5)*.49
            local dy=y-j-.5-(noise_sample(i,j,salt+1801)-.5)*.49
            local d=dx*dx+dy*dy
            if d<first then
                first,second,grain=d,first,mark
            elseif d<second then
                second=d
            end
        end
    end
    return clamp(1-(second-first)*8.8,0,1),grain
end

-- Warped ridges carry stress through a field of close-packed ice.
-- Snow buries most cracks in thick pack; margin breakup exposes blue leads.
local function orbital_pack(x,y,terrain,detail,fine,freezing,shore_salt,detail_salt)
    local drift=smooth_noise(x*.52+y*.18,y*.81-x*.29,shore_salt+18181)-.5
    local cross=smooth_noise(x*1.63-y*.66,y*1.26+x*.54,detail_salt+7613)-.5
    local u=x*.26+y*.13+(terrain-.5)*3.2+drift*4.8+cross*.67
    local v=y*.23-x*.12+(detail-.5)*1.3-drift*2.7+cross*.88
    local edge,age=ice_plate(u,v,shore_salt+8219)
    local pressure=smooth_noise(x*1.48+y*1.37+drift*4.1,
        y*3.76-x*.63+cross*5.7,detail_salt+8221)
    -- At the ice-water boundary drift opens broad leads across multiple
    -- floes. The old uniform alpha made the whole edge look like one shelf.
    -- Dense ice near the pole stays coherent, while the margin breaks up.
    local pack=clamp((freezing-.53)*2.8,0,1)
    local surge=smooth_noise(x*.39-y*.19+drift*4.1,y*.63+x*.13+cross*1.9,shore_salt+24113)
    local open=clamp((.56-surge+drift*.61-cross*.32)*2.65,0,1)
    local stress=clamp((pressure-.34)*2.56+edge*.49,0,1)
    local snow=clamp(.15+(freezing-.53)*1.48+terrain*.21+cross*.30,0,1)
    local lead=edge*edge*stress*(1-snow*.73)
    local polynya=open*clamp((1-pack)*1.47,0,1)
    local breakwater=(age-.5)*(.08+.21*polynya)
    local margin=clamp((freezing-.54+(terrain-.5)*.24+drift*.25+fine*.068
        -(open-.40)*.20*(1-pack)+breakwater)*4.3,0,.94)
    local ridge=clamp((pressure-.52)*2.1,0,1)*clamp(.90-edge*.67,0,1)
    local wash=clamp((surge-.32)*1.46,0,.72)*polynya
    local tint=.63+snow*.17+(age-.5)*.061+(detail-.5)*.048+ridge*.10
    return margin*(1-lead*.70)*(1-polynya*.66),
        tint-.125-lead*.21-wash*.28,tint-.043-lead*.09-wash*.16,tint+.071+lead*.031-wash*.061
end

local function byte(value)
    if value <= 0 then return 0 end
    if value >= 1 then return 255 end
    return math.floor(value * 255 + 0.5)
end

-- Exact renderer input for paused map reuse. In normal play the surface
-- keeps its existing refresh cadence. Values use round-trip precision.
function M.surface_signature(regions, colors, ocean, biome_layer, geography_context)
    local f = string.format
    local samples = {f("%.17g:%.17g:%.17g",ocean.r,ocean.g,ocean.b)}
    for i, color in ipairs(colors) do
        local r = regions[i]
        local rgb = f("%.17g:%.17g:%.17g",color.r,color.g,color.b)
        local coast = r.biome == "ocean" and "o" or "l"
        if biome_layer then
            local temperature = r.temperature or .55
            samples[i+1] = rgb .. coast .. f("%.17g:%.17g:%.17g:%.17g:%.17g",
                r.elevation or .55,temperature,r.moisture or .55,r.biomass or 0,
                r.climate_mean_temperature or temperature)
        elseif geography_context then
            samples[i+1] = rgb .. coast
        else
            samples[i+1] = rgb
        end
    end
    return table.concat(samples,";")
end

-- Plant each massif on real high ground. A spine points towards the highest
-- neighbouring land; the other, shorter arm descends away from the crown.
-- Use a compact 16x8 spatial index so orbit pixels see only nearby faces.
local function mountain_spines(elevations, land, columns, rows, salt)
    local bins = {}
    local function id(x,y) return (y-1)*columns+(x-1)%columns+1 end
    for y=1,rows do
        for x=1,columns do
            local i=id(x,y)
            local high=elevations[i]
            if land[i]>0 and high>.52 then
                local anchor,ex,ey=0,0,0
                for yy=math.max(1,y-1),math.min(rows,y+1) do
                    for xx=x-1,x+1 do
                        if xx~=x or yy~=y then
                            local j=id(xx,yy)
                            local weight=elevations[j]*land[j]-
                                ((xx~=x and yy~=y) and .029 or 0)
                            if weight>anchor then anchor,ex,ey=weight,xx-x,yy-y end
                        end
                    end
                end
                if anchor>.39 then
                    local h=noise_sample(x+137,y-31,salt)
                    local k=noise_sample(x-27,y+81,salt+17391)
                    local inv=1/math.sqrt(ex*ex+ey*ey)
                    local ox,oy=x+(h-.5)*.24,y+(k-.5)*.22
                    local twist=(k-.5)*.49
                    local tx,ty=ex*inv-ey*inv*twist,ey*inv+ex*inv*twist
                    local norm=1/math.sqrt(tx*tx+ty*ty)
                    local dx,dy=tx*norm,ty*norm
                    local a={x=ox,y=oy,dx=dx,dy=dy,
                        length=.50+anchor*.53,width=.20+.18*k,
                        gain=clamp((high-.50)*3.1,.07,1),
                        turn=(h-.5)*.60,spur=(k<.5 and -1 or 1),light=clamp(.65*dy-.75*dx,-1,1)}
                    for by=math.max(0,y-2),math.min(rows,y+1) do
                        for bx=x-2,x+1 do
                            local slot=by*columns+bx%columns
                            if not bins[slot] then bins[slot]={} end
                            local cell=bins[slot]
                            cell[#cell+1]=a
                        end
                    end
                end
            end
        end
    end
    return bins
end

local function mountain_face(spines,x,y,columns,terrain,detail,striae)
    local top,shade,fold,cast=0,0,0,0
    if spines then
        for i=1,#spines do
            local a=spines[i]
            local dx=x-a.x
            if dx>columns*.5 then dx=dx-columns elseif dx< -columns*.5 then dx=dx+columns end
            local dy=y-a.y
            local along=(dx*a.dx+dy*a.dy)/a.length
            if along>-.69 and along<1.10 then
                local run=along<0 and -along/.69 or along*.91
                local taper=1-run*run
                local cross=dy*a.dx-dx*a.dy+a.turn*along*(along-.48)+(detail-.5)*.13
                local width=a.width*(.24+.76*taper)*(.79+striae*.36)
                local facet=clamp(1-math.abs(cross)/width,0,1)
                -- Shadows fall to one side of the massif and widen down
                -- the flanks. Fade to the floor before the next valley.
                local shadow_cross=cross*a.light
                if shadow_cross<0 and shadow_cross>-width*.94 then
                    local projection=clamp(1+shadow_cross/(width*.94),0,1)
                    cast=math.max(cast,projection*taper*a.gain*math.abs(a.light))
                end
                -- One shorter spur leaves the same massif, lowering into
                -- the valley. It is not a second parallel painted line.
                if along>-.48 and along<.34 then
                    local branch=cross-a.spur*(.34-along)*.41
                    local branch_width=width*.69
                    local branch_face=clamp(1-math.abs(branch)/branch_width,0,1)
                        *clamp((along+.48)*2.1,0,.72)
                    if branch_face>facet then facet,cross,width=branch_face,branch,branch_width end
                end
                local profile=(.53+terrain*.22+striae*.34)
                local height=a.gain*taper*facet*profile
                if height>top then
                    top=height
                    -- The light changes across the spine rather than
                    -- following its outline as a thick uniform stripe.
                    local fall=clamp(cross/(width*.25),-1,1)
                    shade=fall*a.light*taper*math.sqrt(facet)*(.64+.36*striae)
                    fold=taper*(1-facet)*(.26+striae*.64)
                end
            end
        end
    end
    return top,shade,math.max(fold,cast*.90)
end

-- Colors use normalized r/g/b fields. Rows in the source map are indexed from north to south.
-- Paint between actual land and sea cells; never replace the world mask.
-- The low-frequency indentation sets visible bays and capes. High rock
-- and incised land get narrow side arms, not the broad coves of low flats.
-- Coast color, height and water strokes use the same zero crossing.
local function orbital_shoreline(x,y,cover,broad,fine,east,south,salt,height,incision)
    local threshold=.5+broad+fine*.16
    local distance=math.abs(cover-threshold)
    if distance>=.253 then return threshold end
    local magnitude=math.abs(east)+math.abs(south)
    local strength=clamp(magnitude,0,1)*clamp((.253-distance)*8.8,0,1)
    local length=math.sqrt(east*east+south*south)
    if length<.001 then return threshold end
    local nx,ny=east/length,-south/length
    local tangent=x*ny-y*nx
    local normal=x*nx+y*ny
    local escarpment=clamp(((height or .50)-.43)*3.3,0,1)
    local ravines=incision or 0
    local warp=smooth_noise(x*.52+y*.17,y*.59-x*.14,salt+11279)-.5
    -- Slow coastline departures create a cape or a bay as one coherent
    -- shape. Smaller broken inlets run into the local escarpment rather
    -- than repeating perpendicular teeth down the entire coast.
    local shelf=smooth_noise(x*.28+y*.17+warp*1.6,y*.26-x*.19,salt+16811)
    local headland=smooth_noise(x*.59+y*.31+broad*4.8,y*.56-x*.16+warp*1.8,salt+18091)
    local strike=smooth_noise(tangent*1.83+warp*3.1,normal*.76+fine*1.6,salt+41993)
    local inlet=clamp(1-math.abs(strike-.54+warp*.18)*5.5,0,1)
        *clamp((headland-.36)*3.15,0,1)*clamp((.36+ravines)*1.70,0,1)
    -- The coastline should read at screen scale before any fine
    -- detail appears. A warped coastal axis separates long promontories
    -- from connected coves. Where water cuts a high escarpment it can
    -- follow an oblique fracture instead of making short round notches.
    local reach=smooth_noise(x*.142+y*.091+warp*.96,
        y*.157-x*.074+broad*1.17,salt+73817)
    local bedding=smooth_noise(tangent*.48+warp*2.7,
        normal*.21+(headland-.5)*1.57,salt+68113)
    local foreland=clamp((reach*.78+shelf*.34-.46)*2.65,0,1)
    local cove=clamp((.55-reach*.85-shelf*.24)*2.77,0,1)
    local point=clamp((bedding+(headland-.5)*.24-.35)*2.17,0,1)
    local inlet_axis=bedding+(headland-.5)*.64+(warp-.13)*.17
    local neck=clamp(1-math.abs(inlet_axis-.43)*5.8,0,1)
    local fault=neck*escarpment*clamp((.44+ravines)*1.40,0,1)*(.35+.65*cove)
    local banks=cove*(.142+.14*(1-escarpment))-foreland*(.116+point*.086)
    local branches=(headland-.48)*.061+inlet*escarpment*.043
        +(strike-.5)*(.013+escarpment*.028)
    local relief=clamp(banks+fault*.148+branches,-.22,.25)
    -- Preserve the region interiors and the simulation's coast crossing.
    -- The artwork bends only the transition between nearby land/sea cells.
    return threshold+relief*strength
end

-- Small periodic heightfield for the painted orbital view. Start from the
-- exact geographical cells. Build connected ridges/gullies before shading
-- so changing the pigment does not change the terrain or its shadows.
local function relief_sample(atlas,index,u,v)
    local n=atlas.width
    local x,y=clamp(u,0,1)*(n-1),clamp(v,0,1)*(n-1)
    local ix,iy=math.floor(x),math.floor(y)
    local tx,ty=x-ix,y-iy
    local j=index*n*n+iy*n+ix+1
    local jx=j+(ix<n-1 and 1 or 0)
    local dy=iy<n-1 and n or 0
    local pixels=atlas.tones
    local a,b,c,d=pixels:byte(j),pixels:byte(jx),pixels:byte(j+dy),pixels:byte(jx+dy)
    return ((a+(b-a)*tx)*(1-ty)+(c+(d-c)*tx)*ty-128)/128
end

local function sculpt_orbital(regions,land,elevations,seed,checkpoint,atlas)
    local w,h=288,144
    local heights,forms,shade,cuts,shelves,faces,stone_beds,bed_edges={},{},{},{},{},{},{},{}
    local salt=(seed+6421)*144269
    local authored,fault_high,fault_low={},{},{}
    local function noise(x,y,period,k)
        local ix,iy=math.floor(x),math.floor(y)
        local u,v=x-ix,y-iy
        u,v=u*u*(3-2*u),v*v*(3-2*v)
        local a,b=ix%period,(ix+1)%period
        local nw,ne=noise_sample(a,iy,k),noise_sample(b,iy,k)
        local sw,se=noise_sample(a,iy+1,k),noise_sample(b,iy+1,k)
        return (nw+(ne-nw)*u)*(1-v)+(sw+(se-sw)*u)*v
    end
    -- Pick the anchors from the real inland highlands, not a second map.
    -- A ridge system has its own direction, breadth and climate-dependent
    -- erosion. Spread systems between highlands instead of painting a grid.
    local function step_x(x)
        return (x+.5)%1-.5
    end
    local candidates,bastions={},{}
    for r=1,6 do
        for c=0,15 do
            local i=r*16+c+1
            if land[i]>.8 and elevations[i]>.47 then
                local elev=elevations[i]
                local west,east=r*16+(c-1)%16+1,r*16+(c+1)%16+1
                local north,south=i-16,i+16
                local shelter=(land[west]+land[east]+land[north]+land[south])*.25
                local grade_x=(elevations[east]-elevations[west])*.62
                local grade_y=(elevations[south]-elevations[north])*.62
                local angle=math.atan2 and math.atan2(grade_x,-grade_y) or
                    (grade_y~=0 and math.atan(-grade_x/grade_y) or math.pi*.5)
                local wobble=noise_sample(c,r,salt+905)
                candidates[#candidates+1]={i=i,x=(c+.5+(wobble-.5)*.49)/16,
                    y=(r+.5+(noise_sample(c,r,salt+491)-.5)*.52)/8,
                    score=elev*.66+shelter*.25+wobble*.15,
                    angle=angle+(wobble-.5)*1.16,
                    elev=elev,wet=regions[i].moisture or .55,
                    temperature=regions[i].climate_mean_temperature or regions[i].temperature or .55,
                    streak=noise_sample(c,r,salt+9377)}
            end
        end
    end
    table.sort(candidates,function(a,b)
        return a.score==b.score and a.i<b.i or a.score>b.score
    end)
    for _,c in ipairs(candidates) do
        local distinct=true
        for _,p in ipairs(bastions) do
            local dx,dy=step_x(c.x-p.x),c.y-p.y
            if dx*dx+(dy*.88)^2<.0144 then distinct=false;break end
        end
        if distinct then
            c.cos,c.sin=math.cos(c.angle),math.sin(c.angle)
            c.length=.115+c.elev*.045
            c.breadth=.037+(1-c.wet)*.029
            -- Climate and the regional strike choose a relief family,
            -- never the screenshot, world number, or current selection.
            c.family=c.temperature<.38 and 3 or c.wet<.40 and 1 or c.streak<.35 and 2 or 0
            c.mirror=c.streak<.49 and -1 or 1
            bastions[#bastions+1]=c
            if #bastions==10 then break end
        end
    end
    for py=0,h-1 do
        local v=(py+.5)/h
        local gy=.5+v*8
        local row=math.floor(gy)
        local ty=gy-row
        local n=(clamp(row,1,8)-1)*16
        local s=(clamp(row+1,1,8)-1)*16
        for px=0,w-1 do
            local u=(px+.5)/w
            local gx=.5+u*16
            local col=math.floor(gx)
            local tx=gx-col
            local a,b,c,d=n+(col-1)%16+1,n+col%16+1,s+(col-1)%16+1,s+col%16+1
            local fa,fb,fc,fd=(1-tx)*(1-ty),tx*(1-ty),(1-tx)*ty,tx*ty
            local cover=land[a]*fa+land[b]*fb+land[c]*fc+land[d]*fd
            local i=py*w+px+1
            -- A continuum from the ocean basin through shelf to mountains.
            -- It drives light and materials; it cannot move simulation cells.
            local shore=clamp(cover*1.22,0,1)
            shore=shore*shore*(3-2*shore)
            local base=cover>.01 and (elevations[a]*fa+elevations[b]*fb+elevations[c]*fc+elevations[d]*fd)/cover or .28
            local wet=(regions[a].moisture or .55)*fa+(regions[b].moisture or .55)*fb
                +(regions[c].moisture or .55)*fc+(regions[d].moisture or .55)*fd
            local tectonic=noise(u*8+v*2.7,v*7.0,8,salt+3197)
            local uplift=clamp((base-.36)*2.1,0,1)*shore
            local basin=clamp((tectonic-.26)*1.6,0,1)
            local mass=uplift*(.29+basin*.80)
            -- Large, warped backbones are tapered into the regional
            -- summits. Branches break them, but lowlands stay quiet.
            local curl=noise(u*12-v*3.1,v*8.6,12,salt)
            local bend=(tectonic-.5)*8.1+(curl-.5)*3.9
            local spine=noise(u*22+v*5.2+bend,v*15-bend*.42,22,salt+6299)
            local spur=noise(u*58-v*11+bend*1.47,v*39+bend*.54,58,salt+12421)
            local offset=spine-.49+(spur-.5)*.17
            -- A sharp divide, an extended backslope and short steep fronts.
            -- Erosion splits the fronts into connected spurs, rather than
            -- rounding each peak into a patch with all sides alike.
            local crown=clamp(1-math.abs(offset)*(offset>0 and 7.1 or 3.2),0,1)
            local shoulders=clamp(1-math.abs(offset+.072)*2.65,0,1)
            local divides=clamp(1-math.abs(spur-.45)*4.45,0,1)
            local flank=clamp(1-math.abs(offset-.059)*7.0,0,1)
            local escarpment=flank*clamp((spur+.19*curl-.43)*2.6,0,1)
            local chasm=clamp((.43-spur)*4.0,0,1)*clamp((.75-crown)*2.1,0,1)
            local incision=clamp((.50-crown)*.58+chasm*.87+divides*(1-shoulders)*.25,0,1)
                *mass*(.26+wet*.84)
            local peak=crown*(.44+crown*.56)*(.59+.41*divides)
            local shelf=shore*(.43+.32*tectonic)+(1-shore)*(.05+.12*curl)
            local depth=(1-shore)*(.19+.15*curl)
            local littoral=clamp(1-math.abs(cover-.45)*2.10,0,1)
            -- Long rising belts carve the land into named-looking
            -- shoulders and valleys at globe scale. The broad bed is
            -- continuous along its strike; short faults break only its face.
            -- Leave shore evaluation and the low, quiet basins unchanged.
            local interior=clamp((cover-.72)*4.0,0,1)
            local bearing=(tectonic-.5)*5.3+(curl-.5)*1.25
            local course=noise(u*13+v*4.8+bearing,v*10.4-bearing*.38,13,salt+22819)
            local ridge=course+(spur-.5)*.084-.48
            local endwall=clamp((tectonic*.60+curl*.45-.23)*2.65,0,1)
            local plateau=clamp((ridge+.102)*5.6,0,1)*clamp((.36-ridge)*5.2,0,1)
            local bench=clamp(1-math.abs(ridge-.12)*8.4,0,1)
            local foot=clamp(1-math.abs(ridge+.12)*5.0,0,1)
            local inset=clamp((.52-spur)*2.26,0,1)*clamp(1-math.abs(ridge)*8.8,0,1)
            local range=mass*interior*endwall
            local strata=range*(plateau*.175+bench*.057-foot*.066-inset*.052)
            local mountain,broken,ravine,ink,author=0,0,0,0,0
            if interior>.05 and base>.44 then
                for _,p in ipairs(bastions) do
                    local dx,dy=step_x(u-p.x),v-p.y
                    if math.abs(dx)<.19 and math.abs(dy)<.19 then
                        local along=(dx*p.cos+dy*p.sin)/p.length
                        local across=(-dx*p.sin+dy*p.cos)/p.breadth
                        local taper=clamp(1-math.abs(along),0,1)
                        if taper>0 and math.abs(across)<1.9 then
                            -- Shape the large profile first, before
                            -- stamped relief supplies fractures. A glacial
                            -- cirque, dry mesa and eroded wet fold must cast
                            -- different silhouettes and shadows from orbit.
                            local province=(p.family==3 and .31) or (p.family==1 and .10) or .20
                            local arc=across+along*along*province+along*p.mirror*.15-.15+(curl-.5)*.49
                            local shoulder=clamp(1-math.abs(arc+.16)*1.46,0,1)
                            local bench=clamp(1-math.abs(arc-.61)*2.12,0,1)
                            local source=taper*taper*(3-2*taper)*clamp((p.elev-.40)*2.34,0,1)
                            local rim=arc+.12+along*.14+(spur-.5)*.13
                            local head=clamp((rim+.062)*13.2,0,1)
                            local back=clamp((.88-rim)*1.32,0,1)
                            local plateau=head*head*(3-2*head)*back
                            local basin=clamp(1-math.abs(rim+.35)*2.12,0,1)
                            local foot=clamp(1-math.abs(rim+.80)*2.9,0,1)
                                *clamp((.83+along)*1.24,0,1)
                            local chute=clamp((.53-spur)*3.2,0,1)
                                *clamp(1-math.abs(arc+.26)*2.65,0,1)
                            local core,footprint,gully
                            if p.family==3 then
                                -- U-shaped floor opens outward. Steep
                                -- walls and the head of the cirque stay one
                                -- connected form even under snow.
                                local bowl=(across+.24)^2+(along*p.mirror+.23)^2*.62
                                local wall=clamp((bowl-.11)*6.0,0,1)*clamp((.93-bowl)*2.72,0,1)
                                local outlet=clamp((along*p.mirror+.21)*2.3,0,1)*basin
                                local hollow=clamp((.43-bowl)*3.0,0,1)
                                footprint=wall*(1-outlet*.77)
                                core=footprint*.76+plateau*.26+foot*.12
                                gully=hollow*.63+outlet*.27
                            elseif p.family==1 then
                                -- Broad dry tableland with a single fast
                                -- drop and a lower ledge; branching gullies
                                -- are sparse and grow from the drop.
                                local tableland=head*clamp((1.12-rim)*1.63,0,1)
                                footprint=clamp(tableland*.92+bench*.16,0,1)
                                core=footprint*.87+foot*.16
                                gully=chute*.38+basin*.25
                            else
                                -- Wet systems erode on both sides of their
                                -- divide. Connected ribs separate tributary
                                -- valleys rather than repeating one mesa.
                                local branch=clamp(1-math.abs(rim+.38+along*.32*p.mirror)*5.1,0,1)
                                    *clamp((.7+along*p.mirror)*1.74,0,1)
                                local gulch=clamp((.52-spur)*3.1,0,1)*shoulder
                                footprint=clamp(plateau*.95+branch*.53,0,1)*(1-gulch*.33)
                                core=footprint*.74+shoulder*.19+foot*.13
                                gully=basin*.32+chute*.34+gulch*.47
                            end
                            gully=gully*source*(.32+p.wet*.67)
                            mountain=math.max(mountain,source*core-gully*.38)
                            broken=math.max(broken,source*(footprint*.78+foot*.19))
                            ravine=math.max(ravine,gully)
                            if atlas then
                                -- Rotate the sampled shape with its real
                                -- ridge and deform it along the computed
                                -- fault. Height and rock share that shape.
                                local ax=.50+across*.275*p.mirror+(curl-.5)*.11
                                local ay=.50+along*.48+(spur-.5)*.06
                                local relief=relief_sample(atlas,p.family,ax,ay)
                                local envelope=source*clamp((1.85-math.abs(across))*.94,0,1)
                                ink=ink+relief*envelope
                                author=math.max(author,math.abs(relief)*envelope)
                            end
                        end
                    end
                end
            end
            local inland=interior*clamp((base-.44)*4.5,0,1)
            -- Lithology changes across broad connected provinces. Let
            -- the same break lift an escarpment, expose a dark intrusion
            -- or leave a pale sedimentary cap. Not a second geography:
            -- the province is clipped by the actual terrain and coasts.
            local province=noise(u*9+v*5.7+bearing*.73,v*8.6+(curl-.5)*.49,9,salt+32281)
            local stress=province*.78+tectonic*.31+(course-.5)*.11
                +(spur-.5)*(.08+wet*.06)-.55
            local bed=clamp(stress*8.7,-1,1)
            local contact=clamp(1-math.abs(stress+.014)*15.9,0,1)
            local shoulders_bed=clamp((stress+.023)*20.2,0,1)
                *clamp((.15-stress)*9.44,0,1)
            local angle=clamp((course-.40)*2.65,0,1)
            local uplifted=inland*mass*(shoulders_bed*.14-contact*.063)*(.53+.47*angle)
            stone_beds[i]=bed
            bed_edges[i]=inland*contact*clamp(.24+endwall*.65+mountain*.54,0,1)
            authored[i]=clamp(ink*inland,-.80,.80)
            fault_high[i]=inland*broken
            fault_low[i]=inland*ravine
            heights[i]=shelf-depth+(base-.38)*shore*.62+uplifted+authored[i]*.42
                +mass*(.12*basin+.28*peak-interior*peak*.04+.10*shoulders+.097*escarpment)-incision*.24
                +(spur-.5)*littoral*(.017+.024*uplift)+strata+inland*(mountain*.76-ravine*.32)
            shelves[i]=littoral*clamp((.73-base)*2.45+curl*.38,0,1)
            forms[i]=mass*clamp((peak*(.76-interior*.06)+shoulders*.18+escarpment*.46)*1.29,0,1)
                +range*(plateau*.16+bench*.10)+inland*(broken*.42+author*.36)
            cuts[i]=incision -- Keep coastal incisions and shoreline decisions unchanged.
        end
        if checkpoint then checkpoint(py+1,h+1) end
    end
    local function height(x,y) return heights[clamp(y,0,h-1)*w+x%w+1] end
    local sqrt=math.sqrt
    for py=0,h-1 do
        local v=(py+.5)/h
        local correction=1/math.max(.62,sqrt(1-(2*v-1)^2))
        for px=0,w-1 do
            local i=py*w+px+1
            local z=heights[i]
            local west,east=height(px-1,py),height(px+1,py)
            local north,south=height(px,py-1),height(px,py+1)
            local dx=((east-west)*6.2+(height(px+3,py)-height(px-3,py))*1.17)*correction
            local dy=(south-north)*6.2+(height(px,py+3)-height(px,py-3))*1.17
            local normal=(.79+.56*dx+.62*dy)/sqrt(1+dx*dx+dy*dy)
            local horizon=math.max(height(px-3,py-3)-z-.044,height(px-7,py-6)-z-.081,
                height(px-13,py-11)-z-.149)
            local cast=clamp((horizon-.010)*3.47,0,.49)
            local broad=(west+east+north+south)*.25
            local bowl=clamp((broad-z)*6.3,0,.26)
            shade[i]=clamp(.53+(normal-.79)*1.07-cast-bowl,.075,.98)
            -- A separate larger lighting scale gives the entire massif a
            -- windward wall and a lee basin even where the fine spurs break.
            local horizon_far=height(px-10,py-9)-z
            local rise=height(px+5,py+5)-height(px-5,py-5)
            local shadow_basin=clamp((horizon_far-.064)*2.65,0,.49)
            faces[i]=clamp(.51+rise*2.83-shadow_basin,.05,.97)
        end
        if checkpoint then checkpoint(py+1,h+1) end
    end
    return {w=w,h=h,forms=forms,shade=shade,cuts=cuts,shelves=shelves,faces=faces,
        stone_beds=stone_beds,bed_edges=bed_edges,authored=authored,
        fault_high=fault_high,fault_low=fault_low}
end

local function sculpt_sample(field,x,y,macro)
    local w,h=field.w,field.h
    x=(x-.5)*w/16-.5
    y=clamp((y-.5)*h/8-.5,0,h-1)
    local ix,iy=math.floor(x),math.floor(y)
    local tx,ty=x-ix,y-iy
    local ax,bx=ix%w+1,(ix+1)%w+1
    local row,next_row=iy*w,math.min(iy+1,h-1)*w
    local a,b,c,d=row+ax,row+bx,next_row+ax,next_row+bx
    local wa,wb,wc,wd=(1-tx)*(1-ty),tx*(1-ty),(1-tx)*ty,tx*ty
    local f,s,g,bottom=field.forms,field.shade,field.cuts,field.shelves
    local face=macro and field.faces
    local bed=(macro=="material" or macro=="profiles") and field.stone_beds
    local edge=bed and field.bed_edges
    local ink=bed and field.authored
    local raised=macro=="profiles" and field.fault_high
    local cut=raised and field.fault_low
    return f[a]*wa+f[b]*wb+f[c]*wc+f[d]*wd,
        s[a]*wa+s[b]*wb+s[c]*wc+s[d]*wd,
        g[a]*wa+g[b]*wb+g[c]*wc+g[d]*wd,
        bottom[a]*wa+bottom[b]*wb+bottom[c]*wc+bottom[d]*wd,
        face and (face[a]*wa+face[b]*wb+face[c]*wc+face[d]*wd),
        bed and (bed[a]*wa+bed[b]*wb+bed[c]*wc+bed[d]*wd),
        edge and (edge[a]*wa+edge[b]*wb+edge[c]*wc+edge[d]*wd),
        ink and (ink[a]*wa+ink[b]*wb+ink[c]*wc+ink[d]*wd),
        raised and (raised[a]*wa+raised[b]*wb+raised[c]*wc+raised[d]*wd),
        cut and (cut[a]*wa+cut[b]*wb+cut[c]*wc+cut[d]*wd)
end

function M.rasterize(regions, colors, seed, width, height, ocean_color, biome_layer, grid, external_clouds, geography_context, insolation_band, row_checkpoint, row_sink, detailed_relief, sculpt)
    width, height = width or M.WIDTH, height or M.HEIGHT
    local columns, rows = 16, 8
    if grid then
        columns, rows = grid.columns, grid.rows
    end
    seed = math.floor(math.abs(tonumber(seed) or 1)) % 65521
    local terrain_salt = (seed + 2609) * 144269
    local detail_salt = (seed + 4099) * 144269
    local cloud_salt = (seed + 1201) * 144269
    local coast_salt = (seed + 419) * 144269
    local shore_salt = (seed + 887) * 144269
    local fields
    if width == M.WIDTH and height == M.HEIGHT and not grid then
        if not globe_noise or globe_noise.seed ~= seed then
            globe_noise = { seed = seed, terrain = {}, detail = {}, slope = {}, rock = {},
                coast = {}, fine = {}, cloud = {}, light = {}, atmosphere = {}, alpha = {} }
        end
        fields = globe_noise
    end
    -- Resolve regional attributes once, not for each of the four neighbours of every pixel.
    local land_mask
    if biome_layer or geography_context then
        land_mask = {}
        for i = 1, columns * rows do
            land_mask[i] = regions[i].biome ~= "ocean" and 1 or 0
        end
    end
    local canopy, grades, cold_seas, coastal_elevation, temperatures, moistures
    local wetlands, xeric
    if biome_layer then
        canopy, grades, coastal_elevation = {}, {}, {}
        temperatures, moistures = {}, {}
        if detailed_relief then wetlands,xeric={},{} end
        local freezing, has_frost = {}, false
        local function elevation(x, y)
            return regions[(clamp(y, 0, rows - 1) * columns) + x % columns + 1].elevation or .55
        end
        for i = 1, columns * rows do
            local r = regions[i]
            local ice = M.sea_ice_strength(r)
            freezing[i], has_frost = ice, has_frost or ice > 0
            canopy[i] = land_mask[i] * clamp(((r.biomass or 0)-.12)*1.8,0,.92)
                * clamp(((r.moisture or .55)-.28)*2.5,0,1)
            temperatures[i],moistures[i]=r.temperature or .55,r.moisture or .55
            coastal_elevation[i] = land_mask[i] * (r.elevation or .55)
            if wetlands then
                wetlands[i]=r.biome=="wetland" and 1 or r.biome=="rainforest" and .32 or 0
                xeric[i]=r.biome=="desert" and 1 or r.biome=="savanna" and .60 or 0
            end
            local x, y = (i - 1) % columns, math.floor((i - 1) / columns)
            local east_rise = elevation(x + 1, y) - elevation(x - 1, y)
            local north_rise = elevation(x, y - 1) - elevation(x, y + 1)
            grades[i] = clamp(east_rise * .79 - north_rise * .66, -.29, .28)
        end
        if has_frost then cold_seas = freezing end
    end
    -- Longitudes meet at a point in the illustrated projection. Average
    -- polar climate by material so ice and snow do not inherit triangular
    -- sector gradients. Coast contours, relief elevation and hit tests keep
    -- the original map. Short-range climate contrast survives away from the pole.
    local north_material,south_material
    if sculpt and biome_layer then
        local function pole_material(row)
            local ice,heat,wet,sea,dry=0,0,0,0,0
            for col=1,columns do
                local i=row*columns+col
                if land_mask[i]==0 then
                    sea=sea+1
                    ice=ice+(cold_seas and cold_seas[i] or 0)
                else
                    dry=dry+1
                    heat=heat+temperatures[i]
                    wet=wet+moistures[i]
                end
            end
            return {ice=ice/math.max(1,sea),heat=dry>0 and heat/dry or nil,
                wet=dry>0 and wet/dry or nil}
        end
        north_material,south_material=pole_material(0),pole_material(rows-1)
    end
    local spines=detailed_relief and not sculpt and biome_layer and
        mountain_spines(coastal_elevation,land_mask,columns,rows,detail_salt)
    local starlight = biome_layer and tonumber(insolation_band)
    local stellar_gain, dusk_strength, rim_cool
    if starlight then
        local warmth = clamp((starlight - 8) * .17, -.70, .72)
        stellar_gain = .83 + .23 * clamp((starlight - 4) / 8, 0, 1)
        dusk_strength = .26 - warmth * .08
        rim_cool = -.12 * warmth
    end
    local pixels = {}
    local output = 0
    local transparent = string.char(0, 0, 0, 0)

    for py = 0, height - 1 do
        local v = (py + 0.5) / height
        local ny = (v - 0.5) * 2
        local detail_y = v * 112
        local row_scale = math.sqrt(1 - ny * ny)
        local map_y = rows + 0.5 - v * rows
        local y0 = math.floor(map_y)
        local ty = map_y - y0
        local north = (clamp(y0, 1, rows) - 1) * columns
        local south = (clamp(y0 + 1, 1, rows) - 1) * columns
        local polar_blend=north_material and clamp((math.abs(ny)-.65)*2.91,0,1) or 0
        local polar_material=ny>0 and north_material or south_material
        local polar_weight=polar_blend*polar_blend*(3-2*polar_blend)
        for px = 0, width - 1 do
            local u = (px + 0.5) / width
            local nx = (u - 0.5) * 2
            local detail_x = u * 224
            local edge = 1 - nx * nx - ny * ny
            output = output + 1

            if edge <= 0 then
                pixels[output] = transparent
            else
                -- Match the row-dependent longitude of the interactive map markers.
                local map_x = (columns + 1) * 0.5 + nx * columns * 0.5 / row_scale
                local x0 = math.floor(map_x)
                local tx = map_x - x0
                local west, east = (x0 - 1) % columns + 1, x0 % columns + 1
                local nw, ne, sw, se = north + west, north + east, south + west, south + east
                local west_weight, north_weight = 1 - tx, 1 - ty

                local land
                if land_mask then
                    land = land_mask[nw] * west_weight * north_weight + land_mask[ne] * tx * north_weight +
                        land_mask[sw] * west_weight * ty + land_mask[se] * tx * ty
                end
                -- Share a few deterministic noise fields across relief, water and cloud detail.
                -- Recomputing many independent fields for every pixel stalled mobile rendering.
                local terrain, detail, slope, broad_coast, fine
                if fields and fields.terrain[output] ~= nil then
                    terrain, detail, slope = fields.terrain[output], fields.detail[output], fields.slope[output]
                    broad_coast, fine = fields.coast[output], fields.fine[output]
                else
                    terrain = smooth_noise(detail_x * 0.24 + 131, detail_y * 0.24 - 47, terrain_salt)
                    detail, slope = smooth_noise(detail_x * 0.88 + 89, detail_y * 0.88 + 173,
                        detail_salt, biome_layer or fields ~= nil)
                    broad_coast = (smooth_noise(detail_x * 0.52, detail_y * 0.52, coast_salt) - 0.5) * 0.30
                    fine = smooth_noise(detail_x * 2.61, detail_y * 2.61, shore_salt) - 0.5
                    if fields then
                        fields.terrain[output], fields.detail[output], fields.slope[output] = terrain, detail, slope
                        fields.coast[output], fields.fine[output] = broad_coast, fine
                    end
                end
                local cloud = 0
                if biome_layer and not external_clouds then
                    cloud = fields and fields.cloud[output]
                    if cloud == nil or not fields then
                        cloud = smooth_noise(detail_x * 0.24 + detail_y * 0.13 + 41,
                            detail_y * 0.58 - 17, cloud_salt)
                        if fields then fields.cloud[output] = cloud end
                    end
                end
                local shoreline = 0.5 + broad_coast + fine * 0.16
                if detailed_relief and biome_layer and land>.15 and land<.85 then
                    local east=(land_mask[ne]-land_mask[nw])*north_weight+
                        (land_mask[se]-land_mask[sw])*ty
                    local south=(land_mask[sw]-land_mask[nw])*west_weight+
                        (land_mask[se]-land_mask[ne])*tx
                    local land_height=((coastal_elevation[nw]*west_weight+
                        coastal_elevation[ne]*tx)*north_weight+
                        (coastal_elevation[sw]*west_weight+coastal_elevation[se]*tx)*ty)/land
                    local ravines
                    if sculpt then
                        local _,_,cut=sculpt_sample(sculpt,map_x,map_y)
                        ravines=cut
                    end
                    shoreline=orbital_shoreline(detail_x,detail_y,land,broad_coast,fine,east,south,shore_salt,land_height,ravines)
                end
                local is_water = biome_layer and land < shoreline
                local red, green, blue
                if not is_water then
                    local c00, c10, c01, c11 = colors[nw], colors[ne], colors[sw], colors[se]
                    -- Share interpolation weights across channels, keeping the
                    -- same operation order before conversion to RGBA bytes.
                    red = (c00.r * west_weight + c10.r * tx) * north_weight + (c01.r * west_weight + c11.r * tx) * ty
                    green = (c00.g * west_weight + c10.g * tx) * north_weight + (c01.g * west_weight + c11.g * tx) * ty
                    blue = (c00.b * west_weight + c10.b * tx) * north_weight + (c01.b * west_weight + c11.b * tx) * ty
                end
                local cliff, facing = 0, .5
                if biome_layer and math.abs(land - shoreline) < .26 and land > 0 then
                    -- Exclude the ocean's elevation when estimating the rock
                    -- behind the coastline; the land/water classification is unchanged.
                    local high = ((coastal_elevation[nw]*west_weight + coastal_elevation[ne]*tx)*north_weight +
                        (coastal_elevation[sw]*west_weight + coastal_elevation[se]*tx)*ty) / land
                    cliff = clamp((high - .47 + fine*.08) * 3.9, 0, 1)
                    local east_rise = (land_mask[ne]-land_mask[nw])*north_weight +
                        (land_mask[se]-land_mask[sw])*ty
                    local south_rise = (land_mask[sw]-land_mask[nw])*west_weight +
                        (land_mask[se]-land_mask[ne])*tx
                    facing = clamp(.5 + east_rise*.45 + south_rise*.36, 0, 1)
                end

                -- Climate and other data layers color the entire globe, including ocean cells.
                if is_water then
                    local distance = shoreline - land
                    local depth = clamp(distance / math.max(0.18, shoreline), 0, 1)
                    local shelf = clamp(1 - distance / (.114 + detail*.093 - cliff*.057), 0, 1)
                    local shore = clamp(1 - distance / 0.024, 0, 1)
                    local current = clamp((1 - math.abs(detail * 2 - 1) - 0.81) * 2.3, 0, 0.37)
                    local deep_tint = 1.13 - depth * 0.29 + terrain * 0.33
                    local turquoise = shelf * (0.50 + detail * 0.25) + shore * 0.07
                    if sculpt then
                        -- Rock shadows and cuts interrupt the continuous outline.
                        local shoal=clamp((terrain*.49+detail*.36+fine*.33-.35)*1.9,0,1)
                        turquoise=turquoise*(.34+.58*shoal)*(1-cliff*.64)
                    end
                    local foam = shore * (0.026 + clamp(fine + 0.10, 0, 0.40) * 0.35)
                    red = ocean_color.r * deep_tint * (1 - turquoise) + 0.05 * turquoise + foam
                    green = ocean_color.g * deep_tint * (1 - turquoise) + 0.68 * turquoise + foam
                    blue = (ocean_color.b * deep_tint + 0.075 + current * 0.09) * (1 - turquoise) +
                        0.77 * turquoise + foam
                    -- Chain shallow-water bands to the shelf, not to the
                    -- open-ocean palette or coastline shape.
                    -- Broken banks are distinct from the shoreline. A narrow
                    -- sandbar may light up seaward of a darker tidal channel.
                    if shelf > 0 then
                        local banks = clamp((detail + terrain*.35 + fine*.54 - .72)*3.1,0,.80)
                        local channel = clamp(1-math.abs(shelf-.55)*4.5,0,1)
                        local shoal = shelf*(1-shore*.80)*banks*(.22+channel*.78)*(1-cliff*.64)
                        red, green, blue = red+shoal*.08,green+shoal*.34,blue+shoal*.24
                    end
                    if detailed_relief then
                        -- Offshore shelves follow the land boundary. Broad
                        -- banks reflect the teal sky, while rocky banks drop
                        -- quickly into deep water. A local diagonal streak
                        -- field reveals submerged sand rather than a neon rim.
                        local platform = clamp(1-distance/(.29-cliff*.12+terrain*.10),0,1)
                        local basin = clamp(1-platform*1.35,0,1)
                        local stream = clamp((detail+.32*terrain+fine*.12-.44)*1.24,0,.94)
                        local sediment = platform*platform*(1-cliff*.58)
                            *(.36+stream*.64)*(1-foam*.87)
                        local swell = basin*clamp((terrain-.26)*.88+fine*.12,0,.60)
                        local water_r,water_g,water_b = .061+stream*.065,.43+stream*.24,.60+stream*.19
                        red=red*(1-sediment*.58)+water_r*sediment*.58+swell*.016
                        green=green*(1-sediment*.70)+water_g*sediment*.70+swell*.055
                        blue=blue*(1-sediment*.63)+water_b*sediment*.63+swell*.106
                        if sculpt and basin>.20 then
                            -- Color fields follow a basin's bent front:
                            -- a broad illuminated side, a cold receiving
                            -- side, and short ribbons stirred at the boundary.
                            local z=math.sqrt(edge)
                            local latitude=math.abs(ny)
                            -- Change current direction gradually across the
                            -- tropics, without an artificial equatorial seam.
                            local shift=clamp((ny+.32)/.64,0,1)
                            local spin=shift*shift*(3-2*shift)*2-1
                            local x,y=detail_x,detail_y
                            local curl,turn=smooth_noise(x*.23+y*.15*spin,
                                y*.38-x*.16*spin+terrain*3.9,terrain_salt+5231,true)
                            -- Avoid a single zonal streak crossing the
                            -- whole hemisphere. Fronts turn and break around
                            -- the gyres while the water between stays dark.
                            local basin_wind=smooth_noise(x*.39-z*28,
                                y*.49+nx*8.6+spin*2.7,detail_salt+3967)
                            local bend=(curl-.5)*8.8+turn*3.1+(basin_wind-.5)*4.4
                            local flow=x*.57+y*.37*spin+bend
                            local cross=y*.43-x*(.165*spin+.084)+bend*.8+(terrain-.5)*2.1
                            local broad=smooth_noise(flow*.38,cross*.44,terrain_salt+16381)
                            local ribbon=smooth_noise(flow*.55+(broad-.5)*6.8,cross*2.35,
                                detail_salt+18293)
                            local delta=broad+(curl-.5)*.49+(ribbon-.5)*.12-.49
                            local z_glint=(1-z)^2
                            local light=clamp(.65-(nx*.37-ny*.39),.28,1.08)
                            local body,face,_,ledge=sculpt_sample(sculpt,map_x,map_y)
                            local trough=clamp((.55-face)*1.6+body*.45,0,.62)
                            local cap=clamp((latitude-.61)*2.38,0,1)
                            local ripple=smooth_noise(flow*1.11+(ribbon-.5)*2.7,cross*3.71,
                                terrain_salt+13043)
                            -- Paint the broad bodies first. A darker trough
                            -- follows the same bent front as turquoise water
                            -- on the lit side; neither is an additive ribbon.
                            -- Stretch the mixing pockets along the front,
                            -- then pinch them off where the two currents
                            -- diverge. One continuous field makes both the
                            -- ends and the trailing filaments.
                            local mix=smooth_noise(flow*.82+(cross-flow*.29)*.36,
                                cross*.29+curl*3.2+ribbon*.86,terrain_salt+19609)
                            local striation=(ripple-.5)*(.14+mix*.09)
                            local join=delta+striation+(mix-.5)*.14
                            local warm_bank=clamp((join+.06)*4.2,0,1)
                                *clamp((.64-join)*2.7,0,1)
                            local cold_bank=clamp((-join+.018)*2.8+trough*.24,0,.86)
                            local streak=clamp(1-math.abs(join-.027)*12.8,0,1)
                            local eddy=clamp(.24+ribbon*.46+curl*.23-trough*.33,0,1)
                            local pockets=clamp((mix*.96+basin_wind*.31-.41)*2.85,0,1)
                            local fogged=clamp((join-.12)*2.2,0,.30)
                            local transport=warm_bank*(eddy*pockets+fogged*.44)*basin*(1-cap*.45)
                                *clamp(.22+light*.81,0,.94)
                            local depth=cold_bank*basin
                            local warmth=clamp((ocean_color.g-ocean_color.r)*3.95,.22,.85)
                            -- A short broken filament hugs the shear edge
                            -- only where there is wind to bring it out.
                            local crest=clamp((ripple+.28*ribbon-.59)*3.25,0,.78)
                            local wake=streak*streak*crest*light*basin*pockets*(1-cap*.64)
                            local lean=(curl-.5)*.24+spin*.13
                            local zenith=clamp(1.02-(nx+.30+lean)^2*1.23-(ny-.31)^2*1.54,0,1)
                            local window=clamp((basin_wind+.35*ripple-.39)*1.9,0,.92)
                            local reflection=zenith*zenith*basin*window*(.14+.31*depth)
                            local shelves=ledge*light*clamp((face-.35)*1.64,0,.83)
                            red=red*(1-depth*.24-transport*.13)+reflection*.075+wake*.105+transport*.025
                            green=green*(1-depth*.29-transport*.66)+reflection*.146+
                                transport*(.38+warmth*.113)+wake*.244+shelves*.033
                            blue=blue*(1-depth*.12-transport*.65)+reflection*.172+
                                transport*(.53+z_glint*.083)+wake*.209+shelves*.051

                        end
                    end
                    if sculpt and land>.045 and distance<.53 then
                        -- A continental shelf is a shallow body with its
                        -- own relief. Its outer edge can reach well beyond
                        -- the narrow surf band or retreat at an incised canyon.
                        local lw,le=land_mask[nw]*west_weight,land_mask[ne]*tx
                        local swt,set=land_mask[sw]*west_weight,land_mask[se]*tx
                        local high=((coastal_elevation[nw]*west_weight+coastal_elevation[ne]*tx)*north_weight
                            +(coastal_elevation[sw]*west_weight+coastal_elevation[se]*tx)*ty)/land
                        local heat=((temperatures[nw]*lw+temperatures[ne]*le)*north_weight
                            +(temperatures[sw]*swt+temperatures[se]*set)*ty)/land
                        local wet=((moistures[nw]*lw+moistures[ne]*le)*north_weight
                            +(moistures[sw]*swt+moistures[se]*set)*ty)/land
                        local x,y=detail_x,detail_y
                        local bank=smooth_noise(x*.39+y*.18,y*.41-x*.12,shore_salt+21439)
                        local trench=smooth_noise(x*.69-y*.22,y*1.49+x*.54,detail_salt+1973)
                        local bankrock=clamp((high-.44)*2.65,0,1)
                        local cut=clamp((trench+detail*.32-.69)*3.05,0,1)
                        local outer=(.235+bank*.253-bankrock*.122-cut*.130)
                        local floor=outer-distance+(fine*.064)
                        local extent=clamp((land-.045)*13,0,1)
                        local facing=clamp(.65-(nx*.37-ny*.39),.28,1.08)
                        local warm=clamp((heat-.31)*1.95,0,1)
                        local silt=clamp((wet-.47)*1.6,0,.72)
                        local top=clamp(floor*36+.5,0,1)*extent
                        local toe=clamp(1-math.abs(floor+.024)*24,0,1)*extent
                        local furrow=clamp((trench+fine*.34-.43)*2.8,0,1)
                        local flats=clamp((floor-.025)*6.5+.24,0,1)
                        local paint=top*(.57+facing*.40)*(1-cut*.47)
                        local light=flats*(.51+bank*.49)*(1-furrow*.45)
                        local base_r=.025+light*(.045+warm*.115)+silt*.022
                        local base_g=.256+warm*.101+light*(.182+warm*.208)+silt*.071
                        local base_b=.48+light*.205+warm*.025-silt*.081
                        red=red+(base_r-red)*paint
                        green=green+(base_g-green)*paint
                        blue=blue+(base_b-blue)*paint
                        -- Deep edge follows the same floor; ice is applied
                        -- afterwards so polar geology cannot paint over it.
                        local wall=toe*(.21+bankrock*.20+cut*.20)*(1-top*.75)
                        red=red*(1-wall*.24)
                        green=green*(1-wall*.31)+toe*.024*facing
                        blue=blue*(1-wall*.12)+toe*.058*facing
                    end
                    -- Steep opposing banks cast a cool fringe; at low
                    -- coasts bright, broader shallows remain visible.
                    if cliff > 0 and distance < .072 then
                        local cast = cliff * (1-facing) * clamp(1-distance/.072,0,1)
                        red, green, blue = red*(1-cast*.39),green*(1-cast*.34),blue*(1-cast*.11)
                    end
                    if cold_seas then
                        local freezing = ((cold_seas[nw] * west_weight + cold_seas[ne] * tx) * north_weight +
                            (cold_seas[sw] * west_weight + cold_seas[se] * tx) * ty)
                        local cover,ice_r,ice_g,ice_b
                        if detailed_relief and (freezing>.29 or polar_weight>0 and polar_material.ice>.29) then
                            cover,ice_r,ice_g,ice_b=orbital_pack(detail_x,detail_y,
                                terrain,detail,fine,freezing,shore_salt,detail_salt)
                            if polar_weight>0 then
                                local z=math.sqrt(edge)
                                local side=ny>0 and 1 or -1
                                local px2,pz2=nx*56+z*28,z*61-nx*24+side*71
                                -- Evaluate the materials before blending.
                                -- Interpolating two unrelated coordinate
                                -- frames squeezed floes into parallel lines.
                                local climate=smooth_noise(px2*.115,pz2*.115,coast_salt+1309)
                                local target=clamp(polar_material.ice+(climate-.50)*.31,0,1)
                                local grain=smooth_noise(px2*1.67,pz2*1.31,shore_salt+7587)
                                local pc,pr,pg,pb=orbital_pack(px2,pz2,climate,grain,
                                    grain-.5,target,shore_salt,detail_salt)
                                local old,new=cover*(1-polar_weight),pc*polar_weight
                                cover=old+new
                                if cover>0 then
                                    ice_r,ice_g,ice_b=(ice_r*old+pr*new)/cover,
                                        (ice_g*old+pg*new)/cover,(ice_b*old+pb*new)/cover
                                end
                            end
                        elseif not detailed_relief and freezing>.29 then
                            -- Preserve the compact preview's ice field.
                            local pack=clamp((freezing-.53+(terrain-.5)*.38+fine*.095)*4.1,0,.92)
                            local lead=clamp(1-math.abs(detail-.51)*37,0,1)
                            local ridges=clamp((fine+.21)*.85+detail*.20,0,.55)
                            local tint=.68+ridges*.20-lead*.10
                            cover,ice_r,ice_g,ice_b=pack*(1-lead*.43),tint-.13,tint,tint+.11
                        end
                        if cover and cover>0 then
                            red=red*(1-cover)+ice_r*cover
                            green=green*(1-cover)+ice_g*cover
                            blue=blue*(1-cover)+ice_b*cover
                        end
                    end
                elseif biome_layer then
                    -- Interpolate only the underlying regional conditions.
                    -- The land above a shore never samples ocean elevation
                    -- or ocean pigment. Same coast, projection and hit map.
                    local pole=polar_blend
                    local elevation = ((coastal_elevation[nw]*west_weight + coastal_elevation[ne]*tx)*north_weight +
                        (coastal_elevation[sw]*west_weight + coastal_elevation[se]*tx)*ty) / land
                    local inland = clamp((land - shoreline) * 5, 0, 1)
                    local hillshade = ((grades[nw] * west_weight + grades[ne] * tx) * north_weight +
                        (grades[sw] * west_weight + grades[se] * tx) * ty) * inland
                    local temperature = (temperatures[nw]*west_weight + temperatures[ne]*tx)*north_weight +
                        (temperatures[sw]*west_weight + temperatures[se]*tx)*ty
                    local moisture = (moistures[nw]*west_weight + moistures[ne]*tx)*north_weight +
                        (moistures[sw]*west_weight + moistures[se]*tx)*ty
                    -- A warped, directional fold field forms continuous
                    -- mountain chains; its second scale breaks the flanks
                    -- into spurs. One packed sample per active globe pixel.
                    local packed = fields and fields.rock[output]
                    local crest, face, ravine, striae, broad_face, stone_bed, bed_edge, author_shape
                    if not packed then
                        local fold, flank = smooth_noise(detail_x*.67+detail_y*.52+(terrain-.5)*8,
                            detail_y*2.9-detail_x*1.42+(detail-.5)*5, detail_salt+17391, true)
                        striae = smooth_noise(detail_x*4.8+detail_y*2.2+(detail-.5)*8,
                            detail_y*8.6-detail_x*2.35, terrain_salt+4369)
                        local ridge=clamp((fold-.42)*2.1+(striae-.5)*.26,0,1)
                        local face=clamp(.5+flank*3.4,0,1)
                        local cut=clamp((.55-fold)*1.42-flank*1.28,0,1)
                        if sculpt then
                            local e,s,f,_,large,material,contact,ink=sculpt_sample(sculpt,map_x,map_y,"material")
                            broad_face,stone_bed,bed_edge,author_shape=large,material,contact,ink
                            ridge=clamp(e*1.11+ridge*.21,0,1)
                            -- Exposed slopes carry a fine counter-slope.
                            -- Keep the broad normal, but carve sharp joints
                            -- where the same fold field exposes bedrock.
                            local joint=clamp(1-math.abs(striae-.49+(f-.27)*.34)*6.8,0,1)
                            local facet=clamp((striae-.51)*2.1,-.60,.60)
                            local exposure=clamp(e*1.25+f*.42,0,.81)
                            face=clamp(.50+(s-.50)*(1.29-pole*.81)+(face-.50)*(.09+pole*.27)
                                +(facet*.115-joint*.072)*exposure,0,1)
                            cut=clamp(f*(.86-pole*.35)+cut*(.24+pole*.19)+joint*exposure*.092,0,1)
                        elseif spines then
                            local top,shade,valley=mountain_face(
                                spines[y0*columns+x0%columns],map_x,map_y,columns,terrain,detail,striae)
                            ridge=clamp(ridge*.24+top*1.32,0,1)
                            face=clamp(.5+shade*.64+(face-.5)*.31,0,1)
                            cut=clamp(cut*.48+valley*.72,0,1)
                        end
                        local cv,fv,rv=byte(ridge),byte(face),byte(cut)
                        packed = ((byte(striae)*256+rv)*256+fv)*256+cv
                        if fields then fields.rock[output] = packed end
                    end
                    -- One cached integer stores all three fold features and
                    -- fine strata, even when the regional color has changed.
                    local lo = math.floor(packed/256)
                    local mid = math.floor(lo/256)
                    local hi = math.floor(mid/256)
                    crest,face,ravine,striae=(packed-lo*256)/255,(lo-mid*256)/255,
                        (mid-hi*256)/255,hi/255
                    local uplift = clamp((elevation-.43)*3.65 + (terrain-.5)*.61,0,1)*inland
                    local incision = ravine*uplift*clamp(.24+striae*.91,0,.96)
                    local stone_cover = uplift*(.13+crest*.72)*(1-incision*.48)
                    local snow_line = .34-temperature+uplift*.048+crest*uplift*.25+(striae-.5)*.070
                    local frost = clamp(snow_line*5.1,0,.94)
                    local relief = clamp(1.02+hillshade+(face-.50)*uplift*.76-incision*.29+
                        slope*.42+(striae-.5)*(.13+uplift*.29),.38,1.34)
                    local cover = ((canopy[nw]*west_weight + canopy[ne]*tx)*north_weight
                        + (canopy[sw]*west_weight + canopy[se]*tx)*ty) / land
                    local grove = clamp(.48+(terrain-.5)*1.12+(striae-.5)*.63+
                        (detail-.5)*.48+incision*.18,0,1)
                    cover = clamp(cover*(.45+grove*.93),0,.87)
                    local dry = clamp((.56-moisture)*2.5,0,.91)*clamp((temperature-.35)*3.15,0,1)
                    local dune = dry*clamp(.10+detail*.50+striae*.43,0,1)
                    local patch = clamp(.15+terrain*.62+fine*.52,0,1)
                    -- Diffuse sky fill keeps wet grassland distinct from even bright shallows.
                    local soil_r,soil_g,soil_b = .245+patch*.094+dune*.46,.378+patch*.092+dune*.096,
                        .195+patch*.09+dune*.017
                    local hue_r = 0.13*clamp(red-.28,-.20,.32)
                    local hue_g = 0.18*clamp(green-.34,-.16,.33)
                    local hue_b = 0.14*clamp(blue-.22,-.13,.30)
                    local foliage = .10 + grove*.72
                    local leaf_r,leaf_g,leaf_b=.07+foliage*.17,.20+foliage*.40,.12+foliage*.12
                    local coast = clamp(1-(land-shoreline)/.064,0,1)*(.72-cliff*.49)
                    local scarp, lee = 0, 0
                    if detailed_relief then
                        -- Eroded steps across the same tilted bedrock, not
                        -- a texture pasted over the land. Warp at two scales:
                        -- broad valley curvature, then fractured tributaries.
                        local spline,gradient=smooth_noise(
                            detail_x*2.52+detail_y*.89+(terrain-.5)*18+(detail-.5)*7,
                            detail_y*2.21-detail_x*.83+(striae-.5)*12,detail_salt+17391,true)
                        local fold=elevation*12.6+spline*2.35+detail*.86+striae*.58
                        local phase=fold-math.floor(fold)
                        local eroded=clamp((elevation-.24)*2.65,0,1)*inland
                        local facets=clamp((spline*.62+striae*.38-.27)*2.55,0,1)
                        local terraces=eroded*facets*(sculpt and (.32+crest*.48) or 1)
                        scarp=clamp(1-math.abs(phase-.22)*4.9,0,1)*terraces
                        lee=clamp(1-math.abs(phase-.52)*3.25,0,1)*terraces
                        local broken=clamp(.65+gradient*3.1+(face-.50)*.29,.26,1)
                        scarp,lee=scarp*broken,lee*(1-broken*.53)
                        -- Give neighbouring climates coherent material beds.
                        -- Warp the climate boundary within the existing land
                        -- quad along the eroded folds; never warp geography
                        -- or let a neighbouring ocean supply land pigments.
                        local patch_gate=clamp((land-shoreline-.04)*4,0,1)
                        local orient=(spline-.5)*.24+(ravine-.35)*.12
                        local cross=(striae-.5)*.18+(crest-.43)*.10
                        local mx=clamp(tx+tx*(1-tx)*(orient+cross)*4*patch_gate,0,1)
                        local my=clamp(ty+ty*(1-ty)*(orient-cross)*4*patch_gate,0,1)
                        local a,b,c,d=land_mask[nw]*(1-mx)*(1-my),land_mask[ne]*mx*(1-my),
                            land_mask[sw]*(1-mx)*my,land_mask[se]*mx*my
                        a,b,c,d=a*(.07+a*(.42+a)),b*(.07+b*(.42+b)),
                            c*(.07+c*(.42+c)),d*(.07+d*(.42+d))
                        local total=a+b+c+d
                        local marsh=(wetlands[nw]*a+wetlands[ne]*b+wetlands[sw]*c+wetlands[se]*d)/total
                        local aridity=(xeric[nw]*a+xeric[ne]*b+xeric[sw]*c+xeric[se]*d)/total
                        local n,m,o,p=colors[nw],colors[ne],colors[sw],colors[se]
                        local pigment_r=(n.r*a+m.r*b+o.r*c+p.r*d)/total
                        local pigment_g=(n.g*a+m.g*b+o.g*c+p.g*d)/total
                        local pigment_b=(n.b*a+m.b*b+o.b*c+p.b*d)/total
                        local luma=.26*pigment_r+.58*pigment_g+.16*pigment_b
                        -- Mineral dust and diffuse sky bounce soften palette
                        -- extremes. Biomes keep their character, but bare
                        -- earth and vegetation are surfaces, not map tints.
                        local dye=.77+patch_gate*.13
                        pigment_r,pigment_g,pigment_b=
                            luma+(pigment_r-luma)*dye,luma+(pigment_g-luma)*dye,luma+(pigment_b-luma)*dye
                        -- Build continuous material areas before lighting.
                        -- Dark hollows, broken tree belts and warm benches meet
                        -- at the same landform, rather than grading everything
                        -- through the green soil used by the quick preview.
                        local drainage=clamp(incision*.79+(1-elevation)*.44+(spline-.5)*.49,0,1)
                        local fertile=clamp((moisture-.38)*2.4,.05,1)
                        local bare=clamp((.59-moisture)*2.8,0,1)*clamp((temperature-.29)*2.95,0,1)
                        local cold=clamp((.47-temperature)*2.65,0,1)
                        -- The contiguous climate zones remain legible at
                        -- distance, but are divided into deposits and soil,
                        -- not slabs of map pigment with sharp grid borders.
                        local chalk=clamp((.37+striae*.29+detail*.32+spline*.46-incision*.6)*1.45-.34,0,1)
                            *aridity*(.40+.60*bare)
                        local pool=clamp((.42+incision*.52+lee*.26-spline*.41-(elevation-.38)*.7)*1.97,0,.92)
                            *marsh*(.49+.51*fertile)
                        local peat=marsh*(1-pool)*clamp((.61-spline+striae*.23)*2.0,0,1)
                        local field=clamp((spline*.48+detail*.29+striae*.23-.27)*2.28,0,1)
                        local floodplain=drainage*fertile*(1-uplift*.65)
                        local bench=clamp(.22+field*.71-drainage*.31,0,1)
                        -- Terraces are lit as material surfaces, not as a
                        -- coloured biome mask. Fine gravel follows the fold;
                        -- the cool understory keeps adjacent basins legible.
                        local grit=clamp((striae*.58+detail*.32+fine*.31-.42)*2.1,0,1)
                        local loam=clamp(drainage*.66+fertile*.30+lee*.32,0,1)
                        local earth=.46+bench*.40+grit*.16
                        local fan=clamp((drainage*.66+spline*.46+striae*.29-.45)*2.65,0,1)
                            *(1-uplift*.78)
                        soil_r=.059+pigment_r*earth+bench*bare*.145+fan*.038+grit*.04-loam*.026
                        soil_g=.073+pigment_g*earth+floodplain*.034-bare*.027-loam*.029
                        soil_b=.090+pigment_b*(.62+bench*.29)+floodplain*.058+cold*.072+loam*.025
                        soil_r=soil_r*(1-pool*.53)+chalk*(.33-soil_r*.52)-peat*.039
                        soil_g=soil_g*(1-pool*.19)+chalk*(.35-soil_g*.52)-peat*.048
                        soil_b=soil_b+pool*.111+chalk*(.29-soil_b*.48)-peat*.016
                        -- The windward side of a fold is broken by short
                        -- ridges; moist draws join into coherent forest belts.
                        -- Fine cells affect the crowns, not the broad relief.
                        local crown,slope_light=smooth_noise(
                            detail_x*6.6+detail_y*2.83+spline*7.1,
                            detail_y*8.15-detail_x*2.11+grove*6.3,detail_salt+32027,true)
                        local draw=clamp((drainage+incision*.46-crest*.23)*1.45,0,1)
                        local woods=clamp((field*.48+grove*.28+draw*.31+fertile*.16-.41)*4.3,0,1)
                        -- Drainage and elevation set a broad forest edge.
                        -- Clusters grow up from valleys; broken ridgelines
                        -- leave connected seams of exposed rock and dry soil.
                        local rim=clamp((crest*.46+face*.24+uplift*.31-ravine*.15-.36)*2.8,0,.85)
                        local spread=woods*.68+draw*.42+fertile*.18-rim*.66
                        local edge_break=(crown-.5)*(.21+.21*fertile)
                        local belt=clamp((spread+edge_break-.34)*4.65+.5,0,1)
                        local light=.44+foliage*.25+scarp*.12+crown*.35+slope_light*.30
                        local hollows=clamp((.55-crown)*2.35+draw*.31,0,.78)
                        leaf_r=.022+pigment_r*light*(.63+belt*.25)
                        leaf_g=.037+pigment_g*light*(.79+belt*.17)-loam*.016
                        leaf_b=.067+pigment_b*light*(.80+belt*.15)+cold*.047+hollows*.041
                        local outcrop=rim*(1-belt)*(.32+grit*.45)*(1-pool*.80)
                        soil_r=soil_r+outcrop*(.12+bare*.14)
                        soil_g=soil_g+outcrop*(.083+bare*.065)
                        soil_b=soil_b+outcrop*(.079+cold*.06)
                        cover=clamp(cover*(.18+belt*1.72)*(1-bare*.68)*(1-pool*.64-chalk*.30),0,.95)
                        hue_r,hue_g,hue_b=hue_r*.19,hue_g*.19,hue_b*.19
                        -- Use cool fill in valleys and warmer faces on
                        -- the same range, so relief reads at phone scale.
                        local shadow=clamp((.55-face)*3.52+incision*1.22,0,.91)*uplift+lee*.43
                        local beam=clamp((face-.50)*4.05,0,.88)*uplift
                        local bounce=clamp((1-face)*incision*.54,0,.18)
                        if broad_face then
                            -- Open the whole shoulder to the light and hold
                            -- the shadow together across neighbouring gullies.
                            -- Soft terrain and cliffs do not share the same tone.
                            local local_mass=clamp(uplift*.87+crest*.48,0,.91)
                                *inland*(1-pole*.72)
                            local wall=clamp((broad_face-.55)*2.8,0,.84)*local_mass
                            local basin_shade=clamp((.51-broad_face)*2.6,0,.85)*local_mass
                            shadow=clamp(shadow*.83+basin_shade*.57,0,.96)
                            beam=clamp(beam*.79+wall*.63,0,.96)
                            relief=clamp(relief+wall*.23-basin_shade*.41,.32,1.35)
                            stone_cover=clamp(stone_cover+wall*.23*(1-cover*.69),0,.92)
                        end
                        -- Distant ridges remain cool; only the grounded
                        -- directly lit face receives the warm edge.
                        soil_b=soil_b+bounce*.074
                        leaf_b=leaf_b+bounce*.062
                        soil_r=soil_r*(1-shadow*.46)+beam*.17
                        soil_g=soil_g*(1-shadow*.38)+beam*.14
                        soil_b=soil_b*(1-shadow*.22)+shadow*.052+beam*.097
                        leaf_r=leaf_r*(1-shadow*.39)+beam*.14
                        leaf_g=leaf_g*(1-shadow*.32)+beam*.09
                        leaf_b=leaf_b+shadow*.074+beam*.039
                        -- Warm rims and cool ravines are paired on every
                        -- exposed step; a closed canopy softens their relief.
                        local open=scarp*(1-cover*.87)
                        soil_r=soil_r+open*(.16+dune*.16)
                        soil_g=soil_g+open*(.13+dune*.08)
                        soil_b=soil_b+open*.104
                        leaf_r=leaf_r+scarp*.072
                        leaf_g=leaf_g+scarp*.051
                        leaf_b=leaf_b+scarp*.042
                        relief=clamp(relief+(face-.50)*uplift*.34-incision*.21-lee*.16,.33,1.32)
                        stone_cover=clamp(stone_cover*(.72+crest*.99)+open*.47*(1+bare*.37),0,.93)
                    end
                    local base = (1-stone_cover)*(1-frost)*(1-coast)
                    local stone = stone_cover*(1-frost)*(1-coast)
                    local sediment = striae*.10 + crest*.19 + face*.18
                    local rock_r,rock_g,rock_b=.37+sediment,.34+sediment,.33+sediment*.69
                    local snow_r,snow_g,snow_b=.85,.91,.99
                    if detailed_relief then
                        -- Continuous altitude and the directional fold field
                        -- produce whole exposed faces rather than speckles.
                        -- Warm dry ridges reveal ochre layers; wet/cold faces
                        -- read as slate, with cool snow in their shadow.
                        local oxidized=clamp((temperature-.37)*2.9,0,1)
                            *clamp((.69-moisture)*2.9,0,1)
                        local band=elevation*17+crest*.69-incision*.61+(striae-.5)*.24
                        local lamina=1-math.abs(band-math.floor(band)-.51)*2
                        local seam=clamp((lamina-.60)*2.5,0,1)
                        local fracture=clamp(1-math.abs(striae-.47+incision*.41)*7.4,0,1)
                        local sheen=clamp((face-.35)*1.43+scarp*.43-lee*.34-fracture*.18*crest,0,.94)
                        -- Shade cold rock as a different surface from the
                        -- sunlit edge, with no global increase in sharpness.
                        local recess=clamp((.49-face)*2.35+lee*.28+incision*.45,0,.64)
                        rock_r=.205+sheen*.43+crest*.083+oxidized*(.14+seam*.17)-recess*.12
                        rock_g=.221+sheen*.41+crest*.063+oxidized*(.063+seam*.065)-recess*.086
                        rock_b=.254+sheen*.39+crest*.067-oxidized*(.043+seam*.068)-recess*.038
                        rock_r,rock_g,rock_b=rock_r*(1-seam*.16),rock_g*(1-seam*.19),rock_b*(1-seam*.13)
                        local summit=clamp((.46-temperature+uplift*.13+crest*.15-(1-face)*.052)*4.0,0,.94)
                            *clamp((elevation-.52)*4.2,0,1)*clamp((crest-.44)*2.7,0,1)
                        frost=math.max(frost,summit)
                        if broad_face then
                            -- Treat whole escarpments as exposed faces. A
                            -- shaded valley is not a dark tint on the same
                            -- green surface: it is a separate material bed.
                            local inland_bed=clamp((land-.77)*5.0,0,1)*(1-pole*.82)
                            local upland=clamp((elevation-.38)*2.65+crest*.40,0,1)
                            local angle=(face-.50)*.65+(broad_face-.50)*.95
                            local crag=clamp((upland*.74+crest*.45+math.abs(angle)*.48-.23)*2.02,0,1)
                            local crown=clamp((angle+.032)*4.7,0,1)
                            local wall=clamp((.082-angle)*3.95+incision*.47,0,1)
                            local bare_face=inland_bed*crag*clamp(.84-cover*.54,0,1)
                            local scree=inland_bed*clamp(wall*.64+ravine*.33,0,1)
                                *clamp(.58-crest*.28,0,1)
                            -- Deposits inherit the local climate and slope,
                            -- then fade into their own valley floor.
                            stone_cover=clamp(stone_cover+bare_face*(.35+crown*.35)
                                +scree*.31*(1-cover*.69),0,.96)
                            cover=cover*(1-bare_face*(.47+crown*.23))
                            local rock_weight=inland_bed*crag
                            relief=clamp(relief+rock_weight*(crown*.13-wall*.14),.36,1.33)
                            local mineral=clamp((striae-.35)*1.62+crest*.36,0,1)
                            local direct=crown*(.13+mineral*.15)
                            local shade=wall*(.17+fracture*.056)
                            -- Sky bounce carries visible scree and foliage
                            -- detail through the shadow without removing it.
                            local scatter=wall*rock_weight*(.13+striae*.28+mineral*.17)
                            local moist=clamp((moisture-.38)*2.4,0,1)
                            local chill=clamp((.47-temperature)*2.65,0,1)
                            soil_r=soil_r+scatter*(.062+(1-moist)*.045)
                            soil_g=soil_g+scatter*(.107+moist*.051)
                            soil_b=soil_b+scatter*(.142+chill*.069)
                            leaf_r=leaf_r+scatter*(.033+crown*.09)
                            leaf_g=leaf_g+scatter*(.120+crown*.09)
                            leaf_b=leaf_b+scatter*(.112+chill*.059)
                            rock_r=rock_r*(1-shade*rock_weight)+rock_weight*direct*(.74+oxidized*.42)
                            rock_g=rock_g*(1-shade*rock_weight)+rock_weight*direct*.66
                            rock_b=rock_b*(1-shade*rock_weight*.68)+rock_weight*(direct*.53+wall*.058)
                            -- The cap, exposed break and intrusion read as
                            -- separate material shapes, with climate and
                            -- slope coloring each surface rather than a
                            -- wash changing smoothly across the whole range.
                            local erosion=clamp(crag*.45+bare_face*.48+bed_edge*.53,0,1)
                            local open_bed=inland_bed*erosion*(1-cover*.69)
                            local cap=clamp(stone_bed*1.76+.08,0,1)*open_bed
                            local intrusion=clamp(-stone_bed*1.63-.12,0,1)*open_bed
                            local contact=bed_edge*clamp(.50+seam*.35+sheen*.54-fracture*.26,0,1)
                            local warm_rind=oxidized*(.48+mineral*.52)
                            local limestone=.29+.35*sheen+.14*crown
                            local basalt=.098+.29*sheen+.09*crest+scatter*.15
                            local mix=cap*(.37+.39*crown)
                            rock_r=rock_r+(limestone+warm_rind*.20-rock_r)*mix
                            rock_g=rock_g+(limestone+.06+warm_rind*.04-rock_g)*mix
                            rock_b=rock_b+(limestone+.12+chill*.10-warm_rind*.13-rock_b)*mix
                            mix=intrusion*(.53+.24*wall)
                            rock_r=rock_r+(basalt+warm_rind*.08-rock_r)*mix
                            rock_g=rock_g+(basalt+.047-rock_g)*mix
                            rock_b=rock_b+(basalt+.11+chill*.044-rock_b)*mix
                            rock_r=rock_r+contact*(.19+warm_rind*.19)
                            rock_g=rock_g+contact*(.17+warm_rind*.07)
                            rock_b=rock_b+contact*(.18+chill*.043)
                            stone_cover=clamp(stone_cover+cap*.27+contact*.16,0,.96)
                            soil_r=soil_r+cap*(.073+warm_rind*.11)-intrusion*.043
                            soil_g=soil_g+cap*.045-intrusion*.033
                            soil_b=soil_b+cap*.031+intrusion*.040
                            local cutout=clamp(author_shape*3,-.48,.57)*inland_bed
                            local lit=math.max(0,cutout)
                            rock_r=rock_r*(1+cutout*.58)+lit*.17
                            rock_g=rock_g*(1+cutout*.53)+lit*.15
                            rock_b=rock_b*(1+cutout*.41)+lit*.14
                            stone_cover=clamp(stone_cover+lit*.28,0,.96)
                            -- High, steep faces shed snow. Long shadowed
                            -- troughs retain it on the same cold mountain.
                            local retained=clamp((.47-temperature)*2.2,0,.62)
                            frost=clamp(frost*(1-bare_face*crown*.43)
                                +(1-frost)*scree*retained*.33,0,.95)
                        end
                        base,stone=(1-stone_cover)*(1-frost)*(1-coast),stone_cover*(1-frost)*(1-coast)
                        snow_r,snow_g,snow_b=.63+sheen*.32-lee*.064,.76+sheen*.22-lee*.033,.91+sheen*.075
                        if pole>0 then
                            -- Project detail in the pole's tangent plane.
                            -- Longitude cells compress into wedges at the rim;
                            -- snow drifts and rock faces should not follow them.
                            local z=math.sqrt(edge)
                            local side=ny>0 and 1 or -1
                            local px2,pz2=nx*56+z*28,z*61-nx*24+side*71
                            local roll=smooth_noise(px2*.52,pz2*.58,terrain_salt+2319)
                            local drift,drift_slope=smooth_noise(px2+(roll-.5)*8,
                                pz2+terrain*6,detail_salt+49837,true)
                            local silt=smooth_noise(px2*2.7+drift*5,pz2*2.3-roll*5,terrain_salt+8823)
                            local grain=clamp(.19+drift*.61+silt*.32,0,1)
                            local wind=clamp(.50+drift_slope*1.78+(grain-.50)*.51,.17,.91)
                            local shelf=clamp((elevation-.23)*2.1,0,1)
                            local exposed=clamp((.55-drift)*2.6+shelf*.18,0,1)
                            local cap=polar_weight
                            local cap_temp=temperature+((polar_material.heat or temperature)-temperature)*cap
                            local cap_wet=moisture+((polar_material.wet or moisture)-moisture)*cap
                            local drift_cover=clamp((.43-cap_temp)*4.0+
                                (drift-.43)*.80+cap_wet*.22-exposed*.26,0,.98)
                            -- Once the atmospheric bank clears, show
                            -- sheets of old snow and bare moraine rather
                            -- than another smooth white veil underneath.
                            local snowline=clamp((math.abs(ny)-.668)*9.1,0,1)
                            local channel=smooth_noise(px2*.31+pz2*.39+roll*4.9,
                                pz2*.48-px2*.21+drift*4.1,detail_salt+52319)
                            local face=clamp(.5+(wind-.5)*1.2+(channel-.48)*.4,0,1)
                            local scar=clamp((channel*.81+roll*.23+silt*.10-.55)*6.55,0,1)
                                *shelf*snowline
                            local blue_ice=clamp((.59-channel)*3.2,0,1)
                                *clamp((.44-cap_temp)*5.1+cap_wet*.35,0,1)*snowline
                            drift_cover=clamp(drift_cover*(1-.67*scar)+blue_ice*.19,0,.98)
                            frost=frost+(drift_cover-frost)*cap*.94
                            stone_cover=stone_cover+(clamp(exposed*shelf*.71+scar*.51,0,1)-stone_cover)*cap*.87
                            base,stone=(1-stone_cover)*(1-frost)*(1-coast),stone_cover*(1-frost)*(1-coast)
                            local light=.62+wind*.44+grain*.19+scar*(face-.54)*.27
                            relief=relief+(light-relief)*cap*.91
                            local slab=.24+wind*.30+grain*.22-scar*(.14-face*.12)
                            rock_r=rock_r+(slab*.95-rock_r)*cap*.86
                            rock_g=rock_g+(slab-rock_g)*cap*.86
                            rock_b=rock_b+(slab*1.19-rock_b)*cap*.86
                            local shade=blue_ice*(1-face)*.20
                            snow_r=snow_r+(.53+wind*.31+grain*.10-shade*1.4-snow_r)*cap
                            snow_g=snow_g+(.66+wind*.23+grain*.07-shade*.94-snow_g)*cap
                            snow_b=snow_b+(.82+wind*.13+grain*.035-shade*.40-snow_b)*cap
                        end
                    end
                    if sculpt then
                        -- In the interior, resolve terrain by the material
                        -- that actually covers it. Ordinary linear mixing
                        -- made rock, soil and crowns bleed into each other
                        -- even before lighting. The weaker material has a
                        -- transition band, not half a continent of tint.
                        local plain,woods,rock=base*(1-cover),base*cover,stone
                        local zone=clamp((land-shoreline-.07)*4.85,0,1)
                        local region=clamp(zone*(.83+crest*.18+incision*.18),0,.95)
                        local forest_mass=woods*woods*woods
                        local rock_mass=rock*rock*rock
                        local soil_mass=plain*plain*plain
                        local total=forest_mass+rock_mass+soil_mass
                        if total>1e-8 then
                            local amount=region*(base+stone)/total
                            plain,woods,rock=plain*(1-region)+soil_mass*amount,
                                woods*(1-region)+forest_mass*amount,rock*(1-region)+rock_mass*amount
                        end
                        -- Keep the shore and frost weights, as well as
                        -- all three materials' own internal shading. This
                        -- is a coverage choice, not a sharpness filter.
                        red=(soil_r*plain+leaf_r*woods+rock_r*rock+hue_r*(plain+woods)
                            +snow_r*frost+.70*coast)*relief
                        green=(soil_g*plain+leaf_g*woods+rock_g*rock+hue_g*(plain+woods)
                            +snow_g*frost+.61*coast)*relief
                        blue=(soil_b*plain+leaf_b*woods+rock_b*rock+hue_b*(plain+woods)
                            +snow_b*frost+.40*coast)*relief
                    else
                        red = ((soil_r*(1-cover)+leaf_r*cover+hue_r)*base +
                            rock_r*stone + snow_r*frost + .70*coast)*relief
                        green = ((soil_g*(1-cover)+leaf_g*cover+hue_g)*base +
                            rock_g*stone + snow_g*frost + .61*coast)*relief
                        blue = ((soil_b*(1-cover)+leaf_b*cover+hue_b)*base +
                            rock_b*stone + snow_b*frost + .40*coast)*relief
                    end
                    local ledge = cliff * clamp(1-(land-shoreline)/.115,0,1)
                        * (.42+clamp(.24+fine*.56,0,.5))
                    if ledge > 0 then
                        local strata = clamp(.44 + facing*.30 + slope*.63 + fine*.20,.33,.79)
                        red = red*(1-ledge) + strata*ledge
                        green = green*(1-ledge) + (strata-.055)*ledge
                        blue = blue*(1-ledge) + (strata-.080)*ledge
                    end
                    if sculpt then
                        -- Roll off diffuse land highlights before packing to
                        -- 8 bits. Scaling all channels together keeps the
                        -- rock pigment; per-channel clipping bleaches it.
                        local peak=math.max(red,green,blue)
                        if peak>.74 then
                            local excess=peak-.74
                            local gain=(.74+.23*excess/(.23+excess))/peak
                            red,green,blue=red*gain,green*gain,blue*gain
                        end
                    end
                elseif geography_context then
                    -- A restrained geographic underlay keeps the same coast as
                    -- the biome view, without replacing the thematic data colors.
                    local coast = land - shoreline
                    local dry_land = clamp(0.5 + coast * 6.5, 0, 1)
                    local shore = clamp(1 - math.abs(coast) * 13, 0, 1)
                    local contour = dry_land * (0.78 + terrain * 0.30) + shore * 0.34
                    red = red * .80 + .095 * contour
                    green = green * .82 + .163 * contour
                    blue = blue * .90 + .070 * contour + .023 * (1 - dry_land)
                end

                local light, atmosphere, alpha
                if fields and fields.light[output] ~= nil then
                    light, atmosphere, alpha = fields.light[output], fields.atmosphere[output], fields.alpha[output]
                else
                    local normal_z = math.sqrt(edge)
                    light = clamp(0.63 + normal_z * 0.35 - nx * 0.20 + ny * 0.17, 0.38, 1.12)
                    atmosphere = (1 - normal_z) ^ 5 * clamp(0.44 - nx * 0.24 + ny * 0.26, 0.12, 0.88)
                    alpha = clamp(edge * 52, 0, 1)
                    if fields then
                        fields.light[output], fields.atmosphere[output], fields.alpha[output] = light, atmosphere, alpha
                    end
                end
                local texture = biome_layer and (.97+fine*.09) or (0.84 + terrain * 0.30)
                red, green, blue = red * light * texture, green * light * texture, blue * light * texture
                if stellar_gain then
                    -- More colour falls away on the dim side; the underlying
                    -- coastline and selection area never change with lighting.
                    local twilight = clamp((.97 - light) * 2.45, 0, 1) * dusk_strength
                    local shade = stellar_gain * (1 - twilight*.57)
                    red, green, blue = red * shade * (1 - twilight*.64),
                        green * shade * (1 - twilight*.34), blue * shade + twilight*.038
                end
                if biome_layer then
                    local cloud_alpha = not external_clouds and
                        clamp((cloud + detail * 0.25 - 0.78) * 1.32, 0, is_water and 0.085 or 0.43) or 0
                    if cloud_alpha > 0 then
                        red,green,blue = red * (1-cloud_alpha) + cloud_alpha,
                            green * (1-cloud_alpha) + cloud_alpha,blue * (1-cloud_alpha) + cloud_alpha
                    end
                    if is_water and detail > .90 then
                        local glint = clamp(detail-.90,0,.08)
                        red,green,blue = red+glint*.12,green+glint*.28,blue+glint*.38
                    end
                end
                red = red * (1 - atmosphere) + (0.29 - (rim_cool or 0)) * atmosphere
                green = green * (1 - atmosphere) + (0.72 - (rim_cool or 0)*.37) * atmosphere
                blue = blue * (1 - atmosphere) + atmosphere
                -- GUI alpha blending expects premultiplied RGB in dynamic textures.
                -- Bright scarp faces can exceed white before applying
                -- the planet mask. Clamp first to preserve premultiplied
                -- channels at the limb; the ordinary map is unchanged.
                if sculpt then
                    red,green,blue=math.min(1,red),math.min(1,green),math.min(1,blue)
                end
                pixels[output] = string.char(byte(red * alpha), byte(green * alpha), byte(blue * alpha), byte(alpha))
            end
        end
        if row_sink then
            row_sink(py,pixels)
            output=0
        end
        if row_checkpoint then row_checkpoint(py + 1, height) end
    end

    if not row_sink then return table.concat(pixels) end
end

-- Sample the art as a repeatable material, never as a predetermined map.
-- Seeded longitude, latitude and terrain warp place the crown clusters.
local function canopy_tone(tile,sx,sy,warp,seed)
    local size=tile.width
    local x=(sx*.25+warp*.13)*size+seed%size
    local y=(sy/3-warp*.09)*size+math.floor(seed/size)%size
    local ix,iy=math.floor(x),math.floor(y)
    local fx,fy=x-ix,y-iy
    local ax,bx=ix%size,(ix+1)%size
    local north,south=(iy%size)*size,((iy+1)%size)*size
    local p=tile.tones
    local nw,ne=p:byte(north+ax+1),p:byte(north+bx+1)
    local sw,se=p:byte(south+ax+1),p:byte(south+bx+1)
    return ((nw+(ne-nw)*fx)*(1-fy)+(sw+(se-sw)*fx)*fy)/255
end

-- Rivers are a decorative inference from the world, not a second water
-- simulation. Each land cell sheds toward a strictly lower neighbour.
-- Only linked catchments that reach a sea are drawn in the detailed texture.
local function channel_rows(regions, land, heights, columns, rows, size, seed, checkpoint)
    local down, coastal, order, flow = {}, {}, {}, {}
    local function id(x, y)
        if y >= 1 and y <= rows then return (y-1)*columns+(x-1)%columns+1 end
    end
    for i,region in ipairs(regions) do
        if land[i]>0 then
            local x,y=(i-1)%columns+1,math.floor((i-1)/columns)+1
            local best,chosen=0,nil
            for oy=-1,1 do
                for ox=-1,1 do
                    local j=(ox~=0 or oy~=0) and id(x+ox,y+oy)
                    -- A diagonal cannot cut across two intervening sea cells.
                    -- Score the drop by length so diagonal flow isn't favoured.
                    if j and (ox==0 or oy==0 or land[id(x+ox,y)]+land[id(x,y+oy)]>0) then
                        local drop=(heights[i]-heights[j]-.012)*(ox*oy~=0 and .707 or 1)
                        if drop>best or (drop==best and chosen and j<chosen) then
                            best,chosen=drop,j
                        end
                    end
                end
            end
            local temp=region.climate_mean_temperature or region.temperature or .55
            local moisture=region.climate_mean_moisture or region.moisture or .55
            flow[i]=clamp((moisture-.44)*2.1,0,.98)*clamp((temp-.29)*3.2,0,1)
            down[i]=chosen
            order[#order+1]=i
        end
    end
    table.sort(order,function(a,b)
        return heights[a]==heights[b] and a<b or heights[a]<heights[b]
    end)
    for _,i in ipairs(order) do
        local j=down[i]
        coastal[i]=j and (land[j]==0 or coastal[j]) or false
    end
    local routes,feeders={},{}
    for k=#order,1,-1 do
        local i=order[k]
        local j=down[i]
        if coastal[i] then
            if land[j]>0 then flow[j]=flow[j]+flow[i] end
            local x=(i-1)%columns+1
            local ex=(j-1)%columns+1
            -- A seam is on the other side of the projected globe. Never
            -- connect it across the visible hemisphere with a straight line.
            if math.abs(x-ex)<=1 then
                if flow[i]>.31 then
                    routes[#routes+1]={i=i,j=j,flow=flow[i]}
                elseif flow[i]>.115 and land[j]>0 then
                    feeders[#feeders+1]={i=i,j=j,flow=flow[i],minor=true}
                end
            end
        end
    end
    local function by_flow(a,b)
        return a.flow==b.flow and a.i<b.i or a.flow>b.flow
    end
    table.sort(routes,by_flow)
    table.sort(feeders,by_flow)
    local out,tributary,mouths={},{},{}
    local visible_count=math.min(26,#routes)
    local paint_count=visible_count
    local trunk={}
    for idx=1,visible_count do
        local path=routes[idx]
        tributary[path.j]=true
        trunk[path.i]=true
    end
    -- The next stream order is derived from real upland drainage. Show
    -- the strongest one at each confluence, only if the downstream branch
    -- already exists on screen. Small tributaries never become new mouths.
    local fork={}
    for _,path in ipairs(feeders) do
        if trunk[path.j] and not fork[path.j] then
            paint_count=paint_count+1
            routes[paint_count]=path
            tributary[path.j]=true
            fork[path.j]=true
            if paint_count-visible_count==12 then break end
        end
    end
    local floor,ceil,sqrt=math.floor,math.ceil,math.sqrt
    for idx=1,paint_count do
        local path=routes[idx]
        local ax,ay=(path.i-1)%columns+1,floor((path.i-1)/columns)+1
        local bx,by=(path.j-1)%columns+1,floor((path.j-1)/columns)+1
        local dx,dy=bx-ax,by-ay
        local bend=(noise_sample(ax+73,ay-29,seed*257+17391)-.5)*.49
        local radius=clamp(.52+sqrt(path.flow)*.67,.88,2.33)*size/448
        if path.minor then radius=radius*.81 end
        -- Carry suspended material seaward only from an actual terminal
        -- leg. The atlas later clips these fans to the real wet shelf.
        if land[path.j]==0 then
            local t=.605
            local curve=bend*(.66+.34*math.sin(t*6.283))*4*t*(1-t)
            local mx,my=ax+t*dx-curve*dy,ay+t*dy+curve*dx
            local v=1-(my-.5)/rows
            local ny=v*2-1
            local scale=sqrt(math.max(0,1-ny*ny))
            local px,py=(.5+(mx-(columns+1)*.5)*scale/columns)*size-.5,v*size-.5
            local distance=sqrt(dx*dx+dy*dy)
            local f=clamp(path.flow*.25,.26,.88)
            local long=size*(.014+f*.023)
            local wide=size*(.006+f*.016)
            local ex,ey=dx*scale/columns,-dy/rows
            local norm=sqrt(ex*ex+ey*ey)
            if distance>0 and norm>0 then
                ex,ey=ex/norm,ey/norm
                for yy=math.max(0,floor(py-long)),math.min(size-1,ceil(py+long)) do
                    local field=mouths[yy]
                    for xx=math.max(0,floor(px-long)),math.min(size-1,ceil(px+long)) do
                        local ox,oy=xx-px,yy-py
                        local along=(ox*ex+oy*ey)/long
                        local across=(-ox*ey+oy*ex)/wide
                        local fan=clamp(1-along*along-(across/(.81+clamp(along+.37,0,1)*.32))^2,0,1)
                        if fan>0 then
                            if not field then field={};mouths[yy]=field end
                            field[xx]=math.max(field[xx] or 0,fan*fan*f)
                        end
                    end
                    if checkpoint then checkpoint(0,size) end
                end
            end
        end
        local joined=tributary[path.i]
        local count=math.max(1,ceil(size*(math.abs(dx)/columns+math.abs(dy)/rows)*1.8))
        for step=0,count do
            local t=step/count
            local pulse=math.sin(t*12.566+.37)
            local curve=(bend*(.66+.34*math.sin(t*6.283))+pulse*.037)*4*t*(1-t)
            local x,y=ax+t*dx-curve*dy,ay+t*dy+curve*dx
            local v=1-(y-.5)/rows
            local ny=v*2-1
            local u=.5+(x-(columns+1)*.5)*sqrt(math.max(0,1-ny*ny))/columns
            local px,py=u*size-.5,v*size-.5
            local taper=joined and 1 or clamp(t*5.9,0,1)
            local span=radius*(.46+.54*taper)*(.96+pulse*.10)
            -- The channel keeps its original width. A wider dry apron
            -- describes the valley instead of making the water a thread
            -- drawn across unrelated terrain.
            local floodplain=not path.minor and clamp((path.flow-.56)*1.25,0,2.1) or 0
            local apron=radius*(.54+clamp(path.flow*.18,0,.68)+floodplain)*taper
            local bed=span+(1.0+radius*.42)+apron
            local ramp=1.65+floodplain*radius*.93
            -- Tapered minor tributaries narrow to a half-lit seam rather
            -- than inheriting the broad fill of their receiving river.
            for row=math.max(0,floor(py-bed)),math.min(size-1,ceil(py+bed)) do
                local py2=(row-py)^2
                for col=math.max(0,floor(px-bed)),math.min(size-1,ceil(px+bed)) do
                    local d2=(col-px)^2+py2
                    if d2<bed*bed then
                        local field=out[row]
                        if not field then field={};out[row]=field end
                        local natural=field[col] or 0
                        local old_water=floor(natural/256)
                        local distance=sqrt(d2)
                        local bank=math.max(natural-old_water*256,byte(clamp((bed-distance)/ramp,0,1)*taper))
                        local water=math.max(old_water,byte(clamp((span-distance)*.88,0,1)*taper))
                        field[col]=water*256+bank
                    end
                end
            end
        end
        if checkpoint then checkpoint(0,size) end
    end
    return out,visible_count,mouths
end

-- Snapshot the living producers before the asynchronous painter starts.
-- Per-region pigments are artistic responses to lineage, leaf traits and
-- adaptation. Empty land gets no canopy accent, even when the biome is wet.
function M.canopy_profiles(regions,species)
    local profiles,sources={},{}
    for _,producer in ipairs(species or {}) do
        if producer.role=="producer" and not producer.extinct then
            local traits=producer.traits or {}
            local optimum=traits.thermal_optimum or .55
            local id=tostring(producer.lineage_id or producer.id):match("^[^/]+") or ""
            local code=0
            for j=1,#id do code=(code*31+id:byte(j))%65521 end
            local character=noise_sample(code,19,48317)
            -- A lineage resolves a dominant phenotype, so two pigments
            -- do not average into a uniform green across mixed populations.
            local ecotype=tostring(producer.lineage_id or producer.id)
            local branch=code
            for j=#id+1,#ecotype do branch=(branch*31+ecotype:byte(j))%65521 end
            local drift=noise_sample(branch,37,11021)
            local tint=clamp(.17+character*.27+drift*.38+(.66-optimum)*1.13+
                ((traits.resilience or .5)-(traits.defense or .5))*.22,.02,.98)
            sources[#sources+1]={
                populations=producer.populations or {},optimum=optimum,tint=tint,
                spread=clamp(.19+character*.27+drift*.29+(optimum-.48)*.35+
                    (traits.resilience or .5)*.124,.10,.95),
                cool=clamp((.59-optimum)*1.38+character*.54+
                    (traits.resilience or .5)*.23-.13,0,1),
                warm=clamp((optimum-.34)*1.28+(1-character)*.51+
                    (traits.defense or .5)*.22-.12,0,1),
            }
        end
    end
    for i,region in ipairs(regions) do
        if region.biome~="ocean" then
            local population,cool,warm,violet,gold,spread=0,0,0,0,0,0
            local temp=region.climate_mean_temperature or region.temperature or .55
            for _,producer in ipairs(sources) do
                local amount=producer.populations[i] or 0
                if amount>.5 then
                    local fit=1-clamp(math.abs(temp-producer.optimum)*1.25,0,.60)
                    local weight=math.sqrt(amount)*fit
                    population=population+weight
                    cool,warm=cool+weight*producer.cool,warm+weight*producer.warm
                    spread=spread+weight*producer.spread
                    local presence=clamp(weight*.215,0,1)
                    violet=math.max(violet,clamp((producer.tint-.30)*1.78,0,1)*presence)
                    gold=math.max(gold,clamp((.69-producer.tint)*1.81,0,1)*presence)
                end
            end
            if population>0 then
                local density=clamp(population*.24,0,1)
                profiles[i]={cool=cool/population*density,warm=warm/population*density,
                    violet=violet,gold=gold,spread=spread/population,density=density}
            end
        end
    end
    return profiles
end

-- Spread small canopy groups along real forest belts. Reserve a few
-- larger illustrated groves for healthy, separated lowland focal points.
local function stand_rows(regions,size,seed,art,insolation,sculpt,checkpoint,pigments)
    if not art then return {},0,0 end
    local result,candidates,count={},{},0
    local ridges,landforms={},0
    local light=clamp(.65+.04*(tonumber(insolation) or 9),.67,1)
    local salt=(seed+8783)*144269
    local function stamp(px,py,w,h,image,tone,wet,cool,flip,feature,stone,region,leaf,lean,foot)
        w,h=math.max(7,math.floor(w)),math.max(6,math.floor(h))
        local x,y=math.floor(px-w*.5),math.floor(py-h*.19)
        local shadow=math.max(3,math.floor(h*(feature and .24 or .15)))
        local item={x=x,w=w,y=y,h=h,art=image,light=tone,wet=wet,
            cool=cool,flip=flip,feature=feature,shadow=shadow,stone=stone,region=region,leaf=leaf,lean=lean,foot=foot}
        for iy=math.max(0,y-shadow),math.min(y+h-1,size-1) do
            local line=result[iy]
            if not line then line={}; result[iy]=line end
            line[#line+1]=item
        end
        if stone then landforms=landforms+1 else count=count+1 end
    end
    for row=1,8 do
        for col=1,16 do
            local r=regions[(row-1)*16+col]
            local family=art[r.biome]
            local rock=art.geology and art.geology[r.biome]
            if rock then
                local altitude=r.elevation or .55
                local dry=1-(r.climate_mean_moisture or r.moisture or .55)
                local alpine=r.biome=="alpine"
                local temp=r.climate_mean_temperature or r.temperature or .55
                local open=r.biome=="savanna" or r.biome=="grassland"
                local forest=r.biome=="temperate_forest" or r.biome=="boreal_forest" or r.biome=="rainforest"
                if (alpine and altitude>.62 or open and altitude>.56 and dry>.48
                    or r.biome=="desert" and altitude>.35 and dry>.53 and temp>.54
                    or forest and altitude>.55) then
                    local roll=noise_sample(col,row,salt+5557)
                    local gx=col+(roll-.5)*.24
                    local gy=row+(noise_sample(col,row,salt+5549)-.5)*.25
                    local lat=1-(gy-.5)/4
                    local projection=math.sqrt(1-lat*lat)
                    local lon=(gx-8.5)/8
                    local strike,sunface,cut=sculpt_sample(sculpt,gx,gy)
                    local visible=projection>.46 and math.abs(lon)<.88
                    -- Forest landmarks reveal actual outcrops on high
                    -- ridges, not slabs that replace an entire forest.
                    local exposed=not forest or strike+cut*.78>.18 or altitude>.69
                    if visible and exposed then
                        -- Anchor the flank along the change of illumination
                        -- across the underlying ridge, not an arbitrary angle.
                        local _,west=sculpt_sample(sculpt,gx-.12,gy)
                        local _,east=sculpt_sample(sculpt,gx+.12,gy)
                        local _,upper=sculpt_sample(sculpt,gx,gy-.10)
                        local _,lower=sculpt_sample(sculpt,gx,gy+.10)
                        local lean=clamp((west-east)*.64,-.20,.20)
                        local fall=clamp((lower-upper)*.19,-.12,.12)
                        ridges[#ridges+1]={px=size*(.5+lon*projection*.5),py=size*(.5+lat*.5),
                            score=altitude*.49+dry*.15+strike*.23+cut*.13+roll*.17,
                            sz=size*(.078+altitude*.029+roll*.018)*projection,
                            tone=light*(.66+sunface*.44),wet=1-dry,
                            cool=clamp((.55-temp)*1.6,0,.62),flip=lean<0,lean=lean,fall=fall,
                            image=rock[1],extra=rock[2],alpine=alpine,index=(row-1)*16+col,
                            forest=forest,biome=r.biome}
                    end
                end
            end
            local crown=family and family[1]
            local leaf=pigments and pigments[(row-1)*16+col]
            local life=r.biomass or 0
            if crown and life>.23 then
                local wet=r.climate_mean_moisture or r.moisture or .55
                local high=r.elevation or .55
                local temp=r.climate_mean_temperature or r.temperature or .55
                local breadth=leaf and leaf.spread or .50
                local density=leaf and leaf.density or .30
                local odds=clamp(.14+life*.42+density*.22+(wet-.55)*.32-high*.24,.09,.69)
                for patch=1,3 do
                    local roll=noise_sample(col*4+patch,row,salt)
                    local gx=col+(noise_sample(col,row*5+patch,salt+1843)-.5)*.51
                    local gy=row+(noise_sample(col,row*3+patch,salt+3689)-.5)*.48
                    local lat=1-(gy-.5)/4
                    local projection=math.sqrt(1-lat*lat)
                    local lon=(gx-8.5)/8
                    local px,py=size*(.5+lon*projection*.5),size*(.5+lat*.5)
                    local strike,sunface,cut=sculpt_sample(sculpt,gx,gy)
                    local tone=light*(.67+.12*projection+.35*sunface)
                    local cool=clamp((.55-temp)*1.8,0,.4)
                    local flip=roll<odds*.41
                    if roll<odds*(patch==1 and 1 or (patch==2 and .62 or .24)) then
                        local spread=(.014+.030*clamp(life,0,1)+.008*wet)
                            *(.83+.29*noise_sample(col*3+patch,row,salt+7261))
                            *(patch==1 and 1 or (patch==2 and .69 or .44))
                        local lean=clamp((sunface-.5)*.48,-.17,.17)
                        local span=spread*(.79+breadth*.39)
                        local height=spread*((r.biome=="boreal_forest" and .76 or .58)-breadth*.24)
                        stamp(px,py,size*span*projection,size*height,
                            crown,tone,wet,cool,flip,false,nil,nil,leaf,lean)
                    end
                    local score=life*.66+wet*.25+cut*.20-strike*.22-high*.19+projection*.12+roll*.10
                    if patch==1 and life>.57 and density>.20 and high<.72 and projection>.70 and math.abs(lon)<.79 then
                        local _,west,west_cut=sculpt_sample(sculpt,gx-.22,gy)
                        local _,east,east_cut=sculpt_sample(sculpt,gx+.22,gy)
                        local tilt=clamp((east-west)*.74+(west_cut-east_cut)*.69,-.38,.38)
                        local sheltered=clamp(.55+cut*.71-strike*.41,.25,.90)
                        candidates[#candidates+1]={px=px,py=py,score=score,sz=(.059+life*.033)*size,
                            tone=tone,wet=wet,cool=cool,flip=flip,crown=crown,hero=family[2] or crown,leaf=leaf,
                            tall=r.biome=="boreal_forest" and .72 or .60,index=(row-1)*16+col,
                            tilt=tilt,breadth=breadth,sheltered=sheltered}
                    end
                end
            end
        end
        if checkpoint then checkpoint(row,9) end
    end
    table.sort(candidates,function(a,b)
        return a.score>b.score or (a.score==b.score and a.index<b.index)
    end)
    local featured={}
    for _,q in ipairs(candidates) do
        if #featured>=3 then break end
        local separate=true
        for _,previous in ipairs(featured) do
            if (q.px-previous.px)^2+(q.py-previous.py)^2<(size*.175)^2 then separate=false; break end
        end
        if separate then
            featured[#featured+1]=q
            -- Paint a belt of crowns that has a dark rooted interior
            -- and a broken edge. No isolated giant tree viewed from orbit.
            for k=1,4 do
                local offset=({-.33,-.105,.13,.32})[k]
                local chip=noise_sample(q.index,k,salt+13933)
                local x=q.px+q.sz*(offset+(chip-.5)*.11)
                local y=q.py+q.sz*(offset*q.tilt+.07-q.sheltered*.09+(chip-.5)*.065)
                local middle=k==2 or k==3
                local w=q.sz*(.33+q.breadth*.19+chip*.09+(middle and .07 or 0))
                local h=w*q.tall*(.94-q.breadth*.30+chip*.27)
                local crown=middle and chip>.48 and q.hero or q.crown
                stamp(x,y,w,h,crown,q.tone*(.76+chip*.23),q.wet,q.cool,
                    (chip>.53)~=q.flip,true,nil,nil,q.leaf,q.tilt*.28)
            end
        end
    end
    table.sort(ridges,function(a,b)
        return a.score>b.score or (a.score==b.score and a.index<b.index)
    end)
    local mountains,types={},{}
    for _,q in ipairs(ridges) do
        if #mountains>=4 then break end
        local family=q.forest and "forest" or q.alpine and "alpine" or q.biome
        local separate=(types[family] or 0)<2
        for _,previous in ipairs(mountains) do
            if (q.px-previous.px)^2+(q.py-previous.py)^2<(size*.16)^2 then separate=false; break end
        end
        if separate then
            mountains[#mountains+1]=q
            types[family]=(types[family] or 0)+1
            -- First lay the lower bench, then the back of the massif,
            -- finally its surviving narrow shoulder. Chip texture and
            -- lithology come from authored pieces; placement is procedural.
            local arm=q.flip and -1 or 1
            if q.extra then
                stamp(q.px+arm*q.sz*.22,q.py-q.sz*(.092+q.fall),q.sz*.93,q.sz*(q.alpine and .42 or .30),
                    q.extra,q.tone*.85,q.wet,q.cool,q.flip,true,true,q.biome,nil,q.lean*.42,.10)
            end
            stamp(q.px-arm*q.sz*.091,q.py,q.sz*(1.09+math.abs(q.lean)),
                q.sz*(q.alpine and .54 or q.forest and .36 or .42),
                q.image,q.tone,q.wet,q.cool,q.flip,true,true,q.biome,nil,q.lean,q.forest and .14 or .07)
            if q.extra then
                stamp(q.px-arm*q.sz*.24,q.py+q.sz*q.fall,q.sz*.58,q.sz*(q.alpine and .47 or .34),
                    q.extra,q.tone*.94,q.wet,q.cool,not q.flip,true,true,q.biome,nil,q.lean*.60,.16)
            end
        end
    end
    return result,count,landforms
end

local function stand_pixel(pixel,px,py,span,terrain_face,terrain_mass,terrain_cut,host_cover)
    local x,y=px-span.x,py-span.y
    local r,g,b,alpha=string.byte(pixel,1,4)
    local base_x=(x+.5)/span.w
    local shade=clamp(1-((base_x-.63)*2.30)^2-((y+1.4)/span.shadow)^2,0,1)
        *(span.feature and .62 or .36)
    local cr,cg,cb,ca=0,0,0,0
    if y>=0 then
        local art=span.art
        local shifted=base_x-(span.lean or 0)*(y/span.h-.25)
        local u=clamp((span.flip and 1-shifted or shifted)*art.width-.5,0,art.width-1)
        local v=clamp((y+.5)/span.h*art.height-.5,0,art.height-1)
        local ax,ay=math.floor(u),math.floor(v)
        local bx,by=math.min(ax+1,art.width-1),math.min(ay+1,art.height-1)
        local tx,ty=u-ax,v-ay
        local ar,ag,ab,aa=string.byte(art.buffer,(ay*art.width+ax)*4+1,(ay*art.width+ax)*4+4)
        local br,bg,bb,ba=string.byte(art.buffer,(ay*art.width+bx)*4+1,(ay*art.width+bx)*4+4)
        local dr,dg,db,da=string.byte(art.buffer,(by*art.width+ax)*4+1,(by*art.width+ax)*4+4)
        local er,eg,eb,ea=string.byte(art.buffer,(by*art.width+bx)*4+1,(by*art.width+bx)*4+4)
        local f,g,h,k=(1-tx)*(1-ty),tx*(1-ty),(1-tx)*ty,tx*ty
        cr=ar*f+br*g+dr*h+er*k
        cg=ag*f+bg*g+dg*h+eg*k
        cb=ab*f+bb*g+db*h+eb*k
        ca=aa*f+ba*g+da*h+ea*k
    end
    if span.stone then
        -- The atlas supplies only short fractures and bedding. Relight
        -- every fragment with the host surface so its lit edge can cross
        -- into shadow and eroded pieces fade into the material underneath.
        local foot=span.foot or 0
        local base=clamp((y+.4-span.h*foot)/math.max(1,span.h*(.43+foot*.31)),0,1)
        base=base*base*(3-2*base)
        local edge=clamp(base_x*5.7,0,1)*clamp((1-base_x)*5.7,0,1)
        local exposure=clamp(.27+terrain_mass*.78+terrain_cut*.30,0,.83)
        local seam=base*edge*(.47+exposure*.38)*ca/255
        -- Premultiplied asset data: normalize only when there is detail.
        local inv=1/math.max(1,ca)
        local lith=clamp((cr*.31+cg*.55+cb*.14)*inv,0,1)
        local light=clamp((terrain_face-.31)*1.69,0,1)
        local cool=span.cool
        local moist=span.wet
        local mineral=clamp(.19+light*.32+span.light*.11+(lith-.45)*.57,0,1)
        local iron=clamp((1-moist)*(.62-cool*.52),0,.55)
        local shadow=shade*.14*exposure
        local carrier=(1-seam*.66)*(1-shadow)
        local rr=alpha*(mineral*(.89+iron*.55)+light*.055)*seam*.66
        local gg=alpha*(mineral*(.95+iron*.10)+light*.042)*seam*.66
        local bb=alpha*(mineral*(1.04-iron*.20)+cool*.11+(1-light)*.06)*seam*.66
        return string.char(math.min(alpha,math.floor(r*carrier+rr+.5)),
            math.min(alpha,math.floor(g*carrier+gg+.5)),
            math.min(alpha,math.floor(b*carrier+bb+.5)),alpha)
    end
    -- Let the underlying biome tint the distant crowns. Their bases
    -- disappear into the slope rather than looking like pinned decals.
    local root=clamp((y+.4)/math.max(1,span.h*.29),0,1)
    local rooted=clamp((host_cover-.10)*2.60,0,1)
    local density=(span.feature and .88 or .69)*root*rooted*(1-terrain_mass*.25)
    local mix=(1-shade*.29*rooted)*(1-ca*density/255)
    local l=span.light*(.66+terrain_face*.52)*density*alpha/255
    local wet=clamp((span.wet-.41)*1.8,0,1)
    local leaf=span.leaf
    local lilac=leaf and clamp((leaf.cool-.35)*1.9,0,.57) or 0
    local resin=leaf and clamp((leaf.warm-.35)*1.7,0,.61) or 0
    local crown_light=clamp((cg-cr*.55)/math.max(1,ca),0,.64)
    local tint=clamp(crown_light*1.65,0,1)
    local rr=(cr*.95+cg*.084)*(1-span.cool*.44-wet*.17)+ca*tint*(lilac*.20+resin*.19)
    local gg=(cg*(1.04+wet*.18)+ca*.038)*(1-lilac*tint*.26)+ca*tint*resin*.095
    local bb=cb+ca*(span.cool*.26+wet*.09+tint*lilac*.30)
    return string.char(math.min(alpha,math.floor(r*mix+rr*l+.5)),
        math.min(alpha,math.floor(g*mix+gg*l+.5)),
        math.min(alpha,math.floor(b*mix+bb*l+.5)),alpha)
end

function M.detail_surface(regions,colors,seed,size,ocean,insolation,checkpoint,canopy_tile,stand_art,pigments,air_density,air_haze,scene_light,relief_atlas)
    local columns,rows=16,8
    local land,sediment,height,forest,sea_ice={},{},{},{},{}
    local lilac,resin,violet,gold={},{},{},{}
    local coastal_heat,coastal_wet={},{}
    for i,r in ipairs(regions) do
        local dry=r.biome~="ocean" and 1 or 0
        coastal_heat[i]=dry*(r.climate_mean_temperature or r.temperature or .55)
        coastal_wet[i]=dry*(r.climate_mean_moisture or r.moisture or .55)
        land[i]=dry
        sea_ice[i]=M.sea_ice_strength(r)
        height[i]=dry*(r.elevation or .55)
        local wooded=r.biome=="temperate_forest" or r.biome=="boreal_forest" or r.biome=="rainforest"
        local leaf=pigments and pigments[i]
        forest[i]=wooded and clamp((r.biomass or 0)*1.5,0,1) or 0
        lilac[i]=leaf and leaf.cool*forest[i] or 0
        resin[i]=leaf and leaf.warm*forest[i] or 0
        violet[i]=leaf and (leaf.violet or 0)*forest[i] or 0
        gold[i]=leaf and (leaf.gold or 0)*forest[i] or 0
        sediment[i]=dry*clamp(((r.temperature or .55)-.33)*2.1,0,1)
            *clamp((.88-(r.moisture or .55))*2.4,0,1)
    end
    local raster_seed=math.floor(math.abs(tonumber(seed) or 1))%65521
    local coast_salt=(raster_seed+419)*144269
    local shore_salt=(raster_seed+887)*144269
    local detail_salt=(raster_seed+4099)*144269
    local river_rows,channels,mouth_rows=channel_rows(regions,land,height,columns,rows,size,raster_seed,checkpoint)
    local sculpt=sculpt_orbital(regions,land,height,raster_seed,checkpoint,relief_atlas)
    local stands,stand_count,landforms=stand_rows(regions,size,raster_seed,stand_art,insolation,sculpt,checkpoint,pigments)
    -- Sectors in the last geographical row converge at one pole.
    -- Use their climate as a whole for the visible polar atmosphere
    -- instead of letting the ends of those sectors paint long straight rays.
    local function polar_condition(row)
        local cold,wet,pack=0,0,0
        for i=row*columns+1,(row+1)*columns do
            local r=regions[i]
            cold=cold+clamp((.56-(r.climate_mean_temperature or r.temperature or .55))*2.45,0,1)
            wet=wet+(r.moisture or .55)
            pack=pack+sea_ice[i]
        end
        return {cold=cold/columns,wet=wet/columns,pack=pack/columns}
    end
    local north_cap,south_cap=polar_condition(0),polar_condition(rows-1)
    local density,haze=clamp(air_density or .64,0,1),clamp(air_haze or .37,0,1)
    local sun_r,sun_g,sun_b,sky_r,sky_g,sky_b,sky_strength=1,.99,.97,.25,.47,.74,1
    if scene_light then
        sun_r,sun_g,sun_b=scene_light.sun_r,scene_light.sun_g,scene_light.sun_b
        sky_r,sky_g,sky_b=scene_light.sky_r,scene_light.sky_g,scene_light.sky_b
        sky_strength=scene_light.strength
    end
    local finished={}
    local function coat_row(py,pixels)
        local rivers,mouths=river_rows[py],mouth_rows[py]
        local v=(py+.5)/size
        local ny=v*2-1
        local scale=math.sqrt(1-ny*ny)
        local sy=rows+.5-v*rows
        local y0=math.floor(sy)
        local ty=sy-y0
        local n=(clamp(y0,1,rows)-1)*columns
        local s=(clamp(y0+1,1,rows)-1)*columns
        for px=0,size-1 do
            local u=(px+.5)/size
            local nx=u*2-1
            if math.abs(nx)<scale then
                local sx=(columns+1)*.5+nx*columns*.5/scale
                local x0=math.floor(sx)
                local tx=sx-x0
                local w,e=(x0-1)%columns+1,x0%columns+1
                local nw,ne,sw,se=n+w,n+e,s+w,s+e
                local a,b,c,d=(1-tx)*(1-ty),tx*(1-ty),(1-tx)*ty,tx*ty
                local cover=land[nw]*a+land[ne]*b+land[sw]*c+land[se]*d
                local stream=rivers and rivers[px]
                local stream_land=stream and cover>=.85
                if cover>.15 and cover<.85 then
                    local x,y=u*224,v*112
                    local broad=(smooth_noise(x*.52,y*.52,coast_salt)-.5)*.30
                    local fine=smooth_noise(x*2.61,y*2.61,shore_salt)-.5
                    local east_rise=(land[ne]-land[nw])*(1-ty)+(land[se]-land[sw])*ty
                    local south_rise=(land[sw]-land[nw])*(1-tx)+(land[se]-land[ne])*tx
                    local high=(height[nw]*a+height[ne]*b+height[sw]*c+height[se]*d)/cover
                    local strike,sunface,cut,platform=sculpt_sample(sculpt,sx,sy)
                    local threshold=orbital_shoreline(x,y,cover,broad,fine,east_rise,south_rise,shore_salt,high,cut)
                    local margin=cover-threshold
                    if stream then stream_land=margin>=0 end
                    if margin>-.31 and margin<.24 then
                        local sand=(sediment[nw]*a+sediment[ne]*b+sediment[sw]*c+sediment[se]*d)/cover
                        local heat=(coastal_heat[nw]*a+coastal_heat[ne]*b+coastal_heat[sw]*c+coastal_heat[se]*d)/cover
                        local wet=(coastal_wet[nw]*a+coastal_wet[ne]*b+coastal_wet[sw]*c+coastal_wet[se]*d)/cover
                        local warm=clamp((heat-.44)*3.1,0,1)
                        local cold=clamp((.55-heat)*3.25,0,1)
                        local runoff=clamp((wet-.45)*2.5,0,1)
                        -- Texture on land and under water follows the same
                        -- cross-shore terrain. Erosion opens coves; steep,
                        -- shadowed headlands keep a narrow, darker platform.
                        local cliff=clamp((high-.46+fine*.08)*3.7+strike*.22,0,1)
                        local nx=east_rise*.91
                        local ny=-south_rise*.91
                        local u2=x*(.49+nx*.17)+y*(.95+ny*.19)
                        local v2=y*(1.17-nx*.28)-x*(.58+ny*.22)
                        local grain=smooth_noise(u2*2.15,v2*2.68,detail_salt+317)
                        local stratum=smooth_noise(u2*3.39-grain*5.2,v2*5.3+fine*4.8,shore_salt+14827)
                        local r,g,blue,alpha=string.byte(pixels[px+1],1,4)
                        local strength,rr,gg,bb
                        if margin<0 then
                            local ice=(sea_ice[nw]*a+sea_ice[ne]*b+sea_ice[sw]*c+sea_ice[se]*d)
                                /math.max(.15,1-cover)
                            local river=mouths and mouths[px] or 0
                            -- The shelf is a sequence of flats and submerged
                            -- escarpments, not a second coastline. A broad
                            -- shoal can be visible through clear lowland water.
                            local facing=clamp(.20+sunface*.73+east_rise*.29+south_rise*.26,0,1)
                            local latitude=math.abs(v*2-1)
                            local inlet=smooth_noise(u2*.59+cut*6.4,v2*.91-strike*4.4,shore_salt+17351)
                            local flats=clamp((1-cliff)*(.34+sand*.40)+inlet*.17+platform*.53,0,1)
                            local canyon=clamp((.59-inlet)*2.34+cut*.24+river*.29,0,.81)
                            local bench=(.096+.276*flats)*(.72+inlet*.41)
                            local shelf=clamp(1+margin/bench,0,1)
                            local depth=1-shelf
                            local chute=clamp((grain*.34+stratum*.36+canyon*.44-.34)*2.1,0,1)
                            local lagoon=clamp((flats*.77+inlet*.53-chute*.32-.30)*1.62,0,1)
                            local terrace=clamp(1-math.abs(depth-(.35+(inlet-.5)*.24))*5.8,0,1)
                            local reef=terrace*flats*clamp((stratum+grain*.32-.43)*2.36,0,1)
                                *clamp(1-latitude*.86,0,1)
                            local bar=clamp(1-math.abs(depth-(.16+grain*.12))*7.5,0,1)
                                *clamp((inlet+stratum*.34-.41)*2.1,0,.88)*flats
                            local crest=clamp((grain*.60+stratum*.53+fine*.52-.53)*3.25,0,.92)
                            local foam=clamp(1+margin/(.009+.013*cliff),0,1)
                                *crest*(.21+cliff*.70)*(.32+.68*facing)
                            local shadow=cliff*(1-facing)*clamp(1+margin/.14,0,1)
                            local current=river*(.46+stratum*.54)*(1-ice*.96)*(1-cliff*.67)
                            -- Depth, scour and settled sand form broken
                            -- benches with their own outlines, not a blurred
                            -- cyan ribbon painted across every coastline.
                            -- Apply a depth profile across each shelf, then
                            -- cut it with tidal channels from the same
                            -- coastline. The wide bank is a surface with a
                            -- lip and a drop, not a coloured coastal stroke.
                            local flood=clamp((canyon*.62+inlet*.56+cut*.24-.43)*2.8,0,.95)
                            local bench_edge=.49+lagoon*.29+(inlet-.5)*.24
                            local floor_height=bench_edge-depth-flood*.27+(grain-.5)*.064
                            -- The shelf forms a different shape behind a
                            -- low cape and below a steep rocky point. Its
                            -- bright edge is based on the same shoreline
                            -- depression that places the advancing water.
                            local indentation=clamp((threshold-.51)*5.2,-.69,.75)
                            floor_height=floor_height+indentation*(.10+flats*.18)
                            local platform_cap=clamp(floor_height*8.6+.5,0,1)*flats
                            local drop=clamp(1-math.abs(floor_height+.095)*6.5,0,1)*flats
                            local lip=clamp(1-math.abs(floor_height-.031)*16.2,0,1)*flats
                            local shallow=platform_cap*clamp(.21+facing*.73+bar*.25-depth*.24,0,1)
                            local pale=shallow*clamp((grain*.34+stratum*.47+sand*.33-.35)*2.25,0,.85)
                            local channel=flood*clamp((1-depth)*1.8,0,1)
                            local clarity=clamp(.37+facing*.37+flats*.31-latitude*.33-ice*.48,.10,.89)
                            local cove=clamp(.31+lagoon*.36+reef*.37-river*.21,0,1)
                            local glint=lip*clarity*clamp(.28+stratum*.85-flood*.61,0,1)
                            local lit=shallow*clarity*(1-cliff*.24-channel*.29)
                            strength=clamp((lit*.91+drop*.52+reef*.18+bar*.30+glint*.50+
                                foam*.60+shadow*.33+channel*.26)*(1-ice*.95)+current*.43,0,.91)
                            rr=math.max(.018,.021+lit*(.067+.084*sand)+pale*.33+
                                bar*.19+glint*.097+foam*.61+current*.07-drop*.019)
                            gg=math.max(.028,.155+lit*(.52+cove*.14)+pale*.20+reef*.13+bar*.15
                                +glint*.25+current*.14+foam*.47-shadow*.17-channel*.12-drop*.085)
                            bb=clamp(.40+lit*.37+pale*.14+reef*.15+glint*.17+current*.14+
                                foam*.42+drop*.10-shadow*.12-channel*.08,.16,.99)
                            -- Paint contiguous shelf bodies by their
                            -- sediment source. Luminous shallow carbonate
                            -- and silty green mouths have different shapes;
                            -- cold rocky banks keep blue channels.
                            local carbonate=clamp((warm*.84+sand*.47-runoff*.36-.16)*1.36,0,1)
                            local tide=clamp((inlet*.62+stratum*.38+cove*.44-.48)*2.55,0,1)
                            local shoal=carbonate*clamp((floor_height+.11)*4.2,0,1)
                                *tide*(1-current*.85)*(1-ice*.96)*(1-cliff*.89)
                            local plume=clamp((current*1.14+runoff*.30+lagoon*.18-.24)*2.30,0,1)
                                *platform_cap*(1-ice*.96)*(1-cliff*.77)
                            local wash=cold*cliff*(1-ice*.78)
                                *clamp(1+margin/.13,0,1)*clamp((crest-.15)*1.65,0,1)
                            local pearl=shoal*(.37+glint*.59+bar*.22)
                            rr=rr+pearl*.23+plume*.19+wash*.094
                            gg=gg+pearl*.34+plume*.23+wash*.18
                            bb=bb+pearl*.17-plume*.095+wash*.19
                            strength=clamp(strength+shoal*.24+plume*.17+wash*.21,0,.93)
                        else
                            local facing=clamp(.20+sunface*.73+east_rise*.29+south_rise*.26,0,1)
                            local beach=clamp(1-margin/(.018+sand*.050),0,1)*(1-cliff*.82)
                            local rim=clamp(1-margin/(.021+cliff*.045),0,1)*cliff
                            local serration=clamp((stratum*.62+grain*.53-.31)*1.63,0,1)
                            local drift=beach*clamp((grain-.23)*1.72,0,.95)
                            local reflect=clamp(sunface*.57+facing*.63+serration*.21-cut*.25,0,1)
                            local lit=reflect*reflect
                            local dark=(1-reflect)*(1-reflect)
                            local seam=rim*clamp((stratum-.26)*2.1,0,.93)
                            -- A steep shore has a narrow rock lip backed by
                            -- a separate face. Low banks stay gradual sand.
                            local ledge_width=.020+.014*cliff+.012*stratum
                            local lip=clamp(1-math.abs(margin-ledge_width)*62,0,1)*cliff
                                *clamp((stratum+cut*.24-.19)*1.8,0,1)
                            local wall=clamp(1-margin/ledge_width,0,1)*cliff
                            local face_shadow=wall*(.22+.78*dark)
                            strength=clamp(drift*(.31+sand*.40)+rim*(.25+serration*.24)
                                +lip*.38+face_shadow*.27,0,.92)
                            rr=.11+drift*(.35+sand*.30)+seam*(.12+lit*.37)+lip*(.16+lit*.34)-face_shadow*.095
                            gg=.17+drift*(.31+sand*.21)+seam*(.06+lit*.27)+lip*(.14+lit*.25)-face_shadow*.105
                            bb=.22+drift*.22+seam*(.12+lit*.17)+lip*(.13+lit*.17)-face_shadow*.075
                            -- Continue the material where sea meets land:
                            -- warm sand, marsh terraces and cold slate.
                            local plain=clamp(1-margin/(.067+.068*runoff+.052*sand),0,1)*(1-cliff*.82)
                            local terrace=plain*clamp((grain*.46+stratum*.54-.36)*2.11,0,1)
                            local estuary=terrace*runoff*clamp((1-high)*1.19,0,1)
                            local ochre=terrace*warm*(.26+sand*.74)
                            local slate=cold*rim*(.28+seam*.64+lip*.22)
                            rr=rr+ochre*.233-estuary*.058+slate*.062
                            gg=gg+ochre*.17+estuary*.16+slate*.101
                            bb=bb+ochre*.089+estuary*.082+slate*.178
                            strength=clamp(strength+ochre*.19+estuary*.24+slate*.24,0,.94)
                        end
                        if strength>0 then
                            local k=1-strength
                            pixels[px+1]=string.char(
                                math.min(alpha,math.floor(r*k+rr*alpha*strength+.5)),
                                math.min(alpha,math.floor(g*k+gg*alpha*strength+.5)),
                                math.min(alpha,math.floor(blue*k+bb*alpha*strength+.5)),alpha)
                        end
                    end
                elseif cover>=.85 then
                    -- Separate rooted canopy from exposed bedrock. Both
                    -- can contribute at their boundary; avoid a hard switch
                    -- that paints a continuous strip of only one material.
                    local canopy=forest[nw]*a+forest[ne]*b+forest[sw]*c+forest[se]*d
                    local high=height[nw]*a+height[ne]*b+height[sw]*c+height[se]*d
                    if canopy>.09 or high>.52 then
                        local x,y=u*224,v*112
                        local patch=smooth_noise(x*1.83+y*.33,y*2.28-x*.54,detail_salt+317)
                        local grain=smooth_noise(x*6.2,y*4.9,shore_salt+1987)
                        local strike,sunface,cut,_,face,bed,contact,ink,raised,hollow=
                            sculpt_sample(sculpt,sx,sy,"profiles")
                        -- A forest at this scale reads as contiguous
                        -- stands separated by terraces, not green grain.
                        -- Let the catchment guide canopy coverage before
                        -- adding the authored crown texture.
                        local catchment=canopy>.09 and smooth_noise(
                            x*.61+y*.28+cut*4.8,y*.83-x*.24+strike*3.1,detail_salt+15313) or .5
                        local shelter=clamp((cut*.67+(1-high)*.54-strike*.33)*1.75,0,1)
                        -- Closed crowns and open rock are distinct planes, not
                        -- two continuous transparent coats over the same color.
                        -- Broader hollows join forest, but exposed ridges break
                        -- its edge before the finer crown texture is sampled.
                        local climate=(coastal_wet[nw]*a+coastal_wet[ne]*b+
                            coastal_wet[sw]*c+coastal_wet[se]*d)/cover
                        local cliff=clamp((strike*.46+high*.62-cut*.29-.48)*2.65,0,1)
                        -- This break runs along the entire draining face.
                        -- Woodland and the sunlit exposed slab resolve to
                        -- different surfaces on either side of it. Smaller
                        -- gullies scallop the contact without breaking the
                        -- large silhouette into isolated noisy patches.
                        local divide=smooth_noise(x*.23+y*.34+cut*2.7,
                            y*.29-x*.19+strike*2.1,detail_salt+38677)
                        local spread=divide*.67+catchment*.25+shelter*.26
                            +patch*.081+grain*.022+(climate-.50)*.29-cliff*.20
                        -- The existing geological field decides which parts of
                        -- the ridge hold soil and which expose a cut face.
                        -- Resolve that contact before the crowns are painted.
                        local shoulder=(face-.50)*.80+(sunface-.50)*.43
                        local wall=clamp((strike*.46+high*.46-cut*.21+contact*.33-.40)*3.9,0,1)
                        local scarp=wall*clamp((contact*.48+math.abs(shoulder)*2.19+ink*.95+.12)*3.05,0,1)
                        -- Carry the connected plate and its drainage into
                        -- the final material pass. Otherwise an uphill
                        -- ridge disappears under interpolated biome tint.
                        local profiled=clamp((raised-.066)*5.5,0,.91)
                        local ravine=clamp((hollow-.037)*8.6,0,.84)
                        local slab_face=profiled*(1-ravine*.85)
                        local grove=clamp((spread-.40-scarp*.13-slab_face*.18+ravine*climate*.16)*19.8,0,1)
                        local treeline=grove*canopy
                        local cap=clamp((math.abs(ny)-.65)*3.1,0,1)
                        local exposed=clamp((.455-spread)*12.8,0,1)
                        local rocks=clamp((high-.41)*3.2+strike*.39+scarp*.32,0,1)
                            *clamp((exposed*.58+strike*.32+cliff*.22+patch*.12-cut*.14-.08+slab_face*.34)*3.65,0,1)
                            *(1-treeline*.98)*(1-cap*.83)
                        local weight_f,weight_r=treeline*(.80+.19*scale),rocks*(.59+.24*scale)
                        if weight_f+weight_r>.004 then
                            local fr,fg,fb=0,0,0
                            if weight_f>.004 then
                                local crown=canopy_tile and canopy_tone(canopy_tile,sx,sy,patch,raster_seed) or grain
                                local lit=clamp((crown-.31)*1.75,0,1)
                                local shadow=clamp((.55-crown)*1.8+cut*.16,0,.79)
                                local ca,cb,cc,cd=forest[nw]*a,forest[ne]*b,forest[sw]*c,forest[se]*d
                                local n,m,o,p=colors[nw],colors[ne],colors[sw],colors[se]
                                local luz=(.51+sunface*.30+lit*.32)/canopy
                                fr=.030+(n.r*ca+m.r*cb+o.r*cc+p.r*cd)*luz*(.92+lit*.29)
                                fg=.058+(n.g*ca+m.g*cb+o.g*cc+p.g*cd)*luz*(1.02+lit*.23)
                                fb=.037+(n.b*ca+m.b*cb+o.b*cc+p.b*cd)*luz+shadow*.063
                                -- Distinct populations occupy coherent
                                -- stands in sheltered slopes or exposed
                                -- belts. Let their crowns catch light, while
                                -- gaps and understory keep the deep hue.
                                local leaf=(lilac[nw]*a+lilac[ne]*b+lilac[sw]*c+lilac[se]*d)/canopy
                                local amber=(resin[nw]*a+resin[ne]*b+resin[sw]*c+resin[se]*d)/canopy
                                local cool_patch=clamp((catchment*.77+shelter*.27+patch*.10-.39)*4.7,0,1)
                                local warm_patch=clamp((.69-catchment+strike*.12+patch*.11)*3.6,0,1)
                                local under=clamp((leaf-.13)*3.1,0,.92)*cool_patch
                                    *clamp((.93-sunface)*1.39+lit*.23,0,.95)
                                local tips=clamp((amber-.16)*2.65,0,.84)*warm_patch
                                    *clamp((sunface-.18)*1.65+lit*.46,0,.93)*(1-under*.78)
                                local boundary=clamp(1-math.abs(spread-.48)*13.4,0,.64)
                                    *clamp((lit-.21)*1.7,0,.87)
                                local edge=boundary*(.24+sunface*.38)
                                fr=fr+under*(.36+lit*.24)+tips*(.31+lit*.19)+edge*.085
                                fg=fg*(1-under*.57)+tips*(.20+lit*.09)+edge*.135
                                fb=fb+under*(.49+lit*.21)-tips*.045+edge*.045
                                -- Paint connected phenotypes as forest
                                -- material, not light or glowing map icons.
                                -- Violet canopies favor sheltered humid
                                -- bowls; gold crowns follow sunny terraces.
                                local petal=(violet[nw]*a+violet[ne]*b+violet[sw]*c+violet[se]*d)/canopy
                                local ochre=(gold[nw]*a+gold[ne]*b+gold[sw]*c+gold[se]*d)/canopy
                                local pocket=catchment*.74+shelter*.38+patch*.077+cut*.17
                                local violet_band=clamp((pocket-.54)*9.4,0,1)
                                    *clamp((climate-.33)*2.12,0,1)
                                local warm_ledge=clamp((.77-pocket+sunface*.24+patch*.15)*3.2-.89,0,1)
                                local petals=clamp((petal-.07)*1.95,0,.92)*violet_band
                                local golden=clamp((ochre-.11)*1.91,0,.88)*warm_ledge*(1-petals)
                                local sun=clamp(.17+lit*.60+sunface*.30-shadow*.22,0,1)
                                local vr,vg,vb=.095+sun*.51,.049+sun*.14,.16+sun*.49
                                local gr,gg,gb=.19+sun*.59,.145+sun*.49,.033+sun*.13
                                fr=fr+(vr-fr)*petals+(gr-fr)*golden
                                fg=fg+(vg-fg)*petals+(gg-fg)*golden
                                fb=fb+(vb-fb)*petals+(gb-fb)*golden
                                weight_f=weight_f*(.71+.30*lit+.14*shadow+.42*under+.22*tips+.17*edge+.25*petals+.23*golden)

                            else
                                weight_f=0
                            end
                            local rr,rg,rb=0,0,0
                            if weight_r>.004 then
                                local dx=(height[ne]-height[nw])*(1-ty)+(height[se]-height[sw])*ty
                                local dy=(height[sw]-height[nw])*(1-tx)+(height[se]-height[ne])*tx
                                local sx2,sy2=.44+dx*2.9,.70+dy*2.9
                                local joint,erosion=smooth_noise(x*sx2+y*sy2+patch*11,
                                    y*sx2-x*sy2+(grain-.5)*8,detail_salt+14827,true)
                                local exposed=clamp((strike*.76+high*.61-cut*.20-.26)*2.05,0,1)
                                -- Track the main bed as it bends between
                                -- adjacent highlands, then expose its ribs
                                -- only on a real slope. Distinct masses,
                                -- not thin bright contours over the whole map.
                                local grade=math.sqrt(dx*dx+dy*dy)
                                local bank=clamp(grade*2.85+strike*.68+cut*.22,0,1)
                                local fold=smooth_noise(sx*3.1-sy*1.6+joint*.49,
                                    sy*4.4+sx*1.2+patch*.82,detail_salt+16279)
                                local curve=high*(8.5+exposed*3)+fold*.93+joint*.23
                                local cycle=curve-math.floor(curve)
                                local step=clamp(1-math.abs(cycle-(.29+fold*.08))*6.5,0,1)*exposed
                                local underside=clamp(1-math.abs(cycle-.58)*4.5,0,1)*exposed
                                local escarpment=bank*clamp((fold+cut*.32-.33)*2.3,0,1)
                                local fracture=clamp((joint+.31*grain-.54)*2.5,0,.81)
                                local crest_light=step*clamp((sunface-.27)*2.25,0,1)
                                local shadow=underside*(.14+cut*.29)+escarpment*clamp((.55-sunface)*1.13,0,.52)
                                local light=clamp(.24+sunface*.50+crest_light*.48
                                    +erosion*.87-fracture*.16-shadow-cut*.10,.11,.96)
                                local warmth=(sediment[nw]*a+sediment[ne]*b+sediment[sw]*c+sediment[se]*d)/cover
                                -- Light the top, wall and talus separately.
                                -- The boundary belongs to the ridge/bed
                                -- rather than to a colour gradient over it.
                                local ledge=clamp((shoulder+.024)*8.6+slab_face*.31,0,1)
                                local slab=clamp(scarp+slab_face*.64,0,1)*ledge*(.39+crest_light*.61)
                                local recess=clamp(scarp*(1-ledge)*(.51+cut*.29)+ravine*.51,0,1)
                                local scree=scarp*clamp((.55-step*.37-cut*.35)*2.1,0,1)
                                    *clamp((fold-.26)*2.8,0,1)
                                local caprock=clamp((bed+.12)*1.35,0,1)
                                local warmth_mix=warmth*(.30+caprock*.70)
                                local pale=crest_light*(.30+caprock*.34)
                                rr=.105+light*.55+warmth_mix*.205+pale*.165+slab*(.19+warmth*.10)
                                rg=.140+light*.53+warmth_mix*.095+pale*.14+slab*.190+scree*.042
                                rb=.191+light*.47-warmth_mix*.090+shadow*.088+slab*.165+scree*.037
                                rr,rg,rb=rr*(1-recess*.61),rg*(1-recess*.49),rb*(1-recess*.28)
                                weight_r=math.min(.89,weight_r*(.66+step*.58+escarpment*.43+fracture*.08+scarp*.50+slab_face*.49))
                                weight_f=weight_f*(1-escarpment*.24-scarp*.34-slab_face*.24)
                            else
                                weight_r=0
                            end
                            -- Interior groves form a dark crown canopy;
                            -- full-height exposed plate holds its mineral
                            -- face instead of accepting a wash of biome
                            -- colour. Only near the lapse line do they mix.
                            local forest_core=clamp((treeline-.28)*2.12,0,.89)
                                *clamp((spread-.44)*4.9,0,1)
                            local rock_core=clamp((slab_face*.82+scarp*.39+rocks*.59-.28)*1.95,0,.92)
                                *(1-forest_core*.85)
                            if weight_f>0 then weight_f=math.max(weight_f,forest_core) end
                            if weight_r>0 then weight_r=math.max(weight_r,rock_core) end
                            local canopied=forest_core*clamp((climate-.33)*3.2,0,1)
                            local sunward=clamp((sunface-.39)*2.63,0,1)
                            fr=fr*(1-canopied*.37)+canopied*sunward*.055
                            fg=fg*(1-canopied*.13)+canopied*(.039+sunward*.14)
                            fb=fb*(1-canopied*.19)+canopied*(1-sunward)*.047
                            local mineral=clamp(.48+bed*.39+sunward*.26,0,1)
                            local dry=clamp((.59-climate)*2.65,0,1)
                            local oxidized=rock_core*dry*mineral
                            local slate=rock_core*(1-dry)*(1-sunward)
                            rr=rr+oxidized*.14-slate*.048
                            rg=rg+oxidized*.075-slate*.018
                            rb=rb-oxidized*.065+slate*.057
                            local r,g,blue,alpha=string.byte(pixels[px+1],1,4)
                            local total=weight_f+weight_r
                            if total>.94 then
                                weight_f,weight_r=weight_f*.94/total,weight_r*.94/total
                            end
                            -- Let the shore layer end naturally instead of
                            -- drawing the outline of the interior land mask.
                            local inland=clamp((cover-.85)*9.5,0,1)
                            inland=inland*inland*(3-2*inland)
                            weight_f,weight_r=weight_f*inland,weight_r*inland
                            local k=1-weight_f-weight_r
                            pixels[px+1]=string.char(
                                clamp(math.floor(r*k+alpha*(fr*weight_f+rr*weight_r)+.5),0,alpha),
                                clamp(math.floor(g*k+alpha*(fg*weight_f+rg*weight_r)+.5),0,alpha),
                                clamp(math.floor(blue*k+alpha*(fb*weight_f+rb*weight_r)+.5),0,alpha),alpha)
                        end
                    end
                end
                if stream_land then
                    local water=math.floor(stream/256)
                    local bank=(stream-water*256)/255
                    water=water/255
                    local r,g,b,alpha=string.byte(pixels[px+1],1,4)
                    local strike,sunface,cut=sculpt_sample(sculpt,sx,sy)
                    local basin=clamp((cut*.82+strike*.24)*1.5,0,1)
                    -- Broad river benches tint and shade the same ground
                    -- all the way to the cut. Warm gravel occupies the lit
                    -- shoulder; wetter, dark plant beds stay near the water.
                    local light=clamp(.48+scale*.27+sunface*.47-nx*.16+ny*.13,.40,1.18)
                        *clamp(.50+.042*(tonumber(insolation) or 9),.61,1)
                    local grain=smooth_noise(u*316,v*276,detail_salt+9361)
                    local water_edge=bank*(1-water)
                    local elevation=height[nw]*a+height[ne]*b+height[sw]*c+height[se]*d
                    local dry=(sediment[nw]*a+sediment[ne]*b+sediment[sw]*c+sediment[se]*d)
                    local lowland=clamp((.69-elevation)*2.65,.21,1)
                    local inner=clamp((bank-.44)*2.0,0,1)*(1-water)
                    local bench=water_edge*(1-inner*.67)*lowland*.67
                        *clamp((grain+sunface*.42-.24)*2.1,0,1)
                    local bed=inner*(.16+basin*.30)
                    local glint=clamp((grain+sunface*.55-.61)*2.5,0,.70)*(1-basin*.39)
                    local k=1-water*(.69+basin*.17)
                    local bank_light=water_edge*clamp((sunface-.52)*2.6,0,.70)
                    pixels[px+1]=string.char(
                        math.min(alpha,math.floor(r*(1-bed-bench*.23)*k+
                            alpha*(water*(.060+glint*.23)*light+bank_light*.065+bench*(.076+dry*.083))+.5)),
                        math.min(alpha,math.floor(g*(1-bed-bench*.19)*k+
                            alpha*(water*(.34+glint*.30)*light+bank_light*.096+bench*(.120+dry*.041))+.5)),
                        math.min(alpha,math.floor(b*(1-bed*.64-bench*.38)*k+
                            alpha*(water*(.42+glint*.28)*light+bank_light*.081+bench*.104)+.5)),alpha)
                end
            end
        end
        if stands[py] then
            -- Require dry interior for every projected pixel, and don't
            -- obscure drawn streams. This is the same bilinear land field.
            for _,span in ipairs(stands[py]) do
                for px=math.max(0,span.x),math.min(size-1,span.x+span.w-1) do
                    local nx=(px+.5)*2/size-1
                    if math.abs(nx)<scale and not (rivers and rivers[px]) then
                        local sx=(columns+1)*.5+nx*columns*.5/scale
                        local x0=math.floor(sx)
                        local tx=sx-x0
                        local w,e=(x0-1)%columns+1,x0%columns+1
                        local cover=(land[n+w]*(1-tx)+land[n+e]*tx)*(1-ty)
                            +(land[s+w]*(1-tx)+land[s+e]*tx)*ty
                        local nearest=(ty<.5 and n or s)+(tx<.5 and w or e)
                        if cover>=.85 then
                            if not span.stone then
                                local host=(forest[n+w]*(1-tx)+forest[n+e]*tx)*(1-ty)
                                    +(forest[s+w]*(1-tx)+forest[s+e]*tx)*ty
                                if host>.10 then
                                    local mass,face,cut=sculpt_sample(sculpt,sx,sy)
                                    pixels[px+1]=stand_pixel(pixels[px+1],px,py,span,face,mass,cut,host)
                                end
                            elseif regions[nearest].biome==span.region then
                                local mass,face,cut=sculpt_sample(sculpt,sx,sy)
                                pixels[px+1]=stand_pixel(pixels[px+1],px,py,span,face,mass,cut)
                            end
                        end
                    end
                end
            end
        end
        -- Grade the entire assembled illustration, including the coast,
        -- stream and foliage coats. Warm direct light and cool fill follow
        -- the sphere's normal, not the shape or coordinates of one seed.
        local light_band=tonumber(insolation) or 9
        local sun=clamp(.65+(light_band-6)*.058,.44,1)
        local polar=ny>=0 and north_cap or south_cap
        local polar_edge=clamp((math.abs(ny)-.668)*3.02,0,1)
        for px=0,size-1 do
            local sample=pixels[px+1]
            local r,g,b,alpha=string.byte(sample,1,4)
            if alpha>0 then
                local nx=(px+.5)*2/size-1
                local normal=math.sqrt(math.max(0,scale*scale-nx*nx))
                local incidence=clamp(normal*.52-nx*.57+ny*.64,-.60,1)
                local lambert=clamp((incidence+.13)*1.15,0,1)
                local shade=(1-lambert)*(1-lambert)
                local warm=lambert*lambert*sun
                -- Cold reflected sky fills the shadows without flattening
                -- neighboring sunlit ridges. Keep the specular sea blue.
                if polar_edge>0 then
                    -- Leave clear swaths where the cold front breaks.
                    -- The tightly wrapped cap hides the meeting of polar
                    -- sectors; farther south the edge collapses into
                    -- lit cloud banks with terrain visible between them.
                    local x,z=nx*34,normal*36
                    local drift=smooth_noise(x*.23+z*.17,z*.24-x*.11,detail_salt+8309)
                    local flow=smooth_noise(x*.61+z*.42+(drift-.5)*8.2,
                        z*.44-x*.26+x*x*.018,shore_salt+4729)
                    local curl=smooth_noise(x*1.72+flow*7.4,z*2.15-drift*9.4,detail_salt+9269)
                    local head=polar_edge+(drift-.52)*.38+(flow-.52)*.24
                    local scallop=flow*.46+curl*.33+drift*.29+polar.wet*.09
                    local bank=clamp((head-.19)*3.9,0,1)
                        *clamp((scallop-.58)*4.85,0,1)
                    local wind=clamp(1-math.abs(flow-.44+curl*.17)*8.4,0,1)
                        *clamp((drift*.47+curl*.60-.52)*4.4,0,1)
                    local mantle=clamp((polar_edge-.53+(drift-.5)*.11)*2.12,0,1)
                    mantle=mantle*mantle*(3-2*mantle)
                    local core=mantle*(.22+polar.pack*.105+.10*polar.wet)
                    local visible=clamp(polar_edge*7.1,0,1)
                    local towers=clamp((bank-.14)*1.44,0,1)
                    local clouds=visible*(towers*(.32+polar.wet*.21)+wind*.26)
                    local mist=visible*clamp(head*.68,0,.67)*(.078+polar.pack*.054)
                    local veil=clamp(core+(1-core)*clouds+mist,0,.89)
                    local edge=clamp(1-math.abs(bank-.53)*3.7,0,1)
                        *clamp(.15+incidence*.96+flow*.58,0,1)
                    local key=clamp(.22+.39*bank+edge*.32+curl*.095+polar.pack*.065,0,.93)
                    local silver=clamp((curl-.68)*2.45,0,.50)*bank*edge
                    local lr=key*(.67+polar.cold*.15)+silver*.21
                    local lg=key*(.82+polar.cold*.11)+silver*.18
                    local lb=key*.94+.12+silver*.12
                    r,g,b=r*(1-veil)+lr*alpha*veil,g*(1-veil)+lg*alpha*veil,b*(1-veil)+lb*alpha*veil
                end
                local exposure=.98+.14*warm-.245*shade
                local mist=shade*(.012+.014*(1-normal))
                local bounce=shade*clamp((g-r*.73)/105,0,.48)
                local out_r=r*(exposure+.11*warm-.09*shade)+alpha*(mist*.47+bounce*.015)
                local out_g=g*(exposure+.029*warm-.037*shade)+alpha*(mist*.92+bounce*.049)
                local out_b=b*(exposure-.05*warm+.10*shade)+alpha*(mist*1.74+bounce*.063)
                -- The sunlight and the reflected sky are different light
                -- sources. A rock shoulder has a windward face, cast shadow
                -- and blue sky bounce; forests are softer and absorb the
                -- direct light. Neither source lifts the ocean as a whole.
                local sx=(columns+1)*.5+nx*columns*.5/scale
                local col=math.floor(sx)
                local tx=sx-col
                local west,east=(col-1)%columns+1,col%columns+1
                local wa,wb,wc,wd=(1-tx)*(1-ty),tx*(1-ty),(1-tx)*ty,tx*ty
                local land_area=land[n+west]*wa+land[n+east]*wb+land[s+west]*wc+land[s+east]*wd
                local material=clamp((land_area-.67)*3.1,0,1)
                if material>.003 then
                    local canopy=forest[n+west]*wa+forest[n+east]*wb+forest[s+west]*wc+forest[s+east]*wd
                    local ridge,face,cut,_,far=sculpt_sample(sculpt,sx,sy,true)
                    local relief=clamp((ridge*.82+cut*.52)*1.58,0,.88)
                    local foreground=clamp((normal-.18)*1.45,0,1)
                    local top=clamp((face*.50+far*.50-.47)*3.7,0,1)
                    local shadow=clamp((.56-face*.34-far*.66)*2.65,0,1)
                    local rock=material*foreground*relief*(1-canopy*.62)
                    local sunlit=rock*top*(.31+lambert*.69)*sun
                    local lee=rock*shadow*(.27+shade*.73)
                    local luma=clamp((r*.28+g*.58+b*.14)/alpha,0,1)
                    local sky=normal*.92+.08
                    -- Broad reflected sky keeps valley floors and dark
                    -- forests legible. Lift mid-shadow only, with the tint
                    -- from the lower scene's air and local living cover.
                    -- Crevices retain contrast; a white shoulder stays white.
                    local toe=clamp(1-luma/.46,0,1)
                    local occlusion=clamp(cut*.29+shadow*.43,0,.63)
                    local sky_fill=material*sky*(.16+shade*.22+density*.12)
                        *toe*(.21+luma*.65)*(1-occlusion)
                    local gain=sunlit*(.16+.22*(1-luma))
                    local diffuse=sky_strength*(sky_fill+material*sky*lee*(.09+luma*.078))
                    local living=clamp((g-r*.94)/72,0,1)*canopy
                    out_r=out_r*(1-.09*lee)+alpha*(gain*.264*sun_r+diffuse*(.56+sky_r))
                    out_g=out_g*(1-.065*lee)+alpha*(gain*.239*sun_g+diffuse*(.74+sky_g+living*.48))
                    out_b=out_b*(1-.049*lee)+alpha*(gain*.197*sun_b+diffuse*(.68+sky_b-living*.13))
                else
                    -- Light reflects on water over a broad angle, with the
                    -- greatest color near the horizon but still visible
                    -- through dark basin water. Shallow banks retain their
                    -- existing sediment and coastline.
                    local water=clamp((.55-land_area)*2.1,0,1)
                    local view=(1-normal)*(1-normal)
                    local glossy=water*sky_strength*(.044+.065*view)*(.48+lambert*.52)
                    local clear=clamp(1-(math.max(r,g)-20)/153,0,1)
                    local shimmer=glossy*clear
                    out_r=out_r+alpha*sky_r*shimmer
                    out_g=out_g+alpha*sky_g*shimmer*1.35
                    out_b=out_b+alpha*sky_b*shimmer
                end
                -- Continue the atmosphere over the surface as the light
                -- travels tangentially. Keep the terrain legible just in
                -- from the blue fringe; sunlight catches only one crescent.
                local tangent=1-normal
                local arc=clamp(.33+(-nx*.62+ny*.77)*.80,0,1)
                local line=tangent^13*(.09+arc*.42)*(.55+density*.54)
                local halo=tangent^5*(.018+arc*.12)*(.53+density*.62)
                local air=clamp(line+halo,0,.70)
                if air>.001 then
                    local amber=haze*arc*arc
                    local rr=.11+arc*.31+amber*.31
                    local gg=.40+arc*.35+amber*.16
                    local bb=.80+arc*.20-amber*.13
                    out_r=out_r*(1-air)+alpha*rr*air
                    out_g=out_g*(1-air)+alpha*gg*air
                    out_b=out_b*(1-air)+alpha*bb*air
                end
                pixels[px+1]=string.char(math.min(alpha,math.floor(out_r+.5)),
                    math.min(alpha,math.floor(out_g+.5)),math.min(alpha,math.floor(out_b+.5)),alpha)
            end
        end
        finished[py+1]=table.concat(pixels)
    end
    M.rasterize(regions,colors,seed,size,size,ocean,true,nil,true,false,insolation,checkpoint,coat_row,true,sculpt)
    return table.concat(finished),channels,stand_count,landforms
end

M.SPACE_WIDTH = 480
M.SPACE_HEIGHT = 288

function M.space(seed)
    seed = math.floor(math.abs(tonumber(seed) or 1)) % 65521
    local cloud_salt = (seed + 5147) * 144269
    local filament_salt = (seed + 6691) * 144269
    local stars = {}
    local state = seed
    for index = 1, 180 do
        state = (state * 25173 + 13849) % 65521
        local x=state%M.SPACE_WIDTH
        state=(state*25173+13849)%65521
        local y=state%M.SPACE_HEIGHT
        local pixel=y*M.SPACE_WIDTH+x+1
        local light=index%23==0 and .73 or .16+(state%11)*.030
        stars[pixel]=light
        if light>.7 and x>0 and y>0 and x<M.SPACE_WIDTH-1 and y<M.SPACE_HEIGHT-1 then
            for _,off in ipairs({-1,1,-M.SPACE_WIDTH,M.SPACE_WIDTH}) do
                stars[pixel+off]=math.max(stars[pixel+off] or 0,light*.11)
            end
        end
    end

    local pixels = {}
    for py = 0, M.SPACE_HEIGHT - 1 do
        local v = py / (M.SPACE_HEIGHT - 1)
        for px = 0, M.SPACE_WIDTH - 1 do
            local u = px / (M.SPACE_WIDTH - 1)
            local band = 0.24 + u * 0.54 + math.sin(u * 5.2 + seed % 9) * 0.12
            local distance = math.abs(v - band)
            local cloud = smooth_noise(u * 59, v * 51, cloud_salt)
            local filament = smooth_noise(u * 151, v * 122, filament_salt)
            local rift=smooth_noise(u*11.7+v*3.9,v*9.2,filament_salt+17391)
            local wisp=clamp(1-(distance+(rift-.5)*.12)*3.3,0,1)
            local knots=clamp((cloud*.46+rift*.54-.27)*1.57,0,1)
            local dust=wisp*wisp*knots*(.33+filament*.48)
            local edge = math.min(u,1-u,v,1-v)
            local fade = clamp(edge*8,0,1)
            fade=fade*fade*(3-2*fade)
            local index = py * M.SPACE_WIDTH + px + 1
            local star = stars[index] or 0
            local violet = dust * cloud
            local alpha=math.max(dust*.78,star*.85)*fade
            pixels[index] = string.char(
                byte(clamp(.038+violet*.20+dust*.043+star*.80,0,1)*alpha),
                byte(clamp(.073+dust*.29-violet*.112+star*.84,0,1)*alpha),
                byte(clamp(.119+dust*.42+violet*.103+star*.94,0,1)*alpha),
                byte(alpha))
        end
    end
    return table.concat(pixels)
end

M.REGION_WIDTH = 192
M.REGION_HEIGHT = 64

local impact_names={
    wildfire="СЛЕДЫ ПОЖАРА",
    drought="СЛЕДЫ ЗАСУХИ",
    flood="СЛЕДЫ ПАВОДКА"
}
function M.landscape_impact(region)
    local kind = region.disaster_type
    local name = impact_names[kind]
    if region.biome == "ocean" or not name then return "",0 end
    -- One visual step per .04 of the simulation's disturbance; do not
    -- regenerate the scene for every fraction of a recovery tick.
    local band = math.min(8,math.floor((region.disturbance or 0) * 25 + .5))
    if band <= 0 then return "",0 end
    return kind,band,name
end

-- Ground material only: no hydrology or change to the simulated region.
-- The stream narrows with depth and appears only on sufficiently moist forest sites.
local function forest_floor(r, g, b, x, y, px, py, foreground, vapor, salt, wet, channel)
    local shade = smooth_noise(px * .19, py * .61, salt + 509)
    local fleck = (noise_sample(math.floor(px*1.6), math.floor(py*1.7), salt + 519) - .5)
    local litter = clamp((shade - .31) * 1.65, 0, 1)
    local warm = (1 - wet) * .026 + litter * .029
    local green = litter * (.032 + wet*.054)
    local blue = (1-litter)*.026
    r,g,b = r + warm + fleck*.022, g + green + fleck*.028, b + blue + fleck*.018

    if not channel then return r,g,b end
    local offset = channel.half - math.abs(x-channel.center)
    local bank = clamp(1 + offset * channel.shore, 0, 1)
    if bank <= 0 then return r,g,b end
    local cut = clamp((foreground-y)*44,0,1) * channel.fade
    local deep = clamp(offset * channel.depth, 0, 1)
    local stone = (.48 + shade*.35 + fleck*.14)
    local light = clamp(.45+shade*.34+vapor*.18-channel.distance*.19,0,1)
    local band = math.max(0, math.sin((py+y*48)*1.20+shade*3.4)-.57)
    local rr,gg,bb = .075+light*.11+band*.10, .18+light*.27+band*.19, .23+light*.31+band*.21
    local edge = bank*cut
    r,g,b = r+(stone*.34-r)*edge, g+(stone*.48-g)*edge, b+(stone*.44-b)*edge
    deep=deep*cut
    return r+(rr-r)*deep,g+(gg-g)*deep,b+(bb-b)*deep
end

function M.landscape_light(seed, region_id, band)
    local salt = ((seed + region_id * 137) % 65521) * 144269
    local dim = band and clamp((.69 - band / 12) * 1.8, 0, .66) or 0
    return .24 + salt % 511 / 970, .76 - dim * .17, dim, salt
end

function M.landscape(region, color, seed, width, height, display_aspect, panorama_light, ice_strength, impact, impact_band, forest_moisture, checkpoint)
    width, height = width or M.REGION_WIDTH, height or M.REGION_HEIGHT
    local sun_x, sun_y, dim, salt = M.landscape_light(seed, region.id, panorama_light)
    local water = region.biome == "ocean" or region.biome == "wetland"
    local dry = region.biome == "desert" or region.biome == "savanna"
    local forest = region.biome == "boreal_forest" or region.biome == "temperate_forest" or
        region.biome == "rainforest"
    local high = region.biome == "alpine" or region.biome == "tundra"
    local panorama = panorama_light ~= nil
    local wetland = region.biome == "wetland"
    local savanna = region.biome == "savanna"
    local rainforest = region.biome == "rainforest"
    local temperate = panorama and region.biome == "temperate_forest"
    local pixels = {}
    local aspect = display_aspect or 2.8
    local damage = (impact_band or 0) / 8

    local sculpt_ridge = panorama and not water
    local site_elevation = clamp(tonumber(region.elevation) or .55, 0, 1)
    local massif = high and 1 or (.42 + site_elevation * .33)
    local forest_material = panorama and forest and forest_moisture ~= nil
    local channels = {}
    if forest_material and forest_moisture >= .5 then
        local flow = (salt % 163) / 163 * 6.283
        local end_y = .244 + site_elevation*.029
        local sin = math.sin
        for iy = 0, math.floor(end_y*(height-1)) do
            local y = iy/(height-1)
            local distance = clamp(y/end_y,0,1)
            local sn = .64*sin(flow+y*14) + .36*sin(flow*.23+y*31)
            channels[iy] = {
                center = .50 + sn * (.10 + site_elevation*.043) * ((1-distance)^.44),
                half = (.036 + (forest_moisture-.5)*.064) * ((1-distance)^1.08) + .0025,
                shore = 1/(.014*(1-distance)+.004), depth = 38+distance*78,
                fade = clamp((end_y-y)*14,0,1), distance = distance,
            }
        end
    end
    local function ridge_line(px)
        local peak = 1 - math.abs(smooth_noise(px * .094, 112, salt+301) * 2 - 1)
        local jag = smooth_noise(px * .37, 89, salt+271)
        return .43 + (.18 + .23 * peak^2) * massif + jag * .068
    end

    for ix = 0, width - 1 do
        if checkpoint then checkpoint() end
        local x = ix / (width - 1)
        local px = width == M.REGION_WIDTH and ix or x * (M.REGION_WIDTH - 1)
        local ridge = smooth_noise(px * 0.30, 15, salt)
        local ridge_detail = smooth_noise(px * 0.77, 61, salt)
        local horizon = water and 0.42 or 0.34 + ridge * (high and 0.33 or 0.21) + ridge_detail * 0.064
        local foreground = 0.15 + smooth_noise(px * 0.31, 190, salt) * 0.15
        local trunk = math.abs(px % 9 - 4)
        local crown = 1 - math.abs(px % 9 - 4) / 4
        local canopy = foreground + crown * (0.048 + noise_sample(math.floor(px / 9), 8, salt) * 0.10)
        local far, mid, middle_trees, tree, tree_edge, bank, canopy_bottom, stem, dune, cliff, slope, skyline
        if panorama then
            local far_scale = high and 0.39 or 0.28
            far = 0.49 + smooth_noise(px * .19, 97, salt + 19) * far_scale +
                smooth_noise(px * .52, 121, salt + 73) * .049
            if sculpt_ridge then
                cliff = ridge_line(px)
                slope = (ridge_line(px+1.5)-ridge_line(px-1.5))*13
            end
            mid = water and horizon or 0.22 + smooth_noise(px*.17, 112, salt+61)*.16
            skyline = math.max(far, cliff or 0)
            local grove = math.floor((px + 3) / 4.9)
            local form = clamp(1 - math.abs((px + 3) % 4.9 - 2.45) / 2.45, 0, 1)
            middle_trees = mid + form * (.014 + noise_sample(grove, 92, salt) * .087)
            local cell = math.floor(px / 12)
            local jitter = (noise_sample(cell, 47, salt) - .5) * 3.2
            local skew = math.abs(px % 12 - (6 + jitter))
            local taper = clamp(1 - skew / (3.4 + noise_sample(cell, 48, salt)*1.8), 0, 1)
            tree_edge = clamp(1 - skew / 5.2, 0, 1)
            tree = foreground + taper^1.25 * (.055 + noise_sample(cell, 49, salt) * .24)
            if temperate then
                -- Spreading crowns instead of the narrow conifers used in
                -- the boreal biome. Different size and spacing by depth.
                local grove_x = (px + 3) % 12 - 6
                local round = math.sqrt(clamp(1-(grove_x/6.4)^2,0,1))
                middle_trees = mid + round*(.032+noise_sample(math.floor((px+3)/12),93,salt)*.096)
                local stand = math.floor((px + 7) / 31)
                local offset = (noise_sample(stand,158,salt)-.5)*6.5
                local u = (px + 7) % 31 - 15.5 - offset
                local crown_width = 8.5 + noise_sample(stand,159,salt)*6.6
                local peak = math.sqrt(clamp(1-(u/crown_width)^2,0,1))
                local lobe = math.sqrt(clamp(1-((u+4.4)/(crown_width*.78))^2,0,1))
                local upper = math.max(peak, lobe*.83)
                tree_edge = clamp(upper*.89+ridge_detail*.15,0,1)
                tree = foreground+.072+upper*(.084+noise_sample(stand,160,salt)*.106)
                canopy_bottom = foreground+.067+upper*.017
                stem = math.abs(u + .7) < 1.15 or
                    (math.abs(u+3.1)<.7 and upper>.65)
                if upper<=0 then tree=foreground end
            elseif rainforest then
                local bulge = math.sqrt(clamp(1 - (skew / 7)^2, 0, 1))
                tree = foreground + bulge * (.13 + noise_sample(cell, 49, salt) * .25)
                canopy_bottom = tree - bulge * .09
                stem = skew < 1.5
            elseif savanna then
                local stand = math.floor((px + 9) / 39)
                local offset = (noise_sample(stand, 151, salt) - .5) * 12
                local branch = math.abs((px + 9) % 39 - (19 + offset))
                local top = math.sqrt(clamp(1 - (branch / 9)^2, 0, 1))
                tree = foreground + .10 + top * .052
                canopy_bottom = foreground + .095 - top*.021
                stem = branch < .95
                tree_edge = clamp(1 - branch / 9, 0, 1)
            elseif region.biome == "desert" then
                dune = .14 + smooth_noise(px*.12, 234, salt+78)*.24
            elseif wetland then
                bank = .11 + smooth_noise(px*.15, 226, salt+133)*.16
                mid = .36 + smooth_noise(px*.15, 144, salt)*.071
                middle_trees = mid + form * (.009 + noise_sample(grove, 98, salt)*.045)
            end
        end
        for iy = 0, height - 1 do
            local y = iy / (height - 1)
            local py = height == M.REGION_HEIGHT and iy or y * (M.REGION_HEIGHT - 1)
            local dx, dy = (x - sun_x) * aspect, y - sun_y
            local distance = dx * dx + dy * dy
            local halo = clamp(1 - distance * 4.1, 0, 1) ^ 3
            local sunlight = clamp((0.005 - distance) * 650, 0, 1)
            local vapor = smooth_noise(px * 0.35, py * 1.36, salt + 167)
            local r = 0.07 + (1 - y) * 0.21 + halo * 0.35
            local g = 0.14 + (1 - y) * 0.28 + halo * 0.25
            local b = 0.29 + (1 - y) * 0.32 + halo * 0.19
            if y < horizon then
                local depth = y / math.max(0.1, horizon)
                if water then
                    local reflection = clamp(1 - math.abs(dx + (vapor - 0.5) * 0.16) * 5.7, 0, 1) *
                        depth * (0.1 + vapor * 0.23)
                    local wave = math.max(0, math.sin(py * 1.61 + vapor * 3.7) - 0.63)
                    r = color.r * (0.58 + depth * 0.7) + reflection * 0.30 + wave * 0.15
                    g = color.g * (0.81 + depth * 0.9) + reflection * 0.29 + wave * 0.20
                    b = color.b * (0.94 + depth * 0.8) + reflection * 0.17 + wave * 0.25
                    if ice_strength and ice_strength > .5 and region.biome == "ocean" then
                        -- Perspective packs the narrow floes toward the horizon.
                        local distance = 1 - depth
                        local cracks = smooth_noise(px / (5 + distance * 10) + vapor * .9,
                            py * (.44 + depth * .80),salt+553)
                        local ice = clamp((cracks - .50 + (ice_strength - .6)*.57) * 5.2,0,.91)
                        local edge = clamp(1 - math.abs(cracks - .54)*15,0,1)
                        local ice_light = (.48 + vapor*.23 + depth*.13 + edge*.09)
                        r,g,b = r*(1-ice)+(ice_light-.13)*ice,g*(1-ice)+ice_light*ice,
                            b*(1-ice)+(ice_light+.13)*ice
                    end
                else
                    local surface = (0.46 + ridge_detail * 0.65 + vapor * 0.42) * (0.48 + depth * 0.57)
                    local haze = math.max(0, depth - 0.83) * 0.75
                    r, g, b = color.r * surface + haze, color.g * surface + haze, color.b * surface + haze * 1.6
                    if y < foreground or (forest and y < canopy + (trunk < 1 and 0.022 or 0)) then
                        local shadow = 0.40 + vapor * 0.43
                        r, g, b = r * shadow, g * shadow, b * shadow
                    elseif high and depth > 0.87 + vapor * 0.12 then
                        r, g, b = 0.62 + haze, 0.78 + haze, 0.90 + haze
                    elseif dry then
                        r, g, b = r + vapor * 0.11, g + vapor * 0.05, b
                    end
                end
            else
                local cloud = math.max(0, vapor - 0.67) * 0.68
                r, g, b = r + cloud + sunlight, g + cloud + sunlight * 0.83, b + cloud + sunlight * 0.54
            end
            if panorama then
                local distance_haze = clamp(1 - math.abs((y-.51)*2.1), 0, 1) * .10
                if y >= horizon and y < skyline and (not water or wetland) then
                    local light = .20 + y * .22 + (vapor-.5)*.11 + halo * .07
                    r, g, b = light * .69, light * .91, light * 1.15
                    if high and far-y < (.015 + ridge_detail*.048) then
                        r, g, b = r+.13, g+.17, b+.20
                    end
                    if sculpt_ridge and y < cliff then
                        local crest = clamp((cliff-y)*9,0,1)
                        local face = clamp(.24 + slope*.175+(vapor-.5)*.11,.115,.44)
                        local fog = .11 + crest*.23
                        local snow = high and clamp((y-.61)*5 + ridge_detail*.30 - crest*.58,0,.76) or 0
                        r,g,b = face*(.71+.14*color.r)+fog*.32+snow*.20,
                            face*(.78+.17*color.g)+fog*.49+snow*.27,
                            face*.90+fog*.72+snow*.32
                    end
                elseif y < horizon and not water then
                    if y < mid or (forest and y < middle_trees) then
                        local light = .15 + vapor * .29 + tree_edge * .09
                        r, g, b = color.r * light + .039, color.g * light + .068, color.b * light + .091
                    else
                        r, g, b = r*.66 + .064, g*.66 + .087, b*.70 + .115
                        if dry then
                            local dune = math.sin(py*.86 + ridge_detail*4 + px*.064)*.024
                            r, g = r+dune, g+dune*.58
                        end
                    end
                end
                if temperate then
                    if y < foreground then
                        local light = .22+vapor*.30+ridge_detail*.11
                        r,g,b = color.r*light*.49+.024,color.g*light*.66+.036,color.b*light*.54+.026
                    elseif y < tree and y >= canopy_bottom then
                        local sunward = clamp((y-canopy_bottom)*7,0,1)
                        local grain = clamp((vapor-.25)*1.5+ridge_detail*.24,0,1)
                        local light = .23+tree_edge*.15+grain*.19+sunward*.28
                        r,g,b = color.r*light*.78+.027+sunward*.040,color.g*light*.81+.037,
                            color.b*light*.63+.029
                    elseif stem and y < tree then
                        local wood = .045+vapor*.043+ridge_detail*.010
                        r,g,b = wood*1.23,wood*.98,wood*.75
                    end
                elseif forest and y < tree then
                    local light = .16 + vapor*.28 + tree_edge*.12
                    r, g, b = color.r * light*.56 + .015, color.g * light*.69 + .037,
                        color.b * light*.70 + .042
                elseif wetland and y < foreground*.73 and tree_edge > .64 then
                    r,g,b = r*.53+.028,g*.63+.046,b*.59+.054
                end
                if rainforest and y < tree and y > foreground and y < canopy_bottom and not stem then
                    r, g, b = r+.026, g+.074, b+.046
                elseif savanna and y >= foreground*.98 and y < tree
                    and (stem or (tree_edge > 0 and y > canopy_bottom)) then
                    r,g,b=.10+vapor*.06,.102+vapor*.069,.079+vapor*.047
                elseif dune and y < dune then
                    local ripple = math.max(0, math.sin(py*1.82+px*.14+vapor*2)-.58)
                    local crest = clamp(1-(dune-y)*23,0,1)
                    r,g,b=.39+vapor*.18+crest*.17+ripple*.16,
                        .22+vapor*.10+crest*.10+ripple*.087,.13+vapor*.073+crest*.054
                elseif wetland and (y < bank or (y < middle_trees and y > mid-.038)) then
                    local reed=math.max(0,tree_edge-.58)
                    r,g,b=.052+vapor*.07+reed*.14,.131+vapor*.12+reed*.22,.116+vapor*.08
                end
                if forest_material and y < foreground then
                    r,g,b = forest_floor(r,g,b,x,y,px,py,foreground,vapor,salt,forest_moisture,channels[iy])
                end
                r,g,b = r+distance_haze*.18, g+distance_haze*.32, b+distance_haze*.49
                r,g,b = r*(1-dim*.73), g*(1-dim*.55), b*(1-dim*.28)+dim*.023
            end
            if damage > 0 and y < horizon then
                local depth = y / horizon
                local ground_detail = smooth_noise(px*.52,py*.77,salt+683)
                local fade = 1-dim*.48
                if impact == "wildfire" then
                    -- Existing land and silhouettes remain. Irregular ash
                    -- covers parts of the grass and canopy, not the sky.
                    local scar = clamp((ground_detail + ridge_detail*.37 - .35) * 1.65,0,1)
                    local ash = (.09 + vapor*.12 + ground_detail*.09) * fade
                    local cover = damage * (.19 + scar*.77) * (1-depth*.27)
                    r,g,b = r*(1-cover)+ash*cover, g*(1-cover)+ash*.79*cover,
                        b*(1-cover)+ash*.69*cover
                elseif impact == "drought" then
                    local fissure = clamp(1-math.abs(ground_detail-.52)*24,0,1)
                    local dry_light = (.32+vapor*.19+ridge_detail*.10-fissure*.16)*fade
                    local cover = damage * (.22+.63*(1-depth*.72))
                    r,g,b = r*(1-cover)+dry_light*cover, g*(1-cover)+dry_light*.65*cover,
                        b*(1-cover)+dry_light*.35*cover
                elseif impact == "flood" then
                    local bank = .08 + damage*.21 + ridge_detail*.065
                    local cover = clamp((bank-y)*20,0,.92) * damage
                    local glint = math.max(0,math.sin(py*2.15+vapor*3.4+px*.028)-.61)
                    local silt = (.21 + vapor*.26 + glint*.32)*fade
                    r,g,b = r*(1-cover)+silt*.72*cover, g*(1-cover)+silt*.94*cover,
                        b*(1-cover)+silt*cover
                end
            end
            pixels[iy * width + ix + 1] = string.char(byte(r), byte(g), byte(b), 255)
        end
    end
    return table.concat(pixels)
end

return M
