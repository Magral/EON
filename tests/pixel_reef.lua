local Reef=require "pixel.reef"
local function scene(count,water)
 local quads={}
 local n,links=Reef.draw(0,0,count,3874973,97,water,
  function(a,b,c,d,ink)
   for _,p in ipairs({a,b,c,d}) do assert(water(p[1],p[3]),"reef geometry outside open water") end
   quads[#quads+1]=table.concat({a[1],a[2],a[3],b[1],b[2],b[3],c[1],c[2],c[3],d[1],d[2],d[3],ink[1],ink[2],ink[3]},";")
  end)
 return n,links,quads
end
return {run=function()
 local ocean=function() return true end
 local empty,links,quads=scene(9,function()return false end)
 assert(empty==0 and links==0 and #quads==0,"a frozen, land or missing patch cannot show a reef")
 local n,a,one=scene(1,ocean)
 assert(n==1 and a==0 and #one>35,"one founder module")
 local big,b,many=scene(9,ocean)
 assert(big==9 and b>=4 and #many<700,"bounded growth and connections")
 for j,p in ipairs(one) do assert(p==many[j],"growth moved the founding shell") end
 local _,_,second=scene(9,ocean)
 assert(table.concat(second)==table.concat(many),"the same site must be deterministic")
 local coast=function(x)return x<.2 end
 local partial,_,some=scene(9,coast)
 assert(partial>0 and partial<9 and #some>0,"fit the reef to the coast")
end}
