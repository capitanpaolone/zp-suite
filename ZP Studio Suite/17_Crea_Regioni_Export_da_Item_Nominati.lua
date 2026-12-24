-- @noindex

-- Provenienza ZP:
--   Proprietà: ZP Studio Suite / Gestore Progetto.
--   Pacchetto d’origine: ZP Studio Suite 2.6.6 (installazione locale con aggiornamenti beta).
--   Copia locale REAPER acquisita il 2026-11-09; preparazione Suite 2.6.7.
--   Versione interna: 1.0.5, indicata nell’intestazione Suite.

-- CREA REGIONI EXPORT DA ITEM NOMINATI
-- Linea: ZP Paolo Balestri
-- Suite: ZP Studio Suite for REAPER v1.0.5
-- Distribuzione gratuita.
-- Raggruppa gli item in base al gap tra fine item e inizio item successivo.
-- Crea regioni colorate e nominate da una lista testuale, senza modificare gli item.

-- Zoom proporzionale (ZP_GfxScale.lua): base 980x620 (apertura 980x660); ingrandendola cresce tutto insieme, allungandola crescono gli elenchi.
local gfx = gfx
do
  local zp_dir = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")
  local zp_chunk = loadfile(zp_dir .. package.config:sub(1, 1) .. "ZP_GfxScale.lua")
  if gfx and zp_chunk then
    ZP_GFX_SCALE_FN = function(w, h) return math.max(0.6, math.min(3.0, math.min(w / 980, h / 620))) end
    gfx = zp_chunk().wrap(gfx)
  end
end

local SCRIPT_TITLE = "ZP Studio Suite v1.0.5 - Gestore Progetto"
local EXT_SECTION = "ZP_RythmoBand_ExportRegions"
local REGION_COLOR = reaper.ColorToNative(40, 170, 210) | 0x1000000
local MARKER_COLOR = reaper.ColorToNative(238, 116, 46) | 0x1000000
local WARMUP_REGION_NAME = "__ZP_WARMUP_GHOST__"
local WARMUP_SECONDS = 5.0
local WARMUP_COLOR = reaper.ColorToNative(115, 115, 125) | 0x1000000
local WARMUP_EXT_KEY = "ZP_WARMUP_GHOST"
local WARMUP_SOURCE_NAME = "__ZP_WARMUP_SOURCE__.wav"
local EPS = 0.000001
local PLAY_PREROLL = 0.10
local FIXED_WINDOW_W = 980
-- (MIN_WINDOW_H tolta: non serviva piu' dal ridimensionamento proporzionale, e il chunk e' al limite di 200 locali)
local ADD_TO_RENDER_QUEUE_CMD = 41823
local OPEN_RENDER_QUEUE_CMD = 40929
local sep = package.config:sub(1, 1)
local RENDER_DEBUG_LOG_PATH = (reaper.GetResourcePath and (reaper.GetResourcePath() .. sep .. "ZP_StudioSuite_Render_Debug.log")) or "/tmp/ZP_StudioSuite_Render_Debug.log"

local function script_dir()
  local source = debug.getinfo(1, "S").source:sub(2)
  return source:match("^(.*)[/\\]") or "."
end

local ZP_UI = dofile(script_dir() .. "/ZP_UI.lua")
SCRIPT_TITLE = ZP_UI.T(SCRIPT_TITLE)

local function trim(s)
  return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

-- Use the native marker color only when REAPER marks it as a custom color.
local function region_preview_rgb(group)
  local color = group.existing_region and group.existing_color or REGION_COLOR
  if not color or (color & 0x1000000) == 0 then return nil end
  local r, g, b = reaper.ColorFromNative(color & 0xFFFFFF)
  return r / 255, g / 255, b / 255
end

local function tonumber_locale(s, fallback)
  s = trim(s):gsub(",", ".")
  local n = tonumber(s)
  if not n then return fallback end
  return n
end

local function bool_from_state(value, fallback)
  if value == nil or value == "" then return fallback end
  return value == "1" or value == "true"
end

local render_debug_log

local function speak(text)
  if reaper.osara_outputMessage then
    reaper.osara_outputMessage(text)
  else
    reaper.ShowMessageBox(text, SCRIPT_TITLE, 0)
  end
end

local function notify_status(message)
  if reaper.osara_outputMessage then
    reaper.osara_outputMessage(message)
  else
    render_debug_log("status | " .. tostring(message or ""):gsub("\n", "\\n"):gsub("\r", "\\r"):sub(1, 180))
  end
end

render_debug_log = function(message)
  local f = io.open(RENDER_DEBUG_LOG_PATH, "a")
  if not f then return end
  f:write(os.date("%Y-%m-%d %H:%M:%S"), "  ", tostring(message or ""), "\n")
  f:close()
end

local function render_debug_project_state(context)
  local _, render_file = reaper.GetSetProjectInfo_String(0, "RENDER_FILE", "", false)
  local _, render_pattern = reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", "", false)
  render_debug_log(string.format(
    "%s | bounds=%s file=%s pattern=%s queue_cmd=%s open_queue_cmd=%s",
    tostring(context or "render-state"),
    tostring(reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", 0, false)),
    tostring(render_file or ""),
    tostring(render_pattern or ""),
    tostring(ADD_TO_RENDER_QUEUE_CMD),
    tostring(OPEN_RENDER_QUEUE_CMD)
  ))
end

local function point_in_rect(x, y, rx, ry, rw, rh)
  return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

local function fit_text(text, max_w)
  text = tostring(text or "")
  if gfx.measurestr(text) <= max_w then return text end
  local suffix = "..."
  local suffix_w = gfx.measurestr(suffix)
  local out = ""
  for i = 1, #text do
    local candidate = text:sub(1, i)
    if gfx.measurestr(candidate) + suffix_w > max_w then break end
    out = candidate
  end
  return (out ~= "" and out:gsub("%s+$", "") or "") .. suffix
end

local function fit_text_middle(text, max_w)
  text = tostring(text or "")
  if gfx.measurestr(text) <= max_w then return text end
  local ellipsis = "..."
  local keep_left = math.max(6, math.floor(#text * 0.52))
  local keep_right = math.max(6, #text - keep_left)
  while keep_left > 3 or keep_right > 3 do
    local candidate = text:sub(1, keep_left) .. ellipsis .. text:sub(#text - keep_right + 1)
    if gfx.measurestr(candidate) <= max_w then return candidate end
    if keep_left >= keep_right and keep_left > 3 then
      keep_left = keep_left - 1
    elseif keep_right > 3 then
      keep_right = keep_right - 1
    else
      break
    end
  end
  return fit_text(text, max_w)
end

local function log_escape(value)
  return tostring(value or ""):gsub("\n", "\\n"):gsub("\r", "\\r"):sub(1, 512)
end

local function decode_draft_names(text)
  local draft = {}
  text = tostring(text or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local key, value = line:match("^(.-)\t(.*)$")
    if key and key ~= "" then
      draft[key] = (value or ""):gsub("\\n", "\n"):gsub("\\t", "\t")
    end
  end
  return draft
end

local function encode_draft_names(draft)
  local keys = {}
  for key, value in pairs(draft or {}) do
    if value and trim(value) ~= "" then table.insert(keys, key) end
  end
  table.sort(keys)
  local lines = {}
  for _, key in ipairs(keys) do
    local value = tostring(draft[key] or ""):gsub("\t", "\\t"):gsub("\n", "\\n")
    table.insert(lines, key .. "\t" .. value)
  end
  return table.concat(lines, "\n")
end

local function decode_draft_order(text)
  local draft = {}
  text = tostring(text or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  local index = 1
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if line ~= "" then draft[index] = line:gsub("\\n", "\n"):gsub("\\t", "\t") end
    index = index + 1
  end
  return draft
end

local function encode_draft_order(draft)
  local max_index = 0
  for index, value in pairs(draft or {}) do
    if type(index) == "number" and value and trim(value) ~= "" then
      max_index = math.max(max_index, index)
    end
  end
  local lines = {}
  for i = 1, max_index do
    lines[i] = tostring(draft[i] or ""):gsub("\t", "\\t"):gsub("\n", "\\n")
  end
  return table.concat(lines, "\n"):gsub("\n+$", "")
end

local DRAFT_KEYS = { "names_text", "draft_names", "draft_order" }
local function project_draft_get(key)
  local ok, value = reaper.GetProjExtState(0, EXT_SECTION, "draft_" .. key)
  return (ok and ok > 0 and value) or ""
end

local function get_state()
  -- Eredita' delle versioni precedenti: copie globali (di un progetto qualsiasi) che non vanno piu' mostrate.
  for _, key in ipairs(DRAFT_KEYS) do
    if reaper.GetExtState(EXT_SECTION, key) ~= "" then reaper.DeleteExtState(EXT_SECTION, key, true) end
  end
  return {
    gap = tonumber_locale(reaper.GetExtState(EXT_SECTION, "gap"), 2.0),
    pad_in = tonumber_locale(reaper.GetExtState(EXT_SECTION, "pad_in"), 0.2),
    pad_out = tonumber_locale(reaper.GetExtState(EXT_SECTION, "pad_out"), 0.5),
    collect_mode = reaper.GetExtState(EXT_SECTION, "collect_mode") ~= "" and reaper.GetExtState(EXT_SECTION, "collect_mode") or "tracks",
    delete_old = bool_from_state(reaper.GetExtState(EXT_SECTION, "delete_old"), false),
    make_markers = bool_from_state(reaper.GetExtState(EXT_SECTION, "make_markers"), false),
    number_names = bool_from_state(reaper.GetExtState(EXT_SECTION, "number_names"), false),
    mixdown_index_enabled = bool_from_state(reaper.GetExtState(EXT_SECTION, "mixdown_index_enabled"), false),
    preroll_warmup = bool_from_state(reaper.GetExtState(EXT_SECTION, "preroll_warmup"), false),
    include_video = bool_from_state(reaper.GetExtState(EXT_SECTION, "include_video"), true),
    skip_muted = bool_from_state(reaper.GetExtState(EXT_SECTION, "skip_muted"), false),
    -- I nomi in bozza appartengono al PROGETTO (ProjExtState, salvati nel .rpp): nell'ExtState globale
    -- restavano da un progetto all'altro e "Svuota lista" riportava i nomi dell'ultimo progetto aperto.
    names_text = project_draft_get("names_text"),
    draft_names = project_draft_get("draft_names"),
    draft_order = project_draft_get("draft_order")
  }
end

-- Tre preset veloci (Set 1-3): sorgente, opzioni, gap e padding. Il formato di render resta fuori.
-- Clic = applica; Maiusc+clic = salva qui le impostazioni attuali. Valori di partenza pensati per tre usi tipici.
local Presets = {
  names = { "Essenziale", "Dialoghi", "Tutto il progetto" },
  defaults = {
    "items|0|1|0|0|0|3|0.5|0.5|0|0",
    "items|0|1|1|0|1|1|0.2|0.2|0|1",
    "all|1|0|0|0|0|3|0.5|0.5|1|0",
  },
}
function Presets.get(n)
  local raw = reaper.GetExtState(EXT_SECTION, "set_preset_" .. n)
  if raw == "" then raw = Presets.defaults[n] end
  local f = {}
  for v in (raw .. "|"):gmatch("(.-)|") do f[#f + 1] = v end
  return { mode = f[1], video = f[2] == "1", skip_muted = f[3] == "1", delete_old = f[4] == "1", markers = f[5] == "1",
           numbers = f[6] == "1", gap = tonumber(f[7]) or 2, pad_in = tonumber(f[8]) or 0.2, pad_out = tonumber(f[9]) or 0.5,
           index = f[10] == "1", log = f[11] == "1" }
end
function Presets.save(n, state)
  local log_on = bool_from_state(reaper.GetExtState(EXT_SECTION, "mixdown_log_enabled"), false)
  local function b(v) return v and "1" or "0" end
  reaper.SetExtState(EXT_SECTION, "set_preset_" .. n, table.concat({ state.collect_mode or "tracks", b(state.include_video), b(state.skip_muted),
    b(state.delete_old), b(state.make_markers), b(state.number_names), tostring(state.gap), tostring(state.pad_in),
    tostring(state.pad_out), b(state.mixdown_index_enabled), b(log_on) }, "|"), true)
end
function Presets.apply(n, state)
  local p = Presets.get(n)
  state.collect_mode, state.include_video, state.skip_muted = p.mode, p.video, p.skip_muted
  state.delete_old, state.make_markers, state.number_names = p.delete_old, p.markers, p.numbers
  state.gap, state.pad_in, state.pad_out, state.mixdown_index_enabled = p.gap, p.pad_in, p.pad_out, p.index
  reaper.SetExtState(EXT_SECTION, "mixdown_log_enabled", tostring(p.log), true)
end
function Presets.summary(n)
  local p = Presets.get(n)
  local modes = { items = ZP_UI.T("Item"), tracks = ZP_UI.T("Tracce"), folder = "Folder+", all = ZP_UI.T("Tutte") }
  local parts = { modes[p.mode] or p.mode }
  if p.video then parts[#parts + 1] = "Video" end
  if not p.skip_muted then parts[#parts + 1] = ZP_UI.T("Muti") end
  if p.delete_old then parts[#parts + 1] = ZP_UI.T("Rimuovi vecchie") end
  if p.markers then parts[#parts + 1] = "Marker" end
  if p.numbers then parts[#parts + 1] = ZP_UI.T("Numera nomi") end
  if p.index then parts[#parts + 1] = "Index" end
  if p.log then parts[#parts + 1] = "Log" end
  return table.concat(parts, " · ") .. string.format("  |  Gap %s s, Pad %s/%s s", tostring(p.gap), tostring(p.pad_in), tostring(p.pad_out))
end

local function save_state(state)
  reaper.SetExtState(EXT_SECTION, "gap", tostring(state.gap), true)
  reaper.SetExtState(EXT_SECTION, "pad_in", tostring(state.pad_in), true)
  reaper.SetExtState(EXT_SECTION, "pad_out", tostring(state.pad_out), true)
  reaper.SetExtState(EXT_SECTION, "collect_mode", tostring(state.collect_mode or "tracks"), true)
  reaper.SetExtState(EXT_SECTION, "delete_old", state.delete_old and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "make_markers", state.make_markers and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "number_names", state.number_names and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "mixdown_index_enabled", state.mixdown_index_enabled and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "preroll_warmup", state.preroll_warmup and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "include_video", state.include_video and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "skip_muted", state.skip_muted and "1" or "0", true)
  reaper.SetProjExtState(0, EXT_SECTION, "draft_names_text", state.names_text or "")
  reaper.SetProjExtState(0, EXT_SECTION, "draft_draft_names", state.draft_names or "")
  reaper.SetProjExtState(0, EXT_SECTION, "draft_draft_order", state.draft_order or "")
end

local CLIP = {
  buf = "",
  sel_a = nil,
  sel_b = nil,
  sel_anchor = nil,
  drag_active = false,
  drag_anchor = 1,
  drag_left_x = 0,
  scroll_px = 0,
  undo_stack = {},
  edit_initial = nil,
  last_right_down = false,
  names_rows = 12,
}

function CLIP.is_macos_os()
  local os_name = tostring(reaper.GetOS and reaper.GetOS() or "")
  return os_name:find("OSX") ~= nil or os_name:find("macOS") ~= nil
end

local function get_clipboard()
  if reaper.CF_GetClipboard then
    local a, b = reaper.CF_GetClipboard("")
    if type(b) == "string" and b ~= "" then return b end
    if type(a) == "string" and a ~= "" then return a end
  end
  if CLIP.is_macos_os() then
    local p = io.popen("pbpaste 2>/dev/null", "r")
    if p then
      local s = p:read("*a")
      p:close()
      if s and s ~= "" then return s end
    end
  end
  if CLIP.buf ~= "" then return CLIP.buf end
  return nil
end

function CLIP.set_clipboard(text)
  text = tostring(text or "")
  CLIP.buf = text
  if reaper.CF_SetClipboard then
    reaper.CF_SetClipboard(text)
    return true
  end
  if CLIP.is_macos_os() then
    local p = io.popen("pbcopy 2>/dev/null", "w")
    if p then p:write(text); p:close(); return true end
  end
  return false
end

local function normalize_name_list(text)
  text = tostring(text or "")
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  text = text:gsub("\11", "\n"):gsub("\12", "\n")
  text = text:gsub("\226\128\168", "\n"):gsub("\226\128\169", "\n")
  text = text:gsub("\\n", "\n"):gsub(";", "\n")
  return text
end

local function looks_like_numbered_list_line(text)
  local count = 0
  for token in tostring(text or ""):gmatch("%S+") do
    if not token:match("^%d+[%d%.]*$") then return false end
    count = count + 1
  end
  return count > 1
end

local function set_clipboard_or_prompt()
  local text = get_clipboard()
  if text and text ~= "" then return normalize_name_list(text) end

  local ok, value = reaper.GetUserInputs(
    ZP_UI.T("Incolla lista nomi"),
    1,
    ZP_UI.T("Nomi separati da \\n oppure ;,extrawidth=700"),
    ""
  )
  if not ok then return nil end
  return normalize_name_list(value)
end

local function parse_names(text)
  local names = {}
  text = normalize_name_list(text)
  if not text:find("\n", 1, true) and looks_like_numbered_list_line(text) then
    for token in text:gmatch("%S+") do table.insert(names, trim(token)) end
    return names
  end
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local name = trim(line)
    if name ~= "" then table.insert(names, name) end
  end
  return names
end

local function parse_names_preserve_rows(text)
  local names = {}
  text = normalize_name_list(text)
  if text == "" then return names end
  if not text:find("\n", 1, true) and looks_like_numbered_list_line(text) then
    for token in text:gmatch("%S+") do names[#names + 1] = trim(token) end
    return names
  end
  local index = 1
  for line in (text .. "\n"):gmatch("(.-)\n") do
    names[index] = trim(line)
    index = index + 1
  end
  return names
end

local function item_is_midi(item)
  local take = reaper.GetActiveTake(item)
  return take and reaper.TakeIsMIDI and reaper.TakeIsMIDI(take)
end

local function is_warmup_item_candidate(item)
  if not item then return false end
  local color = math.floor(reaper.GetMediaItemInfo_Value(item, "I_CUSTOMCOLOR") or 0)
  if color == WARMUP_COLOR then return true end
  if reaper.GetSetMediaItemInfo_String then
    local ok, notes = reaper.GetSetMediaItemInfo_String(item, "P_NOTES", "", false)
    if ok and trim(notes or "") == WARMUP_REGION_NAME then return true end
  end
  local take = reaper.GetActiveTake(item)
  if take and reaper.GetSetMediaItemTakeInfo_String then
    local ok, take_name = reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", "", false)
    if ok and trim(take_name or "") == WARMUP_REGION_NAME then return true end
  end
  return false
end

local VIDEO_EXTENSIONS = { mp4 = true, mov = true, m4v = true, avi = true, mkv = true, mpg = true, mpeg = true, wmv = true, webm = true }

-- Opzioni della sorgente (pulsanti Video / No muti), impostate da collect_items.
local candidate_filter = { include_video = true, skip_muted = false }

-- Percorso del file sorgente, "" se l'item non ne ha uno: item vuoti e di testo
-- (note) non hanno take, gli item generati (video processor, click) non hanno un file.
local function item_media_file(item)
  local take = item and reaper.GetActiveTake(item)
  if not take then return "", nil end
  local source = reaper.GetMediaItemTake_Source(take)
  if not source then return "", nil end
  return trim(reaper.GetMediaSourceFileName(source, "") or ""), source
end

local function source_is_video(source, path)
  local source_type = reaper.GetMediaSourceType and reaper.GetMediaSourceType(source, "") or ""
  if source_type:upper():find("VIDEO", 1, true) then return true end
  return VIDEO_EXTENSIONS[(path:match("%.([^%.\\/]+)$") or ""):lower()] == true
end

local function add_region_candidate(items, item, track)
  local path, source = item_media_file(item)
  if path == "" or item_is_midi(item) or is_warmup_item_candidate(item) then return end
  if candidate_filter.skip_muted and reaper.GetMediaItemInfo_Value(item, "B_MUTE") ~= 0 then return end
  if not candidate_filter.include_video and source_is_video(source, path) then return end
  local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  if len > EPS then
    table.insert(items, { item = item, track = track, pos = pos, len = len, end_pos = pos + len })
  end
end

local function get_track_items(track)
  local items = {}
  for i = 0, reaper.CountTrackMediaItems(track) - 1 do
    local item = reaper.GetTrackMediaItem(track, i)
    add_region_candidate(items, item, track)
  end
  return items
end

local function append_track_items(items, track, seen_tracks)
  if not track then return end
  local key = tostring(track)
  if seen_tracks[key] then return end
  seen_tracks[key] = true
  local track_items = get_track_items(track)
  for _, entry in ipairs(track_items) do table.insert(items, entry) end
end

local function append_track_and_folder_children(items, track, seen_tracks)
  append_track_items(items, track, seen_tracks)
  if not track then return end

  local depth = reaper.GetMediaTrackInfo_Value(track, "I_FOLDERDEPTH")
  if depth <= 0 then return end

  local track_index = math.floor(reaper.GetMediaTrackInfo_Value(track, "IP_TRACKNUMBER"))
  local folder_depth = depth
  local total_tracks = reaper.CountTracks(0)
  for i = track_index, total_tracks - 1 do
    local child = reaper.GetTrack(0, i)
    append_track_items(items, child, seen_tracks)
    folder_depth = folder_depth + reaper.GetMediaTrackInfo_Value(child, "I_FOLDERDEPTH")
    if folder_depth <= 0 then break end
  end
end

local function collect_items(state)
  local items = {}
  local seen_tracks = {}
  local selected_count = reaper.CountSelectedMediaItems(0)
  local mode = state and state.collect_mode or "tracks"
  candidate_filter.include_video = not (state and state.include_video == false)
  candidate_filter.skip_muted = state and state.skip_muted == true or false

  if mode == "items" then
    for i = 0, selected_count - 1 do
      local item = reaper.GetSelectedMediaItem(0, i)
      local track = reaper.GetMediaItemTrack(item)
      add_region_candidate(items, item, track)
    end
  elseif mode == "all" then
    for i = 0, reaper.CountTracks(0) - 1 do
      append_track_items(items, reaper.GetTrack(0, i), seen_tracks)
    end
  else
    for i = 0, reaper.CountSelectedTracks(0) - 1 do
      local track = reaper.GetSelectedTrack(0, i)
      if mode == "folder" then
        append_track_and_folder_children(items, track, seen_tracks)
      else
        append_track_items(items, track, seen_tracks)
      end
    end
  end

  table.sort(items, function(a, b)
    if math.abs(a.pos - b.pos) > EPS then return a.pos < b.pos end
    return a.end_pos < b.end_pos
  end)

  if mode == "items" then
    return items, ZP_UI.T("item selezionati")
  elseif mode == "folder" then
    return items, ZP_UI.T("tracce selezionate + sottotracce")
  elseif mode == "all" then
    return items, ZP_UI.T("tutte le tracce")
  end
  return items, ZP_UI.T("tracce selezionate")
end

local function analyze_groups(items, gap, pad_in, pad_out)
  local groups = {}
  if #items == 0 then return groups end

  local current = {
    start_pos = items[1].pos,
    end_pos = items[1].end_pos,
    first_item = items[1],
    last_item = items[1],
    count = 1
  }

  for i = 2, #items do
    local item = items[i]
    -- Treat the selected material as one covered timeline. If music/effects or
    -- folder children keep sounding under short voice clips, they must bridge
    -- the zone instead of letting a short item create a false split.
    local distance = item.pos - current.end_pos
    if distance > gap then
      current.region_start = math.max(0, current.start_pos - pad_in)
      current.region_end = current.end_pos + pad_out
      table.insert(groups, current)
      current = {
        start_pos = item.pos,
        end_pos = item.end_pos,
        first_item = item,
        last_item = item,
        count = 1
      }
    else
      current.end_pos = math.max(current.end_pos, item.end_pos)
      current.last_item = item
      current.count = current.count + 1
    end
  end

  current.region_start = math.max(0, current.start_pos - pad_in)
  current.region_end = current.end_pos + pad_out
  table.insert(groups, current)
  return groups
end

local function get_item_bounds(items)
  if #items == 0 then return nil, nil end
  local start_pos = items[1].pos
  local end_pos = items[1].end_pos
  for _, item in ipairs(items) do
    start_pos = math.min(start_pos, item.pos)
    end_pos = math.max(end_pos, item.end_pos)
  end
  return start_pos, end_pos
end

local function ranges_overlap(a_start, a_end, b_start, b_end)
  return a_start < b_end - EPS and a_end > b_start + EPS
end

local function lane_number_at_enum_index(enum_index)
  if not (reaper.GetRegionOrMarker and reaper.GetRegionOrMarkerInfo_Value) then return 1 end
  local entry = reaper.GetRegionOrMarker(0, enum_index, "")
  if not entry then return 1 end
  -- REAPER stores marker/region lanes zero-based here: UI Lane 1 => 0.
  local lane = tonumber(reaper.GetRegionOrMarkerInfo_Value(0, entry, "I_LANENUMBER"))
  if lane == nil then lane = 0 end
  lane = lane + 1
  if lane < 1 then lane = 1 end
  return math.floor(lane + 0.5)
end

local function is_renderable_lane_enum_index(enum_index)
  local lane = lane_number_at_enum_index(enum_index)
  return lane == 1 or lane == 2
end

local function region_is_visible_at_enum_index(enum_index)
  if not (reaper.GetRegionOrMarker and reaper.GetRegionOrMarkerInfo_Value) then return true end
  local entry = reaper.GetRegionOrMarker(0, enum_index, "")
  if not entry then return true end
  local visible = tonumber(reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_VISIBLE"))
  return visible == nil or visible > 0.5
end

local function region_is_renderable(group)
  return group and group.renderable ~= false
end

local function collect_existing_regions(items)
  local range_start, range_end = nil, nil
  range_start, range_end = get_item_bounds(items)
  if not range_start or not range_end then
    local ts_start, ts_end = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
    if ts_end and ts_start and ts_end > ts_start + EPS then
      range_start, range_end = ts_start, ts_end
    end
  end
  if not range_start or not range_end then return {} end

  local regions = {}
  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  local total = marker_count + region_count
  for i = 0, total - 1 do
    local ok, is_region, pos, rgn_end, name, idx, color = reaper.EnumProjectMarkers3(0, i)
    if ok and is_region and not (trim(name or "") == WARMUP_REGION_NAME or color == WARMUP_COLOR) and ranges_overlap(pos, rgn_end, range_start, range_end) then
      local count = 0
      for _, item in ipairs(items) do
        if ranges_overlap(item.pos, item.end_pos, pos, rgn_end) then count = count + 1 end
      end
      local lane = lane_number_at_enum_index(i)
      local visible = region_is_visible_at_enum_index(i)
      table.insert(regions, {
        region_start = pos,
        region_end = rgn_end,
        start_pos = pos,
        end_pos = rgn_end,
        count = count,
        existing_region = true,
        existing_idx = idx,
        existing_color = color,
        region_lane = lane,
        region_visible = visible,
        renderable = (lane == 1 or lane == 2) and visible,
        name = trim(name or "")
      })
    end
  end
  table.sort(regions, function(a, b) return a.region_start < b.region_start end)
  return regions
end

local function marker_lane_at_enum_index(enum_index)
  return lane_number_at_enum_index(enum_index)
end

local function collect_project_markers()
  local markers = {}
  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  local total = marker_count + region_count
  local marker_number = 0
  for i = 0, total - 1 do
    local ok, is_region, pos, _, name, idx, color = reaper.EnumProjectMarkers3(0, i)
    -- I marker "#HSC" sono i cue del Harmonic Space Carver: non sono sezioni del render.
    local hsc_cue = trim(name or "") == "#HSC" or trim(name or ""):sub(1, 5) == "#HSC "
    if ok and not is_region and not hsc_cue then
      local lane = marker_lane_at_enum_index(i)
      -- Lane 1 = cartella Mixdown principale; Lane 2 = sottocartella della Lane 1 precedente.
      -- Lane 3+ restano marker standard/metadati e non spezzano le sezioni render.
      if lane == 1 or lane == 2 then
        marker_number = marker_number + 1
        markers[#markers + 1] = {
          pos = pos,
          name = trim(name or "") ~= "" and trim(name or "") or ZP_UI.T("(marker senza nome)"),
          idx = idx,
          number = marker_number,
          color = color,
          lane = lane
        }
      end
    end
  end
  table.sort(markers, function(a, b)
    if math.abs((a.pos or 0) - (b.pos or 0)) > EPS then return (a.pos or 0) < (b.pos or 0) end
    return (a.lane or 1) < (b.lane or 1)
  end)
  local current_lane1 = nil
  for _, marker in ipairs(markers) do
    if marker.lane == 1 then
      current_lane1 = marker
      marker.parent_name = nil
      marker.folder_parts = { marker.name }
      marker.folder_depth = 1
    elseif marker.lane == 2 then
      marker.parent_name = current_lane1 and current_lane1.name or nil
      if current_lane1 then
        marker.folder_parts = { current_lane1.name, marker.name }
        marker.folder_depth = 2
      else
        marker.folder_parts = { marker.name }
        marker.folder_depth = 1
        marker.missing_parent_lane1 = true
      end
    end
  end
  return markers
end

local function marker_for_position(markers, pos)
  local current = nil
  for _, marker in ipairs(markers or {}) do
    if marker.pos <= pos + EPS then
      current = marker
    else
      break
    end
  end
  return current
end

local function annotate_groups_with_marker_rows(groups)
  local markers = collect_project_markers()
  local rows = {}
  local last_key = nil
  for _, group in ipairs(groups or {}) do
    local marker = marker_for_position(markers, group.region_start or group.start_pos or 0)
    local key = marker and tostring(marker.idx) or "__before_first_marker"
    local label
    if marker then
      if marker.lane == 2 and marker.parent_name then
        label = string.format("[M%d L2] %s / %s", marker.number or marker.idx or 0, marker.parent_name, marker.name or "")
      elseif marker.lane == 2 then
        label = string.format("[M%d L2] %s", marker.number or marker.idx or 0, marker.name or "")
      else
        label = string.format("[M%d L1] %s", marker.number or marker.idx or 0, marker.name or "")
      end
    else
      label = ZP_UI.T("[Prima del primo marker]")
    end
    if key ~= last_key then
      rows[#rows + 1] = {
        marker_only = true,
        marker_label = label,
        marker_name = marker and marker.name or "",
        marker_idx = marker and marker.idx or nil,
        marker_pos = marker and marker.pos or nil,
        marker_color = marker and marker.color or 0,
        marker_number = marker and marker.number or nil,
        marker_lane = marker and marker.lane or nil,
        marker_parent_name = marker and marker.parent_name or nil,
        marker_folder_parts = marker and marker.folder_parts or nil,
        marker_missing_parent_lane1 = marker and marker.missing_parent_lane1 or nil,
        name = label,
        region_start = group.region_start or group.start_pos or 0,
        region_end = group.region_start or group.start_pos or 0,
        existing = false
      }
      last_key = key
    end
    group.marker_label = label
    rows[#rows + 1] = group
  end
  return rows
end

local function is_region_row(group)
  return group and not group.marker_only
end

local function count_region_rows(groups)
  local count = 0
  for _, group in ipairs(groups or {}) do
    if is_region_row(group) then count = count + 1 end
  end
  return count
end

local function count_renderable_region_rows(groups)
  local count = 0
  for _, group in ipairs(groups or {}) do
    if is_region_row(group) and region_is_renderable(group) then count = count + 1 end
  end
  return count
end

local function first_non_empty_name_row(names)
  for i, name in ipairs(names or {}) do
    if trim(name or "") ~= "" then return i end
  end
  return nil
end

local function next_region_row_index(groups, start_index)
  for i = math.max(1, start_index or 1), #(groups or {}) do
    if is_region_row(groups[i]) then return i end
  end
  return nil
end

local function build_preview_groups(items, gap, pad_in, pad_out)
  local item_groups = analyze_groups(items, gap, pad_in, pad_out)
  local existing_regions = collect_existing_regions(items)
  if #existing_regions == 0 then return annotate_groups_with_marker_rows(item_groups) end

  local groups = {}
  for _, region in ipairs(existing_regions) do table.insert(groups, region) end

  for _, group in ipairs(item_groups) do
    local covered = false
    for _, region in ipairs(existing_regions) do
      if ranges_overlap(group.region_start, group.region_end, region.region_start, region.region_end) then
        covered = true
        break
      end
    end
    if not covered then table.insert(groups, group) end
  end

  table.sort(groups, function(a, b) return a.region_start < b.region_start end)
  return annotate_groups_with_marker_rows(groups)
end

local function count_own_regions()
  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  local total = marker_count + region_count
  local count = 0
  for i = 0, total - 1 do
    local ok, is_region, _, _, _, _, color = reaper.EnumProjectMarkers3(0, i)
		if ok and is_region and is_renderable_lane_enum_index(i) and region_is_visible_at_enum_index(i) and color == REGION_COLOR then count = count + 1 end
  end
  return count
end

local function delete_own_regions()
  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  local total = marker_count + region_count
  local ids = {}
  for i = 0, total - 1 do
    local ok, is_region, _, _, _, idx, color = reaper.EnumProjectMarkers3(0, i)
		if ok and is_region and is_renderable_lane_enum_index(i) and region_is_visible_at_enum_index(i) and color == REGION_COLOR then table.insert(ids, idx) end
  end
  for _, idx in ipairs(ids) do
    reaper.DeleteProjectMarker(0, idx, true)
  end
  return #ids
end


local function is_warmup_region_name(name)
  return trim(name or "") == WARMUP_REGION_NAME
end

local function is_warmup_region(region)
  return region and (region.is_warmup or is_warmup_region_name(region.name))
end

local function real_mixdown_regions(regions)
  local out = {}
  for _, region in ipairs(regions or {}) do
    if not is_warmup_region(region) then out[#out + 1] = region end
  end
  return out
end

local function delete_warmup_regions()
  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  local ids = {}
  for i = 0, marker_count + region_count - 1 do
    local ok, is_region, _, _, name, idx, color = reaper.EnumProjectMarkers3(0, i)
    if ok and is_region and (is_warmup_region_name(name) or color == WARMUP_COLOR) then
      ids[#ids + 1] = idx
    end
  end
  for _, idx in ipairs(ids) do reaper.DeleteProjectMarker(0, idx, true) end
  return #ids
end

local function get_item_ext(item, key)
  if not (item and reaper.GetSetMediaItemInfo_String) then return "" end
  local ok, value = reaper.GetSetMediaItemInfo_String(item, "P_EXT:" .. key, "", false)
  return ok and tostring(value or "") or ""
end

local function set_item_ext(item, key, value)
  if item and reaper.GetSetMediaItemInfo_String then
    reaper.GetSetMediaItemInfo_String(item, "P_EXT:" .. key, tostring(value or ""), true)
  end
end

local function delete_warmup_items()
  local removed = 0
  for ti = reaper.CountTracks(0) - 1, 0, -1 do
    local track = reaper.GetTrack(0, ti)
    for ii = reaper.CountTrackMediaItems(track) - 1, 0, -1 do
      local item = reaper.GetTrackMediaItem(track, ii)
      local marked = get_item_ext(item, WARMUP_EXT_KEY) == "1"
      local color = math.floor(reaper.GetMediaItemInfo_Value(item, "I_CUSTOMCOLOR") or 0)
      local len = tonumber(reaper.GetMediaItemInfo_Value(item, "D_LENGTH")) or 0
      if marked or (color == WARMUP_COLOR and len <= WARMUP_SECONDS + 0.25) then
        reaper.DeleteTrackMediaItem(track, item)
        removed = removed + 1
      end
    end
  end
  return removed
end

local function track_for_warmup(groups)
  for _, group in ipairs(groups or {}) do
    local entry = group.first_item or group.last_item
    if entry and entry.track then return entry.track end
  end
  local track = reaper.GetSelectedTrack(0, 0) or reaper.GetTrack(0, 0)
  if track then return track end
  reaper.InsertTrackAtIndex(0, true)
  track = reaper.GetTrack(0, 0)
  if track then reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "ZP Warmup Ghost", true) end
  return track
end

local function warmup_temp_dir()
  local dir = os.getenv("TMPDIR") or os.getenv("TEMP") or os.getenv("TMP") or "/tmp"
  return tostring(dir):gsub("[/\\]+$", "")
end

local function le16(n)
  n = math.floor(n or 0)
  return string.char(n % 256, math.floor(n / 256) % 256)
end

local function le32(n)
  n = math.floor(n or 0)
  return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256)
end

local function warmup_source_path()
  return warmup_temp_dir() .. sep .. WARMUP_SOURCE_NAME
end

local function write_warmup_source(path, duration)
  local sample_rate = 44100
  local samples = math.max(1, math.floor((duration or WARMUP_SECONDS) * sample_rate))
  local channels, bits = 1, 16
  local data_bytes = samples * channels * (bits // 8)
  local f = io.open(path, "wb")
  if not f then return false end
  f:write("RIFF", le32(36 + data_bytes), "WAVE")
  f:write("fmt ", le32(16), le16(1), le16(channels), le32(sample_rate), le32(sample_rate * channels * bits // 8), le16(channels * bits // 8), le16(bits))
  f:write("data", le32(data_bytes))
  -- Real warm-up signal: low-level sine, not silence. It is rendered only into
  -- the technical ghost region and removed from customer-facing reports/files.
  local amp = math.floor(32767 * 0.03) -- about -30 dBFS
  local two_pi = math.pi * 2
  for i = 0, samples - 1 do
    local fade = 1
    local t = i / sample_rate
    if t < 0.05 then fade = t / 0.05 end
    if (duration - t) < 0.05 then fade = math.min(fade, math.max(0, (duration - t) / 0.05)) end
    local s = math.floor(math.sin(two_pi * 440 * t) * amp * fade)
    if s < 0 then s = s + 65536 end
    f:write(le16(s))
  end
  f:close()
  return true
end

local function delete_warmup_source()
  os.remove(warmup_source_path())
end

local function create_warmup_item(track, start_pos, end_pos)
  if not track or end_pos <= start_pos + EPS then return nil end
  local source_path = warmup_source_path()
  write_warmup_source(source_path, end_pos - start_pos)
  local item = reaper.AddMediaItemToTrack(track)
  if not item then return nil end
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", start_pos)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", end_pos - start_pos)
  reaper.SetMediaItemInfo_Value(item, "I_CUSTOMCOLOR", WARMUP_COLOR)
  set_item_ext(item, WARMUP_EXT_KEY, "1")
  if reaper.GetSetMediaItemInfo_String then
    reaper.GetSetMediaItemInfo_String(item, "P_NOTES", WARMUP_REGION_NAME, true)
  end
  if reaper.PCM_Source_CreateFromFile and reaper.AddTakeToMediaItem and reaper.SetMediaItemTake_Source then
    local src = reaper.PCM_Source_CreateFromFile(source_path)
    if src then
      local take = reaper.AddTakeToMediaItem(item)
      if take then
        reaper.SetMediaItemTake_Source(take, src)
        if reaper.GetSetMediaItemTakeInfo_String then
          reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", WARMUP_REGION_NAME, true)
        end
      end
    end
  end
  return item
end

local function create_or_refresh_warmup_for_groups(groups)
  local has_region = false
  for _, group in ipairs(groups or {}) do
    if is_region_row(group) then has_region = true break end
  end
  if not has_region then return nil, ZP_UI.T("nessuna regione reale") end
  local warm_start = 0
  local warm_end = WARMUP_SECONDS

  delete_warmup_regions()
  delete_warmup_items()
  local idx = reaper.AddProjectMarker2(0, true, warm_start, warm_end, WARMUP_REGION_NAME, -1, WARMUP_COLOR)
  create_warmup_item(track_for_warmup(groups), warm_start, warm_end)
  return { idx = idx, pos = warm_start, rgn_end = warm_end, name = WARMUP_REGION_NAME, is_warmup = true }, nil
end

local function prepend_warmup_region(regions, groups)
  local warmup = create_or_refresh_warmup_for_groups(groups)
  if warmup then
    local out = { warmup }
    for _, region in ipairs(regions or {}) do out[#out + 1] = region end
    return out, warmup
  end
  return regions, nil
end

local mixdown_settings

local function delete_warmup_render_file(out_dir, settings)
  if not out_dir or out_dir == "" then return false end
  settings = settings or mixdown_settings()
  local extension = settings.format == "wav" and ".wav" or settings.format == "flac" and ".flac" or ".mp3"
  local path = out_dir .. "/" .. WARMUP_REGION_NAME .. extension
  os.remove(path)
  return true
end

local function read_text_file(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end

local function write_text_file(path, data)
  local f = io.open(path, "wb")
  if not f then return false end
  f:write(data or "")
  f:close()
  return true
end

local function strip_warmup_row_from_render_stats(html)
  html = tostring(html or "")
  local safe_name = WARMUP_REGION_NAME:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
  html = html:gsub("<tr>%s*<td>" .. safe_name .. "%.[^<]*</td>.-</tr>%s*", "")
  -- REAPER names the stats HTML after the first rendered file and also creates
  -- a first chart block for it. Keep the useful stats for real files, but hide
  -- the technical warm-up chart.
  html = html:gsub("<br><br>%s*<canvas id='chart_0'.-<canvas id='chart_1'", "<br><br>\n<canvas id='chart_1'")
  html = html:gsub(WARMUP_REGION_NAME .. "%.[%w]+", "")
  return html
end

local function normalize_warmup_render_stats(out_dir)
  if not out_dir or out_dir == "" then return nil end
  local src = out_dir .. "/" .. WARMUP_REGION_NAME .. ".render_stats.html"
  local html = read_text_file(src)
  if not html then return nil end
  local dst = out_dir .. "/Mixdown_Render_Stats.html"
  local cleaned = strip_warmup_row_from_render_stats(html)
  os.remove(dst)
  if write_text_file(dst, cleaned) then
    os.remove(src)
    return dst
  end
  return nil
end

local function normalize_real_render_stats(out_dir, regions, settings)
  if not out_dir or out_dir == "" then return nil end
  -- Scan the output directory for any .render_stats.html file that is NOT the warmup one.
  -- REAPER names the stats file after the first rendered file, which may not match regions[1].name.
  -- EnumerateFiles funziona su macOS, Windows e Linux; -1 fa rileggere la cartella,
  -- altrimenti REAPER puo' restituire l'elenco memorizzato prima del render.
  local candidates = {}
  reaper.EnumerateFiles(out_dir, -1)
  local file_index = 0
  while true do
    local entry = reaper.EnumerateFiles(out_dir, file_index)
    if not entry then break end
    if entry:match("%.render_stats%.html$") and not is_warmup_region_name(entry:match("^(.-)%.render_stats%.html$") or "") then
      candidates[#candidates + 1] = entry
    end
    file_index = file_index + 1
  end
  -- Ordine alfabetico, come faceva "ls": con piu' file si sceglie sempre lo stesso.
  table.sort(candidates)
  if #candidates == 0 then return nil end
  local src = out_dir .. "/" .. candidates[1]
  local html = read_text_file(src)
  if not html then return nil end
  local dst = out_dir .. "/Mixdown_Render_Stats.html"
  os.remove(dst)
  if write_text_file(dst, html) then
    os.remove(src)
    return dst
  end
  return nil
end

local function cleanup_warmup_after_render(out_dir, settings)
  delete_warmup_render_file(out_dir, settings)
  local stats_path = normalize_warmup_render_stats(out_dir)
  local removed_regions = delete_warmup_regions()
  local removed_items = delete_warmup_items()
  delete_warmup_source()
  reaper.UpdateArrange()
  return removed_regions, removed_items, stats_path
end

local function create_regions(groups, names, state)
  if #groups == 0 then
    speak(ZP_UI.T("Nessun gruppo trovato."))
    return false
  end

  local old_count = count_own_regions()
  if state.delete_old and old_count > 0 then
    local message = string.format(ZP_UI.T("Rimuovere prima %d regioni export create da questo script?"), old_count)
    if reaper.ShowMessageBox(message, SCRIPT_TITLE, 4) ~= 6 then return false end
  end

  reaper.PreventUIRefresh(1)
  reaper.Undo_BeginBlock()

  if state.delete_old then delete_own_regions() end

  local created_count, updated_count, marker_count = 0, 0, 0
  local region_number_index = 0
  for _, group in ipairs(groups) do
    if group.marker_only then goto continue_create_region end
    region_number_index = region_number_index + 1
    local order = group.region_order or region_number_index
    local base_name = trim(group.edited_name or names[order] or names[region_number_index] or group.name or "")
    local region_number = string.format("%02d", region_number_index)
    local name = base_name ~= "" and base_name or region_number
    if state.number_names and base_name ~= "" then name = region_number .. " " .. base_name end
    local region_color = group.renderable == false and group.existing_color or REGION_COLOR
    if group.existing_region and group.existing_idx and
      (not state.delete_old or group.existing_color ~= REGION_COLOR or (group.region_lane or 1) > 2 or not region_is_renderable(group)) then
      if reaper.SetProjectMarker3 then
        reaper.SetProjectMarker3(0, group.existing_idx, true, group.region_start, group.region_end, name, region_color)
      else
        reaper.DeleteProjectMarker(0, group.existing_idx, true)
        reaper.AddProjectMarker2(0, true, group.region_start, group.region_end, name, -1, region_color)
      end
      updated_count = updated_count + 1
    else
      reaper.AddProjectMarker2(0, true, group.region_start, group.region_end, name, -1, region_color)
      created_count = created_count + 1
    end
    if state.make_markers then
      reaper.AddProjectMarker2(0, false, group.start_pos, 0, name, -1, MARKER_COLOR)
      marker_count = marker_count + 1
    end
    ::continue_create_region::
  end

  reaper.Undo_EndBlock(ZP_UI.T("Crea regioni export da item nominati"), -1)
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()

  local parts = {}
  if created_count > 0 then table.insert(parts, string.format(ZP_UI.T("create %d"), created_count)) end
  if updated_count > 0 then table.insert(parts, string.format(ZP_UI.T("aggiornate %d"), updated_count)) end
  if marker_count > 0 then table.insert(parts, string.format(ZP_UI.T("marker %d"), marker_count)) end
  if #parts == 0 then table.insert(parts, ZP_UI.T("nessuna modifica")) end
  notify_status(ZP_UI.T("Regioni export: ") .. table.concat(parts, ", ") .. ".")
  return true
end


local function project_file_path()
  local _, path = reaper.EnumProjects(-1, "")
  path = trim(path or "")
  if path == "" then return nil end
  return path
end

local function path_dirname(path)
  return tostring(path or ""):match("^(.*)[/\\][^/\\]+$") or ""
end

local function project_dir()
  local path = project_file_path()
  if not path then return nil end
  return path_dirname(path)
end

local function project_name_without_ext()
  local path = project_file_path()
  if not path then return "" end
  local name = tostring(path):match("[^/\\]+$") or ""
  return (name:gsub("%.[Rr][Pp][Pp]$", ""))
end

local function sanitize_folder_name(name)
  local value = trim(tostring(name or ""))
  value = value:gsub("[/\\:*?\"<>|]", "_")
  value = value:gsub("[%c]", "_")
  value = value:gsub("%s+", " ")
  value = value:gsub("^%.+", ""):gsub("%s+$", "")
  if value == "" then value = "Mixdown_Export" end
  return value
end

local function sanitize_folder_path_parts(parts)
  local safe = {}
  for _, part in ipairs(parts or {}) do
    local value = sanitize_folder_name(part)
    if value ~= "" then safe[#safe + 1] = value end
  end
  if #safe == 0 then safe[1] = "Mixdown_Export" end
  return table.concat(safe, "/")
end

local function raw_folder_path_parts(parts)
  local raw = {}
  for _, part in ipairs(parts or {}) do
    local value = trim(part or "")
    if value ~= "" then raw[#raw + 1] = value end
  end
  if #raw == 0 then raw[1] = "Mixdown_Export" end
  return table.concat(raw, "/")
end

local function directory_exists(path)
  path = trim(path)
  if path == "" then return false end
  local ok, _, code = os.rename(path, path)
  if ok then return true end
  return code == 13 -- permission denied means the path exists
end

local function ensure_directory(path)
  path = trim(path)
  if path == "" then return false end
  if directory_exists(path) then return true end
  if reaper.RecursiveCreateDirectory then
    reaper.RecursiveCreateDirectory(path, 0)
    return directory_exists(path)
  end
  return false
end

local function region_rows_for_render(groups)
  local rows = {}
  for _, group in ipairs(groups or {}) do
    if is_region_row(group) and region_is_renderable(group) and not is_warmup_region(group) then rows[#rows + 1] = group end
  end
  return rows
end

local function first_region_start(groups)
  local first = nil
  for _, group in ipairs(groups or {}) do
    if is_region_row(group) then
      local pos = group.region_start or group.start_pos or 0
      first = first and math.min(first, pos) or pos
    end
  end
  return first
end

local function render_folder_info(groups)
  local first_pos = first_region_start(groups)
  local markers = collect_project_markers()
  local marker = first_pos and marker_for_position(markers, first_pos) or nil
  local parts = marker and marker.folder_parts or { project_name_without_ext() }
  local source = marker and "marker" or "progetto"
  local raw_name = raw_folder_path_parts(parts)
  if trim(raw_name) == "" then raw_name = "Mixdown_Export" source = "fallback" end
  local safe_path = sanitize_folder_path_parts(parts)
  local safe_name = safe_path:match("([^/]+)$") or safe_path
  return {
    raw_name = raw_name,
    safe_name = safe_name,
    safe_path = safe_path,
    source = source,
    marker_lane = marker and marker.lane or nil,
    relative = "Mixdown/" .. safe_path .. "/"
  }
end

local function region_groups_for_marker_section(marker_row)
  if not (marker_row and marker_row.marker_pos) then return {} end
  local section_start = marker_row.marker_pos
  local section_end = nil
  for _, marker in ipairs(collect_project_markers()) do
    if marker.pos > section_start + EPS then
      section_end = marker.pos
      break
    end
  end

  local groups = {}
  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  local total = marker_count + region_count
  for i = 0, total - 1 do
    local ok, is_region, pos, rgn_end, name, idx, color = reaper.EnumProjectMarkers3(0, i)
    if ok and is_region and is_renderable_lane_enum_index(i) and region_is_visible_at_enum_index(i) and not (trim(name or "") == WARMUP_REGION_NAME or color == WARMUP_COLOR) and pos >= section_start - EPS and (not section_end or pos < section_end - EPS) then
      groups[#groups + 1] = {
        region_start = pos,
        region_end = rgn_end,
        start_pos = pos,
        end_pos = rgn_end,
        count = 0,
        existing_region = true,
        existing_idx = idx,
        existing_color = color,
        name = trim(name or ""),
        edited_name = trim(name or ""),
        region_order = #groups + 1,
        region_lane = lane_number_at_enum_index(i),
        region_visible = true,
        renderable = true
      }
    end
  end
  table.sort(groups, function(a, b) return (a.region_start or 0) < (b.region_start or 0) end)
  for i, group in ipairs(groups) do group.region_order = i end
  return groups
end

local function matching_export_regions(groups)
  local targets = region_rows_for_render(groups)
  local found = {}
  if #targets == 0 then return found end

  local _, marker_count, region_count = reaper.CountProjectMarkers(0)
  local total = marker_count + region_count
  for i = 0, total - 1 do
    local ok, is_region, pos, rgn_end, name, idx, color = reaper.EnumProjectMarkers3(0, i)
    if ok and is_region and is_renderable_lane_enum_index(i) and region_is_visible_at_enum_index(i) and not (trim(name or "") == WARMUP_REGION_NAME or color == WARMUP_COLOR) then
      for _, group in ipairs(targets) do
        local gs = group.region_start or group.start_pos or 0
        local ge = group.region_end or group.end_pos or 0
        if math.abs(pos - gs) <= 0.002 and math.abs(rgn_end - ge) <= 0.002 then
          found[#found + 1] = { idx = idx, pos = pos, rgn_end = rgn_end, name = trim(name or "") }
          break
        end
      end
    end
  end
  table.sort(found, function(a, b) return (a.pos or 0) < (b.pos or 0) end)
  return found
end

local function problematic_region_names(regions)
  local bad = {}
  for _, region in ipairs(regions or {}) do
    local name = trim(region.name or "")
    if name ~= "" and (name:find("[/\\:*?\"<>|]") or name:find("[%c]")) then
      bad[#bad + 1] = name
    end
  end
  return bad
end

local function listview_region_id(list, row_index)
  for col = 0, 4 do
    local text = reaper.JS_ListView_GetItemText(list, row_index, col) or ""
    local region_id = tonumber(text:match("^%s*R(%d+)%s*$"))
    if region_id then
      -- Verify it's actually the ID column by checking if it's very short. Names are usually longer.
      -- A safer way is to just return it, but if a name is exactly "R5", it might clash.
      return region_id
    end
  end
  return nil
end

local region_selection = {}

function region_selection.native_regions_by_id()
  if not (reaper.GetNumRegionsOrMarkers and reaper.GetRegionOrMarker and
    reaper.GetRegionOrMarkerInfo_Value and reaper.SetRegionOrMarkerInfo_Value) then
    return nil
  end

  local regions = {}
  for i = 0, reaper.GetNumRegionsOrMarkers(0) - 1 do
    local entry = reaper.GetRegionOrMarker(0, i, "")
    if entry and reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_ISREGION") ~= 0 then
      regions[reaper.GetRegionOrMarkerInfo_Value(0, entry, "I_NUMBER")] = entry
    end
  end
  return regions
end

function region_selection.set_with_manager(selected_region_ids, open_manager)
  if not (reaper.JS_Window_Find and reaper.JS_Window_FindChildByID and
    reaper.JS_ListView_GetItemCount and reaper.JS_ListView_GetItemText and
    reaper.JS_ListView_SetItemState) then
    return false, ZP_UI.T("JS_ReaScript non disponibile: non posso selezionare con certezza solo le regioni export.")
  end

  local title = reaper.JS_Localize and reaper.JS_Localize("Region/Marker Manager", "common") or "Region/Marker Manager"
  local manager = reaper.JS_Window_Find(title, true)
  local opened_manager = false
  if not manager and open_manager then
    reaper.Main_OnCommand(40326, 0) -- View: Region/Marker Manager, open fresh
    manager = reaper.JS_Window_Find(title, true)
    opened_manager = manager ~= nil
  end
  if not manager then return false, ZP_UI.T("Non riesco ad aprire Region/Marker Manager.") end

  local list = reaper.JS_Window_FindChildByID(manager, 1071)
  if not list then return false, ZP_UI.T("Non trovo la lista del Region/Marker Manager.") end

  local item_count = reaper.JS_ListView_GetItemCount(list)
  reaper.JS_ListView_SetItemState(list, -1, 0x0, 0x3)
  local selected = 0
  for i = 0, item_count - 1 do
    local region_id = listview_region_id(list, i)
    if region_id and selected_region_ids[region_id] then
      reaper.JS_ListView_SetItemState(list, i, 0x3, 0x3)
      selected = selected + 1
    end
  end
  if opened_manager and reaper.JS_Window_Show then reaper.JS_Window_Show(manager, "HIDE") end
  if selected == 0 and next(selected_region_ids) then
    return false, ZP_UI.T("Nessuna regione export selezionata nel Region/Marker Manager.")
  end
  return true, nil, selected
end

function region_selection.set(regions, open_manager)
  local selected_ids = {}
  local expected = 0
  for _, region in ipairs(regions) do
    if not is_warmup_region(region) and not selected_ids[region.idx] then
      selected_ids[region.idx] = true
      expected = expected + 1
    end
  end

  local native_regions = region_selection.native_regions_by_id()
  if not native_regions then
    return region_selection.set_with_manager(selected_ids, open_manager)
  end

  for id, entry in pairs(native_regions) do
    local wanted = selected_ids[id] and 1 or 0
    if reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_UISEL") ~= wanted then
      reaper.SetRegionOrMarkerInfo_Value(0, entry, "B_UISEL", wanted)
    end
  end

  local selected = 0
  local unexpected = 0
  for id, entry in pairs(native_regions) do
    if reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_UISEL") ~= 0 then
      if selected_ids[id] then selected = selected + 1
      else unexpected = unexpected + 1 end
    end
  end
  if selected ~= expected or unexpected > 0 then
    return false, string.format(
      ZP_UI.T("REAPER ha selezionato %d di %d regioni richieste e %d regioni fuori selezione."),
      selected, expected, unexpected
    ), selected
  end
  return true, nil, selected
end

function region_selection.save_state()
  local sel = {}
  if reaper.GetNumRegionsOrMarkers and reaper.GetRegionOrMarker and reaper.GetRegionOrMarkerInfo_Value then
    for i = 0, reaper.GetNumRegionsOrMarkers(0) - 1 do
      local entry = reaper.GetRegionOrMarker(0, i, "")
      if entry and reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_ISREGION") ~= 0 then
        if reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_UISEL") ~= 0 then
          sel[entry] = true
        end
      end
    end
  end
  return sel
end

function region_selection.restore_state(saved_sel)
  if reaper.GetNumRegionsOrMarkers and reaper.GetRegionOrMarker and reaper.SetRegionOrMarkerInfo_Value then
    for i = 0, reaper.GetNumRegionsOrMarkers(0) - 1 do
      local entry = reaper.GetRegionOrMarker(0, i, "")
      if entry and reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_ISREGION") ~= 0 then
        local wanted = (saved_sel and saved_sel[entry]) and 1 or 0
        if reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_UISEL") ~= wanted then
          reaper.SetRegionOrMarkerInfo_Value(0, entry, "B_UISEL", wanted)
        end
      end
    end
  end
end

local function set_time_selection_for_regions_or_groups(regions_or_groups)
  local first_pos, last_pos = nil, nil
  for _, entry in ipairs(regions_or_groups or {}) do
    local start_pos = entry.pos or entry.region_start or entry.start_pos
    local end_pos = entry.rgn_end or entry.region_end or entry.end_pos
    if start_pos and end_pos and end_pos > start_pos + EPS then
      first_pos = first_pos and math.min(first_pos, start_pos) or start_pos
      last_pos = last_pos and math.max(last_pos, end_pos) or end_pos
    end
  end
  if first_pos and last_pos then
    reaper.GetSet_LoopTimeRange(true, false, first_pos, last_pos, false)
    reaper.SetEditCurPos(first_pos, true, false)
    return true
  end
  return false
end

local function select_items_overlapping_groups(groups, state)
  local items = collect_items(state)
  if not items or #items == 0 then return 0 end
  reaper.SelectAllMediaItems(0, false)
  local selected = 0
  for _, item_entry in ipairs(items) do
    for _, group in ipairs(groups or {}) do
      local gs = group.region_start or group.start_pos or 0
      local ge = group.region_end or group.end_pos or 0
      if ranges_overlap(item_entry.pos, item_entry.end_pos, gs, ge) then
        reaper.SetMediaItemSelected(item_entry.item, true)
        selected = selected + 1
        break
      end
    end
  end
  if selected > 0 then
    set_time_selection_for_regions_or_groups(groups)
    reaper.UpdateArrange()
  end
  return selected
end

local function select_project_material_for_groups(groups, state)
  local existing = matching_export_regions(groups or {})
  if #existing > 0 then
    local ok, err, count = region_selection.set(existing, true)
    set_time_selection_for_regions_or_groups(existing)
    reaper.UpdateArrange()
    if ok then return "regions", count end
    return "region_selection_failed", nil, err
  end
  local selected_items = select_items_overlapping_groups(groups or {}, state)
  if selected_items > 0 then return "items", selected_items end
  set_time_selection_for_regions_or_groups(groups or {})
  return "range", 0
end

local last_render_window_outcome = nil
local function render_window_is_open(activate)
  local should_activate = activate ~= false
  -- Durante l'attesa del render questa funzione gira piu' volte al secondo: le righe di log si
  -- scrivono solo quando l'esito cambia, oppure quando la finestra viene portata avanti.
  local notes = {}
  local function note(message) notes[#notes + 1] = message end
  local function finish(found, title)
    local outcome = notes[#notes]
    if should_activate or outcome ~= last_render_window_outcome then
      for _, message in ipairs(notes) do render_debug_log(message) end
    end
    last_render_window_outcome = outcome
    return found, title
  end
  if not reaper.JS_Window_Find then
    note("render_window_is_open | JS_Window_Find non disponibile")
    return finish(false)
  end

  local probes = {}
  local function add_probe(title, exact)
    if not title or title == "" then return end
    for _, probe in ipairs(probes) do
      if probe.title == title and probe.exact == exact then return end
    end
    probes[#probes + 1] = { title = title, exact = exact }
  end
  -- JS_Localize cerca per msgid ESATTO nella sezione ESATTA del language pack
  -- (template REAPER 7.82): se uno dei due e' sbagliato restituisce l'inglese
  -- invariato e la sonda non trova la finestra tradotta.
  local function add_localized_probe(english_title, exact, sections)
    if not reaper.JS_Localize then return end
    for _, section in ipairs(sections) do
      local ok, localized = pcall(reaper.JS_Localize, english_title, section)
      if ok and type(localized) == "string" then add_probe(localized, exact) end
    end
  end

  add_localized_probe("Render to File", true, { "DLG_506", "common" })
  add_probe("Render to File", true)
  add_localized_probe("Rendering to file...", false, { "DLG_124", "common" })
  add_probe("Rendering to file", false)
  add_localized_probe("Finished in ", false, { "render", "common" })
  add_probe("Finished in", false)

  for _, probe in ipairs(probes) do
    local hwnd = reaper.JS_Window_Find(probe.title, probe.exact)
    note("render_window_probe | title=" .. tostring(probe.title) .. " exact=" .. tostring(probe.exact) .. " hwnd=" .. tostring(hwnd))
    if hwnd then
      local visible = true
      if reaper.JS_Window_IsVisible then visible = reaper.JS_Window_IsVisible(hwnd) end
      note("render_window_probe_found | title=" .. tostring(probe.title) .. " visible=" .. tostring(visible) .. " hwnd=" .. tostring(hwnd))
      if should_activate and not visible and reaper.JS_Window_Show then
        reaper.JS_Window_Show(hwnd, "RESTORE")
        if reaper.JS_Window_IsVisible then visible = reaper.JS_Window_IsVisible(hwnd) end
        note("render_window_restore | title=" .. tostring(probe.title) .. " visible_after=" .. tostring(visible) .. " hwnd=" .. tostring(hwnd))
      end
      if visible then
        if should_activate and reaper.JS_Window_Show then reaper.JS_Window_Show(hwnd, "RESTORE") end
        if should_activate and reaper.JS_Window_SetForeground then reaper.JS_Window_SetForeground(hwnd) end
        note("render_window_is_open | true title=" .. tostring(probe.title) .. " hwnd=" .. tostring(hwnd))
        return finish(true, probe.title)
      end
    end
  end
  note("render_window_is_open | false")
  return finish(false)
end

-- Render Queue: i job vengono accodati usando la selezione nativa (Bounds 5 / &8)
-- tramite region_selection.set() e ripristinati con region_selection.restore_state().
-- Nessuna regione viene mai cancellata o ricreata dalla timeline.

local function save_render_settings_snapshot()
  local fields = {
    "RENDER_BOUNDSFLAG", "RENDER_STARTPOS", "RENDER_ENDPOS", "RENDER_ADDTOPROJ",
    "RENDER_SRATE", "RENDER_CHANNELS", "RENDER_SETTINGS", "RENDER_NORMALIZE",
    "RENDER_FADEIN", "RENDER_FADEOUT", "RENDER_PADSTART", "RENDER_PADEND"
  }
  local lines = {}
  for _, key in ipairs(fields) do
    lines[#lines + 1] = key .. "=" .. tostring(reaper.GetSetProjectInfo(0, key, 0, false))
  end
  local _, render_file = reaper.GetSetProjectInfo_String(0, "RENDER_FILE", "", false)
  local _, render_pattern = reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", "", false)
  lines[#lines + 1] = "RENDER_FILE=" .. tostring(render_file or "")
  lines[#lines + 1] = "RENDER_PATTERN=" .. tostring(render_pattern or "")
  reaper.SetProjExtState(0, EXT_SECTION, "previous_render_settings", table.concat(lines, "\n"))
end


local MIXDOWN_PRESETS = {
  { id = "wav24_project_mono", label = ZP_UI.T("WAV 24 Progetto mono"), format = "wav", sample_rate = "project", quality = "24", channels = "mono" },
  { id = "wav16_48_mono", label = "WAV 16 48 mono", format = "wav", sample_rate = "48000", quality = "16", channels = "mono" },
  { id = "wav24_48_mono", label = "WAV 24 48 mono", format = "wav", sample_rate = "48000", quality = "24", channels = "mono" },
  { id = "mp3_128_441_mono", label = "MP3 44.1 128 mono", format = "mp3", sample_rate = "44100", quality = "128", channels = "mono" },
  { id = "mp3_192_48_mono", label = "MP3 48 192 mono", format = "mp3", sample_rate = "48000", quality = "192", channels = "mono" },
  { id = "mp3_320_48_stereo", label = "MP3 48 320 stereo", format = "mp3", sample_rate = "48000", quality = "320", channels = "stereo" }
}

local function mixdown_project_get(key)
  local ok, value = reaper.GetProjExtState(0, EXT_SECTION, key)
  return ok == 1 and trim(value or "") or ""
end

local function mixdown_project_set(key, value)
  reaper.SetProjExtState(0, EXT_SECTION, key, tostring(value or ""))
end

local function mixdown_preset_by_id(id)
  if id == "mp3_120_441_mono" then id = "mp3_128_441_mono" end
  for _, preset in ipairs(MIXDOWN_PRESETS) do
    if preset.id == id then return preset end
  end
  return MIXDOWN_PRESETS[4]
end

function mixdown_settings()
  local preset_id = mixdown_project_get("mixdown_render_preset")
  if preset_id == "custom" then
    return {
      id = "custom",
      label = "Custom",
      format = mixdown_project_get("mixdown_render_format") ~= "" and mixdown_project_get("mixdown_render_format") or "mp3",
      sample_rate = mixdown_project_get("mixdown_render_sample_rate") ~= "" and mixdown_project_get("mixdown_render_sample_rate") or "44100",
      quality = mixdown_project_get("mixdown_render_quality") ~= "" and mixdown_project_get("mixdown_render_quality") or "128",
      channels = mixdown_project_get("mixdown_render_channels") ~= "" and mixdown_project_get("mixdown_render_channels") or "mono"
    }
  end
  return mixdown_preset_by_id(preset_id)
end

local function sample_rate_value(id)
  if id == "44100" then return 44100 end
  if id == "48000" then return 48000 end
  if id == "96000" then return 96000 end
  return 0
end

local function channels_value(id)
  return id == "stereo" and 2 or 1
end

local function mixdown_summary(settings)
  settings = settings or mixdown_settings()
  local sr = settings.sample_rate == "project" and ZP_UI.T("Progetto") or (settings.sample_rate == "44100" and "44.1" or (settings.sample_rate == "48000" and "48" or "96"))
  local fmt = string.upper(settings.format or "mp3")
  local quality = trim(settings.quality or "")
  if fmt == "MP3" and quality == "120" then quality = "128" end
  local ch = settings.channels == "stereo" and "stereo" or "mono"
  return trim(table.concat({ fmt, sr, quality, ch }, " "))
end

local function base64_encode(data)
  local b = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  return ((data:gsub(".", function(x)
    local r, byte = "", x:byte()
    for i = 8, 1, -1 do r = r .. (byte % 2 ^ i - byte % 2 ^ (i - 1) > 0 and "1" or "0") end
    return r
  end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
    if #x < 6 then return "" end
    local c = 0
    for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
    return b:sub(c + 1, c + 1)
  end) .. ({ "", "==", "=" })[#data % 3 + 1])
end

local function bytes_from_table(conf)
  local out = ""
  local len = conf.len or #conf
  for i = 1, len do out = out .. string.char(conf[i] or 0) end
  return out
end

local function encoded_mixdown_render_format(settings)
  settings = settings or mixdown_settings()
  if settings.format == "wav" then
    local depth = tonumber(settings.quality) or 24
    return base64_encode("evaw" .. bytes_from_table({ [1] = depth, [2] = 1 }))
  elseif settings.format == "mp3" then
    local bitrate = tonumber(settings.quality) or 128
    if bitrate == 120 then bitrate = 128 end
    return base64_encode("l3pm" .. bytes_from_table({
      [1] = bitrate, [2] = 0, [5] = 232, [6] = 3, [9] = 2,
      [13] = 255, [14] = 255, [15] = 255, [16] = 255, [17] = 4,
      [21] = bitrate, len = 28
    }))
  end
  return nil
end

local function apply_mixdown_render_settings()
  local settings = mixdown_settings()
  local encoded = encoded_mixdown_render_format(settings)
  if encoded then
    reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT", encoded, true)
    reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT2", "", true)
  end
  reaper.GetSetProjectInfo(0, "RENDER_SRATE", sample_rate_value(settings.sample_rate), true)
  reaper.GetSetProjectInfo(0, "RENDER_CHANNELS", channels_value(settings.channels), true)
end

local function copy_mixdown_settings(settings)
  settings = settings or mixdown_settings()
  return {
    id = settings.id or "custom",
    label = settings.label or "Custom",
    format = settings.format or "mp3",
    sample_rate = settings.sample_rate or "44100",
    quality = (settings.format == "mp3" and settings.quality == "120") and "128" or (settings.quality or "128"),
    channels = settings.channels or "mono"
  }
end

local function save_mixdown_settings(settings)
  settings = copy_mixdown_settings(settings)
  mixdown_project_set("mixdown_render_preset", "custom")
  mixdown_project_set("mixdown_render_format", settings.format)
  mixdown_project_set("mixdown_render_sample_rate", settings.sample_rate)
  mixdown_project_set("mixdown_render_quality", settings.quality)
  mixdown_project_set("mixdown_render_channels", settings.channels)
  apply_mixdown_render_settings()
end

local function render_folder_info_from_marker_row(group)
  if not (group and group.marker_only) then return nil end
  local parts = group.marker_folder_parts or { group.marker_name or "" }
  if raw_folder_path_parts(parts) == "Mixdown_Export" and trim(group.marker_name or "") == "" then
    parts = { project_name_without_ext() }
  end
  local raw_name = raw_folder_path_parts(parts)
  if trim(raw_name) == "" then raw_name = "Mixdown_Export" end
  local safe_path = sanitize_folder_path_parts(parts)
  local safe_name = safe_path:match("([^/]+)$") or safe_path
  return {
    raw_name = raw_name,
    safe_name = safe_name,
    safe_path = safe_path,
    source = "marker",
    marker_lane = group.marker_lane,
    relative = "Mixdown/" .. safe_path .. "/"
  }
end

local function mixdown_folder_path(info)
  local proj_dir = project_dir()
  if not proj_dir or not info then return nil end
  return proj_dir .. "/Mixdown/" .. (info.safe_path or info.safe_name)
end

local function directory_has_files(path)
  if not directory_exists(path) then return false end
  if reaper.EnumerateFiles then
    return reaper.EnumerateFiles(path, 0) ~= nil
  end
  return false
end

local function render_queue_files()
  local dir = reaper.GetResourcePath() .. sep .. "QueuedRenders"
  local files = {}
  local i = 0
  while true do
    local name = reaper.EnumerateFiles(dir, i)
    if not name then break end
    files[name] = true
    i = i + 1
  end
  return files
end

local function render_queue_count()
  local count = 0
  for _ in pairs(render_queue_files()) do count = count + 1 end
  return count
end

-- Per la finestra: il conteggio si rilegge dal disco al massimo due volte al secondo.
local queue_count_cache, queue_count_cache_time = 0, nil
local function render_queue_count_cached()
  local now = reaper.time_precise()
  if not queue_count_cache_time or now - queue_count_cache_time >= 0.5 then
    queue_count_cache, queue_count_cache_time = render_queue_count(), now
  end
  return queue_count_cache
end

local function mixdown_folder_status(info)
  if not info then return "gray", ZP_UI.T("nessuna sezione") end
  local path = mixdown_folder_path(info)
  if not path then return "red", ZP_UI.T("salva progetto") end
  if directory_exists(path) and directory_has_files(path) then return "yellow", ZP_UI.T("cartella con file") end
  if directory_exists(path) then return "green", ZP_UI.T("cartella pronta") end
  return "green", ZP_UI.T("cartella da creare")
end

-- Per la finestra: lo stato della cartella si ricontrolla sul disco al massimo due volte al
-- secondo, subito se cambia la sezione scelta.
local folder_status_cache = { info = false, time = nil }
local function mixdown_folder_status_cached(info)
  local now = reaper.time_precise()
  local c = folder_status_cache
  if c.info ~= (info or false) or not c.time or now - c.time >= 0.5 then
    c.info, c.time = info or false, now
    c.color, c.label = mixdown_folder_status(info)
  end
  return c.color, c.label
end

local function csv_escape(value)
  value = tostring(value or "")
  if value:find('[,"\n\r]') then return '"' .. value:gsub('"', '""') .. '"' end
  return value
end

local function csv_parse_line(line)
  local out, value, i, quoted = {}, "", 1, false
  line = tostring(line or "")
  while i <= #line do
    local ch = line:sub(i, i)
    if quoted then
      if ch == '"' then
        if line:sub(i + 1, i + 1) == '"' then
          value = value .. '"'
          i = i + 1
        else
          quoted = false
        end
      else
        value = value .. ch
      end
    else
      if ch == '"' and value == "" then
        quoted = true
      elseif ch == "," then
        out[#out + 1] = value
        value = ""
      else
        value = value .. ch
      end
    end
    i = i + 1
  end
  out[#out + 1] = value
  return out
end

local function report_time(seconds)
  local value = math.max(0, tonumber(seconds) or 0)
  local hours = math.floor(value / 3600)
  local minutes = math.floor((value - hours * 3600) / 60)
  local secs = value - hours * 3600 - minutes * 60
  return string.format("%02d:%02d:%06.3f", hours, minutes, secs)
end

local function save_mixdown_index_csv(regions, folder, out_dir, settings, extension)
  regions = real_mixdown_regions(regions)
  local proj_dir = project_dir()
  if not proj_dir then return nil, ZP_UI.T("Progetto non salvato") end
  local mixdown_root = proj_dir .. "/Mixdown"
  ensure_directory(mixdown_root)
  local folder_path = tostring((folder and folder.safe_path) or (folder and folder.safe_name) or "")
  local lane1_folder = folder_path:match("^([^/]+)") or ""
  if lane1_folder == "" then lane1_folder = sanitize_folder_name((folder and folder.raw_name) or project_name_without_ext()) end
  local index_dir = mixdown_root .. "/" .. lane1_folder
  ensure_directory(index_dir)
  local index_path = index_dir .. "/Mixdown_Index.csv"
  local header = "Aggiornato,Progetto,Sezione,Cartella,Formato,Regione,Start,End,Durata,File previsto,Presente"
  local current_keys = {}
  for _, region in ipairs(regions or {}) do
    local start_pos = tonumber(region.pos) or 0
    local end_pos = tonumber(region.rgn_end) or start_pos
    local key = table.concat({
      tostring(folder.relative or out_dir or ""),
      tostring(region.name or ""),
      report_time(start_pos),
      report_time(end_pos)
    }, "\t")
    current_keys[key] = true
  end

  local kept = {}
  local existing = io.open(index_path, "r")
  if existing then
    for line in existing:lines() do
      if line ~= "" and line ~= header then
        local cols = csv_parse_line(line)
        local key = table.concat({
          tostring(cols[4] or ""),
          tostring(cols[6] or ""),
          tostring(cols[7] or ""),
          tostring(cols[8] or "")
        }, "\t")
        if not current_keys[key] then
          if #cols < 11 then
            cols[11] = ""
            local normalized = {}
            for ci = 1, 11 do normalized[ci] = csv_escape(cols[ci] or "") end
            kept[#kept + 1] = table.concat(normalized, ",")
          else
            kept[#kept + 1] = line
          end
        end
      end
    end
    existing:close()
  end

  local now = os.date("%Y-%m-%d %H:%M:%S")
  local rows = { header }
  for _, line in ipairs(kept) do rows[#rows + 1] = line end
  for _, region in ipairs(regions or {}) do
    local start_pos = tonumber(region.pos) or 0
    local end_pos = tonumber(region.rgn_end) or start_pos
    local duration = math.max(0, end_pos - start_pos)
    local file_name = tostring(region.name or "") .. extension
    local present = ""
    local present_file = io.open((out_dir or "") .. sep .. file_name, "rb")
    if present_file then
      present_file:close()
      present = "X"
    end
    rows[#rows + 1] = table.concat({
      csv_escape(now),
      csv_escape(project_name_without_ext()),
      csv_escape(folder.raw_name or folder.safe_name or ""),
      csv_escape(folder.relative or out_dir or ""),
      csv_escape(mixdown_summary(settings)),
      csv_escape(region.name or ""),
      csv_escape(report_time(start_pos)),
      csv_escape(report_time(end_pos)),
      csv_escape(string.format("%.3f", duration)),
      csv_escape(file_name),
      csv_escape(present)
    }, ",")
  end

  local file, err = io.open(index_path, "w")
  if not file then return nil, err or ZP_UI.T("Impossibile scrivere Mixdown_Index.csv") end
  file:write(table.concat(rows, "\n"))
  file:write("\n")
  file:close()
  reaper.SetProjExtState(0, EXT_SECTION, "mixdown_index_csv", index_path)
  return index_path, nil
end

local function file_exists(path)
  local f = io.open(path, "rb")
  if f then f:close(); return true end
  return false
end

local function expected_mixdown_files(regions, out_dir, settings)
  regions = real_mixdown_regions(regions)
  local extension = settings.format == "wav" and ".wav" or settings.format == "flac" and ".flac" or ".mp3"
  local files = {}
  for _, region in ipairs(regions or {}) do
    files[#files + 1] = out_dir .. "/" .. tostring(region.name or "") .. extension
  end
  return files
end

local function all_expected_mixdown_files_exist(regions, out_dir, settings)
  local files = expected_mixdown_files(regions, out_dir, settings)
  if #files == 0 then return false, files end
  for _, path in ipairs(files) do
    if not file_exists(path) then return false, files end
  end
  return true, files
end

local function save_mixdown_reports(regions, folder, out_dir, settings_override)
  regions = real_mixdown_regions(regions)
  local settings = settings_override or mixdown_settings()
  local extension = settings.format == "wav" and ".wav" or settings.format == "flac" and ".flac" or ".mp3"
  local proj_dir = project_dir()
  if not proj_dir then return nil, ZP_UI.T("Progetto non salvato") end

  local mixdown_root = proj_dir .. "/Mixdown"
  local dest_dir = directory_exists(mixdown_root) and mixdown_root or proj_dir
  if not directory_exists(mixdown_root) then
    ensure_directory(mixdown_root)
    if directory_exists(mixdown_root) then dest_dir = mixdown_root end
  end

  local index_path, index_err = nil, nil
  if bool_from_state(reaper.GetExtState(EXT_SECTION, "mixdown_index_enabled"), false) then
    index_path, index_err = save_mixdown_index_csv(regions, folder, out_dir, settings, extension)
  else
    reaper.SetProjExtState(0, EXT_SECTION, "mixdown_index_csv", "")
  end

  if not bool_from_state(reaper.GetExtState(EXT_SECTION, "mixdown_log_enabled"), false) then
    -- Log OFF is an intentional skip, not a failed CSV write.
    return nil, nil, nil, index_path, index_err, true
  end

  local history_path = dest_dir .. "/Mixdown_History.csv"
  local created = os.date("%Y-%m-%d %H:%M:%S")
  local file_existed = file_exists(history_path)

  local c, csv_err = io.open(history_path, "a")
  if not c then return nil, csv_err or ZP_UI.T("Impossibile scrivere Mixdown_History.csv"), nil, index_path, index_err end

  if not file_existed then
    c:write("Data e Ora,Progetto,Sezione,Cartella Destinazione,Regione,Start,End,Durata,Durata sec\n")
  end

  for _, region in ipairs(regions or {}) do
    local start_pos = tonumber(region.pos) or 0
    local end_pos = tonumber(region.rgn_end) or start_pos
    local duration = math.max(0, end_pos - start_pos)
    local row = table.concat({
      csv_escape(created),
      csv_escape(project_name_without_ext()),
      csv_escape(folder.raw_name or folder.safe_name or ""),
      csv_escape(folder.relative or out_dir),
      csv_escape(region.name or ""),
      csv_escape(report_time(start_pos)),
      csv_escape(report_time(end_pos)),
      csv_escape(report_time(duration)),
      csv_escape(string.format("%.3f", duration))
    }, ",")
    c:write(row .. "\n")
  end
  c:close()

  reaper.SetProjExtState(0, EXT_SECTION, "mixdown_report_txt", "")
  reaper.SetProjExtState(0, EXT_SECTION, "mixdown_report_csv", history_path)
  if index_path then reaper.SetProjExtState(0, EXT_SECTION, "mixdown_index_csv", index_path) end
  return history_path, nil, history_path, index_path, index_err
end

local function setup_mixdown_render_target(groups, folder_override, action_label, allow_all_regions_fallback, queue_snapshot_mode, enable_preroll_warmup)
  enable_preroll_warmup = enable_preroll_warmup and true or false
  local rows = region_rows_for_render(groups)
  render_debug_log(string.format(
    "setup_mixdown_render_target | start action=%s groups=%d rows=%d fallback=%s queue_snapshot=%s warmup=%s",
    log_escape(action_label or ""),
    #(groups or {}),
    #rows,
    tostring(allow_all_regions_fallback),
    tostring(queue_snapshot_mode),
    tostring(enable_preroll_warmup)
  ))
  if #rows == 0 then
    render_debug_log("setup_mixdown_render_target | stop nessuna regione valida")
    speak(ZP_UI.T("Nessuna regione valida da preparare per il render."))
    return false
  end

  local regions = matching_export_regions(groups)
  if #regions == 0 then
    render_debug_log("setup_mixdown_render_target | stop nessuna regione allineata")
    reaper.ShowMessageBox(
      ZP_UI.T("Non trovo regioni gia' create/allineate nel progetto.\n\nPrima usa 'Crea regioni', oppure verifica che le regioni esistenti combacino con l'anteprima."),
      SCRIPT_TITLE,
      0
    )
    return false
  end

  if enable_preroll_warmup then
    regions = prepend_warmup_region(regions, groups)
    render_debug_log("setup_mixdown_render_target | warmup region prepended regions=" .. tostring(#regions))
    if reaper.JS_Window_Find and reaper.JS_Window_Show then
      local title = reaper.JS_Localize and reaper.JS_Localize("Region/Marker Manager", "common") or "Region/Marker Manager"
      local manager = reaper.JS_Window_Find(title, true)
      if manager then
        local was_visible = reaper.JS_Window_IsVisible and reaper.JS_Window_IsVisible(manager)
        reaper.Main_OnCommand(40326, 0) -- close
        reaper.Main_OnCommand(40326, 0) -- open
        manager = reaper.JS_Window_Find(title, true)
        if manager and not was_visible then reaper.JS_Window_Show(manager, "HIDE") end
      end
    end
  else
    delete_warmup_regions()
    delete_warmup_items()
    delete_warmup_source()
  end

  local bad_names = problematic_region_names(real_mixdown_regions(regions))
  if #bad_names > 0 then
    local preview = {}
    for i = 1, math.min(#bad_names, 12) do preview[#preview + 1] = "- " .. bad_names[i] end
    if #bad_names > 12 then preview[#preview + 1] = string.format(ZP_UI.T("... altre %d"), #bad_names - 12) end
    local msg = ZP_UI.T("Alcune regioni contengono caratteri potenzialmente problematici per i nomi file.\n\n") ..
      table.concat(preview, "\n") ..
      ZP_UI.T("\n\nNon le modifico automaticamente. REAPER o il sistema operativo potrebbero rifiutare o adattare i nomi finali.\n\nProcedere comunque ") .. tostring(action_label or ZP_UI.T("preparando il render")) .. "?"
    if reaper.ShowMessageBox(msg, SCRIPT_TITLE, 4) ~= 6 then return false end
  end

  local proj_dir = project_dir()
  if not proj_dir then
    render_debug_log("setup_mixdown_render_target | stop progetto non salvato")
    reaper.ShowMessageBox(ZP_UI.T("Salva prima il progetto: la cartella Mixdown viene creata accanto al file .RPP."), SCRIPT_TITLE, 0)
    return false
  end

  local folder = folder_override or render_folder_info(groups)
  local out_dir = mixdown_folder_path(folder)
  render_debug_log(string.format(
    "setup_mixdown_render_target | target folder=%s out_dir=%s",
    log_escape((folder and (folder.relative or folder.safe_name or folder.raw_name)) or ""),
    log_escape(out_dir or "")
  ))
  if not ensure_directory(out_dir) then
    render_debug_log("setup_mixdown_render_target | stop impossibile creare cartella")
    reaper.ShowMessageBox(ZP_UI.T("Non riesco a creare la cartella:\n") .. out_dir, SCRIPT_TITLE, 0)
    return false
  end

  save_render_settings_snapshot()

  local selected_ok, select_err, selected_count = region_selection.set(regions, not queue_snapshot_mode)
  render_debug_log(string.format(
    "setup_mixdown_render_target | project region selection ok=%s count=%s err=%s",
    tostring(selected_ok),
    tostring(selected_count),
    log_escape(select_err or "")
  ))

  if selected_ok or selected_count ~= nil then
    local expected_selected_count = #real_mixdown_regions(regions)
    if not selected_ok or selected_count ~= expected_selected_count then
      if enable_preroll_warmup then
        delete_warmup_regions()
        delete_warmup_items()
        delete_warmup_source()
        reaper.UpdateArrange()
      end
      reaper.ShowMessageBox(
        (select_err or string.format(
          ZP_UI.T("REAPER ha selezionato %d regioni, ma il render ne richiede %d."),
          selected_count, expected_selected_count
        )) .. ZP_UI.T("\n\nRender interrotto."),
        SCRIPT_TITLE,
        0
      )
      return false
    end
    reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", 5, true) -- Selected regions
  else
    if not allow_all_regions_fallback then
      render_debug_log("setup_mixdown_render_target | stop no fallback select_err=" .. log_escape(select_err or ""))
      reaper.ShowMessageBox(
        tostring(select_err or ZP_UI.T("Selezione regioni non disponibile")) ..
        ZP_UI.T("\n\nNon aggiungo alla Render Queue per evitare una coda troppo ampia o sbagliata. Installa/attiva JS_ReaScript oppure usa 'Render' e controlla manualmente."),
        SCRIPT_TITLE,
        0
      )
      return false
    end
    local msg = tostring(select_err or ZP_UI.T("Selezione regioni non disponibile")) ..
      ZP_UI.T("\n\nPosso aprire Render to File su TUTTE le regioni del progetto, ma controlla bene prima di premere Render.\n\nProcedere comunque?")
    if reaper.ShowMessageBox(msg, SCRIPT_TITLE, 4) ~= 6 then return false end
    reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", 3, true) -- Project regions
    render_debug_log("setup_mixdown_render_target | fallback tutte le regioni accettato")
  end

  if queue_snapshot_mode then
    reaper.GetSetProjectInfo(0, "RENDER_QDELAY", 0, true) -- Immunità da ritardi/suffissi localizzati nel job
  end
  reaper.GetSetProjectInfo(0, "RENDER_SETTINGS", 0, true) -- Master mix
  reaper.GetSetProjectInfo(0, "RENDER_ADDTOPROJ", 0, true)
  apply_mixdown_render_settings()
  reaper.GetSetProjectInfo(0, "RENDER_FADEIN", 0, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_FILE", out_dir, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", "$region", true)

  reaper.SetProjExtState(0, EXT_SECTION, "mixdown_pending_report_folder", out_dir)
  reaper.SetProjExtState(0, EXT_SECTION, "mixdown_pending_report_section", folder.raw_name or folder.safe_name or "")
  reaper.SetProjExtState(0, EXT_SECTION, "mixdown_pending_report_note", ZP_UI.T("Report CSV audio da generare dopo render/dry run."))

  local detail = selected_ok and string.format(ZP_UI.T("%d regioni selezionate"), selected_count or #regions) or ZP_UI.T("tutte le regioni del progetto")
  render_debug_project_state("setup_mixdown_render_target | ready detail=" .. detail)
  return true, folder, detail, nil, regions
end

local function prepare_render_mixdown(groups, folder_override, enable_preroll_warmup)
  render_debug_log(string.format(
    "prepare_render_mixdown | start groups=%d warmup=%s folder=%s",
    #(groups or {}),
    tostring(enable_preroll_warmup and true or false),
    log_escape((folder_override and (folder_override.relative or folder_override.safe_name or folder_override.raw_name)) or "")
  ))
  local already_open, render_window_title = render_window_is_open(true)
  if already_open then
    render_debug_log("prepare_render_mixdown | stop render gia aperto title=" .. tostring(render_window_title or ""))
    reaper.ShowMessageBox(ZP_UI.T("Ho trovato una finestra render visibile o ripristinabile (") .. tostring(render_window_title or "Render") .. ZP_UI.T(").\n\nL'ho riportata davanti se possibile: chiudila prima di aprire un nuovo Render to File. Questo evita la doppia finestra che puo' bloccare REAPER."), SCRIPT_TITLE, 0)
    return false
  end
  local ok, folder, detail, report_path, regions = setup_mixdown_render_target(groups, folder_override, ZP_UI.T("preparando Render to File"), true, false, enable_preroll_warmup)
  if not ok then
    render_debug_log("prepare_render_mixdown | setup fallito")
    return false
  end
  render_debug_project_state("prepare_render_mixdown | before Main_OnCommand 40015")
  reaper.Main_OnCommand(40015, 0) -- File: Render project to disk... apre Render to File, non avvia il render
  render_debug_project_state("prepare_render_mixdown | after Main_OnCommand 40015")
  return true, folder, regions
end

local function add_mixdown_section_to_queue(groups, folder_override)
  render_debug_log(string.format(
    "add_mixdown_section_to_queue | start groups=%d folder=%s",
    #(groups or {}),
    log_escape((folder_override and (folder_override.relative or folder_override.safe_name or folder_override.raw_name)) or "")
  ))

  local target_folder = folder_override or render_folder_info(groups)
  local target_dir = mixdown_folder_path(target_folder)
  if target_dir and directory_exists(target_dir) and directory_has_files(target_dir) then
    local folder_label = target_folder.relative or target_folder.safe_path or target_folder.safe_name or "Mixdown"
    local msg = ZP_UI.T("La cartella di destinazione contiene gia' file:\n") .. folder_label ..
      ZP_UI.T("\n\nNon elimino ne' sovrascrivo file dal Gestore Progetto. Se continui, REAPER puo' chiederti come gestire i nomi gia' esistenti.\n\nAggiungere comunque il job alla Render Queue?")
    render_debug_log("add_mixdown_section_to_queue | destinazione con file=" .. log_escape(target_dir))
    if reaper.ShowMessageBox(msg, SCRIPT_TITLE, 4) ~= 6 then
      render_debug_log("add_mixdown_section_to_queue | annullato: destinazione con file")
      return false
    end
  end

  -- Salva selezione e impostazioni correnti per ripristinarle fedelmente dopo l'accodamento
  local saved_sel = region_selection.save_state()
  local prev_qdelay = reaper.GetSetProjectInfo(0, "RENDER_QDELAY", 0, false)
  local prev_bounds = reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", 0, false)
  local _, prev_file = reaper.GetSetProjectInfo_String(0, "RENDER_FILE", "", false)
  local _, prev_pattern = reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", "", false)

  local ok, folder, detail, report_path, regions = setup_mixdown_render_target(groups, target_folder, ZP_UI.T("aggiungendo la sezione alla Render Queue"), false, true)
  if not ok then
    render_debug_log("add_mixdown_section_to_queue | setup fallito")
    region_selection.restore_state(saved_sel)
    return false
  end
  local before = render_queue_files()
  local before_count = 0
  for _ in pairs(before) do before_count = before_count + 1 end
  render_debug_log("add_mixdown_section_to_queue | before queue files=" .. tostring(before_count))

  -- Accoda direttamente usando Bounds 5 (Selected regions) con le sole regioni della sezione selezionate (&8).
  -- Nessuna regione viene cancellata o ricreata: GUID, corsie e metadati restano intatti al 100%.
  render_debug_project_state("add_mixdown_section_to_queue | before ADD_TO_RENDER_QUEUE_CMD")
  reaper.Main_OnCommand(ADD_TO_RENDER_QUEUE_CMD, 0)

  -- Ripristino immediato dello stato della timeline del progetto attivo
  reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", prev_bounds, true)
  reaper.GetSetProjectInfo(0, "RENDER_QDELAY", prev_qdelay, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_FILE", prev_file, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", prev_pattern, true)
  region_selection.restore_state(saved_sel)
  reaper.UpdateArrange()

  local after = render_queue_files()
  local queued = 0
  for name in pairs(after) do
    if not before[name] then queued = queued + 1 end
  end
  render_debug_log("add_mixdown_section_to_queue | queued_delta=" .. tostring(queued))
  if queued == 0 then
    render_debug_log("add_mixdown_section_to_queue | stop nessun job creato")
    reaper.ShowMessageBox(ZP_UI.T("REAPER non ha creato alcun job nella Render Queue.\n\nControlla che il progetto sia salvato e che il formato Render sia valido."), SCRIPT_TITLE, 0)
    return false
  end
  notify_status(string.format(ZP_UI.T("Aggiunto un job alla Render Queue: %s, %d regioni selezionate. Zero regioni alterate."), folder.relative, #real_mixdown_regions(regions)))
  return true
end

local hovered_button_help = nil

local BUTTON_HELP = {
  ["?"] = ZP_UI.T("Apre la guida del Gestore Progetto."),
  [ZP_UI.T("Selezione")] = ZP_UI.T("Sceglie la sezione o le regioni da preparare per il mixdown."),
  [ZP_UI.T("Crea Regioni")] = ZP_UI.T("Crea le regioni a partire dagli item raccolti e dai nomi inseriti."),
  [ZP_UI.T("Crea Selez.")] = ZP_UI.T("Crea le regioni solo per le righe selezionate nell'anteprima."),
  ["Index"] = ZP_UI.T("Attiva o disattiva l'aggiornamento del Mixdown Index CSV."),
  ["Render"] = ZP_UI.T("Prepara il mixdown selezionato e apre la finestra Render to File."),
  ["+ Queue"] = ZP_UI.T("Aggiunge alla Render Queue un job per ciascuna sezione selezionata."),
  ["Set"] = ZP_UI.T("Apre le impostazioni di formato, qualità, frequenza e canali del mixdown."),
  ["Que"] = ZP_UI.T("Apre la Render Queue di REAPER."),
  [ZP_UI.T("Copia ON")] = ZP_UI.T("ZP Render & Copy e' aperto con la copia automatica accesa: i render vanno anche nella cartella di consegna. Clic: mostra Render & Copy."),
  [ZP_UI.T("Copia OFF")] = ZP_UI.T("ZP Render & Copy e' chiuso o ha la copia automatica spenta: i render restano solo in Mixdown. Clic: apre Render & Copy."),
  [ZP_UI.T("Incolla lista")] = ZP_UI.T("Incolla i nomi dagli appunti, a partire dalla riga scelta."),
  [ZP_UI.T("Svuota lista")] = ZP_UI.T("Un clic: annulla l'ultimo inserimento. Doppio clic: azzera tutti i nomi della lista."),
  ["Item"] = ZP_UI.T("Usa gli item selezionati come sorgente."),
  [ZP_UI.T("Tracce")] = ZP_UI.T("Usa gli item delle tracce selezionate come sorgente."),
  ["Folder+"] = ZP_UI.T("Usa le tracce selezionate e le relative sottotracce folder."),
  [ZP_UI.T("Tutte")] = ZP_UI.T("Usa tutti gli item del progetto come sorgente."),
  ["Video"] = ZP_UI.T("Include o esclude i file video dalla raccolta."),
  [ZP_UI.T("No muti")] = ZP_UI.T("Include o esclude gli item sulle tracce mute."),
  [ZP_UI.T("Rimuovi export")] = ZP_UI.T("Attiva la rimozione delle vecchie regioni export create da questo script."),
  ["Marker"] = ZP_UI.T("Attiva o disattiva la creazione di un marker all'inizio di ogni regione."),
  [ZP_UI.T("N. + nome")] = ZP_UI.T("Aggiunge il numero della regione al nome durante la creazione."),
  ["Sel"] = ZP_UI.T("Attiva la riproduzione automatica quando selezioni una regione."),
  ["Play"] = ZP_UI.T("Riproduce la regione selezionata."),
  [ZP_UI.T("Salva")] = ZP_UI.T("Applica ai marker di regione i nomi in bozza, aggiorna il progetto e conserva le impostazioni."),
  ["OK"] = ZP_UI.T("Conferma il salvataggio appena completato."),
  ["Log"] = ZP_UI.T("Attiva o disattiva il registro Mixdown History."),
  [ZP_UI.T("Annulla")] = ZP_UI.T("Chiude la finestra o annulla le modifiche correnti."),
  [ZP_UI.T("Chiudi")] = ZP_UI.T("Chiude la guida rapida."),
  ["WAV"] = ZP_UI.T("Seleziona il formato WAV per il mixdown."),
  ["MP3"] = ZP_UI.T("Seleziona il formato MP3 per il mixdown."),
  [ZP_UI.T("Progetto")] = ZP_UI.T("Usa la frequenza di campionamento del progetto."),
  ["44.1"] = ZP_UI.T("Imposta la frequenza di campionamento a 44,1 kHz."),
  ["48"] = ZP_UI.T("Imposta la frequenza di campionamento a 48 kHz."),
  ["96"] = ZP_UI.T("Imposta la frequenza di campionamento a 96 kHz."),
  ["Mono"] = ZP_UI.T("Esporta il mixdown in mono."),
  ["Stereo"] = ZP_UI.T("Esporta il mixdown in stereo."),
  ["16 bit"] = ZP_UI.T("Imposta la profondità WAV a 16 bit."),
  ["24 bit"] = ZP_UI.T("Imposta la profondità WAV a 24 bit."),
  ["32 bit"] = ZP_UI.T("Imposta la profondità WAV a 32 bit."),
}

-- Collegamento con ZP Render & Copy (render_copy/ZP_RenderCopy.lua). Render & Copy pubblica in
-- ExtState ZP_RENDER_COPY: "aperto" = ora reaper.time_precise() rinnovata ogni 0,5 s mentre la
-- finestra e' aperta; "service" = on se la copia automatica e' accesa. La cartella di consegna
-- del progetto e' in ProjExtState ZP_RENDER_COPY/DESTINATION.
-- Tutto in una tabella: il chunk principale e' vicino al limite di 200 variabili locali di Lua.
local RenderCopy = {
  section = "ZP_RENDER_COPY",
  title = "ZP Render & Copy",
  stale = 3.0,
  skip = {},
  gestore_stamp = 0,
  last_req_seq = tonumber(reaper.GetExtState("ZP_RENDER_COPY", "request_render_seq")) or 0,
  trigger_render = false
}

function RenderCopy.publish_gestore(force)
  local now = reaper.time_precise()
  if not force and (now - RenderCopy.gestore_stamp) < 0.5 then return end
  RenderCopy.gestore_stamp = now
  reaper.SetExtState(RenderCopy.section, "gestore_open", string.format("%.3f", now), false)
  reaper.SetExtState(RenderCopy.section, "gestore_format", mixdown_summary(), false)
end

function RenderCopy.clear_gestore()
  RenderCopy.gestore_stamp = 0
  reaper.SetExtState(RenderCopy.section, "gestore_open", "", false)
  reaper.SetExtState(RenderCopy.section, "gestore_format", "", false)
end

function RenderCopy.consume_render_request()
  local seq = tonumber(reaper.GetExtState(RenderCopy.section, "request_render_seq")) or 0
  if seq ~= RenderCopy.last_req_seq then
    RenderCopy.last_req_seq = seq
    return seq > 0
  end
  return false
end

function RenderCopy.state()
  local stamp = tonumber(reaper.GetExtState(RenderCopy.section, "aperto"))
  local open = stamp ~= nil and math.abs(reaper.time_precise() - stamp) < RenderCopy.stale
  local copying = open and reaper.GetExtState(RenderCopy.section, "service") == "on"
  return open, copying
end

function RenderCopy.destination(proj)
  local n, dest = reaper.GetProjExtState(proj or 0, RenderCopy.section, "DESTINATION")
  if (n or 0) > 0 and trim(dest) ~= "" then return dest end
  return nil
end

function RenderCopy.open()
  apply_mixdown_render_settings()
  RenderCopy.publish_gestore(true)
  if RenderCopy.state() then
    -- Gia' aperto: rilanciarlo farebbe chiedere a REAPER se terminarlo. Lo si porta davanti se si puo'.
    if reaper.JS_Window_Find and reaper.JS_Window_SetForeground then
      local hwnd = reaper.JS_Window_Find(RenderCopy.title, true)
      if hwnd then reaper.JS_Window_SetForeground(hwnd) end
    end
    notify_status(ZP_UI.T("ZP Render & Copy e' gia' aperto."))
    return true
  end
  local path = script_dir() .. sep .. "render_copy" .. sep .. "ZP_RenderCopy.lua"
  local f = io.open(path, "r")
  if not f then
    reaper.ShowMessageBox(ZP_UI.T("Non trovo ZP Render & Copy:\n") .. path .. ZP_UI.T("\n\nReinstalla ZP Studio Suite."), SCRIPT_TITLE, 0)
    return false
  end
  f:close()
  local id = reaper.AddRemoveReaScript and reaper.AddRemoveReaScript(true, 0, path, true) or 0
  if not id or id == 0 then
    reaper.ShowMessageBox(ZP_UI.T("Non riesco ad avviare ZP Render & Copy:\n") .. path, SCRIPT_TITLE, 0)
    return false
  end
  reaper.Main_OnCommand(id, 0)
  return true
end

-- RenderCopy.skip: progetti (per tab) per cui si e' scelto "continua senza copia": non si chiede di nuovo finche'
-- la finestra del Gestore resta aperta, o finche' la copia non torna accesa.

-- Prima di Render e + Queue: se il progetto ha una cartella di consegna ma la copia automatica
-- non e' attiva, lo dice. Restituisce false se l'utente annulla.
function RenderCopy.confirm(what)
  local proj = reaper.EnumProjects(-1)
  if not proj or not RenderCopy.destination(proj) then return true end
  local key = tostring(proj)
  local open, copying = RenderCopy.state()
  if copying then
    RenderCopy.skip[key] = nil
    return true
  end
  if RenderCopy.skip[key] then return true end
  if not open then
    local answer = reaper.ShowMessageBox(
      ZP_UI.T("Questo progetto ha una cartella di consegna, ma ZP Render & Copy e' chiuso:\n") ..
      ZP_UI.T("i file del ") .. what .. ZP_UI.T(" resterebbero solo in Mixdown.\n\n") ..
      ZP_UI.T("Si' = apri Render & Copy e continua\n") ..
      ZP_UI.T("No = continua senza copia\n") ..
      ZP_UI.T("Annulla = non fare niente"), SCRIPT_TITLE, 3)
    if answer == 6 then
      RenderCopy.open()
      return true
    elseif answer == 7 then
      RenderCopy.skip[key] = true
      return true
    end
    return false
  end
  local answer = reaper.ShowMessageBox(
    ZP_UI.T("ZP Render & Copy e' aperto ma la copia automatica e' spenta:\n") ..
    ZP_UI.T("i file del ") .. what .. ZP_UI.T(" resterebbero solo in Mixdown.\n\n") ..
    ZP_UI.T("OK = continua senza copia\n") ..
    ZP_UI.T("Annulla = non fare niente (accendi la copia in Render & Copy e riprova)"), SCRIPT_TITLE, 1)
  if answer == 1 then
    RenderCopy.skip[key] = true
    return true
  end
  return false
end

local function draw_button(rect, label, active, enabled, clicked, style, help_text)
  local text = tostring(label or "")
  local help = help_text or BUTTON_HELP[text]
  if not help and text:match("^%d+$") then help = ZP_UI.T("Imposta il bitrate MP3 a ") .. text .. ZP_UI.T(" kbps.") end
  if not help then
    local start_row = text:match("^Incolla da (%d+)$") or text:match("^Paste from (%d+)$")
    if start_row then help = ZP_UI.T("Incolla i nomi dagli appunti a partire dalla riga ") .. start_row .. "." end
  end
  if not help and (text == "" and style == "stop") then help = ZP_UI.T("Ferma la riproduzione della regione.") end
  if not help then help = ZP_UI.T("Applica l'opzione “") .. text .. ZP_UI.T("” al mixdown.") end
  if rect and gfx.mouse_x >= rect.x and gfx.mouse_x <= rect.x + rect.w and gfx.mouse_y >= rect.y and gfx.mouse_y <= rect.y + rect.h then
    hovered_button_help = help
  end
  if style == "flag" or style == "radio" then return ZP_UI.draw_flag(rect, label, active, enabled, clicked, style) end
  return ZP_UI.draw_button(rect, label, active, enabled, clicked, style)
end

local function draw_icon_label_button(rect, caption, active, enabled, clicked, style, help_key, icon_kind)
  rect.no_icon = true
  rect.font = math.floor(15 * 1.15 + 0.5)
  local hit = draw_button(rect, "", active, enabled, clicked, style, BUTTON_HELP[help_key] or help_key)
  local k = rect.h / 30
  local cx, cy = rect.x + rect.w / 2, rect.y + 11 * k
  gfx.set(0.94, 0.97, 1.00, enabled and 1 or 0.50)
  if icon_kind == "play" then
    ZP_UI.draw_symbol("play", cx, cy, 14 * k)
  elseif icon_kind == "stop" then
    ZP_UI.draw_symbol("stop", cx, cy, 14 * k)
  elseif icon_kind == "save" then
    local w, h = 15 * k, 15 * k
    gfx.rect(cx - w / 2, cy - h / 2, w, h, false)
    gfx.rect(cx - 4 * k, cy - 7 * k, 8 * k, 5 * k, true)
    gfx.rect(cx - 4 * k, cy + 2 * k, 8 * k, 4 * k, false)
  elseif icon_kind == "select" then
    gfx.set(1.00, 0.78, 0.28, enabled and 1 or 0.5)
    gfx.line(cx - 7 * k, cy - 7 * k, cx - 7 * k, cy + 7 * k)
    gfx.triangle(cx - 6 * k, cy - 7 * k, cx + 1 * k, cy - 5 * k, cx - 6 * k, cy - 1 * k)
    gfx.set(0.90, 0.98, 1.00, enabled and 1 or 0.5)
    ZP_UI.draw_symbol("play", cx + 4 * k, cy, 12 * k)
  end
  local band_y = rect.y + math.floor(rect.h * 0.59)
  gfx.set(0.015, 0.025, 0.04, 0.88)
  gfx.rect(rect.x + 1, band_y, rect.w - 2, rect.y + rect.h - band_y - 1, true)
  gfx.setfont(1, "Arial", math.floor(12 * 1.15 + 0.5), "b")
  gfx.set(0.98, 0.99, 1.00, enabled and 1 or 0.72)
  local text = fit_text(caption, rect.w - 8)
  local tw = gfx.measurestr(text)
  gfx.x, gfx.y = rect.x + (rect.w - tw) / 2, band_y + 1
  gfx.drawstr(text)
  return hit
end

local function draw_export_icon(x, y, size)
  gfx.set(0.10, 0.42, 0.48, 1)
  gfx.rect(x, y, size, size, true)
  gfx.set(0.05, 0.18, 0.22, 1)
  gfx.rect(x, y, size, size, false)
  gfx.set(0.92, 0.88, 0.70, 1)
  local pad = math.max(5, math.floor(size * 0.17))
  gfx.rect(x + pad, y + pad + 2, size - pad * 2, size - pad * 2 - 4, false)
  gfx.line(x + pad, y + size * 0.46, x + size - pad, y + size * 0.46)
  gfx.line(x + size * 0.38, y + pad + 2, x + size * 0.38, y + size - pad - 2)
  gfx.line(x + size * 0.62, y + pad + 2, x + size * 0.62, y + size - pad - 2)
end

local function draw_v_scroll(box, total, visible, scroll)
  if total <= visible or visible <= 0 then return end
  local track_x = box.x + box.w - 8
  local track_y = box.y + 6
  local track_h = math.max(20, box.h - 12)
  local thumb_h = math.max(24, math.floor(track_h * (visible / total)))
  local max_scroll = math.max(1, total - visible)
  local thumb_y = track_y + math.floor((track_h - thumb_h) * (scroll / max_scroll))
  gfx.set(0.18, 0.18, 0.23, 1)
  gfx.rect(track_x, track_y, 4, track_h, true)
  gfx.set(0.30, 0.58, 0.72, 1)
  gfx.rect(track_x, thumb_y, 4, thumb_h, true)
end

local KEY_BACKSPACE = 8
local KEY_DELETE = 6579564
local KEY_LEFT = 1818584692
local KEY_RIGHT = 1919379572
local KEY_UP = 30064
local KEY_DOWN = 1685026670
local KEY_HOME = 1752132965
local KEY_END = 6647396
local KEY_TAB = 9

function CLIP.is_ctrl_or_cmd()
  return (gfx.mouse_cap & 4) == 4 or (gfx.mouse_cap & 32) == 32
end

local function is_select_all_key(ch)
  if ch == 1 then return true end
  return CLIP.is_ctrl_or_cmd() and (ch == 65 or ch == 97)
end

function CLIP.is_copy_key(ch)
  if ch == 3 then return true end
  return CLIP.is_ctrl_or_cmd() and (ch == 67 or ch == 99)
end

function CLIP.is_cut_key(ch)
  if ch == 24 then return true end
  return CLIP.is_ctrl_or_cmd() and (ch == 88 or ch == 120)
end

function CLIP.is_paste_key(ch)
  if ch == 22 then return true end
  return CLIP.is_ctrl_or_cmd() and (ch == 86 or ch == 118)
end

local function is_delete_key(ch)
  return ch == KEY_BACKSPACE or ch == KEY_DELETE
end

local function prev_cursor(text, cursor)
  text = tostring(text or "")
  cursor = math.max(1, math.min(cursor or (#text + 1), #text + 1))
  if cursor <= 1 then return 1 end
  if utf8 and utf8.offset then
    local p = utf8.offset(text, -1, cursor)
    if p then return p end
  end
  return math.max(1, cursor - 1)
end

local function next_cursor(text, cursor)
  text = tostring(text or "")
  cursor = math.max(1, math.min(cursor or (#text + 1), #text + 1))
  if cursor > #text then return #text + 1 end
  if utf8 and utf8.offset then
    local n = utf8.offset(text, 2, cursor)
    if n then return n end
  end
  return math.min(#text + 1, cursor + 1)
end

local function cursor_from_x(text, target_x, left_x)
  text = tostring(text or "")
  target_x = target_x or left_x
  local last_pos = 1
  local pos = 1
  while pos <= #text do
    local next_pos = next_cursor(text, pos)
    local before = text:sub(1, pos - 1)
    local chunk = text:sub(1, next_pos - 1)
    local mid = left_x + gfx.measurestr(before) + ((gfx.measurestr(chunk) - gfx.measurestr(before)) * 0.5)
    if target_x < mid then return pos end
    last_pos = next_pos
    pos = next_pos
  end
  return #text + 1
end

local function caps_lock_on()
  if reaper.JS_VKeys_GetState then
    for _, cutoff in ipairs({-2, -1, 0}) do
      local ok, state = pcall(reaper.JS_VKeys_GetState, cutoff)
      if ok and type(state) == "string" then
        for _, key in ipairs({0x14, 57}) do
          local caps_byte = state:byte(key + 1)
          if caps_byte and caps_byte ~= 0 then return true end
        end
      end
    end
  end
  return false
end

local function text_from_char(ch, force_upper)
  -- gfx.getchar() uses large numeric codes for special keys. Treat only
  -- Latin-1 printable codes as typed text; paste still supports Unicode.
  if ch < 32 or ch > 255 then return nil end
  local caps_on = caps_lock_on()
  if (force_upper or caps_on or (gfx.mouse_cap & 8) == 8) and ch >= 97 and ch <= 122 then
    ch = ch - 32
  end
  local ok, typed = false, nil
  if utf8 and utf8.char then ok, typed = pcall(utf8.char, ch) end
  if not ok and ch <= 255 then typed = string.char(ch) end
  return typed
end

local function edit_text_at_cursor(text, cursor, ch, allow_newline, force_upper)
  text = tostring(text or "")
  cursor = math.max(1, math.min(cursor or (#text + 1), #text + 1))
  if ch == KEY_BACKSPACE then
    local p = prev_cursor(text, cursor)
    if p < cursor then text = text:sub(1, p - 1) .. text:sub(cursor) end
    return text, p
  elseif ch == KEY_DELETE then
    local n = next_cursor(text, cursor)
    if n > cursor then text = text:sub(1, cursor - 1) .. text:sub(n) end
    return text, cursor
  elseif ch == KEY_LEFT then
    return text, prev_cursor(text, cursor)
  elseif ch == KEY_RIGHT then
    return text, next_cursor(text, cursor)
  elseif ch == KEY_HOME then
    return text, 1
  elseif ch == KEY_END then
    return text, #text + 1
  elseif ch == 13 and allow_newline then
    return text:sub(1, cursor - 1) .. "\n" .. text:sub(cursor), cursor + 1
  end

  local typed = text_from_char(ch, force_upper)
  if typed then
    return text:sub(1, cursor - 1) .. typed .. text:sub(cursor), cursor + #typed
  end
  return text, cursor
end

local function edit_numeric_at_cursor(text, cursor, ch)
  text = tostring(text or "")
  cursor = math.max(1, math.min(cursor or (#text + 1), #text + 1))
  if ch == KEY_BACKSPACE or ch == KEY_DELETE or ch == KEY_LEFT or ch == KEY_RIGHT or ch == KEY_HOME or ch == KEY_END then
    return edit_text_at_cursor(text, cursor, ch, false)
  elseif ch >= 48 and ch <= 57 then
    local typed = string.char(ch)
    return text:sub(1, cursor - 1) .. typed .. text:sub(cursor), cursor + 1
  elseif ch == 46 or ch == 44 then
    if not text:find("[%.%,]") then
      return text:sub(1, cursor - 1) .. "." .. text:sub(cursor), cursor + 1
    end
  end
  return text, cursor
end

local function edit_selected_text(text, ch, allow_newline, force_upper)
  text = tostring(text or "")
  if is_select_all_key(ch) then return text, #text + 1, true end
  if ch == KEY_LEFT or ch == KEY_HOME then return text, 1, false end
  if ch == KEY_RIGHT or ch == KEY_END then return text, #text + 1, false end
  if is_delete_key(ch) then return "", 1, false end
  local typed = nil
  if ch == 13 and allow_newline then typed = "\n" else typed = text_from_char(ch, force_upper) end
  if typed then return typed, #typed + 1, false end
  return text, #text + 1, true
end

local function edit_selected_numeric(text, ch)
  text = tostring(text or "")
  if is_select_all_key(ch) then return text, #text + 1, true end
  if ch == KEY_LEFT or ch == KEY_HOME then return text, 1, false end
  if ch == KEY_RIGHT or ch == KEY_END then return text, #text + 1, false end
  if is_delete_key(ch) then return "", 1, false end
  if ch >= 48 and ch <= 57 then return string.char(ch), 2, false end
  if ch == 46 or ch == 44 then return ".", 2, false end
  return text, #text + 1, true
end

local function draw_input(rect, label, value, active, enabled, clicked, cursor_pos, select_all)
  gfx.set(0.80, 0.78, 0.68, 1)
  gfx.x = rect.x
  gfx.y = rect.y - 20
  gfx.drawstr(label)

  local hover = enabled and point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h)
  -- Casella incassata: piu' scura dei pulsanti, spigoli vivi, ombra interna in alto e a sinistra.
  gfx.set(active and 0.10 or (hover and 0.075 or 0.055), active and 0.15 or 0.07, active and 0.21 or 0.09, 1)
  if not enabled then gfx.set(0.05, 0.05, 0.065, 1) end
  gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
  gfx.set(active and 0.20 or 0.30, active and 0.62 or 0.33, active and 0.78 or 0.40, 1)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, false)
  gfx.set(0.01, 0.015, 0.025, 1)
  gfx.line(rect.x + 1, rect.y + 1, rect.x + rect.w - 2, rect.y + 1)
  gfx.line(rect.x + 1, rect.y + 1, rect.x + 1, rect.y + rect.h - 2)
  gfx.set(enabled and 0.95 or 0.45, enabled and 0.94 or 0.45, enabled and 0.96 or 0.45, 1)
  gfx.x = rect.x + 8
  gfx.y = rect.y + 8
  if active and select_all and value ~= "" then
    local tw = math.min(gfx.measurestr(tostring(value or "")), rect.w - 18)
    gfx.set(0.22, 0.48, 0.70, 0.95)
    gfx.rect(rect.x + 7, rect.y + 6, tw + 4, rect.h - 12, true)
    gfx.set(enabled and 0.98 or 0.45, enabled and 0.97 or 0.45, enabled and 1.0 or 0.45, 1)
    gfx.x = rect.x + 8
    gfx.y = rect.y + 8
  end
  gfx.drawstr(fit_text(value, rect.w - 16))
  if active and not select_all and math.floor(reaper.time_precise() * 2) % 2 == 0 then
    local v = tostring(value or "")
    local cursor = math.max(1, math.min(cursor_pos or (#v + 1), #v + 1))
    local tw = gfx.measurestr(v:sub(1, cursor - 1))
    gfx.set(1.0, 0.78, 0.18, 1)
    gfx.rect(rect.x + 9 + math.min(tw, rect.w - 22), rect.y + 7, 2, rect.h - 14, true)
  end
  return clicked and enabled and hover
end

local function set_line_in_text(text, line_index, value)
  local lines = {}
  text = tostring(text or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  for line in (text .. "\n"):gmatch("(.-)\n") do table.insert(lines, line) end
  while #lines < line_index do table.insert(lines, "") end
  lines[line_index] = value or ""
  return table.concat(lines, "\n"):gsub("\n+$", "")
end

function CLIP.first_clipboard_line()
  local pasted = get_clipboard()
  if not pasted or pasted == "" then return nil end
  pasted = normalize_name_list(pasted)
  local first = pasted:match("^(.-)\n") or pasted
  return trim(first)
end

function CLIP.inline_clipboard_chunk(raw)
  if not raw or raw == "" then return nil end
  local norm = tostring(raw):gsub("\r\n", "\n"):gsub("\r", "\n")
    :gsub("\11", "\n"):gsub("\12", "\n")
    :gsub("\226\128\168", "\n"):gsub("\226\128\169", "\n")
  local first = norm:match("^(.-)\n") or norm
  if first == "" then first = CLIP.first_clipboard_line() or "" end
  return first ~= "" and first or nil
end

function CLIP.is_undo_key(ch)
  if ch == 26 then return true end
  return CLIP.is_ctrl_or_cmd() and (ch == 90 or ch == 122)
end

function CLIP.prev_word(text, cur)
  text = tostring(text or "")
  local p = math.max(1, math.min(cur or (#text + 1), #text + 1))
  while p > 1 do
    local pr = prev_cursor(text, p)
    if not text:sub(pr, p - 1):match("^[%s%p]+$") then break end
    p = pr
  end
  while p > 1 do
    local pr = prev_cursor(text, p)
    if text:sub(pr, p - 1):match("^[%s%p]+$") then break end
    p = pr
  end
  return p
end

function CLIP.next_word(text, cur)
  text = tostring(text or "")
  local p = math.max(1, math.min(cur or (#text + 1), #text + 1))
  while p <= #text do
    local nx = next_cursor(text, p)
    if text:sub(p, nx - 1):match("^[%s%p]+$") then break end
    p = nx
  end
  while p <= #text do
    local nx = next_cursor(text, p)
    if not text:sub(p, nx - 1):match("^[%s%p]+$") then break end
    p = nx
  end
  return p
end

function CLIP.clear_sel()
  CLIP.sel_a, CLIP.sel_b, CLIP.sel_anchor, CLIP.drag_active = nil, nil, nil, false
end

function CLIP.set_sel(a, b, text)
  local mx = #tostring(text or "") + 1
  a = math.max(1, math.min(a or 1, mx))
  b = math.max(1, math.min(b or a, mx))
  if a == b then
    CLIP.clear_sel()
  else
    CLIP.sel_a = math.min(a, b)
    CLIP.sel_b = math.max(a, b)
    CLIP.sel_anchor = a
  end
end

function CLIP.sel_range(text, select_all)
  text = tostring(text or "")
  local mx = #text + 1
  if select_all and #text > 0 then return 1, mx end
  if CLIP.sel_a and CLIP.sel_b then
    local a = math.max(1, math.min(CLIP.sel_a, mx))
    local b = math.max(1, math.min(CLIP.sel_b, mx))
    if a < b then return a, b end
    if b < a then return b, a end
  end
  return nil, nil
end

function CLIP.delete_sel(text, cur, select_all)
  text = tostring(text or "")
  local a, b = CLIP.sel_range(text, select_all)
  if not a then return text, cur, select_all, false end
  CLIP.clear_sel()
  return text:sub(1, a - 1) .. text:sub(b), a, false, true
end

function CLIP.move_cursor(text, cur, dest, extend, select_all)
  text = tostring(text or "")
  dest = math.max(1, math.min(dest or 1, #text + 1))
  if extend then
    local anchor = CLIP.sel_anchor
    if not anchor then
      local a, b = CLIP.sel_range(text, select_all)
      anchor = a and (cur == a and b or a) or cur
    end
    CLIP.set_sel(anchor, dest, text)
    return dest, false
  end
  CLIP.clear_sel()
  return dest, false
end

function CLIP.scroll_for_cursor(text, cur, avail_w)
  text = tostring(text or "")
  avail_w = math.max(24, avail_w or 120)
  local full_w = gfx.measurestr(text)
  if full_w <= avail_w then
    CLIP.scroll_px = 0
    return 0
  end
  cur = math.max(1, math.min(cur or (#text + 1), #text + 1))
  local caret_px = gfx.measurestr(text:sub(1, cur - 1))
  local sc = CLIP.scroll_px or 0
  if caret_px - sc > avail_w - 4 then sc = caret_px - avail_w + 4 end
  if caret_px - sc < 0 then sc = caret_px end
  sc = math.max(0, math.min(sc, math.max(0, full_w - avail_w + 8)))
  CLIP.scroll_px = sc
  return sc
end

function CLIP.cursor_from_x_scrolled(text, mouse_x, left_x)
  return cursor_from_x(text, mouse_x + (CLIP.scroll_px or 0), left_x)
end

function CLIP.draw_inline_text(x, y, avail_w, text, cur, select_all, tr, tg, tb, placeholder)
  text = tostring(text or "")
  avail_w = math.max(24, avail_w or 120)
  local clip_r = x + avail_w
  local sc = CLIP.scroll_for_cursor(text, cur, avail_w)
  local draw_x0 = x - sc
  local sa, sb = CLIP.sel_range(text, select_all)
  if sa and sb and text ~= "" then
    local bw = gfx.measurestr(text:sub(1, sa - 1))
    local sw = gfx.measurestr(text:sub(sa, sb - 1))
    local sx1 = math.max(x, draw_x0 + bw)
    local sx2 = math.min(clip_r, draw_x0 + bw + math.max(2, sw))
    if sx2 > sx1 then
      gfx.set(0.22, 0.48, 0.70, 0.95)
      gfx.rect(sx1, y - 2, sx2 - sx1, 19, true)
    end
  end
  if text == "" then
    gfx.set(0.52, 0.54, 0.60, 1)
    gfx.x, gfx.y = x, y
    gfx.drawstr(placeholder or "", 0, clip_r, y + 20)
  else
    local vis_start = 1
    if sc > 0 then
      while vis_start <= #text do
        if gfx.measurestr(text:sub(1, vis_start - 1)) >= sc then break end
        vis_start = next_cursor(text, vis_start)
      end
    end
    local start_off = math.max(0, gfx.measurestr(text:sub(1, vis_start - 1)) - sc)
    if sa and sb then
      gfx.set(0.98, 0.97, 1.0, 1)
    else
      gfx.set(tr or 0.92, tg or 0.92, tb or 0.95, 1)
    end
    gfx.x, gfx.y = x + start_off, y
    gfx.drawstr(text:sub(vis_start), 0, clip_r, y + 20)
  end
  if (not sa) and math.floor(reaper.time_precise() * 2) % 2 == 0 then
    cur = math.max(1, math.min(cur or (#text + 1), #text + 1))
    local cx = x + (gfx.measurestr(text:sub(1, cur - 1)) - sc)
    if cx >= x - 1 and cx <= clip_r then
      gfx.set(1.0, 0.78, 0.18, 1)
      gfx.rect(math.min(cx, clip_r - 1), y - 2, 2, 18, true)
    end
  end
end

function CLIP.step_region_row_index(groups, start_index, step)
  step = (step == -1) and -1 or 1
  local i = start_index
  while groups and i >= 1 and i <= #groups do
    if is_region_row(groups[i]) then return i end
    i = i + step
  end
  return nil
end

function CLIP.all_items_state(st)
  local out = {}
  for k, v in pairs(st or {}) do out[k] = v end
  if out.collect_mode == "items" then out.collect_mode = "all" end
  return out
end

function CLIP.marker_section_bounds(marker_row)
  if not (marker_row and marker_row.marker_pos) then return nil, nil end
  local section_start = marker_row.marker_pos
  local section_end = nil
  for _, marker in ipairs(collect_project_markers()) do
    if marker.pos > section_start + EPS then
      section_end = marker.pos
      break
    end
  end
  return section_start, section_end
end

function CLIP.enclosing_marker_for_row(all_groups, row_idx)
  if not (all_groups and row_idx) then return nil end
  for k = row_idx - 1, 1, -1 do
    local g = all_groups[k]
    if g and g.marker_only then return g end
  end
  return nil
end


local function open_window()
  if not gfx or not gfx.init then return false end
  render_debug_log("open_window | Gestore Progetto aperto log=" .. tostring(RENDER_DEBUG_LOG_PATH))

  local state = get_state()
  state.proj = reaper.EnumProjects(-1)   -- progetto a cui appartengono i nomi in bozza mostrati
  local gap_text = tostring(state.gap)
  local pad_in_text = tostring(state.pad_in)
  local pad_out_text = tostring(state.pad_out)
  local active_field = nil
  local last_mouse_down = false
  local refocus_guard = false
  local preview_scroll = 0
  local selected_preview = 1
  local selected_marker_index = nil
  local selected_marker_indices = {}
  local selected_rows = {}
  local last_range_anchor = 1
  local last_rm_selection_hash = ""
  local last_rm_sync_time = 0
  local suppress_rm_sync_until = 0
  local play_row = bool_from_state(reaper.GetExtState(EXT_SECTION, "play_row"), false)
  local last_preview_click_time = 0
  local last_names_click_time = 0
  local custom_names = decode_draft_names(state.draft_names)
  local draft_order = decode_draft_order(state.draft_order)
  local names_scroll = 0
  local names_anchor_row = nil
  local names_undo = nil
  local last_clear_click_time = 0
  local chosen_mixdown_info = nil
  local chosen_mixdown_groups = nil
  local show_mixdown_settings = false
  local mixdown_draft = nil
  local edit_name_index = nil
  local edit_name_text = ""
  local edit_name_source = nil
  local edit_name_cursor = 1
  local edit_name_select_all = false
  local numeric_cursor = {
    gap = #gap_text + 1,
    pad_in = #pad_in_text + 1,
    pad_out = #pad_out_text + 1
  }
  local numeric_select_all = { gap = false, pad_in = false, pad_out = false }
  local last_input_click_time = 0
  local last_input_click_field = nil
  local play_until = nil
  local last_saved_time = 0
  local pending_mixdown_report = nil
  local render_dialog_lock_until = 0
  local last_pending_report_check = 0
  local last_render_window_check = 0
  local preview_visible_rows = 14
  local _, _, last_project_region_count = reaper.CountProjectMarkers(0)

  -- toolbar: icona accesa finche' la finestra e' aperta; un altro clic sull'icona la chiude (REAPER 7.03+)
  if reaper.set_action_options then
    reaper.set_action_options(1 | 4)
    reaper.atexit(function()
      RenderCopy.clear_gestore()
      reaper.set_action_options(8)
    end)
  else
    reaper.atexit(function() RenderCopy.clear_gestore() end)
  end
  RenderCopy.publish_gestore(true)
  gfx.init(SCRIPT_TITLE, FIXED_WINDOW_W, 660)
  gfx.setfont(1, "Arial", 15)

  if reaper.JS_Window_Find and reaper.JS_Window_Show then
    local title = reaper.JS_Localize and reaper.JS_Localize("Region/Marker Manager", "common") or "Region/Marker Manager"
    local manager = reaper.JS_Window_Find(title, true)
    if not manager then
      reaper.Main_OnCommand(40326, 0)
      manager = reaper.JS_Window_Find(title, true)
      if manager then reaper.JS_Window_Show(manager, "HIDE") end
    end
  end

  local cancel_name_edit
  local save_draft_state
  local commit_name_edit
  local selected_or_all_groups



  local function arm_mixdown_report_monitor(regions, folder, out_dir, warmup_enabled)
    if not (regions and folder and out_dir and out_dir ~= "") then return end
    pending_mixdown_report = {
      regions = regions,
      folder = folder,
      out_dir = out_dir,
      settings = copy_mixdown_settings(),
      warmup_enabled = warmup_enabled and true or false,
      armed_at = reaper.time_precise(),
      ready_at = nil,
      files_ready_at = nil,
      waiting_render_window_announced = false,
      announced = false
    }
    last_pending_report_check = 0
    render_debug_log(string.format(
      "arm_mixdown_report_monitor | regions=%d folder=%s out_dir=%s warmup=%s",
      #(regions or {}),
      log_escape((folder and (folder.relative or folder.safe_name or folder.raw_name)) or ""),
      log_escape(out_dir or ""),
      tostring(warmup_enabled and true or false)
    ))
  end

  local function poll_mixdown_report_monitor()
    if not pending_mixdown_report then return end
    local now = reaper.time_precise()
    if now - last_pending_report_check < 1.0 then return end
    last_pending_report_check = now
    local ready = all_expected_mixdown_files_exist(
      pending_mixdown_report.regions,
      pending_mixdown_report.out_dir,
      pending_mixdown_report.settings
    )
    if not ready then
      if now - pending_mixdown_report.armed_at > 5.0 and not render_window_is_open(false) then
        render_debug_log("poll_mixdown_report_monitor | files non pronti e finestra render chiusa: disarmo monitor")
        pending_mixdown_report = nil
      end
      return
    end
    render_debug_log("poll_mixdown_report_monitor | file render attesi trovati")
    pending_mixdown_report.files_ready_at = pending_mixdown_report.files_ready_at or now
    local render_still_open, render_title = render_window_is_open(false)
    if render_still_open then
      if not pending_mixdown_report.waiting_render_window_announced then
        render_debug_log("poll_mixdown_report_monitor | attendo chiusura finestra render title=" .. tostring(render_title or ""))
        pending_mixdown_report.waiting_render_window_announced = true
      end
      return
    end
    if pending_mixdown_report.warmup_enabled then
      pending_mixdown_report.ready_at = pending_mixdown_report.ready_at or now
      local stats_path = pending_mixdown_report.out_dir .. "/" .. WARMUP_REGION_NAME .. ".render_stats.html"
      local stats_present = file_exists(stats_path)
      if not stats_present and now - pending_mixdown_report.ready_at < 8.0 then
        render_debug_log("poll_mixdown_report_monitor | attendo stats warmup path=" .. log_escape(stats_path))
        return
      end
    end
    local csv_path, err, _, index_path, index_err, log_skipped = save_mixdown_reports(
      pending_mixdown_report.regions,
      pending_mixdown_report.folder,
      pending_mixdown_report.out_dir,
      pending_mixdown_report.settings
    )
    if csv_path or log_skipped then
      local stats_path = nil
      if pending_mixdown_report.warmup_enabled then
        local _, _, cleaned_stats_path = cleanup_warmup_after_render(pending_mixdown_report.out_dir, pending_mixdown_report.settings)
        stats_path = cleaned_stats_path
      else
        stats_path = normalize_real_render_stats(pending_mixdown_report.out_dir, pending_mixdown_report.regions, pending_mixdown_report.settings)
      end
      local msg = csv_path and (ZP_UI.T("Report Mixdown CSV creato: ") .. csv_path)
        or ZP_UI.T("Render completato. Log Mixdown History disattivato: CSV storico non richiesto.")
      if stats_path then msg = msg .. ZP_UI.T("\nStats HTML normalizzato: ") .. stats_path end
      if index_path then msg = msg .. ZP_UI.T("\nIndice aggiornato: ") .. index_path end
      if index_err then msg = msg .. ZP_UI.T("\nNota indice: ") .. tostring(index_err) end
      render_debug_log("poll_mixdown_report_monitor | report completato log_skipped=" .. tostring(log_skipped and true or false) .. " csv=" .. log_escape(csv_path or "") .. " index=" .. log_escape(index_path or ""))
      notify_status(msg)
      pending_mixdown_report = nil
      render_dialog_lock_until = 0
      render_debug_log("poll_mixdown_report_monitor | render lock rilasciato dopo report")
    elseif not pending_mixdown_report.announced then
      speak(ZP_UI.T("File renderizzati trovati, ma non riesco a scrivere il CSV: ") .. tostring(err or ZP_UI.T("errore sconosciuto")))
      render_debug_log("poll_mixdown_report_monitor | errore report err=" .. log_escape(err or ""))
      pending_mixdown_report.announced = true
    end
  end

  function save_draft_state()
    state.draft_names = encode_draft_names(custom_names)
    state.draft_order = encode_draft_order(draft_order)
    save_state(state)
  end

  local function save_project_file()
    if reaper.Main_SaveProject then
      reaper.Main_SaveProject(0, false)
    else
      reaper.Main_OnCommand(40026, 0) -- File: Save project
    end
  end


  local function draw_mixdown_settings_overlay(clicked)
    mixdown_draft = mixdown_draft or copy_mixdown_settings()
    local rect = { x = 128, y = 78, w = 724, h = 510 }
    gfx.set(0, 0, 0, 0.66)
    gfx.rect(0, 0, gfx.w, gfx.h, true)
    gfx.set(0.10, 0.10, 0.14, 1)
    gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
    gfx.set(0.42, 0.39, 0.55, 1)
    gfx.rect(rect.x, rect.y, rect.w, rect.h, false)

    gfx.setfont(1, "Arial", 20)
    gfx.set(0.92, 0.88, 0.78, 1)
    gfx.x = rect.x + 22
    gfx.y = rect.y + 18
    gfx.drawstr(ZP_UI.T("Impostazioni Mixdown"))
    gfx.setfont(1, "Arial", 15)

    local function label(text, x, y)
      gfx.set(0.78, 0.76, 0.68, 1)
      gfx.x = x
      gfx.y = y
      gfx.drawstr(text)
    end

    local function option_button(x, y, w, text, active)
      return draw_button({ x = x, y = y, w = w, h = 30 }, text, active, true, clicked, "tab")
    end

    local x = rect.x + 24
    local y = rect.y + 62
    label(ZP_UI.T("Preset rapido"), x, y)
    y = y + 22
    local preset_w = 210
    for i, preset in ipairs(MIXDOWN_PRESETS) do
      local col = (i - 1) % 2
      local row = math.floor((i - 1) / 2)
      if option_button(x + col * (preset_w + 14), y + row * 36, preset_w, preset.label, false) then
        mixdown_draft = copy_mixdown_settings(preset)
      end
    end

    y = y + 112
    label(ZP_UI.T("Formato"), x, y)
    y = y + 22
    if option_button(x, y, 90, "WAV", mixdown_draft.format == "wav") then
      mixdown_draft.format = "wav"
      if mixdown_draft.quality ~= "16" and mixdown_draft.quality ~= "24" and mixdown_draft.quality ~= "32" then mixdown_draft.quality = "24" end
    end
    if option_button(x + 100, y, 90, "MP3", mixdown_draft.format == "mp3") then
      mixdown_draft.format = "mp3"
      if mixdown_draft.quality == "120" then mixdown_draft.quality = "128" end
      if mixdown_draft.quality ~= "128" and mixdown_draft.quality ~= "192" and mixdown_draft.quality ~= "256" and mixdown_draft.quality ~= "320" then mixdown_draft.quality = "128" end
    end

    label(ZP_UI.T("Qualita'"), x + 260, y - 22)
    local qualities = mixdown_draft.format == "wav" and { "16", "24", "32" } or { "128", "192", "256", "320" }
    for i, q in ipairs(qualities) do
      local text = mixdown_draft.format == "wav" and (q .. " bit") or q
      if option_button(x + 260 + (i - 1) * 82, y, 74, text, mixdown_draft.quality == q) then mixdown_draft.quality = q end
    end

    y = y + 62
    label("Sample rate", x, y)
    y = y + 22
    local sample_buttons = {
      { id = "project", label = ZP_UI.T("Progetto"), w = 96 },
      { id = "44100", label = "44.1", w = 72 },
      { id = "48000", label = "48", w = 72 },
      { id = "96000", label = "96", w = 72 }
    }
    local sx = x
    for _, opt in ipairs(sample_buttons) do
      if option_button(sx, y, opt.w, opt.label, mixdown_draft.sample_rate == opt.id) then mixdown_draft.sample_rate = opt.id end
      sx = sx + opt.w + 10
    end

    label(ZP_UI.T("Canali"), x + 430, y - 22)
    if option_button(x + 430, y, 100, "Mono", mixdown_draft.channels == "mono") then mixdown_draft.channels = "mono" end
    if option_button(x + 540, y, 100, "Stereo", mixdown_draft.channels == "stereo") then mixdown_draft.channels = "stereo" end

    y = y + 70
    gfx.set(0.82, 0.86, 0.90, 1)
    gfx.x = x
    gfx.y = y
    gfx.drawstr(ZP_UI.T("Attuale: ") .. mixdown_summary(mixdown_draft))

    local save_rect = { x = rect.x + rect.w - 214, y = rect.y + rect.h - 52, w = 96, h = 32 }
    local cancel_rect = { x = rect.x + rect.w - 108, y = rect.y + rect.h - 52, w = 86, h = 32 }
    if draw_button(save_rect, ZP_UI.T("Salva"), false, true, clicked, "save") then
      save_mixdown_settings(mixdown_draft)
      RenderCopy.publish_gestore(true)
      mixdown_draft = nil
      show_mixdown_settings = false
    end
    if draw_button(cancel_rect, ZP_UI.T("Annulla"), false, true, clicked) then
      mixdown_draft = nil
      show_mixdown_settings = false
    end
  end

  local function mark_saved()
    last_saved_time = reaper.time_precise()
  end

  local function selected_row_count(groups)
    local count = 0
    for i, group in ipairs(groups or {}) do
      if selected_rows[i] and is_region_row(group) then count = count + 1 end
    end
    return count
  end

  function selected_or_all_groups(groups, names)
    local count = selected_row_count(groups)
    local out_groups, out_names = {}, {}
    if count == 0 then
      for _, group in ipairs(groups or {}) do
        if is_region_row(group) then
          table.insert(out_groups, group)
          table.insert(out_names, names[group.region_order or #out_names + 1] or group.edited_name or group.name or "")
        end
      end
      return out_groups, out_names, false
    end
    for i, group in ipairs(groups or {}) do
      if selected_rows[i] and is_region_row(group) then
        table.insert(out_groups, group)
        table.insert(out_names, names[group.region_order or #out_names + 1] or group.edited_name or group.name or "")
      end
    end
    return out_groups, out_names, true
  end

  local function row_matches_target(group, target)
    if not (group and target) then return false end
    local gs = group.region_start or group.start_pos or 0
    local ge = group.region_end or group.end_pos or 0
    local ts = target.region_start or target.start_pos or 0
    local te = target.region_end or target.end_pos or 0
    return math.abs(gs - ts) <= 0.002 and math.abs(ge - te) <= 0.002
  end

  local function mark_selected_rows_for_render_groups(all_groups, render_groups)
    selected_rows = {}
    if not render_groups or #render_groups == 0 then return end
    for i, group in ipairs(all_groups or {}) do
      if is_region_row(group) then
        for _, target in ipairs(render_groups) do
          if row_matches_target(group, target) then
            selected_rows[i] = true
            break
          end
        end
      end
    end
  end

  local function mixdown_selection_from_active_marker(all_groups)
    local group = all_groups and all_groups[selected_preview] or nil
    if not (group and group.marker_only) then return nil, nil end
    local render_groups = region_groups_for_marker_section(group)
    if not render_groups or #render_groups == 0 then return nil, nil end
    local folder = render_folder_info_from_marker_row(group)
    return render_groups, folder
  end


  local function folder_info_from_marker_for_queue(marker)
    if not marker then return nil end
    local parts = marker.folder_parts or { marker.name or "" }
    local raw_name = raw_folder_path_parts(parts)
    if trim(raw_name) == "" then raw_name = "Mixdown_Export" end
    local safe_path = sanitize_folder_path_parts(parts)
    local safe_name = safe_path:match("([^/]+)$") or safe_path
    return {
      raw_name = raw_name,
      safe_name = safe_name,
      safe_path = safe_path,
      source = "marker",
      marker_lane = marker.lane,
      relative = "Mixdown/" .. safe_path .. "/"
    }
  end

  local function queue_sections_from_region_groups(render_groups)
    local sections = {}
    local markers = collect_project_markers()
    local buckets = {}
    local order = {}
    for _, group in ipairs(region_rows_for_render(render_groups or {})) do
      local marker = marker_for_position(markers, group.region_start or group.start_pos or 0)
      local folder = marker and folder_info_from_marker_for_queue(marker) or render_folder_info({ group })
      local key = folder and folder.safe_path or "__fallback"
      if not buckets[key] then
        buckets[key] = { groups = {}, folder = folder, label = folder and folder.relative or key }
        order[#order + 1] = key
      end
      buckets[key].groups[#buckets[key].groups + 1] = group
    end
    for _, key in ipairs(order) do
      if #region_rows_for_render(buckets[key].groups) > 0 then
        sections[#sections + 1] = buckets[key]
      end
    end
    return sections
  end

  local function queue_sections_from_current_selection(all_groups, fallback_groups, fallback_folder)
    local sections = {}
    local seen_markers = {}

    local function add_marker_section(marker_row)
      if not (marker_row and marker_row.marker_only and marker_row.marker_pos) then return end
      local marker_key = tostring(marker_row.marker_idx or marker_row.marker_pos or marker_row.__row_index or (#sections + 1))
      if seen_markers[marker_key] then return end
      seen_markers[marker_key] = true
      local section_groups = region_groups_for_marker_section(marker_row)
      if #region_rows_for_render(section_groups) == 0 then return end
      sections[#sections + 1] = {
        groups = section_groups,
        folder = render_folder_info_from_marker_row(marker_row),
        label = marker_row.marker_label or marker_row.marker_name or marker_key
      }
    end

    for i, group in ipairs(all_groups or {}) do
      if selected_marker_indices[i] and group and group.marker_only then
        add_marker_section(group)
      end
    end
    if #sections > 0 then return sections end

    local active_group = all_groups and all_groups[selected_preview] or nil
    if active_group and active_group.marker_only then
      add_marker_section(active_group)
    end
    if #sections > 0 then return sections end

    if fallback_groups and #region_rows_for_render(fallback_groups) > 0 then
      local grouped_sections = queue_sections_from_region_groups(fallback_groups)
      if #grouped_sections > 0 then return grouped_sections end
      return { { groups = fallback_groups, folder = fallback_folder or render_folder_info(fallback_groups), label = "selezione" } }
    end

    return {}
  end

  local function selection_hash(ids)
    local parts = {}
    for id in pairs(ids) do parts[#parts + 1] = tostring(id) end
    table.sort(parts)
    return table.concat(parts, ",")
  end

  local function sync_preview_to_project(groups)
    local targets = {}
    for i, group in ipairs(groups or {}) do
      if selected_rows[i] and is_region_row(group) then
        targets[#targets + 1] = group
      end
    end
    local regions = matching_export_regions(targets)
    local ok = region_selection.set(regions, false)
    if not ok then return end

    local selected_ids = {}
    for _, region in ipairs(regions) do selected_ids[region.idx] = true end
    suppress_rm_sync_until = reaper.time_precise() + 0.5
    last_rm_selection_hash = selection_hash(selected_ids)
  end

  local function toggle_marker_section_selection(all_groups, marker_row, additive)
    local section_groups = region_groups_for_marker_section(marker_row)
    if #section_groups == 0 then return false end
    if not additive then
      selected_rows = {}
      selected_marker_indices = {}
    end
    local all_selected = true
    for i, group in ipairs(all_groups or {}) do
      if is_region_row(group) then
        for _, target in ipairs(section_groups) do
          if row_matches_target(group, target) and not selected_rows[i] then all_selected = false end
        end
      end
    end
    local should_select = not (additive and all_selected)
    for i, group in ipairs(all_groups or {}) do
      if is_region_row(group) then
        for _, target in ipairs(section_groups) do
          if row_matches_target(group, target) then
            selected_rows[i] = should_select and true or nil
            break
          end
        end
      end
    end
    selected_marker_indices[marker_row and marker_row.__row_index or 0] = should_select and true or nil
    selected_marker_index = should_select and marker_row.__row_index or nil
    chosen_mixdown_groups = selected_or_all_groups(all_groups, {})
    chosen_mixdown_info = render_folder_info(chosen_mixdown_groups)
    sync_preview_to_project(all_groups)
    return true
  end

  local function sync_preview_from_project(groups)
    local now = reaper.time_precise()
    if now < suppress_rm_sync_until then return end
    if now - last_rm_sync_time < 0.5 then return end
    last_rm_sync_time = now
    local selected_ids = {}
    local native_regions = region_selection.native_regions_by_id()
    if native_regions then
      for id, entry in pairs(native_regions) do
        if reaper.GetRegionOrMarkerInfo_Value(0, entry, "B_UISEL") ~= 0 then
          selected_ids[id] = true
        end
      end
    else
      if not (reaper.JS_Window_Find and reaper.JS_Window_FindChildByID and
        reaper.JS_ListView_GetItemCount and reaper.JS_ListView_GetItemText and
        reaper.JS_ListView_GetItemState) then
        return
      end
      local title = reaper.JS_Localize and reaper.JS_Localize("Region/Marker Manager", "common") or "Region/Marker Manager"
      local manager = reaper.JS_Window_Find(title, true)
      if not manager then return end
      local list = reaper.JS_Window_FindChildByID(manager, 1071)
      if not list then return end
      local item_count = reaper.JS_ListView_GetItemCount(list)
      for i = 0, item_count - 1 do
        local state = reaper.JS_ListView_GetItemState(list, i) or 0
        if (state & 0x2) == 0x2 then
          local region_id = listview_region_id(list, i)
          if region_id then selected_ids[region_id] = true end
        end
      end
    end
    local current_hash = selection_hash(selected_ids)
    if current_hash == last_rm_selection_hash then return end
    last_rm_selection_hash = current_hash
    local new_selected = {}
    for i, group in ipairs(groups or {}) do
      if is_region_row(group) then
        local existing_idx = group.existing_idx
        if not existing_idx then
          local regions = matching_export_regions({ group })
          if #regions > 0 then existing_idx = regions[1].idx end
        end
        if existing_idx and selected_ids[existing_idx] then
          new_selected[i] = true
        end
      end
    end
    selected_rows = new_selected
    chosen_mixdown_groups = nil
    chosen_mixdown_info = nil
    selected_marker_index = nil
    selected_marker_indices = {}
  end

  local function select_preview_row(index, groups)
    if groups and groups[index] and groups[index].marker_only then return end
    local cmd = (gfx.mouse_cap & 4) == 4 or (gfx.mouse_cap & 32) == 32
    local shift = (gfx.mouse_cap & 8) == 8
    if shift then
      selected_rows = {}
      local a = math.min(last_range_anchor or index, index)
      local b = math.max(last_range_anchor or index, index)
      for i = a, b do
        if not groups or is_region_row(groups[i]) then selected_rows[i] = true end
      end
    elseif cmd then
      selected_rows[index] = not selected_rows[index]
      last_range_anchor = index
    else
      selected_rows = { [index] = true }
      last_range_anchor = index
    end
    sync_preview_to_project(groups)
    chosen_mixdown_groups = nil
    chosen_mixdown_info = nil
    selected_marker_index = nil
    selected_marker_indices = {}
  end

  local function clear_name_state()
    state.names_text = ""
    state.draft_names = ""
    state.draft_order = ""
    custom_names = {}
    draft_order = {}
    names_scroll = 0
    names_anchor_row = nil
    names_undo = nil
    CLIP.undo_stack = {}
    CLIP.clear_sel()
    CLIP.scroll_px = 0
    cancel_name_edit()
    save_state(state)
  end

  -- Fotografia dei nomi prima di un inserimento (lista incollata o riga scritta): un clic su
  -- "Svuota lista" o Cmd/Ctrl+Z torna indietro fino a 30 passaggi; doppio clic su Svuota azzera tutto.
  local function remember_names_before_change()
    local names_copy, order_copy = {}, {}
    for key, value in pairs(custom_names) do names_copy[key] = value end
    for key, value in pairs(draft_order) do order_copy[key] = value end
    local snap = { names_text = state.names_text, custom_names = names_copy, draft_order = order_copy,
      anchor = names_anchor_row, scroll = names_scroll }
    CLIP.undo_stack[#CLIP.undo_stack + 1] = snap
    if #CLIP.undo_stack > 30 then table.remove(CLIP.undo_stack, 1) end
    names_undo = snap
  end

  local function undo_last_name_change()
    if edit_name_index and active_field == "inline_name" then
      cancel_name_edit()
      return true
    end
    local snap = table.remove(CLIP.undo_stack)
    if not snap then
      names_undo = nil
      return false
    end
    state.names_text = snap.names_text
    custom_names = snap.custom_names
    draft_order = snap.draft_order
    names_anchor_row = snap.anchor
    names_scroll = snap.scroll or 0
    names_undo = CLIP.undo_stack[#CLIP.undo_stack]
    CLIP.clear_sel()
    CLIP.scroll_px = 0
    save_draft_state()
    return true
  end

  local function paste_name_list_from_row(text, start_row, groups)
    local pasted_names = parse_names(text)
    start_row = math.max(1, tonumber(start_row) or 1)
    if #pasted_names == 0 then return false end
    remember_names_before_change()

    local last_row = start_row + #pasted_names - 1
    for offset, name in ipairs(pasted_names) do
      local row = start_row + offset - 1
      state.names_text = set_line_in_text(state.names_text, row, name)
      draft_order[row] = nil
    end
    selected_rows = {}
    local first_selected_index = nil
    for index, group in ipairs(groups or {}) do
      local row = group.region_order
      if row and row >= start_row and row <= last_row then
        if group.preview_key then custom_names[group.preview_key] = nil end
        if is_region_row(group) then
          selected_rows[index] = true
          first_selected_index = first_selected_index or index
        end
      end
    end
    if first_selected_index then
      selected_preview = first_selected_index
      last_range_anchor = first_selected_index
    end

    names_anchor_row = start_row
    names_scroll = math.max(0, start_row - 1)
    selected_preview = selected_preview or 1
    cancel_name_edit()
    save_draft_state()
    return true
  end

  local selection_start_row
  local function paste_start_row_for_groups(groups)
    if active_field == "inline_name" and edit_name_source == "names" and edit_name_index then
      return math.max(1, edit_name_index)
    end
    if active_field == "inline_name" and edit_name_source == "preview" and edit_name_index then
      local group = groups and groups[edit_name_index]
      if group and group.region_order then return group.region_order end
    end
    return selection_start_row(groups)
  end

  -- Numero della prima regione selezionata nell'anteprima: e' la riga da cui parte l'elenco dei nomi.
  function selection_start_row(groups)
    local first_selected_order = nil
    for index in pairs(selected_rows or {}) do
      local group = groups and groups[index]
      if group and group.region_order then
        first_selected_order = first_selected_order and math.min(first_selected_order, group.region_order) or group.region_order
      end
    end
    if first_selected_order then return first_selected_order end
    local group = groups and groups[selected_preview]
    if group and group.region_order then return group.region_order end
    if group and group.marker_only then
      local next_index = next_region_row_index(groups, selected_preview + 1)
      local next_group = next_index and groups[next_index] or nil
      if next_group and next_group.region_order then return next_group.region_order end
    end
    return nil
  end

  local function rebuild()
    state.gap = math.max(0, tonumber_locale(gap_text, state.gap))
    state.pad_in = math.max(0, tonumber_locale(pad_in_text, state.pad_in))
    state.pad_out = math.max(0, tonumber_locale(pad_out_text, state.pad_out))

    local items, source = collect_items(state)
    local groups = build_preview_groups(items, state.gap, state.pad_in, state.pad_out)
    local names = parse_names_preserve_rows(state.names_text)
    local region_order = 0
    for _, group in ipairs(groups) do
      if is_region_row(group) then
        region_order = region_order + 1
        group.region_order = region_order
        local key = string.format("%.6f|%.6f|%s", group.region_start or 0, group.region_end or 0, tostring(group.existing_idx or "new"))
        local pasted_name = names[region_order]
        if custom_names[key] then
          group.edited_name = custom_names[key]
        -- Una regione che esiste gia' si legge dal suo nome (come i marker): la bozza per numero d'ordine
        -- non la riguarda. Valgono solo il nome scritto proprio su quella regione e l'elenco incollato.
        elseif not group.existing_region and draft_order[region_order] and draft_order[region_order] ~= "" then
          group.edited_name = draft_order[region_order]
        elseif pasted_name and pasted_name ~= "" then
          group.edited_name = pasted_name
        elseif group.name and group.name ~= "" then
          group.edited_name = group.name
        end
        group.preview_key = key
      end
    end
    return items, groups, names, source
  end


  local function rename_marker_row(group, new_name)
    if not (group and group.marker_only and group.marker_idx and group.marker_pos) then return false end
    local value = trim(new_name or "")
    local shown = value ~= "" and value or ZP_UI.T("(marker senza nome)")
    if reaper.SetProjectMarker3 then
      reaper.SetProjectMarker3(0, group.marker_idx, false, group.marker_pos, 0, value, group.marker_color or 0)
    else
      reaper.DeleteProjectMarker(0, group.marker_idx, false)
      reaper.AddProjectMarker2(0, false, group.marker_pos, 0, value, group.marker_idx, group.marker_color or 0)
    end
    group.marker_name = value
    group.marker_label = string.format("[M%d] %s", group.marker_number or group.marker_idx or 0, shown)
    group.name = group.marker_label
    reaper.UpdateArrange()
    return true
  end

  function commit_name_edit(groups)
    if not edit_name_index then return end
    local new_name = trim(edit_name_text)
    -- Testo non cambiato: niente da scrivere. Un commit "vuoto" (per esempio quando il clic che riporta
    -- il focus alla finestra chiude una riga appena aperta) non deve cancellare il nome di una riga.
    local original_name = nil
    if edit_name_source == "names" then
      original_name = trim((parse_names_preserve_rows(state.names_text))[edit_name_index] or "")
    elseif edit_name_source == "preview" then
      local g = groups and groups[edit_name_index]
      if g and not g.marker_only then original_name = trim(g.edited_name or g.name or "") end
    end
    if original_name ~= nil and new_name == original_name then
      cancel_name_edit()
      return
    end
    if edit_name_source == "names" then
      remember_names_before_change()
      state.names_text = set_line_in_text(state.names_text, edit_name_index, new_name)
      local group = nil
      for _, candidate in ipairs(groups or {}) do
        if candidate.region_order == edit_name_index then group = candidate break end
      end
      if group and group.preview_key then custom_names[group.preview_key] = new_name end
      draft_order[edit_name_index] = new_name
    elseif edit_name_source == "marker" then
      local group = groups and groups[edit_name_index]
      if group and group.marker_only then rename_marker_row(group, new_name) end
    else
      local group = groups and groups[edit_name_index]
      if group and group.marker_only then return cancel_name_edit() end
      if group and group.preview_key then custom_names[group.preview_key] = new_name end
      if group and group.region_order then draft_order[group.region_order] = new_name end
    end
    save_draft_state()
    edit_name_index = nil
    edit_name_text = ""
    edit_name_source = nil
    edit_name_cursor = 1
    edit_name_select_all = false
    CLIP.clear_sel()
    CLIP.scroll_px = 0
    CLIP.edit_initial = nil
    active_field = nil
  end

  function cancel_name_edit()
    edit_name_index = nil
    edit_name_text = ""
    edit_name_source = nil
    edit_name_cursor = 1
    edit_name_select_all = false
    CLIP.clear_sel()
    CLIP.scroll_px = 0
    CLIP.edit_initial = nil
    active_field = nil
  end

  local function pending_name_rows(groups, names)
    local pending = {}
    local region_number = 0
    for _, group in ipairs(groups or {}) do
      if is_region_row(group) then
        region_number = region_number + 1
        local order = group.region_order or region_number
        local intended = group.edited_name
        if intended == nil and names and names[order] and trim(names[order]) ~= "" then
          intended = names[order]
        end
        if intended ~= nil then
          local base_name = trim(intended)
          local target_name = base_name ~= "" and base_name or string.format("%02d", region_number)
          if state.number_names and base_name ~= "" then
            target_name = string.format("%02d %s", region_number, base_name)
          end
          local actual_name = group.existing_region and trim(group.name or "") or nil
          if actual_name ~= target_name then
            pending[#pending + 1] = { group = group, name = target_name }
          end
        end
      end
    end
    return pending
  end

  local function apply_pending_names(groups, names)
    local pending = pending_name_rows(groups, names)
    if #pending == 0 then return 0, 0 end

    local updated_count, created_count = 0, 0
    reaper.PreventUIRefresh(1)
    reaper.Undo_BeginBlock()
    for _, row in ipairs(pending) do
      local group = row.group
      if group.existing_region and group.existing_idx then
        local color = group.existing_color or REGION_COLOR
        if reaper.SetProjectMarker3 then
          reaper.SetProjectMarker3(0, group.existing_idx, true, group.region_start, group.region_end, row.name, color)
        else
          reaper.DeleteProjectMarker(0, group.existing_idx, true)
          reaper.AddProjectMarker2(0, true, group.region_start, group.region_end, row.name, group.existing_idx, color)
        end
        updated_count = updated_count + 1
      else
        reaper.AddProjectMarker2(0, true, group.region_start, group.region_end, row.name, -1, REGION_COLOR)
        created_count = created_count + 1
      end
    end
    reaper.Undo_EndBlock(ZP_UI.T("Salva nomi in bozza nelle regioni"), -1)
    reaper.PreventUIRefresh(-1)
    reaper.UpdateArrange()
    return updated_count, created_count
  end

  local function confirm_close_with_pending_names()
    local _, groups, names = rebuild()
    if edit_name_index and active_field == "inline_name" then
      commit_name_edit(groups)
      _, groups, names = rebuild()
    end
    save_draft_state()
    local pending = #pending_name_rows(groups, names)
    if pending == 0 then return true end
    local noun = pending == 1 and ZP_UI.T("nome") or ZP_UI.T("nomi")
    local message = string.format(
      ZP_UI.T("%d %s sono ancora in bozza e non sono applicati alle regioni.\n\nSì: applica i nomi alle rispettive regioni e chiude.\nNo: scarta i nomi in bozza e chiude.\nAnnulla: torna al Gestore."),
      pending,
      noun
    )
    local answer = reaper.ShowMessageBox(message, SCRIPT_TITLE, 3)
    if answer == 7 then
      clear_name_state()
      notify_status(ZP_UI.T("Nomi in bozza scartati."))
      return true
    end
    if answer ~= 6 then return false end
    local updated, created = apply_pending_names(groups, names)
    save_draft_state()
    save_project_file()
    notify_status(string.format(ZP_UI.T("Nomi salvati nelle regioni: %d aggiornate, %d create."), updated, created))
    return true
  end

  local function start_preview_inline_name_input(groups, index, select_all)
    local group = groups and groups[index]
    if not group or group.marker_only then return false end
    if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
    selected_preview = index
    edit_name_index = index
    edit_name_text = group.edited_name or group.name or ""
    edit_name_source = "preview"
    edit_name_cursor = #edit_name_text + 1
    edit_name_select_all = select_all and edit_name_text ~= ""
    CLIP.clear_sel()
    CLIP.scroll_px = 0
    CLIP.edit_initial = edit_name_text
    active_field = "inline_name"
    return true
  end


  local function start_marker_inline_name_input(groups, index, select_all)
    local group = groups and groups[index]
    if not (group and group.marker_only and group.marker_idx) then return false end
    if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
    selected_preview = index
    edit_name_index = index
    edit_name_text = group.marker_name or ""
    edit_name_source = "marker"
    edit_name_cursor = #edit_name_text + 1
    edit_name_select_all = select_all and edit_name_text ~= ""
    CLIP.clear_sel()
    CLIP.scroll_px = 0
    CLIP.edit_initial = edit_name_text
    active_field = "inline_name"
    return true
  end

  local function start_region_play(group)
    if not group then return end
    play_until = group.region_end
    reaper.SetEditCurPos(math.max(0, group.region_start - PLAY_PREROLL), true, false)
    reaper.Main_OnCommand(1007, 0)
  end

  local function create_selected_regions_from_preview(groups, names, state)
    if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
    save_draft_state()
    local _, fresh_groups, fresh_names, _ = rebuild()
    fresh_groups, fresh_names = selected_or_all_groups(fresh_groups, fresh_names)
    local final_names = {}
    for i, group in ipairs(fresh_groups) do final_names[i] = group.edited_name or fresh_names[i] or group.name end
    local created_ok = create_regions(fresh_groups, final_names, state)
    if created_ok then
      local created_regions = matching_export_regions(fresh_groups)
      if #created_regions > 0 then
        region_selection.set(created_regions, true)
        set_time_selection_for_regions_or_groups(created_regions)
      end
      chosen_mixdown_groups = fresh_groups
      chosen_mixdown_info = render_folder_info(fresh_groups)
      reaper.UpdateArrange()
    end
    return created_ok
  end

  local function stop_region_play()
    play_until = nil
    reaper.Main_OnCommand(1016, 0)
  end

  local function ensure_preview_row_visible(index)
    if not index then return end
    local rows = math.max(1, preview_visible_rows or 14)
    if index < preview_scroll + 1 then
      preview_scroll = math.max(0, index - 1)
    elseif index > preview_scroll + rows then
      preview_scroll = math.max(0, index - rows)
    end
  end

  local function advance_name_edit(groups, step)
    step = (step == -1) and -1 or 1
    local source_before = edit_name_source
    local next_index = (edit_name_index or 0) + step
    commit_name_edit(groups)
    if source_before == "preview" then
      next_index = CLIP.step_region_row_index(groups, next_index, step)
    end
    if source_before == "preview" and next_index and groups[next_index] then
      local next_group = groups[next_index]
      edit_name_index = next_index
      edit_name_text = next_group.edited_name or next_group.name or ""
      edit_name_source = "preview"
      edit_name_cursor = #edit_name_text + 1
      edit_name_select_all = edit_name_text ~= ""
      CLIP.clear_sel()
      CLIP.scroll_px = 0
      CLIP.edit_initial = edit_name_text
      selected_preview = next_index
      ensure_preview_row_visible(selected_preview)
      active_field = "inline_name"
      if play_row then start_region_play(next_group) end
    elseif source_before == "names" then
      local _, next_groups, next_names = rebuild()
      local next_limit = math.max(#next_groups, #next_names + 1, 1)
      if next_index >= 1 and next_index <= next_limit then
        edit_name_index = next_index
        edit_name_text = next_names[next_index] or ""
        edit_name_source = "names"
        edit_name_cursor = #edit_name_text + 1
        edit_name_select_all = edit_name_text ~= ""
        CLIP.clear_sel()
        CLIP.scroll_px = 0
        CLIP.edit_initial = edit_name_text
        local vis = CLIP.names_rows or 12
        if next_index <= names_scroll then names_scroll = math.max(0, next_index - 1)
        elseif next_index > names_scroll + vis then names_scroll = next_index - vis end
        active_field = "inline_name"
        if play_row then
          for row_idx, row_group in ipairs(next_groups) do
            if row_group.region_order == next_index then
              selected_preview = row_idx
              start_region_play(row_group)
              break
            end
          end
        end
      end
    end
  end

  local function loop()
    -- Cambio di scheda progetto: i nomi in bozza e le selezioni sono del progetto di prima.
    -- Si rileggono dal progetto attivo (prima si sarebbero salvati sopra i suoi).
    local cur_proj = reaper.EnumProjects(-1)
    if cur_proj and cur_proj ~= state.proj then
      state.proj = cur_proj
      cancel_name_edit()
      show_mixdown_settings, mixdown_draft = false, nil
      chosen_mixdown_info, chosen_mixdown_groups = nil, nil
      state.names_text = project_draft_get("names_text")
      state.draft_names = project_draft_get("draft_names")
      state.draft_order = project_draft_get("draft_order")
      custom_names = decode_draft_names(state.draft_names)
      draft_order = decode_draft_order(state.draft_order)
      names_undo, names_anchor_row, names_scroll = nil, nil, 0
      selected_rows, selected_marker_indices, selected_marker_index = {}, {}, nil
      selected_preview, preview_scroll, last_range_anchor = 1, 0, 1
      last_rm_selection_hash = ""
      if play_until then stop_region_play() end
    end
    local _, _, current_region_count = reaper.CountProjectMarkers(0)
    if current_region_count ~= last_project_region_count then
      last_project_region_count = current_region_count
      if reaper.JS_Window_Find and reaper.JS_Window_Show then
        local title = reaper.JS_Localize and reaper.JS_Localize("Region/Marker Manager", "common") or "Region/Marker Manager"
        local manager = reaper.JS_Window_Find(title, true)
        if manager then
          local was_visible = reaper.JS_Window_IsVisible and reaper.JS_Window_IsVisible(manager)
          reaper.Main_OnCommand(40326, 0) -- close
          reaper.Main_OnCommand(40326, 0) -- open
          manager = reaper.JS_Window_Find(title, true)
          if manager and reaper.JS_Window_Show and not was_visible then
            reaper.JS_Window_Show(manager, "HIDE")
          end
        end
      end
    end

    local ch = gfx.getchar()
    if ch < 0 then
      if confirm_close_with_pending_names() then
        RenderCopy.clear_gestore()
        gfx.quit()
        return
      end
      local real_g = gfx._real or gfx
      gfx.init(SCRIPT_TITLE, math.max(real_g.w or FIXED_WINDOW_W, 300), math.max(real_g.h or 660, 240))
    end
    -- Ridimensionamento libero: ZP_GfxScale scala proporzionalmente invece di bloccare a FIXED_WINDOW_W.
    poll_mixdown_report_monitor()
    if render_dialog_lock_until > 0 then
      if not pending_mixdown_report then
        local now = reaper.time_precise()
        if now - last_render_window_check > 0.5 then
          last_render_window_check = now
          if not render_window_is_open(false) then
            render_debug_log("render_dialog_lock | rilascio: finestra render non trovata")
            render_dialog_lock_until = 0
          end
        end
      end
    end
    if play_until then
      local play_state = reaper.GetPlayState()
      if (play_state & 1) == 1 then
        if reaper.GetPlayPosition() >= play_until - 0.02 then stop_region_play() end
      else
        play_until = nil
      end
    end
    if ch == 27 then
      if show_mixdown_settings then show_mixdown_settings = false mixdown_draft = nil
      elseif edit_name_index then cancel_name_edit()
      else
        if confirm_close_with_pending_names() then
          RenderCopy.clear_gestore()
          gfx.quit()
          return
        end
      end
    end

    local items, groups, names, source = rebuild()
    sync_preview_from_project(groups)

    if active_field == "inline_name" and ch > 0 then
      local mod_shift = (gfx.mouse_cap & 8) == 8
      local mod_alt = (gfx.mouse_cap & 16) == 16
      if CLIP.is_undo_key(ch) then
        if edit_name_text ~= (CLIP.edit_initial or "") then
          edit_name_text = CLIP.edit_initial or ""
          edit_name_cursor = #edit_name_text + 1
          edit_name_select_all = false
          CLIP.clear_sel()
          CLIP.scroll_px = 0
        else
          cancel_name_edit()
          if undo_last_name_change() then notify_status(ZP_UI.T("Modifica nomi annullata.")) end
        end
      elseif edit_name_source == "names" and mod_alt and (ch == KEY_UP or ch == KEY_DOWN) then
        local target = (ch == KEY_UP) and (edit_name_index - 1) or (edit_name_index + 1)
        if target >= 1 then
          remember_names_before_change()
          local other = (parse_names_preserve_rows(state.names_text))[target] or ""
          state.names_text = set_line_in_text(state.names_text, edit_name_index, other)
          state.names_text = set_line_in_text(state.names_text, target, trim(edit_name_text))
          local ord_tmp = draft_order[edit_name_index]
          draft_order[edit_name_index] = draft_order[target]
          draft_order[target] = ord_tmp
          edit_name_index = target
          CLIP.edit_initial = edit_name_text
          CLIP.clear_sel()
          CLIP.scroll_px = 0
          if target <= names_scroll then names_scroll = math.max(0, target - 1)
          elseif target > names_scroll + names_rows then names_scroll = target - names_rows end
          save_draft_state()
        end
        ch = 0
      elseif ch == KEY_UP or ch == KEY_DOWN then
        advance_name_edit(groups, ch == KEY_UP and -1 or 1)
        ch = 0
      elseif CLIP.is_paste_key(ch) then
        local raw = get_clipboard()
        if raw and raw ~= "" then
          if edit_name_source == "names" and #parse_names(raw) > 1 then
            paste_name_list_from_row(raw, edit_name_index or 1, groups)
          else
            local chunk = CLIP.inline_clipboard_chunk(raw)
            if chunk then
              edit_name_text, edit_name_cursor, edit_name_select_all = CLIP.delete_sel(edit_name_text, edit_name_cursor, edit_name_select_all)
              local c = math.max(1, math.min(edit_name_cursor or (#edit_name_text + 1), #edit_name_text + 1))
              edit_name_text = edit_name_text:sub(1, c - 1) .. chunk .. edit_name_text:sub(c)
              edit_name_cursor = c + #chunk
              edit_name_select_all = false
            end
          end
        end
      elseif CLIP.is_copy_key(ch) then
        local sa, sb = CLIP.sel_range(edit_name_text, edit_name_select_all)
        if sa then CLIP.set_clipboard(edit_name_text:sub(sa, sb - 1))
        elseif edit_name_text ~= "" then CLIP.set_clipboard(edit_name_text) end
      elseif CLIP.is_cut_key(ch) then
        local sa, sb = CLIP.sel_range(edit_name_text, edit_name_select_all)
        if sa then
          CLIP.set_clipboard(edit_name_text:sub(sa, sb - 1))
          edit_name_text, edit_name_cursor, edit_name_select_all = CLIP.delete_sel(edit_name_text, edit_name_cursor, edit_name_select_all)
        elseif edit_name_text ~= "" then
          CLIP.set_clipboard(edit_name_text)
          edit_name_text = ""
          edit_name_cursor = 1
          edit_name_select_all = false
          CLIP.clear_sel()
        end
      elseif is_select_all_key(ch) then
        CLIP.clear_sel()
        edit_name_select_all = true
        edit_name_cursor = #edit_name_text + 1
      elseif ch == KEY_TAB or ch == 13 then
        advance_name_edit(groups)
      elseif ch == KEY_LEFT or ch == KEY_RIGHT or ch == KEY_HOME or ch == KEY_END then
        local sa, sb = CLIP.sel_range(edit_name_text, edit_name_select_all)
        if (not mod_shift) and sa and (ch == KEY_LEFT or ch == KEY_RIGHT) then
          edit_name_cursor, edit_name_select_all = CLIP.move_cursor(edit_name_text, edit_name_cursor, ch == KEY_LEFT and sa or sb, false, edit_name_select_all)
        else
          local dest = edit_name_cursor
          if ch == KEY_LEFT then dest = mod_alt and CLIP.prev_word(edit_name_text, edit_name_cursor) or prev_cursor(edit_name_text, edit_name_cursor)
          elseif ch == KEY_RIGHT then dest = mod_alt and CLIP.next_word(edit_name_text, edit_name_cursor) or next_cursor(edit_name_text, edit_name_cursor)
          elseif ch == KEY_HOME then dest = 1
          elseif ch == KEY_END then dest = #edit_name_text + 1 end
          edit_name_cursor, edit_name_select_all = CLIP.move_cursor(edit_name_text, edit_name_cursor, dest, mod_shift, edit_name_select_all)
        end
      else
        local sa = CLIP.sel_range(edit_name_text, edit_name_select_all)
        if sa then
          if is_delete_key(ch) then
            edit_name_text, edit_name_cursor, edit_name_select_all = CLIP.delete_sel(edit_name_text, edit_name_cursor, edit_name_select_all)
          else
            local typed = text_from_char(ch, false)
            if typed then
              edit_name_text, edit_name_cursor, edit_name_select_all = CLIP.delete_sel(edit_name_text, edit_name_cursor, edit_name_select_all)
              local c = math.max(1, math.min(edit_name_cursor or (#edit_name_text + 1), #edit_name_text + 1))
              edit_name_text = edit_name_text:sub(1, c - 1) .. typed .. edit_name_text:sub(c)
              edit_name_cursor = c + #typed
            end
          end
        else
          edit_name_text, edit_name_cursor = edit_text_at_cursor(edit_name_text, edit_name_cursor, ch, false)
          edit_name_select_all = false
        end
      end
    elseif active_field and ch > 0 then
      if is_select_all_key(ch) and (active_field == "gap" or active_field == "pad_in" or active_field == "pad_out") then
        numeric_select_all[active_field] = true
        numeric_cursor[active_field] = #(active_field == "gap" and gap_text or active_field == "pad_in" and pad_in_text or pad_out_text) + 1
      elseif ch == 13 then
        active_field = nil
      elseif active_field == "gap" then
        if numeric_select_all.gap then
          gap_text, numeric_cursor.gap, numeric_select_all.gap = edit_selected_numeric(gap_text, ch)
        else
          gap_text, numeric_cursor.gap = edit_numeric_at_cursor(gap_text, numeric_cursor.gap, ch)
        end
      elseif active_field == "pad_in" then
        if numeric_select_all.pad_in then
          pad_in_text, numeric_cursor.pad_in, numeric_select_all.pad_in = edit_selected_numeric(pad_in_text, ch)
        else
          pad_in_text, numeric_cursor.pad_in = edit_numeric_at_cursor(pad_in_text, numeric_cursor.pad_in, ch)
        end
      elseif active_field == "pad_out" then
        if numeric_select_all.pad_out then
          pad_out_text, numeric_cursor.pad_out, numeric_select_all.pad_out = edit_selected_numeric(pad_out_text, ch)
        else
          pad_out_text, numeric_cursor.pad_out = edit_numeric_at_cursor(pad_out_text, numeric_cursor.pad_out, ch)
        end
      end
    elseif ch == 13 then
      start_preview_inline_name_input(groups, selected_preview, false)
    elseif CLIP.is_undo_key(ch) and not show_mixdown_settings then
      if undo_last_name_change() then notify_status(ZP_UI.T("Modifica nomi annullata.")) end
    elseif CLIP.is_paste_key(ch) then
      local pasted = set_clipboard_or_prompt()
      if pasted then
        local start_row = paste_start_row_for_groups(groups) or 1
        paste_name_list_from_row(pasted, start_row, groups)
      end
    end

    local mouse_down = (gfx.mouse_cap & 1) == 1
    local clicked = mouse_down and not last_mouse_down
    local right_down = (gfx.mouse_cap & 2) == 2
    local right_clicked = right_down and not CLIP.last_right_down
    -- Il clic che riporta il focus alla finestra (dopo aver copiato un nome da un'altra app) non e' un
    -- comando: prima chiudeva la riga in modifica e spostava la selezione, e l'incolla finiva sulla riga sbagliata.
    local has_focus = ((gfx.getchar(65536) or 0) & 1) == 1
    if not has_focus then refocus_guard = true
    elseif refocus_guard and not mouse_down and not right_down then refocus_guard = false end
    if refocus_guard and mouse_down then clicked = false end
    if refocus_guard and right_down then right_clicked = false end
    local overlay_clicked = clicked
    if show_mixdown_settings then clicked = false; right_clicked = false end
    last_mouse_down = mouse_down
    CLIP.last_right_down = right_down
    if mouse_down and CLIP.drag_active and active_field == "inline_name" then
      edit_name_cursor = CLIP.cursor_from_x_scrolled(edit_name_text, gfx.mouse_x, CLIP.drag_left_x)
      edit_name_select_all = false
      CLIP.set_sel(CLIP.drag_anchor, edit_name_cursor, edit_name_text)
    elseif not mouse_down then
      CLIP.drag_active = false
    end
    local wheel = gfx.mouse_wheel
    gfx.mouse_wheel = 0

    -- Fra la prima ricostruzione e qui cambia qualcosa solo se e' arrivato un tasto.
    if ch > 0 then items, groups, names, source = rebuild() end
    for group_index, group in ipairs(groups) do group.__row_index = group_index end
    local region_count = count_region_rows(groups)
    local renderable_region_count = count_renderable_region_rows(groups)
    if selected_preview > #groups then selected_preview = math.max(1, #groups) end
    for index in pairs(selected_rows) do
      if index > #groups then selected_rows[index] = nil end
    end
    if ch == KEY_UP or ch == KEY_DOWN then
      if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
      local step = ch == KEY_UP and -1 or 1
      local next_index = selected_preview + step
      while next_index >= 1 and next_index <= #groups and not is_region_row(groups[next_index]) do
        next_index = next_index + step
      end
      if next_index >= 1 and next_index <= #groups and is_region_row(groups[next_index]) then
        selected_preview = next_index
        selected_marker_index = nil
        selected_marker_indices = {}
        select_preview_row(next_index, groups)
        if selected_preview < preview_scroll + 1 then preview_scroll = selected_preview - 1 end
        if selected_preview > preview_scroll + 14 then preview_scroll = selected_preview - 14 end
        if play_row then start_region_play(groups[next_index]) end
        notify_status(string.format(ZP_UI.T("Regione %02d: %s"), groups[next_index].region_order or next_index, groups[next_index].edited_name or groups[next_index].name or ZP_UI.T("senza nome")))
      end
    end


    hovered_button_help = nil
    ZP_UI.fill_background()
    ZP_UI.draw_header({
      fallback_icon = draw_export_icon,
      title = ZP_UI.T("Gestore Progetto"),
      description = ZP_UI.T("Crea regioni nominate per esportare file separati. Gli item non vengono modificati.")
    })

    local content_right = FIXED_WINDOW_W - 22
    -- il vecchio pannello HELP ME e' sostituito dalla guida, aperta sulla sezione del Gestore
    if draw_button({ x = content_right - 34, y = 22, w = 34, h = 34 }, "?", false, true, clicked) then
      ZP_UI.open_help("tool-17")
    end
    -- Set 1-3: tre impostazioni veloci prima del "?".
    for n = 1, 3 do
      local rect = { x = content_right - 34 - 8 - (4 - n) * 32 + 4, y = 22, w = 28, h = 34 }
      local tip = string.format(ZP_UI.T("Set %d - %s: %s. Clic: applica. Maiusc+clic: salva qui le impostazioni attuali."),
        n, ZP_UI.T(Presets.names[n]), Presets.summary(n))
      if draw_button(rect, tostring(n), false, true, clicked, "tab", tip) then
        if (gfx.mouse_cap & 8) == 8 then
          Presets.save(n, state)
          notify_status(string.format(ZP_UI.T("Set %d salvato con le impostazioni attuali."), n))
        else
          Presets.apply(n, state)
          save_state(state)
          gap_text, pad_in_text, pad_out_text = tostring(state.gap), tostring(state.pad_in), tostring(state.pad_out)
          active_field = nil
          notify_status(string.format(ZP_UI.T("Set %d applicato: %s."), n, ZP_UI.T(Presets.names[n])))
        end
      end
    end
    gfx.setfont(1, "Arial", 11 + ZP_UI.font_bonus)
    gfx.set(0.55, 0.60, 0.68, 1)
    gfx.x = content_right - 34 - 8 - 3 * 32 + 4 - 30
    gfx.y = 33
    gfx.drawstr("SET")
    gfx.setfont(1, "Arial", 13 + ZP_UI.font_bonus)

    local render_info = chosen_mixdown_info or render_folder_info(groups)
    local status_color, status_label = mixdown_folder_status_cached(chosen_mixdown_info)
    local render_panel_x = content_right - 394
    local choose_btn = { x = render_panel_x, y = 64, w = 94, h = 28 }
    local create_top_btn = { x = render_panel_x + 100, y = 64, w = 104, h = 28 }
    -- Riga 1: Selezione, Crea | Copia (flag) + Render. Riga 2: Index, Log (flag) | + Queue, Que.
    -- Riga 3: riquadro Formato, che al clic apre le impostazioni (non serve piu' un pulsante Set).
    local copy_flag_btn = { x = render_panel_x + 210, y = 64, w = 84, h = 28 }
    local prepare_btn = { x = render_panel_x + 300, y = 64, w = 94, h = 28 }
    local index_btn = { x = render_panel_x + 100, y = 98, w = 70, h = 24 }
    local log_btn = { x = render_panel_x + 174, y = 98, w = 58, h = 24 }
    local queue_btn = { x = render_panel_x + 236, y = 98, w = 76, h = 24 }
    local open_queue_btn = { x = render_panel_x + 316, y = 98, w = 78, h = 24 }
    local selection_active = selected_row_count(groups) > 0
    if draw_button(choose_btn, ZP_UI.T("Selezione"), selection_active, region_count > 0, clicked, "tab_contrast") then
      if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
      save_draft_state()
      local group = groups[selected_preview]
      if group and group.marker_only then
        chosen_mixdown_info = render_folder_info_from_marker_row(group)
        chosen_mixdown_groups = region_groups_for_marker_section(group)
        mark_selected_rows_for_render_groups(groups, chosen_mixdown_groups)
        selected_marker_indices = { [selected_preview] = true }
        selected_marker_index = selected_preview
      else
        local render_groups = selected_or_all_groups(groups, names)
        chosen_mixdown_groups = render_groups
        chosen_mixdown_info = render_folder_info(render_groups)
      end
      select_project_material_for_groups(chosen_mixdown_groups or {}, state)
    end
    local chosen_count_top = selected_row_count(groups)
    local create_top_label = chosen_count_top > 0 and ZP_UI.T("Crea Selez.") or ZP_UI.T("Crea Regioni")
    if draw_button(create_top_btn, create_top_label, false, region_count > 0, clicked, "tab") then
      create_selected_regions_from_preview(groups, names, state)
      items, groups, names, source = rebuild()
      region_count = count_region_rows(groups)
      renderable_region_count = count_renderable_region_rows(groups)
    end
    state.preroll_warmup = false -- Forza la disattivazione del ghost in background
    if draw_button(index_btn, "Index", state.mixdown_index_enabled, true, clicked, "flag") then
      state.mixdown_index_enabled = not state.mixdown_index_enabled
      save_draft_state()
      if state.mixdown_index_enabled then
        notify_status(ZP_UI.T("Mixdown Index attivo: aggiorno anche Mixdown Index CSV."))
      else
        notify_status(ZP_UI.T("Mixdown Index disattivato: aggiorno solo Mixdown Report CSV."))
      end
    end
    RenderCopy.publish_gestore(false)
    RenderCopy.trigger_render = RenderCopy.consume_render_request()
    local render_button_ready = renderable_region_count > 0 and reaper.time_precise() >= render_dialog_lock_until and not pending_mixdown_report
    if RenderCopy.trigger_render and not render_button_ready then
      RenderCopy.trigger_render = false
      if renderable_region_count == 0 then
        apply_mixdown_render_settings()
        notify_status(ZP_UI.T("Render richiesto da Render & Copy: nessuna regione pronta, apro la finestra di render col formato del Gestore."))
        reaper.Main_OnCommand(40015, 0)
      else
        notify_status(ZP_UI.T("Render richiesto da Render & Copy: finestra di render o report già in corso."))
      end
    end
    if draw_button(prepare_btn, "Render", false, render_button_ready, clicked, "save") or (RenderCopy.trigger_render and render_button_ready) then
      RenderCopy.trigger_render = false
      render_dialog_lock_until = reaper.time_precise() + 300.0
      render_debug_log("render_button | click Render lock_until=" .. tostring(render_dialog_lock_until))
      if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
      save_draft_state()
      if not RenderCopy.confirm("render") then
        render_debug_log("render_button | annullato: Render & Copy non attivo")
        render_dialog_lock_until = 0
        goto skip_prepare_mixdown
      end
      local render_groups = chosen_mixdown_groups
      local folder = chosen_mixdown_info
      if not render_groups then
        render_groups, folder = mixdown_selection_from_active_marker(groups)
      end
      if not render_groups then render_groups = selected_or_all_groups(groups, names) end
      folder = folder or render_folder_info(render_groups)
      local folder_path = mixdown_folder_path(folder)
      render_debug_log(string.format(
        "render_button | selection groups=%d folder=%s folder_path=%s",
        #(render_groups or {}),
        log_escape((folder and (folder.relative or folder.safe_name or folder.raw_name)) or ""),
        log_escape(folder_path or "")
      ))
      if folder_path and directory_exists(folder_path) and directory_has_files(folder_path) then
        local msg = ZP_UI.T("La cartella Mixdown contiene gia' file:\n") .. folder.relative .. ZP_UI.T("\n\nNon sovrascrivo nulla automaticamente. Controlla la finestra Render to File prima di premere Render.\n\nProcedere?")
        if reaper.ShowMessageBox(msg, SCRIPT_TITLE, 4) ~= 6 then
          render_debug_log("render_button | annullato: cartella mixdown gia piena")
          render_dialog_lock_until = 0
          goto skip_prepare_mixdown
        end
        render_debug_log("render_button | confermata cartella mixdown gia piena")
      end
      local prepared_ok, prepared_folder, prepared_regions = prepare_render_mixdown(render_groups, folder, state.preroll_warmup)
      if prepared_ok then
        local expected_folder = mixdown_folder_path(prepared_folder or folder)
        if expected_folder then arm_mixdown_report_monitor(prepared_regions or region_rows_for_render(render_groups), prepared_folder or folder, expected_folder, state.preroll_warmup) end
        render_debug_log("render_button | Render to File preparato")
      else
        render_debug_log("render_button | preparazione fallita, rilascio lock")
        render_dialog_lock_until = 0
      end
      ::skip_prepare_mixdown::
    end
    if draw_button(queue_btn, "+ Queue", false, renderable_region_count > 0, clicked, "tab") then
      if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
      save_draft_state()
      local sections = queue_sections_from_current_selection(groups, chosen_mixdown_groups, chosen_mixdown_info)
      if not sections or #sections == 0 then
        reaper.ShowMessageBox(ZP_UI.T("Prima scegli una o piu' sezioni/marker con 'Selezione', oppure lascia attiva una riga marker Lane 1/Lane 2.\n\nLa queue lavora per cartella marker: ogni job contiene tutte le regioni della sua sezione."), SCRIPT_TITLE, 0)
        goto skip_queue_mixdown
      end
      if not RenderCopy.confirm(ZP_UI.T("render in coda")) then goto skip_queue_mixdown end
      local added_jobs = 0
      local added_regions = 0
      for _, section in ipairs(sections) do
        local section_groups = section.groups or {}
        local section_folder = section.folder or render_folder_info(section_groups)
        if #region_rows_for_render(section_groups) > 0 and add_mixdown_section_to_queue(section_groups, section_folder) then
          added_jobs = added_jobs + 1
          added_regions = added_regions + #real_mixdown_regions(region_rows_for_render(section_groups))
        end
      end
      if added_jobs > 1 then
        notify_status(string.format(ZP_UI.T("Aggiunti %d job alla Render Queue, uno per cartella marker, con %d regioni totali."), added_jobs, added_regions))
      end
      ::skip_queue_mixdown::
    end
    local native_queue_count = render_queue_count_cached()
    if draw_button(open_queue_btn, "Que", native_queue_count > 0, native_queue_count > 0, clicked, native_queue_count > 0 and "save" or nil,
        ZP_UI.T("Apre la Render Queue nativa di REAPER (si accende quando ci sono render in coda).")) then
      render_debug_log("open_queue_button | apro Render Queue count=" .. tostring(native_queue_count))
      reaper.Main_OnCommand(OPEN_RENDER_QUEUE_CMD, 0)
    end
    do
      local _, copy_on = RenderCopy.state()
      local copy_help = copy_on
        and ZP_UI.T("Led acceso: ZP Render & Copy e' aperto con la copia automatica accesa, i render vanno anche nella cartella di consegna. Clic: apre Render & Copy.")
        or ZP_UI.T("Led spento: ZP Render & Copy e' chiuso o ha la copia automatica spenta, i render restano solo in Mixdown. Clic: apre Render & Copy per accenderla.")
      if draw_button(copy_flag_btn, ZP_UI.T("Copia"), copy_on, true, clicked, "flag", copy_help) then
        RenderCopy.open()
      end
    end
    do
      local log_enabled = bool_from_state(reaper.GetExtState(EXT_SECTION, "mixdown_log_enabled"), false)
      if draw_button(log_btn, "Log", log_enabled, true, clicked, "flag",
          ZP_UI.T("Led acceso: salva lo storico dei render in un file di log Mixdown History.")) then
        local next_log = not log_enabled
        reaper.SetExtState(EXT_SECTION, "mixdown_log_enabled", tostring(next_log), true)
        save_draft_state()
        notify_status(next_log and ZP_UI.T("Log Mixdown History attivo.") or ZP_UI.T("Log Mixdown History disattivato."))
      end
    end
    local render_summary_x = create_top_btn.x
    local render_summary_w = content_right - render_summary_x
    -- "Occhio, renderizzo cosi'": riquadro acceso con led verde e testo in evidenza.
    -- Un clic apre le impostazioni del formato (qualita', frequenza, canali).
    local fmt_rect = { x = render_summary_x - 8, y = 122, w = render_summary_w + 8, h = 28 }
    local fmt_hover = point_in_rect(gfx.mouse_x, gfx.mouse_y, fmt_rect.x, fmt_rect.y, fmt_rect.w, fmt_rect.h)
    if fmt_hover then
      hovered_button_help = ZP_UI.T("Apre le impostazioni di formato, qualità, frequenza e canali del mixdown.")
      if clicked then
        mixdown_draft = copy_mixdown_settings()
        show_mixdown_settings = true
      end
    end
    gfx.set(fmt_hover and 0.13 or 0.10, fmt_hover and 0.31 or 0.24, fmt_hover and 0.22 or 0.17, 1)
    gfx.rect(fmt_rect.x, fmt_rect.y, fmt_rect.w, fmt_rect.h, true)
    gfx.set(fmt_hover and 0.55 or 0.32, fmt_hover and 0.95 or 0.80, fmt_hover and 0.70 or 0.50, 1)
    gfx.rect(fmt_rect.x, fmt_rect.y, fmt_rect.w, fmt_rect.h, false)
    gfx.set(0.32, 0.92, 0.52, 0.25)
    gfx.circle(render_summary_x + 6, 136, 8, true)
    gfx.set(0.32, 0.92, 0.52, 1)
    gfx.circle(render_summary_x + 6, 136, 5, true)
    gfx.setfont(1, "Arial", 14 + ZP_UI.font_bonus, "b")
    gfx.set(0.95, 1.00, 0.96, 1)
    gfx.x = render_summary_x + 22
    gfx.y = 128
    gfx.drawstr(fit_text(ZP_UI.T("Formato: ") .. mixdown_summary(), render_summary_w - 82))
    gfx.setfont(1, "Arial", 12 + ZP_UI.font_bonus)
    gfx.set(0.55, 0.78, 0.62, 1)
    local change_label = ZP_UI.T("clic: cambia")
    gfx.x = fmt_rect.x + fmt_rect.w - gfx.measurestr(change_label) - 8
    gfx.y = 129
    gfx.drawstr(change_label)
    gfx.setfont(1, "Arial", 13 + ZP_UI.font_bonus)
    gfx.x = render_summary_x
    gfx.y = 149
    gfx.drawstr(ZP_UI.T("Cartella:"))
    gfx.set(0.58, 0.78, 0.62, 1)
    gfx.x = render_summary_x + 72
    gfx.y = 149
    gfx.drawstr(fit_text(status_label, render_summary_w - 78))
    gfx.set(0.72, 0.77, 0.82, 1)
    gfx.x = render_summary_x
    gfx.y = 167
    gfx.drawstr(fit_text_middle(tostring(render_info.relative or "Mixdown/"), render_summary_w))

    local gap_rect = { x = 22, y = 104, w = 126, h = 32 }
    local pad_in_rect = { x = 168, y = 104, w = 126, h = 32 }
    local pad_out_rect = { x = 314, y = 104, w = 126, h = 32 }
    if draw_input(gap_rect, ZP_UI.T("Gap nuovo file (s)"), gap_text, active_field == "gap", true, clicked, numeric_cursor.gap, numeric_select_all.gap) then
      local now = reaper.time_precise()
      local is_double = last_input_click_field == "gap" and (now - last_input_click_time) < 0.35
      active_field = "gap"
      numeric_select_all.gap = is_double
      numeric_cursor.gap = is_double and (#gap_text + 1) or cursor_from_x(gap_text, gfx.mouse_x, gap_rect.x + 8)
      last_input_click_field, last_input_click_time = "gap", now
    end
    if not hovered_button_help and point_in_rect(gfx.mouse_x, gfx.mouse_y, gap_rect.x, gap_rect.y, gap_rect.w, gap_rect.h) then
      hovered_button_help = ZP_UI.T("Soglia di silenzio (s) oltre la quale due item consecutivi diventano file/regioni separati.")
    end
    if draw_input(pad_in_rect, ZP_UI.T("Padding inizio (s)"), pad_in_text, active_field == "pad_in", true, clicked, numeric_cursor.pad_in, numeric_select_all.pad_in) then
      local now = reaper.time_precise()
      local is_double = last_input_click_field == "pad_in" and (now - last_input_click_time) < 0.35
      active_field = "pad_in"
      numeric_select_all.pad_in = is_double
      numeric_cursor.pad_in = is_double and (#pad_in_text + 1) or cursor_from_x(pad_in_text, gfx.mouse_x, pad_in_rect.x + 8)
      last_input_click_field, last_input_click_time = "pad_in", now
    end
    if not hovered_button_help and point_in_rect(gfx.mouse_x, gfx.mouse_y, pad_in_rect.x, pad_in_rect.y, pad_in_rect.w, pad_in_rect.h) then
      hovered_button_help = ZP_UI.T("Margine aggiunto prima dell'inizio di ogni regione di export (secondi).")
    end
    if draw_input(pad_out_rect, ZP_UI.T("Padding fine (s)"), pad_out_text, active_field == "pad_out", true, clicked, numeric_cursor.pad_out, numeric_select_all.pad_out) then
      local now = reaper.time_precise()
      local is_double = last_input_click_field == "pad_out" and (now - last_input_click_time) < 0.35
      active_field = "pad_out"
      numeric_select_all.pad_out = is_double
      numeric_cursor.pad_out = is_double and (#pad_out_text + 1) or cursor_from_x(pad_out_text, gfx.mouse_x, pad_out_rect.x + 8)
      last_input_click_field, last_input_click_time = "pad_out", now
    end
    if not hovered_button_help and point_in_rect(gfx.mouse_x, gfx.mouse_y, pad_out_rect.x, pad_out_rect.y, pad_out_rect.w, pad_out_rect.h) then
      hovered_button_help = ZP_UI.T("Margine aggiunto dopo la fine di ogni regione di export (secondi).")
    end

    local list_btn_y = 104
    local list_btn_x = 454
    local paste_start_row = paste_start_row_for_groups(groups)
    local paste_button_label = paste_start_row and string.format(ZP_UI.T("Incolla da %02d"), paste_start_row) or ZP_UI.T("Incolla lista")
    if draw_button({ x = list_btn_x, y = list_btn_y, w = 142, h = 32 }, paste_button_label, false, true, clicked, nil,
        ZP_UI.T("Incolla un elenco di nomi (un nome per riga) partendo dalla riga o regione selezionata.")) then
      local pasted = set_clipboard_or_prompt()
      if pasted then
        paste_name_list_from_row(pasted, paste_start_row or 1, groups)
      end
    end
    if draw_button({ x = list_btn_x, y = list_btn_y + 38, w = 142, h = 32 }, ZP_UI.T("Svuota lista"), false, true, clicked, nil,
        ZP_UI.T("Un clic: annulla l'ultimo inserimento (Cmd/Ctrl+Z). Doppio clic: azzera tutti i nomi in bozza.")) then
      local now = reaper.time_precise()
      if now - last_clear_click_time < 0.45 then
        clear_name_state()
        notify_status(ZP_UI.T("Lista dei nomi azzerata."))
      elseif undo_last_name_change() then
        notify_status(ZP_UI.T("Ultimo inserimento annullato. Doppio clic su Svuota lista: azzera tutti i nomi."))
      else
        notify_status(ZP_UI.T("Niente da annullare. Doppio clic su Svuota lista: azzera tutti i nomi."))
      end
      last_clear_click_time = now
    end

    local mode_y = 178
    gfx.set(0.80, 0.78, 0.68, 1)
    gfx.x = 22
    gfx.y = mode_y - 19
    gfx.drawstr(ZP_UI.T("Sorgente"))
    local H = ZP_UI.T
    -- Sorgente: una sola scelta (led azzurro). Opzioni: led verde acceso = attiva.
    for _, s in ipairs({ { 22, 74, "Item", "items", "Usa gli item selezionati come sorgente." },
                         { 102, 90, H("Tracce"), "tracks", "Usa gli item delle tracce selezionate come sorgente." },
                         { 198, 94, "Folder+", "folder", "Usa le tracce selezionate e le relative sottotracce folder." },
                         { 298, 78, H("Tutte"), "all", "Usa tutti gli item del progetto come sorgente." } }) do
      if draw_button({ x = s[1], y = mode_y, w = s[2], h = 30 }, s[3], state.collect_mode == s[4], true, clicked, "radio", H(s[5])) then
        state.collect_mode = s[4]
        save_state(state)
      end
    end
    if draw_button({ x = 392, y = mode_y, w = 82, h = 30 }, "Video", state.include_video, true, clicked, "flag",
        H("Led acceso: i file video sono inclusi. Spento: solo audio.")) then
      state.include_video = not state.include_video
      save_state(state)
      notify_status(state.include_video and ZP_UI.T("File video inclusi.") or ZP_UI.T("File video esclusi: solo audio."))
    end
    -- Salvato come skip_muted (invariato nei progetti esistenti): il led mostra l'opposto, "muti inclusi".
    if draw_button({ x = 480, y = mode_y, w = 78, h = 30 }, H("Muti"), not state.skip_muted, true, clicked, "flag",
        H("Led acceso: gli item sulle tracce mute sono inclusi. Spento: esclusi.")) then
      state.skip_muted = not state.skip_muted
      save_state(state)
      notify_status(state.skip_muted and ZP_UI.T("Item muti esclusi.") or ZP_UI.T("Item muti inclusi."))
    end

    local action_y = mode_y + 42
    local old_count = count_own_regions()
    local transport_y = action_y
    if draw_button({ x = 22, y = action_y, w = 150, h = 30 }, H("Rimuovi vecchie"), state.delete_old, true, clicked, "flag",
        H("Led acceso: creando le regioni, prima si cancellano quelle gia' create da questo strumento (le regioni fatte a mano non si toccano), cosi' non restano doppioni. Chiede conferma.")) then
      state.delete_old = not state.delete_old
    end
    if draw_button({ x = 178, y = action_y, w = 100, h = 30 }, "Marker", state.make_markers, true, clicked, "flag",
        H("Led acceso: all'inizio di ogni regione si crea anche un marker.")) then
      state.make_markers = not state.make_markers
    end
    if draw_button({ x = 284, y = action_y, w = 124, h = 30 }, H("Numera nomi"), state.number_names, true, clicked, "flag",
        H("Led acceso: il numero della regione viene aggiunto al nome.")) then
      state.number_names = not state.number_names
    end
    local transport_x, transport_h = 420, math.floor(30 * 1.15 + 0.5)
    local sel_w, play_w, stop_w, save_w, gap = 99, 94, 67, 101, 9
    if draw_icon_label_button({ x = transport_x, y = transport_y, w = sel_w, h = transport_h }, play_row and "SEL ON" or "SEL OFF", play_row, region_count > 0, clicked, "play_select_contrast", "Sel", "select") then
      play_row = not play_row
      reaper.SetExtState(EXT_SECTION, "play_row", play_row and "1" or "0", true)
    end
    local play_x = transport_x + sel_w + gap
    if draw_icon_label_button({ x = play_x, y = transport_y, w = play_w, h = transport_h }, "Play", false, region_count > 0, clicked, "play_now", "Play", "play") then
      local group = groups[selected_preview]
      if is_region_row(group) then start_region_play(group) end
    end
    local stop_x = play_x + play_w + gap
    if draw_icon_label_button({ x = stop_x, y = transport_y, w = stop_w, h = transport_h }, "Stop", false, true, clicked, "stop", ZP_UI.T("Ferma la riproduzione della regione."), "stop") then
      stop_region_play()
    end
    local save_x = stop_x + stop_w + gap
    local saved_recently = (reaper.time_precise() - last_saved_time) < 1.3
    if draw_icon_label_button({ x = save_x, y = transport_y, w = save_w, h = transport_h }, saved_recently and "OK" or ZP_UI.T("Salva"), saved_recently, true, clicked, "save", ZP_UI.T("Salva"), "save") then
      if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
      save_draft_state()
      local _, save_groups, save_names = rebuild()
      local updated_names, created_names = apply_pending_names(save_groups, save_names)
      save_project_file()
      if updated_names + created_names > 0 then
        notify_status(string.format(ZP_UI.T("Nomi salvati nelle regioni: %d aggiornate, %d create."), updated_names, created_names))
      else
        notify_status(ZP_UI.T("Stato Gestore Progetto e progetto REAPER salvati."))
      end
      mark_saved()
    end
    local final_x = content_right - 78
    local final_y = action_y
    if draw_button({ x = final_x, y = final_y, w = 72, h = 30 }, ZP_UI.T("Annulla"), false, true, clicked) then
      if confirm_close_with_pending_names() then
        RenderCopy.clear_gestore()
        gfx.quit()
        return
      end
    end

    local status
    local effective_named = 0
    for _, group in ipairs(groups) do
      if is_region_row(group) then
        local order = group.region_order or 0
        local name = group.edited_name or names[order] or group.name
        if name and trim(name) ~= "" then effective_named = effective_named + 1 end
      end
    end
    if region_count > 0 and #items == 0 then
      status = string.format(ZP_UI.T("%d regioni esistenti nella time selection, %d nomi. Senza nome = numero regione."), region_count, effective_named)
    elseif #items == 0 then
      status = ZP_UI.T("Nessun item/regione trovato. Seleziona item, tracce o una time selection con regioni.")
    elseif effective_named == region_count then
      status = string.format(ZP_UI.T("%d item da %s, %d regioni, %d nomi effettivi. Tutto allineato."), #items, source, region_count, effective_named)
    else
      status = string.format(ZP_UI.T("%d item, %d regioni, %d nomi. Le regioni senza nome useranno il numero regione."), #items, region_count, effective_named)
    end
    if state.number_names then status = status .. ZP_UI.T(" Numero + nome attivo.") end
    local selected_count = selected_row_count(groups)
    local selected_renderable_count = 0
    for i, group in ipairs(groups) do
      if selected_rows[i] and is_region_row(group) and region_is_renderable(group) then
        selected_renderable_count = selected_renderable_count + 1
      end
    end
    if selected_count > 0 then
      status = status .. string.format(ZP_UI.T(" Selezionate %d righe (%d renderizzabili)."), selected_count, selected_renderable_count)
    end
    local excluded_region_count = region_count - renderable_region_count
    if excluded_region_count > 0 then
		status = status .. string.format(ZP_UI.T(" %d escluse (Lane 3+ o nascoste), in grigio."), excluded_region_count)
    end
    status = status .. string.format(ZP_UI.T(" Renderizzabili: %d/%d."), renderable_region_count, region_count)
    if old_count > 0 then
      status = status .. string.format(ZP_UI.T(" Regioni export gia' presenti: %d."), old_count)
    end
    gfx.set(effective_named == region_count and region_count > 0 and 0.64 or 0.95, effective_named == region_count and region_count > 0 and 0.85 or 0.70, effective_named == region_count and region_count > 0 and 0.72 or 0.44, 1)
    gfx.x = 22
    local status_y = action_y + 44
    gfx.y = status_y
    gfx.drawstr(fit_text(status, FIXED_WINDOW_W - 44))

    local box_y = status_y + 54
    local box_gap = 28
    local box_w = math.floor((FIXED_WINDOW_W - 44 - box_gap) * 0.5)
    local box_h = math.max(150, gfx.h - box_y - 58)
    local preview_box = { x = 22, y = box_y, w = box_w, h = box_h }
    local names_box = { x = preview_box.x + preview_box.w + box_gap, y = box_y, w = FIXED_WINDOW_W - (preview_box.x + preview_box.w + box_gap) - 22, h = box_h }
    local preview_row_h = 24
    local names_row_h = 20
    local preview_rows = math.max(1, math.floor((preview_box.h - 16) / preview_row_h))
    preview_visible_rows = preview_rows
    local names_rows = math.max(1, math.floor((names_box.h - 28) / names_row_h))
    CLIP.names_rows = names_rows
    preview_scroll = math.max(0, math.min(math.max(0, #groups - preview_rows), preview_scroll))
    local first_named_row = first_non_empty_name_row(names)
    local names_min_row = names_anchor_row or first_named_row
    local names_min_scroll = (names_min_row and names_min_row > 1) and (names_min_row - 1) or 0
    local names_max_scroll = math.max(names_min_scroll, math.max(0, #names - names_rows))
    names_scroll = math.max(names_min_scroll, math.min(names_max_scroll, names_scroll))

    gfx.set(0.80, 0.78, 0.68, 1)
    gfx.x = preview_box.x
    gfx.y = preview_box.y - 24
    gfx.drawstr(ZP_UI.T("Anteprima regioni"))
    gfx.set(0.10, 0.10, 0.13, 1)
    gfx.rect(preview_box.x, preview_box.y, preview_box.w, preview_box.h, true)
    gfx.set(0.34, 0.36, 0.42, 1)
    gfx.rect(preview_box.x, preview_box.y, preview_box.w, preview_box.h, false)

    if point_in_rect(gfx.mouse_x, gfx.mouse_y, preview_box.x, preview_box.y, preview_box.w, preview_box.h) and wheel ~= 0 then
      preview_scroll = math.max(0, math.min(math.max(0, #groups - preview_rows), preview_scroll - (wheel > 0 and 1 or -1)))
    end
    if not hovered_button_help and point_in_rect(gfx.mouse_x, gfx.mouse_y, preview_box.x, preview_box.y, preview_box.w, preview_box.h) then
      hovered_button_help = ZP_UI.T("Clic: seleziona · Doppio clic: rinomina · ↑/↓: scorri · Option/Alt+clic o tasto destro: seleziona item in timeline.")
    end

    CLIP.select_items_in_marker_section = function(marker_row, all_groups, additive)
      local s_start, s_end = CLIP.marker_section_bounds(marker_row)
      if not s_start then return 0 end
      local all_items = collect_items(CLIP.all_items_state(state))
      if not additive then reaper.SelectAllMediaItems(0, false) end
      local count, min_p, max_e = 0, nil, nil
      for _, it in ipairs(all_items or {}) do
        if it.end_pos > s_start - EPS and (not s_end or it.pos < s_end - EPS) then
          reaper.SetMediaItemSelected(it.item, true)
          count = count + 1
          min_p = min_p and math.min(min_p, it.pos) or it.pos
          max_e = max_e and math.max(max_e, it.end_pos) or it.end_pos
        end
      end
      if min_p and max_e then
        reaper.GetSet_LoopTimeRange(true, false, min_p, max_e, false)
        reaper.SetEditCurPos(min_p, true, false)
      end
      reaper.UpdateArrange()
      toggle_marker_section_selection(all_groups, marker_row, additive)
      notify_status(string.format(ZP_UI.T("Selezionati %d item del marker «%s»."), count, marker_row.marker_name or marker_row.marker_label or "Marker"))
      return count
    end

    CLIP.select_items_all_markers = function(all_groups)
      local markers = collect_project_markers()
      local count = 0
      if #markers > 0 then
        local first_pos = markers[1].pos
        local all_items = collect_items(CLIP.all_items_state(state))
        reaper.SelectAllMediaItems(0, false)
        local min_p, max_e = nil, nil
        for _, it in ipairs(all_items or {}) do
          if it.end_pos > first_pos - EPS then
            reaper.SetMediaItemSelected(it.item, true)
            count = count + 1
            min_p = min_p and math.min(min_p, it.pos) or it.pos
            max_e = max_e and math.max(max_e, it.end_pos) or it.end_pos
          end
        end
        if min_p and max_e then
          reaper.GetSet_LoopTimeRange(true, false, min_p, max_e, false)
          reaper.SetEditCurPos(min_p, true, false)
        end
        reaper.UpdateArrange()
      else
        count = select_items_overlapping_groups(region_rows_for_render(all_groups), CLIP.all_items_state(state))
      end
      selected_rows = {}
      for i, g in ipairs(all_groups or {}) do
        if is_region_row(g) then selected_rows[i] = true end
      end
      notify_status(string.format(ZP_UI.T("Selezionati %d item di tutti i marker."), count))
      return count
    end

    CLIP.select_items_for_rows = function(target_groups)
      local count = select_items_overlapping_groups(target_groups, CLIP.all_items_state(state))
      notify_status(string.format(ZP_UI.T("Selezionati %d item in timeline."), count))
      return count
    end

	    for row = 1, math.min(preview_rows, #groups) do
	      local idx = preview_scroll + row
	      local group = groups[idx]
	      local y = preview_box.y + 8 + ((row - 1) * preview_row_h)
	      local row_rect = { x = preview_box.x + 5, y = y - 3, w = preview_box.w - 10, h = preview_row_h - 1 }
	      local hovered = point_in_rect(gfx.mouse_x, gfx.mouse_y, row_rect.x, row_rect.y, row_rect.w, row_rect.h)
	      local is_marker = group and group.marker_only
	      if is_marker then
	        gfx.set(0.18, 0.19, 0.24, 1)
	        gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, true)
	        if hovered then
	          gfx.set(0.23, 0.22, 0.28, 1)
	          gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, true)
	        end
	        if clicked and hovered then
	          local now = reaper.time_precise()
	          local same_inline = active_field == "inline_name" and edit_name_source == "marker" and edit_name_index == idx
	          local is_double = (now - last_preview_click_time) < 0.35
	          if same_inline then
	            if is_double then
	              CLIP.clear_sel()
	              edit_name_select_all = true
	              edit_name_cursor = #edit_name_text + 1
	            else
	              CLIP.clear_sel()
	              edit_name_select_all = false
	              local prefix = string.format("[M%d] ", group.marker_number or group.marker_idx or 0)
	              local lx = preview_box.x + 10 + gfx.measurestr(prefix)
	              edit_name_cursor = CLIP.cursor_from_x_scrolled(edit_name_text, gfx.mouse_x, lx)
	              CLIP.drag_active, CLIP.drag_anchor, CLIP.drag_left_x = true, edit_name_cursor, lx
	            end
	          else
	            if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
	            active_field = nil
	            selected_preview = idx
	            if (gfx.mouse_cap & 16) == 16 then
	              CLIP.select_items_in_marker_section(group, groups, (gfx.mouse_cap & 8) == 8)
	            else
	              local additive = (gfx.mouse_cap & 4) == 4 or (gfx.mouse_cap & 32) == 32
	              toggle_marker_section_selection(groups, group, additive)
	              if is_double then
	                start_marker_inline_name_input(groups, idx, true)
	              end
	            end
	          end
	          last_preview_click_time = now
	        end
	        if right_clicked and hovered then
	          gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
	          local pick = gfx.showmenu(
	            ZP_UI.T("Seleziona tutti gli item di questo marker") .. "|" ..
	            ZP_UI.T("Seleziona tutti gli item di tutti i marker") .. "|" ..
	            ZP_UI.T("Seleziona tutte le righe in anteprima"))
	          if pick == 1 then
	            CLIP.select_items_in_marker_section(group, groups, false)
	          elseif pick == 2 then
	            CLIP.select_items_all_markers(groups)
	          elseif pick == 3 then
	            selected_rows = {}
	            for i, g in ipairs(groups) do if is_region_row(g) then selected_rows[i] = true end end
	            sync_preview_to_project(groups)
	          end
	        end
	      	local marker_prefix = string.format("[M%d] ", group.marker_number or group.marker_idx or 0)
	        if selected_marker_index == idx or selected_marker_indices[idx] then
	          gfx.set(0.10, 0.34, 0.47, 1)
	          gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, true)
	          gfx.set(0.38, 0.86, 1.0, 1)
	          gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, false)
	          gfx.rect(row_rect.x + 2, row_rect.y + 2, 4, row_rect.h - 4, true)
	        end
	        if edit_name_source == "marker" and edit_name_index == idx then
	          gfx.set(0.13, 0.17, 0.24, 1)
	          gfx.rect(row_rect.x + 4, row_rect.y + 1, row_rect.w - 8, row_rect.h - 2, true)
	          gfx.set(1.0, 0.78, 0.18, 1)
	          gfx.rect(row_rect.x + 4, row_rect.y + 1, row_rect.w - 8, row_rect.h - 2, false)
	          gfx.set(0.95, 0.68, 0.28, 1)
	          gfx.x = preview_box.x + 10
	          gfx.y = y
	          gfx.drawstr(marker_prefix)
	          local prefix_w = gfx.measurestr(marker_prefix)
	          CLIP.draw_inline_text(preview_box.x + 10 + prefix_w, y, preview_box.w - prefix_w - 22, edit_name_text, edit_name_cursor, edit_name_select_all, 0.95, 0.86, 0.66, ZP_UI.T("(nome marker)"))
	        else
	          gfx.set(0.95, 0.68, 0.28, 1)
	          gfx.x = preview_box.x + 10
	          gfx.y = y
	          gfx.drawstr(fit_text(group.marker_label or group.name or "[Marker]", preview_box.w - 24))
	        end
	        goto continue_preview_row
	      end
	      if idx == selected_preview then
	        gfx.set(0.12, 0.34, 0.46, 1)
	        gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, true)
      elseif hovered then
        gfx.set(0.16, 0.16, 0.20, 1)
        gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, true)
      end
      if selected_rows[idx] then
        gfx.set(0.96, 0.76, 0.28, 1)
        gfx.rect(row_rect.x + 2, row_rect.y + 2, 4, row_rect.h - 4, true)
        gfx.rect(row_rect.x + row_rect.w - 6, row_rect.y + 2, 4, row_rect.h - 4, true)
      end
      -- The swatch mirrors the timeline color; a theme-colored region stays neutral.
      local region_r, region_g, region_b = region_preview_rgb(group)
      if region_r then
        gfx.set(region_r, region_g, region_b, 1)
      else
        gfx.set(0.52, 0.54, 0.58, 1)
      end
      gfx.rect(row_rect.x + 8, row_rect.y + 3, 5, row_rect.h - 6, true)
	      if clicked and hovered then
	        local now = reaper.time_precise()
	        local row_number = group.region_order or idx
	        local prefix_for_edit = string.format("  %02d  ", row_number)
	        local same_inline = active_field == "inline_name" and edit_name_source == "preview" and edit_name_index == idx
	        local is_double = (now - last_preview_click_time) < 0.35
        if same_inline then
          if is_double then
            CLIP.clear_sel()
            edit_name_select_all = true
            edit_name_cursor = #edit_name_text + 1
          else
            CLIP.clear_sel()
            edit_name_select_all = false
            local lx = preview_box.x + 10 + gfx.measurestr(prefix_for_edit)
            edit_name_cursor = CLIP.cursor_from_x_scrolled(edit_name_text, gfx.mouse_x, lx)
            CLIP.drag_active, CLIP.drag_anchor, CLIP.drag_left_x = true, edit_name_cursor, lx
          end
	          selected_preview = idx
	          selected_marker_index = nil
	          last_preview_click_time = now
        else
        if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
	        selected_preview = idx
	        selected_marker_index = nil
	        select_preview_row(idx, groups)
        active_field = nil
	        if (gfx.mouse_cap & 16) == 16 then
	          CLIP.select_items_for_rows({ group })
	        else
	          if play_row then
	            start_region_play(group)
	          end
          if is_double then
            start_preview_inline_name_input(groups, idx, true)
          end
	        end
        last_preview_click_time = now
        end
      end
      if right_clicked and hovered then
        gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
        local sel_targets = {}
        for i, g in ipairs(groups) do
          if selected_rows[i] and is_region_row(g) then sel_targets[#sel_targets + 1] = g end
        end
        local enc_m = CLIP.enclosing_marker_for_row(groups, idx)
        local m_items, m_acts = {}, {}
        m_items[#m_items + 1] = ZP_UI.T("Seleziona gli item di questa riga")
        m_acts[#m_acts + 1] = function() CLIP.select_items_for_rows({ group }) end
        if #sel_targets > 1 then
          m_items[#m_items + 1] = ZP_UI.T("Seleziona gli item delle righe selezionate")
          m_acts[#m_acts + 1] = function() CLIP.select_items_for_rows(sel_targets) end
        end
        if enc_m then
          m_items[#m_items + 1] = ZP_UI.T("Seleziona tutti gli item del marker")
          m_acts[#m_acts + 1] = function() CLIP.select_items_in_marker_section(enc_m, groups, false) end
        end
        m_items[#m_items + 1] = ZP_UI.T("Seleziona tutti gli item di tutti i marker")
        m_acts[#m_acts + 1] = function() CLIP.select_items_all_markers(groups) end
        local pick = gfx.showmenu(table.concat(m_items, "|"))
        if pick and pick > 0 and m_acts[pick] then m_acts[pick]() end
      end
      local label = group.edited_name or group.name or ZP_UI.T("(senza nome)")
      if label == "" then label = ZP_UI.T("(senza nome)") end
      if group.existing_region and not region_is_renderable(group) then
        if group.region_visible == false then
          label = label .. ZP_UI.T("  [nascosta · esclusa dal render]")
        else
          label = string.format(ZP_UI.T("%s  [Lane %d · esclusa dal render]"), label, group.region_lane or 2)
        end
      end
      if edit_name_source == "preview" and edit_name_index == idx then
        gfx.set(0.13, 0.17, 0.24, 1)
        gfx.rect(row_rect.x + 4, row_rect.y + 1, row_rect.w - 8, row_rect.h - 2, true)
        gfx.set(1.0, 0.78, 0.18, 1)
        gfx.rect(row_rect.x + 4, row_rect.y + 1, row_rect.w - 8, row_rect.h - 2, false)
	        local row_number = group.region_order or idx
	        local prefix = string.format("  %02d  ", row_number)
	        gfx.set(0.58, 0.58, 0.66, 1)
	        gfx.x = preview_box.x + 10
        gfx.y = y
        gfx.drawstr(prefix)
        local prefix_w = gfx.measurestr(prefix)
        local tr, tg, tb = 0.88, 0.88, 0.91
        if group.existing_region and region_is_renderable(group) then tr, tg, tb = 0.38, 0.86, 1.0
        elseif group.existing_region then tr, tg, tb = 0.52, 0.54, 0.58 end
        CLIP.draw_inline_text(preview_box.x + 10 + prefix_w, y, preview_box.w - prefix_w - 24, edit_name_text, edit_name_cursor, edit_name_select_all, tr, tg, tb, ZP_UI.T("(nome regione)"))
	      else
	        local row_number = group.region_order or idx
	        local text = string.format("  %02d  %s", row_number, label)
	        if group.existing_region and region_is_renderable(group) then
	          gfx.set(0.38, 0.86, 1.0, 1)
	        elseif group.existing_region then
	          gfx.set(0.52, 0.54, 0.58, 1)
	        else
	          gfx.set(0.88, 0.88, 0.91, 1)
	        end
	        gfx.x = preview_box.x + 10
	        gfx.y = y
	        gfx.drawstr(fit_text(text, preview_box.w - 20))
	      end
	      ::continue_preview_row::
	    end
    if #groups == 0 then
      gfx.set(0.50, 0.50, 0.56, 1)
      gfx.x = preview_box.x + 10
      gfx.y = preview_box.y + 10
      gfx.drawstr(ZP_UI.T("Seleziona item, tracce con item, o una time selection con regioni."))
    end
    draw_v_scroll(preview_box, #groups, preview_rows, preview_scroll)

    gfx.set(0.80, 0.78, 0.68, 1)
    gfx.x = names_box.x
    gfx.y = names_box.y - 24
    gfx.drawstr(ZP_UI.T("Nomi incollabili/editabili"))
    gfx.set(0.10, 0.10, 0.13, 1)
    gfx.rect(names_box.x, names_box.y, names_box.w, names_box.h, true)
    gfx.set(0.34, 0.36, 0.42, 1)
    gfx.rect(names_box.x, names_box.y, names_box.w, names_box.h, false)
    if point_in_rect(gfx.mouse_x, gfx.mouse_y, names_box.x, names_box.y, names_box.w, names_box.h) and wheel ~= 0 then
      local names_min_row = names_anchor_row or first_non_empty_name_row(names)
      local names_min_scroll = (names_min_row and names_min_row > 1) and (names_min_row - 1) or 0
      local names_max_scroll = math.max(names_min_scroll, math.max(0, #names - names_rows))
      names_scroll = math.max(names_min_scroll, math.min(names_max_scroll, names_scroll - (wheel > 0 and 1 or -1)))
    end
    if clicked and point_in_rect(gfx.mouse_x, gfx.mouse_y, names_box.x, names_box.y, names_box.w, names_box.h) then
      local now = reaper.time_precise()
      local row = names_scroll + math.floor((gfx.mouse_y - names_box.y - 10) / names_row_h) + 1
      if row > #names then
        -- zona vuota: si parte dalla regione selezionata nell'anteprima (se e' oltre i nomi gia' scritti)
        local wanted = selection_start_row(groups) or 1
        row = math.max(#names + 1, wanted, 1)
        if #names == 0 then
          names_anchor_row = row > 1 and row or nil
          names_scroll = row - 1
        end
      end
      local same_inline = active_field == "inline_name" and edit_name_source == "names" and edit_name_index == row
      local is_double = (now - last_names_click_time) < 0.35
      if same_inline then
        if is_double then
          CLIP.clear_sel()
          edit_name_select_all = true
          edit_name_cursor = #edit_name_text + 1
        else
          local prefix = string.format("%02d  ", row)
          CLIP.clear_sel()
          edit_name_select_all = false
          local lx = names_box.x + 10 + gfx.measurestr(prefix)
          edit_name_cursor = CLIP.cursor_from_x_scrolled(edit_name_text, gfx.mouse_x, lx)
          CLIP.drag_active, CLIP.drag_anchor, CLIP.drag_left_x = true, edit_name_cursor, lx
        end
      else
        if edit_name_index and active_field == "inline_name" then commit_name_edit(groups) end
        local current_name = names[row] or ""
        edit_name_index = row
        edit_name_text = current_name
        edit_name_source = "names"
        edit_name_cursor = #edit_name_text + 1
        edit_name_select_all = is_double
        CLIP.clear_sel()
        CLIP.scroll_px = 0
        CLIP.edit_initial = edit_name_text
        active_field = "inline_name"
      end
      last_names_click_time = now
    end

    gfx.set(0.88, 0.88, 0.91, 1)
    local line_y = names_box.y + 10
    local visible_name_count = math.max(#names, edit_name_source == "names" and (edit_name_index or 0) or 0)
    for row = 1, math.min(names_rows, math.max(visible_name_count, 1)) do
      local i = names_scroll + row
      if edit_name_source == "names" and edit_name_index == i then
        local row_rect = { x = names_box.x + 6, y = line_y - 3, w = names_box.w - 12, h = names_row_h - 1 }
        gfx.set(0.13, 0.17, 0.24, 1)
        gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, true)
        gfx.set(1.0, 0.78, 0.18, 1)
        gfx.rect(row_rect.x, row_rect.y, row_rect.w, row_rect.h, false)
        local prefix = string.format("%02d  ", i)
        local prefix_w = gfx.measurestr(prefix)
        gfx.set(0.88, 0.88, 0.91, 1)
        gfx.x = names_box.x + 10
        gfx.y = line_y
        gfx.drawstr(prefix)
        CLIP.draw_inline_text(names_box.x + 10 + prefix_w, line_y, names_box.w - prefix_w - 22, edit_name_text, edit_name_cursor, edit_name_select_all, 0.94, 0.95, 0.98, "")
      else
        if names[i] then
          gfx.x = names_box.x + 10
          gfx.y = line_y
          gfx.drawstr(fit_text(string.format("%02d  %s", i, names[i]), names_box.w - 20))
        end
      end
      line_y = line_y + names_row_h
    end
    if #names == 0 and not (edit_name_source == "names" and edit_name_index) then
      gfx.set(0.50, 0.50, 0.56, 1)
      gfx.x = names_box.x + 10
      gfx.y = names_box.y + 10
      gfx.drawstr(ZP_UI.T("Scrivi qui; seleziona una riga o una regione per incollare da li'."))
    elseif names_anchor_row and names_anchor_row > 1 then
      gfx.set(0.58, 0.58, 0.64, 1)
      gfx.x = names_box.x + 10
      gfx.y = names_box.y + names_box.h - 24
      gfx.drawstr(string.format(ZP_UI.T("Vista dal %02d: righe precedenti non interessate."), names_anchor_row))
    elseif first_named_row and first_named_row > 1 and names_scroll >= first_named_row - 1 then
      gfx.set(0.58, 0.58, 0.64, 1)
      gfx.x = names_box.x + 10
      gfx.y = names_box.y + names_box.h - 24
      gfx.drawstr(string.format(ZP_UI.T("Righe 1-%d vuote: non rinominano nulla."), first_named_row - 1))
    elseif #names > names_rows then
      gfx.set(0.58, 0.58, 0.64, 1)
      gfx.x = names_box.x + 10
      gfx.y = names_box.y + names_box.h - 24
      gfx.drawstr(string.format(ZP_UI.T("... altri %d nomi"), #names - names_rows))
    end
    draw_v_scroll(names_box, #names, names_rows, names_scroll)
    if not hovered_button_help and point_in_rect(gfx.mouse_x, gfx.mouse_y, names_box.x, names_box.y, names_box.w, names_box.h) then
      hovered_button_help = ZP_UI.T("Doppio clic o trascina per selezionare · Cmd/Ctrl+C/X/V/Z · Option/Alt+←/→ parola · Option/Alt+↑/↓ sposta riga.")
    end

    if show_mixdown_settings then
      hovered_button_help = nil
      draw_mixdown_settings_overlay(overlay_clicked)
    end

    local help_y = gfx.h - 34
    gfx.set(0.09, 0.10, 0.14, 0.98)
    gfx.rect(22, help_y, FIXED_WINDOW_W - 44, 26, true)
    gfx.set(0.34, 0.36, 0.42, 1)
    gfx.rect(22, help_y, FIXED_WINDOW_W - 44, 26, false)
    gfx.set(0.95, 0.72, 0.27, 1)
    gfx.x = 32
    gfx.y = help_y + 6
    gfx.drawstr(ZP_UI.T("PULSANTE"))
    gfx.set(0.84, 0.86, 0.90, 1)
    gfx.x = 112
    gfx.y = help_y + 6
    gfx.drawstr(fit_text(hovered_button_help or ZP_UI.T("Passa il puntatore su un pulsante per leggerne la funzione."), FIXED_WINDOW_W - 156))

    gfx.update()
    reaper.defer(loop)
  end

  reaper.defer(loop)
  return true
end

local function osara_region_rows(groups)
  local rows = {}
  for _, group in ipairs(groups or {}) do
    if is_region_row(group) then rows[#rows + 1] = group end
  end
  return rows
end

local function osara_marker_rows(groups)
  local rows = {}
  for _, group in ipairs(groups or {}) do
    if group and group.marker_only and group.marker_pos then rows[#rows + 1] = group end
  end
  return rows
end

local function osara_groups_for_marker_row(groups, marker_row)
  if not (groups and marker_row) then return {} end
  local out = {}
  local in_section = false
  for _, group in ipairs(groups) do
    if group.marker_only then
      if in_section then break end
      if group == marker_row or (group.marker_idx and marker_row.marker_idx and group.marker_idx == marker_row.marker_idx) then
        in_section = true
      end
    elseif in_section and is_region_row(group) then
      out[#out + 1] = group
    end
  end
  return out
end

local function osara_section_summary(marker_rows)
  local lines = { ZP_UI.T("Sezioni disponibili:") }
  for i, marker in ipairs(marker_rows or {}) do
    local label = marker.marker_label or marker.marker_name or marker.name or (ZP_UI.T("Sezione ") .. i)
    lines[#lines + 1] = string.format("%d: %s", i, label)
  end
  if #lines == 1 then lines[#lines + 1] = ZP_UI.T("Nessun marker/sezione trovato.") end
  return table.concat(lines, "\n")
end

local function run_osara_mode()
  local state = get_state()
  local ok, values = reaper.GetUserInputs(
    ZP_UI.T("Gestore Progetto OSARA"),
    9,
    ZP_UI.T("Azione 1=seleziona 2=crea 3=nomi+crea,Sezione 0=tutte,Modo 1=item 2=tracce 3=folder 4=tutte,Gap nuovo file s,Padding inizio s,Padding fine s,Cancella vecchie 0/1,Includi video 0/1,Salta item muti 0/1"),
    string.format("1,0,%s,%s,%s,%s,%s,%s,%s",
      state.collect_mode == "items" and "1" or state.collect_mode == "folder" and "3" or state.collect_mode == "all" and "4" or "2",
      state.gap, state.pad_in, state.pad_out, state.delete_old and "1" or "0",
      state.include_video and "1" or "0", state.skip_muted and "1" or "0")
  )
  if not ok then return end

  local action, section, mode, gap, pad_in, pad_out, delete_old, include_video, skip_muted =
    values:match("^([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),(.*)$")
  action = math.floor(tonumber_locale(action, 1))
  section = math.floor(tonumber_locale(section, 0))
  mode = math.floor(tonumber_locale(mode, 2))
  if mode == 1 then
    state.collect_mode = "items"
  elseif mode == 3 then
    state.collect_mode = "folder"
  elseif mode == 4 then
    state.collect_mode = "all"
  else
    state.collect_mode = "tracks"
  end
  state.gap = math.max(0, tonumber_locale(gap, state.gap))
  state.pad_in = math.max(0, tonumber_locale(pad_in, state.pad_in))
  state.pad_out = math.max(0, tonumber_locale(pad_out, state.pad_out))
  state.delete_old = tonumber_locale(delete_old, 0) ~= 0
  state.include_video = tonumber_locale(include_video, 1) ~= 0
  state.skip_muted = tonumber_locale(skip_muted, 0) ~= 0
  save_state(state)

  local items, source_label = collect_items(state)
  local groups = build_preview_groups(items, state.gap, state.pad_in, state.pad_out)
  local markers = osara_marker_rows(groups)
  local target_groups

  if #markers > 0 then speak(osara_section_summary(markers)) end

  if section > 0 then
    local marker = markers[section]
    if not marker then
      speak(string.format(ZP_UI.T("Sezione %d non trovata. Usa 0 per tutte oppure un numero tra 1 e %d."), section, #markers))
      return
    end
    target_groups = osara_groups_for_marker_row(groups, marker)
    if #target_groups == 0 then
      speak(ZP_UI.T("La sezione scelta non contiene regioni o gruppi da creare."))
      return
    end
    speak(string.format(ZP_UI.T("Sezione scelta: %s. Righe operative: %d."), marker.marker_label or marker.marker_name or marker.name or section, #target_groups))
  else
    target_groups = osara_region_rows(groups)
    if #target_groups == 0 then
      speak(ZP_UI.T("Nessuna regione o gruppo trovato."))
      return
    end
    speak(string.format(ZP_UI.T("Tutto il materiale: %d righe operative da %s."), #target_groups, source_label or ZP_UI.T("progetto")))
  end

  local excluded_region_count = 0
  for _, group in ipairs(target_groups or {}) do
    if not region_is_renderable(group) then excluded_region_count = excluded_region_count + 1 end
  end
  if excluded_region_count > 0 then
		speak(string.format(ZP_UI.T("Attenzione: %d regioni grigie, nascoste o in Lane 3 e successive; restano in anteprima ma non entrano in Render o Queue."), excluded_region_count))
  end

  if action == 1 then
    local kind, count, err = select_project_material_for_groups(target_groups, state)
    if kind == "regions" then
      speak(string.format(ZP_UI.T("Selezionate %d regioni export nel progetto."), count))
    elseif kind == "region_selection_failed" then
      speak(err)
    elseif kind == "items" then
      speak(string.format(ZP_UI.T("Selezionati %d item sorgente per creare le regioni."), count))
    else
      speak(ZP_UI.T("Impostata la time selection della sezione. Non ho trovato regioni o item selezionabili."))
    end
    return
  end

  if action == 3 then
    local pasted = set_clipboard_or_prompt()
    if pasted then state.names_text = pasted end
    save_state(state)
  end

  local names = {}
  if action == 3 then names = parse_names_preserve_rows(state.names_text) end
  if create_regions(target_groups, names, state) then
    local created_regions = matching_export_regions(target_groups)
    if #created_regions > 0 then
      local ok, err, count = region_selection.set(created_regions, true)
      set_time_selection_for_regions_or_groups(created_regions)
      if ok then
        speak(string.format(ZP_UI.T("Regioni create o aggiornate. Selezionate %d regioni nel progetto."), count))
      else
        speak(ZP_UI.T("Regioni create o aggiornate. ") .. err)
      end
    else
      speak(ZP_UI.T("Regioni create o aggiornate. Non sono riuscito a selezionarle nel Region Manager."))
    end
  end
end

local function main()
  if type(reaper.osara_outputMessage) == "function" then
    run_osara_mode()
    return
  end
  if not open_window() then run_osara_mode() end
end

main()
