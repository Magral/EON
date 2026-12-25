-- Exclusive end of observation; absence of a local trace is not a death.
local M={}
function M.personal(p)
 if not p or (p.sample_end_year==nil and p.end_reason~="sample_capacity") then return nil end
 local y=p.sample_end_year
 if p.status=="untraced" and p.end_reason=="sample_capacity" and type(y)=="number" and y>=1 and y<math.huge and y%1==0 and type(p.first_seen)=="number" and y>p.first_seen and not p.death_year then return y end
 return 0 -- malformed partial trace: do not infer continued residency
end
function M.last(line,p)
 local individual=M.personal(p);local site=line and line.untraced
 if individual and site then return type(site)=="number" and math.min(individual,site) or 0 end
 return individual or site
end
function M.before(p,y)
 local stop=M.personal(p);return not stop or type(y)=="number" and y<stop
end
function M.paid_by(p,y)
 local stop=M.personal(p);return not stop or type(y)=="number" and y<=stop
end
return M
