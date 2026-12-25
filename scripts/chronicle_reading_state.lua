-- Shared cleanup of deep reading state, with no view dependencies.
local M={}
function M.clear(s)
 s.deep_chapter,s.deep_offer,s.deep_hit,s.deep_gesture=nil,nil,nil,nil
end
return M
