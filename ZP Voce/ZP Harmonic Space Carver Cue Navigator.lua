-- @description ZP Harmonic Space Carver Cue Navigator (background helper)
-- @version 1.18
-- @author ZP Suite by Paolo Balestri
-- @about Collega i Carver a REAPER: salti tra i cue, punto del cursore a trasporto fermo,
--   verifica del routing sidechain e cue come marker #HSC sul righello (seguono l'editing).
-- @changelog
--   1.16: cliccando un marker #HSC a trasporto fermo il cue corrispondente si seleziona nel Carver;
--     Shared Bus v3 Track Directory + Open-FX Mailbox (nomi traccia/ruoli/folder e click-per-aprire da Master Pro).
--   Marker #HSC cliccato sulla timeline (trasporto fermo): il cue si seleziona anche nei Carver.
--   Il ? di ZP Magic Voice LAB apre la sua guida dedicata (magic_voice_lab.html).
--   Rampa del cue fino a 1200 ms (formato di scambio con il Carver allargato); i preset C/S/M/L non contano piu'.
--   Il ? di ZP BrownSlope Prism apre la sua sezione nella guida principale della Suite (non piu' la pagina di ZP Lab).
--   2026-11-09: memoria per marker estesa a Rampa e durata Custom; sincronizzazione con JSFX e render.
--   1.14: preset C/S/M/L salvati per marker nel progetto; il Carver riceve anche una copia nel suo stato
--        per mantenere le impostazioni cue-specifiche disponibili durante il render offline.
--   1.13: l'item GUID diventa l'ancora primaria anche quando il take cambia; riferimenti mancanti
--        distinti dai cue spostati e comando ADOTTA POSIZIONE.
--   1.12: dal Carver, un clic sull'avviso CUE FUORI POSTO riporta tutti i cue rossi sulla loro voce
--        e dice quanti ne ha riallineati (Ctrl+Z annulla).
--   1.11: quando premi ? in un plugin ZP apre la sua sezione nella guida della Suite (italiano o inglese),
--        e passa ai plugin la lingua scelta nella Suite. Tutto quello che faceva prima resta uguale.
-- ================================================================
-- Sincronizzazione cue <-> marker #HSC: logica pura (provata da test_hsc_sync.lua).
-- ================================================================
-- Provenienza ZP:
--   Proprietà: ZP Harmonic Space Carver / Cue Navigator.
--   Pacchetto d’origine: ZP Harmonic Space Carver 2.6.10 (installazione locale REAPER).
--   Copia locale REAPER acquisita il 2026-11-21; preparazione Suite 2.6.9.
--   Versione interna: 1.16, campo @version ReaPack.

local HSC = { TOL = 0.005, MAX = 64, NAME = "#HSC" }

function HSC.is_cue_marker(name, isrgn)
  if isrgn then return false end
  name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return name == HSC.NAME or name:sub(1, #HSC.NAME + 1) == HSC.NAME .. " "
end

function HSC.sorted(list)
  local out = {}
  for i, t in ipairs(list or {}) do out[i] = t end
  table.sort(out)
  return out
end

function HSC.same(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do if math.abs(a[i] - b[i]) > HSC.TOL then return false end end
  return true
end

local function contains(list, t)
  for _, v in ipairs(list) do if math.abs(v - t) <= HSC.TOL then return true end end
  return false
end

-- Regole (1.7, decise da Paolo): i cue nascono e si tolgono SOLO dal Carver (pulsanti e tasti);
-- i marker #HSC si possono solo spostare (a mano, ripple). Un #HSC cancellato da fuori torna al suo
-- posto, uno aggiunto da fuori viene tolto. Marker = { num, pos }.

-- Accoppia due elenchi ordinati entro la tolleranza. Restituisce gli scompagnati di a e di b.
function HSC.unmatched(a, b, key_a, key_b)
  local la, lb = {}, {}
  for _, v in ipairs(a) do la[#la + 1] = v end
  for _, v in ipairs(b) do lb[#lb + 1] = v end
  local ka = key_a or function(v) return v end
  local kb = key_b or function(v) return v end
  table.sort(la, function(x, y) return ka(x) < ka(y) end)
  table.sort(lb, function(x, y) return kb(x) < kb(y) end)
  local ua, ub, i, j = {}, {}, 1, 1
  while i <= #la and j <= #lb do
    local d = ka(la[i]) - kb(lb[j])
    if math.abs(d) <= HSC.TOL then i, j = i + 1, j + 1
    elseif d < 0 then ua[#ua + 1] = la[i]; i = i + 1
    else ub[#ub + 1] = lb[j]; j = j + 1 end
  end
  for k = i, #la do ua[#ua + 1] = la[k] end
  for k = j, #lb do ub[#ub + 1] = lb[k] end
  return ua, ub
end

local function mpos(m) return m.pos end

-- Primo giro su un progetto: comanda il Carver. Marker senza cue = da togliere, cue senza marker = da creare.
function HSC.first_sync(markers, cues)
  local um, uc = HSC.unmatched(markers, cues, mpos)
  local del = {}
  for _, m in ipairs(um) do del[#del + 1] = m.num end
  return { delete = del, create = uc }
end

-- Lato marker: confronta i marker di adesso con quelli dell'ultimo giro (synced: num -> pos).
-- Spostati: accettati. Spariti: da rimettere (restore {pos, from}). Nuovi: da togliere (delete).
-- Rinumerati (sparito + nuovo nello stesso punto): stessa cosa, chiave cambiata (rekey old -> new).
function HSC.marker_side(synced, markers)
  local present, extra, used = {}, {}, {}
  for _, m in ipairs(markers) do present[m.num] = m.pos end
  for _, m in ipairs(markers) do if synced[m.num] == nil then extra[#extra + 1] = m end end
  local rekey, restore = {}, {}
  local nums = {}
  for num in pairs(synced) do nums[#nums + 1] = num end
  table.sort(nums)
  for _, num in ipairs(nums) do
    if present[num] == nil then
      local hit
      for k, e in ipairs(extra) do
        if not used[k] and math.abs(e.pos - synced[num]) <= HSC.TOL then hit = k; break end
      end
      if hit then used[hit] = true; rekey[num] = extra[hit].num
      else restore[#restore + 1] = { pos = synced[num], from = num } end
    end
  end
  local del = {}
  for k, e in ipairs(extra) do if not used[k] then del[#del + 1] = e.num end end
  return { rekey = rekey, restore = restore, delete = del }
end

-- Lato Carver: cosa e' cambiato nel Carver rispetto all'elenco che doveva avere (expected).
-- Cue aggiunti -> marker da creare; cue tolti -> marker (vicino a quel tempo) da togliere.
function HSC.carver_side(expected, cues, markers)
  local removed, added = HSC.unmatched(expected, cues)
  local create, del = {}, {}
  for _, t in ipairs(added) do
    local exists = false
    for _, m in ipairs(markers) do if math.abs(m.pos - t) <= HSC.TOL then exists = true; break end end
    if not exists then create[#create + 1] = t end
  end
  local taken = {}                      -- un marker per cue tolto (due cue nello stesso punto = due marker)
  for _, t in ipairs(removed) do
    for k, m in ipairs(markers) do
      if not taken[k] and math.abs(m.pos - t) <= HSC.TOL then taken[k] = true; del[#del + 1] = m.num; break end
    end
  end
  return { create = create, delete = del }
end

-- Elenco per il Carver: posizioni dei marker, ordinate, al massimo 64.
function HSC.positions(markers)
  local list = {}
  for _, m in ipairs(markers) do list[#list + 1] = m.pos end
  table.sort(list)
  while #list > HSC.MAX do table.remove(list) end
  return list
end

-- ================================================================
-- Tracce voce di un Carver: quelle che arrivano ai pin delle fonti SC accese.
-- Si parte dai canali della traccia del Carver collegati ai pin SC (solo fonti ON), si prendono
-- gli invii e le figlie del folder che arrivano su quei canali, e da li' a ritroso le loro figlie
-- e i loro invii. Tracce mute e item muti non contano. Usa l'API di REAPER solo quando la chiami.
-- ================================================================
local function overlaps(set, first, count)
  for ch = first, first + count - 1 do if set[ch] then return true end end
  return false
end

local function send_width(src)
  local w = src >> 10
  return (w == 0) and 2 or ((w == 1) and 1 or w * 2)
end

local function track_valid(t)
  if not t then return false end
  if reaper and reaper.ValidatePtr2 then
    local ok = reaper.ValidatePtr2(0, t, "MediaTrack*")
    if ok ~= nil then return ok end
  end
  if reaper and reaper.ValidatePtr then
    local ok = reaper.ValidatePtr(t, "MediaTrack*")
    if ok ~= nil then return ok end
  end
  return true
end

function HSC.sc_channels(track, fx)
  if not track_valid(track) then return {}, false end
  local nchan = math.floor(reaper.GetMediaTrackInfo_Value(track, "I_NCHAN"))
  local set, any = {}, false
  for i = 0, 2 do
    local on = (i == 0)
    for p = 0, reaper.TrackFX_GetNumParams(track, fx) - 1 do
      local _, pname = reaper.TrackFX_GetParamName(track, fx, p, "")
      if pname and pname:find("SC " .. (i + 1) .. " On", 1, true) then
        on = reaper.TrackFX_GetParam(track, fx, p) >= 0.5; break
      end
    end
    if on then
      for pin = 2 + 2 * i, 3 + 2 * i do
        local lo = reaper.TrackFX_GetPinMappings(track, fx, 0, pin)
        for ch = 0, math.min(31, nchan - 1) do
          if (lo & (1 << ch)) ~= 0 then set[ch] = true; any = true end
        end
      end
    end
  end
  return set, any
end

function HSC.voice_tracks(track, fx)
  if not track_valid(track) then return {} end
  local channels = HSC.sc_channels(track, fx)
  local found, list, visited = {}, {}, {}
  local function children_of(parent)
    local out = {}
    for i = 0, reaper.CountTracks(0) - 1 do
      local t = reaper.GetTrack(0, i)
      if track_valid(t) and reaper.GetParentTrack(t) == parent and reaper.GetMediaTrackInfo_Value(t, "B_MAINSEND") == 1 then out[#out + 1] = t end
    end
    return out
  end
  local function add_tree(t)
    if not track_valid(t) or visited[t] then return end
    visited[t] = true
    if reaper.GetMediaTrackInfo_Value(t, "B_MUTE") == 1 then return end
    if not found[t] then found[t] = true; list[#list + 1] = t end
    for _, c in ipairs(children_of(t)) do add_tree(c) end
    for r = 0, reaper.GetTrackNumSends(t, -1) - 1 do
      if reaper.GetTrackSendInfo_Value(t, -1, r, "I_SRCCHAN") >= 0 and reaper.GetTrackSendInfo_Value(t, -1, r, "B_MUTE") == 0 then
        add_tree(reaper.GetTrackSendInfo_Value(t, -1, r, "P_SRCTRACK"))
      end
    end
  end
  visited[track] = true
  for r = 0, reaper.GetTrackNumSends(track, -1) - 1 do
    local src = math.floor(reaper.GetTrackSendInfo_Value(track, -1, r, "I_SRCCHAN"))
    if src >= 0 and reaper.GetTrackSendInfo_Value(track, -1, r, "B_MUTE") == 0 then
      local dst = math.floor(reaper.GetTrackSendInfo_Value(track, -1, r, "I_DSTCHAN"))
      local n = ((dst & 1024) ~= 0) and 1 or send_width(src)
      if overlaps(channels, dst & 1023, n) then add_tree(reaper.GetTrackSendInfo_Value(track, -1, r, "P_SRCTRACK")) end
    end
  end
  for _, c in ipairs(children_of(track)) do
    local offs = math.floor(reaper.GetMediaTrackInfo_Value(c, "C_MAINSEND_OFFS"))
    local n = math.floor(reaper.GetMediaTrackInfo_Value(c, "C_MAINSEND_NCH"))
    if n <= 0 then n = math.floor(reaper.GetMediaTrackInfo_Value(c, "I_NCHAN")) end
    if overlaps(channels, offs, n) then add_tree(c) end
  end
  table.sort(list, function(a, b)
    return reaper.GetMediaTrackInfo_Value(a, "IP_TRACKNUMBER") < reaper.GetMediaTrackInfo_Value(b, "IP_TRACKNUMBER")
  end)
  return list
end

-- Quante tracce voce hanno audio vero (item non muti con un file).
function HSC.has_audio(track)
  for i = 0, reaper.CountTrackMediaItems(track) - 1 do
    local item = reaper.GetTrackMediaItem(track, i)
    local take = reaper.GetActiveTake(item)
    if take and reaper.GetMediaItemInfo_Value(item, "B_MUTE") == 0 and not reaper.TakeIsMIDI(take) then
      local src = reaper.GetMediaItemTake_Source(take)
      if src and (reaper.GetMediaSourceFileName(src, "") or "") ~= "" then return true end
    end
  end
  return false
end

-- ================================================================
-- Ancore dei cue all'audio della voce: logica pura (provata da test_hsc_sync.lua).
-- Un item voce e' { guid, file, pos, len, offs, rate, track }.
-- Un'ancora e' { file, src }: il punto del file sotto il cue ("" = nessuna voce: cue libero).
-- ================================================================
HSC.ATOL = 0.02          -- scarto oltre il quale un cue e' fuori posto (s)
HSC.AFTER, HSC.BEFORE = 5.0, 2.0   -- voce finita da poco prima del cue / che parte subito dopo

function HSC.make_anchor(pos, items)
  local best, best_key
  for _, it in ipairs(items) do                         -- voce sotto il cue
    if pos >= it.pos - 1e-9 and pos <= it.pos + it.len + 1e-9 then
      if not best or it.track < best.track then best = it end
    end
  end
  if not best then                                      -- voce appena finita
    for _, it in ipairs(items) do
      local e = it.pos + it.len
      if e <= pos and pos - e <= HSC.AFTER and (not best_key or e > best_key) then best, best_key = it, e end
    end
  end
  if not best then                                      -- voce che parte subito dopo
    best_key = nil
    for _, it in ipairs(items) do
      if it.pos > pos and it.pos - pos <= HSC.BEFORE and (not best_key or it.pos < best_key) then best, best_key = it, it.pos end
    end
  end
  if not best then return { guid = "", rel = 0, file = "", src = 0 } end
  return { guid = best.guid or "", rel = pos - best.pos,
    file = best.file, src = best.offs + (pos - best.pos) * best.rate }
end

-- Dove si trova adesso in timeline il punto dell'ancora (nil = riferimento non risolto). Se lo stesso file
-- compare piu' volte, vale l'occorrenza piu' vicina a "near".
function HSC.expected(anchor, items, near)
  if not anchor then return nil end
  if anchor.guid and anchor.guid ~= "" then
    for _, it in ipairs(items) do
      if it.guid == anchor.guid then
        local t = it.pos + (anchor.rel or 0)
        if t >= it.pos - HSC.BEFORE and t <= it.pos + it.len + HSC.AFTER then return t end
      end
    end
  end
  if not anchor.file or anchor.file == "" then return nil end
  local best, bestd
  for _, it in ipairs(items) do
    if it.file == anchor.file then
      local lo = it.offs - HSC.BEFORE * it.rate
      local hi = it.offs + (it.len + HSC.AFTER) * it.rate
      if anchor.src >= lo and anchor.src <= hi then
        local t = it.pos + (anchor.src - it.offs) / it.rate
        local d = math.abs(t - (near or t))
        if not bestd or d < bestd then best, bestd = t, d end
      end
    end
  end
  return best
end

-- "free" senza voce, "ok" al suo posto, "reanchor" trascinato a mano, "lost" spostamento verificabile.
function HSC.judge(anchor, pos, exp, prev_pos, prev_exp)
  if not anchor or ((anchor.file or "") == "" and (anchor.guid or "") == "") then return "free" end
  if exp and math.abs(exp - pos) <= HSC.ATOL then return "ok" end
  local marker_moved = prev_pos ~= nil and math.abs(pos - prev_pos) > HSC.ATOL
  local audio_moved = (prev_exp == nil) ~= (exp == nil) or (exp ~= nil and prev_exp ~= nil and math.abs(exp - prev_exp) > HSC.ATOL)
  if marker_moved and not audio_moved then return "reanchor" end
  return "lost"
end

function HSC.serialize(anchors)
  local keys, out = {}, {}
  for k in pairs(anchors) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local a = anchors[k]
    out[#out + 1] = string.format("%d\t%.6f\t%s\t%s\t%.6f", k, a.src or 0, a.file or "", a.guid or "", a.rel or 0)
  end
  return table.concat(out, "\n")
end

function HSC.deserialize(text)
  local anchors = {}
  for line in tostring(text or ""):gmatch("[^\n]+") do
    local k, src, file, guid, rel = line:match("^(%-?%d+)\t([%-%d%.]+)\t([^\t]*)\t([^\t]*)\t([%-%d%.]*)$")
    if k then anchors[tonumber(k)] = { src = tonumber(src) or 0, file = file or "", guid = guid or "", rel = tonumber(rel) or 0 }
    else
      local old_k, old_src, old_file = line:match("^(%-?%d+)\t([%-%d%.]+)\t(.*)$")
      if old_k then anchors[tonumber(old_k)] = { src = tonumber(old_src) or 0, file = old_file, guid = "", rel = 0 } end
    end
  end
  return anchors
end

-- Maschere dei cue fuori posto (indici in ordine di tempo): cue 0-31 e 32-63.
function HSC.masks(lost)
  local m1, m2 = 0, 0
  for i, v in ipairs(lost) do
    if v then
      if i <= 32 then m1 = m1 + 2 ^ (i - 1) else m2 = m2 + 2 ^ (i - 33) end
    end
  end
  return m1, m2
end

-- ================================================================
-- Ponte Help e Lingua per i plugin JSFX (gmem 3900-3919)
-- ================================================================
local Bridge = {
  GMEM_ALIVE = 3900,
  GMEM_LANG = 3901,
  GMEM_REQ_PLUGIN = 3902,
  GMEM_REQ_SEQ = 3903,
  GMEM_ACK_SEQ = 3904,
  GMEM_ACK_STATUS = 3905,
  PLUGIN_IDS = {
    [1] = "plugin-bus-chain",
    [2] = "plugin-carver",
    [3] = "plugin-spoken-finish",
    [4] = "plugin-stagekeeper",
    [5] = "plugin-subliminal",
    [6] = "plugin-unified-chain",
    [7] = "plugin-master-pro",
    [8] = "plugin-mirror-eq",
    [9] = "plugin-loudness-meter",
    [10] = "plugin-oscilloscope",
    [11] = "plugin-probe",
    [12] = "plugin-brownslope-prism",
    -- ZP Lab (plugin in lavorazione, non pubblicati): pagina a parte, help/lab.html
    [13] = "plugin-brownslope-guard",
    [14] = "plugin-magic-voice-lab",   -- pagina dedicata, sotto
    [15] = "plugin-audition-noise",
    [16] = "plugin-spoken-finish-pro",
  },
  PLUGIN_PAGES = { [13] = "lab.html", [14] = "magic_voice_lab.html" },   -- di serie index.html
  FALLBACK_URL = "https://latocardioide.it/strumenti/"
}
HSC.Bridge = Bridge

function Bridge.help_url(path, anchor)
  path = tostring(path):gsub("\\", "/")
  if not path:match("^/") then path = "/" .. path end
  local encoded = path:gsub("[^%w%-%._~/:]", function(c) return string.format("%%%02X", c:byte()) end)
  local suffix = (anchor and anchor ~= "") and ("#" .. tostring(anchor):gsub("#", "")) or ""
  return "file://" .. encoded .. suffix
end

function Bridge.find_help_file(page, lang, res_path, script_source)
  local sub = (lang == "en") and "en/" or ""
  if script_source and script_source ~= "" then
    local dir = script_source:gsub("^@", ""):match("^(.*)[/\\]")
    if dir then
      local cand1 = dir .. "/../ZP Studio Suite/help/" .. sub .. page
      local f = io.open(cand1, "r")
      if f then f:close(); return cand1 end
    end
  end
  if res_path and res_path ~= "" then
    local cand2 = res_path .. "/Scripts/ZP Suite/ZP Studio Suite/help/" .. sub .. page
    local f = io.open(cand2, "r")
    if f then f:close(); return cand2 end
  end
  return nil
end

function Bridge.resolve_url(plugin_num, lang, res_path, script_source)
  local anchor = Bridge.PLUGIN_IDS[plugin_num]
  if not anchor then return Bridge.FALLBACK_URL end
  local path = Bridge.find_help_file(Bridge.PLUGIN_PAGES[plugin_num] or "index.html", lang, res_path, script_source)
  if path then
    return Bridge.help_url(path, anchor)
  end
  return Bridge.FALLBACK_URL
end

function Bridge.open_url(url)
  local os_name = reaper and reaper.GetOS and reaper.GetOS() or ""
  if os_name:match("Win") then
    os.execute(string.format('start "" "%s"', url))
  else
    os.execute(string.format('open "%s"', url))
  end
  return true
end

-- ================================================================
-- Shared Bus v3: Track Directory & Open-FX Mailbox (gmem 1004..1012, 3072..3583)
-- ================================================================
local TeleDir = {
  GMEM_DIR_HB    = 1004,
  GMEM_DIR_TIME  = 1005,
  GMEM_DIR_COUNT = 1006,
  GMEM_CMD_TR    = 1008,
  GMEM_CMD_FX    = 1009,
  GMEM_CMD_REQ   = 1010,
  GMEM_CMD_ACK   = 1011,
  GMEM_CMD_STAT  = 1012,
  GMEM_DIR_BASE  = 3072,
  DIR_MAX        = 64,
  DIR_STRIDE     = 8,
}
HSC.TeleDir = TeleDir

local ACCENT_MAP = {
  ["à"] = "a", ["á"] = "a", ["â"] = "a", ["ä"] = "a",
  ["è"] = "e", ["é"] = "e", ["ê"] = "e", ["ë"] = "e",
  ["ì"] = "i", ["í"] = "i", ["î"] = "i", ["ï"] = "i",
  ["ò"] = "o", ["ó"] = "o", ["ô"] = "o", ["ö"] = "o",
  ["ù"] = "u", ["ú"] = "u", ["û"] = "u", ["ü"] = "u",
  ["À"] = "A", ["Á"] = "A", ["Â"] = "A", ["Ä"] = "A",
  ["È"] = "E", ["É"] = "E", ["Ê"] = "E", ["Ë"] = "E",
  ["Ì"] = "I", ["Í"] = "I", ["Î"] = "I", ["Ï"] = "I",
  ["Ò"] = "O", ["Ó"] = "O", ["Ô"] = "O", ["Ö"] = "O",
  ["Ù"] = "U", ["Ú"] = "U", ["Û"] = "U", ["Ü"] = "U",
}

function TeleDir.sanitize_name(s)
  local txt = tostring(s or "")
  for k, v in pairs(ACCENT_MAP) do
    txt = txt:gsub(k, v)
  end
  txt = txt:gsub("[^\32-\126]", "")
  if #txt > 20 then txt = txt:sub(1, 20) end
  return txt
end

function TeleDir.pack_name(s)
  local clean = TeleDir.sanitize_name(s)
  local len = #clean
  local p = { 0, 0, 0, 0, 0 }
  for g = 0, 4 do
    local base = g * 4 + 1
    local b0 = (base     <= len) and clean:byte(base)     or 0
    local b1 = (base + 1 <= len) and clean:byte(base + 1) or 0
    local b2 = (base + 2 <= len) and clean:byte(base + 2) or 0
    local b3 = (base + 3 <= len) and clean:byte(base + 3) or 0
    p[g + 1] = b0 + b1 * 256 + b2 * 65536 + b3 * 16777216
  end
  return len, p[1], p[2], p[3], p[4], p[5]
end

function TeleDir.unpack_name(len, p0, p1, p2, p3, p4)
  local n = math.max(0, math.min(20, math.floor((tonumber(len) or 0) + 0.5)))
  if n == 0 then return "" end
  local ps = { tonumber(p0) or 0, tonumber(p1) or 0, tonumber(p2) or 0, tonumber(p3) or 0, tonumber(p4) or 0 }
  local out = {}
  for i = 0, n - 1 do
    local g = math.floor(i / 4) + 1
    local j = i % 4
    local byte = math.floor((ps[g] or 0) / (256 ^ j)) % 256
    if byte >= 32 and byte <= 126 then
      out[#out + 1] = string.char(byte)
    else
      out[#out + 1] = " "
    end
  end
  return table.concat(out)
end

if HSC_SYNC_TEST or HSC_LIBRARY then return HSC end

local GMEM_NAME = "ZPVoiceoverSharedBus"
local MAGIC = 905243
local BASE_START = 4096
local TRACK_STRIDE = 4096
local FX_STRIDE = 72
local MAX_BASE = 8300000
local last_seq = {}
reaper.gmem_attach(GMEM_NAME)

local function read_cues(base)
  local n = math.max(0, math.min(64, math.floor(reaper.gmem_read(base + 4) + 0.5)))
  local cues = {}
  for i = 0, n - 1 do
    local t = reaper.gmem_read(base + 5 + i)
    if t >= 0 then cues[#cues + 1] = {time = t, index = i} end
  end
  table.sort(cues, function(a,b) return a.time < b.time end)
  return cues
end

local function seek(time)
  local playing = (reaper.GetPlayState() & 1) == 1
  reaper.SetEditCurPos2(0, time, true, playing)
end

local anchor_command               -- definita piu' sotto (ancore dei cue)
local hsc_notify                   -- definita piu' sotto (messaggio non bloccante)
local timing_command               -- definita dopo il registro preferenze
local function handle(base)
  if reaper.gmem_read(base + 69) ~= MAGIC then return end
  local seq = math.floor(reaper.gmem_read(base + 1) + 0.5)
  local ack = math.floor(reaper.gmem_read(base + 3) + 0.5)
  if seq == ack or seq == last_seq[base] then return end
  local cmd = math.floor(reaper.gmem_read(base) + 0.5)
  if cmd == 9 then
    if timing_command and timing_command(reaper.gmem_read(base + 70)) then
      reaper.gmem_write(base + 3, seq); last_seq[base] = seq
    end
    return
  end
  if cmd == 8 then
    -- clic sull'avviso CUE FUORI POSTO: riallinea tutti i cue con riferimento disponibile
    local n = anchor_command and anchor_command("realign", nil) or 0
    if hsc_notify then
      hsc_notify(n == 0 and "Nessun cue riallineabile: controlla i riferimenti voce" or (n == 1 and "1 cue riallineato" or (n .. " cue riallineati")))
    end
    reaper.gmem_write(base + 3, seq)
    last_seq[base] = seq
    return
  end
  if cmd == 6 or cmd == 7 then
    -- RIALLINEA (6) / ADOTTA POSIZIONE (7) sul cue selezionato nel Carver
    local n = anchor_command and anchor_command(cmd == 6 and "realign" or "adopt", math.floor(reaper.gmem_read(base + 2) + 0.5)) or 0
    if cmd == 7 and hsc_notify then hsc_notify(n > 0 and "Posizione del cue adottata" or "Cue non disponibile per l'adozione") end
    reaper.gmem_write(base + 3, seq)
    last_seq[base] = seq
    return
  end
  if cmd == 4 then
    -- il Carver chiede il punto per un cue: cursore di edit (o playhead se sta suonando)
    local pos = ((reaper.GetPlayState() & 1) == 1) and (reaper.GetPlayPosition2 or reaper.GetPlayPosition)() or reaper.GetCursorPosition()
    reaper.gmem_write(base + 70, pos)
    reaper.gmem_write(base + 3, seq)
    last_seq[base] = seq
    return
  end
  local cues = read_cues(base)
  local selected = -1
  local target = nil
  if cmd == 1 or cmd == 2 then
    local now = ((reaper.GetPlayState() & 1) == 1) and (reaper.GetPlayPosition2 or reaper.GetPlayPosition)() or reaper.GetCursorPosition()
    if cmd == 1 then
      for _, cue in ipairs(cues) do
        if cue.time < now - 0.001 then selected = cue.index; target = cue.time else break end
      end
    else
      for _, cue in ipairs(cues) do
        if cue.time > now + 0.001 then selected = cue.index; target = cue.time; break end
      end
    end
  elseif cmd == 3 then
    selected = math.floor(reaper.gmem_read(base + 2) + 0.5)
    for _, cue in ipairs(cues) do
      if cue.index == selected then target = cue.time; break end
    end
  end
  reaper.gmem_write(base + 2, selected)
  if target then seek(target) end
  reaper.gmem_write(base + 3, seq)
  last_seq[base] = seq
end

-- Indirizzi gmem dei Carver nel progetto: si ricalcolano ogni secondo (spostare un FX o
-- una traccia cambia l'indirizzo, che il plugin ricalcola da solo nella sua GUI).
local bases, carvers, last_scan = {}, {}, -1
-- Numeri unici (Carver 2.6.3+): blocchi da 76 celle da 8310000 (+72/+73 maschere dei cue rossi).
local SLOT_BASE, SLOT_STRIDE, SLOT_MAX = 8310000, 76, 900
-- Banca separata: 4 celle impacchettano 64 preset a 2 bit; +4 revisione, +5 heartbeat helper.
local PREF_BASE, PREF_STRIDE = 8379000, 6

local function is_carver(track, fx)
  local ok, name = reaper.TrackFX_GetFXName(track, fx, "")
  return ok and name and name:lower():find("harmonic space carver", 1, true) ~= nil
end

local function slot_param(track, fx)
  for p = reaper.TrackFX_GetNumParams(track, fx) - 1, 0, -1 do
    local _, pname = reaper.TrackFX_GetParamName(track, fx, p, "")
    if pname and pname:find("HSC Slot", 1, true) then
      return p, math.floor(reaper.TrackFX_GetParam(track, fx, p) + 0.5)
    end
  end
end

-- Indirizzo gmem e indirizzo delle maschere, come li calcola il Carver.
local function addresses(track_index, fx, slot)
  if slot and slot >= 1 and slot <= SLOT_MAX then
    local base = SLOT_BASE + slot * SLOT_STRIDE
    return base, base + 72
  end
  local base = BASE_START + ((track_index + 2) * TRACK_STRIDE) + (fx * FX_STRIDE)
  return base, (fx < 32) and (base - fx * FX_STRIDE + 4032 + fx * 2) or nil
end

-- Numeri unici. L'helper scrive SOLO nel progetto attivo (i progetti in sottofondo non risultano mai
-- modificati): i Carver in sottofondo tengono i loro numeri, e se un Carver del progetto attivo ne ha
-- uno gia' usato (o nessuno) prende il primo libero. Restituisce i Carver del progetto attivo.
local function assign_slots()
  local active = reaper.EnumProjects(-1)
  local all = {}
  local function scan_proj(proj, is_active)
    local function scan(track, idx)
      for fx = 0, reaper.TrackFX_GetCount(track) - 1 do
        if is_carver(track, fx) then
          local pidx, slot = slot_param(track, fx)
          all[#all + 1] = { track = track, idx = idx, fx = fx, pidx = pidx, slot = slot or 0, active = is_active }
        end
      end
    end
    scan(reaper.GetMasterTrack(proj), -1)
    for i = 0, reaper.CountTracks(proj) - 1 do scan(reaper.GetTrack(proj, i), i) end
  end
  local pi = 0
  while true do
    local proj = reaper.EnumProjects(pi)
    if not proj then break end
    if proj ~= active then scan_proj(proj, false) end
    pi = pi + 1
  end
  scan_proj(active, true)
  local used = {}
  for _, c in ipairs(all) do                -- prima i numeri dei progetti in sottofondo
    if not c.active and c.slot >= 1 and c.slot <= SLOT_MAX then used[c.slot] = true end
  end
  for _, c in ipairs(all) do                -- poi quelli del progetto attivo, se liberi
    if c.active then
      if c.pidx and c.slot >= 1 and c.slot <= SLOT_MAX and not used[c.slot] then used[c.slot] = true else c.need = true end
    end
  end
  local free = 1
  for _, c in ipairs(all) do
    if c.need and c.pidx then
      while used[free] do free = free + 1 end
      if free <= SLOT_MAX then
        reaper.TrackFX_SetParam(c.track, c.fx, c.pidx, free)
        c.slot = free; used[free] = true
      end
    end
  end
  local list = {}
  for _, c in ipairs(all) do if c.active then list[#list + 1] = c end end
  return list
end

-- Canali della traccia (0-based) su cui arriva segnale: ricezioni e tracce figlie del folder.
local function fed_channels(track)
  local fed = {}
  for r = 0, reaper.GetTrackNumSends(track, -1) - 1 do
    local src = math.floor(reaper.GetTrackSendInfo_Value(track, -1, r, "I_SRCCHAN"))
    if src >= 0 then
      local dst = math.floor(reaper.GetTrackSendInfo_Value(track, -1, r, "I_DSTCHAN"))
      local w = src >> 10
      local nch = (w == 0) and 2 or ((w == 1) and 1 or w * 2)
      local ch = dst & 1023
      if (dst & 1024) ~= 0 then nch = 1 end
      for k = 0, nch - 1 do fed[ch + k] = true end
    end
  end
  for i = 0, reaper.CountTracks(0) - 1 do
    local child = reaper.GetTrack(0, i)
    if reaper.GetParentTrack(child) == track and reaper.GetMediaTrackInfo_Value(child, "B_MAINSEND") == 1 then
      local offs = math.floor(reaper.GetMediaTrackInfo_Value(child, "C_MAINSEND_OFFS"))
      local nch = math.floor(reaper.GetMediaTrackInfo_Value(child, "C_MAINSEND_NCH"))
      if nch <= 0 then nch = math.floor(reaper.GetMediaTrackInfo_Value(child, "I_NCHAN")) end
      for k = 0, nch - 1 do fed[offs + k] = true end
    end
  end
  return fed
end

-- Per le fonti SC1-SC3 (pin di ingresso 2-3, 4-5, 6-7): pin collegati a un canale esistente
-- (bit 1) e almeno uno di quei canali alimentato (bit 2). Valore = 64 + somma(codice * 4^i).
local function route_value(track, fx)
  local nchan = math.floor(reaper.GetMediaTrackInfo_Value(track, "I_NCHAN"))
  local fed = fed_channels(track)
  local value = 64
  for i = 0, 2 do
    local mapped, fedok = false, false
    for pin = 2 + 2 * i, 3 + 2 * i do
      local lo = reaper.TrackFX_GetPinMappings(track, fx, 0, pin)
      for ch = 0, math.min(31, nchan - 1) do
        if (lo & (1 << ch)) ~= 0 then
          mapped = true
          if fed[ch] then fedok = true end
        end
      end
    end
    local code = (mapped and 1 or 0) + (fedok and 2 or 0)
    value = value + code * (4 ^ i)
  end
  return value
end

local voice_list = {}                 -- tracce voce di tutti i Carver (aggiornata da rescan)
local cue_prefs, cue_prefs_key, pref_slot_state = {}, nil, {}
local function rekey_cue_pref(old, new)
  if old == new or not cue_prefs[old] then return end
  cue_prefs[new], cue_prefs[old] = cue_prefs[old], nil
end
local function rescan()
  local out, list = {}, {}
  for _, c in ipairs(assign_slots()) do
    local slot = (c.pidx and c.slot >= 1) and c.slot or nil
    local base, mask = addresses(c.idx, c.fx, slot)
    if base >= 0 and base < SLOT_BASE + (SLOT_MAX + 1) * SLOT_STRIDE then
      out[#out + 1] = base
      list[#list + 1] = { base = base, mask = mask, slot = slot,
        pref_addr = slot and (PREF_BASE + slot * PREF_STRIDE) or nil,
        missing_mask = slot and (base + 74) or nil, track = c.track, fx = c.fx }
    end
  end
  bases, carvers = out, list
  local seen, vl = {}, {}
  for _, c in ipairs(carvers) do
    for _, t in ipairs(HSC.voice_tracks(c.track, c.fx)) do if not seen[t] then seen[t] = true; vl[#vl + 1] = t end end
  end
  voice_list = vl
  for _, c in ipairs(carvers) do
    if reaper.gmem_read(c.base + 69) == MAGIC then reaper.gmem_write(c.base + 71, route_value(c.track, c.fx)) end
  end
end

-- ================================================================
-- Un solo helper alla volta: l'ultimo avviato prende il posto dei precedenti.
-- ================================================================
local MY_ID = string.format("%.6f-%d", reaper.time_precise(), math.random(1, 1000000))
local function i_am_owner() return reaper.GetExtState("ZP_HSC", "owner") == MY_ID end

-- Messaggio non bloccante: OSARA se c'e', e un suggerimento vicino al mouse.
local tip_until = 0
local function notify(msg)
  if reaper.osara_outputMessage then reaper.osara_outputMessage(msg) end
  local x, y = reaper.GetMousePosition()
  reaper.TrackCtl_SetToolTip(msg, x + 14, y + 14, true)
  tip_until = reaper.time_precise() + 3
end
hsc_notify = notify

-- ================================================================
-- Marker #HSC: lettura, creazione (in lane 4), cancellazione
-- ================================================================
local MB = 3800                          -- casella comune dei comandi al Carver (vedi il JSFX)
local MARKER_COLOR = reaper.ColorToNative(36, 184, 212) | 0x1000000
local LOST_COLOR = reaper.ColorToNative(232, 64, 56) | 0x1000000
local MISSING_COLOR = reaper.ColorToNative(236, 169, 54) | 0x1000000
local HSC_LANE = 3                       -- lane 4 (REAPER le conta da 0): fuori dalle lane 1-2 del 17

local function read_cue_markers()
  local list, i = {}, 0
  while true do
    local retval, isrgn, pos, _, name, num, color = reaper.EnumProjectMarkers3(0, i)
    if retval == 0 then break end
    if HSC.is_cue_marker(name, isrgn) then list[#list + 1] = { pos = pos, num = num, name = name, color = color, idx = i } end
    i = i + 1
  end
  table.sort(list, function(a, b) return a.pos < b.pos end)
  return list
end

local function put_in_lane(enum_idx)
  if not (reaper.GetRegionOrMarker and reaper.SetRegionOrMarkerInfo_Value and reaper.GetRegionOrMarkerInfo_Value) then return end
  local entry = reaper.GetRegionOrMarker(0, enum_idx, "")
  if entry and reaper.GetRegionOrMarkerInfo_Value(0, entry, "I_LANENUMBER") ~= HSC_LANE then
    reaper.SetRegionOrMarkerInfo_Value(0, entry, "I_LANENUMBER", HSC_LANE)
  end
end

local function lane_sweep()
  for _, m in ipairs(read_cue_markers()) do put_in_lane(m.idx) end
end

-- Applica le modifiche ai marker. create = { tempo | {pos, from} }. Niente punti di undo: sono
-- correzioni automatiche (i cue li governa il Carver); un punto di undo qui incastrerebbe Ctrl+Z
-- (annulli, l'helper rimette, nuovo punto, e non torni mai piu' indietro).
-- Restituisce la mappa vecchio numero -> nuovo numero dei marker rimessi.
local function apply_marker_ops(create, delete)
  if #create == 0 and #delete == 0 then return {} end
  local moved = {}
  reaper.PreventUIRefresh(1)
  for _, num in ipairs(delete) do reaper.DeleteProjectMarker(0, num, false) end
  for _, c in ipairs(create) do
    local pos = type(c) == "table" and c.pos or c
    local num = reaper.AddProjectMarker2(0, false, pos, 0, HSC.NAME, -1, MARKER_COLOR)
    if type(c) == "table" and c.from and num and num >= 0 then moved[c.from] = num end
  end
  lane_sweep()
  reaper.PreventUIRefresh(-1)
  reaper.UpdateTimeline()
  return moved
end

local function cue_times(base)
  local list = {}
  for _, c in ipairs(read_cues(base)) do list[#list + 1] = c.time end
  return list
end

-- ================================================================
-- Ancore (definite qui perche' la sincronizzazione le rinumera)
-- ================================================================
local anchors, runtime = {}, {}
local function rekey_anchor(old, new)
  if old == new then return end
  anchors[new], anchors[old] = anchors[old], nil
  runtime[new], runtime[old] = runtime[old], nil
end

-- ================================================================
-- Sincronizzazione (ogni 0,25 s)
-- ================================================================
local synced, expected, pending, sync_key = nil, {}, nil, nil
local last_sync, last_mb_seen = -1, 0
local timing_sent, timing_bank = {}, nil
local last_prefs_tick = -1
local settle_until = 0                    -- dopo un cambio di progetto: attesa che i Carver scrivano i loro cue
HSC.SETTLE = 0.75
local save_anchors                        -- definita con le ancore

local function project_key()
  local proj, fn = reaper.EnumProjects(-1)
  return tostring(proj) .. "|" .. tostring(fn or "")
end

local function send_list(base, list, markers, timing_signature)
  local seq = math.floor(reaper.gmem_read(MB + 3) + 0.5) + 1
  reaper.gmem_write(MB + 10, #list)
  for i = 1, HSC.MAX do reaper.gmem_write(MB + 10 + i, list[i] or -1) end
  local bank = timing_bank and timing_bank(markers) or {}
  for i = 1, HSC.MAX do reaper.gmem_write(3919 + i, bank[i] or 13000) end
  reaper.gmem_write(3984, 905245)
  reaper.gmem_write(MB, base)
  reaper.gmem_write(MB + 1, 5)
  reaper.gmem_write(MB + 3, seq)
  pending = { base = base, seq = seq, t = reaper.time_precise(), list = list, timing_signature = timing_signature }
end

-- comando breve per un Carver (stessa casella di send_list; seq scritto per ultimo)
local function send_cmd(base, cmd, pos)
  local seq = math.floor(reaper.gmem_read(MB + 3) + 0.5) + 1
  reaper.gmem_write(MB, base); reaper.gmem_write(MB + 1, cmd); reaper.gmem_write(MB + 2, pos)
  reaper.gmem_write(MB + 3, seq)
  pending = { base = base, seq = seq, t = reaper.time_precise(), kind = "sel" }
end
local sel_last_cursor, sel_todo = nil, {}

local function alive_carvers()
  local out = {}
  for _, c in ipairs(carvers) do if reaper.gmem_read(c.base + 69) == MAGIC then out[#out + 1] = c end end
  return out
end

local function sync()
  local key = project_key()
  if key ~= sync_key then
    -- altro progetto (scheda o file): mai confrontare i suoi marker con i Carver del progetto di prima
    synced, expected, pending, sync_key = nil, {}, nil, key
    timing_sent = {}
    rescan(); last_scan = reaper.time_precise()
    settle_until = reaper.time_precise() + HSC.SETTLE
  end
  if reaper.time_precise() < settle_until then return end
  if pending then
    if math.floor(reaper.gmem_read(MB + 4) + 0.5) == pending.seq then
      if pending.kind ~= "sel" then expected[pending.base] = pending.list; timing_sent[pending.base] = pending.timing_signature end
      pending = nil
    elseif reaper.time_precise() - pending.t > 1.0 then
      pending = nil                       -- Carver fermo: si riprova al prossimo giro
    end
    return
  end
  -- la casella e' occupata da un'azione da tastiera in corso: si aspetta (al massimo 1 s)
  if math.floor(reaper.gmem_read(MB + 4) + 0.5) ~= math.floor(reaper.gmem_read(MB + 3) + 0.5)
     and reaper.time_precise() - last_mb_seen < 1.0 then return end
  last_mb_seen = reaper.time_precise()

  local list = alive_carvers()
  if #list == 0 then return end           -- senza Carver i marker non si toccano
  local markers = read_cue_markers()
  local changed_anchors = false

  if synced == nil then
    -- primo giro su questo progetto: comanda il Carver (mai cancellare cue da qui)
    local ops = HSC.first_sync(markers, cue_times(list[1].base))
    apply_marker_ops(ops.create, ops.delete)
    lane_sweep()
    markers = read_cue_markers()
    expected[list[1].base] = HSC.positions(markers)
  else
    -- lato marker: spostamenti accettati, cancellazioni rimesse, aggiunte tolte
    local ops = HSC.marker_side(synced, markers)
    for old, new in pairs(ops.rekey) do rekey_anchor(old, new); rekey_cue_pref(old, new); changed_anchors = true end
    if #ops.restore > 0 or #ops.delete > 0 then
      local moved = apply_marker_ops(ops.restore, ops.delete)
      for old, new in pairs(moved) do rekey_anchor(old, new); rekey_cue_pref(old, new); changed_anchors = true end
      notify(#ops.restore > 0
        and string.format("Cue rimessi sul righello: %d. I cue si tolgono dal Carver (ADD/REMOVE, CLEAR ALL).", #ops.restore)
        or "I cue si aggiungono dal Carver: marker #HSC aggiunto a mano tolto.")
      markers = read_cue_markers()
    end
    -- lato Carver: cue aggiunti o tolti con i pulsanti o i tasti
    for _, c in ipairs(list) do
      if expected[c.base] then
        local cs = HSC.carver_side(expected[c.base], cue_times(c.base), markers)
        if #cs.create > 0 or #cs.delete > 0 then
          apply_marker_ops(cs.create, cs.delete)
          markers = read_cue_markers()
          expected[c.base] = HSC.positions(markers)
        end
      end
    end
  end
  synced = {}
  for _, m in ipairs(markers) do synced[m.num] = m.pos end
  if changed_anchors and save_anchors then save_anchors() end

  -- ogni Carver riceve le posizioni dei marker (un Carver per giro mentre si aspetta l'ack)
  local target = HSC.positions(markers)
  local _, timing_signature = timing_bank(markers)
  for _, c in ipairs(list) do
    if not HSC.same(HSC.sorted(cue_times(c.base)), target) or timing_sent[c.base] ~= timing_signature then
      send_list(c.base, target, markers, timing_signature); return
    end
    expected[c.base] = target
  end

  -- marker #HSC cliccato in REAPER (trasporto fermo: il cursore va sul marker): il cue si seleziona anche
  -- nei Carver. Una volta per spostamento del cursore, cosi' una scelta fatta poi nel Carver non viene rimessa.
  if reaper.GetCursorPosition and (reaper.GetPlayState() & 1) == 0 then
    local cur = reaper.GetCursorPosition()
    if cur ~= sel_last_cursor then
      sel_last_cursor, sel_todo = cur, {}
      for _, m in ipairs(markers) do
        if math.abs(m.pos - cur) <= 0.0005 then
          for _, c in ipairs(list) do sel_todo[#sel_todo + 1] = { base = c.base, pos = m.pos } end
          break
        end
      end
    end
    if #sel_todo > 0 then local s = table.remove(sel_todo, 1); send_cmd(s.base, 7, s.pos) end
  else
    sel_last_cursor = nil
  end
end

-- ================================================================
-- Ancore nel progetto: stato, colori dei marker, maschere per i Carver
-- ================================================================
local anchors_key, voice_items_state = nil, -1
local cue_markers_cache, items_cache = {}, {}
local lost_count_said = 0

local function source_file(take)
  local src = reaper.GetMediaItemTake_Source(take)
  while src do
    local f = reaper.GetMediaSourceFileName(src, "") or ""
    if f ~= "" then return f end
    src = reaper.GetMediaSourceParent and reaper.GetMediaSourceParent(src) or nil
  end
  return ""
end

local function collect_voice_items()
  local items = {}
  local stale = false
  for _, t in ipairs(voice_list) do
    if track_valid(t) then
      local tn = reaper.GetMediaTrackInfo_Value(t, "IP_TRACKNUMBER")
      for i = 0, reaper.CountTrackMediaItems(t) - 1 do
        local item = reaper.GetTrackMediaItem(t, i)
        if item then
          local take = reaper.GetActiveTake(item)
          if take and reaper.GetMediaItemInfo_Value(item, "B_MUTE") == 0 and not reaper.TakeIsMIDI(take) then
            local f = source_file(take)
            if f ~= "" then
              local _, item_guid = reaper.GetSetMediaItemInfo_String(item, "GUID", "", false)
              items[#items + 1] = { guid = item_guid or "", file = f, track = tn,
                pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION"), len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH"),
                offs = reaper.GetMediaItemTakeInfo_Value(take, "D_STARTOFFS"),
                rate = math.max(0.0001, reaper.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE")) }
            end
          end
        end
      end
    else
      stale = true
    end
  end
  if stale then rescan() end
  return items
end

save_anchors = function()
  reaper.SetProjExtState(0, "ZP_HSC", "anchors", HSC.serialize(anchors))
end

local function deserialize_cue_prefs(text)
  local prefs = {}
  for raw_line in tostring(text or ""):gmatch("[^\n]+") do
    local line = raw_line:gsub("\r$", "")
    local id, pos, mode, ramp, hold = line:match("^(%-?%d+)\t([%-%d%.]+)\t([%-%d]+)\t([%d%.]+)\t([%d%.]+)$")
    if not id then id, pos, mode = line:match("^(%-?%d+)\t([%-%d%.]+)\t([%-%d]+)$") end
    if id then prefs[tonumber(id)] = { pos = tonumber(pos) or 0, mode = math.max(0, math.min(3, tonumber(mode) or 0)), ramp = tonumber(ramp), hold = tonumber(hold) } end
  end
  return prefs
end

local function serialize_cue_prefs(prefs)
  local keys, out = {}, {}
  for id in pairs(prefs) do keys[#keys + 1] = id end
  table.sort(keys)
  for _, id in ipairs(keys) do
    local p = prefs[id]
    out[#out + 1] = string.format("%d\t%.6f\t%d\t%d\t%d", id, p.pos or 0, math.max(0, math.min(3, math.floor((p.mode or 0) + 0.5))), p.ramp or 200, p.hold or 500)
  end
  return table.concat(out, "\n")
end

local function default_hold_mode(c)
  if not c or not c.track or not c.fx then return 0 end
  for p = 0, reaper.TrackFX_GetNumParams(c.track, c.fx) - 1 do
    local _, name = reaper.TrackFX_GetParamName(c.track, c.fx, p, "")
    if name and name:find("Cue Hold Mode", 1, true) then
      return math.max(0, math.min(3, math.floor(reaper.TrackFX_GetParam(c.track, c.fx, p) + 0.5)))
    end
  end
  return 0
end

local function default_cue_times(c)
  local ramp, hold = 200, 500
  if c and c.track and c.fx then
    for p = 0, reaper.TrackFX_GetNumParams(c.track, c.fx) - 1 do
      local _, name = reaper.TrackFX_GetParamName(c.track, c.fx, p, "")
      if name and name:find("Quick Return Ramp", 1, true) then ramp = reaper.TrackFX_GetParam(c.track, c.fx, p) end
      if name and name:find("Quick Return Open", 1, true) then hold = reaper.TrackFX_GetParam(c.track, c.fx, p) end
    end
  end
  return math.max(10, math.min(1200, math.floor(ramp + 0.5))), math.max(0, math.min(2000, math.floor(hold / 10 + 0.5) * 10))
end

local function load_cue_prefs(key)
  local _, text = reaper.GetProjExtState(0, "ZP_HSC", "cue_prefs")
  cue_prefs, cue_prefs_key, pref_slot_state = deserialize_cue_prefs(text), key, {}
end

local function save_cue_prefs()
  reaper.SetProjExtState(0, "ZP_HSC", "cue_prefs", serialize_cue_prefs(cue_prefs))
  if reaper.MarkProjectDirty then reaper.MarkProjectDirty(0) end
end

timing_bank = function(markers)
  local bank = {}
  for i, m in ipairs(markers) do
    if i > HSC.MAX then break end
    local p = cue_prefs[m.num] or {}
    bank[i] = (p.ramp or 200) + math.floor((p.hold or 500) / 10 + 0.5) * 2048
  end
  return bank, table.concat(bank, ",")
end

timing_command = function(payload)
  local key = project_key()
  if key ~= cue_prefs_key then load_cue_prefs(key) end
  local pos = math.floor(payload / 1048576) / 1000
  local packed = math.floor(payload + 0.5) % 1048576
  local ramp = math.max(10, math.min(1200, packed % 2048))
  local hold = math.max(0, math.min(2000, math.floor(packed / 2048) * 10))
  for _, m in ipairs(read_cue_markers()) do
    if math.abs(m.pos - pos) <= HSC.TOL or (synced and synced[m.num] and math.abs(synced[m.num] - pos) <= HSC.TOL) then
      local p = cue_prefs[m.num] or {mode = default_hold_mode(carvers[1])}
      p.pos, p.ramp, p.hold = m.pos, ramp, hold; cue_prefs[m.num] = p
      save_cue_prefs()
      return true
    end
  end
  return false -- cue appena aggiunto: riprovare dopo la sincronizzazione dei marker
end

-- Gira quando il progetto cambia (stato di REAPER), e comunque ogni 2 s.
local last_state, last_full = -1, -1
local function anchors_tick(force)
  local key = project_key()
  if key ~= anchors_key then
    local _, text = reaper.GetProjExtState(0, "ZP_HSC", "anchors")
    anchors, runtime, anchors_key, last_state = HSC.deserialize(text), {}, key, -1
    lane_sweep()
  end
  local state = reaper.GetProjectStateChangeCount(0)
  local now = reaper.time_precise()
  if not force and state == last_state and now - last_full < 2.0 then return end
  last_state, last_full = state, now
  local markers, items = read_cue_markers(), collect_voice_items()
  cue_markers_cache, items_cache = markers, items
  local dirty, lost, missing, present, lost_n = false, {}, {}, {}, 0
  for i, m in ipairs(markers) do
    present[m.num] = true
    local a, rt = anchors[m.num], runtime[m.num] or {}
    runtime[m.num] = rt
    local st, exp
    if not a then
      a = HSC.make_anchor(m.pos, items); anchors[m.num] = a; dirty = true
      exp = HSC.expected(a, items, m.pos); st = ((a.file or "") == "" and (a.guid or "") == "") and "free" or "ok"
    else
      if (a.file or "") == "" and (a.guid or "") == "" then -- cue libero: si aggancia appena ha una voce vicina
        local na = HSC.make_anchor(m.pos, items)
        if na.file ~= "" then a = na; anchors[m.num] = a; dirty = true end
      end
      exp = HSC.expected(a, items, m.pos)
      st = HSC.judge(a, m.pos, exp, rt.prev_pos, rt.prev_exp)
      if st == "lost" and not exp then st = "missing" end
      if st == "reanchor" then
        a = HSC.make_anchor(m.pos, items); anchors[m.num] = a; dirty = true
        exp = HSC.expected(a, items, m.pos); st = ((a.file or "") == "" and (a.guid or "") == "") and "free" or "ok"
      end
    end
    rt.prev_pos, rt.prev_exp, rt.status, rt.exp = m.pos, exp, st, exp
    lost[i] = (st == "lost")
    missing[i] = (st == "missing")
    if lost[i] then lost_n = lost_n + 1 end
    local want = lost[i] and LOST_COLOR or (missing[i] and MISSING_COLOR or MARKER_COLOR)
    if m.color ~= want then reaper.SetProjectMarker3(0, m.num, false, m.pos, 0, m.name, want) end
  end
  for k in pairs(anchors) do if not present[k] then anchors[k] = nil; runtime[k] = nil; dirty = true end end
  if dirty then save_anchors() end
  -- avviso forte ma non bloccante quando aumentano i cue fuori posto
  if lost_n > lost_count_said then
    notify(string.format("Cue fuori posto: %d. Scattano nel punto sbagliato finche' non li riallinei.", lost_n))
  end
  lost_count_said = lost_n
  local m1, m2 = HSC.masks(lost)
  local mm1, mm2 = HSC.masks(missing)
  for _, c in ipairs(carvers) do
    if c.mask then
      reaper.gmem_write(c.mask, m1); reaper.gmem_write(c.mask + 1, m2)
      if c.missing_mask then reaper.gmem_write(c.missing_mask, mm1); reaper.gmem_write(c.missing_mask + 1, mm2) end
    end
  end
end

-- Banca cue-specifica: il helper conserva il modo in ProjExtState per ID marker e lo pubblica
-- in quattro celle gmem per Carver. Il Carver ne salva una copia nel proprio stato JSFX per il render offline.
local function cue_pref_signature(markers)
  local ids = {}
  for i = 1, math.min(#markers, HSC.MAX) do ids[i] = tostring(markers[i].num) end
  return table.concat(ids, ",")
end

local function read_pref_bank(addr)
  local bank = {}
  for i = 1, 4 do bank[i] = math.floor(reaper.gmem_read(addr + i - 1) + 0.5) end
  return bank
end

local function same_pref_bank(a, b)
  if not a or not b then return false end
  for i = 1, 4 do if a[i] ~= b[i] then return false end end
  return true
end

local function pack_pref_bank(markers)
  local bank = { 0, 0, 0, 0 }
  for i = 1, math.min(#markers, HSC.MAX) do
    local p = cue_prefs[markers[i].num]
    local index = i - 1
    bank[math.floor(index / 16) + 1] = bank[math.floor(index / 16) + 1] + (p and p.mode or 0) * (4 ^ (index % 16))
  end
  return bank
end

local function publish_pref_bank(c, signature, bank, now)
  local addr = c.pref_addr
  if not addr then return end
  local revision = math.floor(reaper.gmem_read(addr + 4) + 0.5) + 1
  if revision < 1 or revision > 2000000000 then revision = 1 end
  for i = 1, 4 do reaper.gmem_write(addr + i - 1, bank[i]) end
  reaper.gmem_write(addr + 4, revision)
  reaper.gmem_write(addr + 5, now)
  pref_slot_state[c.base] = { signature = signature, packed = bank }
end

local function prefs_tick()
  if not reaper.GetProjExtState or not reaper.gmem_read or not reaper.gmem_write then return end
  local key = project_key()
  if key ~= cue_prefs_key then load_cue_prefs(key) end
  local markers = read_cue_markers()
  while #markers > HSC.MAX do table.remove(markers) end
  local signature, dirty, fallback = cue_pref_signature(markers), false, nil

  local present = {}
  for _, m in ipairs(markers) do present[m.num] = true end
  for _, m in ipairs(markers) do
    local p = cue_prefs[m.num]
    if not p then
      local old_id, old_pref
      for id, candidate in pairs(cue_prefs) do
        if not present[id] and math.abs((candidate.pos or -1000000) - m.pos) <= 0.08 then old_id, old_pref = id, candidate; break end
      end
      if old_pref then
        cue_prefs[m.num] = { pos = m.pos, mode = old_pref.mode, ramp = old_pref.ramp, hold = old_pref.hold }; cue_prefs[old_id] = nil
      else
        if fallback == nil then fallback = default_hold_mode(carvers[1]) end
        cue_prefs[m.num] = { pos = m.pos, mode = fallback }
      end
      dirty = true
    else
      p.mode = math.max(0, math.min(3, math.floor((p.mode or (fallback or 0)) + 0.5)))
      if math.abs((p.pos or m.pos) - m.pos) > 0.0005 then p.pos = m.pos; dirty = true end
    end
  end

  local default_ramp, default_hold
  for _, m in ipairs(markers) do
    local p = cue_prefs[m.num]
    if p.ramp == nil or p.hold == nil then
      if not default_ramp then default_ramp, default_hold = default_cue_times(carvers[1]) end
      p.ramp, p.hold = p.ramp or default_ramp, p.hold or default_hold; dirty = true
    end
  end

  local initialize = false
  for _, c in ipairs(carvers) do
    if c.pref_addr then
      local state = pref_slot_state[c.base]
      if not state or state.signature ~= signature then initialize = true end
    end
  end

  local adopted = false
  if not initialize then
    for _, c in ipairs(carvers) do
      if c.pref_addr then
        local state, current = pref_slot_state[c.base], read_pref_bank(c.pref_addr)
        if state and not same_pref_bank(current, state.packed) then
          for i, m in ipairs(markers) do
            local index = i - 1
            local part, shift = math.floor(index / 16) + 1, (index % 16) * 2
            local mode = math.floor(current[part] / (2 ^ shift)) % 4
            local p = cue_prefs[m.num]
            if p and p.mode ~= mode then p.mode = mode; p.pos = m.pos; dirty = true end
          end
          adopted = true
          break
        end
      end
    end
  end

  if dirty then save_cue_prefs() end
  local now = reaper.time_precise()
  if initialize or adopted then
    local bank = pack_pref_bank(markers)
    for _, c in ipairs(carvers) do if c.pref_addr then publish_pref_bank(c, signature, bank, now) end end
  else
    for _, c in ipairs(carvers) do
      if c.pref_addr then
        local state = pref_slot_state[c.base]
        if state then reaper.gmem_write(c.pref_addr + 5, now) end
      end
    end
  end
end

-- RIALLINEA (anche tutti) o ADOTTA POSIZIONE su un cue (indice in ordine di tempo).
-- Restituisce quanti cue ha toccato.
anchor_command = function(kind, index)
  anchors_tick(true)
  local targets = {}
  for i, m in ipairs(cue_markers_cache) do
    local rt = runtime[m.num]
    if (index == nil or index == i - 1) and rt and
      (rt.status == "lost" or (kind == "adopt" and rt.status == "missing")) then targets[#targets + 1] = m end
  end
  if #targets == 0 then return 0 end
  local done = 0
  reaper.Undo_BeginBlock2(0)
  for _, m in ipairs(targets) do
    local rt = runtime[m.num]
    if kind == "realign" and rt.exp then
      reaper.SetProjectMarker3(0, m.num, false, rt.exp, 0, m.name, MARKER_COLOR)
      rt.prev_pos = rt.exp; done = done + 1
    elseif kind == "adopt" then
      anchors[m.num] = HSC.make_anchor(m.pos, items_cache); runtime[m.num] = nil; done = done + 1
    end
  end
  save_anchors()
  reaper.UpdateTimeline()
  reaper.Undo_EndBlock2(0, kind == "realign" and "ZP HSC: riallinea cue" or "ZP HSC: adotta posizione cue", -1)
  anchors_tick(true)
  return done
end

-- Richieste dalle azioni da tastiera (ExtState ZP_HSC/req = "realign_all|seq").
-- La richiesta si cancella dopo l'uso; una richiesta trovata all'avvio e' vecchia e si ignora.
local function serve_requests()
  local req = reaper.GetExtState("ZP_HSC", "req")
  if req == "" then return end
  reaper.DeleteExtState("ZP_HSC", "req", false)
  local what, seq = req:match("^([%w_]+)|(.+)$")
  if what == "realign_all" then
    local n = anchor_command("realign", nil)
    reaper.SetExtState("ZP_HSC", "rep", seq .. "|" .. n, false)
  end
end

local dir_hb, dir_prev_n, last_dir_tick = 0, 0, nil
local function serve_telemetry_dir()
  if not reaper or not reaper.gmem_write or not reaper.CountTracks or not reaper.GetTrack then return end
  local n_raw = reaper.CountTracks(0) or 0
  local n = math.max(0, math.min(TeleDir.DIR_MAX, math.floor(n_raw + 0.5)))
  local tracks, idx_map = {}, {}
  for i = 0, n - 1 do
    local tr = reaper.GetTrack(0, i)
    tracks[i] = tr
    if tr then idx_map[tr] = i end
  end
  for i = 0, n - 1 do
    local tr = tracks[i]
    local d = TeleDir.GMEM_DIR_BASE + i * TeleDir.DIR_STRIDE
    if tr then
      local tr_name, tr_role = "", ""
      if reaper.GetSetMediaTrackInfo_String then
        local _, nm = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
        local _, rl = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ZP_CHAIN_ROLE", "", false)
        tr_name = nm or ""
        tr_role = rl or ""
      end
      local mute = reaper.GetMediaTrackInfo_Value and (reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") or 0) or 0
      local solo = reaper.GetMediaTrackInfo_Value and (reaper.GetMediaTrackInfo_Value(tr, "I_SOLO") or 0) or 0
      local fdep = reaper.GetMediaTrackInfo_Value and (reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") or 0) or 0
      local flags = 1
      if mute >= 0.5 then flags = flags + 2 end
      if solo >= 0.5 then flags = flags + 4 end
      if fdep > 0 then flags = flags + 8 end
      if tr_role == "VO_BUS" then flags = flags + 16 end
      if tr_role == "MUSIC_BUS" then flags = flags + 32 end
      local parent_tr = reaper.GetParentTrack and reaper.GetParentTrack(tr) or nil
      local parent_idx = (parent_tr and idx_map[parent_tr]) or -1
      local len, p0, p1, p2, p3, p4 = TeleDir.pack_name(tr_name)
      reaper.gmem_write(d + 0, flags)
      reaper.gmem_write(d + 1, parent_idx)
      reaper.gmem_write(d + 2, len)
      reaper.gmem_write(d + 3, p0)
      reaper.gmem_write(d + 4, p1)
      reaper.gmem_write(d + 5, p2)
      reaper.gmem_write(d + 6, p3)
      reaper.gmem_write(d + 7, p4)
    else
      reaper.gmem_write(d + 0, 0)
    end
  end
  for i = n, math.min(TeleDir.DIR_MAX - 1, dir_prev_n - 1) do
    reaper.gmem_write(TeleDir.GMEM_DIR_BASE + i * TeleDir.DIR_STRIDE, 0)
  end
  dir_prev_n = n
  local now_t = reaper.time_precise and reaper.time_precise() or 0
  dir_hb = (dir_hb % 1000000000) + 1
  reaper.gmem_write(TeleDir.GMEM_DIR_COUNT, n)
  reaper.gmem_write(TeleDir.GMEM_DIR_TIME, now_t)
  reaper.gmem_write(TeleDir.GMEM_DIR_HB, dir_hb)
end

local function serve_telemetry_cmd()
  if not reaper or not reaper.gmem_read or not reaper.gmem_write then return end
  local req_seq = math.floor((reaper.gmem_read(TeleDir.GMEM_CMD_REQ) or 0) + 0.5)
  local ack_seq = math.floor((reaper.gmem_read(TeleDir.GMEM_CMD_ACK) or 0) + 0.5)
  if req_seq > 0 and req_seq ~= ack_seq then
    local tr_idx = math.floor((reaper.gmem_read(TeleDir.GMEM_CMD_TR) or -99) + 0.5)
    local fx_idx = math.floor((reaper.gmem_read(TeleDir.GMEM_CMD_FX) or -1) + 0.5)
    local tr = nil
    if tr_idx == -1 and reaper.GetMasterTrack then
      tr = reaper.GetMasterTrack(0)
    elseif tr_idx >= 0 and reaper.GetTrack then
      tr = reaper.GetTrack(0, tr_idx)
    end
    local status = 2
    if tr and reaper.TrackFX_GetCount and reaper.TrackFX_Show then
      local cnt = reaper.TrackFX_GetCount(tr) or 0
      if fx_idx >= 0 and fx_idx < cnt then
        reaper.TrackFX_Show(tr, fx_idx, 3)
        status = 1
      end
    end
    reaper.gmem_write(TeleDir.GMEM_CMD_STAT, status)
    reaper.gmem_write(TeleDir.GMEM_CMD_ACK, req_seq)
  end
end

local bridge_tick = 0
local function serve_bridge()
  if not reaper or not reaper.gmem_write then return end
  serve_telemetry_cmd()
  local lang_str = reaper.GetExtState and reaper.GetExtState("ZP_STUDIO_SUITE", "lingua") or ""
  local lang_val = (lang_str == "en") and 1 or 0
  reaper.gmem_write(Bridge.GMEM_LANG, lang_val)

  bridge_tick = ((bridge_tick or 0) + 1) % 1000000000
  reaper.gmem_write(Bridge.GMEM_ALIVE, bridge_tick)

  local req_seq = math.floor(reaper.gmem_read(Bridge.GMEM_REQ_SEQ) + 0.5)
  local ack_seq = math.floor(reaper.gmem_read(Bridge.GMEM_ACK_SEQ) + 0.5)
  if req_seq > 0 and req_seq ~= ack_seq then
    local plugin_num = math.floor(reaper.gmem_read(Bridge.GMEM_REQ_PLUGIN) + 0.5)
    local res_path = reaper.GetResourcePath and reaper.GetResourcePath() or ""
    if plugin_num == 101 or plugin_num == 102 or plugin_num == 103 then
      -- 101 = ZP De-Breath Live -> 41_ZP_DeBreath.lua
      -- 102 = ZP Audition Noise Monitor -> 42_ZP_Monitor_Tally.lua (spia persistente ascolto simulato)
      -- 103 = ZP BrownSlope Prism -> 44_ZP_Prism_Carica_Riferimento.lua (carica file audio di riferimento)
      local sep = package.config:sub(1, 1)
      local target_name = (plugin_num == 103) and "44_ZP_Prism_Carica_Riferimento.lua"
        or ((plugin_num == 102) and "42_ZP_Monitor_Tally.lua" or "41_ZP_DeBreath.lua")
      local lua_path = res_path .. sep .. "Scripts" .. sep .. "ZP Suite" .. sep .. "ZP Studio Suite" .. sep .. target_name
      local f = io.open(lua_path, "r")
      local status = 2
      if f then
        f:close()
        local cmd_id = reaper.AddRemoveReaScript(true, 0, lua_path, true)
        if cmd_id and cmd_id > 0 then
          reaper.Main_OnCommand(cmd_id, 0)
          status = 1
        end
      end
      reaper.gmem_write(Bridge.GMEM_ACK_STATUS, status)
      reaper.gmem_write(Bridge.GMEM_ACK_SEQ, req_seq)
    else
      local info = debug.getinfo(1, "S")
      local script_src = info and info.source or ""
      local url = Bridge.resolve_url(plugin_num, lang_str, res_path, script_src)
      Bridge.open_url(url)
      local status = (url == Bridge.FALLBACK_URL) and 2 or 1
      reaper.gmem_write(Bridge.GMEM_ACK_STATUS, status)
      reaper.gmem_write(Bridge.GMEM_ACK_SEQ, req_seq)
    end
  end
end

local last_scan_proj, last_scan_ntrk = nil, -1
local function run()
  if not i_am_owner() then return end     -- un helper piu' nuovo ha preso il posto: questo si ferma
  serve_bridge()
  local now = reaper.time_precise()
  local cur_proj = reaper.EnumProjects and reaper.EnumProjects(-1) or nil
  local cur_ntrk = reaper.CountTracks and reaper.CountTracks(0) or -1
  if not last_dir_tick or (now - last_dir_tick >= 0.5) then serve_telemetry_dir(); last_dir_tick = now end
  if (now - last_scan >= 1.0) or cur_proj ~= last_scan_proj or cur_ntrk ~= last_scan_ntrk then
    rescan(); last_scan = now; last_scan_proj = cur_proj; last_scan_ntrk = cur_ntrk
  end
  for _, base in ipairs(bases) do handle(base) end
  if now - last_prefs_tick >= 0.05 then prefs_tick(); last_prefs_tick = now end
  if now - last_sync >= 0.25 then anchors_tick(); sync(); serve_requests(); last_sync = now end
  if tip_until > 0 and now > tip_until then reaper.TrackCtl_SetToolTip("", 0, 0, true); tip_until = 0 end
  reaper.defer(run)
end

reaper.SetExtState("ZP_HSC", "owner", MY_ID, false)
reaper.DeleteExtState("ZP_HSC", "req", false)   -- richieste rimaste da prima: vecchie
-- simulazione fuori REAPER (test): espone i passi senza avviare il ciclo
if HSC_SYNC_SIM then return { sync = sync, rescan = rescan, anchors_tick = anchors_tick, anchor_command = anchor_command, serve_requests = serve_requests, bridge = Bridge, serve_bridge = serve_bridge, tele_dir = TeleDir, serve_telemetry_dir = serve_telemetry_dir, serve_telemetry_cmd = serve_telemetry_cmd, run_once = function() local d = reaper.defer; reaper.defer = function() end; run(); reaper.defer = d end, id = MY_ID } end
run()
