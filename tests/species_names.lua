local E=require "scripts.eon"
local O=require "scripts.observatory"
local V=require "scripts.story_view"
local N=require "scripts.narrator"
local Names=require "scripts.species_names"
local View=require "scripts.chronicle_view"
local Residents=require "scripts.story_resident_layout"

-- An archived or newly catalogued organism may not have a known family.
-- Its ecological role should use the same plain language in both views.
assert(Names.role({id="unmapped_organism",role="producer"})=="Создаёт себе пищу")
assert(Names.role({id="unmapped_organism",role="detritivore"})==Names.diet_label("detritivore"))
assert(Names.role({id="cyanobacteria_s3",role="producer"})=="Сине-зелёные маты")
assert(Names.role({id="unmapped_organism",role="unknown"})=="Вид")
assert(Names.diet_label(nil)=="Питание не определено")

local function run(seed,goal)
    local world=E.WorldGen.generate(seed)
    local session={world=world,rng=E.RNG.for_biosphere(world),season_duration=.65,story_raw=true,story_named=true}
    V.connect(session,true)
    while world.meta.year<goal do
        if not V.advance(session) then V.action(session,"story_skip") end
    end
    return world,session
end

local function mark(t)
    local items={}
    if type(t)~="table" then return type(t)..":"..tostring(t) end
    for k,v in pairs(t) do items[#items+1]=mark(k).."="..mark(v) end
    table.sort(items)
    return "{"..table.concat(items,";").."}"
end

local real={{3874973,300,151,75,"filter_feeder_s13"},{1466206,194,1,75,"filter_feeder"},
            {210086374,250,61,25,"grazer"},{87867631,255,36,59,"spore_fern_s12"}}
local seen,examples,observations,checked={},{},0,0
for _,fixture in ipairs(real) do
    local seed,year,id,site,species_id=unpack(fixture)
    local w,s=run(seed,year)
    local active=Names.find(w,species_id)
    local rng=s.rng:get_state()
    assert(active and active.name)
    local snapshot=mark(active)..mark(w.chronicle.book)
    seen[seed]={}
    for _,species in ipairs(w.planet.biosphere.species) do
        local n=assert(Names.form(seed,species))
        assert(not n.label:find("%d") and not seen[seed][n.label],"numeric or repeated name: "..n.label)
        assert(n.label~=species.name and n.genitive~=n.dative)
        if species.parent_species_id then
            local parent=Names.form(seed,species.parent_species_id)
            assert(parent.genus==n.genus and parent.label~=n.label,
                "new species lost the name of its lineage or is identical to parent")
        end
        seen[seed][n.label]=true
        checked=checked+1
    end
    local label=Names.display(seed,active)
    assert(not examples[label])
    examples[label]=true
    -- Archived profiles may have a legacy display string and no current traits.
    assert(Names.display(seed,{id=species_id,name="устаревшая запись"})==label)
    assert(O.region_summary(w,site,species_id).species_name==label)
    assert(O.evolution_tree(w,species_id)[1].label==label)
    local record
    for _,chapter in ipairs(w.chronicle.book.chapters) do if chapter.id==id then record=chapter;break end end
    assert(record and record.species.id==species_id and record.region==site)
    assert(Names.display(seed,record.species)==label)
    assert(Residents.caption(record,seed):find(label,1,true))
    assert(Residents.caption(record,seed):find(Names.role(active),1,true))
    local named={}
    for i,word in ipairs(Names.forms(seed,active)) do named[i]=word end
    local plan=N.scene(w.chronicle.book,record,seed)
    assert(plan.fact.name_seed==seed)
    local title,body,ending=N.read(w.chronicle.book,record,nil,seed)
    assert(title~="" and body~="" and not (body..(ending or "")):find("экотип",1,true))
    if id==1 then assert(body:find(named[1]:sub(3),1,true)) end -- initial Cyrillic capital
    if w.planet.biosphere.speciation_log[1] then
        local bi=w.planet.biosphere.speciation_log[1]
        local detail=View.detail({source="speciation",species_id=bi.child_species_id,detail="старое → новое · причина"},w)
        assert(detail==Names.display(seed,bi.parent_species_id).." → "..Names.display(seed,bi.child_species_id).." · причина")
    end
    local v={name="Род Номам",species_id=species_id}
    assert(Names.society(w,v)==v.name)
    local dummy={name="Общество: "..active.name.." · преемник 12",species_id=species_id}
    assert(Names.society(w,dummy)=="Общество: "..label.." · преемник 12")
    local e={context=active.name..": наблюдение.",species_id=species_id}
    assert(Names.context(w,e)==label..": наблюдение.")
    if seed==210086374 then
        V.action(s,"story_open")
        for _,line in ipairs(s.story_lines) do
            if line.source=="diet" then
                for _,c in ipairs(line.pages) do
                    if c.id=="diet37" then
                        local swap=c.observation.diet_swap
                        assert(swap and swap.same_family and swap.from.id~=swap.to.id)
                        local from,to=Names.display(seed,swap.from.species),Names.display(seed,swap.to.species)
                        assert(from~=to and c.was:find(from,1,true) and not c.was:find(to,1,true)
                            and c.now:find(to,1,true) and not c.now:find(from,1,true))
                        local _,prose,extra=N.read(w.chronicle.book,c,nil,seed)
                        prose=prose..(extra or "")
                        assert(not prose:find("по-прежнему",1,true) and prose:find("сменила",1,true))
                        observations=observations+1
                    end
                end
            end
        end
    end
    assert(mark(active)..mark(w.chronicle.book)==snapshot and s.rng:get_state()==rng)
    print(("Таксон %d/%d/%d: %s (%s)"):format(seed,year,site,label,Names.role(active)))
end
assert(checked>80 and observations==1)
print("Species nomenclature: domain names stay deterministic, shared, distinct and read-only")
