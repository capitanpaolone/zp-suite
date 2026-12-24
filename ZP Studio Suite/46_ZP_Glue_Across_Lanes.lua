-- @description ZP Glue Across Lanes
-- @noindex
-- ZP Suite by Paolo Balestri · 46 · 1.1.0
-- @author ZP Suite by Paolo Balestri
-- @about
--   REAPER 7.86. Seleziona gli item audio e, se serve, un intervallo di tempo.
--   Somma le porzioni selezionate con Glue nativo. Lascia il resto al suo posto.
--   Su più tracce seleziona la sola traccia di arrivo tra quelle coinvolte,
--   altrimenti viene proposta la più alta. Conferma prima di sostituire gli item.
--   Usa i parametri degli item e dei take, senza stampare FX e fader di traccia.

local here = debug.getinfo(1,"S").source:match("^@(.+[/\\])")
ZP_GFX_SCALE_FN = function(w,h) return math.max(0.7, math.min(3, w/620, h/332)) end
local UI = dofile(here .. "ZP_UI.lua")
local T = UI.T
local r = reaper
local title = "ZP Glue Across Lanes"
local proj = r.EnumProjects(-1)
local get, set, trackval = r.GetMediaItemInfo_Value, r.SetMediaItemInfo_Value, r.GetMediaTrackInfo_Value
local eps = 1e-8
local function check(ok, msg) if not ok then error(T(msg), 0) end return ok end
local function bounds(i)
  local a = get(i, "D_POSITION")
  return a, a + get(i, "D_LENGTH")
end
local function audio(i)
  local take = r.GetActiveTake(i)
  check(take and not r.TakeIsMIDI(take), "Seleziona solo item audio con un take attivo.")
  local src = r.GetMediaItemTake_Source(take)
  check(src and r.GetMediaSourceNumChannels(src)>0 and r.GetMediaSourceLength(src)>0
    and r.GetMediaSourceType(src)~="VIDEO", "Sorgente non disponibile o non audio. Controlla i take selezionati.")
  return src
end
local function sourcefile(src)
  while r.GetMediaSourceParent(src) do src=r.GetMediaSourceParent(src) end
  return r.GetMediaSourceFileName(src)
end
local function fixed(t) return trackval(t,"I_FREEMODE")==2 end
local function lane(i) return math.floor(get(i,"I_FIXEDLANE")) end
local function number(t) return math.floor(trackval(t,"IP_TRACKNUMBER")) end
local function prepare()
  check(r.GetPlayStateEx(proj)==0, "Ferma la riproduzione o la registrazione e riprova.")
  local a,b = r.GetSet_LoopTimeRange2(proj,false,false,0,0,false)
  local timed = b>a
  local s = {items={}, selected={}, tracks={}, used={}, lo=math.huge, hi=-math.huge}
  for j=0,r.CountTracks(proj)-1 do
    local t = r.GetTrack(proj,j)
    local _,razor = r.GetSetMediaTrackInfo_String(t,"P_RAZOREDITS_EXT","",false)
    check(razor=="", "Rimuovi prima le aree Razor Edit e usa la selezione temporale.")
  end
  for j=0,r.CountSelectedMediaItems(proj)-1 do
    local i = r.GetSelectedMediaItem(proj,j)
    local x,y = bounds(i)
    s.selected[#s.selected+1]=i
    if not timed or (x<b-eps and y>a+eps) then
      local t = r.GetMediaItemTrack(i)
      check(get(i,"C_LOCK")&1==0, "La selezione contiene un item bloccato.")
      check(get(i,"B_MUTE")==0 and get(i,"C_MUTE_SOLO")==0,
        "Deseleziona gli item in mute e disattiva il solo degli item prima di unire.")
      check(get(i,"C_LANEPLAYS")~=-1, "La selezione contiene una lane nascosta. Riattiva le lane prima di unire.")
      local path=sourcefile(audio(i))
      check(path~="" and r.file_exists(path),"Una sorgente audio è offline o non è un file locale.")
      local ok, chunk = r.GetItemStateChunk(i,"",false)
      check(ok and chunk:find("<ITEM",1,true), "Impossibile copiare uno degli item.")
      s.items[#s.items+1]={i=i,t=t,x=x,y=y,chunk=chunk,path=path}
      s.used[i]=true
      s.lo,s.hi=math.min(s.lo,x),math.max(s.hi,y)
      s.tracks[t]=true
      if fixed(t) and get(i,"C_LANEPLAYS")==0 then s.inactive=true end
    end
  end
  check(#s.selected>0,"Seleziona gli item audio da unire, anche su lane diverse.")
  check(#s.items>0,"Nessun item selezionato interseca la selezione temporale.")
  s.padding=timed and (a<s.lo-eps or b>s.hi+eps)
  if timed then s.lo,s.hi=a,b end
  local first,chosen,n,nt=nil,nil,0,0
  for t in pairs(s.tracks) do
    nt=nt+1
    if not first or number(t)<number(first) then first=t end
    if r.IsTrackSelected(t) then n=n+1 chosen=t end
  end
  s.dest=n==1 and chosen or first
  local dest=s.dest
  if fixed(dest) then
    for _,v in ipairs(s.items) do
      if v.t==dest and get(v.i,"C_LANEPLAYS")>0 then
        s.lane=math.min(s.lane or math.huge,lane(v.i))
      end
    end
    check(s.lane,"Attiva almeno una delle lane selezionate sulla traccia di destinazione.")
  end
  for j=0,r.CountTrackMediaItems(dest)-1 do
    local i=r.GetTrackMediaItem(dest,j)
    local x,y=bounds(i)
    if not s.used[i] and (not s.lane or lane(i)==s.lane) and x<s.hi-eps and y>s.lo+eps
        and get(i,"B_MUTE")==0 and get(i,"C_LANEPLAYS")~=-1 then
      error(T("Nella destinazione c’è un altro item non selezionato. Controlla l’intervallo e la selezione."),0)
    end
  end
  s.nt=nt
  s.revision=r.GetProjectStateChangeCount(proj)
  return s
end

-- Le copie non devono condividere gli identificatori di item, take o FX con gli originali.
local function copy(t,v,s)
  local i=check(r.AddMediaItemToTrack(t),"Impossibile creare la copia.")
  local data=v.chunk:gsub("([%w_]+%s+)({[%x%-]+})",function(key,id)
    local k=key:match("^%S+")
    if k=="IGUID" or k=="GUID" or k=="FXID" or k=="EGUID" then return key..r.genGuid() end
    return key..id
  end)
  data=data:gsub("\n%s*YPOS [^\n]*",""):gsub("\n%s*IID [^\n]*","")
  check(r.SetItemStateChunk(i,data,false),"Copia dell’item non riuscita.")
  set(i,"I_GROUPID",0)
  set(i,"I_MIXFLAG",1) -- somma anche gli item interamente contenuti in altri

  set(i,"F_FREEMODE_Y",0)
  set(i,"F_FREEMODE_H",1)
  -- Taglia solo le copie. Nessuna dissolvenza aggiunta nei punti di taglio.
  if v.y>s.hi+eps then
    local right=check(r.SplitMediaItem(i,s.hi),"Taglio finale della copia non riuscito.")
    check(r.DeleteTrackMediaItem(t,right),"Impossibile rifilare la copia.")
    set(i,"D_FADEOUTLEN_AUTO",0)
    set(i,"D_FADEOUTLEN",0)
  end
  if v.x<s.lo-eps then
    local right=check(r.SplitMediaItem(i,s.lo),"Taglio iniziale della copia non riuscito.")
    check(r.DeleteTrackMediaItem(t,i),"Impossibile rifilare la copia.")
    i=right
    set(i,"D_FADEINLEN_AUTO",0)
    set(i,"D_FADEINLEN",0)
  end
  r.SetMediaItemSelected(i,true)
  r.UpdateItemInProject(i)
  audio(i)
end

local function glue(s)
  local count=r.CountTracks(proj)
  r.InsertTrackInProject(proj,count,0)
  local tmp=check(r.GetTrack(proj,count),"Impossibile creare la traccia temporanea.")
  s.tmp=tmp
  r.SetMediaTrackInfo_Value(tmp,"I_FREEMODE",0)
  r.SetMediaTrackInfo_Value(tmp,"B_MAINSEND",0)
  for _,i in ipairs(s.selected) do r.SetMediaItemSelected(i,false) end
  for _,v in ipairs(s.items) do copy(tmp,v,s) end
  check(r.CountSelectedMediaItems(proj)==#s.items,"Selezione delle copie incompleta.")
  -- Se l’intervallo comprende silenzio ai bordi lo delimita una copia a volume zero.
  if s.padding then
    local silence=check(r.AddMediaItemToTrack(tmp),"Impossibile delimitare il silenzio.")
    local take=check(r.AddTakeToMediaItem(silence),"Impossibile creare il take di servizio.")
    local file=s.items[1].path
    local src=check(r.PCM_Source_CreateFromFile(file),"Impossibile leggere la sorgente per il silenzio.")
    r.SetMediaItemTake_Source(take,src)
    set(silence,"D_VOL",0)
    set(silence,"D_POSITION",s.lo)
    set(silence,"D_LENGTH",s.hi-s.lo)
    set(silence,"I_MIXFLAG",1)
    r.SetMediaItemSelected(silence,true)
  end
  -- Glue ignora la selezione temporale, già applicata alle copie, e incorpora i fade.
  for j=0,r.CountSelectedMediaItems(proj)-1 do
    check(r.GetMediaItemTrack(r.GetSelectedMediaItem(proj,j))==tmp,"Selezione esterna alla traccia temporanea.")
  end
  r.Main_OnCommandEx(40257,0,proj)
  local out=r.GetSelectedMediaItem(proj,0)
  check(out and r.CountSelectedMediaItems(proj)==1 and r.GetMediaItemTrack(out)==tmp,
    "Glue annullato o risultato non univoco.")
  local src=audio(out)
  local path=r.GetMediaSourceFileName(src)
  local x,y=bounds(out)
  local tol=1.1/math.max(r.GetMediaSourceSampleRate(src),8000)
  check(path~="" and r.file_exists(path) and math.abs(x-s.lo)<tol and math.abs(y-s.hi)<tol
    and r.GetMediaSourceLength(src)>=y-x-tol, "Durata o file del risultato non valido.")
  for _,v in ipairs(s.items) do
    check(r.ValidatePtr2(proj,v.i,"MediaItem*") and r.GetMediaItemTrack(v.i)==v.t,
      "Un item originale è cambiato durante il Glue.")
    check(path~=v.path,"Glue non eseguito.")
  end
  check(r.MoveMediaItemToTrack(out,s.dest),"Trasferimento sulla traccia di destinazione non riuscito.")
  r.DeleteTrack(tmp)
  s.tmp=nil
  if s.lane then
    set(out,"F_FREEMODE_H",1/trackval(s.dest,"I_NUMFIXEDLANES"))
    set(out,"I_FIXEDLANE",s.lane)
  end
  -- Solo dopo la verifica si interviene sugli originali. Prima il bordo destro.
  for _,v in ipairs(s.items) do
    local middle=v.i
    if v.y>s.hi+eps then
      local right=check(r.SplitMediaItem(middle,s.hi),"Taglio finale non riuscito.")
      set(right,"D_FADEINLEN_AUTO",0)
      set(right,"D_FADEINLEN",0)
      r.SetMediaItemSelected(right,false)
    end
    if v.x<s.lo-eps then
      middle=check(r.SplitMediaItem(middle,s.lo),"Taglio iniziale non riuscito.")
      set(v.i,"D_FADEOUTLEN_AUTO",0)
      set(v.i,"D_FADEOUTLEN",0)
      r.SetMediaItemSelected(v.i,false)
    end
    check(r.DeleteTrackMediaItem(v.t,middle),"Sostituzione dell’item non riuscita.")
  end
  r.SetMediaItemSelected(out,true)
  r.UpdateItemInProject(out)
  check(r.CountTracks(proj)==count and r.GetMediaItemTrack(out)==s.dest
    and (not s.lane or lane(out)==s.lane and get(out,"C_LANEPLAYS")>0),
    "La traccia o la lane di arrivo non è disponibile.")
end

local function execute(s)
  local failed=title.." - ripristino "..r.genGuid()
  r.Undo_BeginBlock2(proj)
  r.PreventUIRefresh(1)
  local ok,msg=pcall(glue,s)
  if not ok and s.tmp and r.ValidatePtr2(proj,s.tmp,"MediaTrack*") then r.DeleteTrack(s.tmp) end
  r.Undo_EndBlock2(proj,ok and title or failed,-1)
  local restored=false
  if not ok and r.Undo_CanUndo2(proj)==failed then restored=r.Undo_DoUndo2(proj)~=0 end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  if not ok then
    error(tostring(msg).."\n"..T(restored and "Ripristinato lo stato precedente." or "Verifica il progetto prima di salvare."),0)
  end
end

local function notice(msg)
  local reason,detail=tostring(msg):match("^([^\n]*)\n?(.*)$")
  UI.show_scrollable_dialog({
    title=title, badge=T("Operazione interrotta"), width=620, height=332,
    subtitle=reason, rows={detail~="" and detail or T("Controlla la selezione e riprova."),
      T("Seleziona gli item audio e, se serve, un intervallo sulla timeline."),
      T("Su più tracce puoi scegliere la destinazione selezionando una sola traccia.")},
    buttons={{id="help",label=T("Guida")},{id="close",label=T("Chiudi"),style="blue"}}
  },function(choice) if choice=="help" then UI.open_help("tool-46") end end)
end

-- Il dialogo è asincrono. Non usare puntatori o selezioni divenuti obsoleti.
local function confirm(s)
  local _,name=r.GetTrackName(s.dest)
  local dest=("%d · %s"):format(number(s.dest),name)
  if s.lane then dest=("%d · Lane %d · %s"):format(number(s.dest),s.lane+1,name) end
  local span=("%.3f – %.3f s"):format(s.lo,s.hi)
  local spec={
    title=title, width=620, height=332,
    badge=T("%d item · tracce %d"):format(#s.items,s.nt),
    subtitle=T("Sostituire le parti selezionate con un solo item? Il mix passerà per gli effetti e il fader della destinazione."),
    rows={{left=T("Destinazione"),right=dest,right_tone="green"},
          {left=T("Intervallo"),right=span},
          {left=T("Durata"),right=("%.3f s"):format(s.hi-s.lo)}},
    note=T("Per cambiare destinazione, annulla e seleziona una sola traccia di origine."),
    buttons={{id="help",label=T("Guida")},{id="cancel",label=T("Annulla")},
             {id="mix",label=T("Unisci"),style="green"}}
  }
  if s.inactive then
    spec.subtitle=T("La somma include anche gli item selezionati nelle lane non in ascolto.").." "..spec.subtitle
  end
  -- In assenza di gfx il fallback informativo di ZP_UI non deve autorizzare il mix.
  UI.show_scrollable_dialog(spec,function(choice)
    if choice=="help" then UI.open_help("tool-46") end
    if choice~="mix" then return end
    local ok,msg=pcall(function()
      local changed="Il progetto o la selezione sono cambiati. Rilancia Glue."
      check(r.EnumProjects(-1)==proj and r.GetProjectStateChangeCount(proj)==s.revision,changed)
      local now=prepare()
      check(now.dest==s.dest and now.lane==s.lane and now.lo==s.lo and now.hi==s.hi
        and now.inactive==s.inactive and #now.items==#s.items,changed)
      for j,v in ipairs(now.items) do check(v.i==s.items[j].i,changed) end
      execute(now)
    end)
    if not ok then notice(msg) end
  end)
end

r.defer(function() end)
local ok,msg=pcall(function()
  local s=prepare()
  if s.nt>1 or s.inactive then confirm(s) else execute(s) end
end)
if not ok then notice(msg) end
