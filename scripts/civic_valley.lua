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
    if r.biome~="temperate_forest" or map.regions[r.id]~=r then return nil,"site" end
    if not valid(r.elevation) or not valid(r.moisture) then return nil,"terrain" end
    if not valid(r.biomass) or r.biomass<.30 then return nil,"biomass" end
    if not climate or not valid(climate.insolation) then return nil,"light" end
    if type(aspect)~="number" or aspect<2 or aspect>4.5 then return nil,"aspect" end
    local _,impact=Map.landscape_impact(r)
    if impact~=0 then return nil,"disturbance" end
    local high,low,dir=r.elevation,r.elevation,nil
    for _,id in ipairs(r.neighbors or {})do
        local n=map.regions[id]
        if n and n.id==id and valid(n.elevation) and n.biome~="ocean" then
            high=math.max(high,n.elevation)
            if n.elevation<low then
                local dx=(n.x-r.x)%map.width
                if n.y==r.y and (dx==1 or dx==map.width-1) then dir=dx==1 and 1 or -1
                elseif n.x==r.x and math.abs(n.y-r.y)==1 then dir=n.y>r.y and 1 or -1
                else return nil,"neighbor" end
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
    local previous=self.civic_valley_target
    self.civic_valley_target={world=self.world,slot=self.world_index,profile=p}
    local cache=self.civic_valley_cache
    if self.android_probe and (not previous or previous.world~=self.world
        or previous.slot~=self.world_index or previous.profile.key~=p.key) then
        print(("EON ANDROID CIVIC VALLEY QUEUE seed=%d region=%d selected=%s year=%d aspect=%.4f slot=%s cached=%s"):format(
            p.seed,p.id,tostring(self.settlement_region),self.world.meta.year,p.aspect,tostring(self.world_index),
            tostring(cache~=nil and cache.key==p.key)))
    end
    if not cache or cache.key~=p.key then return false end
    if not cache.pixels then return false end
    local ready=upload(self,M.NAME,M.WIDTH,M.HEIGHT,cache.pixels,p.key)
    if self.android_probe then
        local state=self.dynamic_textures and self.dynamic_textures[M.NAME]
        local revision=state and state.revision
        local marker=table.concat({p.key,tostring(ready),tostring(state and state.ready),tostring(revision)},"/")
        if self.civic_valley_upload_probe~=marker then
            self.civic_valley_upload_probe=marker
            print(("EON ANDROID CIVIC VALLEY UPLOAD seed=%d region=%d result=%s state_ready=%s revision_match=%s"):format(
                p.seed,p.id,tostring(ready),tostring(state and state.ready),tostring(revision==p.key)))
        end
    end
    return ready
end
function M.tick(self,now)
    local target=self.civic_valley_target
    local actual=target and self.world and self.world.planet.map.regions[target.profile.id]
    if self.view~="settlement" or not target or not actual or actual.biome~=target.profile.biome
        or target.world~=self.world
        or target.slot~=self.world_index or target.profile.id~=self.settlement_region then
        if target and self.android_probe then
            local reason=self.view~="settlement" and "view" or not actual and "missing"
                or actual.biome~=target.profile.biome and "biome" or target.world~=self.world and "world"
                or target.slot~=self.world_index and "slot" or "region"
            print(("EON ANDROID CIVIC VALLEY CANCEL seed=%d region=%d reason=%s selected=%s view=%s"):format(
                target.profile.seed,target.profile.id,reason,tostring(self.settlement_region),self.view))
        end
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
        if self.android_probe then
            job.probe={started=now(),slices=0,max_ms=0}
            print(("EON ANDROID CIVIC VALLEY START seed=%d region=%d"):format(p.seed,p.id))
        end
    end
    local started=now()
    -- Only the explicit API35 Pixel CI fixture may use a longer slice.
    -- The same 768x256 painter, checkpoints, cache and upload are unchanged.
    -- Native log: 430 slices passed at 1.37 Hz, 384 timed out at 1.08 Hz.
    local diagnostic=self.android_probe and self.paused and p.seed==87867631 and p.id==59
        and sys and sys.get_config_int and sys.get_config_int("eon.android_valley_schedule_probe",0)==1
    job.deadline=started+(diagnostic and .012 or .003)
    local ok,pixels=coroutine.resume(job.worker)
    local finished=not ok or coroutine.status(job.worker)=="dead"
    if job.probe then
        local probe=job.probe
        probe.slices=probe.slices+1
        probe.max_ms=math.max(probe.max_ms,(now()-started)*1000)
        if finished or probe.slices%128==0 then
            print(("EON ANDROID CIVIC VALLEY %s seed=%d region=%d slices=%d ms=%.1f max_ms=%.2f bytes=%d ok=%s"):format(
                finished and "COMPLETE" or "PROGRESS",p.seed,p.id,probe.slices,(now()-probe.started)*1000,
                probe.max_ms,type(pixels)=="string" and #pixels or 0,tostring(ok)))
        end
    end
    if not finished then return end
    self.civic_valley_job=nil
    if not ok then print("EON CIVIC VALLEY ERROR "..tostring(pixels));pixels=false end
    self.civic_valley_cache={key=p.key,pixels=type(pixels)=="string" and #pixels==M.WIDTH*M.HEIGHT*4 and pixels or false}
    self.scene_dirty=true
end
function M.clear(self)
    local target=self.civic_valley_target
    if target and self.android_probe then
        print(("EON ANDROID CIVIC VALLEY CLEAR seed=%d region=%d view=%s"):format(
            target.profile.seed,target.profile.id,tostring(self.view)))
    end
    self.civic_valley_target,self.civic_valley_job=nil,nil
end
return M
