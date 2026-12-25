-- Read-only versioned normal-turn marker; safe from presentation and simulation.
local M={MODEL="eon:normal-situation-turn-v1",FRONTIER="normal_situations"}
local FRONTIER=M.FRONTIER
function M.marker(w)
    local h=type(w)=="table" and w.chronicle
    local p=h and h[FRONTIER]
    if type(p)=="table" and p.version==1 and p.model==M.MODEL
        and (p.expansion==nil or p.expansion==true)
        and (p.expansion_pairs==nil or (p.expansion and type(p.expansion_pairs)=="table"))
        and not (h.book and h.book.active) then return p end
end
function M.enabled(w) return M.marker(w)~=nil end
return M
