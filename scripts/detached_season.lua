-- Common host-side lifecycle: a yield or failure never leaves an actor session
-- alive on a temporary world. No running thread is ever returned or stored.
local M={}
function M.run(candidate,body,detach)
    local co=coroutine.create(body)
    local ok,result,reason=coroutine.resume(co)
    detach(candidate)
    if not ok then return "error",result end
    return coroutine.status(co)=="dead" and "complete" or "waiting",result,reason
end
return M
