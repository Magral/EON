local EON = require "scripts.eon"
local DarkMats = require "scripts.kalduzh_dark_mats"
local FoodView = require "scripts.kalduzh_food_view"
local KalduzhHomeworld = require "scripts.kalduzh_homeworld_timeline"
local KalduzhScenario = require "scripts.kalduzh_homeworld_scenario"
local KalduzhSupply = require "scripts.kalduzh_settlement_supply"
local ChronicleStart = require "scripts.chronicle_start"
local FirstSociety = require "scripts.first_society_preview"
local NormalTurns = require "scripts.civilization_turn_situations"
local Turn = require "scripts.civilization_turn"
local SettlementNeeds = require "scripts.settlement_needs"
local LocalNornik = require "scripts.local_nornik_cohort"

local Projects=require "scripts.strategic_projects"
local M = {}
local SLOTS = { "eon_world", "eon_world_2", "eon_world_3" }

local function selection_path()
    if sys.get_save_file then return sys.get_save_file("eon", "active_world") end
    return "active_world"
end

function M.parse_seed(value)
    if type(value) == "string" and not value:match("^%d+$") then
        return nil, "invalid_seed"
    end
    local seed = tonumber(value)
    if not seed or seed ~= math.floor(seed) or seed < 1 or seed > 2147483645 then
        return nil, "invalid_seed"
    end
    return seed
end

-- Read-only local seed source, separate from a world's simulation RNG and
-- storage. Avoid both the active world and the last suggestion on a reopen.
local function slot_seed_rng(index,time,previous_seed)
    return EON.RNG.new(time+index*7919+(previous_seed or 0))
end

function M.suggest_seed(index,time,active_seed,previous_suggestion)
    if not SLOTS[index] then return end
    local rng=slot_seed_rng(index,time,active_seed)
    local seed
    repeat seed=rng:next_int()
    until M.parse_seed(seed) and seed~=active_seed and seed~=previous_suggestion
    return seed
end

function M.active()
    local ok, data = pcall(function() return sys.load(selection_path()) end)
    local index = ok and type(data) == "table" and data.index
    return SLOTS[index] and index or 1
end

-- Shared by explicit fresh ordinary starts. Never call this on a loaded,
-- authored or partly simulated planet. Preparing a preview does not enable it.
local function initialize_standard(world,fresh_observations)
    local ok,why=NormalTurns.enable(world,true)
    if not ok then return nil,why end
    world.civilization.founding_families_version=1 -- opt in only at standard creation; never migrate archived inhabitants
    world.civilization.figure_mortality_carry_version=1 -- fresh normal worlds only; saved historical households keep their own rules
    world.civilization.figure_birth_sampling_version=1 -- fresh standard local samples only
    world.civilization.figure_capacity_sampling_version=1 -- fresh standard local samples only
    world.civilization.colony_houses_version=1 -- fresh normal worlds only; no migration or backfill
    if not Projects.enable(world) then return nil,"strategic_projects_fresh_required" end
    if fresh_observations==true then
        local marked,reason=Turn.enable_observations(world)
        if not marked then return nil,reason end
        if not SettlementNeeds.enable(world) then return nil,"settlement_needs_fresh_required" end
        -- Missing optional evidence must not prevent a valid world from opening.
        LocalNornik.arm(world)
    end
    return world
end

function M.new_standard(seed,normal_turns,fresh_observations)
    if fresh_observations==true and normal_turns~=true then return nil,"normal_situation_standard_required" end
    local world=EON.WorldGen.generate(seed)
    if normal_turns==true then return initialize_standard(world,fresh_observations) end
    return world
end

local function first_launch(index)
    if index~=1 then return false end
    local ok,path=pcall(selection_path)
    if not ok or type(path)~="string" or not io or not io.open then return false end
    local file,_,code=io.open(path,"rb")
    if file then file:close(); return false end
    if code~=2 then return false end -- only a genuinely absent active selection
    local read,selection=pcall(sys.load,path)
    if not read or selection~=nil and (type(selection)~="table" or next(selection)~=nil) then return false end
    local every_empty=true
    for i=2,#SLOTS do
        if EON.Save.can_write_new(SLOTS[i])~=true then every_empty=false; break end
    end
    return every_empty
end

-- Existing missing-slot boot remains possible without the new policy when
-- another saved world/selection exists. Never return an unsaved marked world.
function M.new_bootstrap(seed,normal_turns,index,load_reason)
    if not SLOTS[index] then return nil,false,"invalid_world_slot" end
    if normal_turns~=true or load_reason~="save_not_found" then
        local world,reason=M.new_standard(seed,normal_turns)
        return world,false,reason
    end
    local empty,why=EON.Save.can_write_new(SLOTS[index])
    if not empty then return nil,false,why end
    local world,reason=M.new_standard(seed,true,first_launch(index))
    if not world then return nil,false,reason end
    local committed,write_reason=EON.Save.write_new(world,SLOTS[index])
    if not committed then return nil,false,write_reason end
    return committed,true
end

function M.load(index)
    if not SLOTS[index] then return nil, "invalid_world_slot" end
    return EON.Save.load(SLOTS[index])
end

function M.save(index, world)
    if not SLOTS[index] then return false, "invalid_world_slot" end
    return EON.Save.save(world, SLOTS[index])
end

local function origin_summary(world)
    local origin=world.planet.kalduzh_origin
    if type(origin)~="table" or origin.version~=1 or
       (origin.kind~="tidal" and origin.kind~="subglacial") then return nil end
    return {kind=origin.kind,site=origin.site,shelter=origin.shelter}
end

-- Only a title and date already present in this world's Chronicle.
-- A preview never writes chapter data or borrows the active world's log.
local function archive_chapter(world)
    local newest
    for _,record in ipairs((world.chronicle or {}).entries or {}) do
        if type(record)=="table" and type(record.id)=="number" and record.id>0
            and type(record.year)=="number" and record.year>=0 and record.year<=world.meta.year
            and type(record.title)=="string" and record.title~="" and
            (not newest or record.year>newest.year or record.year==newest.year and record.id>newest.id) then
            newest=record
        end
    end
    return newest and {year=newest.year,title=newest.title,id=newest.id} or nil
end

local function archive_entry(world, reason, active, preparing)
    local preview
    if world then
        local population = 0
        for _, species in ipairs(world.planet.biosphere.species or {}) do
            if not species.extinct then
                for _, amount in ipairs(species.populations or {}) do
                    population = population + math.max(0, amount or 0)
                end
            end
        end
        local regions = world.planet.map.regions
        local ocean = 0
        for _, region in ipairs(regions) do
            if region.biome == "ocean" then ocean = ocean + 1 end
        end
        local outcome = world.planetary.outcome
        preview = {
            regions = regions,
            profile = world.planet.profile,
            portrait_source = "world_current_map",
            portrait_year = world.meta.year,
            ocean_share = #regions > 0 and ocean / #regions or nil,
            living_species = world.planet.biosphere.living_species or 0,
            population = population,
            living_societies = world.civilization.living_societies or 0,
            chapter = archive_chapter(world),
            outcome = outcome and outcome.kind or nil,
            outcome_year = outcome and outcome.year or nil,
            stopped = outcome ~= nil and not world.planetary.observing,
            kalduzh_origin = origin_summary(world),
            chronicle_start = ChronicleStart.is_episode(world) or nil,
            -- Never relabel a mature world's current stock as its initial model.
            kalduzh_initial_food = preparing and FoodView.read(world.planet) or nil
        }
    end
    return {
        seed = world and world.meta.seed,
        year = world and world.meta.year,
        active = active,
        failed = reason ~= nil and reason ~= "save_not_found",
        preview = preview
    }
end

function M.list(active, current, save_blocked, previews)
    local entries = {}
    for index = 1, #SLOTS do
        if index == active then
            -- The active world keeps changing; never reuse an old preview.
            if previews then previews[index] = nil end
            entries[index] = archive_entry(current, save_blocked and "save_blocked" or nil, true)
        else
            local entry = previews and previews[index]
            if not entry then
                local world, reason = M.load(index)
                entry = archive_entry(world, reason, false)
                -- Failed, empty and recovered slots are checked again next time.
                if previews and world and not reason and not world.meta.recovered_from_backup then
                    previews[index] = entry
                end
            end
            entries[index] = entry
        end
    end
    return entries
end

-- The preview owns a single fresh generated world. Neither the checker nor
-- the UI receives a reference to it. Commit writes an inactive slot only;
-- normal archive navigation can open it later without losing the live world.
local prepared = setmetatable({}, { __mode = "k" })

local function copy(value)
    if type(value) ~= "table" then return value end
    local result={}
    for k,v in pairs(value) do result[k]=copy(v) end
    return result
end

local function prepare_world(value, check, origin_kind, shaorn)
    prepared = setmetatable({}, { __mode = "k" })
    local seed, reason = M.parse_seed(value)
    if not seed then return nil, reason end
    if origin_kind and origin_kind~="tidal" and origin_kind~="subglacial" then
        return nil,"new_world_origin_invalid"
    end
    if not shaorn and not origin_kind and type(check) ~= "function" then return nil, "new_world_check_required" end
    local world = EON.WorldGen.generate(seed)
    local map=not shaorn and copy(world.planet.map)
    if shaorn then
        local enabled,why=EON.ShaornWater.enable(world)
        if not enabled then return nil,"shaorn_"..why end
    elseif origin_kind then
        local ok, result=pcall(KalduzhHomeworld.inspect_map,seed,map)
        if not ok then return nil,"new_world_check_failed" end
        local route=result[origin_kind]
        if not route then return nil,"new_world_not_eligible" end
        world.planet.kalduzh_origin={version=1,model="k2:experimental-timeline-v1",kind=origin_kind,site=route.site,
            shelter=route.shelter,witness=route.witness}
        if origin_kind=="tidal" then
            local seeded,reason=EON.Biosphere.seed_kalduzh_precursor(world)
            if not seeded then return nil,reason end
        else
            local seeded,reason=DarkMats.seed(world,route.dark_source)
            if not seeded then return nil,reason end
            if route.dispersal_candidate and not DarkMats.seed_destination(world,route.dispersal_candidate) then
                return nil,"dark_mats_target_unavailable"
            end
            if route.dispersal_candidate then
                DarkMats.enable_dispersal(world,KalduzhScenario.profile(seed))
            end
        end
        -- Use the same authored temperature/water parameters as preflight;
        -- the paid survey later samples live seasons, not the preflight route.
        local tidal_profile=origin_kind=="tidal" and KalduzhScenario.profile(seed) or nil
        KalduzhSupply.enable(world,tidal_profile) -- qualified fresh origins only; no upgrade on load
    else
        local ok, eligible=pcall(check,seed,map)
        if not ok then return nil,"new_world_check_failed" end
        if eligible~=true then return nil,"new_world_not_eligible" end
    end
    local ticket={}
    prepared[ticket]=world
    local entry=copy(archive_entry(world,nil,false,true))
    if shaorn then entry.preview.shaorn_origin=EON.ShaornWater.status(world) end
    return ticket, entry
end

function M.preview_new_world(value, check)
    return prepare_world(value,check)
end

function M.preview_kalduzh_world(value, kind)
    return prepare_world(value,nil,kind or "invalid")
end

function M.preview_shaorn_world(value)
    return prepare_world(value,nil,nil,true)
end

function M.create_from_preview(index,ticket,normal_turns)
    if not SLOTS[index] then return nil, "invalid_world_slot" end
    if M.active() == index then return nil, "new_world_slot_active" end
    local world=prepared[ticket]
    if not world then return nil, "new_world_preview_expired" end
    prepared[ticket]=nil -- single use, even on storage failure
    if normal_turns==true then
        if world.planet.kalduzh_origin or world.planet.shaorn_origin then return nil,"normal_situation_standard_required" end
        local marked,why=initialize_standard(world,true)
        if not marked then return nil,why end
    end
    return EON.Save.write_new(world,SLOTS[index])
end

-- Explicit Archive launch. The active world is not touched while generating,
-- viewing or cancelling; only a ready inactive empty slot can be committed.
function M.begin_chronicle_start()
    return ChronicleStart.begin()
end

function M.step_chronicle_start(ticket,budget)
    return ChronicleStart.step(ticket,budget,function(world)
        return copy(archive_entry(world,nil,false,true))
    end)
end

function M.cancel_chronicle_start(ticket)
    ChronicleStart.cancel(ticket)
end

function M.create_from_chronicle_start(index,ticket)
    if not SLOTS[index] then return nil,"invalid_world_slot" end
    if M.active()==index then return nil,"new_world_slot_active" end
    return ChronicleStart.commit(ticket,function(world)
        return EON.Save.write_new(world,SLOTS[index])
    end)
end

-- Only the Archive owns this candidate. The ticket gives no direct access to
-- its tables; a second forecast invalidates the first, even for the same seed.
local first_jobs=setmetatable({},{__mode="k"})
function M.begin_first_society(index,value,policy)
    if policy~="observe_new_evolution" then return nil,"first_society_policy_required" end
    local seed,reason=M.parse_seed(value)
    if not seed then return nil,reason end
    if not SLOTS[index] then return nil,"invalid_world_slot" end
    local active=M.active()
    if active==index then return nil,"new_world_slot_active" end
    local empty,why=EON.Save.can_write_new(SLOTS[index])
    if not empty then return nil,why end
    local w,problem=M.new_standard(seed,true)
    if not w then return nil,problem end
    local job,progress=FirstSociety.begin(w)
    if not job then return nil,progress end
    local ticket={}
    job.slot,job.owner=index,active
    first_jobs=setmetatable({[ticket]=job},{__mode="k"})
    return ticket,progress
end

function M.cancel_first_society(ticket)
    if ticket then first_jobs[ticket]=nil end
end

function M.step_first_society(ticket)
    local job=first_jobs[ticket]
    if not job then return nil,"first_society_expired" end
    local ok,progress,reason=pcall(FirstSociety.step,job)
    if not ok or not progress then
        first_jobs[ticket]=nil
        return nil,ok and reason or "first_society_step_failed"
    end
    if job.stop then progress.card=copy(archive_entry(job.world,nil,false)) end
    return progress
end

function M.create_from_first_society(index,ticket)
    local job=first_jobs[ticket]
    if not job then return nil,"first_society_expired" end
    if not job.stop then return nil,"first_society_incomplete" end
    first_jobs[ticket]=nil
    if index~=job.slot or M.active()~=job.owner then return nil,"first_society_slot_changed" end
    return EON.Save.write_new(job.world,SLOTS[index])
end

local function activate(index,active)
    if index==active then return true end
    local ok,saved=pcall(function() return sys.save(selection_path(),{index=index}) end)
    if not ok or not saved then return nil,"selection_save_failed" end
    return true
end

-- Explicit «Создать» in an empty standard Archive slot. Probe absence
-- without repairing or touching the target's old primary/backup.
local function create_fresh(index,options,seed)
    if not seed or options.normal_turns~=true or options.replace or options.expected_world
        or index==options.active or M.active()~=options.active then return nil,"world_target_changed" end
    local empty,why=EON.Save.can_write_new(SLOTS[index])
    if not empty then return nil,why end
    local world,reason=M.new_standard(seed,true,true)
    if not world then return nil,reason end
    if options.current and not M.save(options.active,options.current) then return nil,"current_save_failed" end
    local committed,write_reason=EON.Save.write_new(world,SLOTS[index])
    if not committed then return nil,write_reason end
    local picked,pick_reason=activate(index,options.active)
    if not picked then return nil,pick_reason end
    return committed
end

function M.open(index, options)
    if not SLOTS[index] then return nil, "invalid_world_slot" end
    local requested_seed
    if options.seed ~= nil then
        local seed_reason
        requested_seed, seed_reason = M.parse_seed(options.seed)
        if not requested_seed then return nil, seed_reason end
    end
    if options.fresh_standard==true then return create_fresh(index,options,requested_seed) end
    local world, reason = M.load(index)
    if options.expected_world then
        -- Strict opt-in after an Archive commit: do not create or replace a
        -- missing target, or leave the active world for somebody else's save.
        local expected=EON.Save.boundary_stamp(options.expected_world)
        if options.replace or not world or not expected or world.meta.recovered_from_backup
            or EON.Save.boundary_stamp(world)~=expected then return nil,"world_target_changed" end
    end
    if not world and reason ~= "save_not_found" and not options.replace then
        return nil, "world_read_failed"
    end
    if index ~= options.active and options.current then
        if not M.save(options.active, options.current) then return nil, "current_save_failed" end
    end
    if not world or options.replace then
        local previous_seed = world and tonumber(world.meta.seed) or 0
        local seed
        seed = requested_seed or slot_seed_rng(index,options.time,previous_seed):next_int()
        world,reason=M.new_standard(seed,options.normal_turns)
        if not world then return nil,reason end
        if not M.save(index, world) then return nil, "new_save_failed" end
    end
    local picked,pick_reason=activate(index,options.active)
    if not picked then return nil,pick_reason end
    return world
end

return M
