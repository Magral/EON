local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local now=1797440000
local active=1331161550
local explicit=assert(Slots.parse_seed(tostring(active)))
local expected=E.RNG.new(now+2*7919+active):next_int()
local a=assert(Slots.suggest_seed(2,now,active))
local b=assert(Slots.suggest_seed(3,now,active,a))
assert(a==expected and a~=active and b~=a and b~=active)
local next=assert(Slots.suggest_seed(2,now,active,a))
assert(next~=a and next~=active)
assert(Slots.parse_seed(a)==a and Slots.parse_seed(b)==b and Slots.parse_seed(next)==next)
assert(Slots.suggest_seed(7,now,active)==nil)
assert(not Slots.parse_seed("") and not Slots.parse_seed("0") and not Slots.parse_seed("1.2"))
assert(Slots.parse_seed(tostring(explicit))==active)
print("EON ORDINARY SEED PASS: distinct defaults, explicit old seed valid, invalid input rejected")
