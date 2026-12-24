-- @noindex
-- ZP Suite by Paolo Balestri

--[[
  ZP Studio Suite for REAPER v1.0.6
  Script: Importa cartelle
  Autore: Paolo Balestri
  Distribuzione gratuita.

  Cosa fa:
  - chiede una cartella madre;
  - legge le sottocartelle dirette in ordine alfabetico naturale;
  - importa audio/video contenuti nelle sottocartelle su una traccia dedicata;
  - crea un marker col nome della sottocartella (Marker Lane 1 su REAPER 7.62+);
  - crea una regione col nome del file senza estensione (Region Lane 2 su REAPER 7.62+);
  - lascia al Gestore Progetto la preparazione Mixdown e i report di export.

  Non fa ancora render automatico.
]]

-- Zoom proporzionale (ZP_GfxScale.lua): finestra di partenza 860x620; ingrandendola cresce tutto insieme.
local gfx = gfx
do
  local zp_dir = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")
  local zp_chunk = loadfile(zp_dir .. package.config:sub(1, 1) .. "ZP_GfxScale.lua")
  if gfx and zp_chunk then
    ZP_GFX_SCALE_FN = function(w, h) return math.max(0.6, math.min(3.0, math.min(w / 860, h / 620))) end
    gfx = zp_chunk().wrap(gfx)
  end
end

local SCRIPT_TITLE = "ZP Studio Suite v1.0.6 - Import Cartelle"
local EXT_SECTION = "ZP_VoiceOverStudio_FolderVideoMixdown"
local MODE_IMPORT_AND_PREPARE = "import"
local MODE_PREPARE_EXISTING = "prepare_existing"
local VIDEO_TRACK_NAME = "MEDIA IMPORT"
local MIXDOWN_FOLDER_NAME = "Mixdown"
local COLOR_VIDEO = 0xE74C3C
local COLOR_REGION = reaper.ColorToNative(40, 170, 210) | 0x1000000
local COLOR_MARKER = reaper.ColorToNative(238, 116, 46) | 0x1000000
local DEFAULT_VIDEO_GAP = 30.0
local DEFAULT_FOLDER_GAP = 30.0
local MARKER_LANE_INDEX = 0 -- Ruler Lane 1 (0-based): marker di cartella
local REGION_LANE_INDEX = 1 -- Ruler Lane 2 (0-based): regioni dei singoli file
local PEAK_BUILD_MODE = "missing"
-- valori possibili:
-- "missing"  = consigliato, costruisce solo i peak mancanti
-- "selected" = ricostruisce i peak degli item importati
-- "all"      = fallback pesante, ricostruisce tutti i peak del progetto
local EPS = 0.000001
local sep = package.config:sub(1, 1)

local function script_dir()
  local source = debug.getinfo(1, "S").source:sub(2)
  return source:match("^(.*)[/\\]") or "."
end

local ZP_UI = dofile(script_dir() .. "/ZP_UI.lua")

local function trim(s)
  local out = (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return out
end

local function quote(path)
  return "'" .. tostring(path or ""):gsub("'", "'\\''") .. "'"
end

-- La scelta di piu' cartelle insieme (Cmd/Shift) c'e' solo nella finestra di macOS;
-- su Windows e Linux si aggiunge una cartella alla volta con + Aggiungi.
local IS_MAC_OS = ((reaper.GetOS and reaper.GetOS() or ""):match("OSX") or (reaper.GetOS and reaper.GetOS() or ""):match("macOS")) and true or false
local MULTI_HINT = IS_MAC_OS and "Cmd/Shift per piu' cartelle" or "+ Aggiungi per piu' cartelle"
local CHOOSE_STATUS = IS_MAC_OS
  and "Scegli una o piu' cartelle con audio/video (Cmd/Shift per selezione multipla, oppure + Aggiungi)."
  or "Scegli una cartella con audio/video; per aggiungerne altre usa + Aggiungi."

local function basename(path)
  return tostring(path or ""):match("[^/\\]+$") or tostring(path or "")
end

local function dirname(path)
  return tostring(path or ""):match("^(.*)[/\\][^/\\]+$") or ""
end

local function basename_without_ext(path)
  local name = basename(path)
  return name:gsub("%.[^%.]+$", "")
end

local function ext_lower(path)
  return (tostring(path or ""):match("%.([^%.\\/]+)$") or ""):lower()
end

local VIDEO_EXTENSIONS = {
  mp4 = true, mov = true, m4v = true, avi = true, mkv = true, webm = true
}

local AUDIO_EXTENSIONS = {
  wav = true, wave = true, mp3 = true, flac = true, aif = true, aiff = true,
  ogg = true, m4a = true, aac = true, opus = true, wma = true
}

local function is_importable_media(path)
  local ext = ext_lower(path)
  return VIDEO_EXTENSIONS[ext] == true or AUDIO_EXTENSIONS[ext] == true
end

local function file_exists(path)
  local f = io.open(path, "rb")
  if f then f:close() return true end
  return false
end

local function ensure_directory(path)
  if reaper.RecursiveCreateDirectory then
    reaper.RecursiveCreateDirectory(path, 0)
    return true
  end
  return false
end

local function copy_file(src, dst)
  if src == dst then return true end
  local input = io.open(src, "rb")
  if not input then return false, "Impossibile leggere: " .. src end
  local output = io.open(dst, "wb")
  if not output then
    input:close()
    return false, "Impossibile scrivere: " .. dst
  end
  while true do
    local block = input:read(1024 * 1024)
    if not block then break end
    output:write(block)
  end
  input:close()
  output:close()
  return true
end

local function project_file_path()
  local _, project_path = reaper.EnumProjects(-1, "")
  project_path = trim(project_path or "")
  if project_path == "" then return nil end
  return project_path
end

local function project_dir()
  local path = project_file_path()
  if not path then return nil end
  return dirname(path)
end

local function ensure_saved_project()
  local path = project_file_path()
  if path then return path, project_dir() end

  local choice = reaper.ShowMessageBox(
    "Per questa operazione occorre salvare il progetto.\n\nVuoi aprire Salva progetto con nome?",
    "ZP Studio Suite",
    4
  )
  if choice ~= 6 then return nil, nil, "Progetto non salvato." end

  reaper.Main_SaveProject(0, true)
  path = project_file_path()
  if not path then return nil, nil, "Salvataggio progetto annullato." end
  return path, project_dir()
end

local function safe_filename(name)
  name = trim(tostring(name or ""))
  if name == "" then name = "Senza nome" end
  name = name:gsub("[/\\:*?\"<>|]", "_"):gsub("%s+", " ")
  return name
end

local function unique_path(folder, src_path)
  local name = safe_filename(basename(src_path))
  local candidate = folder .. sep .. name
  if not file_exists(candidate) then return candidate end

  local stem = name:gsub("%.[^%.]+$", "")
  local ext = name:match("(%.[^%.]+)$") or ""
  local index = 2
  while true do
    candidate = folder .. sep .. stem .. "_" .. tostring(index) .. ext
    if not file_exists(candidate) then return candidate end
    index = index + 1
  end
end

local function normalize_path(path)
  return tostring(path or ""):gsub("\\", "/"):gsub("/+$", "")
end

local function path_is_inside(path, folder)
  local p = normalize_path(path)
  local f = normalize_path(folder)
  if p == "" or f == "" then return false end
  return p == f or p:sub(1, #f + 1) == f .. "/"
end

local function file_size(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local size = f:seek("end")
  f:close()
  return size
end

local function candidate_project_dirs(project_folder, media_dir)
  local dirs = {}
  local seen = {}
  local function add(dir)
    dir = tostring(dir or "")
    if dir == "" then return end
    local key = normalize_path(dir)
    if key ~= "" and not seen[key] then
      seen[key] = true
      dirs[#dirs + 1] = dir
    end
  end
  add(project_folder)
  add(media_dir)
  local media_parent = dirname(media_dir)
  if basename(media_parent) == "Media" then add(media_parent) end
  return dirs
end

local function find_existing_project_file(src_path, project_folder, media_dir)
  local wanted_name = safe_filename(basename(src_path))
  local src_size = file_size(src_path)
  local fallback = nil
  for _, dir in ipairs(candidate_project_dirs(project_folder, media_dir)) do
    local candidate = dir .. sep .. wanted_name
    if file_exists(candidate) then
      local candidate_size = file_size(candidate)
      if src_size and candidate_size == src_size then return candidate, true end
      fallback = fallback or candidate
    end
  end
  return fallback, false
end

local zp_choice_dialog

local function ask_project_file_policy(src_path, existing_path, same_size, copy_state)
  copy_state = copy_state or {}
  if copy_state.policy then return copy_state.policy end

  local size_note = same_size and "Dimensione uguale: sembra lo stesso file." or "Attenzione: dimensione diversa o non verificabile."
  local policy, apply_all = zp_choice_dialog({
    title = "ZP Studio Suite - File gia presente",
    heading = "Occhio: questo file sembra gia' nel progetto",
    message = "File: " .. basename(src_path) .. "\nTrovato in: " .. existing_path .. "\n" .. size_note .. "\nChe facciamo?",
    apply_all_label = "Applica a tutti",
    button_w = 132,
    buttons = {
      { label = "Usa questo", value = "use_existing", style = "play_select" },
      { label = "Sovrascrivi", value = "overwrite", style = "danger" },
      { label = "Tieni entrambi", value = "copy_new", style = "tab" },
      { label = "Annulla", value = "abort" },
    },
    cancel_value = "abort"
  })
  if apply_all and policy ~= "abort" then copy_state.policy = policy end
  return policy
end

local function resolve_project_copy(src_path, project_folder, media_dir, copy_state)
  if path_is_inside(src_path, project_folder) then return src_path, "already_in_project" end
  local existing, same_size = find_existing_project_file(src_path, project_folder, media_dir)
  if existing then
    local policy = ask_project_file_policy(src_path, existing, same_size, copy_state)
    if policy == "use_existing" then return existing, "used_existing" end
    if policy == "overwrite" then
      local ok, err = copy_file(src_path, existing)
      if not ok then return nil, err end
      return existing, "overwritten"
    end
    if policy == "copy_new" then
      ensure_directory(media_dir)
      local dst = unique_path(media_dir, src_path)
      local ok, err = copy_file(src_path, dst)
      if not ok then return nil, err end
      return dst, "copied_new"
    end
    return nil, "Operazione annullata."
  end
  ensure_directory(media_dir)
  local dst = unique_path(media_dir, src_path)
  local ok, err = copy_file(src_path, dst)
  if not ok then return nil, err end
  return dst, "copied"
end

local function draw_wrapped_text(text, x, y, max_w, line_h, max_lines)
  text = tostring(text or "")
  local lines = {}
  for paragraph in (text .. "\n"):gmatch("(.-)\n") do
    local current = ""
    for word in paragraph:gmatch("%S+") do
      local candidate = current == "" and word or (current .. " " .. word)
      if gfx.measurestr(candidate) <= max_w then
        current = candidate
      else
        if current ~= "" then lines[#lines + 1] = current end
        current = word
      end
    end
    if current ~= "" then lines[#lines + 1] = current end
    if paragraph == "" then lines[#lines + 1] = "" end
  end
  local count = math.min(#lines, max_lines or #lines)
  for i = 1, count do
    gfx.x = x
    gfx.y = y + (i - 1) * line_h
    gfx.drawstr(ZP_UI.fit_text(lines[i], max_w))
  end
end

zp_choice_dialog = function(opts)
  opts = opts or {}
  local buttons = opts.buttons or {}
  if #buttons == 0 then return opts.cancel_value or "abort", false end

  local lines = {}
  if opts.heading and opts.heading ~= "" then
    lines[#lines + 1] = tostring(opts.heading)
    lines[#lines + 1] = ""
  end
  if opts.message and opts.message ~= "" then
    lines[#lines + 1] = tostring(opts.message)
    lines[#lines + 1] = ""
  end

  lines[#lines + 1] = "Opzioni disponibili:"
  for i, btn in ipairs(buttons) do
    lines[#lines + 1] = tostring(i) .. " - " .. tostring(btn.label or btn.value or "Scelta")
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "Nella prossima casella inserisci solo il numero della scelta."

  reaper.ShowMessageBox(table.concat(lines, "\n"), opts.title or "ZP Studio Suite", 0)

  local ok, value = reaper.GetUserInputs(
    opts.title or "ZP Studio Suite",
    1,
    "Numero scelta 1-" .. tostring(#buttons) .. ":,extrawidth=260",
    "1"
  )
  if not ok then return opts.cancel_value or "abort", false end

  local index = tonumber((trim(value):match("%d+"))) or 0
  local button = buttons[index]
  if not button then
    reaper.ShowMessageBox("Scelta non valida. Operazione annullata.", opts.title or "ZP Studio Suite", 0)
    return opts.cancel_value or "abort", false
  end

  local result = button.value or (opts.cancel_value or "abort")
  local apply_all = false
  if opts.apply_all_label and result ~= (opts.cancel_value or "abort") then
    local apply = reaper.ShowMessageBox(
      tostring(opts.apply_all_label) .. "?",
      opts.title or "ZP Studio Suite",
      4
    )
    apply_all = apply == 6
  end
  return result, apply_all
end

local function unique_output_path(folder, base_name, extension, used_paths)
  extension = extension or ".wav"
  if extension:sub(1, 1) ~= "." then extension = "." .. extension end
  local stem = safe_filename(base_name):gsub("%.[^%.]+$", "")
  local candidate = folder .. sep .. stem .. extension
  local key = candidate:lower()
  if not used_paths[key] and not file_exists(candidate) then
    used_paths[key] = true
    return candidate
  end

  local index = 2
  while true do
    candidate = folder .. sep .. stem .. "_" .. tostring(index) .. extension
    key = candidate:lower()
    if not used_paths[key] and not file_exists(candidate) then
      used_paths[key] = true
      return candidate
    end
    index = index + 1
  end
end

local function natural_key(text)
  return tostring(text or ""):lower():gsub("%d+", function(d)
    return string.format("%012d", tonumber(d) or 0)
  end)
end

local function sort_by_natural_name(list)
  table.sort(list, function(a, b)
    return natural_key(basename(a)) < natural_key(basename(b))
  end)
end

local function scan_direct_subfolders(root)
  local folders = {}
  local cmd = "find " .. quote(root) .. " -mindepth 1 -maxdepth 1 -type d"
  local p = io.popen(cmd)
  if not p then return folders end
  for path in p:lines() do table.insert(folders, path) end
  p:close()
  sort_by_natural_name(folders)
  return folders
end

local function scan_media_files(folder)
  local media = {}
  local ignored = {}
  local cmd = "find " .. quote(folder) .. " -maxdepth 1 -type f"
  local p = io.popen(cmd)
  if not p then return media, ignored end
  for path in p:lines() do
    if is_importable_media(path) then
      table.insert(media, path)
    else
      table.insert(ignored, path)
    end
  end
  p:close()
  sort_by_natural_name(media)
  return media, ignored
end

local function native_track_color(color)
  local r = (color >> 16) & 0xFF
  local g = (color >> 8) & 0xFF
  local b = color & 0xFF
  return reaper.ColorToNative(r, g, b) | 0x1000000
end

local function set_track_color(track, color)
  reaper.SetTrackColor(track, native_track_color(color))
end

local function find_track_exact(name)
  for i = 0, reaper.CountTracks(0) - 1 do
    local track = reaper.GetTrack(0, i)
    local _, track_name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
    if track_name == name then return track end
  end
  return nil
end

local function get_or_create_video_track()
  local track = find_track_exact(VIDEO_TRACK_NAME)
  if track then return track end
  track = find_track_exact("VIDEO")
  if track then return track end
  reaper.InsertTrackAtIndex(0, true)
  track = reaper.GetTrack(0, 0)
  reaper.GetSetMediaTrackInfo_String(track, "P_NAME", VIDEO_TRACK_NAME, true)
  set_track_color(track, COLOR_VIDEO)
  return track
end

local function video_file_length(path)
  local source = reaper.PCM_Source_CreateFromFile(path)
  if not source then return nil end
  return reaper.GetMediaSourceLength(source)
end

local function next_free_video_position(track, desired_start, duration, gap)
  desired_start = math.max(0, desired_start or 0)
  duration = math.max(0, duration or 0)
  gap = math.max(0, gap or 0)
  if not track or duration <= 0 then return desired_start end

  local ranges = {}
  for i = 0, reaper.CountTrackMediaItems(track) - 1 do
    local item = reaper.GetTrackMediaItem(track, i)
    local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
    local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
    if len and len > 0 then table.insert(ranges, { start_pos = pos, end_pos = pos + len }) end
  end
  table.sort(ranges, function(a, b) return a.start_pos < b.start_pos end)

  local candidate = desired_start
  for _, range in ipairs(ranges) do
    if candidate + duration <= range.start_pos + EPS then return candidate end
    if candidate < range.end_pos and candidate + duration > range.start_pos then
      candidate = range.end_pos + gap
    end
  end
  return candidate
end

local function add_video_item(track, path, start_pos)
  local source = reaper.PCM_Source_CreateFromFile(path)
  if not source then return nil, "REAPER non riesce a caricare il file media: " .. path end

  local item = reaper.AddMediaItemToTrack(track)
  local take = reaper.AddTakeToMediaItem(item)
  reaper.SetMediaItemTake_Source(take, source)
  reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", basename_without_ext(path), true)
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", start_pos)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", reaper.GetMediaSourceLength(source))
  reaper.GetSetMediaItemInfo_String(item, "P_NAME", basename_without_ext(path), true)
  reaper.GetSetMediaItemInfo_String(item, "P_NOTES", "ZP Studio Suite folder batch media", true)
  return item
end

local function save_selected_items()
  local selected = {}
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do
    selected[#selected + 1] = reaper.GetSelectedMediaItem(0, i)
  end
  return selected
end

local function restore_selected_items(selected)
  reaper.Main_OnCommand(40289, 0) -- Item: Unselect all items
  for _, item in ipairs(selected or {}) do
    if reaper.ValidatePtr(item, "MediaItem*") then
      reaper.SetMediaItemSelected(item, true)
    end
  end
  reaper.UpdateArrange()
end

local function select_only_items(items)
  reaper.Main_OnCommand(40289, 0) -- Item: Unselect all items
  for _, item in ipairs(items or {}) do
    if reaper.ValidatePtr(item, "MediaItem*") then
      reaper.SetMediaItemSelected(item, true)
    end
  end
  reaper.UpdateArrange()
end

local function build_peaks_after_import(mode, imported_items)
  mode = mode or "missing"

  if mode == "selected" then
    if imported_items and #imported_items > 0 then
      local previous_selection = save_selected_items()
      select_only_items(imported_items)
      reaper.Main_OnCommand(40441, 0) -- Peaks: Rebuild peaks for selected items
      restore_selected_items(previous_selection)
    else
      reaper.Main_OnCommand(40047, 0) -- Peaks: Build any missing peaks
    end
  elseif mode == "all" then
    reaper.Main_OnCommand(40048, 0) -- Peaks: Rebuild all peaks
  else
    reaper.Main_OnCommand(40047, 0) -- Peaks: Build any missing peaks
  end

  reaper.UpdateArrange()
end

-- REAPER 7.62+: assegna marker cartella alla Lane 1 (0) e regioni file alla Lane 2 (1).
-- Safe fallback silenzioso su versioni di REAPER precedenti che non espongono GetRegionOrMarker.
local function set_marker_or_region_lane(isrgn, mr_id, target_pos, lane_zero_based)
  if not mr_id or mr_id < 0 then return end
  if not (reaper.GetRegionOrMarker and reaper.SetRegionOrMarkerInfo_Value) then return end
  local _, num_m, num_r = reaper.CountProjectMarkers(0)
  local total = (num_m or 0) + (num_r or 0)
  for i = total - 1, 0, -1 do
    local ok, cur_isrgn, pos, _, _, idx_num = reaper.EnumProjectMarkers3(0, i)
    if ok and cur_isrgn == isrgn and idx_num == mr_id and math.abs((pos or 0) - target_pos) < 0.005 then
      local ok_ptr, ptr = pcall(reaper.GetRegionOrMarker, 0, i, "")
      if not (ok_ptr and ptr) then
        ok_ptr, ptr = pcall(reaper.GetRegionOrMarker, 0, i)
      end
      if ok_ptr and ptr then
        pcall(reaper.SetRegionOrMarkerInfo_Value, 0, ptr, "I_LANENUMBER", lane_zero_based)
      end
      return
    end
  end
end

local function create_folder_marker(name, position)
  local mr_id = reaper.AddProjectMarker2(0, false, position, 0, name, -1, COLOR_MARKER)
  set_marker_or_region_lane(false, mr_id, position, MARKER_LANE_INDEX)
  return mr_id
end

local function create_item_region(name, start_pos, end_pos)
  if end_pos <= start_pos then return nil end
  local mr_id = reaper.AddProjectMarker2(0, true, start_pos, end_pos, name, -1, COLOR_REGION)
  set_marker_or_region_lane(true, mr_id, start_pos, REGION_LANE_INDEX)
  return mr_id
end

local function normalize_folder_path(path)
  local p = trim(path or "")
  if #p > 1 then p = p:gsub("[/\\]+$", "") end
  return p
end

local function dir_exists(path)
  path = normalize_folder_path(path)
  if path == "" then return false end
  if reaper.EnumerateSubdirectories then
    -- Su REAPER EnumerateSubdirectories/Files verifica l'esistenza senza aprire shell
    local f = io.open(path, "r")
    if f then f:close(); return true end
  end
  local p = io.popen("test -d " .. quote(path) .. " && printf 1 || printf 0", "r")
  if not p then return true end
  local out = p:read("*a") or ""
  p:close()
  return out == "1"
end

-- Le cartelle scelte appartengono al PROGETTO (ProjExtState), non a REAPER: un progetto nuovo parte vuoto
-- e non ripropone il lavoro precedente. Supporta piu' cartelle separate da newline.
local function project_roots_get()
  if reaper.GetExtState(EXT_SECTION, "last_root") ~= "" then reaper.DeleteExtState(EXT_SECTION, "last_root", true) end
  local ok, value = reaper.GetProjExtState(0, EXT_SECTION, "root_folder")
  local roots = {}
  if ok and ok > 0 and value and value ~= "" then
    for line in (value .. "\n"):gmatch("(.-)\n") do
      local p = normalize_folder_path(line)
      if p ~= "" then roots[#roots + 1] = p end
    end
  end
  return roots
end

local function project_roots_save(roots)
  local lines = {}
  for _, r in ipairs(roots or {}) do
    local p = normalize_folder_path(r)
    if p ~= "" then lines[#lines + 1] = p end
  end
  reaper.SetProjExtState(0, EXT_SECTION, "root_folder", table.concat(lines, "\n"))
end

local function select_folders_macos(last_dir)
  local loc_clause = ""
  if last_dir and last_dir ~= "" and dir_exists(last_dir) then
    local esc = last_dir:gsub("\\", "\\\\"):gsub('"', '\\"')
    loc_clause = ' default location (POSIX file "' .. esc .. '")'
  end
  local script = table.concat({
    'try',
    '  set chosen to choose folder with prompt "Scegli una o piu\' cartelle (Cmd o Shift per selezionarne piu\' di una)"' .. loc_clause .. ' with multiple selections allowed',
    '  set out to ""',
    '  repeat with f in chosen',
    '    set out to out & (POSIX path of f) & linefeed',
    '  end repeat',
    '  return out',
    'on error errMsg number errNum',
    '  if errNum is -128 then return ""',
    '  error errMsg number errNum',
    'end try'
  }, "\n")
  local p = io.popen("osascript -e " .. quote(script) .. " 2>/dev/null", "r")
  if not p then return nil end
  local raw = p:read("*a") or ""
  local ok_close = p:close()
  if not ok_close and raw == "" then return nil end
  local out = {}
  for line in (raw .. "\n"):gmatch("(.-)\n") do
    local f = normalize_folder_path(line)
    if f ~= "" then out[#out + 1] = f end
  end
  return out
end

local function select_root_folders(last_dir)
  local os_name = reaper.GetOS and reaper.GetOS() or ""
  if os_name:match("OSX") or os_name:match("macOS") then
    local chosen = select_folders_macos(last_dir)
    if chosen ~= nil then return chosen end
  end

  if reaper.JS_Dialog_BrowseForFolder then
    local ok, folder = reaper.JS_Dialog_BrowseForFolder("Scegli cartella con audio/video o cartella madre", last_dir or "")
    if ok and folder and trim(folder) ~= "" then return { normalize_folder_path(folder) } end
    return {}
  end

  local ok, path = reaper.GetUserFileNameForRead(last_dir or "", "Scegli un file dentro la cartella da importare", "")
  if not ok then return {} end
  local d = normalize_folder_path(dirname(trim(path)))
  return d ~= "" and { d } or {}
end

local function choose_workflow()
  return MODE_IMPORT_AND_PREPARE
end

local function get_settings()
  local ok, values = reaper.GetUserInputs(
    "Importa cartelle - ZP Studio Suite",
    3,
    "Pausa tra regioni/file (sec):,Pausa tra cartelle (sec):,Copia media nel progetto? 1 si 0 no:,extrawidth=620",
    tostring(DEFAULT_VIDEO_GAP) .. "," .. tostring(DEFAULT_FOLDER_GAP) .. ",0"
  )
  if not ok then return nil end
  local video_gap_txt, folder_gap_txt, copy_txt = values:match("^(.-),(.-),(.*)$")
  return {
    video_gap = tonumber(trim(video_gap_txt or "")) or DEFAULT_VIDEO_GAP,
    folder_gap = tonumber(trim(folder_gap_txt or "")) or DEFAULT_FOLDER_GAP,
    copy_files = trim(copy_txt or "") == "1",
    prepare_mixdown = false
  }
end

local function draw_import_icon(x, y, size)
  gfx.set(0.10, 0.42, 0.48, 1)
  gfx.rect(x, y, size, size, true)
  gfx.set(0.92, 0.88, 0.70, 1)
  gfx.rect(x + size * 0.28, y + size * 0.18, size * 0.30, size * 0.64, false)
  gfx.triangle(x + size * 0.60, y + size * 0.35, x + size * 0.60, y + size * 0.65, x + size * 0.84, y + size * 0.50, true)
end

local function point_in_rect(x, y, rx, ry, rw, rh)
  if ZP_UI and ZP_UI.point_in_rect then return ZP_UI.point_in_rect(x, y, rx, ry, rw, rh) end
  return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

local function fit_text(text, max_w)
  if ZP_UI and ZP_UI.fit_text then return ZP_UI.fit_text(text, max_w) end
  text = tostring(text or "")
  if gfx.measurestr(text) <= max_w then return text end
  local out = ""
  for i = 1, #text do
    local candidate = text:sub(1, i)
    if gfx.measurestr(candidate .. "...") > max_w then break end
    out = candidate
  end
  return out .. "..."
end

local function draw_panel(rect)
  gfx.set(0.10, 0.10, 0.14, 1)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
  gfx.set(0.32, 0.31, 0.42, 1)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, false)
end

local function draw_button(rect, label, active, enabled, clicked, style)
  if ZP_UI and ZP_UI.draw_button then
    return ZP_UI.draw_button(rect, label, active, enabled, clicked, style)
  end
  enabled = enabled ~= false
  local hover = enabled and point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h)
  gfx.set(active and 0.16 or hover and 0.24 or 0.13, active and 0.42 or hover and 0.32 or 0.13, active and 0.60 or hover and 0.44 or 0.19, enabled and 1 or 0.45)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
  gfx.set(0.42, 0.44, 0.56, 1)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, false)
  gfx.setfont(1, "Arial", 14)
  gfx.set(0.92, 0.91, 0.94, enabled and 1 or 0.45)
  gfx.x = rect.x + 10
  gfx.y = rect.y + 8
  gfx.drawstr(fit_text(label, rect.w - 20))
  return clicked and hover and enabled
end

local function draw_folder_choice_box(rect, roots, enabled)
  roots = roots or {}
  local has_path = #roots > 0
  gfx.set(has_path and 0.08 or 0.09, has_path and 0.14 or 0.10, has_path and 0.18 or 0.14, enabled and 1 or 0.45)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
  gfx.set(has_path and 0.30 or 0.24, has_path and 0.58 or 0.28, has_path and 0.64 or 0.38, enabled and 1 or 0.45)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, false)

  local title, subtitle
  if not has_path then
    title = "Nessuna cartella scelta"
    subtitle = IS_MAC_OS and "Premi Scegli (Cmd/Shift per piu' cartelle) oppure + Aggiungi" or "Premi Scegli, poi + Aggiungi per altre cartelle"
  elseif #roots == 1 then
    title = basename(roots[1])
    subtitle = dirname(roots[1])
  else
    local names = {}
    for _, r in ipairs(roots) do names[#names + 1] = basename(r) end
    title = string.format("%d cartelle scelte", #roots)
    subtitle = table.concat(names, ", ")
  end
  gfx.setfont(1, "Arial", 14, has_path and 'b' or nil)
  gfx.set(has_path and 0.90 or 0.62, has_path and 0.96 or 0.64, has_path and 0.96 or 0.72, enabled and 1 or 0.45)
  gfx.x = rect.x + 10
  gfx.y = rect.y + 6
  gfx.drawstr(fit_text(title, rect.w - 20))
  gfx.setfont(1, "Arial", 12)
  gfx.set(0.58, 0.72, 0.78, enabled and 0.95 or 0.38)
  gfx.x = rect.x + 10
  gfx.y = rect.y + 25
  gfx.drawstr(fit_text(subtitle, rect.w - 20))
end

local function open_suite_help(anchor)
  local help_path = script_dir() .. "/help/index.html"
  local suffix = anchor and anchor ~= "" and ("#" .. anchor) or ""
  local os_name = reaper.GetOS and reaper.GetOS() or ""
  if os_name:match("Win") then
    os.execute('start "" "' .. help_path:gsub('"', '\\"') .. suffix .. '"')
  elseif os_name:match("OSX") or os_name:match("macOS") then
    os.execute("open " .. quote(help_path .. suffix))
  else
    os.execute("xdg-open " .. quote(help_path .. suffix) .. " >/dev/null 2>&1 &")
  end
end

local function prepare_plan(root)
  local folders = scan_direct_subfolders(root)
  local plan = {}
  local ignored_count = 0

  local root_videos, root_ignored = scan_media_files(root)
  ignored_count = ignored_count + #root_ignored
  if #root_videos > 0 then
    table.insert(plan, {
      folder = root,
      folder_name = basename(root),
      videos = root_videos,
      is_root_folder = true
    })
  end

  for _, folder in ipairs(folders) do
    local videos, ignored = scan_media_files(folder)
    ignored_count = ignored_count + #ignored
    if #videos > 0 then
      table.insert(plan, {
        folder = folder,
        folder_name = basename(folder),
        videos = videos
      })
    end
  end
  return plan, ignored_count, #folders, #root_videos
end

local function prepare_plan_multi(roots)
  local combined_plan = {}
  local seen_folders = {}
  local total_ignored = 0
  local total_direct_folders = 0
  local total_root_videos = 0

  for _, root in ipairs(roots or {}) do
    local p_root = normalize_folder_path(root)
    if p_root ~= "" then
      local plan, ignored, direct_folders, root_videos = prepare_plan(p_root)
      total_ignored = total_ignored + (ignored or 0)
      total_direct_folders = total_direct_folders + (direct_folders or 0)
      total_root_videos = total_root_videos + (root_videos or 0)
      for _, entry in ipairs(plan or {}) do
        local key = normalize_folder_path(entry.folder)
        if not seen_folders[key] then
          seen_folders[key] = true
          combined_plan[#combined_plan + 1] = entry
        end
      end
    end
  end

  return combined_plan, total_ignored, total_direct_folders, total_root_videos
end

local function count_plan_videos(plan)
  local n = 0
  for _, entry in ipairs(plan or {}) do n = n + #(entry.videos or {}) end
  return n
end

local function open_import_window(on_finish)
  on_finish = on_finish or function() end

  if not gfx or not gfx.init or not ZP_UI then
    local workflow = choose_workflow()
    if not workflow then return nil end
    if workflow == MODE_PREPARE_EXISTING then
      on_finish({ workflow = workflow })
      return true
    end
    local prev = project_roots_get()
    local roots = select_root_folders(prev[#prev])
    if not roots or #roots == 0 then return nil end
    local settings = get_settings()
    if not settings then return nil end
    local plan, ignored_count, direct_folder_count, root_video_count = prepare_plan_multi(roots)
    on_finish({
      workflow = workflow,
      roots = roots,
      root = roots[1] or "",
      settings = settings,
      plan = plan,
      ignored_count = ignored_count,
      direct_folder_count = direct_folder_count,
      root_video_count = root_video_count
    })
    return true
  end

  local state = {
    workflow = MODE_IMPORT_AND_PREPARE,
    proj = reaper.EnumProjects(-1),   -- progetto di cui la finestra mostra le cartelle
    roots = project_roots_get(),
    video_gap = DEFAULT_VIDEO_GAP,
    folder_gap = DEFAULT_FOLDER_GAP,
    copy_files = true,
    prepare_mixdown = false,
    plan = nil,
    ignored_count = 0,
    direct_folder_count = 0,
    root_video_count = 0,
    status = CHOOSE_STATUS,
    result = nil,
    last_mouse_down = false
  }

  if #state.roots > 0 then
    state.plan, state.ignored_count, state.direct_folder_count, state.root_video_count = prepare_plan_multi(state.roots)
    state.status = string.format("Pronto: %d cartelle/sezioni con media, %d file.", #(state.plan or {}), count_plan_videos(state.plan or {}))
  end

  -- toolbar: icona accesa finche' la finestra e' aperta; un altro clic sull'icona la chiude (REAPER 7.03+)
  if reaper.set_action_options then reaper.set_action_options(1 | 4); reaper.atexit(function() reaper.set_action_options(8) end) end
  gfx.init("ZP Studio Suite v1.0.6 - Importa cartelle", 860, 620)
  gfx.setfont(1, "Arial", 15)

  local function refresh_plan()
    if #(state.roots or {}) == 0 then
      state.plan = nil
      state.ignored_count = 0
      state.direct_folder_count = 0
      state.root_video_count = 0
      state.status = CHOOSE_STATUS
      return
    end
    state.plan, state.ignored_count, state.direct_folder_count, state.root_video_count = prepare_plan_multi(state.roots)
    state.status = string.format("Pronto: %d cartelle/sezioni con media, %d file.", #(state.plan or {}), count_plan_videos(state.plan or {}))
  end

  local function merge_roots(existing, added)
    local out, seen = {}, {}
    for _, r in ipairs(existing or {}) do
      local p = normalize_folder_path(r)
      if p ~= "" and not seen[p] then seen[p] = true; out[#out + 1] = p end
    end
    for _, r in ipairs(added or {}) do
      local p = normalize_folder_path(r)
      if p ~= "" and not seen[p] then seen[p] = true; out[#out + 1] = p end
    end
    return out
  end

  local function choose_folders(append)
    local last_dir = state.roots[#state.roots]
    if last_dir and last_dir ~= "" then
      local parent = dirname(last_dir)
      if parent ~= "" then last_dir = parent end
    end
    local picked = select_root_folders(last_dir)
    if picked and #picked > 0 then
      if append then
        state.roots = merge_roots(state.roots, picked)
      else
        state.roots = merge_roots({}, picked)
      end
      refresh_plan()
    end
  end

  local function finish()
    if state.workflow == MODE_PREPARE_EXISTING then
      state.result = { workflow = MODE_PREPARE_EXISTING }
      return
    end
    if #(state.roots or {}) == 0 then
      state.status = "Scegli prima almeno una cartella da importare."
      return
    end
    if not state.plan then refresh_plan() end
    if #(state.plan or {}) == 0 then
      state.status = "Nessun file audio/video trovato nelle cartelle scelte o nelle loro sottocartelle dirette."
      return
    end
    state.result = {
      workflow = MODE_IMPORT_AND_PREPARE,
      roots = state.roots,
      root = state.roots[1] or "",
      settings = {
        video_gap = state.video_gap,
        folder_gap = state.folder_gap,
        copy_files = state.copy_files,
        prepare_mixdown = state.prepare_mixdown
      },
      plan = state.plan,
      ignored_count = state.ignored_count,
      direct_folder_count = state.direct_folder_count,
      root_video_count = state.root_video_count
    }
  end

  -- Pause in secondi: caselle numeriche pure (senza suffisso "s").
  -- Al clic tutto il numero viene selezionato: basta digitare per sostituire.
  -- Supporta Cmd/Ctrl+A, Backspace, Delete, Tab (passa all'altra casella), Invio/clic fuori conferma, Esc annulla.
  local function format_gap_num(v)
    v = tonumber(v) or 0
    if math.abs(v - math.floor(v + 0.5)) < 0.001 then
      return tostring(math.floor(v + 0.5))
    end
    return string.format("%.1f", v)
  end

  local function commit_gap_edit()
    local e = state.gap_edit
    state.gap_edit = nil
    if not e then return end
    local value = tonumber((trim(e.text):gsub(",", ".")))
    if value then state[e.key] = math.max(0, value) end
  end

  local function gap_box(rect, key, enabled, clicked)
    local e = state.gap_edit
    local active = (e and e.key == key)
    local hover = enabled and point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h)

    if clicked and hover and enabled then
      if active then
        e.sel_all = true
      else
        if e then commit_gap_edit() end
        state.gap_edit = { key = key, text = format_gap_num(state[key]), sel_all = true, rect = rect }
        e = state.gap_edit
        active = true
      end
    end

    if active then e.rect = rect end

    -- Sfondo e bordo casella numerica
    if active then
      gfx.set(0.07, 0.14, 0.21, 1)
    elseif hover then
      gfx.set(0.13, 0.16, 0.22, enabled and 1 or 0.45)
    else
      gfx.set(0.09, 0.11, 0.16, enabled and 1 or 0.45)
    end
    gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
    if active then
      gfx.set(0.28, 0.72, 0.94, 1)
    elseif hover then
      gfx.set(0.45, 0.54, 0.68, enabled and 1 or 0.45)
    else
      gfx.set(0.32, 0.36, 0.48, enabled and 1 or 0.45)
    end
    gfx.rect(rect.x, rect.y, rect.w, rect.h, false)

    local disp = active and e.text or format_gap_num(state[key])
    gfx.setfont(1, "Arial", 15, active and 'b' or nil)
    local tw, th = gfx.measurestr(disp)
    local tx = rect.x + math.floor((rect.w - tw) * 0.5)
    local ty = rect.y + math.floor((rect.h - th) * 0.5)

    -- Evidenziazione blu "seleziona tutto" quando sel_all e' attivo
    if active and e.sel_all and #disp > 0 then
      gfx.set(0.18, 0.48, 0.82, 0.90)
      gfx.rect(tx - 4, ty - 2, tw + 8, th + 4, true)
    end

    gfx.set(0.95, 0.96, 0.98, enabled and 1 or 0.45)
    gfx.x = tx
    gfx.y = ty
    gfx.drawstr(disp)

    -- Cursore lampeggiante a destra quando il testo non e' selezionato
    if active and not e.sel_all and (math.floor(reaper.time_precise() * 2) % 2 == 0) then
      gfx.set(0.36, 0.84, 0.98, 1)
      gfx.rect(tx + tw + 1, ty, 2, th, true)
    end
  end

  local function loop()
    local ch = gfx.getchar()
    if ch < 0 then gfx.quit() return end
    -- Cambio di scheda progetto: le cartelle mostrate e l'import devono essere quelli del progetto attivo
    local cur_proj = reaper.EnumProjects(-1)
    if cur_proj and cur_proj ~= state.proj then
      state.proj = cur_proj
      state.gap_edit = nil
      state.roots = project_roots_get()
      refresh_plan()
      state.status = "Progetto cambiato: cartelle lette dal progetto attivo. " .. state.status
    end
    local e = state.gap_edit
    if e then
      local mod_ctrl_cmd = ((gfx.mouse_cap & 4) ~= 0) or ((gfx.mouse_cap & 16) ~= 0)
      if ch == 27 then
        state.gap_edit = nil; ch = 0
      elseif ch == 13 or ch == 10 then
        commit_gap_edit(); ch = 0
      elseif ch == 9 then
        local next_key = (e.key == "video_gap") and "folder_gap" or "video_gap"
        commit_gap_edit()
        state.gap_edit = { key = next_key, text = format_gap_num(state[next_key]), sel_all = true }
        ch = 0
      elseif ch == 1 or (mod_ctrl_cmd and (ch == 97 or ch == 65)) then
        e.sel_all = true; ch = 0
      elseif ch == 8 or ch == 127 or ch == 6579564 then
        e.text = e.sel_all and "" or e.text:sub(1, -2)
        e.sel_all = false; ch = 0
      elseif ch == 1818584692 or ch == 1919379572 then
        e.sel_all = false; ch = 0
      elseif (ch >= 48 and ch <= 57) or ch == 46 or ch == 44 then
        local c = (ch == 44) and "." or string.char(ch)
        if e.sel_all then
          e.text = c
          e.sel_all = false
        else
          if c ~= "." or not e.text:find("%.") then
            e.text = e.text .. c
          end
        end
        ch = 0
      end
    end
    if ch == 27 then gfx.quit() return end

    local mouse_down = (gfx.mouse_cap & 1) == 1
    local clicked = mouse_down and not state.last_mouse_down
    local edit_now = state.gap_edit
    if edit_now and clicked and not (edit_now.rect and ZP_UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, edit_now.rect.x, edit_now.rect.y, edit_now.rect.w, edit_now.rect.h)) then
      commit_gap_edit()
    end
    state.last_mouse_down = mouse_down

    ZP_UI.fill_background()
    ZP_UI.draw_header({
      fallback_icon = draw_import_icon,
      title = "Importa cartelle",
      description = "Importa cartelle audio/video e crea sulla timeline marker e regioni ordinate.",
      title_size = 23,
      credit_size = 13,
      description_size = 15
    })

    ZP_UI.draw_help_button({ x = gfx.w - 54, y = 18, w = 34, h = 28 }, clicked, "zp-mixdown-render")

    local left = { x = 22, y = 104, w = math.floor(gfx.w * 0.55), h = gfx.h - 178 }
    local right = { x = left.x + left.w + 22, y = 104, w = gfx.w - left.x - left.w - 44, h = left.h }
    draw_panel(left)
    draw_panel(right)

    gfx.setfont(1, "Arial", 16)
    gfx.set(0.86, 0.82, 0.70, 1)
    gfx.x = left.x + 12
    gfx.y = left.y + 12
    gfx.drawstr("Importazione")

    local y = left.y + 42
    draw_button({ x = left.x + 12, y = y, w = 432, h = 36 }, "Importa cartelle", true, false, clicked, "tab")

    y = y + 52
    gfx.setfont(1, "Arial", 15)
    gfx.set(0.86, 0.82, 0.70, 1)
    gfx.x = left.x + 12
    gfx.y = y
    gfx.drawstr("Cartelle da importare")
    y = y + 22
    local has_roots = #(state.roots or {}) > 0
        if draw_button({ x = left.x + 12, y = y, w = 150, h = 46 }, "Scegli...", has_roots, true, clicked, "tab") then
      choose_folders(false)
    end
    draw_folder_choice_box({ x = left.x + 176, y = y, w = left.w - 188, h = 46 }, state.roots, true)

    y = y + 54
    if draw_button({ x = left.x + 12, y = y, w = 150, h = 30 }, "+ Aggiungi", false, true, clicked, "tab") then
      choose_folders(true)
    end
    if draw_button({ x = left.x + 176, y = y, w = 88, h = 30 }, "Svuota", false, has_roots, clicked) then
      state.roots = {}
      refresh_plan()
    end
    gfx.setfont(1, "Arial", 12)
    gfx.set(0.62, 0.72, 0.80, 1)
    gfx.x = left.x + 274
    gfx.y = y + 7
    gfx.drawstr(MULTI_HINT)

    y = y + 48
    local gap_en = state.workflow == MODE_IMPORT_AND_PREPARE
    gfx.setfont(1, "Arial", 15)
    gfx.set(0.86, 0.82, 0.70, gap_en and 1 or 0.45)
    gfx.x = left.x + 12
    gfx.y = y
    gfx.drawstr("Spazi (secondi)")
    y = y + 22
    gfx.setfont(1, "Arial", 12)
    gfx.set(0.66, 0.74, 0.82, gap_en and 1 or 0.45)
    gfx.x = left.x + 12
    gfx.y = y
    gfx.drawstr("Tra regioni / file")
    gfx.x = left.x + 236
    gfx.y = y
    gfx.drawstr("Tra cartelle")
    y = y + 18
    if draw_button({ x = left.x + 12, y = y, w = 42, h = 32 }, "-", false, gap_en, clicked) then
      commit_gap_edit()
      state.video_gap = math.max(0, state.video_gap - 1)
    end
    gap_box({ x = left.x + 58, y = y, w = 110, h = 32 }, "video_gap", gap_en, clicked)
    if draw_button({ x = left.x + 172, y = y, w = 42, h = 32 }, "+", false, gap_en, clicked) then
      commit_gap_edit()
      state.video_gap = state.video_gap + 1
    end
    if draw_button({ x = left.x + 236, y = y, w = 42, h = 32 }, "-", false, gap_en, clicked) then
      commit_gap_edit()
      state.folder_gap = math.max(0, state.folder_gap - 1)
    end
    gap_box({ x = left.x + 282, y = y, w = 124, h = 32 }, "folder_gap", gap_en, clicked)
    if draw_button({ x = left.x + 410, y = y, w = 42, h = 32 }, "+", false, gap_en, clicked) then
      commit_gap_edit()
      state.folder_gap = state.folder_gap + 1
    end

    y = y + 50
    if draw_button({ x = left.x + 12, y = y, w = 210, h = 36 }, "Copia media nel progetto", state.copy_files, state.workflow == MODE_IMPORT_AND_PREPARE, clicked, "tab") then
      state.copy_files = not state.copy_files
    end
    gfx.set(0.62, 0.70, 0.78, 1)
    gfx.x = left.x + 234
    gfx.y = y + 8
    gfx.drawstr("Mixdown: usa Gestore Progetto")

    gfx.setfont(1, "Arial", 16)
    gfx.set(0.86, 0.82, 0.70, 1)
    gfx.x = right.x + 12
    gfx.y = right.y + 12
    gfx.drawstr("Anteprima")
    gfx.setfont(1, "Arial", 14)
    gfx.set(0.68, 0.74, 0.82, 1)
    gfx.x = right.x + 12
    gfx.y = right.y + 42
    do
      local plan = state.plan or {}
      gfx.drawstr(string.format("Sottocartelle dirette: %d", state.direct_folder_count or 0))
      gfx.x = right.x + 12
      gfx.y = right.y + 66
      gfx.drawstr(string.format("File nella cartella scelta: %d", state.root_video_count or 0))
      gfx.x = right.x + 12
      gfx.y = right.y + 90
      gfx.drawstr(string.format("Cartelle/sezioni con media: %d", #plan))
      gfx.x = right.x + 12
      gfx.y = right.y + 114
      gfx.drawstr(string.format("File da importare: %d", count_plan_videos(plan)))
      gfx.x = right.x + 12
      gfx.y = right.y + 138
      gfx.drawstr(string.format("File ignorati: %d", state.ignored_count or 0))
      local list_y = right.y + 174
      local row = 0
      local max_rows = math.max(1, math.floor((right.y + right.h - list_y - 10) / 20))
      local shown_entries = 0
      for i = 1, #plan do
        if row >= max_rows then break end
        local entry = plan[i]
        shown_entries = shown_entries + 1
        gfx.x = right.x + 12
        gfx.y = list_y + row * 20
        gfx.set(0.82, 0.88, 0.92, 1)
        gfx.drawstr(fit_text(string.format("%02d  %s  (%d file)", i, entry.folder_name, #(entry.videos or {})), right.w - 24))
        row = row + 1

        gfx.set(0.62, 0.76, 0.68, 1)
        for j = 1, #(entry.videos or {}) do
          if row >= max_rows then break end
          gfx.x = right.x + 28
          gfx.y = list_y + row * 20
          gfx.drawstr(fit_text("- " .. basename(entry.videos[j]), right.w - 44))
          row = row + 1
        end
      end
      if shown_entries < #plan or row >= max_rows then
        gfx.x = right.x + 12
        gfx.y = list_y + math.min(row, max_rows - 1) * 20
        gfx.set(0.68, 0.74, 0.82, 1)
        gfx.drawstr("... elenco ridotto, importera' tutti i file trovati")
      end
    end

    local footer_y = gfx.h - 58
    gfx.setfont(1, "Arial", 15)
    gfx.set(0.70, 0.86, 0.70, 1)
    gfx.x = 22
    gfx.y = footer_y - 24
    gfx.drawstr(fit_text(state.status, gfx.w - 44))

    if draw_button({ x = gfx.w - 338, y = footer_y, w = 150, h = 38 }, "Importa", false, true, clicked, "save") then
      commit_gap_edit()
      finish()
    end
    if draw_button({ x = gfx.w - 174, y = footer_y, w = 150, h = 38 }, "Annulla", false, true, clicked) then
      gfx.quit()
      return
    end

    gfx.update()
    if state.result then
      local result = state.result
      gfx.quit()
      state.result = nil
      reaper.defer(function() on_finish(result) end)
      return
    end
    reaper.defer(loop)
  end

  reaper.defer(loop)
  return true
end

local function encode_region_map(entries)
  local lines = {}
  for _, entry in ipairs(entries) do
    table.insert(lines, table.concat({
      tostring(entry.region_index or ""),
      tostring(entry.region_start or 0),
      tostring(entry.region_end or 0),
      entry.folder_name or "",
      entry.source_folder or "",
      entry.source_file or "",
      entry.clean_region_name or "",
      entry.imported_file or "",
      entry.mixdown_folder or "",
      entry.output_file or ""
    }, "\t"))
  end
  return table.concat(lines, "\n")
end

local function split_tab_line(line)
  local fields = {}
  for field in (tostring(line or "") .. "\t"):gmatch("(.-)\t") do
    fields[#fields + 1] = field
  end
  return fields
end

local function current_region_by_index(region_index)
  if not region_index then return nil end
  local _, markers, regions = reaper.CountProjectMarkers(0)
  for i = 0, markers + regions - 1 do
    local ok, is_region, pos, rgn_end, name, idx = reaper.EnumProjectMarkers3(0, i)
    if ok and is_region and idx == region_index then
      return {
        region_index = idx,
        region_start = pos,
        region_end = rgn_end,
        clean_region_name = trim(name) ~= "" and trim(name) or ("Regione " .. tostring(idx))
      }
    end
  end
  return nil
end

local function decode_saved_region_map()
  local ok, value = reaper.GetProjExtState(0, EXT_SECTION, "region_map")
  if ok ~= 1 or trim(value) == "" then return {} end

  local entries = {}
  for line in (value .. "\n"):gmatch("(.-)\n") do
    if trim(line) ~= "" then
      local f = split_tab_line(line)
      local region_index = tonumber(f[1])
      local current = current_region_by_index(region_index)
      if current then
        entries[#entries + 1] = {
          region_index = region_index,
          region_start = current.region_start,
          region_end = current.region_end,
          folder_name = trim(f[4]) ~= "" and trim(f[4]) or "Mixdown",
          source_folder = f[5] or "",
          source_file = f[6] or "",
          clean_region_name = current.clean_region_name,
          imported_file = f[8] or "",
          mixdown_folder = f[9] or "",
          output_file = f[10] or ""
        }
      end
    end
  end
  return entries
end

local function infer_region_map_from_project()
  local markers = {}
  local regions = {}
  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  for i = 0, marker_count + region_count - 1 do
    local ok, is_region, pos, rgn_end, name, idx = reaper.EnumProjectMarkers3(0, i)
    if ok and is_region and rgn_end and rgn_end > pos then
      regions[#regions + 1] = { pos = pos, rgn_end = rgn_end, name = name, idx = idx }
    elseif ok and not is_region then
      markers[#markers + 1] = { pos = pos, name = trim(name) ~= "" and trim(name) or "Mixdown" }
    end
  end
  table.sort(markers, function(a, b) return a.pos < b.pos end)
  table.sort(regions, function(a, b) return a.pos < b.pos end)

  local entries = {}
  for _, region in ipairs(regions) do
    local folder_name = "Mixdown"
    for _, marker in ipairs(markers) do
      if marker.pos <= region.pos + EPS then
        folder_name = marker.name
      else
        break
      end
    end
    entries[#entries + 1] = {
      region_index = region.idx,
      region_start = region.pos,
      region_end = region.rgn_end,
      folder_name = folder_name,
      source_folder = "",
      source_file = "",
      clean_region_name = trim(region.name) ~= "" and trim(region.name) or ("Regione " .. tostring(region.idx or #entries + 1)),
      imported_file = "",
      mixdown_folder = "",
      output_file = ""
    }
  end
  return entries
end

local function prepare_mixdown_folders(root, plan, settings)
  if not settings.prepare_mixdown then return nil, nil, {} end

  local base_dir = project_dir() or root
  local mixdown_root = base_dir .. sep .. MIXDOWN_FOLDER_NAME
  local errors = {}

  if not ensure_directory(mixdown_root) then
    table.insert(errors, "Non riesco a creare la cartella Mixdown: " .. mixdown_root)
  end

  local folder_map = {}
  for _, folder_entry in ipairs(plan) do
    local folder_name = safe_filename(folder_entry.folder_name)
    local dst = mixdown_root .. sep .. folder_name
    if not ensure_directory(dst) then
      table.insert(errors, "Non riesco a creare sottocartella Mixdown: " .. dst)
    end
    folder_map[folder_entry.folder] = dst
  end

  return mixdown_root, folder_map, errors
end

local function show_plan_summary(root, plan, direct_folder_count, ignored_count)
  local video_count = 0
  local lines = {}
  for _, entry in ipairs(plan) do
    video_count = video_count + #entry.videos
    table.insert(lines, string.format("%s: %d file", entry.folder_name, #entry.videos))
  end
  local preview = table.concat(lines, "\n")
  if #preview > 1500 then preview = preview:sub(1, 1500) .. "\n..." end
  local message = string.format(
    "Cartella scelta:\n%s\n\nSottocartelle dirette: %d\nCartelle/sezioni con media: %d\nFile da importare: %d\nFile non audio/video ignorati: %d\n\n%s\n\nProcedere con la creazione della timeline?",
    root,
    direct_folder_count,
    #plan,
    video_count,
    ignored_count,
    preview
  )
  return reaper.ShowMessageBox(message, "ZP Studio Suite - Fase 2", 4) == 6
end

local function show_report(report)
  local rows = {
    { idx = "1", left = "Cartelle analizzate",  right = tostring(report.direct_folders or 0), right_tone = "blue" },
    { idx = "2", left = "Cartelle importate",   right = tostring(report.folders or 0),        right_tone = "green" },
    { idx = "3", left = "File importati",       right = tostring(report.videos or 0),         right_tone = "green" },
    { idx = "4", left = "Marker creati",        right = tostring(report.markers or 0),        right_tone = "blue" },
    { idx = "5", left = "Regioni create",       right = tostring(report.regions or 0),        right_tone = "green" },
    { idx = "6", left = "File ignorati",        right = tostring(report.ignored or 0),        right_tone = (report.ignored or 0) > 0 and "amber" or "blue" },
    { idx = "7", left = "Errori",               right = tostring(#(report.errors or {})),     right_tone = #(report.errors or {}) > 0 and "amber" or "green" },
  }
  for i, err_msg in ipairs(report.errors or {}) do
    rows[#rows + 1] = { idx = "!", left = "Errore " .. tostring(i), right = tostring(err_msg), right_tone = "amber" }
  end
  if ZP_UI and ZP_UI.show_scrollable_dialog then
    ZP_UI.show_scrollable_dialog({
      title    = "ZP Studio Suite — Riepilogo Importa cartelle",
      subtitle = "Importa cartelle completato. Per nominare, organizzare e preparare il render usa Gestore Progetto.",
      badge    = string.format("%d file", report.videos or 0),
      rows     = rows,
      note     = #(report.errors or {}) > 0 and "Controlla le righe di errore in elenco." or "Tutti i file sono stati importati regolarmente.",
      buttons  = { { id = "ok", label = "Chiudi", style = "green" } },
    })
    return
  end
  local message = string.format(
    "Importa cartelle completato.\n\nCartelle analizzate: %d\nCartelle importate: %d\nFile importati: %d\nMarker creati: %d\nRegioni create: %d\nFile ignorati: %d\nErrori: %d\n\nPer nominare, organizzare e preparare il render usa Gestore Progetto.",
    report.direct_folders or 0, report.folders or 0, report.videos or 0,
    report.markers or 0, report.regions or 0, report.ignored or 0, #(report.errors or {})
  )
  reaper.ShowMessageBox(message, "ZP Studio Suite", 0)
end

local function show_prepare_report(report)
  local rows = {
    { idx = "1", left = "Regioni mappate",   right = tostring(report.regions or 0),         right_tone = "green" },
    { idx = "2", left = "Cartelle Mixdown",  right = tostring(report.mixdown_folders or 0), right_tone = "green" },
    { idx = "3", left = "Errori",            right = tostring(#(report.errors or {})),      right_tone = #(report.errors or {}) > 0 and "amber" or "green" },
  }
  if report.mixdown_root and report.mixdown_root ~= "" then
    rows[#rows + 1] = { idx = "→", left = "Cartella Mixdown", right = tostring(report.mixdown_root), right_tone = "blue" }
  end
  for i, err_msg in ipairs(report.errors or {}) do
    rows[#rows + 1] = { idx = "!", left = "Errore " .. tostring(i), right = tostring(err_msg), right_tone = "amber" }
  end
  if ZP_UI and ZP_UI.show_scrollable_dialog then
    ZP_UI.show_scrollable_dialog({
      title    = "ZP Studio Suite — Preparazione Mixdown",
      subtitle = "Preparazione Mixdown completata. Mappa mixdown aggiornata nel progetto.",
      badge    = string.format("%d regioni", report.regions or 0),
      rows     = rows,
      buttons  = { { id = "ok", label = "Chiudi", style = "green" } },
    })
    return
  end
  local message = string.format(
    "Preparazione Mixdown completata.\n\nRegioni mappate: %d\nCartelle Mixdown: %d\nErrori: %d\n\nMappa mixdown aggiornata nel progetto.",
    report.regions or 0, report.mixdown_folders or 0, #(report.errors or {})
  )
  reaper.ShowMessageBox(message, "ZP Studio Suite", 0)
end

local function prepare_mixdown_for_existing_project()
  local _, project_folder, err = ensure_saved_project()
  if not project_folder then
    reaper.ShowMessageBox(err or "Progetto non salvato.", "ZP Studio Suite", 0)
    return
  end

  -- In "Prepara progetto aperto" la timeline corrente e' la verita':
  -- marker = cartelle, regioni = file. La mappa salvata viene rigenerata,
  -- cosi' anche file aggiunti o spostati a mano entrano nel Mixdown.
  local entries = infer_region_map_from_project()
  local source = "marker e regioni del progetto"
  if #entries == 0 then
    entries = decode_saved_region_map()
    source = "mappa salvata"
  end
  if #entries == 0 then
    reaper.ShowMessageBox("Non trovo regioni da preparare per il Mixdown.", "ZP Studio Suite", 0)
    return
  end

  local function run_prepare_mixdown()
    local mixdown_root = project_folder .. sep .. MIXDOWN_FOLDER_NAME
    local report = { regions = #entries, mixdown_folders = 0, mixdown_root = mixdown_root, errors = {} }
    if not ensure_directory(mixdown_root) then
      table.insert(report.errors, "Non riesco a creare la cartella Mixdown: " .. mixdown_root)
    end

    local folder_paths = {}
    local used_output_paths = {}
    for _, entry in ipairs(entries) do
      local folder_key = trim(entry.source_folder) ~= "" and entry.source_folder or entry.folder_name
      local dst = folder_paths[folder_key]
      if not dst then
        dst = mixdown_root .. sep .. safe_filename(entry.folder_name)
        folder_paths[folder_key] = dst
        report.mixdown_folders = report.mixdown_folders + 1
        if not ensure_directory(dst) then
          table.insert(report.errors, "Non riesco a creare sottocartella Mixdown: " .. dst)
        end
      end
      entry.mixdown_folder = dst
      entry.output_file = unique_output_path(dst, entry.clean_region_name, ".wav", used_output_paths)
    end

    reaper.SetProjExtState(0, EXT_SECTION, "mixdown_root", mixdown_root)
    reaper.SetProjExtState(0, EXT_SECTION, "region_map", encode_region_map(entries))
    show_prepare_report(report)
  end

  if ZP_UI and ZP_UI.show_scrollable_dialog then
    local rows = {}
    for i, entry in ipairs(entries) do
      rows[#rows + 1] = {
        idx        = i,
        left       = tostring(entry.region_name or entry.clean_region_name or ""),
        right      = "→ Mixdown/" .. safe_filename(entry.folder_name or ""),
        right_tone = "green",
      }
    end
    ZP_UI.show_scrollable_dialog({
      title    = "ZP Studio Suite — Prepara Mixdown",
      subtitle = string.format("Preparo Mixdown dal progetto aperto (Fonte: %s · %d regioni). Non importo nulla e non modifico la timeline.", source, #entries),
      badge    = string.format("%d regioni", #entries),
      rows     = rows,
      buttons  = {
        { id = "cancel", label = "Annulla", style = "default" },
        { id = "ok",     label = "Prepara Mixdown", style = "green" },
      },
    }, function(cid)
      if cid == "ok" then run_prepare_mixdown() end
    end)
    return
  end

  local choice = reaper.ShowMessageBox(
    string.format(
      "Preparo Mixdown dal progetto aperto.\n\nFonte: %s\nRegioni trovate: %d\n\nNon importo nulla e non modifico la timeline.\nProcedere?",
      source,
      #entries
    ),
    "ZP Studio Suite - Prepara Mixdown",
    4
  )
  if choice ~= 6 then return end
  run_prepare_mixdown()
end

local function import_plan(roots, plan, settings, direct_folder_count, ignored_count)
  local project_folder = nil
  if settings.copy_files then
    local _, folder, err = ensure_saved_project()
    if not folder then
      reaper.ShowMessageBox(err or "Progetto non salvato.", "ZP Studio Suite", 0)
      return
    end
    project_folder = folder
  end

  local media_dir = nil
  if settings.copy_files then
    media_dir = project_folder .. sep .. "Media"
    ensure_directory(media_dir)
  end

  local mixdown_root, mixdown_folder_map, mixdown_errors = nil, nil, {}

  local report = {
    direct_folders = direct_folder_count,
    folders = 0,
    videos = 0,
    markers = 0,
    regions = 0,
    mixdown_folders = 0,
    mixdown_root = mixdown_root or "",
    ignored = ignored_count,
    errors = {}
  }
  for _, err in ipairs(mixdown_errors or {}) do table.insert(report.errors, err) end
  if mixdown_folder_map then
    for _ in pairs(mixdown_folder_map) do report.mixdown_folders = report.mixdown_folders + 1 end
  end
  local region_map = {}
  local used_output_paths = {}
  local imported_items = {}
  local copy_state = {}
  local video_track = get_or_create_video_track()
  local cursor = reaper.GetCursorPosition()

  reaper.PreventUIRefresh(1)
  reaper.Undo_BeginBlock()

  for _, folder_entry in ipairs(plan) do
    local folder_start = cursor
    create_folder_marker(folder_entry.folder_name, folder_start)
    report.markers = report.markers + 1
    report.folders = report.folders + 1

    for video_index, source_video in ipairs(folder_entry.videos) do
      local import_video = source_video
      if settings.copy_files and media_dir then
        local dst_dir = media_dir .. sep .. safe_filename(folder_entry.folder_name)
        local copied_video, copy_err = resolve_project_copy(source_video, project_folder, dst_dir, copy_state)
        if copied_video then
          import_video = copied_video
        else
          table.insert(report.errors, copy_err or ("Copia non riuscita: " .. source_video))
        end
      end

      local length = video_file_length(import_video)
      if not length or length <= 0 then
        table.insert(report.errors, "Durata non valida: " .. source_video)
      else
        cursor = next_free_video_position(video_track, cursor, length, 0)
        local item, err = add_video_item(video_track, import_video, cursor)
        if item then
          imported_items[#imported_items + 1] = item
          local item_len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
          local start_pos = cursor
          local end_pos = start_pos + item_len
          local region_name = basename_without_ext(source_video)
          local region_index = create_item_region(region_name, start_pos, end_pos)
          local output_folder = mixdown_folder_map and mixdown_folder_map[folder_entry.folder] or ""
          local output_file = ""
          if output_folder ~= "" then
            output_file = unique_output_path(output_folder, region_name, ".wav", used_output_paths)
          end
          report.videos = report.videos + 1
          if region_index then report.regions = report.regions + 1 end
          table.insert(region_map, {
            region_index = region_index,
            region_start = start_pos,
            region_end = end_pos,
            folder_name = folder_entry.folder_name,
            source_folder = folder_entry.folder,
            source_file = source_video,
            clean_region_name = region_name,
            imported_file = import_video,
            mixdown_folder = output_folder,
            output_file = output_file
          })
          cursor = end_pos
          if video_index < #folder_entry.videos then
            cursor = cursor + math.max(0, settings.video_gap or 0)
          end
        else
          table.insert(report.errors, err or ("Import non riuscito: " .. source_video))
        end
      end
    end
    cursor = cursor + math.max(0, settings.folder_gap or 0)
  end

  project_roots_save(type(roots) == "table" and roots or { roots })

  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  build_peaks_after_import(PEAK_BUILD_MODE, imported_items)
  reaper.Undo_EndBlock("ZP Studio Suite: importa cartelle per mixdown", -1)

  local video_state = reaper.GetToggleCommandState(50125)
  if video_state == 0 then reaper.Main_OnCommand(50125, 0) end
  show_report(report)
end

local function main()
  open_import_window(function(options)
    if not options then return end

    local plan = options.plan or {}
    if #plan == 0 then
      reaper.ShowMessageBox("Nessun file audio/video trovato nella cartella scelta o nelle sue sottocartelle dirette:\n" .. tostring(options.root or ""), "ZP Studio Suite", 0)
      return
    end

    import_plan(
      options.roots or { options.root },
      plan,
      options.settings,
      options.direct_folder_count or 0,
      options.ignored_count or 0
    )
  end)
end

main()
