-- @noindex
-- ZP Suite by Paolo Balestri

-- ZP Studio Suite for REAPER
-- 45 ZP XML Sidecar: generatore di schede XML di consegna audio/podcast/broadcast.
-- Completamente generico (nessun dato personale o di clienti nel pacchetto):
-- legge automaticamente durata, sample rate, nome file/render e regioni dal progetto REAPER,
-- salva i valori nel progetto (ProjExtState) e permette di gestire profili locali privati
-- in REAPER/ZP_XML_Profiles/ (fuori dal repository e da ReaPack).

local M = {}

local sep = package.config:sub(1, 1)
local here = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\][^/\\]+$") or ".")

local BASE_W, BASE_H = 860, 680
local EXT_SECTION = "ZP_XML_SIDECAR"

local function trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.xml_escape(s)
  s = tostring(s or "")
  -- XML 1.0 non ammette i caratteri di controllo (tranne tab, a capo e ritorno carrello).
  s = s:gsub("[%z\1-\8\11\12\14-\31\127]", "")
  s = s:gsub("&", "&amp;")
       :gsub("<", "&lt;")
       :gsub(">", "&gt;")
       :gsub('"', "&quot;")
       :gsub("'", "&apos;")
  return s
end

-- Sanitizza un nome di tag XML valido (lettere, cifre, _, -, . ; non puo' iniziare con cifra o "xml")
function M.sanitize_tag(name, fallback)
  local s = trim(name):gsub("%s+", "_"):gsub("[^%w_%-%.]", "")
  if s == "" or s:match("^[0-9%-%.]") or s:lower():match("^xml") then
    return fallback or "consegna_audio"
  end
  return s
end

function M.safe_filename(name, fallback)
  local s = trim(name):gsub('[\\/:%*%?"<>|]', "_"):gsub("%s+", " ")
  s = s:gsub("^%.+", ""):gsub("%.+$", "")
  if s == "" then return fallback or "consegna" end
  return s
end

function M.format_hms(sec)
  sec = math.max(0, tonumber(sec) or 0)
  local total = math.floor(sec + 0.5)
  local h = math.floor(total / 3600)
  local m = math.floor((total % 3600) / 60)
  local s = total % 60
  return string.format("%02d:%02d:%02d", h, m, s)
end

-- Campi gestiti (ordine di tabulazione in UI)
M.FIELDS = {
  { key = "root_tag",          label = "Tag radice XML",           group = "struttura", placeholder = "consegna_audio", profile = true },
  { key = "ente",              label = "Ente / Committente",       group = "id",        placeholder = "Nome committente o emittente", profile = true },
  { key = "direzione",         label = "Direzione / Reparto",      group = "id",        placeholder = "Reparto, redazione o agenzia", profile = true },
  { key = "concedente",        label = "Produttore / Concedente",  group = "id",        placeholder = "Studio, casa di produzione o fornitore", profile = true },
  { key = "uorg",              label = "Codice / UORG",            group = "id",        placeholder = "Codice commessa / UORG (opzionale)", profile = true },
  { key = "matricola",         label = "Matricola / ID",           group = "id",        placeholder = "Matricola o ID consegna (opzionale)", profile = true },
  { key = "serie",             label = "Serie / Progetto",         group = "opera",     placeholder = "Titolo serie, campagna o produzione", profile = true },
  { key = "episodio",          label = "Episodio / Titolo",        group = "opera",     placeholder = "Nome episodio o file (auto dal progetto)", profile = false },
  { key = "file_audio",        label = "File audio",               group = "opera",     placeholder = "episodio.wav (auto dal render)", profile = false },
  { key = "specifica_tecnica", label = "Specifica tecnica",        group = "opera",     placeholder = "es. WAV PCM 2ch 24bit 48kHz", profile = true },
  { key = "autori",            label = "Autori",                   group = "crediti",   placeholder = "Autore/i del testo", profile = true },
  { key = "regia_audio",       label = "Regia / Audio",            group = "crediti",   placeholder = "Regia, fonico, sound design", profile = true },
  { key = "cast",              label = "Cast / Voci",              group = "crediti",   placeholder = "Interpreti / voci", profile = true },
  { key = "note_ai",           label = "Dichiarazione AI / Note",  group = "ai",        placeholder = "Nota di trasparenza AI o note tecniche di consegna", profile = true },
}

-- Serializzazione INI semplice per profili locali (escape \n e \r)
function M.encode_profile(data)
  local lines = { "# ZP XML Sidecar Profile" }
  for _, f in ipairs(M.FIELDS) do
    if f.profile then
      local v = tostring((data and data[f.key]) or ""):gsub("\r", " "):gsub("\n", " ")
      lines[#lines + 1] = f.key .. "=" .. v
    end
  end
  return table.concat(lines, "\n") .. "\n"
end

function M.decode_profile(raw)
  local out = {}
  for line in (tostring(raw or "") .. "\n"):gmatch("(.-)\n") do
    local ln = line:gsub("\r$", "")
    if ln ~= "" and not ln:match("^%s*[#;]") then
      local k, v = ln:match("^([%w_]+)=(.*)$")
      if k then out[k] = v end
    end
  end
  return out
end

-- Costruisce il documento XML ben formato.
-- Se omit_empty ~= false, i tag con valore vuoto e le sezioni completamente vuote vengono omessi.
function M.build_xml(fields, tech, opts)
  fields = fields or {}
  tech = tech or {}
  opts = opts or {}
  local omit_empty = opts.omit_empty ~= false
  local root = M.sanitize_tag(fields.root_tag, "consegna_audio")
  local esc = M.xml_escape

  local function add_section(lines, sec_tag, pairs_list)
    local body = {}
    for _, p in ipairs(pairs_list) do
      local tag, val = p[1], trim(p[2])
      if val ~= "" or not omit_empty then
        body[#body + 1] = "    <" .. tag .. ">" .. esc(val) .. "</" .. tag .. ">"
      end
    end
    if #body > 0 then
      lines[#lines + 1] = "  <" .. sec_tag .. ">"
      for _, b in ipairs(body) do lines[#lines + 1] = b end
      lines[#lines + 1] = "  </" .. sec_tag .. ">"
    end
  end

  local dur_sec = tonumber(tech.durata_sec) or 0
  local sr_hz = tonumber(tech.sample_rate) or 0
  local exported_at = tech.exported_at or os.date("!%Y-%m-%dT%H:%M:%SZ")

  local lines = {
    '<?xml version="1.0" encoding="UTF-8"?>',
    "<" .. root .. ">",
  }

  add_section(lines, "identificativi", {
    { "ente",       fields.ente },
    { "direzione",  fields.direzione },
    { "concedente", fields.concedente },
    { "uorg",       fields.uorg },
    { "matricola",  fields.matricola },
  })

  add_section(lines, "opera", {
    { "serie",             fields.serie },
    { "episodio",          fields.episodio },
    { "durata_secondi",    string.format("%.2f", dur_sec) },
    { "durata_timecode",   M.format_hms(dur_sec) },
    { "sample_rate_hz",    sr_hz > 0 and tostring(math.floor(sr_hz + 0.5)) or "" },
    { "file_audio",        fields.file_audio },
    { "specifica_tecnica", fields.specifica_tecnica },
    { "data_esportazione", exported_at },
  })

  add_section(lines, "crediti", {
    { "autori",      fields.autori },
    { "regia_audio", fields.regia_audio },
    { "cast",        fields.cast },
  })

  add_section(lines, "trasparenza_ai", {
    { "dichiarazione", fields.note_ai },
  })

  lines[#lines + 1] = "</" .. root .. ">"
  return table.concat(lines, "\n") .. "\n"
end

-- Calcola l'elenco dei file XML da generare (1 per il progetto oppure 1 per ciascuna regione)
function M.plan_exports(fields, tech, regions, mode_regions, out_dir, opts)
  local plan = {}
  local ext = (trim(fields.file_audio):match("(%.[^%.\\/]+)$") or ".wav")
  local dir = trim(out_dir or "")
  if #dir > 1 then dir = dir:gsub("[/\\]+$", "") end

  if mode_regions and regions and #regions > 0 then
    local used = {}
    for i, r in ipairs(regions) do
      local rname = trim(r.name)
      if rname == "" then rname = string.format("regione_%02d", i) end
      local stem = M.safe_filename(rname, string.format("regione_%02d", i))
      local final_stem = stem
      local n = 2
      while used[final_stem:lower()] do
        final_stem = stem .. "_" .. tostring(n)
        n = n + 1
      end
      used[final_stem:lower()] = true

      local rf = {}
      for k, v in pairs(fields) do rf[k] = v end
      rf.episodio = rname
      rf.file_audio = final_stem .. ext

      local rt = {}
      for k, v in pairs(tech or {}) do rt[k] = v end
      rt.durata_sec = math.max(0, (tonumber(r.end_pos) or 0) - (tonumber(r.start_pos) or 0))

      plan[#plan + 1] = {
        stem = final_stem,
        filename = final_stem .. ".xml",
        path = (dir ~= "" and (dir .. sep .. final_stem .. ".xml")) or (final_stem .. ".xml"),
        xml = M.build_xml(rf, rt, opts),
      }
    end
  else
    local ep = trim(fields.episodio)
    local stem = M.safe_filename(ep ~= "" and ep or (tech and tech.default_stem) or "consegna", "consegna")
    local fcopy = {}
    for k, v in pairs(fields) do fcopy[k] = v end
    if trim(fcopy.episodio) == "" then fcopy.episodio = stem end
    if trim(fcopy.file_audio) == "" then fcopy.file_audio = stem .. ext end
    plan[1] = {
      stem = stem,
      filename = stem .. ".xml",
      path = (dir ~= "" and (dir .. sep .. stem .. ".xml")) or (stem .. ".xml"),
      xml = M.build_xml(fcopy, tech, opts),
    }
  end
  return plan
end

-- Formato di render dal RENDER_FORMAT (base64): 4 byte di sigla al contrario, poi la configurazione.
local FORMAT_NAMES = { wave = "WAV PCM", flac = "FLAC", ["mp3l"] = "MP3", oggv = "OGG Vorbis", ogg = "OGG", aiff = "AIFF", opus = "Opus", wvpk = "WavPack", ddp = "DDP" }

function M.base64_decode(s)
  local alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local val = {}
  for i = 1, #alpha do val[alpha:sub(i, i)] = i - 1 end
  local out, acc, nbits = {}, 0, 0
  for ch in tostring(s or ""):gmatch(".") do
    local v = val[ch]
    if v then
      acc = (acc << 6) | v
      nbits = nbits + 6
      if nbits >= 8 then
        nbits = nbits - 8
        out[#out + 1] = string.char((acc >> nbits) & 0xFF)
        acc = acc & ((1 << nbits) - 1)
      end
    end
  end
  return table.concat(out)
end

-- Restituisce nome del formato e (solo WAV) bit di quantizzazione.
function M.render_format_info(b64)
  local raw = M.base64_decode(b64)
  if #raw < 4 then return nil, nil end
  local tag = raw:sub(1, 4):reverse():gsub("%s+$", "")
  local name = FORMAT_NAMES[tag] or tag:upper()
  local bits = nil
  if tag == "wave" and #raw >= 5 then
    local bd = raw:byte(5)
    if bd == 8 or bd == 16 or bd == 24 or bd == 32 or bd == 64 then bits = bd end
  end
  return name, bits
end

function M.default_spec(fmt_name, channels, bits, sr)
  local parts = { fmt_name or "WAV PCM" }
  if channels and channels > 0 then parts[#parts + 1] = string.format("%dch", channels) end
  if bits then parts[#parts + 1] = string.format("%dbit", bits) end
  return table.concat(parts, " ") .. string.format(" · %d Hz", math.floor((sr or 0) + 0.5))
end

-- gfx.getchar restituisce i tasti speciali come piu' lettere ASCII impacchettate
-- (freccia su = 'up' = 30064, F1 = 'f1', F10 = 'f10', Ins = 'ins'...): non sono caratteri.
-- I caratteri Unicode possono arrivare anche come 'u'<<24 + codice.
function M.char_from_code(code)
  if code >= 0x75000000 and code < 0x76000000 then code = code - 0x75000000
  elseif code >= 256 then
    local n, all_ascii = code, true
    while n > 0 do
      local b = n % 256
      if b < 0x30 or b > 0x7A then all_ascii = false; break end
      n = (n - b) // 256
    end
    if all_ascii then return nil end
  end
  if code < 32 or code > 0x10FFFF or code == 127 then return nil end
  if code < 128 then return string.char(code) end
  local ok, s = pcall(utf8.char, code)
  return ok and s or nil
end

-- Se caricato in ambiente di test senza REAPER, restituisce solo le funzioni pure.
if not reaper then return M end

-- ============================================================================
-- INTERFACCIA REAPER (ZP_GfxScale + ZP_UI)
-- ============================================================================
local gfx = gfx
do
  local gs = here .. sep .. "ZP_GfxScale.lua"
  local f = io.open(gs, "rb")
  if f then
    f:close()
    ZP_GFX_SCALE_FN = function(w, h) return math.max(0.65, math.min(2.6, math.min(w / BASE_W, h / BASE_H))) end
    gfx = dofile(gs).wrap(gfx)
  end
end
local UI = dofile(here .. sep .. "ZP_UI.lua")
local T = UI.T or function(s) return s end

local function quote(path)
  return "'" .. tostring(path or ""):gsub("'", "'\\''") .. "'"
end

local function profiles_dir()
  local dir = reaper.GetResourcePath() .. sep .. "ZP_XML_Profiles"
  if reaper.RecursiveCreateDirectory then reaper.RecursiveCreateDirectory(dir, 0) end
  return dir
end

local function list_profiles()
  local dir = profiles_dir()
  local out = {}
  local i = 0
  while reaper.EnumerateFiles do
    local fn = reaper.EnumerateFiles(dir, i)
    if not fn then break end
    local stem = fn:match("^(.*)%.ini$")
    if stem and stem ~= "" then out[#out + 1] = stem end
    i = i + 1
  end
  table.sort(out, function(a, b) return a:lower() < b:lower() end)
  return out
end

local function read_profile(name)
  local p = profiles_dir() .. sep .. M.safe_filename(name) .. ".ini"
  local f = io.open(p, "rb")
  if not f then return nil end
  local raw = f:read("*a")
  f:close()
  return M.decode_profile(raw)
end

local function write_profile(name, data)
  local safe = M.safe_filename(name)
  local p = profiles_dir() .. sep .. safe .. ".ini"
  local f, err = io.open(p, "wb")
  if not f then return false, err end
  f:write(M.encode_profile(data))
  f:close()
  return true, safe
end

local function delete_profile(name)
  local p = profiles_dir() .. sep .. M.safe_filename(name) .. ".ini"
  return os.remove(p)
end

local function read_project_context()
  local proj, proj_path = reaper.EnumProjects(-1, "")
  proj = proj or 0
  proj_path = trim(proj_path or "")
  local base_dir = (proj_path ~= "" and proj_path:match("^(.*)[/\\]")) or reaper.GetProjectPath("") or ""
  local base_name = (proj_path ~= "" and proj_path:match("([^/\\]+)%.[^%.\\/]+$")) or "episodio"

  local _, render_targets = reaper.GetSetProjectInfo_String(proj, "RENDER_TARGETS", "", false)
  local target_audio = ""
  if render_targets and render_targets ~= "" then
    target_audio = trim(render_targets:match("^[^;]+") or "")
  end

  local out_dir = base_dir
  local out_stem = base_name
  local file_audio = base_name .. ".wav"
  if target_audio ~= "" then
    local d = target_audio:match("^(.*)[/\\]")
    local f = target_audio:match("([^/\\]+)$")
    local st = f and f:match("^(.*)%.[^%.]+$")
    if d and d ~= "" then out_dir = d end
    if st and st ~= "" then out_stem = st end
    if f and f ~= "" then file_audio = f end
  end

  -- Durata: quella che il render produrrebbe (limiti del render), non solo la lunghezza del progetto.
  local length_sec = reaper.GetProjectLength(proj) or 0
  local length_src = "progetto"
  local bounds = math.floor((reaper.GetSetProjectInfo(proj, "RENDER_BOUNDSFLAG", 0, false) or 1) + 0.5)
  if bounds == 0 then
    local rs = reaper.GetSetProjectInfo(proj, "RENDER_STARTPOS", 0, false) or 0
    local re = reaper.GetSetProjectInfo(proj, "RENDER_ENDPOS", 0, false) or 0
    if re > rs then length_sec, length_src = re - rs, "limiti di render" end
  elseif bounds == 2 then
    local ts, te = reaper.GetSet_LoopTimeRange2(proj, false, false, 0, 0, false)
    if te and ts and te > ts then length_sec, length_src = te - ts, "selezione temporale" end
  end

  -- Frequenza: quella del render se impostata, altrimenti quella del progetto/dispositivo.
  local sr = reaper.GetSetProjectInfo(proj, "RENDER_SRATE", 0, false) or 0
  if sr <= 0 then
    local sr_use = reaper.GetSetProjectInfo(proj, "PROJECT_SRATE_USE", 0, false)
    if sr_use and sr_use > 0 then
      sr = reaper.GetSetProjectInfo(proj, "PROJECT_SRATE", 0, false) or 0
    end
  end
  if sr <= 0 then
    local ok_sr, dev_sr = reaper.GetAudioDeviceInfo("SRATE")
    if ok_sr then sr = tonumber(dev_sr) or 0 end
  end
  if sr <= 0 then sr = 48000 end

  local regions = {}
  local _, num_m, num_r = reaper.CountProjectMarkers(proj)
  for i = 0, (num_m or 0) + (num_r or 0) - 1 do
    local ok, isrgn, pos, rgnend, name, idx = reaper.EnumProjectMarkers3(proj, i)
    if ok and isrgn then
      regions[#regions + 1] = { name = name or "", start_pos = pos or 0, end_pos = rgnend or pos or 0, idx = idx or i }
    end
  end
  table.sort(regions, function(a, b) return a.start_pos < b.start_pos end)

  local _, fmt_b64 = reaper.GetSetProjectInfo_String(proj, "RENDER_FORMAT", "", false)
  local fmt_name, fmt_bits = M.render_format_info(fmt_b64)
  local channels = math.floor((reaper.GetSetProjectInfo(proj, "RENDER_CHANNELS", 0, false) or 2) + 0.5)

  return {
    proj = proj,
    out_dir = out_dir,
    default_stem = out_stem,
    default_file = file_audio,
    durata_sec = length_sec,
    durata_src = length_src,
    sample_rate = sr,
    default_spec = M.default_spec(fmt_name, channels, fmt_bits, sr),
    regions = regions,
  }
end

local function browse_folder(start_dir)
  if reaper.JS_Dialog_BrowseForFolder then
    local ok, folder = reaper.JS_Dialog_BrowseForFolder("Scegli cartella di destinazione XML", start_dir or "")
    if ok and folder and trim(folder) ~= "" then return trim(folder) end
    return nil
  end
  local os_name = reaper.GetOS and reaper.GetOS() or ""
  if os_name:match("OSX") or os_name:match("macOS") then
    local loc = ""
    if start_dir and start_dir ~= "" then
      local esc = start_dir:gsub("\\", "\\\\"):gsub('"', '\\"')
      loc = ' default location (POSIX file "' .. esc .. '")'
    end
    local script = 'try\nreturn POSIX path of (choose folder with prompt "Cartella di destinazione XML"' .. loc .. ')\non error\nreturn ""\nend try'
    local p = io.popen("osascript -e " .. quote(script) .. " 2>/dev/null", "r")
    if p then
      local raw = trim(p:read("*a") or "")
      p:close()
      if raw ~= "" then return raw:gsub("/+$", "") end
    end
    return nil
  end
  local ok, path = reaper.GetUserFileNameForRead(start_dir or "", "Scegli un file nella cartella di destinazione", "")
  if ok and path and path ~= "" then
    return path:match("^(.*)[/\\][^/\\]+$")
  end
  return nil
end

local function reveal_folder(dir)
  if not dir or dir == "" then return end
  local os_name = reaper.GetOS and reaper.GetOS() or ""
  if os_name:match("Win") then
    -- Senza console e con i percorsi accentati: SWS se c'e', altrimenti ExecProcess di REAPER.
    if reaper.CF_ShellExecute then
      reaper.CF_ShellExecute(dir)
    elseif reaper.ExecProcess then
      reaper.ExecProcess('explorer.exe "' .. dir .. '"', -2)
    else
      os.execute('explorer "' .. dir .. '"')
    end
  elseif os_name:match("OSX") or os_name:match("macOS") then
    os.execute("open " .. quote(dir))
  else
    os.execute("xdg-open " .. quote(dir) .. " >/dev/null 2>&1 &")
  end
end

-- ---- Helpers UTF-8 e editing testo completo per tutte le caselle ----
local function utf8_prev(text, cur)
  text = tostring(text or "")
  cur = math.max(1, math.min(cur or (#text + 1), #text + 1))
  if cur <= 1 then return 1 end
  local p = cur - 1
  while p > 1 do
    local b = text:byte(p)
    if not b or b < 0x80 or b >= 0xC0 then break end
    p = p - 1
  end
  return p
end

local function utf8_next(text, cur)
  text = tostring(text or "")
  cur = math.max(1, math.min(cur or (#text + 1), #text + 1))
  if cur > #text then return #text + 1 end
  local p = cur + 1
  while p <= #text do
    local b = text:byte(p)
    if b < 0x80 or b >= 0xC0 then break end
    p = p + 1
  end
  return p
end

local function utf8_prev_word(text, cur)
  text = tostring(text or "")
  local p = math.max(1, math.min(cur or (#text + 1), #text + 1))
  while p > 1 do
    local pr = utf8_prev(text, p)
    if not text:sub(pr, p - 1):match("^[%s%p]+$") then break end
    p = pr
  end
  while p > 1 do
    local pr = utf8_prev(text, p)
    if text:sub(pr, p - 1):match("^[%s%p]+$") then break end
    p = pr
  end
  return p
end

local function utf8_next_word(text, cur)
  text = tostring(text or "")
  local p = math.max(1, math.min(cur or (#text + 1), #text + 1))
  while p <= #text do
    local nx = utf8_next(text, p)
    if text:sub(p, nx - 1):match("^[%s%p]+$") then break end
    p = nx
  end
  while p <= #text do
    local nx = utf8_next(text, p)
    if not text:sub(p, nx - 1):match("^[%s%p]+$") then break end
    p = nx
  end
  return p
end

local char_from_code = M.char_from_code

local function cursor_from_rel_x(value, rel_x)
  value = value or ""
  if value == "" or rel_x <= 0 then return 1 end
  local pos = 1
  local prev_w = 0
  while pos <= #value do
    local nxt = utf8_next(value, pos)
    local nw = gfx.measurestr(value:sub(1, nxt - 1))
    if rel_x < (prev_w + nw) * 0.5 then return pos end
    prev_w = nw
    pos = nxt
  end
  return #value + 1
end

-- ---- Stato applicativo ----
local ctx = read_project_context()
local state = {
  fields = {},
  out_dir = ctx.out_dir,
  mode_regions = false,
  omit_empty = true,
  profile_name = "",
  active_idx = nil,
  cursor = 1,
  sel_a = nil,
  sel_b = nil,
  sel_anchor = nil,
  dragging_idx = nil,
  drag_anchor = 1,
  last_click_t = 0,
  last_click_idx = nil,
  scrolls = {},
  clipboard = "",
  last_cap = 0,
  status = "Compila i campi o carica un profilo locale, poi premi Esporta XML.",
  status_tone = "muted",
  preview_open = false,
  preview_scroll = 0,
  preview_lines = {},
  last_export_dir = nil,
  exported_snapshot = nil,
}

-- Campi che seguono il progetto: se il valore e' uguale a quello automatico si salva vuoto,
-- cosi' in una copia "Salva come" per l'episodio successivo si aggiornano da soli.
local AUTO_FIELDS = { episodio = "default_stem", file_audio = "default_file", specifica_tecnica = "default_spec" }
local OPT_KEYS = { "out_dir", "profile_name", "mode_regions", "omit_empty" }

local function project_valid(p)
  if not p or p == 0 then return false end
  if reaper.ValidatePtr2 then return reaper.ValidatePtr2(0, p, "ReaProject*") end
  return true
end

-- Valori da scrivere nel progetto (chiave ExtState -> valore)
local function state_to_ext()
  local out = {}
  for _, f in ipairs(M.FIELDS) do
    local v = state.fields[f.key] or ""
    local auto = AUTO_FIELDS[f.key] and ctx[AUTO_FIELDS[f.key]]
    if auto and v == auto then v = "" end
    out["f_" .. f.key] = v
  end
  out.out_dir = (state.out_dir ~= ctx.out_dir) and (state.out_dir or "") or ""
  out.profile_name = state.profile_name or ""
  out.mode_regions = state.mode_regions and "1" or "0"
  out.omit_empty = state.omit_empty and "1" or "0"
  return out
end

local function ext_snapshot(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. t[k] end
  return table.concat(parts, "\0")
end

local function load_state_from_project()
  ctx = read_project_context()
  local proj = ctx.proj
  for _, f in ipairs(M.FIELDS) do
    local ok, v = reaper.GetProjExtState(proj, EXT_SECTION, "f_" .. f.key)
    state.fields[f.key] = (ok and ok > 0) and v or ""
  end
  if trim(state.fields.root_tag) == "" then state.fields.root_tag = "consegna_audio" end
  for key, ctx_key in pairs(AUTO_FIELDS) do
    if trim(state.fields[key]) == "" then state.fields[key] = ctx[ctx_key] end
  end

  local ok_d, d = reaper.GetProjExtState(proj, EXT_SECTION, "out_dir")
  state.out_dir = (ok_d and ok_d > 0 and trim(d) ~= "") and d or ctx.out_dir
  local ok_p, p = reaper.GetProjExtState(proj, EXT_SECTION, "profile_name")
  state.profile_name = (ok_p and ok_p > 0) and p or ""
  local ok_r, r = reaper.GetProjExtState(proj, EXT_SECTION, "mode_regions")
  state.mode_regions = (ok_r and ok_r > 0 and r == "1")
  local ok_o, o = reaper.GetProjExtState(proj, EXT_SECTION, "omit_empty")
  state.omit_empty = not (ok_o and ok_o > 0 and o == "0")

  -- I valori assenti equivalgono ai default mostrati: aprire e chiudere non scrive nel progetto.
  -- I valori gia' salvati restano nel confronto, inclusa la migrazione dei vecchi campi automatici.
  local stored = state_to_ext()
  for _, f in ipairs(M.FIELDS) do
    local ok, v = reaper.GetProjExtState(proj, EXT_SECTION, "f_" .. f.key)
    if ok and ok > 0 then stored["f_" .. f.key] = v end
  end
  for _, k in ipairs(OPT_KEYS) do
    local ok, v = reaper.GetProjExtState(proj, EXT_SECTION, k)
    if ok and ok > 0 then stored[k] = v end
  end
  state.proj = proj
  state.saved_snapshot = ext_snapshot(stored)
  state.exported_snapshot = nil
end

-- Scrive nel progetto da cui i campi sono stati letti, e solo se qualcosa e' cambiato
-- (altrimenti aprire e chiudere la finestra segnerebbe il progetto come modificato).
local function save_state_to_project()
  if not project_valid(state.proj) then return end
  local vals = state_to_ext()
  local snap = ext_snapshot(vals)
  if snap == state.saved_snapshot then return end
  for k, v in pairs(vals) do
    reaper.SetProjExtState(state.proj, EXT_SECTION, k, v)
  end
  state.saved_snapshot = snap
end

-- Rilegge il progetto; i campi automatici non modificati a mano seguono i nuovi valori.
local function refresh_ctx()
  local old = ctx
  ctx = read_project_context()
  for key, ctx_key in pairs(AUTO_FIELDS) do
    if state.fields[key] == old[ctx_key] then state.fields[key] = ctx[ctx_key] end
  end
end

load_state_from_project()

local function active_key()
  return state.active_idx and M.FIELDS[state.active_idx] and M.FIELDS[state.active_idx].key or nil
end

local function active_val()
  local k = active_key()
  return k and (state.fields[k] or "") or ""
end

local function set_active_val(v)
  local k = active_key()
  if k then state.fields[k] = v end
end

local function set_cursor(pos)
  local v = active_val()
  state.cursor = math.max(1, math.min(pos or 1, #v + 1))
  state.sel_a, state.sel_b, state.sel_anchor = nil, nil, nil
end

local function set_selection(a, b)
  local v = active_val()
  local mx = #v + 1
  a = math.max(1, math.min(a or 1, mx))
  b = math.max(1, math.min(b or a, mx))
  state.cursor = b
  if a == b then
    state.sel_a, state.sel_b, state.sel_anchor = nil, nil, nil
  else
    state.sel_a, state.sel_b, state.sel_anchor = math.min(a, b), math.max(a, b), a
  end
end

local function sel_range()
  if not state.sel_a or state.sel_a == state.sel_b then return nil, nil end
  return math.min(state.sel_a, state.sel_b), math.max(state.sel_a, state.sel_b)
end

local function delete_sel()
  local a, b = sel_range()
  if not a then return false end
  local v = active_val()
  set_active_val(v:sub(1, a - 1) .. v:sub(b))
  set_cursor(a)
  return true
end

local function insert_text(txt)
  txt = tostring(txt or ""):gsub("[\r\n]+", " ")
  if txt == "" then return end
  delete_sel()
  local v = active_val()
  local c = math.max(1, math.min(state.cursor or (#v + 1), #v + 1))
  set_active_val(v:sub(1, c - 1) .. txt .. v:sub(c))
  set_cursor(c + #txt)
end

local function focus_field(idx, select_all)
  if idx < 1 then idx = #M.FIELDS elseif idx > #M.FIELDS then idx = 1 end
  state.active_idx = idx
  local v = active_val()
  if select_all and #v > 0 then
    set_selection(1, #v + 1)
  else
    set_cursor(#v + 1)
  end
end

local function move_cursor(dest, extend)
  local v = active_val()
  dest = math.max(1, math.min(dest or 1, #v + 1))
  if extend then
    local anchor = state.sel_anchor
    if not anchor then
      local a, b = sel_range()
      anchor = a and (state.cursor == a and b or a) or state.cursor
    end
    set_selection(anchor, dest)
  else
    set_cursor(dest)
  end
end

local function handle_key(ch)
  if ch <= 0 then return end
  if state.preview_open then
    if ch == 27 or ch == 13 then state.preview_open = false end
    return
  end
  if ch == 27 then
    if state.active_idx then state.active_idx = nil; state.sel_a, state.sel_b = nil, nil
    else state.quit = true end
    return
  end
  if not state.active_idx then return end
  local mod_cmd = ((gfx.mouse_cap & 4) == 4) or ((gfx.mouse_cap & 32) == 32)
  local mod_shift = (gfx.mouse_cap & 8) == 8
  local mod_alt = (gfx.mouse_cap & 16) == 16

  if ch == 9 then
    focus_field(state.active_idx + (mod_shift and -1 or 1), true)
    return
  elseif ch == 13 or ch == 10 then
    focus_field(state.active_idx + 1, true)
    return
  elseif ch == 8 then
    if not delete_sel() then
      local v = active_val()
      if state.cursor > 1 then
        local pr = utf8_prev(v, state.cursor)
        set_active_val(v:sub(1, pr - 1) .. v:sub(state.cursor))
        set_cursor(pr)
      end
    end
  elseif ch == 6579564 or ch == 127 then
    if not delete_sel() then
      local v = active_val()
      if state.cursor <= #v then
        local nx = utf8_next(v, state.cursor)
        set_active_val(v:sub(1, state.cursor - 1) .. v:sub(nx))
        set_cursor(state.cursor)
      end
    end
  elseif ch == 1 or (mod_cmd and (ch == 65 or ch == 97)) then
    set_selection(1, #active_val() + 1)
  elseif ch == 3 or (mod_cmd and (ch == 67 or ch == 99)) then
    local a, b = sel_range()
    if a then
      local s = active_val():sub(a, b - 1)
      state.clipboard = s
      if reaper.CF_SetClipboard then pcall(reaper.CF_SetClipboard, s) end
    end
  elseif ch == 24 or (mod_cmd and (ch == 88 or ch == 120)) then
    local a, b = sel_range()
    if a then
      local s = active_val():sub(a, b - 1)
      state.clipboard = s
      if reaper.CF_SetClipboard then pcall(reaper.CF_SetClipboard, s) end
      delete_sel()
    end
  elseif ch == 22 or (mod_cmd and (ch == 86 or ch == 118)) then
    local clip = state.clipboard
    if reaper.CF_GetClipboard then
      local ok, cv = pcall(reaper.CF_GetClipboard, "")
      if ok and cv and cv ~= "" then clip = cv end
    end
    if clip and clip ~= "" then insert_text(clip) end
  elseif ch == 1818584692 then
    local a, _ = sel_range()
    if a and not mod_shift then set_cursor(a)
    else
      local v = active_val()
      local dest = mod_alt and utf8_prev_word(v, state.cursor) or utf8_prev(v, state.cursor)
      move_cursor(dest, mod_shift)
    end
  elseif ch == 1919379572 then
    local _, b = sel_range()
    if b and not mod_shift then set_cursor(b)
    else
      local v = active_val()
      local dest = mod_alt and utf8_next_word(v, state.cursor) or utf8_next(v, state.cursor)
      move_cursor(dest, mod_shift)
    end
  elseif ch == 1752132965 then
    move_cursor(1, mod_shift)
  elseif ch == 6647396 then
    move_cursor(#active_val() + 1, mod_shift)
  elseif ch >= 32 then
    local s = char_from_code(ch)
    if s then insert_text(s) end
  end
end

-- ---- Azioni profili ed export ----
local function apply_profile(name)
  local data = read_profile(name)
  if not data then
    state.status = "Profilo non trovato: " .. tostring(name)
    state.status_tone = "warn"
    return
  end
  for _, f in ipairs(M.FIELDS) do
    if f.profile and data[f.key] ~= nil then
      state.fields[f.key] = data[f.key]
    end
  end
  if trim(state.fields.root_tag) == "" then state.fields.root_tag = "consegna_audio" end
  state.profile_name = name
  save_state_to_project()
  state.status = "Profilo caricato: " .. name
  state.status_tone = "ok"
end

local function save_profile_dialog(force_prompt)
  local name = trim(state.profile_name)
  if force_prompt or name == "" then
    local ok, val = reaper.GetUserInputs("Salva profilo XML locale", 1, "Nome profilo:,extrawidth=240", name)
    if not ok then return end
    name = trim(val)
    if name == "" then return end
  end
  local ok, saved_or_err = write_profile(name, state.fields)
  if ok then
    state.profile_name = saved_or_err
    save_state_to_project()
    state.status = "Profilo salvato in REAPER/ZP_XML_Profiles/" .. saved_or_err .. ".ini"
    state.status_tone = "ok"
  else
    state.status = "Errore salvataggio profilo: " .. tostring(saved_or_err)
    state.status_tone = "warn"
  end
end

local function open_profile_menu(mx, my)
  local list = list_profiles()
  local items = {}
  if #list == 0 then
    items[1] = "#Nessun profilo salvato"
  else
    for _, name in ipairs(list) do
      items[#items + 1] = (name == state.profile_name and "!" or "") .. name
    end
  end
  gfx.x, gfx.y = mx, my
  local choice = gfx.showmenu(table.concat(items, "|"))
  if choice > 0 and #list > 0 and list[choice] then
    apply_profile(list[choice])
  end
end

local function open_preview()
  refresh_ctx()
  local plan = M.plan_exports(state.fields, ctx, ctx.regions, state.mode_regions, state.out_dir, { omit_empty = state.omit_empty })
  local txt = (plan[1] and plan[1].xml) or ""
  state.preview_lines = {}
  for line in (txt .. "\n"):gmatch("(.-)\n") do
    state.preview_lines[#state.preview_lines + 1] = line
  end
  state.preview_scroll = 0
  state.preview_open = true
end

local function export_snapshot()
  return ext_snapshot(state_to_ext()) .. string.format("|%.2f|%d|%d",
    tonumber(ctx.durata_sec) or 0, math.floor((tonumber(ctx.sample_rate) or 0) + 0.5), #(ctx.regions or {}))
end

local function do_export()
  refresh_ctx()
  if state.mode_regions and #ctx.regions == 0 then
    state.status = "Nessuna regione trovata nel progetto: passa a 'Progetto intero' o crea prima le regioni."
    state.status_tone = "warn"
    return
  end
  if trim(state.out_dir) == "" then
    local picked = browse_folder("")
    if not picked then
      state.status = "Scegli una cartella di destinazione prima di esportare."
      state.status_tone = "warn"
      return
    end
    state.out_dir = picked
  end
  if reaper.RecursiveCreateDirectory then reaper.RecursiveCreateDirectory(state.out_dir, 0) end
  local plan = M.plan_exports(state.fields, ctx, ctx.regions, state.mode_regions, state.out_dir, { omit_empty = state.omit_empty })
  local existing = {}
  for _, item in ipairs(plan) do
    local fh = io.open(item.path, "rb")
    if fh then fh:close(); existing[#existing + 1] = item.filename end
  end
  if #existing > 0 then
    local what = #existing == 1 and ("Il file " .. existing[1] .. " esiste gia'")
      or string.format("%d file XML esistono gia' (%s, ...)", #existing, existing[1])
    local ans = reaper.ShowMessageBox(what .. " in:\n" .. state.out_dir .. "\n\nSovrascrivere?", "ZP XML Sidecar", 4)
    if ans ~= 6 then
      state.status = "Esportazione annullata: nessun file sovrascritto."
      state.status_tone = "muted"
      return
    end
  end
  local ok_count, errs = 0, {}
  for _, item in ipairs(plan) do
    local fh, err = io.open(item.path, "wb")
    if fh then
      fh:write(item.xml)
      fh:close()
      ok_count = ok_count + 1
    else
      errs[#errs + 1] = item.filename .. ": " .. tostring(err)
    end
  end
  save_state_to_project()
  state.last_export_dir = state.out_dir
  if #errs > 0 then
    state.exported_snapshot = nil
    state.status = string.format("Esportati %d/%d XML (%d errori: %s)", ok_count, #plan, #errs, errs[1])
    state.status_tone = "warn"
  elseif ok_count == 1 then
    state.exported_snapshot = export_snapshot()
    state.status = "XML esportato: " .. plan[1].path
    state.status_tone = "ok"
  else
    state.exported_snapshot = export_snapshot()
    state.status = string.format("Esportati %d file XML in %s", ok_count, state.out_dir)
    state.status_tone = "ok"
  end
end

-- ---- Disegno UI ----
local function draw_field_box(idx, rect, clicked, down, disabled_text)
  local f = M.FIELDS[idx]
  local active = (state.active_idx == idx) and not disabled_text
  local hover = (not disabled_text) and UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h)

  if disabled_text then
    gfx.set(0.08, 0.085, 0.11, 0.85)
  elseif active then
    gfx.set(0.07, 0.12, 0.18, 1)
  elseif hover then
    gfx.set(0.12, 0.13, 0.18, 1)
  else
    gfx.set(0.095, 0.10, 0.135, 1)
  end
  gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
  if active then
    gfx.set(0.24, 0.76, 0.88, 1)
  elseif hover then
    gfx.set(0.42, 0.48, 0.60, 1)
  else
    gfx.set(0.26, 0.28, 0.36, 1)
  end
  gfx.rect(rect.x, rect.y, rect.w, rect.h, false)

  gfx.setfont(1, "Arial", 14)
  local inner_w = math.max(16, rect.w - 14)
  local clip_r = rect.x + rect.w - 5
  local clip_b = rect.y + rect.h - 2

  if disabled_text then
    gfx.set(0.55, 0.62, 0.70, 1)
    gfx.x, gfx.y = rect.x + 7, rect.y + 5
    gfx.drawstr(disabled_text, 0, clip_r, clip_b)
    return
  end

  local val = state.fields[f.key] or ""
  local cur = active and math.max(1, math.min(state.cursor or (#val + 1), #val + 1)) or (#val + 1)
  local sc = state.scrolls[f.key] or 0
  local caret_px = gfx.measurestr(val:sub(1, cur - 1))
  local full_w = gfx.measurestr(val)
  if full_w <= inner_w then
    sc = 0
  elseif active then
    if caret_px - sc > inner_w - 4 then sc = caret_px - inner_w + 4 end
    if caret_px - sc < 0 then sc = caret_px end
    sc = math.max(0, math.min(sc, math.max(0, full_w - inner_w + 8)))
  else
    sc = 0
  end
  state.scrolls[f.key] = sc

  local draw_x0 = rect.x + 7 - sc
  if active then
    local sa, sb = sel_range()
    if sa and sb and val ~= "" then
      local bw = gfx.measurestr(val:sub(1, sa - 1))
      local sw = gfx.measurestr(val:sub(sa, sb - 1))
      local sx1 = math.max(rect.x + 4, draw_x0 + bw)
      local sx2 = math.min(clip_r, draw_x0 + bw + math.max(2, sw))
      if sx2 > sx1 then
        gfx.set(0.18, 0.48, 0.86, 0.75)
        gfx.rect(sx1, rect.y + 3, sx2 - sx1, rect.h - 6, true)
      end
    end
  end

  if val == "" then
    gfx.set(0.46, 0.50, 0.58, 1)
    gfx.x, gfx.y = rect.x + 7, rect.y + 5
    gfx.drawstr(f.placeholder or "", 0, clip_r, clip_b)
  else
    local vis_start = 1
    if sc > 0 then
      while vis_start <= #val do
        if gfx.measurestr(val:sub(1, vis_start - 1)) >= sc then break end
        vis_start = utf8_next(val, vis_start)
      end
    end
    local start_off = gfx.measurestr(val:sub(1, vis_start - 1)) - sc
    gfx.set(0.94, 0.95, 0.98, 1)
    gfx.x, gfx.y = rect.x + 7 + math.max(0, start_off), rect.y + 5
    gfx.drawstr(val:sub(vis_start), 0, clip_r, clip_b)
  end

  if active and (math.floor(reaper.time_precise() * 2) % 2 == 0) then
    local cx = rect.x + 7 + (caret_px - sc)
    if cx >= rect.x + 5 and cx <= clip_r then
      gfx.set(0.32, 0.86, 0.98, 1)
      gfx.rect(cx, rect.y + 4, 2, rect.h - 8, true)
    end
  end

  if hover and clicked then
    state.active_idx = idx
    local rel_x = (gfx.mouse_x - (rect.x + 7)) + sc
    local pos = cursor_from_rel_x(val, rel_x)
    local now = reaper.time_precise()
    if state.last_click_idx == idx and (now - state.last_click_t) < 0.35 then
      set_selection(1, #val + 1)
      state.dragging_idx = nil
    else
      set_cursor(pos)
      state.dragging_idx = idx
      state.drag_anchor = pos
    end
    state.last_click_t = now
    state.last_click_idx = idx
  elseif down and state.dragging_idx == idx then
    local rel_x = (gfx.mouse_x - (rect.x + 7)) + sc
    local pos = cursor_from_rel_x(val, rel_x)
    set_selection(state.drag_anchor, pos)
  elseif not down and state.dragging_idx == idx then
    state.dragging_idx = nil
  end
end

local function load_icon()
  local dirs = {
    reaper.GetResourcePath() .. sep .. "Data" .. sep .. "toolbar_icons" .. sep .. "200" .. sep,
    here .. sep .. "icons" .. sep .. "200" .. sep,
  }
  for _, d in ipairs(dirs) do
    local p = d .. "ZP_tbB_45_XML_Sidecar.png"
    local f = io.open(p, "rb")
    if f then
      f:close()
      local id = gfx.loadimg(1, p)
      if id and id >= 0 then return id end
    end
  end
  return nil
end
local HEAD_ICON = load_icon()

local function draw_preview_overlay(clicked)
  local w, h = gfx.w - 48, gfx.h - 60
  local x, y = 24, 30
  gfx.set(0.05, 0.06, 0.08, 0.97)
  UI.fill_round(x, y, w, h, 8)
  gfx.set(0.24, 0.78, 0.88, 0.95)
  gfx.roundrect(x, y, w - 1, h - 1, 8, true)

  gfx.setfont(1, "Arial", 16, "b")
  gfx.set(0.92, 0.95, 0.98, 1)
  gfx.x, gfx.y = x + 16, y + 12
  gfx.drawstr(state.mode_regions and "Anteprima XML (prima regione)" or "Anteprima XML")

  if UI.draw_button({ x = x + w - 92, y = y + 8, w = 78, h = 26 }, "Chiudi", false, true, clicked, "neutral") then
    state.preview_open = false
    return
  end

  local wheel = gfx.mouse_wheel or 0
  if wheel ~= 0 then
    state.preview_scroll = state.preview_scroll + (wheel > 0 and -2 or 2)
    gfx.mouse_wheel = 0
  end

  local ty, bh = y + 46, h - 62
  local lh = 19
  local vis = math.max(1, math.floor(bh / lh))
  local max_sc = math.max(0, #state.preview_lines - vis)
  state.preview_scroll = math.max(0, math.min(state.preview_scroll, max_sc))

  gfx.set(0.08, 0.09, 0.12, 1)
  gfx.rect(x + 14, ty, w - 28, bh, true)
  gfx.setfont(1, "Courier New", 13)
  for row = 1, vis do
    local ln = state.preview_lines[state.preview_scroll + row]
    if not ln then break end
    gfx.set(0.84, 0.92, 0.96, 1)
    gfx.x, gfx.y = x + 22, ty + 6 + (row - 1) * lh
    gfx.drawstr(ln, 0, x + w - 22, ty + bh - 4)
  end
end

local function draw()
  UI.fill_background()
  local down = (gfx.mouse_cap & 1) == 1
  local clicked = down and (state.last_cap & 1) == 0
  state.last_cap = gfx.mouse_cap

  if state.preview_open then
    draw_preview_overlay(clicked)
    return
  end

  local pad = 16
  local w = gfx.w
  UI.draw_header({
    x = pad, y = 10,
    icon_id = HEAD_ICON, icon_src_size = 60, icon_size = 34,
    title = "ZP XML Sidecar",
    title_size = 20,
  })
  UI.draw_help_button({ x = w - pad - 34, y = 12, w = 34, h = 28 }, clicked, "tool-45")

  -- Info tecnica letta in automatico dal progetto REAPER (in testata, a sinistra di '?')
  gfx.setfont(1, "Arial", 12)
  local tech_raw = string.format("Durata %s%s · %d Hz · %d regioni", M.format_hms(ctx.durata_sec),
    (ctx.durata_src and ctx.durata_src ~= "progetto") and (" (" .. ctx.durata_src .. ")") or "",
    math.floor(ctx.sample_rate + 0.5), #ctx.regions)
  local tech_right = w - pad - 42
  local tech_max_w = math.max(90, tech_right - (pad + 390) - 18)
  local tech_s = UI.fit_text(tech_raw, tech_max_w)
  local tw = gfx.measurestr(tech_s)
  local pill_w = tw + 18
  local pill_x = tech_right - pill_w
  gfx.set(0.09, 0.11, 0.15, 1); UI.fill_round(pill_x, 12, pill_w, 28, 6)
  gfx.set(0.22, 0.30, 0.38, 1); gfx.roundrect(pill_x, 12, pill_w - 1, 27, 6, true)
  gfx.set(0.62, 0.78, 0.84, 1)
  gfx.x, gfx.y = pill_x + 9, 19
  gfx.drawstr(tech_s)

  -- Barra profili locali
  local py = 60
  local bar_w = w - pad * 2
  gfx.set(0.09, 0.10, 0.135, 1); UI.fill_round(pad, py, bar_w, 40, 6)
  gfx.set(0.24, 0.28, 0.36, 1); gfx.roundrect(pad, py, bar_w - 1, 39, 6, true)

  local prof_w = math.max(180, math.min(360, bar_w - 378))
  local bx = pad + 8
  local prof_lbl = "Profilo: " .. (state.profile_name ~= "" and state.profile_name or "(nessuno)") .. " ▾"
  if UI.draw_button({ x = bx, y = py + 7, w = prof_w, h = 26 }, prof_lbl, state.profile_name ~= "", true, clicked, "tab") then
    open_profile_menu(bx, py + 34)
  end
  bx = bx + prof_w + 6
  if UI.draw_button({ x = bx, y = py + 7, w = 78, h = 26 }, "Salva", false, true, clicked, "neutral") then
    save_profile_dialog(false)
  end
  bx = bx + 78 + 6
  if UI.draw_button({ x = bx, y = py + 7, w = 104, h = 26 }, "Salva come…", false, true, clicked, "neutral") then
    save_profile_dialog(true)
  end
  bx = bx + 104 + 6
  if UI.draw_button({ x = bx, y = py + 7, w = 78, h = 26 }, "Nuovo", false, true, clicked, "neutral") then
    for _, f in ipairs(M.FIELDS) do
      if f.profile then state.fields[f.key] = (f.key == "root_tag") and "consegna_audio" or "" end
    end
    state.fields.specifica_tecnica = ctx.default_spec
    state.profile_name = ""
    state.status = "Campi profilo svuotati (mantenuti i dati tecnici del progetto)."
    state.status_tone = "muted"
  end
  bx = bx + 78 + 6
  if UI.draw_button({ x = bx, y = py + 7, w = 78, h = 26 }, "Elimina", false, state.profile_name ~= "", clicked, "neutral") then
    if state.profile_name ~= "" then
      local ans = reaper.ShowMessageBox("Eliminare il profilo locale '" .. state.profile_name .. "'?", "ZP XML Sidecar", 4)
      if ans == 6 then
        delete_profile(state.profile_name)
        state.status = "Profilo eliminato: " .. state.profile_name
        state.profile_name = ""
        state.status_tone = "muted"
      end
    end
  end

  -- Griglia 2 colonne dei campi (14 campi -> 7 righe pulite)
  local gy = 110
  local col_gap = 16
  local col_w = math.floor((w - pad * 2 - col_gap) * 0.5)
  local row_h = 52
  local left_col = { 1, 2, 3, 4, 5, 6, 14 }
  local right_col = { 7, 8, 9, 10, 11, 12, 13 }

  local function draw_col(indices, cx)
    for row, idx in ipairs(indices) do
      local f = M.FIELDS[idx]
      local ry = gy + (row - 1) * row_h
      gfx.setfont(1, "Arial", 12, "b")
      gfx.set(0.76, 0.80, 0.88, 1)
      gfx.x, gfx.y = cx + 2, ry
      gfx.drawstr(f.label)

      local dis = nil
      if state.mode_regions and f.key == "episodio" then
        dis = "(automatico dal nome di ogni regione)"
      elseif state.mode_regions and f.key == "file_audio" then
        local ext = (trim(state.fields.file_audio):match("(%.[^%.\\/]+)$") or ".wav")
        dis = "(automatico: <nome_regione>" .. ext .. ")"
      end
      draw_field_box(idx, { x = cx, y = ry + 17, w = col_w, h = 28 }, clicked, down, dis)
    end
  end

  draw_col(left_col, pad)
  draw_col(right_col, pad + col_w + col_gap)

  -- Pannello destinazione & opzioni
  local dy = gy + 7 * row_h + 6
  gfx.set(0.09, 0.10, 0.135, 1); UI.fill_round(pad, dy, w - pad * 2, 90, 6)
  gfx.set(0.24, 0.28, 0.36, 1); gfx.roundrect(pad, dy, w - pad * 2 - 1, 89, 6, true)

  gfx.setfont(1, "Arial", 12, "b"); gfx.set(0.76, 0.80, 0.88, 1)
  gfx.x, gfx.y = pad + 10, dy + 8; gfx.drawstr("Cartella di destinazione XML")
  gfx.set(0.07, 0.08, 0.11, 1); gfx.rect(pad + 10, dy + 26, w - pad * 2 - 200, 26, true)
  gfx.set(0.26, 0.30, 0.38, 1); gfx.rect(pad + 10, dy + 26, w - pad * 2 - 200, 26, false)
  gfx.setfont(1, "Arial", 13); gfx.set(0.86, 0.90, 0.95, 1)
  gfx.x, gfx.y = pad + 17, dy + 31
  gfx.drawstr(UI.fit_text(state.out_dir ~= "" and state.out_dir or "(scegli cartella…)", w - pad * 2 - 216))

  if UI.draw_button({ x = w - pad - 182, y = dy + 26, w = 96, h = 26 }, "Cartella…", false, true, clicked, "neutral") then
    local picked = browse_folder(state.out_dir)
    if picked then state.out_dir = picked; save_state_to_project() end
  end
  if UI.draw_button({ x = w - pad - 80, y = dy + 26, w = 70, h = 26 }, "Apri", false, state.out_dir ~= "", clicked, "neutral") then
    reveal_folder(state.out_dir)
  end

  local reg_lbl = string.format("1 XML per regione (%d)", #ctx.regions)
  if UI.draw_button({ x = pad + 10, y = dy + 58, w = 186, h = 24 }, "Progetto intero (1 XML)", not state.mode_regions, true, clicked, "tab") then
    state.mode_regions = false
  end
  if UI.draw_button({ x = pad + 202, y = dy + 58, w = 186, h = 24 }, reg_lbl, state.mode_regions, true, clicked, "tab") then
    state.mode_regions = true
  end
  if UI.draw_toggle({ x = pad + 404, y = dy + 58, w = 185, h = 24 }, "Ometti campi vuoti", state.omit_empty, true, clicked) then
    state.omit_empty = not state.omit_empty
  end
  if UI.draw_button({ x = w - pad - 148, y = dy + 58, w = 138, h = 24 }, "Rileggi progetto", false, true, clicked, "neutral") then
    ctx = read_project_context()
    state.fields.episodio = ctx.default_stem
    state.fields.file_audio = ctx.default_file
    state.fields.specifica_tecnica = ctx.default_spec
    state.status = string.format("Progetto aggiornato: %s (%d regioni).", M.format_hms(ctx.durata_sec), #ctx.regions)
    state.status_tone = "ok"
  end

  -- Barra di stato + Pulsanti finali
  local fy = gfx.h - 46
  gfx.setfont(1, "Arial", 13)
  if state.status_tone == "ok" then gfx.set(0.38, 0.90, 0.62, 1)
  elseif state.status_tone == "warn" then gfx.set(0.98, 0.72, 0.30, 1)
  else gfx.set(0.68, 0.74, 0.82, 1) end
  gfx.x, gfx.y = pad, fy - 24
  gfx.drawstr(UI.fit_text(state.status, w - pad * 2))

  if UI.draw_button({ x = pad, y = fy, w = 148, h = 34 }, "Anteprima XML", false, true, clicked, "neutral") then
    open_preview()
  end
  local already_exported = (state.exported_snapshot ~= nil and state.exported_snapshot == export_snapshot())
  local exp_lbl = already_exported and "✓ XML esportato" or "Esporta XML"
  local exp_style = already_exported and "neutral" or "save"
  if UI.draw_button({ x = w - pad - 270, y = fy, w = 158, h = 34 }, exp_lbl, false, true, clicked, exp_style) then
    do_export()
  end
  if UI.draw_button({ x = w - pad - 104, y = fy, w = 104, h = 34 }, "Chiudi", false, true, clicked, "neutral") then
    save_state_to_project()
    state.quit = true
  end
end

local function save_window()
  reaper.SetExtState(EXT_SECTION, "finestra", table.concat({ gfx.dock(-1, 0, 0, 0, 0) }, ","), true)
end

local function loop()
  local ch = gfx.getchar()
  if ch < 0 or state.quit then
    save_state_to_project()
    save_window()
    gfx.quit()
    return
  end
  -- Cambio di scheda progetto: salva nel progetto di prima e rilegge quello nuovo.
  local cur_proj = reaper.EnumProjects(-1, "")
  if cur_proj and cur_proj ~= state.proj then
    save_state_to_project()
    state.active_idx, state.sel_a, state.sel_b = nil, nil, nil
    load_state_from_project()
    state.status = "Progetto cambiato: campi letti dal progetto attivo."
    state.status_tone = "muted"
  end
  if ch > 0 then handle_key(ch) end
  draw()
  gfx.update()
  reaper.defer(loop)
end

if reaper.set_action_options then reaper.set_action_options(1 | 4); reaper.atexit(function() reaper.set_action_options(8) end) end
local d, px, py, pw, ph = (reaper.GetExtState(EXT_SECTION, "finestra") .. ","):match("([^,]*),([^,]*),([^,]*),([^,]*),([^,]*)")
-- misura salvata = pixel veri: riaprire senza l'ingrandimento di apertura del modulo di zoom
local init_fn = tonumber(pw) and gfx.init_saved or gfx.init
init_fn("ZP Studio Suite - XML Sidecar", tonumber(pw) or BASE_W, tonumber(ph) or BASE_H, tonumber(d) or 0, tonumber(px) or 180, tonumber(py) or 100)
loop()
