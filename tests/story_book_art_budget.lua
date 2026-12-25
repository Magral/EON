local E=require "scripts.eon"
local Close=require "scripts.settlement_close_art"
local Town=require "scripts.settlement_art"
local Ocean=require "scripts.story_ocean_residents"
local w,h=192,80

-- Force a yield repeatedly, including across the section/sprite/blend
-- boundaries. The original synchronous callers pass no added argument.
local function check(seed,region,water)
    local world=E.WorldGen.generate(seed)
    local land=world.planet.map.regions[region]
    assert((land.biome=="ocean")==water)
    local rows={}
    for i=1,h do rows[i]=string.rep(string.char(i,i+20,i+40,255),w) end
    local base=table.concat(rows)
    local function paint(cp)
        local section=water and Ocean.section(base,w,h,.28,cp) or base
        local sprite=Close.rasterize(seed,land,2,6,10,true,60,false,water,not water,cp)
        return Town.in_landscape(section,w,h,sprite,water,.2,Close.HERO_SIZE,.24,nil,water,true,nil,nil,cp)
    end
    local expected=paint()
    local count,resumes=0,0
    local co=coroutine.create(function()
        return paint(function()
            count=count+1
            if count%5==0 then coroutine.yield() end
        end)
    end)
    local rgba
    repeat
        local ok,result=coroutine.resume(co)
        assert(ok,result)
        resumes=resumes+1; rgba=result
    until coroutine.status(co)=="dead"
    assert(resumes>2 and count==Close.HERO_SIZE+h+(water and h or 0))
    assert(#rgba==w*h*4 and rgba==expected)
end
check(16619,46,false)
check(1466206,76,true)
print("Book art: yields across exact land and water rows, synchronous and sliced RGBA match")
