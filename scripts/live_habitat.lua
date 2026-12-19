-- On the live map, never build a valley inside a redraw. Keep one
-- resumable raster, plus the latest request (no queue of old seasons).
-- All arguments to paint are captured scalars; a season can change mid-job.
local M={}
local function same_site(a,b)
    return a and b and a.world==b.world and a.slot==b.slot and a.id==b.id and a.biome==b.biome
end

function M.request(self,region,key,cache_key,paint,show)
    self.live_habitat={world=self.world,slot=self.world_index,id=region.id,
        biome=region.biome,key=key,cache_key=cache_key,paint=paint,show=show}
end

-- A seasonal cache hit must not discard an almost-finished variant.
-- Otherwise successive short seasons can starve the same miss forever.
function M.cached(self,region,key)
    if self.live_habitat_job then
        self.live_habitat={world=self.world,slot=self.world_index,id=region.id,
            biome=region.biome,key=key}
    end
end

function M.tick(self,now)
    local target=self.live_habitat
    local actual=target and self.world.planet.map.regions[target.id]
    if not target or self.view~="map" or self.paused or self.world~=target.world
        or self.world_index~=target.slot or self.selected_region~=target.id
        or not actual or actual.biome~=target.biome then
        self.live_habitat_job,self.live_habitat=nil,nil
        return
    end
    local job=self.live_habitat_job
    if not target.paint and (not same_site(job,target) or job.key==target.key) then
        self.live_habitat_job,self.live_habitat=nil,nil
        return
    end
    if not same_site(job,target) then
        -- Do not retain node references across clear_scene.
        local paint=target.paint
        job={world=target.world,slot=target.slot,id=target.id,biome=target.biome,
            key=target.key,cache_key=target.cache_key}
        job.worker=coroutine.create(function()
            return paint(function()
                if now()>=job.deadline then coroutine.yield() end
            end)
        end)
        self.live_habitat_job=job
    end
    job.deadline=now()+.003
    local ok,raw,pixels=coroutine.resume(job.worker)
    if ok and coroutine.status(job.worker)~="dead" then return end
    self.live_habitat_job=nil
    if not ok then
        print("EON LIVE HABITAT ERROR: "..tostring(raw))
        if job.key==target.key then self.live_habitat=nil end
        return
    end
    -- A finished seasonal variant may be reused later, but can never
    -- replace another revision, including a redraw that changed only light.
    self.pixel_cache:put(job.cache_key,raw,#raw)
    if not target.paint then self.live_habitat=nil end
    if target.show and target.key==job.key then
        self.live_habitat=nil
        target.show(pixels)
    end
end
return M
