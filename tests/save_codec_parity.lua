-- Portable regression for the revision-2 save codec. The reference is intentionally
-- the original scalar algorithm, not another call to the production walker.
local E=require'scripts.eon'
local W=require'scripts.world_slots'
local function copy(t) if type(t)~='table' then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function reference(v)
 local h,seen=1,{}
 local function take(t)t=tostring(t);for i=1,#t do h=(h*131+t:byte(i))%2147483647 end;h=(h*131+255)%2147483647 end
 local function visit(x)
  local t=type(x);take(t)
  if t=='nil' then return elseif t=='string' or t=='boolean' then take(x)
  elseif t=='number' then take(string.format('%.17g',x))
  elseif t=='table' then
   assert(not seen[x]);seen[x]=true;local keys={};for k in pairs(x)do keys[#keys+1]=k end
   table.sort(keys,function(a,b)if type(a)~=type(b) then return type(a)<type(b) end;return a<b end)
   take(#keys);for _,k in ipairs(keys)do visit(k);visit(x[k])end;seen[x]=nil
  else error('unsupported')end
 end
 visit(v);return string.format('%08x',h)
end
local w=assert(W.new_standard(3874973,true,true));local records={};sys={get_save_file=function(a,b)return b end,load=function(k)return copy(records[k])end,save=function(k,v)records[k]=copy(v);return true end}
local list,raw={},{};for k=0,255 do list[#list+1]=string.char(k)end;local bytes=table.concat(list)
for n=0,256 do raw[n+1]=bytes:sub(1,n) end
w.qa={raw=raw,almost={1,2,3,[1024]='sparseness'},strnum={[1]=false,['1']=true,[0]=0,[-1]=1,[.25]=3.1},empty={},upper=2^31-1,unicode='Дерево родов',big=2^52+7,tiny=2^-520}
w.qa.again=w.qa.raw -- repeated references are not cycles
assert(E.Save.save(w,'parity'));local envelope=assert(records.parity);local actual=envelope.meta.integrity_checksum
envelope.meta.integrity_checksum=nil;assert(reference(envelope)==actual,'changed byte stream');envelope.meta.integrity_checksum=actual
assert(E.Save.load('parity'));assert(E.Save.boundary_stamp(w)==reference(w))
w.qa.loop=w.qa;local ok,why=pcall(E.Save.boundary_stamp,w);assert(not ok and tostring(why):find('cyclic_save_data',1,true));w.qa.loop=nil
w.qa.unsupported=function()end;ok,why=pcall(E.Save.boundary_stamp,w);assert(not ok and tostring(why):find('unsupported_save_value_function',1,true));w.qa.unsupported=nil
print('SAVE CODEC PARITY: legacy scalar checksum; every byte, all length classes, dense/sparse/mixed keys, full save/load, repeated references, cycle and unsupported data')
