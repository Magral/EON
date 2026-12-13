-- EON presentation adapter: climate drives the common Visual Core cloud generator.
-- No simulation RNG calls and no changes to the save schema.
local AtmosphereTexture = require "visual_core.atmosphere_texture"
local Random = require "visual_core.random"
local M = { SIZE = 640 }
local floor,sin,cos,min,max,abs=math.floor,math.sin,math.cos,math.min,math.max,math.abs
local SOURCE_SIZE=64
local CLEAR=string.char(0,0,0,0)

local function unit(value)
    return math.max(0, math.min(1, tonumber(value) or 0.5))
end

function M.parameters(world)
    local regions = world.planet.map.regions
    local moisture, temperature, disturbance = 0, 0, 0
    for _, region in ipairs(regions) do
        moisture = moisture + unit(region.moisture)
        temperature = temperature + unit(region.temperature)
        disturbance = disturbance + unit(region.disturbance or 0)
    end
    local count = math.max(1, #regions)
    moisture, temperature, disturbance = moisture / count, temperature / count, disturbance / count
    local style = "day"
    if disturbance >= 0.18 then
        style = "storm"
    elseif temperature <= 0.32 then
        style = "ice"
    elseif temperature >= 0.68 and moisture < 0.42 then
        style = "sunset"
    end
    -- Coarse climate bands bound regeneration costs while preserving differences between worlds.
    local band = math.min(4, math.floor(moisture * 4 + 0.5))
    local density = 0.45 + band * 0.27
    local seed = math.floor(tonumber(world.meta.seed) or 1) % 2147483647
    local key = table.concat({"weather-layered-v14", seed, style, band}, ":")
    return seed, style, density, key
end

-- The shared Visual Core texture supplies cloud mass. EON adds
-- independent cloud banks, broken small-scale edges and side lighting.
local function field(rng, grid)
    local values={}
    -- Independent draws avoid aligned streaks from neighbouring lattice hashes.
    for i=0,(grid+1)^2-1 do values[i]=rng:float() end
    return values
end

local function sample(values, grid, x, y)
    local ix,iy=floor(x),floor(y)
    local fx,fy=x-ix,y-iy
    if ix<0 or ix>=grid then ix,fx=ix%grid,0 end
    if iy<0 or iy>=grid then iy,fy=iy%grid,0 end
    fx,fy=fx*fx*(3-2*fx),fy*fy*(3-2*fy)
    local i=iy*(grid+1)+ix
    return (values[i]+(values[i+1]-values[i])*fx)*(1-fy)
        +(values[i+grid+1]+(values[i+grid+2]-values[i+grid+1])*fx)*fy
end

function M.rasterize(seed, style, density, checkpoint)
    local size,source=M.SIZE,SOURCE_SIZE
    local rgba=AtmosphereTexture.generate(source,source,seed,style,density)
    if checkpoint then checkpoint() end
    local rng=Random.new(seed):fork("eon.orbital.weather.fronts.v5")
    local cx,cy=rng:float(-.29,.29),rng:float(-.42,.51)
    local phase=rng:float(0,6.283)
    local storm,cold=style=="storm",style=="ice"
    local spin=(storm and 2.45 or (cold and 1.04 or .79))*rng:float(.83,1.22)
    if rng:integer(0,1)==0 then spin=-spin end
    local front=rng:float(-.20,.31)
    -- Bounded weather systems leave open sky between fronts. The
    -- Visual-Core texture modulates cloud mass, not the silhouette.
    local fronts={}
    local count=storm and 6 or min(5,2+floor(density*2))
    for k=1,count do
        local angle=phase+k*2.399963+rng:float(-.27,.27)
        local radius=rng:float(.30,.75)
        local system={u=cos(angle)*radius,v=sin(angle)*radius,
            c=cos(angle*.72),s=sin(angle*.72),
            a=rng:float(.20,.39),b=rng:float(.15,.25),gain=rng:float(.77,1.03)}
        -- A front carries its own growing and collapsing cloud cells.
        -- Seed on a fork so changing the internal structure never shifts
        -- the positions of the other fronts.
        local cells=rng:fork("cloud front cells "..k)
        local lobes={}
        local count=cells:integer(3,5)
        for j=1,count do
            -- Multi-scale weather complexes, not evenly spaced beads.
            -- Compact cores share a skirt, with a drifting anvil and
            -- a few leaking billows on one side of the wind.
            local along=((j-1)/max(1,count-1)-.50)*1.48+cells:float(-.15,.15)
            local bearing=-.12-along*along*.32+cells:float(-.26,.24)
            local width=cells:float(.23,.44)
            local length=cells:float(.27,.44)
            local lift=cells:float(.63,1.02)
            lobes[#lobes+1]={x=along,y=bearing,ix=1/width,iy=1/length,lift=lift}
            lobes[#lobes+1]={x=along+cells:float(.055,.20),
                y=bearing+cells:float(.14,.29),ix=1/(width*1.17),iy=1/(length*.86),lift=lift*.55}
            for _=1,cells:integer(1,3) do
                local x=along+cells:float(-.21,.23)
                local y=bearing+cells:float(-.24,.15)
                lobes[#lobes+1]={x=x,y=y,ix=1/cells:float(.11,.24),
                    iy=1/cells:float(.12,.29),lift=lift*cells:float(.42,.78)}
            end
        end
        system.lobes=lobes
        fronts[k]=system
    end
    local bands=field(rng:fork("banks"),24)
    local filament=field(rng:fork("sheared cirrus"),46)
    local tufts=field(rng:fork("tufts"),57)
    local haze=field(rng:fork("haze"),9)
    local ridges=field(rng:fork("front eddies"),67)
    local curl_noise=field(rng:fork("front velocity"),19)
    local folds=field(rng:fork("condensation folds"),81)
    local channels={}
    for i=0,source*source-1 do channels[i]=rgba:byte(i*4+4) end
    local envelope,lights,veil={},{},{}
    local density_bias=(density-.94)*.14
    local idx=0
    for y=0,size-1 do
        local ny=(y+.5)*2/size-1
        local wind=.092*sin(ny*4.4+phase)+.028*sin(ny*12-phase)
        for x=0,size-1 do
            idx=idx+1
            local nx=(x+.5)*2/size-1
            local edge=1-nx*nx-ny*ny
            if edge>0 then
                local dx,dy=nx-cx,ny-cy
                local radius=dx*dx+dy*dy
                local curl=spin*max(0,1-radius*1.52)^2
                local c,s=cos(curl),sin(curl)
                local u,v=cx+dx*c-dy*s+wind,cy+dx*s+dy*c
                local gx,gy=u*.5+.5, v*.5+.5
                local sx,sy=gx*source-.5,max(0,min(1,gy))*(source-1)
                local xi,yi=floor(sx),floor(sy)
                local fx,fy=sx-xi,sy-yi
                local left,right=xi%source,(xi+1)%source
                local y0,y1=yi*source,min(source-1,yi+1)*source
                local a=(channels[y0+left]*(1-fx)+channels[y0+right]*fx)*(1-fy)
                    +(channels[y1+left]*(1-fx)+channels[y1+right]*fx)*fy
                local body=min(1,max(0,(a-8)*.0053))
                local broad=sample(haze,9,gx*8.9,gy*8.9)
                local billows=sample(bands,24,gx*23.9,gy*23.9)
                -- Small cumulus cells retain round footprints even
                -- where the larger air mass has been strongly sheared.
                local tx=unit(.5+nx*.40+u*.082+(billows-.5)*.045)
                local ty=unit(.5+ny*.40+v*.082+(broad-.5)*.045)
                local teeth=sample(tufts,57,tx*56.9,ty*56.9)
                local shear=sin(u*3.0+phase+v*1.1)*.075+(broad-.5)*.056
                local filament_x=unit(.5+u*.36+(billows-.5)*.09)*45.98
                local filament_y=unit(.5+(v+shear)*.47)*45.98
                -- Thin clouds stretch in the wind; the packed layer is
                -- separate in opacity from the lower, tall weather banks.
                local grain=sample(filament,46,filament_x*.39+12.1,filament_y)
                local fibre=max(0,1-abs(grain-.54)*9.1)^2
                local wave=front+.23*sin(u*3.1+phase)-u*.20+(broad-.5)*.24
                local latitude=abs(v-wave)
                local belt=max(0,1-latitude*(cold and 2.8 or 4.0))*max(0,min(1,(broad-.21)*1.8))
                local velocity=sample(curl_noise,19,gx*18.82,gy*18.82)-.5
                local filament_fold=sample(folds,81,
                    unit(gx+velocity*.028)*80.95,unit(gy+shear*.18)*80.95)
                local plume,edge_band,high_arc,condensed=0,0,0,0
                for _,system in ipairs(fronts) do
                    local xx,yy=u-system.u,v-system.v
                    local across=(xx*system.c+yy*system.s)/system.a
                    local along=(-xx*system.s+yy*system.c)/system.b
                    local roll_arc=across*across*(.24+velocity*.23)
                        +across*(.12+phase*.027)+(billows-.5)*.18
                    local bent=along+roll_arc
                    -- Near a front, condensation forms protruding
                    -- lobes and cuts into the lee edge, not streaks
                    -- extruded along the travel direction.
                    local flank=(billows-.5)*.24+(teeth-.5)*.23
                    local distance=across*across*(.94+flank*.41)
                        +(bent+flank)^2
                    if distance<1.84 then
                        local lobe=unit(1-distance*.64)
                        plume=max(plume,lobe*system.gain)
                        local wx=across+(teeth-.5)*.046+velocity*.081
                        local wy=bent+(billows-.5)*.067+(filament_fold-.5)*.052
                        local overlap,skirts=0,0
                        for _,cell in ipairs(system.lobes) do
                            local cx=(wx-cell.x)*cell.ix
                            if abs(cx)<1.07 then
                                local cy=(wy-cell.y)*cell.iy
                                local base=unit((1-cx*cx-cy*cy)*1.08)
                                local mass=cell.lift*base
                                overlap=max(overlap,mass)
                                skirts=skirts+mass
                            end
                        end
                        local merge=unit(overlap+max(0,skirts-overlap)*.17)
                        condensed=max(condensed,merge*(.61+lobe*.39)*system.gain)
                        local rough=(teeth-.5)*.12+(broad-.5)*.18+velocity*.37
                        local lip=bent-.20+across*across*.27+rough
                        local taper=unit(1-abs(across)*.84)
                        local deck=unit(1-abs(lip)*2.65)*taper
                        edge_band=max(edge_band,deck*deck*system.gain)
                        local stacked=unit(1-abs(lip+.30+(filament_fold-.5)*.17)*6.7)
                        high_arc=max(high_arc,stacked*stacked*taper*system.gain)
                    end
                end
                -- The edge belongs to each bank, not to an opaque
                -- equatorial streak. Leave windows between billows and
                -- let thin cirrus keep a quieter outline on clear worlds.
                local curl_break=unit((teeth+grain*.27-.47)*2.1)
                local pockets=unit((billows-.34)*2.5)*unit((broad-.29)*2.8)
                local turbulence=sample(ridges,67,
                    unit(gx+(broad-.50)*.048)*66.95,unit(gy+shear*.17)*66.95)
                local roll=unit((turbulence*.71+teeth*.53+billows*.24-.57)*2.34)
                -- Cumulus towers make bounded lobes with small optical
                -- windows between them. The broad wind field steers their
                -- trail, but cannot draw an opaque smear across a continent.
                local pressure=condensed*(.58+body*.20)+plume*.16
                    +.073*billows+.053*teeth+density_bias+edge_band*.064
                    +belt*(storm and .059 or .011)
                local limit=storm and .305 or (cold and .360 or .379)
                local scallop=(filament_fold-.5)*.069+(turbulence-.5)*.074
                local core=unit((pressure-limit+scallop)*4.18)
                -- Long, irregular shadowed lanes open the storm to the
                -- surface. Wisps remain around the low-optical-depth skirt.
                local lanes=unit(1-abs(grain-.40+(filament_fold-.50)*.24)*5.7)
                local windows=.43+.57*unit((teeth+filament_fold*.37-.49)*2.65)
                local bank=unit((condensed-.06)*2.12+plume*.17)
                local fray=unit(1-abs(pressure-limit+.064)*9.2)*unit((broad-.29)*2.96)
                local loft=unit(plume*.69+belt*.19)*fray*(.19+body*.81)
                local film=(fibre*.15+unit((grain-.46)*2.6)*.052)*loft
                local threads=unit((filament_fold*.65+grain*.51-.43)*2.7)
                film=film+edge_band*edge_band*fibre*roll*.049+high_arc*threads*(.046+.061*body)
                -- Thin polar streams circle the globe rather than
                -- looking like a third copy of the central weather banks.
                local wave_pole=.70+.075*sin(u*4.8+phase)+velocity*.15
                local gap=abs(abs(v)-wave_pole)
                local polar=unit(1-gap*8.6)*unit((broad*.65+billows*.61-.39)*2.34)
                local polar_grain=sample(filament,46,unit(.50+u*.36)*45.95,
                    unit(.5+(v+velocity*.16)*.46)*45.95)
                local polar_fibre=unit(1-abs(polar_grain-.52)*7.5)
                film=film+polar*polar*polar_fibre*unit((density-.35)*.67)*(cold and .29 or .18)
                local limb=min(1,edge*8)
                local breakwater=unit(.64+(teeth-.50)*.42+(grain-.50)*.52+fibre*.26)
                local tower=core*bank*(.32+windows*.49+breakwater*.11+curl_break*.08)
                    *(storm and .90 or (cold and .79 or .76))
                envelope[idx]=limb*tower*(1-lanes*.37*(1-core*.55))
                veil[idx]=limb*film
                local daylight=unit(.53-nx*.49+ny*.53)
                lights[idx]=.17+.24*daylight+.17*billows+.24*teeth+.065*fibre
                    +roll*.10+high_arc*.13+filament_fold*.08
            else
                envelope[idx]=0
            end
        end
        if checkpoint then checkpoint() end
    end
    local sunset=style=="sunset"
    local pixels={}
    for i=1,size*size do
        local mass=envelope[i]
        local cirrus=veil[i] or 0
        local cover=mass+(1-mass)*cirrus
        if cover > .002 then
            -- Neighbouring light and shadow run across the windward
            -- margin. Thin edges stay translucent over the ground.
            local x=(i-1)%size
            local sunward=x>=1 and (envelope[i+size-1] or 0) or 0
            local leeward=x<size-1 and (envelope[i-size+1] or 0) or 0
            local farther=x>=3 and (envelope[i+(size-1)*3] or 0) or 0
            local low_deck=x>=5 and (envelope[i+size*5-5] or 0) or 0
            local shelf=unit((farther*.54+low_deck*.46-mass)*2.56)
            local emboss=max(-.38,min(.52,(mass-sunward)*2.65+(mass-farther)*1.24+(leeward-sunward)*.36))
            local undercut=unit((leeward-mass)*1.65)
            local scalloped_edge=unit((mass-sunward)*5.4)
            local lit=max(.21,min(1,lights[i]+emboss+mass*.19-shelf*.31
                +scalloped_edge*.14-undercut*.19))
            -- Silver crests, blue shadow within the cloud banks, and a
            -- second faint cirrus sheet. Premultiplied in one texture.
            local warm=sunset and .11 or 0
            local rr=.43+lit*.55+warm*(1-lit)
            local gg=.55+lit*.44-warm*.21
            local bb=.72+lit*.27-warm
            local film=(1-mass)*cirrus
            pixels[i]=string.char(
                floor(255*(mass*rr+film*.70)+.5),
                floor(255*(mass*gg+film*.84)+.5),
                floor(255*(mass*bb+film*.97)+.5),
                floor(255*cover+.5))
        else
            pixels[i]=CLEAR
        end
        if checkpoint and i%size==0 then checkpoint() end
    end
    return table.concat(pixels)
end

-- An optical falloff behind the globe, lit from the same upper-left
-- direction as the surface. The atmospheric edge has no hit geometry.
M.RIM_SIZE, M.RIM_SCALE = 512, 1.13

function M.rim_profile(profile)
    profile=profile or {}
    local density=floor(unit(profile.atmosphere_density or .64)*6+.5)
    local haze=floor(unit((1-(profile.water_inventory or .59))*.73+
        (profile.greenhouse_strength or .44)*.27)*6+.5)
    return density/6,haze/6,table.concat({"atmosphere-limb-v3",density,haze},":")
end

-- Shared illumination pigments for orbit and the selected region.
-- The rasterizers place the light in their own camera space. This profile
-- describes the same sky fill and transmitted sunlight in both views.
function M.scene_light(density,haze,insolation)
    density,haze=unit(density or .64),unit(haze or .37)
    local power=unit(((tonumber(insolation) or 9)-3)/9)
    local aerosol=unit((haze-.29)*1.58)*density
    local strength=.64+density*.47
    return {
        strength=strength,
        sun_r=1+.22*aerosol,
        sun_g=.99+.044*aerosol,
        sun_b=.97-.22*aerosol,
        sky_r=.19+.12*aerosol+.043*power,
        sky_g=.40+.09*power+.043*aerosol,
        sky_b=.69+.13*power-.12*aerosol
    }
end

function M.rim(density,haze)
    density,haze=unit(density or .64),unit(haze or .37)
    local size,scale=M.RIM_SIZE,M.RIM_SCALE
    local pixels={}
    local sqrt=math.sqrt
    local height=.032+density*.056
    for y=0,size-1 do
        local ny=((y+.5)*2/size-1)*scale
        for x=0,size-1 do
            local nx=((x+.5)*2/size-1)*scale
            local radius=sqrt(nx*nx+ny*ny)
            local distance=radius-1
            local pixel=CLEAR
            if distance>-.025 and distance<height then
                local sun=unit(.33+(-nx*.62+ny*.77)/radius*.80)
                local air=unit(1-max(0,distance)/height)^3
                local inward=unit(1+distance/.025)
                local sheet=(.006+density*.006)
                local ridge=unit(1-abs(distance-.001)/sheet)^2
                local blue=air*inward*(.048+sun*.16)*(.59+density*.58)
                local pearl=ridge*(.055+sun^2*.62)*(.64+density*.36)
                -- Thin, nearly white lower air at the sunlit tangent;
                -- a wider deep blue skirt above it fades into space.
                local warm=haze*sun^2
                local rr=(blue*(.07+warm*.25)+pearl*(.33+sun*.39+warm*.17))*255
                local gg=(blue*(.34+sun*.25)+pearl*(.62+sun*.26+warm*.08))*255
                local bb=(blue*(.92+sun*.07)+pearl*(.99-warm*.14))*255
                local a=255*(blue+pearl)
                pixel=string.char(floor(rr+.5),floor(gg+.5),floor(bb+.5),floor(a+.5))
            end
            pixels[#pixels+1]=pixel
        end
    end
    return table.concat(pixels)
end

return M
