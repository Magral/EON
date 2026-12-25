-- Only the explanation, never a new command. Natural route/GUI covered by
-- the recorded integration run. These controlled boundaries include the
-- case where both amounts display alike after rounding but cargo falls short.
local hint=require("scripts.passage_project_view").retool_supply_hint
local c={family="workshop_retool",actor="a",region=12,expires=102}
local t={industry=.2,last_year=100}
local w={meta={year=100},chronicle={strategic_projects={certificates={s=c}}},
    civilization={technology_last_year=100,societies={{id="a",population=8,technology=t}}}}
local j={family="workshop_retool",available=false,actor="a",town="s",region=12,
    local_material_shortfall=.04888512,stamp="stamp"}
local q={kind="materials",work_possible=true,actor="a",town="s",region=12,destination=11,
    current_amount=j.local_material_shortfall,stamp="stamp"}
local row={flow="passage_sign",quote=q}
local function read() return hint(w,j,{row}) end
local function no(o,k,v)
    local old=o[k];o[k]=v;assert(read()==nil,k);o[k]=old
end
assert(read()=="Не хватает материалов. Можно договориться о поставке из региона 11.")
no(q,"stamp","old");no(q,"actor","b");no(q,"town","other");no(q,"region",14)
no(q,"destination",12);no(q,"consent","war");no(q,"work_possible",false)
no(q,"current_amount",0/0);no(q,"current_amount",math.huge);no(q,"current_amount",.04888511)
no(j,"unavailable","first_year_after_deadline");no(j,"available",true)
no(j,"local_material_shortfall",nil);no(j,"local_material_shortfall",0)
no(c,"used",true);no(c,"expires",101);no(t,"industry",.9991);no(t,"industry",nil)
row.flow="passage_act";q.command="use";q.available=true;q.amount=q.current_amount
assert(read()=="Не хватает материалов. Можно заказать их из региона 11.")
no(q,"amount",nil);no(q,"amount",.04888511);no(q,"available",false)
no(q,"plan",{year=101});no(q,"command","close")
assert(not hint(w,nil,{row}) and not hint(w,j,{}))
print("PASS: supply hint follows sole blocker, eligible same-town quote, raw cargo and two-year deadline.")
