-- Main live planet presentation only. Producer ecology, panels opened
-- explicitly for Species/Migration, panoramas and the actual civic resident
-- stay separate. Never mutate the world or reset selected_species here.
local M={}
function M.only(self)
    return self.view=="map" and self.layer~="species" and self.layer~="migration"
        and not self.history_visit and not self.history_visit_delivery
end
function M.allows(self,species)
    return species and (not M.only(self) or species.role~="producer")
end
function M.next_index(species,base,step)
    local count=#species
    if count==0 then return nil end
    for i=1,count do
        local k=((base or 1)-1+step*i)%count+1
        if species[k].role~="producer" then return k end
    end
end
return M
