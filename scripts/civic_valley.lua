-- One bounded illustrative foreground. No stored panorama, no external
-- assets, and no reconstruction of a river or an exact mountain profile.
local M={WIDTH=768,HEIGHT=256,NAME="eon_civic_valley"}
local Valley=require "scripts.temperate_illustration"
local Map=require "scripts.planet_map"
local function valid(n) return type(n)=="number" and n>=0 and n<=1 end
local function band(n,x) return math.floor(n*x+.5)/x end
function M.profile(world,r,aspect,sun_side,sun)
    local map=world.planet.map
    local climate=world.planet.climate
    if r.biome~="temperate_forest" or map.regions[r.id]~=r
        or not valid(r.elevation) or not valid(r.moisture)
        or not valid(r.biomass) or r.biomass<.30 or not climate or not valid(climate.insolation)
        or type(aspect)~="number" or aspect<2 or aspect>4.5 then return end
    local _,impact=Map.landscape_impact(r)
    if impact~=0 then return end
    local high,low,dir=r.elevation,r.elevation,nil
    for _,id in ipairs(r.neighbors or {})do
        local n=map.regions[id]
        if n and n.id==id and valid(n.elevation) and n.biome~="ocean" then
            high=math.max(high,n.elevation)
            if n.elevation<low then
                local dx=(n.x-r.x)%map.width
                if n.y==r.y and (dx==1 or dx==map.width-1) then dir=dx==1 and 1 or -1
                elseif n.x==r.x and math.abs(n.y-r.y)==1 then dir=n.y>r.y and 1 or -1
                else return end
                low=n.elevation
            end
        end
    end
    local p={seed=world.meta.seed,id=r.id,biome=r.biome,
        aspect=band(aspect,32),elevation=band(r.elevation,16),
        moisture=band(r.moisture,16),biomass=band(r.biomass,16),
        light=math.floor(climate.insolation*12+.5),
        sun_side=sun_side,sun=sun,rise=band(high-r.elevation,32),
        channel=.5+(dir or sun_side)*.34}
    p.key=table.concat({"v1",p.seed,p.id,p.biome,p.aspect,p.elevation,p.moisture,
        p.biomass,p.light,p.sun_side,p.sun,p.rise,p.channel},":")
    return p
end
function M.paint(p,checkpoint)
    return Valley.rasterize(p.seed,p.id,M.WIDTH,M.HEIGHT,p.aspect,p.light,p.elevation,
        p.moisture,p.biomass,checkpoint,nil,false,false,p.biome,
        {center=.5,channel=p.channel,civic_foreground=true,sun_side=p.sun_side,sun=p.sun,local_rise=p.rise})
end
function M.prepare(self,p,upload)
    if not p or not upload then return false end
    self.civic_valley_target={world=self.world,slot=self.world_index,profile=p}
    local cache=self.civic_valley_cache
    if not cache or cache.key~=p.key then return false end
    if not cache.pixels then return false end
    return upload(self,M.NAME,M.WIDTH,M.HEIGHT,cache.pixels,p.key)
end
function M.tick(self,now)
    local target=self.civic_valley_target
    local actual=target and self.world and self.world.planet.map.regions[target.profile.id]
    if self.view~="settlement" or not target or not actual or actual.biome~=target.profile.biome
        or target.world~=self.world
        or target.slot~=self.world_index or target.profile.id~=self.settlement_region then
        self.civic_valley_target,self.civic_valley_job=nil,nil
        return
    end
    local p=target.profile
    local cache=self.civic_valley_cache
    if cache and cache.key==p.key then self.civic_valley_job=nil;return end
    local job=self.civic_valley_job
    if not job or job.key~=p.key or job.world~=target.world then
        job={key=p.key,world=target.world}
        job.worker=coroutine.create(function()
            return M.paint(p,function()if now()>=job.deadline then coroutine.yield()end end)
        end)
        self.civic_valley_job=job
    end
    job.deadline=now()+.003
    local ok,pixels=coroutine.resume(job.worker)
    if ok and coroutine.status(job.worker)~="dead" then return end
    self.civic_valley_job=nil
    if not ok then print("EON CIVIC VALLEY ERROR "..tostring(pixels));pixels=false end
    self.civic_valley_cache={key=p.key,pixels=type(pixels)=="string" and #pixels==M.WIDTH*M.HEIGHT*4 and pixels or false}
    self.scene_dirty=true
end
function M.clear(self)
    self.civic_valley_target,self.civic_valley_job=nil,nil
end
return M
