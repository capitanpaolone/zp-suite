local root="ZP Studio Suite/"
local function run(saved,rows,width,height,chiudi_dopo)
  local function nop() end
  local called,drew,ids=nil,{},{}
  local quit_called,next_fn=false,nil
  local gfx=setmetatable({
    w=0,h=0,x=0,y=0,mouse_x=100,mouse_y=150,mouse_cap=1,ext_retina=1,
    getchar=function() return 0 end,loadimg=function(slot) return slot end,
    measurestr=function(s) return #s*6,14 end,
    drawstr=function(s) drew[s]=true end,
    quit=function() quit_called=true end,
  },{__index=function() return nop end})
  gfx.init=function(_,w,h) gfx.w,gfx.h=w,h end
  local api={GetExtState=function(_,k)
    return ({finestra=saved,righe=rows,benvenuto_visto="1",lingua="it",chiudi_dopo=chiudi_dopo})[k] or ""
  end,SetExtState=nop,GetResourcePath=function() return "." end,AddRemoveReaScript=function(_,_,path)
    ids[#ids+1]=path
    return #ids
  end,GetToggleCommandStateEx=function() return 0 end,
  Main_OnCommand=function(id) called=ids[id] end,
  defer=function(fn) next_fn=fn end,GetOS=function() return "OSX64" end}
  local env=setmetatable({gfx=gfx,reaper=api},{__index=_G})
  env._G=env
  env.loadfile=function(path) return loadfile(path,"t",env) end
  env.dofile=function(path) return assert(env.loadfile(path))() end
  env.dofile(root.."43_ZP_Strumenti.lua")
  assert(gfx.w==width and gfx.h==height,gfx.w.." x "..gfx.h)
  assert(#ids==9 and called==root.."46_ZP_Glue_Across_Lanes.lua",tostring(called))
  assert(drew["ZP Glue Across Lanes"] and drew["Spazia Item"] and drew["XML Sidecar"] and drew["Probe Guard"])
  assert(drew["Actor / Note"] and drew["Finestra Video"])
  assert(drew["Trascrizione (tutta la Suite)"])
  assert(next_fn~=nil,"loop non accodato dopo il clic")
  gfx.mouse_cap=0
  local prev_fn=next_fn
  next_fn=nil
  prev_fn()
  if chiudi_dopo=="1" then
    assert(quit_called and next_fn==nil,"attesa chiusura automatica con chiudi_dopo=1")
  else
    assert(not quit_called and next_fn~=nil,"la finestra deve restare aperta per impostazione predefinita")
  end
end
run("","",470,794)
run("0,260,160,470,538","",470,793)
run("0,260,160,470,794","11_sp",470,794)
run("0,260,160,470,794","11_sp",470,794,"1")
print("TUTTI OK")
