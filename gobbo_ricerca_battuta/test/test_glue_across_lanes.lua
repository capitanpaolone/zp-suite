-- Esegue il 46 con API simulate fino all'inizio del blocco Undo.
-- Un dialogo asincrono può restare aperto mentre l'utente modifica la selezione.
local root = "ZP Studio Suite/"
local action = "46_ZP_Glue_Across_Lanes.lua"
local function read(path)
  local f = assert(io.open(root .. path,"rb"))
  local data = f:read("*a")
  f:close()
  return data
end
local menu = read("43_ZP_Strumenti.lua")
local package00 = read("00_Apri_Help_ZP_Studio_Suite.lua")
for _, name in ipairs({"45_ZP_XML_Sidecar.lua", action}) do
  assert(menu:find(name,1,true) and package00:find("[main] "..name,1,true))
end
for _, dir in ipairs({"", "en/"}) do
  local index = read("help/"..dir.."index.html")
  local toolbar = read("help/"..dir.."toolbar.html")
  for id=45,46 do
    assert(index:find('id="tool-'..id..'"',1,true))
    assert(toolbar:find('index.html#tool-'..id,1,true))
  end
end
local function run(mode)
  local tracks={1,2}
  local items={{t=1,x=2},{t=mode=="lanes" and 1 or 2,x=3}}
  local dialogs,undo,revision=0,0,1
  local a,b=2.5,4
  local ui={T=function(s) return s end}
  local api={
    EnumProjects=function() return 1 end,
    GetPlayStateEx=function() return 0 end,
    GetSet_LoopTimeRange2=function() return a,b end,
    CountTracks=function() return #tracks end, GetTrack=function(_,j) return tracks[j+1] end,
    GetSetMediaTrackInfo_String=function() return true,"" end,
    CountSelectedMediaItems=function() return #items end,
    GetSelectedMediaItem=function(_,j) return items[j+1] end,
    GetMediaItemInfo_Value=function(i,k)
      return ({D_POSITION=i.x,D_LENGTH=2,C_LANEPLAYS=2,I_FIXEDLANE=i.x-2})[k] or 0
    end,
    GetMediaItemTrack=function(i) return i.t end,
    GetActiveTake=function(i) return i end, TakeIsMIDI=function() return false end,
    GetMediaItemTake_Source=function(t) return t end,
    GetMediaSourceNumChannels=function() return 1 end, GetMediaSourceLength=function() return 2 end,
    GetMediaSourceType=function() return "WAVE" end, GetMediaSourceParent=function() end,
    GetMediaSourceFileName=function() return "source.wav" end, file_exists=function() return true end,
    GetItemStateChunk=function() return true,"<ITEM\n>" end,
    GetMediaTrackInfo_Value=function(t,k) return k=="IP_TRACKNUMBER" and t or 2 end,
    IsTrackSelected=function(t) return t==2 end, GetTrackName=function(t) return true,"T"..t end,
    CountTrackMediaItems=function() return 0 end, GetProjectStateChangeCount=function() return revision end,
    defer=function() end, genGuid=function() return "test" end,
    Undo_BeginBlock2=function() undo=undo+1 error("stop",0) end,
  }
  local destination,span
  function ui.show_scrollable_dialog(spec,answer)
    if spec.buttons[#spec.buttons].id~="mix" then return end
    dialogs=dialogs+1
    destination,span=spec.rows[1].right,spec.rows[2].right
    if mode=="time" then b=5 end
    if mode=="revision" then revision=2 end
    if mode=="item" then items[2]={t=2,x=3} end
    answer(mode=="cancel" and "cancel" or "mix")
  end
  local env=setmetatable({reaper=api,dofile=function() return ui end},{__index=_G})
  assert(loadfile(root..action,"t",env))()
  assert(dialogs==(mode=="lanes" and 0 or 1),mode)
  if dialogs==1 then
    assert(destination:find("T2",1,true) and span:find("2.500",1,true) and span:find("4.000",1,true))
  end
  assert(undo==((mode=="lanes" or mode=="mix") and 1 or 0),mode)
end
for _, mode in ipairs({"lanes","mix","cancel","time","revision","item"}) do run(mode) end
print("TUTTI OK")
