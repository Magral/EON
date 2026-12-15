local Access = require "tests.homeworld_access"
local function w(first,last,open) return {first=first,last=last,open=open~=false} end
local function plan(depart, shelter, back, duration)
    local nodes={site={w(0,3),w(6,10)},shelter=shelter}
    local edges={site={{to="shelter",duration=duration,windows=depart}},
        shelter={{to="site",duration=2,windows=back}}}
    return Access.prove(nodes,edges,"site","shelter",0,3,6,9)
end
local forward,house,reverse={w(1,3)},{w(3,8)},{w(6,8)}
local success=assert(plan(forward,house,reverse,2))
assert(success.outbound[2].t==1 and success.outbound[2].action=="wait")
assert(success.outbound[3].node=="shelter" and success.outbound[3].t==3)
assert(success.shelter_until==6 and success.inbound[2].t==8)
local split=assert(plan({w(1,2),w(2,3)},house,reverse,2))
assert(split.outbound[3].t==3)
local function rejected(f,h,b,d,reason)
    local proof,why=plan(f,h,b,d)
    assert(not proof and why==reason)
end
local no_out="no_safe_shelter_window"
rejected({w(1,2)},house,reverse,2,no_out)
rejected({w(2,4)},house,reverse,2,no_out)
rejected({w(1,3),w(2,3,false)},house,reverse,2,no_out)
rejected(forward,house,reverse,nil,no_out)
rejected(forward,house,reverse,0,no_out)
rejected(forward,{w(3,4),w(5,8)},reverse,2,no_out)
rejected(forward,house,{w(4,6)},2,"no_safe_return_window")
rejected(forward,house,{},2,"no_safe_return_window")
print("PASS K2 shelter cadence: safe wait, boundary arrival, continuous traversal, uninterrupted shelter and timely return")
