-- @description ZP Remote: controlla il progetto REAPER e crea il pacchetto da condividere
-- ZP Suite by Paolo Balestri
-- @version 1.0
-- @noindex
-- @author ZP Suite by Paolo Balestri
-- @about
--   Interfaccia guidata per l'esportatore ZP Remote. Richiede accanto a questo file
--   zp_remote_esporta.py e zp_remote_json.lua.

-- Provenienza ZP:
--   Proprietà: ZP Remote / esportazione pacchetti.
--   Pacchetto d’origine: ZP Studio Suite 2.6.6 (installazione locale con aggiornamenti beta).
--   Copia locale REAPER acquisita il 2026-11-09; preparazione Suite 2.6.7.
--   Versione interna: 1.0, campo @version ReaPack.

local r = reaper
-- Zoom proporzionale (ZP_GfxScale.lua): finestra di partenza 950x750 (760x600 * UI_SCALE 1.25); ingrandendola cresce tutto insieme.
local gfx = gfx
do
  local zp_sep = package.config:sub(1, 1)
  local zp_dir = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")
  local zp_chunk = loadfile(zp_dir .. zp_sep .. ".." .. zp_sep .. "ZP_GfxScale.lua")
    or (r and r.GetResourcePath and loadfile(r.GetResourcePath() .. zp_sep .. "Scripts" .. zp_sep .. "ZP Suite" .. zp_sep .. "ZP Studio Suite" .. zp_sep .. "ZP_GfxScale.lua"))
  if gfx and zp_chunk then
    ZP_GFX_SCALE_FN = function(w, h) return math.max(0.6, math.min(3.0, math.min(w / 950, h / 750))) end
    gfx = zp_chunk().wrap(gfx)
  end
end
local TITLE, SECTION = "ZP Remote · Pacchetto", "ZP_REMOTE_EXPORT"
-- La regione scelta per l'export appartiene al PROGETTO: nome e posizione di un altro progetto non vanno ripresi.
local function region_mem_get(key)
  if reaper.GetExtState(SECTION, key) ~= "" then reaper.DeleteExtState(SECTION, key, true) end
  local ok, value = reaper.GetProjExtState(0, SECTION, key)
  return (ok and ok > 0 and value) or ""
end
local function region_mem_set(key, value) reaper.SetProjExtState(0, SECTION, key, tostring(value or "")) end
local HELP = [[Da REAPER a dubbertools.com

1. Scegli la regione da esportare e la cartella di destinazione. Se il progetto è nuovo, genera un ID. Se hai già condiviso un pacchetto, recupera il suo ID per collegare le consegne allo stesso progetto.

2. Premi «Controlla», poi «Crea pacchetto». Lo ZIP contiene il materiale della regione: video, guida audio, battute e anelli. Per creare lo ZIP servono Python 3 e ffmpeg.

3. Usa «Apri cartella» per trovare lo ZIP. Mettilo su uno spazio che fornisce un link HTTPS scaricabile. Accedi al tuo spazio su dubbertools.com, apri il progetto e incolla quel link nella parte che vuoi assegnare.

4. Quando ricevi le registrazioni, apri «Importa» nello stesso progetto REAPER. Scegli lo ZIP di ritorno oppure la cartella estratta con consegna.json. Se l’ID coincide, i tempi BWF collocano le take nel progetto senza ZIP di partenza; per riallineare una copia diversa, scegli anche il pacchetto originale. Premi «Controlla consegna» e verifica la regione e il riepilogo prima di importare.]]
local src = debug.getinfo(1, "S").source:sub(2)
local script_dir = src:match("^(.*)[/\\][^/\\]+$") or "."
local function join(a, b) return a:gsub("[/\\]+$", "") .. package.config:sub(1,1) .. b end
local exporter = join(script_dir, "zp_remote_esporta.py")
local json_path = join(script_dir, "zp_remote_json.lua")
local json_ok, json = pcall(dofile, json_path)

local function quote(s)
  s = tostring(s)
  if r.GetOS():match("^Win") then return '"' .. s:gsub('"', '\\"') .. '"' end
  return "'" .. s:gsub("'", "'\\''") .. "'"
end
local function find_python()
  local osname = r.GetOS()
  if osname:match("^Win") then return "py -3" end
  local candidates = osname:match("OSX")
    and {"/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"}
    or {"/usr/local/bin/python3", "/usr/bin/python3", "/usr/bin/python3.11", "/usr/bin/python3.10"}
  for _, path in ipairs(candidates) do
    local f = io.open(path, "rb")
    if f then f:close(); return quote(path) end
  end
  return nil
end
local python = find_python()
-- FFmpeg: stesso modulo del Benvenuto; il percorso trovato va all'esportatore (--ffmpeg), che con il PATH
-- ridotto di REAPER aperto dal Finder altrimenti non lo troverebbe.
local ok_ff, FF = pcall(dofile, join(script_dir, "zp_ffmpeg.lua"))
local function command(args)
  if not python then return nil end
  if args[1] == quote(exporter) and ok_ff and FF then
    local ff = FF.trova(r)
    if ff then args[#args + 1] = "--ffmpeg"; args[#args + 1] = quote(ff) end
  end
  return python .. " " .. table.concat(args, " ")
end
local function read_json(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a"); f:close()
  if not json_ok then return nil, "Lettore JSON non disponibile: zp_remote_json.lua deve stare accanto allo script." end
  local ok, value = pcall(json.decode, s)
  if not ok then return nil end
  return value
end
local function trim_output(s)
  if not s then return "" end
  -- ExecProcess antepone il codice di uscita alla risposta del comando.
  local first = s:find("\n", 1, true)
  if first then s = s:sub(first + 1) end
  return s:match("^%s*(.-)%s*$") or ""
end

local _, rpp = r.EnumProjects(-1, "")
if not rpp then rpp = "" end
local project_name = rpp:match("([^/\\]+)%.RPP$") or rpp:match("([^/\\]+)$")
if not project_name and r.GetProjectName then project_name = r.GetProjectName(0, "") end
project_name = project_name ~= "" and project_name or "Progetto REAPER non salvato"
local project_dir = rpp:match("^(.*)[/\\][^/\\]+$") or ""
local folder = r.GetExtState(SECTION, "cartella")
if folder == "" then folder = project_dir end
local summary, summary_error
local status_text, status_kind = rpp == "" and "Salva il progetto per iniziare il percorso ZP Remote." or "Controlla il progetto per iniziare il percorso ZP Remote.", "info"
local busy, status_file, started_at, export_running = false, nil, nil, false
local started_precise
local completed_zip
local poster_jpg = ""
local pending_save_action, recovery_mode, recovery_value, input_focus = nil, false, "", false
local recovery_cursor, recovery_select_all, recovery_last_click = 1, false, 0
local hover_help = nil
local function get_clip_text()
  if r.CF_GetClipboard then
    local _, clip = r.CF_GetClipboard("")
    if clip then return tostring(clip) end
  end
  if (r.GetOS and r.GetOS() or ""):find("OSX") then
    local p = io.popen("pbpaste 2>/dev/null", "r")
    if p then local s = p:read("*a"); p:close(); return s or "" end
  end
  return ""
end
local function set_clip_text(s)
  s = tostring(s or "")
  if r.CF_SetClipboard then
    r.CF_SetClipboard(s)
    return
  end
  if (r.GetOS and r.GetOS() or ""):find("OSX") then
    local p = io.popen("pbcopy 2>/dev/null", "w")
    if p then p:write(s); p:close() end
  end
end
local view = "export"
local export_regions, export_region_index = {}, 1
local import_delivery = r.GetExtState(SECTION, "import_consegna")
local import_zip = r.GetExtState(SECTION, "import_zip")
local import_regions, import_region_index, import_region_manual = {}, 1, false
local import_sync_project = ""
local import_last_reaper_cursor, import_last_ui_selected_idx
local import_last_loop_start, import_last_loop_end
local import_busy, import_status_file, import_started_at = false, nil, nil
local import_plan_path, import_plan, import_status_text, import_status_kind = nil, nil, "Scegli la cartella oppure lo ZIP di ritorno.", "info"
local C, rect, label, wrapped_label, buttons
local start_import_preflight
local refresh_export_regions
local function is_identity_error(text)
  return text and (
    text:find("identità ZP Remote", 1, true) or
    text:find("ID ZP Remote assente", 1, true)
  )
end
local function project_identity()
  local found, id = r.GetProjExtState(0, "ZP_REMOTE", "PROJECT_ID")
  if found > 0 and id and id ~= "" then return id end
  return nil
end
local function refresh_project_info()
  local _, path = r.EnumProjects(-1, "")
  rpp = path or ""
  if rpp ~= "" then
    project_name = rpp:match("([^/\\]+)%.RPP$") or rpp:match("([^/\\]+)$") or project_name
    project_dir = rpp:match("^(.*)[/\\][^/\\]+$") or project_dir
    if folder == "" and project_dir ~= "" then folder = project_dir end
  elseif r.GetProjectName then
    local name = r.GetProjectName(0, "")
    if name and name ~= "" then project_name = name end
  end
end

local function preflight()
  if rpp == "" then
    summary, summary_error = nil, "Salva prima il progetto REAPER."
    status_text, status_kind = summary_error, "error"
    return false
  end
  if not r.file_exists(exporter) then
    summary, summary_error = nil, "Non trovo zp_remote_esporta.py accanto a questa azione. Tieni insieme i file della cartella reaper/."
    status_text, status_kind = summary_error, "error"
    return false
  end
  if not json_ok then
    summary, summary_error = nil, "Non trovo zp_remote_json.lua accanto a questa azione. Tieni insieme i file della cartella reaper/."
    status_text, status_kind = summary_error, "error"
    return false
  end
  if not project_identity() then
    summary, summary_error = nil, "Prima assegna un'identità a questo progetto."
    status_text = "Passaggio 1: genera un ID oppure recupera quello del pacchetto già inviato."
    status_kind = "info"
    return false
  end
  if not python then
    summary, summary_error = nil, "Non trovo Python 3 in una posizione di sistema. Installa Python 3 e riapri REAPER."
    status_text, status_kind = summary_error, "error"
    return false
  end
  refresh_export_regions()
  local region = export_regions[export_region_index]
  if not region then
    summary, summary_error = nil, "Il progetto non contiene regioni REAPER da esportare. Crea una regione, salvala e riprova."
    status_text, status_kind = summary_error, "error"
    return false
  end
  local region_flag = region.guid and "--region-guid" or "--region-name"
  local region_value = region.guid or region.name
  local cmd = command({quote(exporter), quote(rpp), "--controlla", region_flag, quote(region_value),
    "--region-start", quote(string.format("%.9f", region.start)), "--region-end", quote(string.format("%.9f", region.ending))})
  local output = r.ExecProcess(cmd, 0)
  local payload = trim_output(output)
  local report_error
  if json_ok then
    for line in payload:gmatch("[^\r\n]+") do
      local candidate = line:match("^%s*(%{.*%})%s*$")
      if candidate then
        local ok, data = pcall(json.decode, candidate)
        if ok and data and data.ok then
          summary, summary_error = data, nil
          status_text = "Regione pronta. Rivedi il riepilogo, poi crea il pacchetto."
          status_kind = "ok"
          return true
        elseif ok and data and data.errore then
          report_error = data.errore
        end
      end
    end
  end
  if report_error then
    summary, summary_error = nil, report_error
    if is_identity_error(report_error) then
      status_text = "Passaggio 1: genera un ID oppure recupera quello del pacchetto già inviato."
      status_kind = "info"
    else
      status_text, status_kind = report_error:gsub("\n", " "), "error"
    end
    return false
  end
  if payload == "-999" or payload:match("^-?%d+$") then
    payload = "REAPER non è riuscito ad avviare Python 3. Chiudi e riapri REAPER dopo aver installato Python."
  end
  summary, summary_error = nil, payload ~= "" and payload or "Non riesco a leggere il progetto. Controlla Python 3 e i file ZP Remote."
  status_text = summary_error:gsub("\n", " ")
  status_kind = "error"
  return false
end

local function choose_folder()
  local ok, selected = r.GetUserFileName(3, "Dove salvo il pacchetto ZP Remote?", folder, "")
  if ok and selected and selected ~= "" then
    folder = selected:gsub("[/\\]+$", "")
    r.SetExtState(SECTION, "cartella", folder, true)
    summary = nil
    status_text, status_kind = "Cartella scelta. Controlla il progetto prima di esportare.", "info"
  end
end

local function choose_poster_jpg()
  local ok, selected = r.GetUserFileNameForRead(poster_jpg, "Scegli il JPG per poster.jpg", "jpg")
  if ok and selected and selected ~= "" then
    poster_jpg = selected
    status_text, status_kind = "Userò il JPG scelto, adattato a 640×360.", "ok"
  end
end

local function request_save(action)
  refresh_project_info()
  if rpp == "" or r.IsProjectDirty(0) > 0 then
    pending_save_action = action
    status_text = "Salva il progetto per continuare con il passaggio selezionato."
    status_kind = "info"
    if action == "import_check" then
      import_plan=nil
      import_status_text,import_status_kind="Salva il progetto per controllare la consegna.","info"
    end
    return false
  end
  return true
end

local function normalize_identity(value)
  local id = tostring(value or ""):match("^%s*(.-)%s*$")
  if id:sub(1,1) == "{" and id:sub(-1) == "}" then id = id:sub(2,-2) end
  id = id:gsub("-", "")
  if #id ~= 32 or not id:match("^%x+$") then return nil end
  return "{" .. id:upper() .. "}"
end

local function save_identity(id)
  if project_identity() then
    status_text, status_kind = "Questo progetto ha già un ID. Lo mantengo invariato.", "info"
    recovery_mode, input_focus = false, false
    return
  end
  r.SetProjExtState(0, "ZP_REMOTE", "PROJECT_ID", id)
  r.MarkProjectDirty(0)
  r.Main_SaveProject(0, false)
  refresh_project_info()
  local saved, check = r.GetProjExtState(0, "ZP_REMOTE", "PROJECT_ID")
  if saved <= 0 or check ~= id or rpp == "" or r.IsProjectDirty(0) > 0 then
    status_text, status_kind = "ID assegnato ma non ancora salvato su disco. Usa Salva progetto prima di continuare.", "error"
    return
  end
  recovery_mode, input_focus, summary_error = false, false, nil
  status_text, status_kind = "ID creato e salvato nel progetto. Passo successivo: controlla il progetto.", "ok"
  preflight()
end

local function generate_identity()
  if project_identity() then
    status_text, status_kind = "L'ID è già presente: resta associato a questo progetto.", "ok"
    return
  end
  if not request_save("generate") then return end
  save_identity(r.genGuid(""):upper())
end

local function recover_identity()
  local id = normalize_identity(recovery_value)
  if not id then
    status_text, status_kind = "ID non valido. Incolla il valore project.guid dal manifest.json del pacchetto esistente.", "error"
    return
  end
  if project_identity() then
    status_text, status_kind = "Questo progetto ha già un ID. Non lo sostituisco.", "error"
    return
  end
  if not request_save("recover") then return end
  save_identity(id)
end

local function check_project()
  if not project_identity() then
    summary, summary_error = nil, "Prima genera un ID per un nuovo progetto oppure recupera quello del pacchetto già inviato."
    status_text, status_kind = summary_error, "info"
    return
  end
  if not request_save("check") then return end
  refresh_project_info()
  preflight()
end

local character_ids = dofile(join(script_dir, "zp_remote_character_ids.lua"))

local function persist_character_ids(summary)
  local found, raw = r.GetProjExtState(0, "ZP_REMOTE", "CHARACTER_IDS")
  local registry = {version=1, by_marker={}, by_name={}}
  if found > 0 and raw ~= "" then
    local ok, value = pcall(json.decode, raw)
    if not ok or type(value) ~= "table" then
      status_text, status_kind = "Mappa CHARACTER_IDS non leggibile nel progetto. Nessun export avviato.", "error"
      return false
    end
    registry = value
  end
  local updated, changed, err = character_ids.reconcile(summary.personaggi_marker or {}, registry, function() return r.genGuid("") end)
  if not updated then status_text, status_kind = err, "error"; return false end
  if changed then
    r.SetProjExtState(0, "ZP_REMOTE", "CHARACTER_IDS", character_ids.encode(updated))
    r.MarkProjectDirty(0)
    pending_save_action = "export"
    status_text, status_kind = "Ho riallineato la mappa degli ID al nome attuale dei marker. Salva il progetto, poi riprendo l’esportazione.", "info"
    return false
  end
  return true
end

local function start_export_now()
  refresh_project_info()
  if not project_identity() then
    summary, summary_error = nil, "Prima genera un ID per questo progetto."
    status_text, status_kind = summary_error, "info"
    return
  end
  if not preflight() then return end
  if not persist_character_ids(summary) then return end
  local region = export_regions[export_region_index]
  if folder == "" then
    status_text, status_kind = "Scegli la cartella in cui creare il pacchetto.", "info"
    return
  end
  local safe_name = (summary.progetto or project_name):gsub("[^A-Za-z0-9]+", "-"):gsub("^-+", ""):gsub("-+$", "")
  if safe_name == "" then safe_name = "progetto" end
  local region_slug = (region.name or "regione"):gsub("[^A-Za-z0-9]+", "-"):gsub("^-+", ""):gsub("-+$", "")
  if region_slug == "" then region_slug = "regione" end
  safe_name = safe_name .. "-" .. region_slug .. "-" .. tostring(region.marker_index)
  local package_name = safe_name
  local package_path = folder .. package.config:sub(1,1) .. package_name .. ".zip"
  local overwrite_existing = false
  if r.file_exists(package_path) then
    local suffix = 2
    repeat
      package_name = safe_name .. "-" .. tostring(suffix)
      package_path = folder .. package.config:sub(1,1) .. package_name .. ".zip"
      suffix = suffix + 1
    until not r.file_exists(package_path)
    local answer = r.ShowMessageBox(
      "Esiste già:\n" .. safe_name .. ".zip\n\n" ..
      "Sì: sovrascrivi il file esistente.\n" ..
      "No: conserva il file e crea " .. package_name .. ".zip.\n" ..
      "Annulla: interrompi senza modifiche.",
      "Pacchetto già esistente", 3)
    if answer == 6 then
      overwrite_existing = true
      package_name = safe_name
    elseif answer ~= 7 then
      status_text, status_kind = "Esportazione annullata; lo ZIP esistente è rimasto intatto.", "info"
      return
    end
  end
  status_file = folder .. package.config:sub(1,1) .. ".zp_remote_stato_" .. r.genGuid(""):gsub("[^%x]", "") .. ".json"
  os.remove(status_file)
  local region_flag = region.guid and "--region-guid" or "--region-name"
  if poster_jpg ~= "" and not r.file_exists(poster_jpg) then
    status_text, status_kind = "Il JPG scelto per il poster non è più disponibile. Scegline un altro o usa il fotogramma video.", "error"
    return
  end
  local args = {quote(exporter), quote(rpp), "--uscita", quote(folder), "--stato-file", quote(status_file),
    "--nome-pacchetto", quote(package_name), region_flag, quote(region.guid or region.name),
    "--region-start", quote(string.format("%.9f", region.start)), "--region-end", quote(string.format("%.9f", region.ending))}
  if overwrite_existing then args[#args+1] = "--sovrascrivi" end
  if poster_jpg ~= "" then
    args[#args+1] = "--poster-jpg"; args[#args+1] = quote(poster_jpg)
  else
    local cursor_s = r.GetCursorPosition()
    args[#args+1] = "--poster-project-s"; args[#args+1] = quote(string.format("%.9f", cursor_s))
  end
  r.ExecProcess(command(args), -1)
  busy, started_at, export_running = true, os.time(), false
  started_precise = r.time_precise and r.time_precise() or started_at
  status_text, status_kind = "Avvio dell'esportazione…", "working"
end

local function start_export()
  if busy then return end
  if not project_identity() then
    status_text, status_kind = "Completa prima il passaggio Identità progetto.", "info"
    return
  end
  if not request_save("export") then return end
  start_export_now()
end

local function save_and_continue()
  local action = pending_save_action
  if not action then return end
  r.Main_SaveProject(0, false)
  refresh_project_info()
  if rpp == "" or r.IsProjectDirty(0) > 0 then
    pending_save_action = nil
    status_text, status_kind = "Il progetto non risulta salvato.", "error"
    if action=="import_check" then import_status_text,import_status_kind=status_text,status_kind end
    return
  end
  pending_save_action = nil
  if action == "generate" then
    save_identity(r.genGuid(""):upper())
  elseif action == "recover" then
    local id = normalize_identity(recovery_value)
    if id then save_identity(id) else status_text, status_kind = "ID non valido. Incolla un project.guid valido.", "error" end
  elseif action == "check" then
    preflight()
  elseif action == "export" then
    start_export_now()
  elseif action == "import_check" then
    start_import_preflight()
  end
end

local function poll_export()
  if not busy or not status_file then return end
  local result = read_json(status_file)
  if result and result.stato == "in_corso" then
    export_running = true
  elseif result and result.stato == "completato" then
    busy, completed_zip = false, result.zip
    status_text = "Pacchetto della regione " .. tostring(result.regione or "") .. " creato · " .. tostring(result.durata_s or "") .. " s · " .. tostring(result.anelli) .. " anelli · " .. tostring(result.mb) .. " MB"
    status_kind = "ok"
    os.remove(status_file)
  elseif result and result.stato == "errore" then
    busy = false
    status_text = tostring(result.messaggio or "Esportazione non riuscita."):gsub("\n", " ")
    status_kind = "error"
    os.remove(status_file)
  elseif not export_running and os.time() - (started_at or os.time()) > 15 then
    busy = false
    status_text = "L'esportazione non è partita. Controlla Python 3 e ffmpeg, poi riprova."
    status_kind = "error"
    os.remove(status_file)
  end
end

local function refresh_import_regions()
  local previous=import_regions[import_region_index]
  local previous_manual=import_region_manual
  if import_sync_project ~= rpp then
    import_sync_project = rpp
    import_last_reaper_cursor, import_last_ui_selected_idx = nil, nil
    import_last_loop_start, import_last_loop_end = nil, nil
    previous, previous_manual = nil, false
  end
  import_regions = {}
  local _, marker_count, region_count = r.CountProjectMarkers(0)
  local count=(marker_count or 0)+(region_count or 0)
  local cursor = r.GetCursorPosition()
  for i=0,(count or 0)-1 do
    local retval,is_region,pos,ending,name,idx = r.EnumProjectMarkers3(0,i)
    if retval and retval > 0 and is_region then
      import_regions[#import_regions+1] = {name=name or ("Regione "..tostring(idx)), start=pos, ending=ending, marker_index=idx}
    end
  end
  table.sort(import_regions,function(a,b) return a.start < b.start end)
  if rpp ~= "" then
    local f=io.open(rpp,"rb")
    if f then
      for line in f:lines() do
        if line:match("^%s*MARKER%s") then
          local id,pos=line:match("^%s*MARKER%s+(%d+)%s+([^%s]+)")
          local guid=line:match("({[%x%-]+})")
          if id and pos and guid then
            for _,region in ipairs(import_regions) do
              if tonumber(id)==tonumber(region.marker_index) and math.abs((tonumber(pos) or -1)-region.start)<0.000001 then region.guid=guid; break end
            end
          end
        end
      end
      f:close()
    end
  end
  if #import_regions > 0 then
    local selected_start,selected_end
    if r.GetSet_LoopTimeRange2 then
      selected_start,selected_end=r.GetSet_LoopTimeRange2(0,false,false,0,0,false)
    end
    local found
    if previous then
      for i,region in ipairs(import_regions) do
        local same_guid=previous.guid and region.guid and previous.guid:upper()==region.guid:upper()
        local same_legacy=not previous.guid and not region.guid and previous.marker_index==region.marker_index and math.abs(previous.start-region.start)<=1/48000
        if same_guid or same_legacy then import_region_index=i; import_region_manual=previous_manual; found=true; break end
      end
    end
    if not found and selected_start and selected_end and selected_end>selected_start then
      for i,region in ipairs(import_regions) do
        if math.abs(region.start-selected_start)<=1/48000 and math.abs(region.ending-selected_end)<=1/48000 then
          import_region_index=i; import_region_manual=false; found=true; break
        end
      end
    end
    if not found then
      for i,region in ipairs(import_regions) do
        if cursor >= region.start and cursor <= region.ending then import_region_index=i; import_region_manual=false; found=true; break end
      end
    end
    if not found then import_region_index=math.min(import_region_index,#import_regions); import_region_manual=false end
  else import_region_index=1; import_region_manual=false end
end

refresh_export_regions = function()
  local previous = export_regions[export_region_index]
  local saved_guid = region_mem_get("export_region_guid")
  local saved_name = region_mem_get("export_region_name")
  local saved_start = tonumber(region_mem_get("export_region_start"))
  export_regions = {}
  local _, marker_count, region_count = r.CountProjectMarkers(0)
  local count = (marker_count or 0) + (region_count or 0)
  for i = 0, count - 1 do
    local retval, is_region, pos, ending, name, idx, region_color = r.EnumProjectMarkers3(0, i)
    if retval and retval > 0 and is_region then
      export_regions[#export_regions + 1] = {name=name or ("Regione " .. tostring(idx)), start=pos, ending=ending, marker_index=idx, color=region_color or 0}
    end
  end
  table.sort(export_regions, function(a,b) return a.start < b.start end)
  if rpp ~= "" then
    local f = io.open(rpp, "rb")
    if f then
      for line in f:lines() do
        if line:match("^%s*MARKER%s") then
          local id, pos = line:match("^%s*MARKER%s+(%d+)%s+([^%s]+)")
          local guid = line:match("({[%x%-]+})")
          if id and pos and guid then
            for _, region in ipairs(export_regions) do
              if tonumber(id) == tonumber(region.marker_index) and math.abs((tonumber(pos) or -1) - region.start) < 0.000001 then
                region.guid = guid
                break
              end
            end
          end
        end
      end
      f:close()
    end
  end
  local chosen
  if previous then
    for i, region in ipairs(export_regions) do
      if (previous.guid and region.guid == previous.guid)
          or (not previous.guid and region.marker_index == previous.marker_index and math.abs(region.start-previous.start)<0.000001) then
        chosen = i
        break
      end
    end
  end
  if not chosen and saved_guid ~= "" then
    for i, region in ipairs(export_regions) do
      if region.guid == saved_guid then chosen = i; break end
    end
  end
  if not chosen and saved_name ~= "" and saved_start then
    for i, region in ipairs(export_regions) do
      if region.name == saved_name and math.abs(region.start-saved_start)<0.000001 then chosen = i; break end
    end
  end
  if not chosen then
    local cursor = r.GetCursorPosition()
    for i, region in ipairs(export_regions) do
      if cursor >= region.start and cursor <= region.ending then chosen = i; break end
    end
  end
  export_region_index = chosen or math.min(export_region_index, math.max(1, #export_regions))
end

local last_reaper_cursor, last_ui_selected_idx
local last_loop_start, last_loop_end
local function selected_region_from_reaper_ui()
  if not (r.GetNumRegionsOrMarkers and r.GetRegionOrMarker and r.GetRegionOrMarkerInfo_Value) then return nil end
  local found
  local count = r.GetNumRegionsOrMarkers(0) or 0
  for i = 0, count - 1 do
    local marker = r.GetRegionOrMarker(0, i, "")
    if marker and (r.GetRegionOrMarkerInfo_Value(0, marker, "B_ISREGION") or 0) > 0.5
        and (r.GetRegionOrMarkerInfo_Value(0, marker, "B_UISEL") or 0) > 0.5 then
      local idx = r.GetRegionOrMarkerInfo_Value(0, marker, "I_NUMBER")
      idx = idx and math.floor(idx + 0.5) or nil
      if idx then
        if found then return nil end -- Se ne sono selezionate più di una, usa time selection/cursore come criterio.
        found = idx
      end
    end
  end
  return found
end

local function sync_export_region_to_reaper()
  if #export_regions == 0 then return end
  local target
  local ui_selected_idx = selected_region_from_reaper_ui()
  local ui_changed = ui_selected_idx ~= last_ui_selected_idx
  last_ui_selected_idx = ui_selected_idx
  local loop_start, loop_end
  if r.GetSet_LoopTimeRange2 then
    local ok, a, b = pcall(r.GetSet_LoopTimeRange2, 0, false, false, 0, 0, false)
    if ok then loop_start, loop_end = a, b end
  elseif r.GetSet_LoopTimeRange then
    local ok, a, b = pcall(r.GetSet_LoopTimeRange, false, false, 0, 0, false)
    if ok then loop_start, loop_end = a, b end
  end
  if loop_start and loop_end and (last_loop_start == nil or math.abs(loop_start-last_loop_start)>0.00001 or math.abs(loop_end-last_loop_end)>0.00001) then
    last_loop_start, last_loop_end = loop_start, loop_end
    for i, region in ipairs(export_regions) do
      if math.abs(loop_start-region.start)<0.00001 and math.abs(loop_end-region.ending)<0.00001 then target=i; break end
    end
  end
  local cursor = r.GetCursorPosition()
  if last_reaper_cursor == nil or math.abs(cursor-last_reaper_cursor) > 0.00001 then
    last_reaper_cursor = cursor
    if r.GetLastMarkerAndCurRegion then
      local ok, _, region_idx = pcall(r.GetLastMarkerAndCurRegion, 0, cursor)
      if ok and region_idx and region_idx >= 0 then
        for i, region in ipairs(export_regions) do
          if region.marker_index == region_idx then target=i; break end
        end
      end
    end
  end
  if ui_changed and ui_selected_idx then
    for i, region in ipairs(export_regions) do
      if region.marker_index == ui_selected_idx then target=i; break end
    end
  end
  if target and target ~= export_region_index then
    export_region_index = target
    local selected = export_regions[target]
    summary, summary_error, completed_zip = nil, nil, nil
    region_mem_set("export_region_guid", selected.guid or "")
    region_mem_set("export_region_name", selected.name or "")
    region_mem_set("export_region_start", tostring(selected.start))
    status_text = "Regione selezionata in REAPER: " .. selected.name
    status_kind = "info"
  end
end

local function sync_import_region_to_reaper()
  if #import_regions == 0 then return end
  local target
  local ui_selected_idx = selected_region_from_reaper_ui()
  local ui_changed = ui_selected_idx ~= import_last_ui_selected_idx
  import_last_ui_selected_idx = ui_selected_idx
  local loop_start, loop_end
  if r.GetSet_LoopTimeRange2 then
    local ok, a, b = pcall(r.GetSet_LoopTimeRange2, 0, false, false, 0, 0, false)
    if ok then loop_start, loop_end = a, b end
  elseif r.GetSet_LoopTimeRange then
    local ok, a, b = pcall(r.GetSet_LoopTimeRange, false, false, 0, 0, false)
    if ok then loop_start, loop_end = a, b end
  end
  if loop_start and loop_end and (import_last_loop_start == nil or math.abs(loop_start-import_last_loop_start)>0.00001 or math.abs(loop_end-import_last_loop_end)>0.00001) then
    import_last_loop_start, import_last_loop_end = loop_start, loop_end
    for i, region in ipairs(import_regions) do
      if math.abs(loop_start-region.start)<0.00001 and math.abs(loop_end-region.ending)<0.00001 then target=i; break end
    end
  end
  local cursor = r.GetCursorPosition()
  if import_last_reaper_cursor == nil or math.abs(cursor-import_last_reaper_cursor)>0.00001 then
    import_last_reaper_cursor = cursor
    if r.GetLastMarkerAndCurRegion then
      local ok, _, region_idx = pcall(r.GetLastMarkerAndCurRegion, 0, cursor)
      if ok and region_idx and region_idx >= 0 then
        for i, region in ipairs(import_regions) do
          if region.marker_index == region_idx then target=i; break end
        end
      end
    end
  end
  if ui_changed and ui_selected_idx then
    for i, region in ipairs(import_regions) do
      if region.marker_index == ui_selected_idx then target=i; break end
    end
  end
  if target and target ~= import_region_index then
    import_region_index = target
    import_region_manual = false
    import_plan = nil
    local selected = import_regions[target]
    import_status_text = "Regione selezionata in REAPER: " .. selected.name .. ". Ricontrolla la consegna."
    import_status_kind = "info"
  end
end

local function choose_import_delivery()
  -- Il menu si apre a gfx.x/gfx.y: lo si mette subito sotto il pulsante «Scegli consegna…».
  for _, b in ipairs(buttons) do
    if b.id=="delivery" then gfx.x,gfx.y=math.floor(b.x),math.floor(b.y+b.h+2) end
  end
  local choice=gfx.showmenu("ZIP di ritorno|Cartella con consegna.json")
  if choice==0 then return end
  local ok,selected
  if choice==1 then
    ok,selected=r.GetUserFileName(1,"Scegli lo ZIP di ritorno","", "ZIP di ritorno|*.zip")
  elseif choice==2 then
    ok,selected=r.GetUserFileName(3,"Scegli la cartella che contiene consegna.json",import_delivery,"")
  end
  if not ok then return end
  if not selected or selected=="" then
    import_status_text,import_status_kind="Selezione annullata.","info"
    return
  end
  selected=selected:gsub("[/\\]+$","")
  if selected:lower():match("%.zip$") then
    if not r.file_exists(selected) then
      import_status_text,import_status_kind="Lo ZIP selezionato non esiste o non è leggibile.","error"
      return
    end
  elseif r.file_exists(join(selected,"manifest.json")) and not r.file_exists(join(selected,"consegna.json")) then
    import_status_text,import_status_kind="Questa è la cartella del pacchetto di partenza. Scegli lo ZIP di ritorno oppure la cartella con consegna.json.","error"
    return
  elseif not r.file_exists(join(selected,"consegna.json")) then
    import_status_text,import_status_kind="Scegli uno ZIP di ritorno oppure una cartella che contenga consegna.json e i WAV.","error"
    return
  end
  import_delivery=selected
  r.SetExtState(SECTION,"import_consegna",import_delivery,true)
  import_plan=nil
  local kind=selected:lower():match("%.zip$") and "ZIP di ritorno" or "Cartella consegna"
  import_status_text,import_status_kind=kind.." selezionata. Premi Controlla consegna.","info"
end

local function choose_import_zip()
  local ok,selected = r.GetUserFileNameForRead(import_zip,"Scegli il pacchetto di partenza inviato al doppiatore","zip")
  if ok and selected and selected ~= "" then
    import_zip=selected
    r.SetExtState(SECTION,"import_zip",import_zip,true)
    import_plan=nil
    import_status_text,import_status_kind="Pacchetto di partenza selezionato.","info"
  end
end

start_import_preflight = function()
  import_plan=nil
  refresh_project_info()
  refresh_import_regions()
  if rpp == "" then import_status_text,import_status_kind="Salva prima il progetto REAPER.","error"; return end
  if not python then import_status_text,import_status_kind="Non trovo Python 3.","error"; return end
  local preflight_script=join(script_dir,"zp_remote_preflight.py")
  if not r.file_exists(preflight_script) then import_status_text,import_status_kind="Non trovo zp_remote_preflight.py accanto all’azione.","error"; return end
  if import_delivery == "" then import_status_text,import_status_kind="Scegli lo ZIP di ritorno o la cartella estratta.","error"; return end
  local region=import_regions[import_region_index]
  local resource=r.GetResourcePath()
  local preflight_dir=join(resource,"ZP Remote/Preflight")
  r.RecursiveCreateDirectory(preflight_dir,0)
  local nonce=r.genGuid(""):gsub("[^%x]","")
  import_plan_path=join(preflight_dir,"piano_"..nonce..".json")
  import_status_file=join(preflight_dir,"stato_"..nonce..".json")
  os.remove(import_plan_path); os.remove(import_status_file)
  local args={quote(preflight_script),"--consegna",quote(import_delivery),"--progetto",quote(rpp),"--output",quote(import_plan_path),"--status-file",quote(import_status_file),"--allow-unanchored"}
  if import_zip ~= "" then
    args[#args+1]="--pacchetto"
    args[#args+1]=quote(import_zip)
  end
  if region then
    args[#args+1]=region.guid and "--region-guid" or "--region-name"
    args[#args+1]=quote(region.guid or region.name)
  end
  local selected=r.GetSelectedMediaItem(0,0)
  if selected then
    local take=r.GetActiveTake(selected)
    local source=take and r.GetMediaItemTake_Source(take)
    local kind=source and r.GetMediaSourceType(source,"") or ""
    args[#args+1]="--selected-item-type"
    args[#args+1]=quote(kind)
    if kind=="VIDEO" then
      local media=r.GetMediaSourceFileName(source,"")
      args[#args+1]="--selected-item-start"
      args[#args+1]=tostring(r.GetMediaItemInfo_Value(selected,"D_POSITION"))
      args[#args+1]="--selected-item-file"
      args[#args+1]=quote(media)
    end
  end
  r.ExecProcess(command(args),-1)
  import_plan=nil
  import_busy=true
  import_started_at=os.time()
  import_status_text="Controllo consegna, ZIP, WAV e regione in corso…"
  import_status_kind="working"
end

local function poll_import_preflight()
  if not import_busy or not import_status_file then return end
  local result=read_json(import_status_file)
  if result and result.stato == "in_corso" then return end
  if result and result.stato == "completato" then
    import_busy=false
    import_plan=read_json(import_plan_path)
    if import_plan then
      local c=import_plan.counts or {}
      import_status_text=("Controllo completato · %s WAV · %s item · %s personaggi · regione %s"):format(c.files or 0,c.items or 0,(function() local n=0; for _ in pairs(c.characters or {}) do n=n+1 end; return n end)(),import_plan.region and import_plan.region.name or "")
      import_status_kind="ok"
      local placement=import_plan.placement
      if placement and placement.mode=="cursor" then
        import_status_text="Prima take al cursore, su nuove tracce. "..placement.reason.."."
      end
      if result.warnings and #result.warnings>0 then import_status_text=import_status_text..(" · %d avvisi"):format(#result.warnings) end
    else import_status_text,import_status_kind="Il preflight non ha prodotto il piano d’importazione.","error" end
    os.remove(import_status_file)
  elseif result and result.stato == "errore" then
    import_busy=false
    import_status_text=tostring(result.messaggio or "Controllo non riuscito."):gsub("\n"," ")
    import_status_kind="error"
    os.remove(import_status_file)
  elseif os.time()-(import_started_at or os.time()) > 120 then
    import_busy=false
    import_status_text="Il controllo non ha risposto. Verifica Python e riprova."
    import_status_kind="error"
    os.remove(import_status_file)
  end
end

local function run_import()
  if import_busy or not import_plan then return end
  refresh_project_info()
  if rpp == "" or r.IsProjectDirty(0)>0 then
    import_status_text="Salva il progetto e rifai il controllo prima di importare."
    import_status_kind="info"
    import_plan=nil
    return
  end
  local importer_path=join(script_dir,"zp_remote_importer.lua")
  local imported,importer=pcall(dofile,importer_path)
  if not imported or type(importer)~="table" or type(importer.run)~="function" then
    import_status_text="Non riesco a caricare il modulo d’importazione: "..tostring(importer)
    import_status_kind="error"
    return
  end
  import_busy=true
  import_status_kind="working"
  local ok,result=importer.run({
    plan_path=import_plan_path,
    confirm=function(message)
      local placement=import_plan.placement
      return not placement or placement.mode~="cursor" or r.MB(message,"ZP Remote — importa al cursore",1)==1
    end,
    onProgress=function(message)
      import_status_text=tostring(message):gsub("\n"," · ")
      buttons={}
      gfx.set(0,0,0,1); gfx.rect(0,0,gfx.w,gfx.h,1); rect(0,0,gfx.w,gfx.h,C.bg)
      rect(0,0,gfx.w,74,C.panel); label(28,12,"ZP REMOTE",C.accent,"Arial",15); label(28,35,"Importa consegna",C.text,"Arial",25)
      rect(20,204,720,284,C.panel,7)
      label(38,228,"IMPORTAZIONE IN CORSO",C.sub,"Arial",14)
      wrapped_label(38,270,import_status_text,C.text,"Arial",17,670,7)
      gfx.update()
    end
  })
  import_busy=false
  if not ok then
    import_status_text=tostring(result):gsub("\n"," · ")
    import_status_kind="error"
    import_plan=nil
  elseif result then
    import_status_text=tostring(result.message or "Importazione completata."):gsub("\n"," · ")
    import_status_kind="ok"
    import_plan=nil
  else
    import_status_text="Importazione annullata. Il progetto non è stato modificato."
    import_status_kind="info"
  end
end

local function focus_revealed_folder(directory, deadline)
  local folder_name = directory:match("([^/\\]+)$")
  if folder_name and r.JS_Window_FindTop and r.JS_Window_SetForeground then
    local hwnd = r.JS_Window_FindTop(folder_name, false)
    if hwnd then
      pcall(r.JS_Window_SetForeground, hwnd)
      return
    end
  end
  if r.time_precise and r.time_precise() < deadline then
    r.defer(function() focus_revealed_folder(directory, deadline) end)
  end
end

local function reveal_package(path)
  local osname = r.GetOS()
  local directory = path:match("^(.*)[/\\][^/\\]+$") or path
  local cmd
  if osname:match("^Win") then
    cmd = "explorer " .. quote(directory)
  elseif osname:find("OSX", 1, true) then
    -- open -R mostra la cartella che contiene lo ZIP; JS_ReaScriptAPI porta Finder davanti a REAPER.
    cmd = "/usr/bin/open -R " .. quote(path)
  else
    cmd = "xdg-open " .. quote(directory)
  end
  local result = r.ExecProcess(cmd, 3000)
  local exit_code = result and tonumber(result:match("^%s*(-?%d+)"))
  if exit_code and exit_code ~= 0 then
    status_text, status_kind = "Non riesco ad aprire la cartella del pacchetto: " .. directory, "error"
  else
    if osname:find("OSX", 1, true) and r.JS_Window_FindTop and r.JS_Window_SetForeground and r.time_precise then
      r.defer(function() focus_revealed_folder(directory, r.time_precise() + 2) end)
    end
    status_text, status_kind = "Cartella del pacchetto mostrata in Finder.", "ok"
  end
end

-- Palette ZP Remote ad alto contrasto. La scala aumenta insieme finestra, testi e controlli.
local UI_SCALE = 1.25
C = {bg={20,22,28}, panel={32,35,44}, panel_hi={42,46,58}, line={78,120,164}, text={244,246,250}, sub={182,190,206}, accent={176,88,54}, accent_hov={204,106,66}, green={84,210,142}, amber={250,214,124}, red={255,142,132}, error_panel={68,34,37}, help_panel={36,34,26}, help_line={146,122,68}, button={48,52,64}, button_hov={62,68,84}, button_border={112,124,148}, shadow={10,12,16}, accent_border={238,158,118}}
local function scaled(v) return v * UI_SCALE end
local function color(c) gfx.set(c[1]/255, c[2]/255, c[3]/255, 1) end
rect = function(x,y,w,h,c,round)
  x,y,w,h=scaled(x),scaled(y),scaled(w),scaled(h)
  color(c); if round and gfx.roundrect then gfx.roundrect(x,y,w,h,scaled(round),1) else gfx.rect(x,y,w,h,1) end
end
local function stroke_rect(x,y,w,h,c,round)
  x,y,w,h=scaled(x),scaled(y),scaled(w),scaled(h)
  color(c); if round and gfx.roundrect then gfx.roundrect(x,y,w,h,scaled(round),0) else gfx.rect(x,y,w,h,0) end
end
local function fit_text_scaled(s, max_px)
  s = tostring(s or "")
  if max_px <= 8 or gfx.measurestr(s) <= max_px then return s end
  local ell = "…"
  local ew = gfx.measurestr(ell)
  local out = ""
  for i = 1, #s do
    local ch = s:sub(i, i)
    local cand = out .. ch
    if gfx.measurestr(cand) + ew > max_px then break end
    out = cand
  end
  out = out:gsub("%s+$", "")
  return out == "" and ell or (out .. ell)
end
label = function(x,y,s,c,font,size,bold,max_w)
  color(c); gfx.setfont(1, font or "Arial", scaled(size or 15), bold and "b" or "")
  local txt = max_w and fit_text_scaled(s, scaled(max_w)) or tostring(s or "")
  gfx.x,gfx.y=scaled(x),scaled(y); gfx.drawstr(txt)
end
wrapped_label = function(x,y,s,c,font,size,width,max_lines,line_step)
  color(c); gfx.setfont(1, font or "Arial", scaled(size or 14))
  local lines, line = {}, ""
  for word in tostring(s or ""):gmatch("%S+") do
    local candidate = line == "" and word or (line .. " " .. word)
    if line ~= "" and gfx.measurestr(candidate) > scaled(width) then lines[#lines+1]=line; line=word else line=candidate end
  end
  if line ~= "" then lines[#lines+1]=line end
  local step = line_step or (size and math.floor(size * 1.32) or 19)
  local lim = max_lines or #lines
  for i=1, math.min(#lines, lim) do
    local ln = (i == lim and #lines > lim) and fit_text_scaled(lines[i] .. " " .. lines[i+1], scaled(width)) or lines[i]
    gfx.x,gfx.y=scaled(x),scaled(y+(i-1)*step); gfx.drawstr(ln)
  end
end
local function folder_label(path, max_w)
  local max_width = scaled(max_w or 470)
  gfx.setfont(1, "Arial", scaled(14))
  path = tostring(path or "")
  if gfx.measurestr(path) <= max_width then return path end
  local tail = path:match("([^/\\]+)$") or path
  return fit_text_scaled("…/" .. tail, max_width)
end
buttons = {}
local mouse_was_down = false
local function button(id, text, x,y,w,h, primary, disabled, help_txt)
  local sx,sy,sw,sh = scaled(x),scaled(y),scaled(w),scaled(h)
  local hov = (gfx.mouse_x >= sx and gfx.mouse_x <= sx+sw and gfx.mouse_y >= sy and gfx.mouse_y <= sy+sh)
  if hov and help_txt and help_txt ~= "" then hover_help = help_txt end
  local fill = primary and (hov and not disabled and C.accent_hov or C.accent) or (hov and not disabled and C.button_hov or C.button)
  local edge = primary and C.accent_border or (hov and not disabled and C.line or C.button_border)
  if disabled then fill,edge = {40,42,50},{68,72,82} end
  rect(x,y+2,w,h,C.shadow,6)
  rect(x,y,w,h,fill,6)
  stroke_rect(x,y,w,h,edge,6)
  gfx.setfont(1, "Arial", scaled(14), primary and "b" or "")
  local fit = fit_text_scaled(text, scaled(w - 14))
  local tw, th = gfx.measurestr(fit)
  color(disabled and {124,132,148} or C.text)
  gfx.x = sx + math.floor((sw - tw) * 0.5)
  gfx.y = sy + math.floor((sh - th) * 0.5)
  gfx.drawstr(fit)
  buttons[#buttons+1] = {id=id,x=sx,y=sy,w=sw,h=sh,disabled=disabled}
end
local function click(id)
  if gfx.mouse_cap & 1 == 0 or mouse_was_down then return false end
  for _, b in ipairs(buttons) do
    if b.id == id and not b.disabled and gfx.mouse_x >= b.x and gfx.mouse_x <= b.x+b.w and gfx.mouse_y >= b.y and gfx.mouse_y <= b.y+b.h then return true end
  end
  return false
end

refresh_export_regions()
gfx.init(TITLE, math.floor(760*UI_SCALE), math.floor(600*UI_SCALE), 0)
local header_icon = gfx.loadimg(0, join(join(script_dir, "assets"), "zp_remote_pacchetto.png"))
local header_icon_width, header_icon_height = 0, 0
if header_icon >= 0 then
  header_icon_width, header_icon_height = gfx.getimgdim(header_icon)
end
local has_header_icon = header_icon_width > 0 and header_icon_height > 0
gfx.setfont(1, "Arial", scaled(15))
local function frame()
  hover_help = nil
  poll_export()
  poll_import_preflight()
  if not busy and not pending_save_action then
    if view == "export" then sync_export_region_to_reaper()
    elseif not import_busy then sync_import_region_to_reaper() end
  end
  if busy then
    local now = r.time_precise and r.time_precise() or os.time()
    local elapsed = math.max(0, math.floor(now - (started_precise or started_at or now)))
    local hours = math.floor(elapsed / 3600)
    local minutes = math.floor((elapsed % 3600) / 60)
    local seconds = elapsed % 60
    local timer = hours > 0 and ("%d:%02d:%02d"):format(hours, minutes, seconds) or ("%02d:%02d"):format(minutes, seconds)
    local dots = string.rep("·", math.floor(now * 2) % 4)
    local activity = export_running and "Sto preparando video, audio guida e ZIP" or "Avvio dell'esportatore"
    status_text = activity .. dots .. " · tempo trascorso " .. timer .. ". L'attesa varia con durata e peso del video."
    status_kind = "working"
  end
  buttons = {}
  gfx.set(0,0,0,1); gfx.rect(0,0,gfx.w,gfx.h,1)
  rect(0,0,760,600,C.bg)

  -- Testata pulita (y = 0..68)
  rect(0,0,760,68,C.panel)
  rect(0,68,760,1,C.button_border)
  local title_x = 22
  if has_header_icon then
    gfx.blit(header_icon, 1, 0, 0, 0, header_icon_width, header_icon_height,
      scaled(20), scaled(14), scaled(40), scaled(40))
    title_x = 70
  end
  label(title_x,12,"ZP REMOTE",C.accent_border,"Arial",12,true)
  label(title_x,28,view == "export" and "Esporta progetto" or "Importa consegna",C.text,"Arial",21,true,310)
  button("tab_export","Esporta",396,17,96,34,view == "export",busy or import_busy,"Modalita' Esporta: crea lo ZIP con video, audio guida, battute e anelli da inviare.")
  button("tab_import","Importa",500,17,96,34,view == "import",busy or import_busy,"Modalita' Importa: controlla lo ZIP o la cartella ricevuta e importa le take nel progetto.")
  button("help","?",606,17,38,34,false,busy or import_busy,"Apre la guida passo-passo di ZP Remote.")
  button("close","Chiudi",652,17,86,34,false,busy or import_busy,"Chiude la finestra ZP Remote (tasto Esc).")

  -- Fascia Progetto e stato ID (y = 76..126)
  local id = project_identity()
  label(24,80,project_name,C.text,"Arial",18,true,500)
  label(24,104,view == "export" and "Video, battute e anelli per il doppiaggio remoto" or "Controlla una consegna di ritorno e importa le registrazioni",C.sub,"Arial",13,false,500)
  if id then
    rect(558,82,180,38,C.panel_hi,6)
    stroke_rect(558,82,180,38,C.green,6)
    label(572,88,"ID PROGETTO OK",C.green,"Arial",11,true)
    label(572,102,id,C.text,"Arial",10,false,154)
  else
    rect(558,82,180,38,C.help_panel,6)
    stroke_rect(558,82,180,38,C.amber,6)
    label(572,88,"ID DA ASSEGNARE",C.amber,"Arial",11,true)
    label(572,102,"Completa il Passaggio 1",C.sub,"Arial",11,false,154)
  end

  if view == "import" then
    -- Card 1: Consegna di ritorno
    rect(20,136,720,108,C.panel,7)
    stroke_rect(20,136,720,108,C.button_border,7)
    label(36,146,"1 · FILE DI CONSEGNA",C.amber,"Arial",12,true)
    local delivery_label = "Nessun file scelto (ZIP di ritorno o cartella con consegna.json)"
    if import_delivery ~= "" then
      local kind = import_delivery:lower():match("%.zip$") and "ZIP" or "Cartella"
      delivery_label = kind .. " · " .. folder_label(import_delivery, 470)
    end
    label(36,170,delivery_label,C.text,"Arial",14,false,488)
    button("delivery","Scegli consegna…",536,160,188,34,false,import_busy,"Scegli lo ZIP di ritorno ricevuto oppure la cartella estratta che contiene consegna.json.")
    local zip_lbl = "ZIP partenza (opz.): " .. (import_zip ~= "" and folder_label(import_zip, 330) or "non selezionato")
    label(36,208,zip_lbl,C.sub,"Arial",13,false,488)
    button("package_zip","ZIP di partenza…",536,200,188,34,false,import_busy,"Opzionale: serve solo se stai importando in una copia diversa del progetto originale.")

    -- Card 2: Regione e anteprima
    rect(20,256,720,200,C.panel,7)
    stroke_rect(20,256,720,200,C.button_border,7)
    label(36,268,"2 · REGIONE E ANTEPRIMA",C.amber,"Arial",12,true)
    local selected = import_regions[import_region_index]
    button("region_prev","‹",36,294,40,36,false,import_busy or #import_regions<2,"Passa alla regione precedente del progetto.")
    local region_text = selected and (selected.name .. ("  ·  %.2f – %.2f s"):format(selected.start, selected.ending)) or "Nessuna regione REAPER nel progetto"
    label(88,303,region_text,C.text,"Arial",16,true,572)
    button("region_next","›",682,294,40,36,false,import_busy or #import_regions<2,"Passa alla regione successiva del progetto.")
    if import_plan then
      local c = import_plan.counts or {}
      rect(36,342,688,100,C.bg,6)
      label(52,354,("Piano pronto: %s WAV  ·  %s item  ·  %s fuori traccia"):format(c.files or 0, c.items or 0, c.fuori_traccia or 0),C.green,"Arial",15,true,656)
      local chars={}; for name,n in pairs(c.characters or {}) do chars[#chars+1]=tostring(name).." ("..tostring(n)..")" end; table.sort(chars)
      wrapped_label(52,382,"Personaggi: "..(#chars>0 and table.concat(chars,", ") or "nessuno"),C.text,"Arial",14,656,2,20)
    elseif import_status_kind == "error" and import_status_text ~= "" then
      rect(36,342,688,100,C.error_panel,6)
      wrapped_label(52,356,import_status_text,C.red,"Arial",14,656,4,20)
    else
      rect(36,342,688,100,C.bg,6)
      label(52,360,"Seleziona uno ZIP di ritorno o una cartella con consegna.json.",C.sub,"Arial",14,false,656)
      label(52,386,"Nello stesso progetto i tempi BWF agganciano automaticamente le take alla regione.",C.sub,"Arial",13,false,656)
    end

    -- Riga azioni Importa (y = 468..512)
    if pending_save_action == "import_check" then
      button("save_continue","Salva progetto e controlla",20,468,290,42,true,import_busy,"Salva le modifiche al progetto REAPER e avvia subito il controllo consegna.")
      button("cancel_save","Annulla",320,468,120,42,false,import_busy,"Annulla il salvataggio e il controllo.")
    else
      button("import_check",import_busy and "Controllo in corso…" or "Controlla consegna",20,468,220,42,false,import_busy or import_delivery=="",
        import_delivery == "" and "Scegli prima uno ZIP o una cartella di consegna per abilitare il controllo." or "Verifica ZIP, WAV, personaggi e allineamento sulla regione scelta.")
    end
    local placement = import_plan and import_plan.placement
    local import_label = placement and placement.mode == "cursor" and "Importa al cursore" or "Importa nel progetto"
    button("import_run",import_label,484,468,256,42,true,import_busy or not import_plan,
      not import_plan and "Esegui prima «Controlla consegna» per creare il piano di importazione." or "Inserisce le take controllate sulle tracce del progetto REAPER.")
  else
    -- Card 1: Destinazione e poster (y = 136..226)
    rect(20,136,720,90,C.panel,7)
    stroke_rect(20,136,720,90,C.button_border,7)
    label(36,144,"1 · DESTINAZIONE E POSTER",C.amber,"Arial",12,true)
    label(36,166,folder_label(folder, 490),C.text,"Arial",14,false,496)
    button("browse","Scegli cartella…",554,154,170,32,false,busy,"Scegli la cartella locale dove salvare lo ZIP del pacchetto da caricare.")
    local poster_label = poster_jpg ~= "" and ("Poster JPG: " .. folder_label(poster_jpg, 360)) or "Poster: fotogramma video nella regione (vicino al cursore)"
    label(36,198,poster_label,C.sub,"Arial",13,false,458)
    button("poster_video","Da video",504,190,98,28,poster_jpg == "",busy,"Usa automaticamente un fotogramma del video nella regione come copertina del pacchetto.")
    button("poster_jpg","Scegli JPG…",610,190,114,28,poster_jpg ~= "",busy,"Scegli un'immagine JPG personalizzata (verra' adattata a 640×360).")

    -- Card 2: Identita' o Regione e Riepilogo (y = 236..456)
    local selected_region = export_regions[export_region_index]
    rect(20,236,720,220,C.panel,7)
    if selected_region and selected_region.color and selected_region.color ~= 0 and r.ColorFromNative then
      local cr,cg,cb = r.ColorFromNative(selected_region.color)
      stroke_rect(20,236,720,220,{cr,cg,cb},7)
      rect(22,238,5,216,{cr,cg,cb},3)
    else
      stroke_rect(20,236,720,220,C.button_border,7)
    end

    if recovery_mode then
      label(36,250,"PASSAGGIO 1 · RECUPERA L'ID DI UN PROGETTO ESISTENTE",C.amber,"Arial",12,true)
      label(36,278,"Incolla il valore project.guid dal file manifest.json del vecchio pacchetto:",C.text,"Arial",14)
      rect(36,306,688,38,input_focus and C.panel_hi or C.bg,6)
      stroke_rect(36,306,688,38,input_focus and C.amber or C.button_border,6)
      gfx.setfont(1, "Arial", scaled(15))
      if input_focus and recovery_select_all and recovery_value ~= "" then
        local sw = math.min(scaled(664), gfx.measurestr(recovery_value))
        gfx.set(0.22, 0.48, 0.90, 0.55)
        gfx.rect(scaled(46), scaled(313), sw + 6, scaled(24), 1)
      end
      label(48,315,recovery_value ~= "" and recovery_value or "{XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX}",
        recovery_value ~= "" and C.text or {120,128,144},"Arial",15,false,664)
      if input_focus and not recovery_select_all and math.floor((r.time_precise and r.time_precise() or os.time()) * 2) % 2 == 0 then
        local cur_s = recovery_value:sub(1, math.max(0, math.min(recovery_cursor - 1, #recovery_value)))
        local cw = gfx.measurestr(cur_s)
        color(C.amber)
        gfx.rect(scaled(48) + cw, scaled(313), 2, scaled(24), 1)
      end
      label(36,352,"Scorciatoie campo: Doppio clic o Ctrl/⌘+A seleziona tutto · Ctrl/⌘+C/X/V copia/taglia/incolla · Invio salva.",C.sub,"Arial",12)
      button("save_id","Salva ID",36,396,170,38,true,busy or pending_save_action ~= nil,"Collega questo ID al progetto REAPER e salva il file.")
      button("cancel_recovery","Indietro",218,396,140,38,false,busy,"Torna indietro senza modificare l'ID del progetto.")
    elseif not id then
      label(36,250,"PASSAGGIO 1 · ASSEGNA UN'IDENTITÀ AL PROGETTO",C.amber,"Arial",12,true)
      label(36,284,"Questo progetto non ha ancora un ID ZP Remote.",C.text,"Arial",17,true)
      wrapped_label(36,314,"Se e' un progetto nuovo, premi «Genera nuovo ID». Se hai gia' inviato un pacchetto a un doppiatore, premi «Ho gia' un ID» e incolla il project.guid dal manifest.json.",C.sub,"Arial",14,680,3,22)
      button("generate_id","Genera nuovo ID",36,394,200,40,true,busy or pending_save_action ~= nil,"Crea un nuovo ID univoco e lo salva dentro questo progetto REAPER.")
      button("recover_mode","Ho già un ID",248,394,180,40,false,busy or pending_save_action ~= nil,"Recupera l'ID di un pacchetto gia' condiviso per mantenere abbinate le consegne.")
    else
      label(36,248,"2 · REGIONE DA ESPORTARE" .. (summary and "  ·  CONTROLLO COMPLETATO" or ""),summary and C.green or C.amber,"Arial",12,true)
      local selected = export_regions[export_region_index]
      button("export_region_prev","‹",36,274,40,36,false,busy or #export_regions<2,"Passa alla regione precedente del progetto.")
      label(88,283,selected and (selected.name .. ("  ·  %.2f – %.2f s"):format(selected.start, selected.ending)) or "Nessuna regione REAPER nel progetto",C.text,"Arial",16,true,580)
      button("export_region_next","›",682,274,40,36,false,busy or #export_regions<2,"Passa alla regione successiva del progetto.")

      if summary then
        rect(36,324,688,116,C.bg,6)
        label(52,338,"Video: " .. tostring(summary.video) .. "  ·  " .. tostring(summary.durata_s) .. " secondi",C.text,"Arial",15,true,656)
        wrapped_label(52,366,"Personaggi: " .. table.concat(summary.personaggi or {}, ", "),C.text,"Arial",14,656,2,20)
        label(52,410,"Anelli: " .. tostring(summary.anelli_marker) .. "  ·  Battute: " .. tostring(summary.battute) .. "  ·  Note: " .. tostring(summary.note),C.sub,"Arial",13,false,656)
      elseif summary_error then
        rect(36,324,688,116,C.error_panel,6)
        wrapped_label(52,340,summary_error,C.red,"Arial",14,656,4,21)
      else
        rect(36,324,688,116,C.bg,6)
        label(52,352,"L'esportazione include solo il video, la guida audio e le battute dentro questa regione.",C.sub,"Arial",14,false,656)
        label(52,380,"Premi «2. Controlla» qui sotto per verificare che sia tutto pronto prima di creare lo ZIP.",C.text,"Arial",14,false,656)
      end
    end

    -- Riga azioni Esporta (y = 468..512)
    if pending_save_action then
      local save_label = pending_save_action == "generate" and "Salva progetto e genera ID"
        or pending_save_action == "recover" and "Salva progetto e collega ID"
        or pending_save_action == "export" and "Salva progetto e crea pacchetto"
        or "Salva progetto e continua"
      button("save_continue",save_label,20,468,330,42,true,busy,"Salva le modifiche al progetto REAPER e prosegue automaticamente.")
      button("cancel_save","Annulla",362,468,120,42,false,busy,"Annulla l'operazione in attesa di salvataggio.")
    else
      button("check","2. Controlla",20,468,196,42,false,busy or not id,
        not id and "Completa prima il Passaggio 1 (assegna o recupera l'ID del progetto)." or "Controlla regione, video, battute, anelli e dipendenze Python/FFmpeg.")
      if completed_zip then
        button("open","4. Apri cartella ZIP",484,468,256,42,true,busy,"Mostra lo ZIP creato nel gestore file per caricarlo e incollare il link su dubbertools.com.")
      else
        button("create",busy and "Preparazione in corso…" or "3. Crea pacchetto ZIP",484,468,256,42,true,busy or not summary or not id,
          (not id) and "Assegna prima un ID al progetto." or ((not summary) and "Premi prima «2. Controlla» per abilitare la creazione dello ZIP." or "Esporta video, guida audio, battute e anelli nello ZIP pronto per dubbertools.com."))
      end
    end
  end

  -- Barra inferiore Aiuto / Stato (y = 524..586)
  local show_help = (hover_help ~= nil and hover_help ~= "")
  local cur_stat_text = (view == "import") and import_status_text or status_text
  local cur_stat_kind = (view == "import") and import_status_kind or status_kind
  local bar_bg = show_help and C.help_panel or ((cur_stat_kind == "error") and C.error_panel or C.panel)
  local bar_edge = show_help and C.help_line or ((cur_stat_kind == "error") and C.red or ((cur_stat_kind == "ok") and C.green or C.button_border))
  rect(20,524,720,62,bar_bg,6)
  stroke_rect(20,524,720,62,bar_edge,6)
  if show_help then
    label(34,532,"AIUTO",C.amber,"Arial",11,true)
    wrapped_label(34,548,hover_help,C.amber,"Arial",13,692,2,17)
  else
    local tag = cur_stat_kind == "error" and "ERRORE" or (cur_stat_kind == "ok" and "PRONTO" or (cur_stat_kind == "working" and "IN CORSO" or "STATO"))
    local tag_col = cur_stat_kind == "error" and C.red or (cur_stat_kind == "ok" and C.green or C.sub)
    label(34,532,tag,tag_col,"Arial",11,true)
    wrapped_label(34,548,cur_stat_text,tag_col,"Arial",13,692,2,17)
  end
  gfx.update()

  local mouse_pressed = (gfx.mouse_cap & 1) ~= 0 and not mouse_was_down
  if recovery_mode and mouse_pressed and gfx.mouse_x >= scaled(36) and gfx.mouse_x <= scaled(724) and gfx.mouse_y >= scaled(306) and gfx.mouse_y <= scaled(344) then
    local now_t = r.time_precise and r.time_precise() or os.time()
    if (now_t - recovery_last_click) < 0.45 then
      recovery_select_all = (recovery_value ~= "")
      recovery_cursor = #recovery_value + 1
    else
      recovery_select_all = false
      gfx.setfont(1, "Arial", scaled(15))
      local tx = gfx.mouse_x - scaled(48)
      local best_p, best_d = 1, math.huge
      for p = 1, #recovery_value + 1 do
        local d = math.abs(tx - gfx.measurestr(recovery_value:sub(1, p - 1)))
        if d < best_d then best_d = d; best_p = p end
      end
      recovery_cursor = best_p
    end
    recovery_last_click = now_t
    input_focus = true
  elseif mouse_pressed then
    input_focus = false
    recovery_select_all = false
  end
  if click("tab_export") then view="export" end
  if click("tab_import") then view="import"; refresh_import_regions() end
  if click("help") then r.ShowMessageBox(HELP, "ZP Remote · Aiuto", 0) end
  if click("browse") then choose_folder() end
  if click("poster_jpg") then choose_poster_jpg() end
  if click("poster_video") then
    poster_jpg = ""
    status_text, status_kind = "Userò il fotogramma video nella regione, vicino al cursore REAPER, ritagliato a 640×360.", "info"
  end
  if click("delivery") then choose_import_delivery() end
  if click("package_zip") then choose_import_zip() end
  if click("region_prev") then import_region_index=math.max(1,import_region_index-1); import_region_manual=true; import_plan=nil; import_status_text="Regione cambiata: ricontrolla la consegna."; import_status_kind="info" end
  if click("region_next") then import_region_index=math.min(#import_regions,import_region_index+1); import_region_manual=true; import_plan=nil; import_status_text="Regione cambiata: ricontrolla la consegna."; import_status_kind="info" end
  if click("export_region_prev") then
    export_region_index=math.max(1,export_region_index-1); summary=nil; summary_error=nil; completed_zip=nil
    local selected=export_regions[export_region_index]
    if selected then region_mem_set("export_region_guid", selected.guid or ""); region_mem_set("export_region_name", selected.name or ""); region_mem_set("export_region_start", tostring(selected.start)) end
    status_text="Regione cambiata. Controlla di nuovo prima di creare il pacchetto."; status_kind="info"
  end
  if click("export_region_next") then
    export_region_index=math.min(#export_regions,export_region_index+1); summary=nil; summary_error=nil; completed_zip=nil
    local selected=export_regions[export_region_index]
    if selected then region_mem_set("export_region_guid", selected.guid or ""); region_mem_set("export_region_name", selected.name or ""); region_mem_set("export_region_start", tostring(selected.start)) end
    status_text="Regione cambiata. Controlla di nuovo prima di creare il pacchetto."; status_kind="info"
  end
  if click("import_check") then if not import_busy then if request_save("import_check") then start_import_preflight() end end end
  if click("import_run") then run_import() end
  if click("generate_id") then generate_identity() end
  if click("recover_mode") then recovery_mode, recovery_value, input_focus, recovery_cursor, recovery_select_all = true, "", true, 1, false end
  if click("save_id") then recover_identity() end
  if click("cancel_recovery") then recovery_mode, recovery_value, input_focus, recovery_cursor, recovery_select_all = false, "", false, 1, false end
  if click("check") then check_project() end
  if click("create") then start_export() end
  if click("open") and completed_zip then reveal_package(completed_zip) end
  if click("save_continue") then save_and_continue() end
  if click("cancel_save") then
    pending_save_action = nil
    status_text, status_kind = "Salvataggio annullato.", "info"
    if view=="import" then import_status_text,import_status_kind=status_text,status_kind end
  end
  if click("close") then gfx.quit(); return end
  local ch = gfx.getchar()
  if recovery_mode and input_focus and ch > 0 then
    local mod = ((gfx.mouse_cap & 4) ~= 0) or ((gfx.mouse_cap & 32) ~= 0)
    if ch == 13 then
      recover_identity()
    elseif ch == 1 or (mod and (ch == 97 or ch == 65)) then
      recovery_select_all = (recovery_value ~= "")
      recovery_cursor = #recovery_value + 1
    elseif ch == 3 or (mod and (ch == 99 or ch == 67)) then
      if recovery_value ~= "" then set_clip_text(recovery_value) end
    elseif ch == 24 or (mod and (ch == 120 or ch == 88)) then
      if recovery_value ~= "" then
        set_clip_text(recovery_value)
        recovery_value = ""
        recovery_cursor = 1
        recovery_select_all = false
      end
    elseif ch == 22 or (mod and (ch == 118 or ch == 86)) then
      local clip = get_clip_text():gsub("[%c%s\"]", "")
      if recovery_select_all then
        recovery_value = ""
        recovery_cursor = 1
        recovery_select_all = false
      end
      if clip ~= "" then
        recovery_value = (recovery_value:sub(1, recovery_cursor - 1) .. clip .. recovery_value:sub(recovery_cursor)):sub(1, 40)
        recovery_cursor = math.min(#recovery_value + 1, recovery_cursor + #clip)
      end
    elseif ch == 8 then
      if recovery_select_all then
        recovery_value = ""
        recovery_cursor = 1
        recovery_select_all = false
      elseif recovery_cursor > 1 then
        recovery_value = recovery_value:sub(1, recovery_cursor - 2) .. recovery_value:sub(recovery_cursor)
        recovery_cursor = recovery_cursor - 1
      end
    elseif ch == 6579564 or ch == 127 then
      if recovery_select_all then
        recovery_value = ""
        recovery_cursor = 1
        recovery_select_all = false
      elseif recovery_cursor <= #recovery_value then
        recovery_value = recovery_value:sub(1, recovery_cursor - 1) .. recovery_value:sub(recovery_cursor + 1)
      end
    elseif ch == 1818584692 then
      recovery_cursor = recovery_select_all and 1 or math.max(1, recovery_cursor - 1)
      recovery_select_all = false
    elseif ch == 1919379572 then
      recovery_cursor = recovery_select_all and (#recovery_value + 1) or math.min(#recovery_value + 1, recovery_cursor + 1)
      recovery_select_all = false
    elseif ch == 1752132965 then
      recovery_cursor = 1
      recovery_select_all = false
    elseif ch == 6647396 then
      recovery_cursor = #recovery_value + 1
      recovery_select_all = false
    elseif not mod and ch >= 32 and ch <= 126 and #recovery_value < 40 then
      local char = string.char(ch)
      if char:match("[%x{}%-]") then
        if recovery_select_all then
          recovery_value = ""
          recovery_cursor = 1
          recovery_select_all = false
        end
        recovery_value = recovery_value:sub(1, recovery_cursor - 1) .. char .. recovery_value:sub(recovery_cursor)
        recovery_cursor = recovery_cursor + 1
      end
    end
  elseif ch == 27 or ch == -1 then
    gfx.quit(); return
  end
  mouse_was_down = (gfx.mouse_cap & 1) ~= 0
  r.defer(frame)
end
r.defer(frame)
