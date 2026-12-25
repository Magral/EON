local Reader=require "scripts.figures_reader"

-- A retained first record is still accessible when its founding or blood
-- relationship with the inspected figure cannot be proved.
local l={id="origin",species_id="grazer",people={}}
local function person(id,birth,adult,status,death,parent,relation)
    local p={id=id,name=id,lineage_id=l.id,species_id=l.species_id,first_seen=birth,adult_year=adult,status=status,
        death_year=death,parent_id=parent,relation=relation,birth_year=parent and birth or nil}
    l.people[#l.people+1]=p
    return p
end
person("first recorded",10,10,"dead",52)
person("focus",22,28,"dead",80,"first recorded","biological")
person("sibling",25,31,"dead",80,"first recorded","biological")
person("unknown link",50,56,"resident",nil,"focus","apprentice")
person("child",55,61,"dead",85,"focus","biological")
person("cousin",66,72,"resident",nil,"sibling","biological")
person("grandchild",73,79,"resident",nil,"child","biological")
person("minor",79,92,"resident",nil,"focus","biological")
assert(not l.founding)
local nav=Reader.navigation(l,2,90)
assert(nav.first==1 and nav.live==7)
assert(Reader.navigation(l,3,90).live==6)
l.people[7].adult_year=95
assert(not Reader.navigation(l,5,90).live)
l.people[7].adult_year=79
local evidence=l.people[1].status
l.people[1].status="unknown"
assert(Reader.navigation(l,2,90).first==1) -- first recorded name remains accessible
l.people[1].status=evidence
assert(Reader.navigation(l,4,90).first==1 and not Reader.navigation(l,4,90).live)
l.people[5].parent_id="missing person"
assert(not Reader.navigation(l,2,90).live) -- don't switch to a cousin or apprentice
l.people[5].parent_id="focus"
l.people[7].adult_year=89
l.people[8].adult_year=89
assert(Reader.navigation(l,2,90).live==8) -- when adult, closest valid child wins
l.untraced=89;l.people[8].status="untraced"
assert(Reader.navigation(l,2,90).first==1 and not Reader.navigation(l,2,90).live)
print("EON FIGURE NAVIGATION PASS: exact branch, adult, missing parent, apprentices and lost contact")
