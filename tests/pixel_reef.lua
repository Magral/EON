local Reef=require "pixel.reef"
local Filter=require "pixel.resident_filter"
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
 -- Procedural swimmers must be real surfaces, not a reskinned silhouette.
 local heights={}
 for _,body in ipairs({"filter_a_risen","filter_branch_upright"}) do
  local lo,hi,n=math.huge,-math.huge,0
  Filter.draw(body,0,0,function(a,b,c)
   n=n+1
   local x,y,z=b[1]-a[1],b[2]-a[2],b[3]-a[3]
   local u,v,w=c[1]-a[1],c[2]-a[2],c[3]-a[3]
   assert((y*w-z*v)^2+(z*u-x*w)^2+(x*v-y*u)^2>1e-14)
   for _,p in ipairs({a,b,c}) do lo=math.min(lo,p[2]);hi=math.max(hi,p[2]) end
  end)
  assert(n==174 and lo<0 and hi>.75)
  heights[#heights+1]=hi
 end
 assert(heights[2]>heights[1]+.3)
 local layout={bridges={}}
 Reef.draw(0,0,6,3874973,97,ocean,function()end,layout)
 local function sample(x,z) return 0,nil,0,nil,0,nil,-.20 end
 local sx,sz=Filter.locate(layout.nodes,layout.bridges,sample)
 assert(sx and sz and #layout.bridges>0)
 for _,node in ipairs(layout.nodes) do assert((sx-node.x)^2+(sz-node.z)^2>(node.r+1.96)^2) end
 assert(not Filter.locate({},layout.bridges,sample))
 assert(not Filter.locate(layout.nodes,layout.bridges,function()return 0 end))
 assert(not Filter.locate(layout.nodes,layout.bridges,function()return 0,nil,0,nil,1,nil,-.2 end))
 assert(not Filter.locate(layout.nodes,layout.bridges,function()return 0,nil,0,nil,0,nil,-.001 end))
end}
