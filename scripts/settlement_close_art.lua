-- Close-observation skyline. Site, era, density and incident light drive a
-- repeatable illustration without consuming the simulation random stream.
local M={SIZE=144, HERO_SIZE=288}
local min,max,sqrt,sin,abs,floor=math.min,math.max,math.sqrt,math.sin,math.abs,math.floor
local function unit(x) return max(0,min(1,x)) end
local function byte(x) return floor(unit(x)*255+.5) end
local styles={
    aquatic={{.135,.24,.28}, {.54,.78,.70}, "shell"},
    dry={{.35,.20,.14}, {.89,.66,.42}, "terrace"},
    cold={{.18,.24,.34}, {.68,.78,.86}, "spine"},
    steppe={{.34,.235,.145}, {.76,.64,.41}, "gable"},
    canopy={{.12,.25,.23}, {.40,.69,.55}, "fold"},
    grove={{.19,.224,.16}, {.55,.67,.40}, "ridge"}
}
local function style(b)
    if b=="ocean" or b=="wetland" then return styles.aquatic end
    if b=="desert" or b=="savanna" then return styles.dry end
    if b=="alpine" or b=="tundra" then return styles.cold end
    if b=="grassland" then return styles.steppe end
    if b=="rainforest" then return styles.canopy end
    return styles.grove
end
local function mount(u,kind)
    if kind=="shell" then return sqrt(max(0,1-u*u)) end
    if kind=="terrace" then return abs(u)<.68 and 1 or .59 end
    if kind=="spine" then return (1-abs(u))^1.55 end
    if kind=="gable" then return 1-abs(u)*.96 end
    if kind=="fold" then return max(0,1-abs(u*.91+.22)^.67) end
    return max(0,1-abs(u+.12)*1.02)
end

-- A stable sequence of lots in one fixed view. Population chooses how
-- many are painted; it must not change the seed or relocate earlier lots.
local lots={{48,2},{40,1},{58,1},{33,2},{65,2},{23,1},
    {75,1},{18,2},{81,2},{9,1},{88,1},{7,2}}
function M.story_sites(seed,region,era,population)
    local result={}
    if not population or population<=0 then return result end
    era=max(0,min(4,floor(era)))
    local target=min(#lots,max(1,floor(sqrt(population)*.94)))
    local kind=style(region.biome)[3]
    local state=(seed+region.id*8837)%65521
    local function random()
        state=(state*25173+13849)%65521
        return state/65521
    end
    for i=1,target do
        local x,row=lots[i][1],lots[i][2]
        x=x+(random()-.5)*2.1
        local base=(row==1 and 38 or 25)+random()*3.4
        local w=3.55+random()*1.75+(i==1 and .40 or 0)
        local h=5.5+random()*5+era*(2.45+random()*2.2)
        local roof=4.2+random()*4.8+(kind=="spine" and 3.2 or 0)
        local hub=i==1 and era>0
        if hub then h=h+era*1.6 end
        local hull=kind=="shell" and state%3 or nil
        if hull==0 then w=w*1.12; roof=roof*.73 elseif hull==1 then roof=roof*1.22 end
        if region.biome=="wetland" then roof=roof*.84 end
        local crown=hub and (era>=3 and 11 or 7) or 1
        result[i]={x=x,base=base,w=w,h=min(h,95-base-roof-crown),
            roof=roof,row=row,id=i,hub=hub,hull=hull}
    end
    return result
end

-- The frame has two staggered rows. Reserve the same clear spans between
-- lots even when the neighbouring lot hasn't been built yet.
function M.story_quays(seed,region,era,population)
    local planned=M.story_sites(seed,region,era,(#lots/.94+1)^2)
    local quays={}
    for _,c in ipairs(M.story_sites(seed,region,era,population)) do
        local reach=c.w*.92+1.3
        local left,right=max(1,c.x-reach),min(95,c.x+reach)
        local neighbor_gap=.96
        for _,n in ipairs(planned) do
            if n.row==c.row and n.id~=c.id then
                local mid=(c.x+n.x)*.5
                if n.x<c.x then left=max(left,mid+neighbor_gap)
                else right=min(right,mid-neighbor_gap) end
            end
        end
        local front=c.row==2
        local top=c.base-(front and 3.3 or 6.1)
        quays[c.id]={left=left,right=right,top=top,foot=16.5+(c.id%4)*.43,
            fascia=front and 2.55 or 1.72,
            post_left=max(left+.57,c.x-c.w*.60),post_right=min(right-.57,c.x+c.w*.60),
            dock=front and left+(right-left)*(.32+(c.id%3)*.17) or nil}
    end
    return quays
end

-- The two rows have different tidal heights. Grow paired flared ribs
-- into each deck, without closing the channel between neighbouring lots.
local function quay_pixel(c,q,x,y,grain,sun)
    if y>c.base+.22 or x<q.left or x>q.right or y<q.foot-.55 then return end
    local h=y-q.top
    local span=min(x-q.left,q.right-x)
    local rise=c.base-q.top
    local near=c.row==1 and .78 or 1
    local pile=x<(q.post_left+q.post_right)*.5 and q.post_left or q.post_right
    local dist=abs(x-pile)
    local side=(sun>c.x and 1 or -1)
    local tide=y-q.foot
    local lip=h+q.fascia
    if q.dock and h<=0 and h>=-6.1 then
        local t=unit(-h/6.1)
        local dx=x-q.dock-(q.dock-c.x)*.18*t
        local edge=abs(dx)/(1.11+.69*t)
        if edge<1 then
            local plank=(h+c.id*.23)%1.3<.38 and .49 or .87
            local l=(.92-edge*.23+grain)*plank
            if edge>.72 then return .14,.28,.31,.98 end
            return .74*l,.68*l,.48*l,.98
        end
    end
    if lip>=0 and h<.38 then
        local l=near*(.96+grain-span*.042)
        if h>-.35 then return .98*l,.77*l,.43*l,1 end
        if lip<.52 then return .07,.13,.20,1 end
        if dist<.52 or span<.63 then return .28*l,.34*l,.36*l,1 end
        return .34*l,.57*l,.55*l,1
    end
    if tide<.43 and dist<1.78 then
        -- Small broken collars meet the moving reflected image. Keep the
        -- outside genuinely clear so the landscape can mirror the shells.
        local l=(1-dist*.49)*near
        return .37,.87,.82,unit(l*(1.14-abs(tide)))
    end
    if tide<0 then return end
    local flare=unit(1+lip/5)^2+unit(1-tide/3)*.65
    if h>0 then
        flare=unit(h/rise)^2*1.35
        if rise-h<1 and abs(x-c.x)<c.w*.89 then
            if rise-h<.39 then return .47*near,.57*near,.53*near,1 end
            return .074,.15,.19,1
        end
    end
    local neck=c.w*.14+.12
    local width=neck+flare*(abs(x-c.x)<abs(pile-c.x) and 1.86 or .77)
    if dist<width then
        local face=(x-pile)*side/width
        local l=near*(.46+.33*face+.22*unit(1-abs(face-.59)*3)+grain)
        if tide<1.32 or (lip<0 and lip>-.74) or (h>0 and h<1.05) then
            return .52*l,.53*l,.40*l,.99
        end
        return .067+.16*l,.105+.38*l,.15+.34*l,.99
    end
end

-- Sweep the crown off centre and turn the ridges towards its peak.
-- No new random draws: direction, pitch and rib count belong to the lot.
local function shell_profile(c,v)
    -- Later epochs put a landmark at x=0 on the central lot.
    if c.hub then return (1-v*v)^1.55 end
    local p=c.id%2==1 and v or -v
    if c.hull==0 then return unit((1-v*v)^.60*(1-.49*p)) end
    if c.hull==1 then return unit(1-abs(p-.39*(1-v*v))^1.32)^1.11 end
    return unit(1-abs(p+.39*(1-v*v))^.84)^1.06
end

local function shell_panel(c,v,h,roof,grain,era,sun,curve)
    local side=(sun>c.x and 1 or -1)*v
    local light=unit(.53+side*.47+grain)
    local p=c.id%2==1 and v or -v
    local facing=c.row==1 and .87 or 1
    local r,g,b
    if curve>=0 then
        local t=unit(curve/(c.roof+1.2))
        local line=c.h+roof-h
        local peak=c.hub and 0 or c.hull==1 and .30 or -.34
        local rib=((p-peak)*(2.30+.24*(c.id%3))/(1-.71*t)+.18)%1
        local ridge=unit(1-abs(rib-.73)*3.1)
        local sheen=unit(.07+.51*light+t*.19+ridge*.30+grain)
        if c.hull==2 or c.hull==0 and c.id%3==2 then
            r,g,b=.33+.73*sheen,.087+.48*sheen,.08+.18*sheen
        elseif c.hull==0 then
            r,g,b=.09+.26*sheen,.17+.51*sheen,.34+.53*sheen
        else
            r,g,b=.025+.24*sheen,.24+.61*sheen,.25+.46*sheen
        end
        local rim=unit(1.47-line*1.45)*(.56+side*.43)
        r,g,b=r+rim*.98,g+rim*.58,b+rim*.22
        if curve<.63 then
            r,g,b=.19+.83*light,.26+.47*light,.25+.15*light
        elseif curve<1.09 then r,g,b=r*.64,g*.71,b*.75 end
    elseif curve>-.78 or h<.7 then
        r,g,b=.045,.105,.15
    else
        local inset=unit(-curve-.74)
        local edge=unit((side-.54)*3)
        local l=light*(.67+.33*inset)
        local rib=unit(1-abs(abs(p+.05)-.70)*11)
        r,g,b=.04+.25*l+.40*edge+.23*rib,.105+.38*l+.27*edge+.23*rib,.17+.37*l+.095*edge+.13*rib
        -- Round bays, vertical flutes and long arched galleries have
        -- deliberately different rhythms at small viewing sizes.
        local dy=h-min(3.41,c.h*.37)-.77*p*p
        if era>0 then dy=((dy+2.35)%4.7)-2.35 end
        local u=p+.084
        local bay
        if c.hull==0 then
            bay=(u/.568)^2+(dy/1.04)^2
        elseif c.hull==1 then
            bay=(((u+.19)%.38-.19)/.114)^2+(dy/(1.59-.53*u))^2
            if abs(u)>.55 then bay=4 end
        else
            bay=((u+.088)/.255)^2+(dy/1.41)^2
            if p>.24 then bay=((p-.42)/.125)^2+((dy-.26)/1.16)^2 end
        end
        if bay<1.64 then
            if bay>1 or (c.hull==0 and abs(abs(u)-.20)<.053) then
                r,g,b=.045,.10,.15
            elseif era<2 then
                r,g,b=1,.76+.23*dy-.1*bay,.33+.17*dy-.057*bay
            else r,g,b=.46,.92,1 end
        elseif dy<0 and dy> -2 and abs(u)<.61 then
            local tint=unit(1+dy*.39)*(1-abs(u))*.44
            r,g,b=r+tint,g+tint*.43,b
        elseif curve>-1.46 then
            r,g,b=.12+.59*l,.23+.39*l,.21+.19*l
        elseif h<1.42+.69*p*p then
            r,g,b=.14+.46*l,.31+.42*l,.36+.17*l
        elseif c.h>8 and curve>-2.57 and abs(u)<.59 then
            local glint=unit(.22+light*.37-abs(u))
            r,g,b=.13+glint,.19+.60*glint,.21+.15*glint
        end
    end
    return r*facing,g*facing,b*facing
end

function M.rasterize(seed, region, era, density, light, hero, story_population, forest_ground, story_quay, steppe_ground)
    local raised_quay=story_quay and story_population and region.biome=="ocean"
    local grounded=forest_ground and story_population and region.biome=="temperate_forest"
    local steppe_support=steppe_ground and story_population and region.biome=="grassland"
    local local_support=grounded or steppe_support
    local size=hero and M.HERO_SIZE or M.SIZE
    era=max(0,min(4,floor(era)))
    density=max(3,min(7,floor(density)))
    local brightness=.72+.35*unit(((light or 10)-3)/10)
    local material=style(region.biome)
    local low,high,kind=material[1],material[2],material[3]
    local marsh=region.biome=="wetland"
    local state=(seed+region.id*8837)%65521
    local function random()
        state=(state*25173+13849)%65521
        return state/65521
    end
    local town={}
    if story_population then
        local lots_in_scene=M.story_sites(seed,region,era,story_population)
        for row=1,2 do
            for _,site in ipairs(lots_in_scene) do
                if site.row==row then town[#town+1]=site end
            end
        end
    else
        -- Distant roofs and nearer, wider dwellings with a shared threshold.
        for row=1,2 do
            local n=row==1 and max(2,density-2) or density
            for i=1,n do
                local x=9+(i-.5)*79/n+(random()-.5)*6
                local base=37-(row-1)*11+random()*5+(kind=="terrace" and i%2*4 or 0)
                local w=3.5+random()*4.6+(era==0 and 1.2 or 0)
                local height=5+random()*(era==0 and 5 or 8)+era*(2.5+random()*3.2)
                local roof=4+random()*6+(kind=="spine" and 4 or 0)
                local hub=row==1 and i==floor((n+1)/2) and era>0
                if hub then height=height+era*2; w=w+era*.75 end
                -- A marine settlement uses three hull forms instead of copying
                -- one dome. Reuse the seeded span/roof samples so land is identical.
                local hull=kind=="shell" and (state+i+row*2)%3 or nil
                if hull==0 then w=w*1.12; roof=roof*.73
                elseif hull==1 then roof=roof*1.22 end
                if marsh then roof=roof*.84 end
                local crown=hub and (era>=3 and 11 or 7) or 1
                height=min(height,95-base-roof-crown)
                town[#town+1]={x=x,base=base,w=w,h=height,roof=roof,row=row,id=i,hub=hub,hull=hull}
            end
        end

        -- Two or three routes lead from near ground to the existing main lane.
        -- The front row determines the points they serve; composition still follows
        -- population and era instead of adding new fictional settlements.
    end

    local quays=raised_quay and M.story_quays(seed,region,era,story_population)
    local sun
    if raised_quay then
        local disk=require("scripts.planet_map").landscape_light(seed,region.id,light)
        -- Historical sprite spans the central 1.65 heights of a 768×320 view.
        sun=48+(disk-.5)*96*(768/320)/1.65
    end
    local approaches={}
    -- No shared slab or routes over the painted slope.
    if not local_support and not raised_quay and story_population then
        local by_id={}
        for _,c in ipairs(town) do by_id[c.id]=c end
        for _,i in ipairs({1,4,5}) do
            local c=by_id[i]
            if c then
                local x=c.x-.08*c.w
                approaches[#approaches+1]={x=x,lean=(x-48)*.24,
                    top=24+sin(x*.07+region.id)*1.4,base=7+(c.id%3)*1.3,width=2.1+era*.17}
            end
        end
    elseif not local_support and not raised_quay then
        for i=1,density>=6 and 3 or 2 do
            local c=town[#town-density+floor((i-.5)*density/(density>=6 and 3 or 2))+1]
            local x=c.x-.08*c.w
            approaches[i]={x=x, lean=(x-48)*.24, top=24+sin(x*.07+region.id)*1.4,
                base=7+(c.id%3)*1.3, width=2.1+era*.17}
        end
    end
    local columns,pixels={},{}
    for px=0,size-1 do
        local x=(px+.5)*96/size
        local column,foundations={},{}
        for _,c in ipairs(town) do
            local v=(x-c.x)/c.w
            local q=quays and quays[c.id]
            if abs(v)<=1 or q and x>=q.left and x<=q.right then
                local roof_shape=abs(v)<=1 and mount(v,kind) or 0
                if c.hull==0 then
                    roof_shape=unit(1.19-abs(v)*1.32)
                elseif c.hull==2 then
                    roof_shape=unit(1-abs(v+.22)^.72)
                end
                if q and abs(v)<=1 then roof_shape=shell_profile(c,v) end
                local form
                if grounded then
                    form=(seed+region.id*17+c.id*5)%3
                    if form==0 then
                        roof_shape=.62*sqrt(max(0,1-v*v))
                    elseif form==1 then
                        roof_shape=unit(1.09-abs(v+.23)*1.02)^.85
                    else
                        roof_shape=(1-abs(v*.92))^1.36
                    end
                end
                column[#column+1]={house=c,v=v,roof=c.roof*roof_shape,form=form,quay=q}
            end
            if kind~="shell" and abs(v)<=1.58 then foundations[#foundations+1]={house=c,v=v} end
        end
        columns[px],columns[px+size]=column,foundations
    end
    for py=0,size-1 do
        local y=(py+.5)*96/size
        for px=0,size-1 do
            local x=(px+.5)*96/size
            local r,g,b,a=0,0,0,0
            local u=(x-48)/44
            local q=u*u+((y-24)/10.5)^2
            if not local_support and not raised_quay and q<1 then
                local moss=unit(sin(x*.35+y*.22)*.42+.47)
                local floor_light=.28+(.46-.21*sin(x*.21))*unit(1-q*2.7)
                r,g,b=low[1]*floor_light+high[1]*moss*.18,low[2]*floor_light+high[2]*moss*.18,
                    low[3]*floor_light+high[3]*moss*.12
                a=unit((1-q)*4)*.85
            end
            local path_y=24+sin(x*.07+region.id)*1.4
            if kind=="shell" and not raised_quay then
                -- A low, curved quay supports the front row rather than
                -- floating the settlement on a single thin horizontal line.
                local span=(x-48)/42
                local crest=path_y+3.1-abs(span)^2*2.9
                local foot=17.6+1.5*span*span
                local panel=(x+region.id*.31)%5.1
                if abs(span)<1 and y>=foot and y<=crest then
                    local facet=.95+.17*sin(x*.13)+.05*sin(x*.94+y*.31)
                    if panel<.55 then facet=facet*.70 end
                    if y>crest-.85 then
                        r,g,b,a=(marsh and .53 or .42)*facet,.65*facet,.61*facet,.96
                    elseif y<foot+1.2 then
                        r,g,b,a=.09,.18,.21,.97
                    else
                        local side=(y-foot)/(crest-foot)
                        r,g,b,a=(.13+side*.11)*facet,(.24+side*.15)*facet,
                            (.24+side*.19)*facet,.97
                    end
                elseif abs(span)<.97 and y>=foot-3.85 and y<foot and panel<1.38 then
                    r,g,b,a=.09,.19,.22,.93
                end
            end
            -- Tapered connections read as depth. Pontoons have beams and
            -- cross-planks; dry and cold sites share a lower route grade only.
            if y>=5 and y<27 then
                for _,route in ipairs(approaches) do
                    local t=unit((y-route.base)/(route.top-route.base))
                    local center=route.x+route.lean*(1-t)
                    local side=(x-center)/(route.width*(1.16-.42*t))
                    if y>=route.base and y<=route.top and abs(side)<1.23 then
                        local edge=unit((1.24-abs(side))*4)
                        local join=unit((route.top-y)*.66+.8)
                        local boards=(y+region.id*.11)%2.1<.32 and .70 or 1
                        if kind=="shell" then
                            local l=(.72+.24*(1-side))*boards*join
                            if abs(side)>.84 then
                                r,g,b,a=.15*l,.27*l,.26*l,edge*.96
                            else
                                r,g,b,a=.43*l,.61*l,.52*l,edge*.98
                            end
                        else
                            local marl=(kind=="terrace" and .85 or .62)+.08*sin(x*2+y*1.1)
                            local shade=marl*(.76+.18*t)*(1-abs(side)*.21)
                            local rough=(.36+.44*unit(y/25))*edge
                            r,g,b=(r*(1-rough)+(low[1]+high[1]*.39)*shade*rough),
                                (g*(1-rough)+(low[2]+high[2]*.39)*shade*rough),
                                (b*(1-rough)+(low[3]+high[3]*.28)*shade*rough)
                            a=max(a,rough*.83)
                        end
                    elseif kind=="shell" and y>=route.base-1.6 and y<route.base and abs(x-route.x-route.lean)<route.width*1.48 then
                        local beam=(x-route.x-route.lean+route.width*1.5)%(route.width*1.75)<.85
                        if beam or y>route.base-.65 then r,g,b,a=.15,.25,.25,.94 end
                    end
                end
            end
            -- Parallel docks in wetlands/ocean, terraces or roads on land.
            if not local_support and not raised_quay and abs(x-48)<39 and abs(y-path_y)<1.9 then
                local seam=(x+region.id)%4<.65 and .70 or 1
                local t=y-path_y>.4 and .55 or .34
                if kind=="shell" then
                    r,g,b,a=.30*seam,.45*seam,.41*seam,.98
                else
                    r,g,b,a=(low[1]+high[1]*t)*seam,(low[2]+high[2]*t)*seam,
                        (low[3]+high[3]*t)*seam,.92
                end
            end
            local grain=sin(x*1.72+y*.51+region.id)*.043+sin(x*.38+y*1.93)*.023
            -- Rear dwellings sit above the lane. Continue the terrain under
            -- their thresholds with battered terraces before painting roofs.
            -- Front foundations bridge the smaller gap to the same lane.
            if local_support then
                for _,slice in ipairs(columns[px+size]) do
                    local c,v=slice.house,slice.v
                    local down=y-c.base
                    local shade=1-((v-.14)/1.44)^2-((down+.8)/2.65)^2
                    if shade>0 and shade*.62>a then
                        r,g,b,a=steppe_support and .13 or .09,.12,steppe_support and .11 or .08,shade*.62
                    end
                    local edge=1.08+sin(v*10+c.id)*.055
                    if down<.35 and down>-1.45+abs(v)*.40 and abs(v)<edge then
                        local stone=.68+grain+(sin(x*2.9+c.id)>.25 and -.12 or .05)
                        r,g,b,a=.35*stone,.31*stone,.22*stone,.96
                    end
                end
            elseif kind~="shell" and y>=path_y-2 then
                for _,slice in ipairs(columns[px+size]) do
                    local c,v=slice.house,slice.v
                    local t=unit((y-path_y+2)/(c.base-path_y+3))
                    local width=1.56-.50*t
                    if y<c.base+.28 and abs(v)<width then
                        local edge=unit((width-abs(v))*7)
                        local course=(y+(x-c.x)*.18+c.id*.51)%2.9
                        local shade=.27+t*.29-v*.10+grain+(course<.42 and -.09 or 0)
                        r,g,b=low[1]*.83+high[1]*shade*.33,low[2]*.86+high[2]*shade*.38,
                            low[3]*.90+high[3]*shade*.35
                        a=max(a,edge*.98)
                    end
                end
            end
            for _,slice in ipairs(columns[px]) do
                local c,v,roof=slice.house,slice.v,slice.roof
                local h=y-c.base
                if slice.quay then
                    local qr,qg,qb,qa=quay_pixel(c,slice.quay,x,y,grain,sun)
                    if qa then r,g,b,a=qr,qg,qb,qa end
                elseif kind=="shell" and h<0 and h>=-6 and (abs(v)>.49 and abs(v)<.8 or h>-1) then
                    r,g,b,a=.103,.21,.23,.90
                end
                if slice.quay and abs(v)<=1 and h>=0 and h<=c.h+roof then
                    local taper=unit(1-h/c.h)
                    -- Extend only the shell lip over the narrower facade.
                    local curve=h-c.h+1.31*(1-v*v)+.38*(c.id%2==1 and v or -v)
                    if curve>=0 or abs(v)<=1-.15*taper-.18*taper*taper-.13*(1-taper)^3 then
                        r,g,b=shell_panel(c,v,h,roof,grain,era,sun,curve)
                        a=1
                    end
                elseif abs(v)<=1 and h>=0 and h<=c.h+roof then
                    local shade=.27+(1-v)*.20+unit(h/(c.h+c.roof))*.38+grain
                    local seam=(h>=c.h and ((x-c.x)*.91+h*.53)%2.9<.47)
                        or (h<c.h and (h+floor(x*.31)*.62)%2.7<.27)
                    if h>=c.h then shade=shade+.12 end
                    if kind=="gable" and h<c.h then
                        -- Layered plaster and a lower stone plinth on open grassland.
                        -- Keep the same houses and terrain foundations.
                        if h<1.6 then shade=shade-.16
                        elseif h<c.h*.72 and (h+v*.45+c.id*.23)%2.18<.44 then shade=shade+.07 end
                    end
                    if seam then shade=shade-.15 end
                    if h>=c.h and roof+c.h-h<.56 then shade=shade+.14 end
                    if v>.49 then shade=shade-.15 end
                    if c.row==1 then shade=shade*.74 end
                    shade=unit(shade)
                    r,g,b=low[1]+(high[1]-low[1])*shade,low[2]+(high[2]-low[2])*shade,low[3]+(high[3]-low[3])*shade
                    if grounded then
                        local grain2=sin(h*4+x*2.7)*.038+grain*.38
                        local side=v>.45 and .77 or 1
                        if h>=c.h then
                            local eave=h-c.h
                            local rib=(v*5.2+eave*.68+c.id*.39)%1<.18 and -.065 or .021
                            local sun=unit(shade+rib+grain2)
                            if slice.form==0 then r,g,b=.29+sun*.34,.25+sun*.27,.17+sun*.19
                            elseif slice.form==1 then r,g,b=.32+sun*.35,.19+sun*.29,.12+sun*.18
                            else r,g,b=.21+sun*.29,.28+sun*.25,.19+sun*.19 end
                        else
                            local timber=.44+shade*.37+grain2
                            local trim=h>c.h-.85 or h<1.10 or (abs(v)>.80 and abs(v)<.88)
                            local factor=trim and .63 or 1
                            r,g,b=(.22+timber*.39)*side*factor,(.17+timber*.32)*side*factor,
                                (.10+timber*.24)*side*factor
                        end
                    end
                    if abs(v+.08)<.16 and h>0 and h<min(4,c.h) then
                        r,g,b=r*.43,g*.49,b*.54
                    elseif h>=2 and h<c.h-1 and (era>0 and (h+c.id)%4.8<1.46 and (x-c.x+20)%4.4<1.37
                        or era==0 and h<3.6 and abs(v+.49)<.17) then
                        local warm=era<2
                        r,g,b=warm and .95 or .46,warm and .66 or .80,warm and .32 or .87
                    end
                    if c.hull then
                        local row_light=c.row==1 and .71 or 1
                        if h>=c.h then
                            -- Curving ribs follow the cross-section, not a screen grid.
                            local belly=unit((h-c.h)/max(c.roof,1))
                            local ribs=(v*(6.4+c.hull)+belly*(.43+.64*abs(v))+c.id*.17)%1
                            local sheet=unit(.33+(1-v)*.16+belly*.33+grain)
                            if ribs<.12 then sheet=sheet+.16
                            elseif ribs<.21 then sheet=sheet-.14 end
                            if c.h+roof-h<.54 then sheet=sheet+.17 end
                            if marsh then
                                -- Mud, reeds and shorter overhangs in shallows.
                                r,g,b=(.22+.43*sheet)*row_light,
                                    (.25+.39*sheet)*row_light,(.13+.30*sheet)*row_light
                            else
                                r,g,b=(.15+.40*sheet)*row_light,
                                    (.29+.44*sheet)*row_light,(.29+.47*sheet)*row_light
                            end
                        elseif h>c.h-1.10 then
                            -- Dark eave and a slightly oxidised outer band.
                            local lip=h>c.h-.36 and .32 or .12
                            r,g,b=(.075+lip*.48)*row_light,
                                (.17+lip*.64)*row_light,(.20+lip*.61)*row_light
                        elseif h<1.38 then
                            r,g,b=.085*row_light,.15*row_light,.17*row_light
                        elseif h>=2 and h<c.h-1.55 then
                            local pane_x=(v+.65)*(c.hull==0 and 1.77 or 1.32)
                            local pane_y=era==0 and (h-3.65) or ((h-3.1)%5.1-1)
                            local q=((pane_x+.51)%1-.51)^2/.034+(pane_y*.59)^2
                            if q<1.55 and abs(v)>.22 and abs(v)<.84 then
                                if q<.82 then
                                    local warm=era<2
                                    r,g,b=(warm and .94 or .46)*row_light,
                                        (warm and .66 or .88)*row_light,(warm and .37 or .94)*row_light
                                else
                                    r,g,b=.095*row_light,.17*row_light,.18*row_light
                                end
                            end
                        end
                    end
                    a=1
                end
                -- Only the actual era determines the shared landmark silhouette.
                if c.hub and abs(v)<=1 then
                    local crown=h-c.h-c.roof
                    if era==1 and abs(v-.43)<.16 and h>c.h-2 and crown<4 then
                        r,g,b,a=.36,.26,.23,1
                    elseif era==2 and crown>-.6 and crown<6 and (v/.53)^2+((crown-2.2)/3.2)^2<=1 then
                        r,g,b,a=.39+grain,.63+grain,.68+grain,1
                    elseif era>=3 and (abs(v)<.10 and crown>=-1 and crown<10
                        or abs(v)<.43 and abs(crown-6.5)<.83) then
                        r,g,b,a=.55,.84,.83,1
                    end
                end
            end
            pixels[#pixels+1]=string.char(byte(r*a*brightness),byte(g*a*brightness),byte(b*a*brightness),byte(a))
        end
    end
    return table.concat(pixels)
end
return M
