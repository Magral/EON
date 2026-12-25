-- Fit cannot enlarge an atlas source even on high DPI or distort its pose.
local Fauna=require "hybrid.story_fauna"
local function u32(bytes,i)
    local a,b,c,d=bytes:byte(i,i+3)
    return ((a*256+b)*256+c)*256+d
end
local cases={
    {id="grazer",role="herbivore",traits={mobility=.5}},
    {id="filter_feeder",role="herbivore",traits={mobility=.5}},
    {id="cyanobacteria",role="producer",traits={mobility=.5}},
    {id="spore_fern",role="producer",traits={mobility=.5}},
    {id="burrower",role="omnivore",traits={mobility=.5}},
}
for _,species in ipairs(cases) do
    for seed=1,3 do
        local file,ratio=Fauna.shape(species,seed)
        assert(file and ratio>0)
        local handle=assert(io.open("hybrid/story_fauna/"..file..".png","rb"))
        local bytes=handle:read(24)
        handle:close()
        assert(bytes:sub(13,16)=="IHDR")
        local atlas_w,atlas_h=u32(bytes,17),u32(bytes,21)
        for _,scale in ipairs({1,1.5,2,2.4}) do
            for _,frame in ipairs({{248,192},{320,209}}) do
                local w,h=Fauna.dossier_box(species,seed,frame[1],frame[2],scale)
                assert(w>0 and h>0 and w<=frame[1]+1e-8 and h<=frame[2]+1e-8)
                assert(w*scale<=atlas_w+1e-8 and h*scale<=atlas_h+1e-8)
                assert(math.abs(w/h-ratio)<1e-8)
            end
        end
    end
end
local w,h=Fauna.dossier_box({id="unrecorded"},17,290,209,2)
assert(w==0 and h==0)
print("EON SPECIES DOSSIER: artwork fit preserves shape, frame, and native source limits")
