local SpeciesNames=require "scripts.species_names"
local N=require "scripts.narrator"
local Editor=require "scripts.story_editor"
local BookTurn=require "scripts.civilization_turn_book"
local Navigation=require "scripts.ui_navigation"
local E=require "scripts.eon"
local Map=require "scripts.planet_map"
local Close=require "scripts.settlement_close_art"
local Town=require "scripts.settlement_art"
local Identity=require "scripts.procedural_identity"
local Observations=require "scripts.story_observations"
local Material=require "scripts.story_material"
local ResidentLayout=require "scripts.story_resident_layout"
local OceanResidents=require "scripts.story_ocean_residents"
local M={}

function M.species(world,species,named)
    local f=Material.field(world,species)
    if f then
        local _,body,tail=N.describe(f,nil,named and world.meta.seed or nil)
        return body..(tail and " "..tail or "")
    end
end

function M.connect(s,enabled)
    local book=s.world.chronicle.book
    s.story_book=s.turn_clock and book and book.active==true or false
    -- Normal play reads this Book directly. The old timed coroutine is
    -- retained only for the existing internal diagnostic fixtures.
    s.story_run=nil
    if not s.turn_clock then
        s.story_run=N.attach(s.world,enabled,function(out)
            return coroutine.yield(out)
        end)
    end
    s.story_line,s.story_page,s.story_open,s.story_map=1,1,false,false
    s.story_notes_mode,s.story_reading=false,false
    s.story_destination=nil
    s.story_wait,s.story_step,s.story_reply=nil,nil,nil
    s.story_scenery_job,s.story_composite=nil,nil
end

-- Suspend only the active Lua step. No GUI calls or saves inside the coroutine.
function M.advance(s)
    if not s.story_run then E.Biosphere.season_step(s.world,s.rng) return true end
    s.story_step=s.story_step or coroutine.create(function()
        local _,annual=E.Biosphere.season_step(s.world,s.rng)
        if annual then N.collect(s.world,s.story_run) end
    end)
    local ok,offer=coroutine.resume(s.story_step,s.story_reply)
    assert(ok,offer)
    s.story_reply=nil
    if offer then
        s.story_wait,s.story_seconds,s.story_first=offer,15,1
        return false
    end
    s.story_step=nil
    return true
end

function M.slow(s)
    local book=s.world.chronicle.book
    return s.story_run and book.warning and book.warning==s.world.meta.year
end

local function open(s)
    Navigation.show(s,"history")
    s.story_open,s.story_map=true,false
    local book=s.world.chronicle.book or {chapters={}}
    if s.story_notes_mode then
        s.story_lines={}
    else
        local selected=not s.story_raw and Editor.select(book) or nil
        s.story_lines=N.threads(book,selected)
    end
    if (s.story_run or s.story_book) and (s.story_notes_mode or s.story_raw) then Observations.append(s.world,s.story_lines,s.story_named and s.world.meta.seed or nil) end
    if s.story_notes_mode and not s.story_raw then s.story_lines=Editor.notes(s.story_lines) end
    s.story_line=math.min(s.story_line,math.max(1,#s.story_lines))
    local line=s.story_lines[s.story_line]
    s.story_page=math.min(s.story_page,line and #line.pages or 1)
    if s.android_probe then
        local mode=s.story_notes_mode and "observations" or s.story_raw and "archive" or "curated"
        print("EON STORY BOOK mode="..mode)
    end
end

-- Select the actual retained outcome, not the current/latest town or a
-- hypothetical chapter. Normally this is already in its curated thread.
function M.open_retained(s,id)
    if not s.story_book then return false end
    local book=s.world.chronicle.book
    local selected=Editor.select(book)
    local found
    for _,c in ipairs(book.chapters) do if c.id==id then found=c;break end end
    if not found then return false end
    selected[found]=true
    local lines=N.threads(book,selected)
    local function locate()
        for i,line in ipairs(lines) do
            for j,c in ipairs(line.pages) do if c.id==id then return i,j end end
        end
    end
    local i,j=locate()
    if not i then
        lines=N.threads(book,{[found]=true})
        i,j=locate()
    end
    if not i then return false end
    Navigation.show(s,"history")
    s.story_lines,s.story_line,s.story_page=lines,i,j
    s.story_open,s.story_notes_mode,s.story_map,s.story_reading=true,false,false,false
    s.story_destination=nil
    s.story_picture_probe=nil
    if s.android_probe then
        print(("EON LEGACY TURN UI PAGE id=%d year=%d region=%d kind=%s moved=%s cost=%s delivered=%s"):format(
            found.id,found.year,found.region,found.action,tostring(found.moved),tostring(found.cost),tostring(found.delivered)))
    end
    return true
end

-- Read a retained Book group only. No ordinary journal IDs, guessed links
-- or simulated time are consumed when a reader follows it.
local function current_page(s)
    local line=s.story_lines and s.story_lines[s.story_line]
    return line and line.pages[s.story_page]
end

local function next_related(s,c)
    if not s.story_book or not c or s.story_notes_mode or s.story_raw then return end
    local g=BookTurn.group_for(s.world,c.id)
    if not g or #g.related_ids==0 then return end
    local ids={g.primary_id}
    for _,id in ipairs(g.related_ids) do ids[#ids+1]=id end
    for i,id in ipairs(ids) do
        if id==c.id then
            local j=i%#ids+1
            for _,other in ipairs(s.world.chronicle.book.chapters) do
                if other.id==ids[j] then return other,j,#ids end
            end
        end
    end
end

-- Read today's settlement by historical identity. Occupancy of the same
-- region by someone else is not proof, and a donor is not a new colony.
function M.destination(world,c)
    if not (c and c.decision and type(c.other)=="string" and c.other_region~=c.region) then return end
    local founded=c.action=="resettle" and c.result=="moved" and c.arrival
        and c.arrival.id==c.other and c.arrival.region==c.other_region
    local hosted=c.action=="receive" and c.result=="moved" and c.moved and c.moved>0
    local gave_food=type(c.delivered)=="number" and c.delivered>0
    if not (founded or hosted or gave_food) then return end
    for _,town in ipairs(world.civilization.settlements) do
        if town.id==c.other and town.region_id==c.other_region and town.population>0 then
            return {id=town.id,region=town.region_id,year=world.meta.year,population=town.population,
                food=town.food,founding=founded and c.year or nil}
        end
    end
end

function M.action(s,action,save)
    if s.story_wait then
        local i=tonumber(action:match("^story_pick_(%d+)$"))
        if action=="story_skip" or i then
            s.story_reply=i and s.story_wait.actions[i].key or nil
            s.story_wait=nil
            s.season_accumulator=s.season_duration
        elseif action=="story_more" then
            s.story_first=s.story_first+3
            if s.story_first>#s.story_wait.actions then s.story_first=1 end
        end
        return true
    end
    if action=="story_notes" or action=="story_open" or action=="view_history" and s.story_map then
        if s.story_book and s.story_map and action~="story_notes" then
            local c=current_page(s)
            local id=s.story_destination or c and c.id
            if id and M.open_retained(s,id) then return true end
        end
        if not s.story_map then
            local notes=action=="story_notes"
            if s.story_notes_mode~=notes then s.story_line,s.story_page,s.story_reading=1,1,false end
            s.story_notes_mode=notes
        end
        open(s)
    elseif action:match("^story_related_%d+$") then
        local id=tonumber(action:match("(%d+)$"))
        local c=s.view=="history" and s.story_open and next_related(s,current_page(s))
        local reading=s.story_reading
        if c and c.id==id and M.open_retained(s,id) then s.story_reading=reading end
    elseif action=="story_enable" or action=="story_disable" then
        M.connect(s,action=="story_enable")
        if s.story_run then open(s) end
        local ok,reason=save(s)
        if not ok then print("EON STORY SAVE ERROR "..tostring(reason)) end
    elseif action=="story_list" then s.story_open,s.story_reading=false,false
    elseif action=="story_reading" then
        local line=s.story_lines and s.story_lines[s.story_line]
        if not (s.story_open and line and line.pages[s.story_page]) then return false end
        s.story_reading=not s.story_reading
    elseif action=="story_next" or action=="story_prev" then
        local line=s.story_lines[s.story_line]
        s.story_page=(s.story_page-1+(action=="story_next" and 1 or -1))%#line.pages+1
    elseif action=="story_branch" or action=="story_back" then
        s.story_line=(s.story_line-1+(action=="story_branch" and 1 or -1))%#s.story_lines+1
        s.story_page=1
    elseif action=="story_map" or action=="story_map_dest" then
        local c=s.story_lines[s.story_line].pages[s.story_page]
        local d=action=="story_map_dest" and M.destination(s.world,c)
        if action=="story_map_dest" and not d then return true end
        s.story_destination=d and c.id or nil
        s.selected_region=d and d.region or c.region or s.selected_region
        s.region_species_pinned=false
        s.story_map,s.story_open=true,false
        Navigation.show(s,"map")
    else
        if action:match("^view_") then s.story_open,s.story_map,s.story_reading,s.story_destination=false,false,false,nil end
        return false
    end
    s.story_picture_probe=nil
    return true
end

-- Lock the scenic bank to the region, not to the year, population, or
-- type of event. This scenery is an illustration, not historical river data.
function M.shore_frame(region,seed,width,height)
    local b=region.biome
    if b~="temperate_forest" and b~="boreal_forest" and b~="rainforest" then return end
    local right=(seed+region.id*17)%2==0
    local center=right and .715 or .285
    local scale=math.min(.72,width*.47/math.min(width,height*1.65))
    return {center=center,channel=right and .23 or .77,scale=scale,foundation=.30}
end

function M.chapter_shore(c,seed,width,height)
    if c.observation or c.terrain or c.reserve_scene then return end
    return M.shore_frame(c.land,seed,width,height)
end

-- Preserve the cached backdrop independently of the current Book composite.
local function active_picture(s,scope)
    return s.view=="history" and s.story_open and not s.story_reading and s.story_book
        and s.world==scope.world and s.world_index==scope.slot and current_page(s)==scope.page
end

local function matches(value,key,scope)
    return value and value.key==key and (not scope or value.scope and value.scope.world==scope.world
        and value.scope.slot==scope.slot and value.scope.page==scope.page)
end

function M.tick_art(s,now)
    local job=s.story_scenery_job
    if not job then return end
    if s.view~="history" or not s.story_open or job.scope and not active_picture(s,job.scope) then
        s.story_scenery_job=nil
        if job.scope and s.android_probe then
            print("EON BOOK ART CANCEL chapter="..tostring(job.scope.page.id))
        end
        return
    end
    local started=now()
    job.deadline=started+.004
    local ok,pixels=coroutine.resume(job.worker)
    if job.scope and s.android_probe then
        job.slices=(job.slices or 0)+1
        job.longest=math.max(job.longest or 0,(now()-started)*1000)
    end
    if not ok or coroutine.status(job.worker)=="dead" then
        s.story_scenery_job=nil
        local cache=job.scope and "story_composite" or "story_scenery"
        s[cache]={key=job.key,scope=job.scope,pixels=ok and pixels or false}
        if not ok then print("EON STORY ART FALLBACK "..tostring(pixels))
        elseif job.scope and s.android_probe then
            print(("EON BOOK ART COMPOSE chapter=%s region=%d slices=%d max_ms=%.2f"):format(
                tostring(job.scope.page.id),job.scope.page.land.id,job.slices,job.longest))
        end
        s.scene_dirty=true
    end
end

local function scenery_pixels(s,key,rasterize,scope)
    local cache=scope and "story_composite" or "story_scenery"
    local scenery=s[cache]
    if matches(scenery,key,scope) then return true,scenery.pixels end
    if not matches(s.story_scenery_job,key,scope) then
        local job={key=key,scope=scope}
        job.worker=coroutine.create(function()
            return rasterize(function() if socket.gettime()>=job.deadline then coroutine.yield() end end)
        end)
        s.story_scenery_job=job
    end
    return false
end

local function painting_panel(s,ui,x,y,w,h,label)
    ui.box(s,x,y,w,h,vmath.vector4(.034,.083,.086,1))
    ui.text(s,x,y,label or "ГОТОВИТСЯ ИЛЛЮСТРАЦИЯ",.47,ui.colors.muted)
end

function M.picture(s,ui,c,x,y,w,h)
    local r=c.land
    local seed=s.world.meta.seed
    local name=c.texture or "eon_story_site"
    local key=seed.."/"..c.id.."/"..r.id.."/"..c.year.."/"..r.biome.."/"..tostring(math.floor(w/h*128+.5))
    local present=c.after.population and c.after.population>0 and c.after.society
    local aquatic=r.biome=="ocean" or r.biome=="wetland"
    local subwater=ui.water_residents and OceanResidents.layout(c,seed)
    local residents=present and not aquatic and c.species
    local travel=residents and (c.action=="resettle" or c.action=="receive")
        and c.result=="moved" and c.moved and c.moved>0
        and type(c.other_region)=="number" and c.other_region~=c.region
    local width,height=c.raster_w or 768,c.raster_h or 320
    local shore=M.chapter_shore(c,seed,width,height)
    local texture=s.dynamic_textures[name]
    if not texture or texture.revision~=key then
        local color=Identity.planet(s.world).biome_colors[r.biome]
        local painted=shore and r.biome=="temperate_forest"
        local regular=not c.terrain and not c.observation and not c.reserve_scene and not c.portrait
        local ocean=r.biome=="ocean" and regular
        local steppe=r.biome=="grassland" and regular
        local ready,pixels=true,nil
        if painted then
            local Valley=require "scripts.temperate_illustration"
            local elevation,moisture,life=r.elevation or .4,r.moisture or r.climate_mean_moisture or .4,r.biomass or 0
            local site_key=table.concat({seed,r.id,r.biome,width,height,w/h,r.light or 9,elevation,moisture,life},"/")
            ready,pixels=scenery_pixels(s,site_key,function(checkpoint)
                return Valley.rasterize(seed,r.id,width,height,w/h,r.light or 9,elevation,moisture,life,
                    checkpoint,nil,false,false,r.biome,shore)
            end)
        elseif ocean then
            local Sea=require "scripts.story_seascape"
            local site_key=table.concat({seed,r.id,r.biome,width,height,w/h,r.light or 9,
                r.moisture or r.climate_mean_moisture or .5,r.pollution or 0,r.biomass or 0},"/")
            ready,pixels=scenery_pixels(s,site_key,function(checkpoint)
                return Sea.rasterize(r,seed,width,height,w/h,checkpoint)
            end)
        elseif steppe then
            local Steppe=require "scripts.story_steppe"
            local site_key=table.concat({seed,r.id,r.biome,width,height,w/h,r.light or 9,r.elevation or .4,
                r.moisture or r.climate_mean_moisture or .4,r.pollution or 0,r.biomass or 0},"/")
            ready,pixels=scenery_pixels(s,site_key,function(checkpoint)
                return Steppe.rasterize(r,seed,width,height,w/h,checkpoint)
            end)
        else
            s.story_scenery_job=nil
        end
        if not ready then
            painting_panel(s,ui,x,y,w,h)
            return
        end
        local worker_backdrop=type(pixels)=="string"
        local forest_ground=painted and worker_backdrop
        local steppe_ground=steppe and type(pixels)=="string"
        if not pixels then
            pixels=c.terrain and c.terrain(r,seed,width,height,w/h)
                or Map.landscape(r,color,seed,width,height,w/h,r.light,nil,nil,nil,r.moisture,shore)
            if not aquatic then
                local Flora=require "scripts.panorama_foreground"
                local ground=Flora.settings(r)
                if ground and not c.reserve_scene then pixels=Flora.compose(pixels,width,height,seed,r.id,ground,r.light,56) end
            end
        end
        local scope=s.story_book and s.story_open and not s.story_reading and current_page(s)==c
            and worker_backdrop and (present or subwater) and {world=s.world,slot=s.world_index,page=c} or nil
        local background=pixels
        local function finish(checkpoint)
            local finished=background
            -- The water section does not dim the quay or its submerged feet.
            if subwater then finished=OceanResidents.section(finished,width,height,subwater.phase,checkpoint) end
            if present then
                local density=math.min(7,3+math.floor(math.sqrt(c.after.population)*.40))
                local historical=not c.reserve_scene and c.after.population or nil
                local ocean_quay=not c.terrain and r.biome=="ocean"
                local sprite=Close.rasterize(seed,r,c.era or 0,density,r.light,true,historical,forest_ground,ocean_quay,
                    steppe_ground,checkpoint)
                finished=Town.in_landscape(finished,width,height,sprite,aquatic,r.pollution,Close.HERO_SIZE,
                    not aquatic and (shore and shore.foundation or c.reserve_scene and .19 or .24) or nil,nil,aquatic,true,
                    shore and shore.center-.50 or travel and .14 or nil,shore and shore.scale or c.reserve_scene and .77 or nil,
                    checkpoint)
            end
            if c.reserve_scene then
                local Flora=require "scripts.panorama_foreground"
                local ground=Flora.settings(r)
                if ground then finished=Flora.compose(finished,width,height,seed,r.id,ground,r.light,72) end
            end
            return finished
        end
        if scope then
            local composite_key=table.concat({"book",name,key,width,height,w/h},"/")
            ready,pixels=scenery_pixels(s,composite_key,finish,scope)
            if not ready or not pixels then
                painting_panel(s,ui,x,y,w,h,ready and "ИЛЛЮСТРАЦИЯ НЕДОСТУПНА" or nil)
                return
            end
        else
            pixels=finish()
        end
        local started=scope and s.android_probe and socket.gettime()
        if not ui.upload(s,name,width,height,pixels,key) then return end
        if started then
            print(("EON BOOK ART UPLOAD chapter=%s region=%d bytes=%d ms=%.2f"):format(
                tostring(c.id),r.id,#pixels,(socket.gettime()-started)*1000))
        end
        if painted and s.android_probe then
            print(string.format("EON STORY ART region=%s chapter=%s year=%s",r.id,c.id,c.year))
        elseif steppe_ground and s.android_probe then
            print(string.format("EON STORY STEPPE region=%s chapter=%s year=%s",r.id,c.id,c.year))
        end
    end
    gui.set_texture(ui.box(s,x,y,w,h,vmath.vector4(1,1,1,1)),name)
    local residents_featured
    if subwater then ui.water_residents(s,c,x,y,w,h,subwater) end
    if residents then
        residents_featured=ui.residents(s,c,x,y,w,h,travel,shore)
    end
    if travel and s.story_diagnose and s.picture_probe~=key then
        s.picture_probe=key
        print("EON STORY SCENE "..c.region.." -> "..c.other_region.." moved="..c.moved)
    end
    -- The page/action marker can precede this by several frames while the
    -- landscape coroutine paints. Signal only after the actual revision is
    -- bound, never from the loading placeholder or from the book text view.
    if s.android_probe and s.story_open and not s.story_reading and name=="eon_story_site"
        and s.story_picture_probe~=key then
        s.story_picture_probe=key
        print(("EON STORY SCENE READY chapter=%s year=%s region=%s texture=%s"):format(c.id,c.year,r.id,name))
    end
    return residents_featured==true
end

local function value(n)
    return (string.format("%.3f",n):gsub("%.",","))
end
-- Reuse the proportional Cyrillic font already shipped for the planet UI.
local function face(s,u,x,y,content,scale,color)
    local node=u.text(s,x,y,content,scale,color)
    gui.set_font(node,"planet")
    return node
end

local function chapter_copy(s,u,x,y,width,room,content,desired,lower,leading,color)
    local font=gui.get_font_resource("planet")
    local scale=desired
    local metrics,height
    -- Measure using the exact same font, wrapping and spacing as the node.
    while true do
        metrics=resource.get_text_metrics(font,content,{width=width/(scale*1.3),line_break=true,leading=leading})
        height=math.ceil(metrics.height*scale*1.3)
        if height<=room or scale<=lower then break end
        scale=math.max(lower,scale-.035)
    end
    local node=face(s,u,x,y,content,scale,color)
    gui.set_size(node,vmath.vector3(width/(scale*1.3),room/(scale*1.3),0))
    gui.set_pivot(node,gui.PIVOT_NW)
    gui.set_line_break(node,true)
    gui.set_leading(node,leading)
    return node,height
end

function M.read_page(s,line,c)
    local seed=s.story_named and s.world.meta.seed or nil
    return N.read(s.world.chronicle.book,c,s.story_diagnose,seed,not s.story_raw and line.pages,s.turn_clock)
end

function M.draw(s,g,u)
    local cx,y=g.width/2,g.height-76
    local w=math.min(g.width-2*g.margin,1160)
    local left=cx-w*.5
    local C=u.colors
    local text,button=u.text,u.button
    button(s,left+67,y,134,30,"К ХРОНИКЕ","story_list",false)
    if not s.story_run and not s.story_book then
        text(s,cx,y-78,"ИСТОРИИ ПЛАНЕТЫ",.88,C.accent)
        u.wrap(s,cx,y-122,560,"Поселения смогут искать обходные пути, помогать соседям и переселяться. Хроника сохранит их истории. Это изменит дальнейший ход мира.",.63,C.text)
        if not s.save_blocked then button(s,cx,150,224,40,"ВКЛЮЧИТЬ ИСТОРИИ","story_enable",true) end
        return
    end
    if not s.turn_clock then button(s,left+w-63,y,126,30,"ОТКЛЮЧИТЬ","story_disable",false) end
    local line=s.story_lines[s.story_line]
    if not line then
        text(s,cx,y-130,s.story_notes_mode and "Записей о природе пока нет."
            or "Хроника начнётся с первых поселений.",.64,C.text)
        text(s,cx,y-167,"Продолжить наблюдение можно на карте планеты.",.53,C.muted)
        return
    end
    local c=line.pages[s.story_page]
    local name_seed=s.story_named and s.world.meta.seed or nil
    local title,body,ending=M.read_page(s,line,c)
    local reading=s.story_reading==true
    -- Extra width belongs to the scene, without squeezing ordinary prose.
    local text_w=reading and math.min(w,746) or math.max(322,w*.326)
    local art_w=w-text_w-14
    local ix=left+art_w*.5
    local tx=reading and cx or left+w-text_w*.5
    local top,foot=y-23,65
    local cy,body_h=(top+foot)*.5,top-foot
    local gold=vmath.vector4(.78,.57,.27,1)
    local gold_dim=vmath.vector4(.43,.34,.20,1)
    local blue=vmath.vector4(.16,.33,.41,1)
    local deep=vmath.vector4(.032,.077,.099,1)
    local panel=vmath.vector4(.050,.101,.135,1)
    local paper=vmath.vector4(.91,.935,.91,1)

    u.box(s,cx,y,338,28,deep)
    if #s.story_lines>1 then
        button(s,cx-186,y,40,30,"<","story_back",false)
        button(s,cx+186,y,40,30,">","story_branch",false)
    end
    local place=(line.label or (line.species and "ВИД" or "ПОСЕЛЕНИЕ"))
        ..(c.region and "  ·  СЕКТОР "..c.region or "  ·  ПЛАНЕТА")
        .."  ·  "..s.story_line.." / "..#s.story_lines
    face(s,u,cx,y,place,.56,C.accent)
    local related,link,total=next_related(s,c)
    if related then
        local label=total==2 and ("К ЭТОЙ ГЛАВЕ  ·  "..related.year)
            or ("СВЯЗАНО  %d/%d  ·  %d"):format(link,total,related.year)
        local span=math.min(210,w*.5-218)
        button(s,left+w-span*.5,y,span,30,label,"story_related_"..related.id,false)
    end

    if not reading then
        u.box(s,ix,cy,art_w+2,body_h+2,gold_dim)
        u.box(s,ix,cy,art_w,body_h,deep)
        local packed=c.land and c.land.biome=="temperate_forest" and not c.observation and not c.portrait
            and not c.terrain and not c.reserve_scene
        local before,after=c.before,c.after
        local change
        if c.delivered then change="Запас пищи   "..value(before.food).." → "..value(after.food)
        elseif before.population and after.population then change="Население   "..math.ceil(before.population).." → "..math.ceil(after.population)
        elseif after.population then change="Население   "..math.ceil(after.population)
        elseif after.source and before.source then change="Популяция   "..value(before.source).." → "..value(after.source) end
        local caption=(c.species or c.portrait or change) and (packed and 41 or 46) or 0
        local featured
        local art_y,art_h=(top+foot+caption)*.5,body_h-caption
        if c.portrait and c.land then
            local w,h=art_w-5,art_h-4
            if c.land.biome~="ocean" then M.picture(s,u,c,ix,art_y,w,h) end
            u.field(s,c.portrait,c.land,ix,art_y,w,h)
            if s.story_diagnose and s.field_probe~=c.id then
                s.field_probe=c.id
                print("EON STORY FIELD "..c.portrait.id.." habitat="..c.land.biome.." region="..c.land.id)
            end
        elseif c.portrait then
            u.portrait(s,c.portrait,ix,cy+18,238,true,s.world.planet.map.regions[c.region])
        elseif c.observation then
            text(s,ix,top-39,"БЫЛО",.58,C.accent)
            u.wrap(s,ix,top-55,art_w*.84,c.was,.60,C.text)
            text(s,ix,cy-5,"СТАЛО",.58,C.accent)
            u.wrap(s,ix,cy-23,art_w*.84,c.now,.60,C.text)
        else
            local art_y,art_h=(top+foot+caption)*.5,body_h-caption
            featured=M.picture(s,u,c,ix,art_y,art_w-5,art_h-4)
            if s.turn_clock and c.decision and c.moved then
                local lx=left+127
                u.box(s,lx,top-16,236,22,vmath.vector4(.025,.062,.088,.88))
                text(s,lx,top-16,"ИЛЛЮСТРАЦИЯ  ·  СЕКТОР "..c.region,.46,C.text)
            end
        end
        if caption>0 then
            u.box(s,ix,foot+caption*.5,art_w-3,caption-2,deep)
            u.box(s,ix,foot+caption,art_w-3,1,gold_dim)
        end
        local caption_left=left+16
        if c.species then
            if featured then
                chapter_copy(s,u,caption_left,foot+caption-6,art_w-34,20,ResidentLayout.caption(c,name_seed),.56,.43,1,C.text)
            else
                u.portrait(s,c.species,left+35,foot+caption*.50,packed and 35 or 45,true,c.land)
                chapter_copy(s,u,caption_left+49,foot+caption-6,art_w-81,20,ResidentLayout.caption(c,name_seed),.56,.43,1,C.text)
            end
            if s.android_probe and packed then
                local mode=featured and "in_scene" or "portrait"
                local key=tostring(c.id)..":"..mode
                if s.story_caption_probe~=key then
                    s.story_caption_probe=key
                    print("EON STORY CAPTION chapter="..c.id.." mode="..mode)
                end
            end
        end
        if c.portrait and c.land then
            local biome=E.Biomes[c.land.biome]
            u.wrap(s,ix,foot+38,art_w-36,name_seed and SpeciesNames.display(name_seed,c.portrait) or c.portrait.name,.56,C.text)
            text(s,ix,foot+14,(biome and biome.name or "").."  ·  Где вид встречается сейчас  ·  Регион "..c.land.id,.46,C.accent)
        end
        if change then
            local metric=face(s,u,caption_left+(c.species and not featured and 49 or 0),foot+10,change,.47,C.accent)
            gui.set_pivot(metric,gui.PIVOT_W)
        end
    end

    u.box(s,tx,cy,text_w+2,body_h+2,blue)
    u.box(s,tx,cy,text_w,body_h,panel)
    u.box(s,tx,top,text_w,1,gold_dim)
    local measure=reading and math.min(text_w-72,604) or text_w-38
    local copy_left=tx-measure*.5
    local time=face(s,u,copy_left,top-23,"ГОД "..c.year,.55,C.selected)
    gui.set_pivot(time,gui.PIVOT_W)
    local label=s.story_notes_mode and "ЗАПИСЬ" or "ГЛАВА"
    local index=face(s,u,copy_left+measure,top-23,("%s %d / %d"):format(label,s.story_page,#line.pages),.49,C.accent)
    gui.set_pivot(index,gui.PIVOT_E)
    local _,headline=chapter_copy(s,u,copy_left,top-41,measure,65,title,
        reading and 1.22 or 1.02,.68,1,paper)
    local rule_y=top-53-headline
    u.box(s,copy_left+21,rule_y,42,2,gold)
    u.box(s,copy_left+42+(measure-42)*.5,rule_y,measure-42,1,C.border)

    local facts=N.card(c)
    local details_y=foot+(c.decision and 20 or 0)
    local floor=details_y+12
    if facts~="" then
        local fact_node,facts_h=chapter_copy(s,u,copy_left,details_y+48,measure,43,facts,.51,.43,1.08,C.accent)
        local divider=details_y+18+facts_h
        gui.set_position(fact_node,vmath.vector3(copy_left,divider-6,0))
        u.box(s,tx,divider,measure,1,C.border)
        floor=divider+9
    end
    if c.decision then
        local mark=face(s,u,copy_left,foot+13,c.decision=="observe" and (s.turn_clock and "Решение общины" or "Без вмешательства") or "Вариант выбрал Создатель",.50,C.selected)
        gui.set_pivot(mark,gui.PIVOT_W)
    end
    local prose=ending and (body.."\n\n"..ending) or body
    local room=math.max(24,rule_y-14-floor)
    local _,used=chapter_copy(s,u,copy_left,rule_y-14,measure,room,prose,
        reading and .85 or .75,reading and .57 or .50,reading and 1.22 or 1.17,paper)
    if s.android_probe and used>room then
        print("EON STORY COPY OVERFLOW chapter="..c.id.." reading="..tostring(reading).." "..used.."/"..room)
    end

    local rail=39
    button(s,left+76,rail,152,34,c.region and "НА КАРТЕ · "..c.region or "КАРТА","story_map",false)
    local destination=s.turn_clock and M.destination(s.world,c)
    if destination then
        local edge=left+161
        local span=math.min(188,cx-174-edge)
        button(s,edge+span*.5,rail,span,34,(destination.founding and "К ПОСЁЛКУ · " or "К СОСЕДЯМ · ")..
            destination.region,"story_map_dest",true)
    end
    button(s,left+w-66,rail,132,34,reading and "К СЦЕНЕ" or "ЧИТАТЬ","story_reading",true)
    if #line.pages>1 then
        button(s,cx-111,rail,110,34,"<  НАЗАД","story_prev",false)
        face(s,u,cx,rail,tostring(s.story_page).." / "..#line.pages,.59,C.accent)
        button(s,cx+111,rail,110,34,"ДАЛЬШЕ  >","story_next",false)
    end
end

local function option(a)
    if a.count then
        return (a.kind=="receive" and "Перейти в сектор " or "Основать поселение в секторе ")..a.region..
            "   ·   "..a.count.." жителей   ·   "..value(a.cost).." материалов"
    elseif a.kind=="negotiate" then return "Открыть проход в сектор "..a.region.." за 0,2 материала" end
    return "Пища из сектора "..a.region..(a.via and " через "..a.via or "").."   ·   +"..value(a.benefit)..
        (a.payment and " за 0,1 материала" or "")
end
function M.offer(s,g,u)
    local o,cx=s.story_wait,g.width/2
    u.box(s,cx,265,730,393,u.colors.panel)
    u.box(s,cx,461,730,2,u.colors.accent)
    u.text(s,cx,430,"ГОД "..o.year.."  ·  СЕКТОР "..o.fact.region,.65,u.colors.accent)
    u.text(s,cx,387,"Еды не хватает. Как поступить?",.83,u.colors.text)
    for i=s.story_first,math.min(s.story_first+2,#o.actions) do
        u.button(s,cx,325-(i-s.story_first)*54,680,43,option(o.actions[i]),"story_pick_"..i,false)
    end
    if #o.actions>3 then u.button(s,cx,162,210,35,"ЕЩЁ ВАРИАНТЫ","story_more",false) end
    u.button(s,cx,102,340,43,"НЕ ВМЕШИВАТЬСЯ  ·  "..math.ceil(s.story_seconds).." с","story_skip",true)
end
return M
