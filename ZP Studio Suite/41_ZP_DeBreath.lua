-- @description ZP De-Breath (Gestione Respiri non distruttiva su Take Volume Envelope)
-- @version 1.1.8
-- @author ZP Suite by Paolo Balestri
-- @license GPL-3.0-or-later
-- @about
--   IT. Gestione respiri e pause offline non distruttiva su Take Volume Envelope di REAPER, con supporto multi-item
--   unificato (seleziona 1 o N item: li analizza e gestisce come un'unica lista continua in timeline).
--   Dual-mode: guidata da trascrizione parola-per-parola (.zpwords.json di ZP Speech / Whisper) oppure acustica
--   con riduzione fino a -60 dB, Head-Guard (10-200 ms), Tail-Guard (20-250 ms), fade S-curve (30-300 ms) live
--   e correzione chirurgica su Razor Edit / Time Selection (Riapri 0 dB / Chiudi selezione a 4 punti).
--   EN. Non-destructive multi-item offline breath & pause manager writing live S-curve Take Volume Envelopes.
-- @changelog
--   1.1.8: '2 · AGGIORNA ENVELOPE' rianalizza e ricalcola l'elenco zone prima di riscrivere l'envelope; applicazione preset ricalcola sempre le zone; firma selezione include posizione/durata/offset/rate e fix conteggio cache parziale.
--   1.1.7: Filtro passa-alto sidechain 2° ordine a 110 Hz solo sul detector (elimina colpi d'aria/subsonici < 100 Hz che ritardavano l'inizio del taglio di ~90 ms), soglia ZCR minima su soft_voiced_in_word e cache promossa a ZPB3 (auto-rianalisi).
--   1.1.6: Pulsante 'ONDA: ORIGINALE / CON ENV' (tasto O): spegne o riaccende la preferenza di REAPER che scala
--     la forma d'onda con gli envelope del take, per vedere che cosa e' stato abbassato (serve SWS).
--   1.1.5: Il pulsante 'TRASCRIVI' ora invoca direttamente ZP Speech (zp-speech --format json) in background
--     per generare il sidecar parola-per-parola (.zpwords.json) accanto al WAV e attivare la vera modalita' GUIDATA
--     (ricaricando automaticamente l'analisi al termine); aggiunta protezione doppie consonanti italiane (min 150 ms
--     e guardia intra-parola anche in mezzo alla frase) in modalita' ACUSTICA.
--   1.1.4: Diviso il controllo Razor/Time Selection in due pulsanti affiancati: 'RIAPRI RAZOR (0 dB)' e
--     'CHIUDI RAZOR' (che inserisce i 4 punti S-curve sulla Take Volume Envelope con l'attenuazione e la rampa correnti).
--   1.1.3: Rimosso toggle 'SOLO TIME SEL' dalla plancia; potenziato 'RIAPRI ZONA (0 dB)' con supporto prioritario
--     a Razor Edit (seleziona solo un pezzetto di item senza toccare la Time Selection globale) e fallback su Time Selection,
--     spianando a 0.0 dB anche eventuali punti finiti sopra lo zero con raccordi morbidi da 15 ms.
--   1.1.2: Scelta preset coerente al 100%: con uno o piu' item selezionati applica sempre subito il preset completo
--     (auto-analizzando eventuali item mancanti); riconoscimento automatico del preset gia' applicato sull'item selezionato;
--     lettura fresca dal file esterno ZP_DeBreath_Presets.ini prima di ogni salvataggio/eliminazione e conferma esplicita su Elimina preset.
--   1.1.1: Risoluzione 1 ms su Fade S-curve, Tail-Guard e Head-Guard (con Shift+drag per regolazione fine);
--     risolto bug di sfasamento indice in gfx.showmenu (le intestazioni '#' contano nell'indice REAPER) che impediva
--     l'applicazione dei preset utente; salvataggio preset su singola riga in ExtState + copia di sicurezza dedicata
--     in ZP_DeBreath_Presets.ini nella cartella risorse REAPER (immune a riavvii e aggiornamenti script/ReaPack).
--   1.1: Avvio immediato (prima verniciatura UI non bloccata dal caricamento cache/selezione) e cache in memoria
--     per preset utente e stato selezione (zero rallentamenti anche con decine di item); aggiornamento batch multi-item
--     con auto-analisi degli item mancanti, scrittura cache una sola volta per WAV e PreventUIRefresh;
--     elenco preset cliccabile nella finestra Salva con conferma esplicita prima di sovrascrivere;
--     stato per-item (APPLICATO / AGGIORNA / APPLICA), Riprendi settaggi da questo item e guardia intra-parola su geminate/finali sussurrate.
--   0.4.1: Risolto bug critico su item tagliati da WAV lunghi (CreateTakeAudioAccessor restituiva zeri fuori dai bordi
--     dell'item salvandoli in cache come silenzio): nuova cache sparsa ZPB2 indicizzata per frame reale; aggiunta scrollbar
--     laterale trascinabile + contatore lista e fix etichetta Head-Guard.
--   0.4.0: Riduzione respiri estesa a 0..-60 dB; nuovo slider Head-Guard (guardia attacco parola 10-200 ms) live;
--     correzione chirurgica su Time Selection ('Riapri zona 0 dB' + toggle 'Solo Time Sel' per ritoccare un tratto senza toccare il resto).
--   0.3.0: Supporto multi-item unificato in una sola lista con tempi di timeline; Tail-Guard esteso a 250 ms
--     e Fade S-curve esteso a 300 ms; colori UI allineati all'automazione Take Volume (rosso/magenta);
--     aggiornamento live dell'envelope durante il drag e scalatura diretta di envelope gia' esistenti.
--   0.2.0: Fusione pause+respiri, Gate Pause, fade asimmetrici S-curve (shape=5) e handoff da ZP De-Breath Live.
--   0.1.0: Prima beta nella ZP Studio Suite 2.7.0.
-- @provides
--   [nomain] ZP_DeBreath.lua

local SEP = package.config:sub(1, 1)
local SCRIPT_DIR = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")

-- Zoom proporzionale ZP_GfxScale (finestra base 720x612)
local gfx = gfx
do
  local ch = loadfile(SCRIPT_DIR .. SEP .. "ZP_GfxScale.lua")
  if ch then
    ZP_GFX_SCALE_FN = function(w, h) return math.max(0.65, math.min(2.6, math.min(w / 720, h / 612))) end
    gfx = ch().wrap(gfx)
  end
end

local DB = assert(dofile(SCRIPT_DIR .. SEP .. "ZP_DeBreath.lua"), "ZP_DeBreath.lua non trovato")
local ZP_UI_OK, ZP_UI = pcall(dofile, SCRIPT_DIR .. SEP .. "ZP_UI.lua")
if not ZP_UI_OK then ZP_UI = nil end
local MONT_OK, MONT = pcall(dofile, SCRIPT_DIR .. SEP .. "ZP_Montaggio.lua")
if not MONT_OK then MONT = nil end

local r = reaper
if not r then return end

---------------------------------------------------------------------------
-- STATO APPLICAZIONE (multi-item unificato)
---------------------------------------------------------------------------
local S = {
  items = {},           -- array di { item, take, guid, name, pos, len, offs, rate, wav_path, frames, words, words_src, breaths, info }
  wav_cache = {},       -- cache in memoria per wav_path: frame_map ZPB3
  words_cache = {},     -- cache in memoria per wav_path: { words = ..., src = ... }
  user_presets_cache = nil, -- cache in memoria dei preset utente (evita GetExtState a 30 fps)
  app_state_cache = "none",
  app_state_key = "",
  env_rev = 0,
  has_razor = false,
  boot_pending = true,
  boot_from_live = false,
  sel_sig = "",         -- firma dei GUID selezionati
  header_label = "Nessun item selezionato",
  analyzed = false,
  recompute_sig = "",

  -- Lista unificata di tutti i respiri/pause di tutti gli item selezionati
  -- Ogni voce: { entry = <ref item_entry>, idx_in_item = k, tl_s = pos+s, b = <ref breath> }
  all_breaths = {},

  -- Parametri utente
  mode = "auto",        -- "auto" | "guided" | "blind"
  gate_pauses = true,   -- abbassa anche le pause silenziose lunghe insieme ai respiri
  live_env = true,      -- aggiorna la Take Volume Envelope in tempo reale mentre muovi gli slider
  only_time_sel = false,-- se true, applica/aggiorna SOLO dentro la Time Selection attiva
  env_applied = false,  -- true dopo aver applicato l'envelope su questa selezione
  reduction_db = -14.0, -- 0 .. -60 dB (colore rosso/magenta come Take Volume Envelope!)
  sensitivity = 60,     -- 0 .. 100 %
  fade_ms = 100,        -- 30 .. 300 ms (S-curve morbido ben visibile)
  tail_guard_ms = 65,   -- 20 .. 250 ms (guardia fine parola)
  head_guard_ms = 35,   -- 10 .. 200 ms (guardia attacco parola)

  -- UI
  status = "Seleziona uno o piu' item voce in timeline e premi Analizza.",
  scroll = 0,
  sel_idx = 0,
  help_open = false,
  help_shortcuts = nil,
  last_cap = 0,
  drag_id = 0,
  last_poll = 0,
  preview_stop_at = nil,
}

---------------------------------------------------------------------------
-- PERSISTENZA IMPOSTAZIONI UTENTE + FIRMA APPLICAZIONE PER SINGOLO ITEM
---------------------------------------------------------------------------
local EXT_PREFS = "ZP_DEBREATH_PREFS"
local ITEM_SIG_KEY = "P_EXT:ZP_DEBREATH_SIG"

local function current_settings_sig()
  return string.format("%s|%d|%.1f|%d|%d|%d|%d",
    tostring(S.mode or "auto"),
    S.gate_pauses and 1 or 0,
    S.reduction_db or -14.0,
    math.floor((S.sensitivity or 60) + 0.5),
    math.floor((S.fade_ms or 100) + 0.5),
    math.floor((S.tail_guard_ms or 65) + 0.5),
    math.floor((S.head_guard_ms or 35) + 0.5)
  )
end

local function save_user_prefs()
  r.SetExtState(EXT_PREFS, "mode", tostring(S.mode or "auto"), true)
  r.SetExtState(EXT_PREFS, "gate_pauses", S.gate_pauses and "1" or "0", true)
  r.SetExtState(EXT_PREFS, "reduction_db", string.format("%.1f", S.reduction_db or -14.0), true)
  r.SetExtState(EXT_PREFS, "sensitivity", tostring(math.floor((S.sensitivity or 60) + 0.5)), true)
  r.SetExtState(EXT_PREFS, "fade_ms", tostring(math.floor((S.fade_ms or 100) + 0.5)), true)
  r.SetExtState(EXT_PREFS, "tail_guard_ms", tostring(math.floor((S.tail_guard_ms or 65) + 0.5)), true)
  r.SetExtState(EXT_PREFS, "head_guard_ms", tostring(math.floor((S.head_guard_ms or 35) + 0.5)), true)
  r.SetExtState(EXT_PREFS, "only_time_sel", S.only_time_sel and "1" or "0", true)
end

local function load_user_prefs()
  local m = r.GetExtState(EXT_PREFS, "mode")
  if m == "auto" or m == "guided" or m == "blind" then S.mode = m end
  local gp = r.GetExtState(EXT_PREFS, "gate_pauses")
  if gp == "0" or gp == "1" then S.gate_pauses = (gp == "1") end
  local rd = tonumber(r.GetExtState(EXT_PREFS, "reduction_db"))
  if rd and rd >= -60 and rd <= 0 then S.reduction_db = rd end
  local sn = tonumber(r.GetExtState(EXT_PREFS, "sensitivity"))
  if sn and sn >= 0 and sn <= 100 then S.sensitivity = math.floor(sn + 0.5) end
  local fm = tonumber(r.GetExtState(EXT_PREFS, "fade_ms"))
  if fm and fm >= 30 and fm <= 300 then S.fade_ms = math.floor(fm + 0.5) end
  local tg = tonumber(r.GetExtState(EXT_PREFS, "tail_guard_ms"))
  if tg and tg >= 20 and tg <= 250 then S.tail_guard_ms = math.floor(tg + 0.5) end
  local hg = tonumber(r.GetExtState(EXT_PREFS, "head_guard_ms"))
  if hg and hg >= 10 and hg <= 200 then S.head_guard_ms = math.floor(hg + 0.5) end
  -- Toggle 'SOLO TIME SEL' rimosso dalla plancia in v1.1.3: resta sempre false
  S.only_time_sel = false
end

local function get_item_applied_sig(item)
  if not item or not r.ValidatePtr(item, "MediaItem*") then return "" end
  local ok, val = r.GetSetMediaItemInfo_String(item, ITEM_SIG_KEY, "", false)
  return (ok and val) or ""
end

local function set_item_applied_sig(item, sig)
  if not item or not r.ValidatePtr(item, "MediaItem*") then return end
  r.GetSetMediaItemInfo_String(item, ITEM_SIG_KEY, tostring(sig or ""), true)
end

-- Restituisce lo stato della selezione rispetto ai settaggi attuali:
--   "none"     -> nessun item selezionato
--   "synced"   -> tutti gli item selezionati hanno GIA' ricevuto questi esatti settaggi
--   "outdated" -> almeno un item ha un'envelope precedente con settaggi DIVERSI
--   "new"      -> item nuovo/non ancora processato
local function selection_apply_state(force)
  if #S.items == 0 then
    S.app_state_cache = "none"
    S.app_state_key = ""
    return "none"
  end
  local cur = current_settings_sig()
  local key = S.sel_sig .. "#" .. cur .. "#" .. tostring(S.env_rev)
  if not force and S.app_state_key == key then
    return S.app_state_cache
  end
  local all_synced = true
  local any_prev = false
  for _, e in ipairs(S.items) do
    local sig = get_item_applied_sig(e.item)
    local env = (e.take and r.ValidatePtr(e.take, "MediaItem_Take*")) and r.GetTakeEnvelopeByName(e.take, "Volume") or nil
    local has_pts = env and (r.CountEnvelopePoints(env) >= 2)
    if sig ~= "" then any_prev = true end
    if sig ~= cur or not has_pts then
      all_synced = false
    end
  end
  local res = all_synced and "synced" or (any_prev and "outdated" or "new")
  S.app_state_cache = res
  S.app_state_key = key
  return res
end

-- Applica una firma parametri ("mode|gate|red|sens|fade|tail|head") agli slider attuali
local function apply_settings_sig(sig, label)
  if not sig or sig == "" then return false end
  local m, gp, rd, sn, fm, tg, hg = sig:match("^([^|]+)|(%d+)|([%-%.%d]+)|(%d+)|(%d+)|(%d+)|(%d+)$")
  if not m then return false end
  if m == "auto" or m == "guided" or m == "blind" then S.mode = m end
  S.gate_pauses   = (gp == "1")
  S.reduction_db  = math.max(-60, math.min(0, tonumber(rd) or S.reduction_db))
  S.sensitivity   = math.max(0, math.min(100, tonumber(sn) or S.sensitivity))
  S.fade_ms       = math.max(30, math.min(300, tonumber(fm) or S.fade_ms))
  S.tail_guard_ms = math.max(20, math.min(250, tonumber(tg) or S.tail_guard_ms))
  S.head_guard_ms = math.max(10, math.min(200, tonumber(hg) or S.head_guard_ms))
  save_user_prefs()
  if label then S.active_preset = label end
  return true
end

-- Preset utente persistenti (salvati in ExtState come righe "nome=sig")
local FACTORY_PRESETS = {
  { name = "Naturale -8",  sig = "auto|1|-8.0|55|130|90|40" },
  { name = "Spot -14",     sig = "auto|1|-14.0|60|100|65|35" },
  { name = "Pulizia -24",  sig = "auto|1|-24.0|65|85|45|30" },
}

local function user_presets_file_path()
  if r and r.GetResourcePath then
    return r.GetResourcePath() .. SEP .. "ZP_DeBreath_Presets.ini"
  end
  return nil
end

local function parse_presets_blob(raw, list, seen)
  if not raw or raw == "" then return end
  -- Supporta sia il nuovo formato singola riga (separatore ";;") sia il vecchio formato multiriga ("\n")
  local norm = raw:gsub(";;", "\n")
  for line in (norm .. "\n"):gmatch("([^\n]*)\n") do
    local name, sig = line:match("^([^=]+)=(.+)$")
    if name and sig then
      local clean = name:gsub("^%s+", ""):gsub("%s+$", "")
      local key = clean:lower()
      if clean ~= "" and not seen[key] then
        seen[key] = true
        list[#list + 1] = { name = clean, sig = sig }
      end
    end
  end
end

local function load_user_presets(force_reload)
  if not force_reload and S.user_presets_cache ~= nil then return S.user_presets_cache end
  local list, seen = {}, {}
  -- 1) File esterno dedicato nella cartella risorse REAPER (fuori da Scripts/ZP Suite/, sopravvive a ogni aggiornamento)
  local fp = user_presets_file_path()
  local file_exists = false
  if fp then
    local f = io.open(fp, "rb")
    if f then
      file_exists = true
      local data = f:read("*a")
      f:close()
      parse_presets_blob(data, list, seen)
    end
  end
  -- 2) Fusione con ExtState (migrazione trasparente se il file esterno non esiste ancora o contiene voci non migrate)
  if not file_exists or #list == 0 then
    local raw = r.GetExtState(EXT_PREFS, "user_presets") or ""
    parse_presets_blob(raw, list, seen)
  end
  S.user_presets_cache = list
  return list
end

local function save_user_presets(list)
  local lines = {}
  local norm = {}
  for _, p in ipairs(list or {}) do
    local clean = tostring(p.name or ""):gsub("[;=\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if clean ~= "" and p.sig and p.sig ~= "" then
      lines[#lines + 1] = clean .. "=" .. p.sig
      norm[#norm + 1] = { name = clean, sig = p.sig }
    end
  end
  S.user_presets_cache = norm
  -- Salvataggio su SINGOLA RIGA in ExtState (reaper-extstate.ini tronca ai newline al riavvio!)
  r.SetExtState(EXT_PREFS, "user_presets", table.concat(lines, ";;"), true)
  -- Copia di sicurezza dedicata fuori dalla cartella degli script
  local fp = user_presets_file_path()
  if fp then
    local f = io.open(fp, "wb")
    if f then
      f:write(table.concat(lines, "\n"))
      if #lines > 0 then f:write("\n") end
      f:close()
    end
  end
end

local function upsert_user_preset(name, sig)
  local clean = tostring(name or ""):gsub("[;=\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 40)
  if clean == "" then return false end
  local list = load_user_presets(true)
  local found = false
  for _, p in ipairs(list) do
    if p.name:lower() == clean:lower() then
      p.name = clean; p.sig = sig; found = true; break
    end
  end
  if not found then list[#list + 1] = { name = clean, sig = sig } end
  save_user_presets(list)
  S.active_preset = clean
  S.last_user_preset = clean
  S.status = (found and "Preset sovrascritto: «" or "Preset salvato: «") .. clean .. "»"
  return true
end

local function find_user_preset_by_name(name)
  local clean = tostring(name or ""):gsub("[;=\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 40)
  if clean == "" then return nil, "" end
  for _, p in ipairs(load_user_presets(true)) do
    if p.name:lower() == clean:lower() then return p, clean end
  end
  return nil, clean
end

local function request_save_preset(name)
  local existing, clean = find_user_preset_by_name(name)
  if clean == "" then return end
  if existing and ZP_UI and ZP_UI.draw_confirm_modal then
    local sig_now = current_settings_sig()
    S.confirm_modal = {
      title    = "ZP De-Breath — Conferma sovrascrittura",
      subtitle = "Il preset «" .. existing.name .. "» esiste già. Sovrascrivo con i settaggi attuali?",
      rows     = {
        { left = "Preset esistente:", right = existing.name },
        { left = "Riduzione / Sensibilità:", right = string.format("%.1f dB  ·  %d%%", S.reduction_db, math.floor(S.sensitivity + 0.5)) },
        { left = "Fade / Tail / Head:", right = string.format("%d ms  ·  %d ms  ·  %d ms", math.floor(S.fade_ms + 0.5), math.floor(S.tail_guard_ms + 0.5), math.floor(S.head_guard_ms + 0.5)) },
      },
      buttons  = {
        { id = "cancel", label = "Annulla" },
        { id = "ok",     label = "Sovrascrivi", style = "green" },
      },
      on_confirm = function()
        upsert_user_preset(clean, sig_now)
      end,
    }
  else
    upsert_user_preset(clean, current_settings_sig())
  end
end

local function delete_user_preset(idx)
  local list = load_user_presets(true)
  if list[idx] then
    local removed = list[idx].name
    table.remove(list, idx)
    save_user_presets(list)
    if S.active_preset == removed then S.active_preset = nil end
    if S.last_user_preset == removed then S.last_user_preset = nil end
    S.status = "Preset eliminato: «" .. removed .. "»"
  end
end

local function request_delete_preset(idx)
  local list = load_user_presets(true)
  local target = list[idx]
  if not target then return end
  if ZP_UI and ZP_UI.draw_confirm_modal then
    local target_name = target.name
    S.confirm_modal = {
      title    = "ZP De-Breath — Elimina preset",
      subtitle = "Eliminare definitivamente il preset «" .. target_name .. "»?",
      rows     = {
        { left = "Preset:", right = target_name },
      },
      buttons  = {
        { id = "cancel", label = "Annulla" },
        { id = "ok",     label = "Elimina", style = "blue" },
      },
      on_confirm = function()
        -- Cerca per nome al momento della conferma (sicuro anche se l'indice fosse cambiato)
        local cur_list = load_user_presets(true)
        for i, p in ipairs(cur_list) do
          if p.name == target_name then delete_user_preset(i); return end
        end
      end,
    }
  else
    delete_user_preset(idx)
  end
end

local function preset_name_for_sig(sig)
  if not sig or sig == "" then return nil end
  for _, p in ipairs(load_user_presets()) do
    if p.sig == sig then return p.name end
  end
  for _, p in ipairs(FACTORY_PRESETS) do
    if p.sig == sig then return p.name end
  end
  return nil
end

local function active_preset_label()
  return preset_name_for_sig(current_settings_sig()) or "Preset"
end

---------------------------------------------------------------------------
-- HELPERS FILE & TRASCRIZIONE (riuso .zpwords.json / .srt senza ritrascrivere)
---------------------------------------------------------------------------
local function read_all(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local d = f:read("*a")
  f:close()
  return d
end

local function load_words_for_take(wav_path, take_offs, take_rate, item_len)
  if not wav_path or wav_path == "" or not MONT then return nil, "" end
  local cached = S.words_cache[wav_path]
  if cached == nil then
    local base = wav_path:gsub("%.[^%.\\/]+$", "")
    local raw_words, src = nil, ""

    local jtxt = read_all(base .. ".zpwords.json")
    if jtxt then
      local ok, doc = pcall(MONT.json_decode, jtxt)
      if ok and doc then
        raw_words = MONT.words_from_transcript(doc, 0)
        if raw_words and #raw_words > 0 then src = "zpwords" end
      end
    end

    if (not raw_words or #raw_words == 0) and MONT.words_from_srt then
      local stxt = read_all(base .. ".srt")
      if stxt then
        raw_words = MONT.words_from_srt(stxt, 0)
        if raw_words and #raw_words > 0 then src = "srt" end
      end
    end

    cached = { words = (raw_words and #raw_words > 0) and raw_words or false, src = src }
    S.words_cache[wav_path] = cached
  end

  local raw_words, src = cached.words, cached.src
  if not raw_words then return nil, "" end

  local rate = (take_rate and take_rate > 0) and take_rate or 1.0
  local offs = take_offs or 0.0
  local out = {}
  for _, w in ipairs(raw_words) do
    local s_rel = (w.s - offs) / rate
    local e_rel = (w.e - offs) / rate
    if e_rel > 0 and s_rel < item_len then
      out[#out + 1] = {
        s = math.max(0, s_rel),
        e = math.min(item_len, e_rel),
        text = w.text or "",
      }
    end
  end
  return out, src
end

---------------------------------------------------------------------------
-- CACHE PERSISTENTE SPARSA PER WAV (.zpbreath.cache, formato ZPB3):
--   Salva SOLO i frame effettivamente letti dentro ciascun item (mai zeri
--   fuori dai bordi di CreateTakeAudioAccessor!). Resiste a tagli, spostamenti
--   e file di ore: se selezioni un nuovo segmento dello stesso WAV non ancora
--   in cache, legge solo quel tratto e lo fonde nella cache!
---------------------------------------------------------------------------
local function cache_path_for(wav_path)
  if not wav_path or wav_path == "" then return nil end
  return wav_path:gsub("%.[^%.\\/]+$", "") .. ".zpbreath.cache"
end

local function save_wav_cache(wav_path, frame_map)
  local cp = cache_path_for(wav_path)
  if not cp or not frame_map then return end
  local keys = {}
  for idx in pairs(frame_map) do keys[#keys + 1] = idx end
  if #keys == 0 then return end
  table.sort(keys)
  local f = io.open(cp, "wb")
  if not f then return end
  f:write("ZPB3\n")
  for _, idx in ipairs(keys) do
    local fr = frame_map[idx]
    f:write(string.format("%d,%.2f,%.4f,%.4f\n", idx, fr.rms_db, fr.zcr, fr.hf_ratio))
  end
  f:close()
end

local function load_wav_cache(wav_path)
  if not wav_path or wav_path == "" then return nil end
  if S.wav_cache[wav_path] then return S.wav_cache[wav_path] end
  local cp = cache_path_for(wav_path)
  if not cp then return nil end
  local f = io.open(cp, "rb")
  if not f then return nil end
  local hdr = f:read("*l")
  if hdr ~= "ZPB3" then
    -- Ignora vecchie cache ZPB1/ZPB2 (senza sidechain HPF 110 Hz) e rianalizza con il detector pulito
    f:close()
    return nil
  end
  local raw = f:read("*a")
  f:close()
  if not raw or raw == "" then return nil end
  local out = {}
  local cnt = 0
  local tn = tonumber
  for k, d, z, h in raw:gmatch("(%d+),([^,]+),([^,]+),([^\r\n]+)") do
    local ki = tn(k)
    if ki then
      out[ki] = { t = ki * 0.010, dur = 0.010, rms_db = tn(d) or -120, zcr = tn(z) or 0, hf_ratio = tn(h) or 0 }
      cnt = cnt + 1
    end
  end
  if cnt == 0 then return nil end
  S.wav_cache[wav_path] = out
  return out
end

local function clear_cache_for_selected()
  for _, e in ipairs(S.items) do
    if e.wav_path and e.wav_path ~= "" then
      S.wav_cache[e.wav_path] = nil
      S.words_cache[e.wav_path] = nil
      local cp = cache_path_for(e.wav_path)
      if cp then os.remove(cp) end
    end
    e.frames = nil
    e.breaths = {}
  end
  S.all_breaths = {}
  S.analyzed = false
  S.recompute_sig = ""
  S.env_applied = false
end

-- Analizza SOLO l'intervallo reale [0 .. item_len] di questo take (dove CreateTakeAudioAccessor
-- restituisce sempre audio vero!) e fonde i frame nella cache sparsa ZPB2 indicizzata per tempo sorgente.
local function analyze_item_into_cache(e, defer_disk_save)
  local take = e and e.take
  local src = take and r.GetMediaItemTake_Source(take)
  if not src or e.len <= 0.05 then return nil end
  local sr = r.GetMediaSourceSampleRate(src) or 48000
  if sr < 8000 then sr = 48000 end
  local nch = r.GetMediaSourceNumChannels(src) or 1
  if nch < 1 then nch = 1 elseif nch > 2 then nch = 2 end

  local acc = r.CreateTakeAudioAccessor(take)
  if not acc then return nil end

  local rate = (e.rate and e.rate > 0) and e.rate or 1.0
  local offs = e.offs or 0.0
  local win_sec = 0.010
  local win_smp = math.max(64, math.floor(sr * win_sec + 0.5))
  local blk_wins = 50
  local blk_smp = win_smp * blk_wins
  local buf = r.new_array(blk_smp * nch)

  local frame_map = (e.wav_path ~= "" and S.wav_cache[e.wav_path]) or {}
  local item_frames = {}
  local pos_rel = 0.0
  local prev_s = 0.0
  -- Sidechain HPF 2° ordine a 110 Hz (solo sul detector, l'audio del take non viene toccato):
  -- elimina subsonici, colpi d'aria e apertura bocca < 100 Hz che spostavano l'inizio del taglio
  -- di 80-120 ms lasciando fuori l'attacco del fiato ("ssht").
  local hp_alpha = 1.0 / (1.0 + (2.0 * math.pi * 110.0) / sr)
  local hp_x1, hp_y1, hp_x2, hp_y2 = 0.0, 0.0, 0.0, 0.0

  while pos_rel < e.len do
    local rem = e.len - pos_rel
    local n_wins = math.min(blk_wins, math.ceil(rem / win_sec))
    local req_smp = n_wins * win_smp
    buf.clear()
    local ok = r.GetAudioAccessorSamples(acc, sr, nch, pos_rel, req_smp, buf)
    if ok >= 0 then
      local tbl = buf.table(1, req_smp * nch)
      for w = 0, n_wins - 1 do
        local tr = pos_rel + w * win_sec
        if tr >= e.len then break end
        local sum_sq, sum_diff_sq, zc = 0.0, 0.0, 0
        local base_i = w * win_smp * nch
        for k = 0, win_smp - 1 do
          local idx = base_i + k * nch + 1
          local x = tbl[idx] or 0.0
          if nch == 2 then x = 0.5 * (x + (tbl[idx + 1] or 0.0)) end
          hp_y1 = hp_alpha * (hp_y1 + x - hp_x1); hp_x1 = x
          hp_y2 = hp_alpha * (hp_y2 + hp_y1 - hp_x2); hp_x2 = hp_y1
          local xh = hp_y2
          sum_sq = sum_sq + xh * xh
          local dx = xh - prev_s
          sum_diff_sq = sum_diff_sq + dx * dx
          if (xh >= 0 and prev_s < 0) or (xh < 0 and prev_s >= 0) then zc = zc + 1 end
          prev_s = xh
        end
        local rms = math.sqrt(sum_sq / win_smp)
        local diff_rms = math.sqrt(sum_diff_sq / win_smp)
        local fr_item = {
          t = tr, dur = win_sec,
          rms_db = DB.lin_to_db(rms),
          zcr = zc / win_smp,
          hf_ratio = rms > 1e-6 and math.min(1.0, diff_rms / (2.0 * rms)) or 0.0,
        }
        item_frames[#item_frames + 1] = fr_item
        local src_idx = math.floor((offs + tr * rate) / 0.010 + 0.5)
        frame_map[src_idx] = {
          t = src_idx * 0.010, dur = 0.010,
          rms_db = fr_item.rms_db, zcr = fr_item.zcr, hf_ratio = fr_item.hf_ratio,
        }
      end
    end
    pos_rel = pos_rel + n_wins * win_sec
  end
  r.DestroyAudioAccessor(acc)

  if #item_frames > 0 and e.wav_path ~= "" then
    S.wav_cache[e.wav_path] = frame_map
    if not defer_disk_save then
      save_wav_cache(e.wav_path, frame_map)
    end
  end
  return item_frames
end

local function analyze_batch_items(items, only_missing)
  local dirty_wavs = {}
  for _, e in ipairs(items) do
    if (not only_missing) or (not e.frames or #e.frames == 0) then
      e.frames = analyze_item_into_cache(e, true)
      if e.wav_path ~= "" and S.wav_cache[e.wav_path] then
        dirty_wavs[e.wav_path] = S.wav_cache[e.wav_path]
      end
    end
  end
  for wp, fm in pairs(dirty_wavs) do
    save_wav_cache(wp, fm)
  end
end

-- Estrae la fettina di frame [offs .. offs + len*rate] dalla cache sparsa ZPB2.
-- Restituisce nil se manca piu' del 5% dei frame (cosi' forza l'analisi reale di quell'item!).
local function slice_frames_for_item(frame_map, offs, rate, item_len)
  if not frame_map then return nil end
  rate = (rate and rate > 0) and rate or 1.0
  offs = offs or 0.0
  local i0 = math.max(0, math.floor(offs / 0.010 + 0.5))
  local i1 = math.max(i0, math.floor((offs + item_len * rate) / 0.010))
  local expected = (i1 - i0 + 1)
  if expected <= 0 then return nil end
  local out = {}
  local missing = 0
  for i = i0, i1 do
    local fr = frame_map[i]
    if fr then
      local t_rel = (fr.t - offs) / rate
      if t_rel >= -0.005 and t_rel < item_len then
        out[#out + 1] = {
          t = math.max(0, t_rel),
          dur = fr.dur / rate,
          rms_db = fr.rms_db,
          zcr = fr.zcr,
          hf_ratio = fr.hf_ratio,
        }
      end
    else
      missing = missing + 1
    end
  end
  if #out == 0 or (missing / expected) > 0.05 then return nil end
  return out
end

---------------------------------------------------------------------------
-- RICALCOLO UNIFICATO MULTI-ITEM
---------------------------------------------------------------------------
local function current_recompute_sig()
  return string.format("%s|%s|%d|%d|%d|%d",
    tostring(S.sel_sig or ""),
    tostring(S.mode or "auto"),
    S.gate_pauses and 1 or 0,
    math.floor((S.sensitivity or 60) + 0.5),
    math.floor((S.tail_guard_ms or 65) + 0.5),
    math.floor((S.head_guard_ms or 35) + 0.5))
end

local function recompute_breaths()
  S.all_breaths = {}
  local guided_cnt = 0
  for _, e in ipairs(S.items) do
    if e.frames and #e.frames > 0 then
      local is_exact = (e.words_src == "zpwords")
      e.breaths, e.info = DB.detect_breaths(e.frames, e.words, {
        mode = S.mode,
        words_exact = is_exact,
        gate_pauses = S.gate_pauses,
        sensitivity = S.sensitivity,
        tail_guard_ms = S.tail_guard_ms,
        lead_guard_ms = S.head_guard_ms,
      })
      if e.info and e.info.mode_used == "guided" then guided_cnt = guided_cnt + 1 end
      for k, b in ipairs(e.breaths) do
        S.all_breaths[#S.all_breaths + 1] = {
          entry = e,
          idx_in_item = k,
          tl_s = e.pos + b.s,
          b = b,
        }
      end
    else
      e.breaths = {}
    end
  end
  table.sort(S.all_breaths, function(a, b) return a.tl_s < b.tl_s end)
  S.scroll = 0
  S.sel_idx = #S.all_breaths > 0 and 1 or 0
  S.analyzed = true
  S.recompute_sig = current_recompute_sig()

  local m_str = guided_cnt > 0 and string.format("GUIDATA (%d/%d item)", guided_cnt, #S.items) or "ACUSTICA"
  S.status = string.format("Trovate %d zone su %d item · %s · Head %d / Tail %d ms · Fade %d ms",
    #S.all_breaths, #S.items, m_str, S.head_guard_ms, S.tail_guard_ms, S.fade_ms)
end

local function refresh_selected_items(force_analyze)
  local cnt = r.CountSelectedMediaItems(0)
  local list = {}
  local tot_len = 0.0
  for i = 0, cnt - 1 do
    local it = r.GetSelectedMediaItem(0, i)
    local tk = it and r.GetActiveTake(it)
    if tk and not r.TakeIsMIDI(tk) then
      local _, guid = r.GetSetMediaItemInfo_String(it, "GUID", "", false)
      local pos = r.GetMediaItemInfo_Value(it, "D_POSITION")
      local len = r.GetMediaItemInfo_Value(it, "D_LENGTH")
      tot_len = tot_len + len
      list[#list + 1] = {
        item = it, take = tk, guid = guid,
        name = r.GetTakeName(tk) or "Take",
        pos = pos, len = len,
        offs = r.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS"),
        rate = r.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE"),
        wav_path = (r.GetMediaItemTake_Source(tk) and r.GetMediaSourceFileName(r.GetMediaItemTake_Source(tk), "")) or "",
        frames = nil, words = nil, words_src = "", breaths = {}, info = nil,
      }
    end
  end

  if #list == 0 then
    if #S.items > 0 then
      S.items, S.all_breaths, S.sel_sig, S.analyzed, S.recompute_sig, S.env_applied = {}, {}, "", false, "", false
      S.header_label = "Nessun item selezionato"
      S.status = "Seleziona uno o piu' item voce in timeline."
    end
    return
  end

  table.sort(list, function(a, b) return a.pos < b.pos end)
  local sigs = {}
  for _, e in ipairs(list) do
    sigs[#sigs + 1] = string.format("%s@%.3f:%.3f:%.3f:%.4f:%s",
      e.guid, e.pos, e.len, e.offs, e.rate, e.wav_path)
  end
  local new_sig = table.concat(sigs, "|")
  if new_sig == S.sel_sig and not force_analyze then return end

  -- Se force_analyze su stessi item con frames gia' calcolati, riusiamo se serve; ma qui rileggiamo pulito
  S.items = list
  S.sel_sig = new_sig
  S.env_applied = false
  if #list == 1 then
    S.header_label = string.format("%s (%.1fs)", list[1].name, list[1].len)
  else
    S.header_label = string.format("%d item selezionati (tot %.1fs)", #list, tot_len)
  end

  local with_words, from_cache = 0, 0
  for _, e in ipairs(S.items) do
    e.words, e.words_src = load_words_for_take(e.wav_path, e.offs, e.rate, e.len)
    if e.words_src == "zpwords" then with_words = with_words + 1 end
    -- Se non stiamo forzando una rianalisi da zero, prova subito la cache WAV persistente!
    if not force_analyze then
      local cached = load_wav_cache(e.wav_path)
      if cached then
        e.frames = slice_frames_for_item(cached, e.offs, e.rate, e.len)
        if e.frames and #e.frames > 0 then
          from_cache = from_cache + 1
        end
      end
    end
  end

  if force_analyze then
    S.status = string.format("Analisi audio in corso su %d item...", #S.items)
    analyze_batch_items(S.items, false)
    recompute_breaths()
  elseif from_cache == #S.items and #S.items > 0 then
    -- Tutti gli item selezionati hanno gia' l'analisi in cache: pronti e reattivi subito!
    recompute_breaths()
    -- Se almeno uno ha gia' la Take Volume Envelope attiva, abilita subito il controllo live!
    for _, e in ipairs(S.items) do
      if r.GetTakeEnvelopeByName(e.take, "Volume") then S.env_applied = true; break end
    end
    S.status = "Cache caricata · " .. S.status
  else
    S.all_breaths = {}
    S.analyzed = false
    S.status = string.format("Pronto (%d item%s) — premi '1 · ANALIZZA' (poi resta salvato in cache anche se tagli/sposti).",
      #S.items, with_words > 0 and string.format(", %d con .zpwords", with_words) or "")
  end

  -- Riconoscimento automatico del preset gia' applicato sugli item selezionati
  if #S.items > 0 then
    local first_sig = get_item_applied_sig(S.items[1].item)
    if first_sig ~= "" then
      local same_all = true
      for i = 2, #S.items do
        if get_item_applied_sig(S.items[i].item) ~= first_sig then same_all = false; break end
      end
      if same_all then
        local pname = preset_name_for_sig(first_sig)
        if pname then
          S.status = "Item con preset «" .. pname .. "» · " .. S.status
        end
      end
    end
  end
end

---------------------------------------------------------------------------
-- SCRITTURA / AGGIORNAMENTO LIVE SU TAKE VOLUME ENVELOPE (MULTI-ITEM)
---------------------------------------------------------------------------
local function bypass_live_debreath_on_track(item)
  if not item then return false end
  local tr = r.GetMediaItem_Track(item)
  if not tr then return false end
  local nfx = r.TrackFX_GetCount(tr)
  local bypassed_any = false
  for fx = 0, nfx - 1 do
    local _, nm = r.TrackFX_GetFXName(tr, fx, "")
    if nm and nm:lower():find("de%-breath live") then
      if r.TrackFX_GetEnabled(tr, fx) then
        r.TrackFX_SetEnabled(tr, fx, false)
        bypassed_any = true
      end
    end
  end
  return bypassed_any
end

local function import_from_live_jsfx()
  if not r.gmem_attach then return false end
  r.gmem_attach("ZPVoiceoverSharedBus")
  if math.floor(r.gmem_read(3690) + 0.5) == 905369 then
    local rd = r.gmem_read(3691)
    local sn = r.gmem_read(3692)
    local sm = r.gmem_read(3693)
    local gp = r.gmem_read(3694)
    if rd <= 0 and rd >= -60 then S.reduction_db = math.floor(rd * 2 + 0.5) * 0.5 end
    if sn >= 0 and sn <= 100 then S.sensitivity = math.floor(sn + 0.5) end
    if sm >= 30 and sm <= 300 then S.fade_ms = math.floor(sm + 0.5) end
    S.gate_pauses = (gp >= 0.5)
    r.gmem_write(3690, 0)
    return true
  end
  return false
end

local function ensure_take_vol_envelopes(entries)
  local need_sel = {}
  for _, e in ipairs(entries) do
    if r.ValidatePtr(e.item, "MediaItem*") and not r.GetTakeEnvelopeByName(e.take, "Volume") then
      need_sel[#need_sel + 1] = e.item
    end
  end
  if #need_sel == 0 then return end
  -- Preserva selezione originale
  local orig = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do orig[#orig + 1] = r.GetSelectedMediaItem(0, i) end
  r.SelectAllMediaItems(0, false)
  for _, it in ipairs(need_sel) do r.SetMediaItemSelected(it, true) end
  r.Main_OnCommand(40693, 0) -- Take: Toggle take volume envelope
  r.SelectAllMediaItems(0, false)
  for _, it in ipairs(orig) do if r.ValidatePtr(it, "MediaItem*") then r.SetMediaItemSelected(it, true) end end
end

local function any_existing_envelope()
  for _, e in ipairs(S.items) do
    if r.ValidatePtr(e.item, "MediaItem*") and r.GetTakeEnvelopeByName(e.take, "Volume") then
      return true
    end
  end
  return false
end

local function get_active_time_sel()
  local ts_s, ts_e = r.GetSet_LoopTimeRange(false, false, 0, 0, false)
  if ts_e > ts_s + 0.005 then return ts_s, ts_e end
  return nil, nil
end

local function write_envelope_now(with_undo)
  if #S.items == 0 then return false, false end
  local ts_s, ts_e = nil, nil
  if S.only_time_sel then
    ts_s, ts_e = get_active_time_sel()
  end

  if S.analyzed then
    r.PreventUIRefresh(1)
    if with_undo then r.Undo_BeginBlock() end
    ensure_take_vol_envelopes(S.items)
    local live_off = false
    local applied_zones = 0
    local applied_items = 0

    for _, e in ipairs(S.items) do
      if r.ValidatePtr(e.item, "MediaItem*") then
        local env = r.GetTakeEnvelopeByName(e.take, "Volume")
        if env then
          local scale_mode = r.GetEnvelopeScalingMode(env)
          local unity = r.ScaleToEnvelopeMode(scale_mode, 1.0)
          if ts_s and ts_e then
            local rel_s = math.max(0.0, ts_s - e.pos)
            local rel_e = math.min(e.len, ts_e - e.pos)
            if rel_e > rel_s + 0.005 then
              local _, vb = r.Envelope_Evaluate(env, math.max(0.0, rel_s - 0.004), 48000, 1)
              local _, va = r.Envelope_Evaluate(env, math.min(e.len, rel_e + 0.004), 48000, 1)
              r.DeleteEnvelopePointRange(env, rel_s, rel_e + 0.0001)
              if rel_s > 0.004 then r.InsertEnvelopePoint(env, rel_s - 0.004, vb, 5, 0, false, true) end
              r.InsertEnvelopePoint(env, rel_s, unity, 5, 0, false, true)
              local sub_b = {}
              for _, b in ipairs(e.breaths) do
                if b.enabled ~= false and b.e > rel_s and b.s < rel_e then
                  sub_b[#sub_b + 1] = { s = math.max(rel_s, b.s), e = math.min(rel_e, b.e), enabled = true }
                  applied_zones = applied_zones + 1
                end
              end
              local pts = DB.build_envelope_points(sub_b, {
                reduction_db = S.reduction_db,
                fade_ms = S.fade_ms,
                item_len = e.len,
              })
              for _, p in ipairs(pts) do
                if p.t >= rel_s and p.t <= rel_e then
                  local v = r.ScaleToEnvelopeMode(scale_mode, p.gain)
                  r.InsertEnvelopePoint(env, p.t, v, 5, 0, false, true)
                end
              end
              r.InsertEnvelopePoint(env, rel_e, unity, 5, 0, false, true)
              if rel_e < e.len - 0.004 then r.InsertEnvelopePoint(env, rel_e + 0.004, va, 5, 0, false, true) end
              r.Envelope_SortPoints(env)
              if bypass_live_debreath_on_track(e.item) then live_off = true end
            end
          else
            r.DeleteEnvelopePointRange(env, -1.0, e.len + 10.0)
            r.InsertEnvelopePoint(env, 0.0, unity, 5, 0, false, true)
            local pts = DB.build_envelope_points(e.breaths, {
              reduction_db = S.reduction_db,
              fade_ms = S.fade_ms,
              item_len = e.len,
            })
            for _, p in ipairs(pts) do
              local v = r.ScaleToEnvelopeMode(scale_mode, p.gain)
              r.InsertEnvelopePoint(env, p.t, v, 5, 0, false, true)
            end
            r.InsertEnvelopePoint(env, e.len, unity, 5, 0, false, true)
            r.Envelope_SortPoints(env)
            set_item_applied_sig(e.item, current_settings_sig())
            applied_items = applied_items + 1
            for _, b in ipairs(e.breaths) do if b.enabled then applied_zones = applied_zones + 1 end end
            if bypass_live_debreath_on_track(e.item) then live_off = true end
          end
        end
      end
    end
    r.PreventUIRefresh(-1)
    r.UpdateArrange()
    if with_undo then
      r.Undo_EndBlock(string.format("ZP De-Breath (%d zone su %d item, %.1f dB%s)",
        applied_zones, #S.items, S.reduction_db, (ts_s and " · Time Sel" or "")), -1)
    end
    S.env_applied = true
    S.env_rev = S.env_rev + 1
    return (applied_items > 0 or applied_zones > 0 or (ts_s ~= nil)), live_off
  else
    -- Rimodula le Take Volume Envelope gia' presenti sugli item selezionati (anche solo nella Time Selection)
    local changed_tot = 0
    if with_undo then r.Undo_BeginBlock() end
    for _, e in ipairs(S.items) do
      if r.ValidatePtr(e.item, "MediaItem*") then
        local env = r.GetTakeEnvelopeByName(e.take, "Volume")
        if env then
          local rel_s = (ts_s and ts_e) and math.max(0.0, ts_s - e.pos) or -1.0
          local rel_e = (ts_s and ts_e) and math.min(e.len, ts_e - e.pos) or (e.len + 10.0)
          local npts = r.CountEnvelopePoints(env)
          local scale_mode = r.GetEnvelopeScalingMode(env)
          local target_val = r.ScaleToEnvelopeMode(scale_mode, DB.db_to_lin(S.reduction_db))
          local ch_here = 0
          for i = 0, npts - 1 do
            local ok, pt_t, pt_v, pt_sh, pt_tn, pt_sel = r.GetEnvelopePoint(env, i)
            if ok and pt_t >= rel_s and pt_t <= rel_e then
              local lin = r.ScaleFromEnvelopeMode(scale_mode, pt_v)
              if lin < 0.96 then
                r.SetEnvelopePoint(env, i, pt_t, target_val, 5, pt_tn, pt_sel, true)
                ch_here = ch_here + 1
              end
            end
          end
          if ch_here > 0 then
            r.Envelope_SortPoints(env)
            if not ts_s then set_item_applied_sig(e.item, current_settings_sig()) end
            changed_tot = changed_tot + ch_here
          end
        end
      end
    end
    if changed_tot > 0 then r.UpdateArrange(); S.env_rev = S.env_rev + 1 end
    if with_undo then
      r.Undo_EndBlock(string.format("ZP De-Breath: aggiorna riduzione (%.1f dB)", S.reduction_db), -1)
    end
    return changed_tot > 0, false
  end
end

local function get_active_razor_edits()
  local zones = {}
  local ntr = r.CountTracks(0)
  for i = 0, ntr - 1 do
    local tr = r.GetTrack(0, i)
    if tr then
      local ok, raw = r.GetSetMediaTrackInfo_String(tr, "P_RAZOREDITS", "", false)
      if ok and raw and raw ~= "" then
        for s_str, e_str in raw:gmatch('([%d%.%-]+)%s+([%d%.%-]+)%s+"[^"]*"') do
          local zs, ze = tonumber(s_str), tonumber(e_str)
          if zs and ze and ze > zs + 0.005 then
            zones[#zones + 1] = { track = tr, s = zs, e = ze }
          end
        end
      end
    end
  end
  return zones
end

local function flatten_take_env_zone(item, take, item_pos, item_len, z_s, z_e)
  if not item or not r.ValidatePtr(item, "MediaItem*") then return false end
  if not take or not r.ValidatePtr(take, "MediaItem_Take*") then return false end
  local rel_s = math.max(0.0, z_s - item_pos)
  local rel_e = math.min(item_len, z_e - item_pos)
  if rel_e <= rel_s + 0.005 then return false end
  local env = r.GetTakeEnvelopeByName(take, "Volume")
  if not env then return false end
  local scale_mode = r.GetEnvelopeScalingMode(env)
  local unity = r.ScaleToEnvelopeMode(scale_mode, 1.0)
  local pad = 0.015
  local _, vb = r.Envelope_Evaluate(env, math.max(0.0, rel_s - pad), 48000, 1)
  local _, va = r.Envelope_Evaluate(env, math.min(item_len, rel_e + pad), 48000, 1)
  r.DeleteEnvelopePointRange(env, rel_s - 0.0001, rel_e + 0.0001)
  if rel_s > pad then r.InsertEnvelopePoint(env, rel_s - pad, vb, 5, 0, false, true) end
  r.InsertEnvelopePoint(env, rel_s, unity, 5, 0, false, true)
  r.InsertEnvelopePoint(env, rel_e, unity, 5, 0, false, true)
  if rel_e < item_len - pad then r.InsertEnvelopePoint(env, rel_e + pad, va, 5, 0, false, true) end
  r.Envelope_SortPoints(env)
  -- Disabilita anche le eventuali zone rilevate in lista dentro quel tratto
  for _, e in ipairs(S.items) do
    if e.item == item then
      for _, b in ipairs(e.breaths or {}) do
        local mid = 0.5 * (b.s + b.e)
        if mid >= rel_s and mid <= rel_e then b.enabled = false end
      end
      break
    end
  end
  return true
end

local function reopen_time_selection_zone()
  -- 1) Priorita' assoluta a Razor Edit (seleziona solo un pezzetto di item senza toccare la Time Selection globale!)
  local razors = get_active_razor_edits()
  if #razors > 0 then
    r.PreventUIRefresh(1)
    r.Undo_BeginBlock()
    local touched = 0
    for _, rz in ipairs(razors) do
      local nit = r.CountTrackMediaItems(rz.track)
      for j = 0, nit - 1 do
        local it = r.GetTrackMediaItem(rz.track, j)
        local tk = it and r.GetActiveTake(it)
        if tk and not r.TakeIsMIDI(tk) then
          local pos = r.GetMediaItemInfo_Value(it, "D_POSITION")
          local len = r.GetMediaItemInfo_Value(it, "D_LENGTH")
          if pos + len > rz.s + 0.005 and pos < rz.e - 0.005 then
            if flatten_take_env_zone(it, tk, pos, len, rz.s, rz.e) then
              touched = touched + 1
            end
          end
        end
      end
    end
    r.PreventUIRefresh(-1)
    r.UpdateArrange()
    r.Undo_EndBlock("ZP De-Breath: riapri zona Razor Edit a 0 dB", -1)
    if touched > 0 then S.env_rev = S.env_rev + 1 end
    S.status = touched > 0
      and string.format("Zona Razor Edit riaperta a 0.0 dB su %d item (resto intatto).", touched)
      or "Il Razor Edit non tocca nessuna Take Volume Envelope attiva."
    return
  end

  -- 2) Fallback: Time Selection sugli item selezionati
  if #S.items == 0 then
    S.status = "Fai un Razor Edit (Option+tasto destro sull'item) oppure seleziona un item + Time Selection."
    return
  end
  local ts_s, ts_e = get_active_time_sel()
  if not ts_s then
    S.status = "Fai un Razor Edit sul pezzo di item (o una Time Selection) da riaprire a 0.0 dB."
    return
  end
  r.PreventUIRefresh(1)
  r.Undo_BeginBlock()
  local touched = 0
  for _, e in ipairs(S.items) do
    if flatten_take_env_zone(e.item, e.take, e.pos, e.len, ts_s, ts_e) then
      touched = touched + 1
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock("ZP De-Breath: riapri zona Time Selection a 0 dB", -1)
  if touched > 0 then S.env_rev = S.env_rev + 1 end
  S.status = touched > 0
    and string.format("Zona %.2fs–%.2fs riaperta a 0.0 dB su %d item (resto intatto).", ts_s, ts_e, touched)
    or "La Time Selection non tocca nessuna Take Volume Envelope negli item selezionati."
end

local function close_take_env_zone(item, take, item_pos, item_len, z_s, z_e)
  if not item or not r.ValidatePtr(item, "MediaItem*") then return false end
  if not take or not r.ValidatePtr(take, "MediaItem_Take*") then return false end
  local rel_s = math.max(0.0, z_s - item_pos)
  local rel_e = math.min(item_len, z_e - item_pos)
  if rel_e <= rel_s + 0.005 then return false end
  local env = r.GetTakeEnvelopeByName(take, "Volume")
  if not env then
    ensure_take_vol_envelopes({ { item = item, take = take } })
    env = r.GetTakeEnvelopeByName(take, "Volume")
  end
  if not env then return false end
  local scale_mode = r.GetEnvelopeScalingMode(env)
  local unity = r.ScaleToEnvelopeMode(scale_mode, 1.0)
  local atten_lin = (S.reduction_db <= -59.5) and 0.0 or (10 ^ (S.reduction_db / 20.0))
  local atten_val = r.ScaleToEnvelopeMode(scale_mode, atten_lin)
  local dur = rel_e - rel_s
  local ramp = math.min((S.fade_ms or 30) / 1000.0, dur * 0.45)
  if ramp < 0.002 then ramp = math.min(0.002, dur * 0.45) end
  local t1, t2, t3, t4 = rel_s, rel_s + ramp, rel_e - ramp, rel_e
  r.DeleteEnvelopePointRange(env, rel_s - 0.0001, rel_e + 0.0001)
  r.InsertEnvelopePoint(env, t1, unity, 5, 0, false, true)
  r.InsertEnvelopePoint(env, t2, atten_val, 5, 0, false, true)
  r.InsertEnvelopePoint(env, t3, atten_val, 5, 0, false, true)
  r.InsertEnvelopePoint(env, t4, unity, 5, 0, false, true)
  r.Envelope_SortPoints(env)
  return true
end

local function close_selection_zone()
  -- 1) Priorita' assoluta a Razor Edit
  local razors = get_active_razor_edits()
  if #razors > 0 then
    r.PreventUIRefresh(1)
    r.Undo_BeginBlock()
    local touched = 0
    for _, rz in ipairs(razors) do
      local nit = r.CountTrackMediaItems(rz.track)
      for j = 0, nit - 1 do
        local it = r.GetTrackMediaItem(rz.track, j)
        local tk = it and r.GetActiveTake(it)
        if tk and not r.TakeIsMIDI(tk) then
          local pos = r.GetMediaItemInfo_Value(it, "D_POSITION")
          local len = r.GetMediaItemInfo_Value(it, "D_LENGTH")
          if pos + len > rz.s + 0.005 and pos < rz.e - 0.005 then
            if close_take_env_zone(it, tk, pos, len, rz.s, rz.e) then
              touched = touched + 1
            end
          end
        end
      end
    end
    r.PreventUIRefresh(-1)
    r.UpdateArrange()
    r.Undo_EndBlock("ZP De-Breath: chiudi zona Razor Edit (4 punti)", -1)
    if touched > 0 then S.env_rev = S.env_rev + 1 end
    S.status = touched > 0
      and string.format("Zona Razor Edit chiusa a %.1f dB (4 punti) su %d item.", S.reduction_db, touched)
      or "Il Razor Edit non tocca nessun item audio valido."
    return
  end

  -- 2) Fallback: Time Selection sugli item selezionati
  if #S.items == 0 then
    S.status = "Fai un Razor Edit (Option+tasto destro sull'item) oppure seleziona un item + Time Selection."
    return
  end
  local ts_s, ts_e = get_active_time_sel()
  if not ts_s then
    S.status = "Fai un Razor Edit sul pezzo di item (o una Time Selection) da chiudere con 4 punti."
    return
  end
  r.PreventUIRefresh(1)
  r.Undo_BeginBlock()
  local touched = 0
  for _, e in ipairs(S.items) do
    if close_take_env_zone(e.item, e.take, e.pos, e.len, ts_s, ts_e) then
      touched = touched + 1
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock("ZP De-Breath: chiudi zona Time Selection (4 punti)", -1)
  if touched > 0 then S.env_rev = S.env_rev + 1 end
  S.status = touched > 0
    and string.format("Zona %.2fs–%.2fs chiusa a %.1f dB (4 punti) su %d item.", ts_s, ts_e, S.reduction_db, touched)
    or "La Time Selection non tocca nessun item audio selezionato."
end

local function apply_to_take_envelope(force_reanalyze)
  if force_reanalyze then
    S.words_cache = {}
    refresh_selected_items(true)
  else
    refresh_selected_items(false)
  end
  if #S.items == 0 then
    S.status = "Seleziona prima uno o piu' item voce."
    return
  end
  if not force_reanalyze then
    -- Se manca l'analisi su uno o piu' item (es. selezione multipla di tutta la traccia con item non ancora in cache),
    -- analizza automaticamente solo quelli mancanti prima di scrivere le envelope!
    local need_an = (not S.analyzed)
    if not need_an then
      for _, e in ipairs(S.items) do
        if not e.frames or #e.frames == 0 then need_an = true; break end
      end
    end
    if need_an then
      analyze_batch_items(S.items, true)
      recompute_breaths()
    elseif S.recompute_sig ~= current_recompute_sig() then
      recompute_breaths()
    end
  end
  local ok, live_off = write_envelope_now(true)
  if not ok then
    S.status = "Nessuna zona o envelope da applicare: premi prima '1 · ANALIZZA'."
    return
  end
  if S.analyzed then
    local act_cnt = 0
    for _, w in ipairs(S.all_breaths) do if w.b.enabled then act_cnt = act_cnt + 1 end end
    S.status = string.format("Applicato su %d item! %d zone a %.1f dB · Fade %d ms · Tail %d ms%s",
      #S.items, act_cnt, S.reduction_db, S.fade_ms, S.tail_guard_ms, live_off and " · Live in BYPASS" or "")
  else
    S.status = string.format("Envelope esistenti aggiornate a %.1f dB su %d item.", S.reduction_db, #S.items)
  end
end

local function clear_take_envelopes()
  if #S.items == 0 then return end
  r.Undo_BeginBlock()
  local cleared = 0
  for _, e in ipairs(S.items) do
    if r.ValidatePtr(e.item, "MediaItem*") then
      local env = r.GetTakeEnvelopeByName(e.take, "Volume")
      if env then
        local scale_mode = r.GetEnvelopeScalingMode(env)
        local unity = r.ScaleToEnvelopeMode(scale_mode, 1.0)
        r.DeleteEnvelopePointRange(env, -1.0, e.len + 10.0)
        r.InsertEnvelopePoint(env, 0.0, unity, 5, 0, false, true)
        r.Envelope_SortPoints(env)
        set_item_applied_sig(e.item, "")
        cleared = cleared + 1
      end
    end
  end
  r.UpdateArrange()
  r.Undo_EndBlock("ZP De-Breath: pulisci Take Volume Envelope", -1)
  S.env_applied = false
  S.env_rev = S.env_rev + 1
  S.status = cleared > 0 and string.format("Ripristinate a 0.0 dB %d Take Volume Envelope.", cleared) or "Nessuna Take Volume Envelope attiva."
end

local function preview_breath(idx)
  local w = S.all_breaths[idx]
  if not w or not w.entry then return end
  local t_start = math.max(w.entry.pos, w.tl_s - 0.35)
  local t_end   = math.min(w.entry.pos + w.entry.len, w.tl_s + w.b.dur + 0.35)
  if (r.GetPlayState() & 1) == 1 then
    r.SetEditCurPos(t_start, true, true)
  else
    r.SetEditCurPos(t_start, true, false)
    r.OnPlayButton()
  end
  S.preview_stop_at = t_end
end

local function file_exists(p)
  if not p or p == "" then return false end
  local f = io.open(p, "rb")
  if f then f:close(); return true end
  return false
end

local function speech_cli_path()
  local os_name = r.GetOS() or ""
  if os_name:find("Win") then
    local base = os.getenv("LOCALAPPDATA") or ((os.getenv("USERPROFILE") or "") .. "\\AppData\\Local")
    return base .. "\\ZP\\runtimes\\speech\\Scripts\\zp-speech.exe", true
  elseif os_name:find("OSX") or os_name:find("macOS") then
    return (os.getenv("HOME") or "") .. "/Library/Application Support/ZP/runtimes/speech/bin/zp-speech", false
  else
    local base = os.getenv("XDG_DATA_HOME") or ((os.getenv("HOME") or "") .. "/.local/share")
    return base .. "/zp/runtimes/speech/bin/zp-speech", false
  end
end

local function shell_q_posix(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
local function shell_q_win(s) return '"' .. tostring(s):gsub('"', '\\"') .. '"' end

local function zpwords_jobs_dir()
  local d = r.GetResourcePath() .. SEP .. "Data" .. SEP .. "ZP_DeBreath_Jobs"
  r.RecursiveCreateDirectory(d, 0)
  return d
end

local function launch_next_zpwords_job()
  local tr = S.transcribe
  if not tr then return end
  local cur = tr.queue[tr.idx]
  if not cur then return end
  local cli, is_win = speech_cli_path()
  local lang = r.GetExtState("ZP_STUDIO_SUITE", "PanelSpeechLang")
  if not lang or lang == "" then lang = r.GetExtState("ZP_Trascrizione", "speech_lang") end
  if not lang or lang == "" then lang = "it" end
  local model = r.GetExtState("ZP_STUDIO_SUITE", "PanelSpeechModel")
  if not model or model == "" then model = r.GetExtState("ZP_Trascrizione", "speech_model") or "" end
  local engine = r.GetExtState("ZP_STUDIO_SUITE", "PanelSpeechEngine") or ""
  if engine ~= "macwhisper" and engine ~= "openai-whisper" then engine = "auto" end

  local done = tr.job_dir .. SEP .. string.format("done_%d_%d", math.floor(r.time_precise() * 1000), tr.idx)
  local logf = tr.job_dir .. SEP .. string.format("log_%d_%d.txt", math.floor(r.time_precise() * 1000), tr.idx)
  os.remove(done); os.remove(logf)
  tr.done_file = done
  tr.log_file = logf
  tr.started_at = r.time_precise()
  tr.cur_bn = cur.wav:match("([^/\\]+)$") or cur.wav
  tr.cur_lang = lang

  local part = cur.out_json .. ".part"
  if is_win then
    local q = shell_q_win
    local cmd = q(cli) .. " request " .. q(cur.wav) .. " --format json --language " .. q(lang)
    if engine ~= "auto" then cmd = cmd .. " --engine " .. q(engine) end
    if model ~= "" then cmd = cmd .. " --model " .. q(model) end
    cmd = cmd .. " --output " .. q(part) .. " && move /Y " .. q(part) .. " " .. q(cur.out_json)
    -- Esito con && / || e non con %ERRORLEVEL%: cmd espande %...% quando legge la riga, prima che la
    -- trascrizione giri, quindi scriveva sempre 0 (una rigenerazione fallita contava il vecchio JSON come riuscito).
    os.execute('cmd /c start /b "" cmd /c "((' .. cmd .. ') >' .. q(logf) .. ' 2>&1 && echo 0 > ' .. q(done) .. ') || echo 1 > ' .. q(done) .. '"')
  else
    local q = shell_q_posix
    local cmd = q(cli) .. " request " .. q(cur.wav) .. " --format json --language " .. q(lang)
    if engine ~= "auto" then cmd = cmd .. " --engine " .. q(engine) end
    if model ~= "" then cmd = cmd .. " --model " .. q(model) end
    cmd = cmd .. " --output " .. q(part) .. " && /bin/mv " .. q(part) .. " " .. q(cur.out_json)
    os.execute("/usr/bin/nohup /bin/bash -c " .. q("{ " .. cmd .. " ; } >" .. q(logf) .. " 2>&1; echo $? > " .. q(done)) .. " </dev/null >/dev/null 2>&1 &")
  end

  local model_lbl = (model == "") and "predefinito" or (model:match(":(.+)$") or model):gsub("^openai_whisper%-", ""):gsub("^nvidia_", ""):gsub("%-v%d%d%d%d%d%d%d%d$", ""):gsub("_%d+MB$", "")
  S.status = string.format("ZP Speech (%d/%d, %s, %s): trascrivo %s (.zpwords.json) — 0s...", tr.idx, tr.total, model_lbl, lang, tr.cur_bn)
end

local function start_zpwords_transcription(force_regen)
  if S.transcribe then
    S.status = string.format("Trascrizione ZP Speech gia' in corso (%d/%d)...", S.transcribe.idx, S.transcribe.total)
    return
  end
  local cli = speech_cli_path()
  if not file_exists(cli) then
    S.status = "ZP Speech non installato: installalo da '33 ZP Benvenuto' (poi ripremi TRASCRIVI)."
    return
  end

  local seen, missing, already = {}, {}, 0
  local function collect_item_wav(it)
    local tk = it and r.GetActiveTake(it)
    if tk and not r.TakeIsMIDI(tk) then
      local src = r.GetMediaItemTake_Source(tk)
      local wav = src and r.GetMediaSourceFileName(src, "") or ""
      if wav ~= "" and not seen[wav] then
        seen[wav] = true
        local out_json = wav:gsub("%.[^%.\\/]+$", "") .. ".zpwords.json"
        if (not force_regen) and file_exists(out_json) then
          already = already + 1
        else
          missing[#missing + 1] = { wav = wav, out_json = out_json }
        end
      end
    end
  end

  if S.transcribe_track then
    -- Raccoglie tutti gli item della traccia (dalle tracce degli item selezionati, o dalla traccia selezionata)
    local tracks, tr_seen = {}, {}
    local n_sel = r.CountSelectedMediaItems(0)
    for i = 0, n_sel - 1 do
      local it = r.GetSelectedMediaItem(0, i)
      local tr = it and r.GetMediaItemTrack(it)
      if tr and not tr_seen[tr] then tr_seen[tr] = true; tracks[#tracks + 1] = tr end
    end
    if #tracks == 0 then
      local n_tr = r.CountSelectedTracks(0)
      for i = 0, n_tr - 1 do
        local tr = r.GetSelectedTrack(0, i)
        if tr and not tr_seen[tr] then tr_seen[tr] = true; tracks[#tracks + 1] = tr end
      end
    end
    for _, tr in ipairs(tracks) do
      local n_it = r.CountTrackMediaItems(tr)
      for j = 0, n_it - 1 do
        collect_item_wav(r.GetTrackMediaItem(tr, j))
      end
    end
  else
    local n_sel = r.CountSelectedMediaItems(0)
    for i = 0, n_sel - 1 do
      collect_item_wav(r.GetSelectedMediaItem(0, i))
    end
  end

  if #missing == 0 then
    if already > 0 then
      S.words_cache = {}
      if S.mode == "blind" then S.mode = "guided"; save_user_prefs() end
      S.sel_sig = ""
      refresh_selected_items(false)
      S.status = string.format(".zpwords.json gia' pronto (%d file%s) · GUIDATA attiva (Shift+clic su TRASCRIVI per rigenerarlo).",
        already, S.transcribe_track and " su traccia" or "")
    else
      S.status = S.transcribe_track
        and "Seleziona un item o una traccia audio da trascrivere."
        or "Seleziona prima uno o piu' item audio in timeline da trascrivere."
    end
    return
  end

  S.transcribe = {
    queue = missing,
    idx = 1,
    total = #missing,
    ok = 0,
    fail = 0,
    job_dir = zpwords_jobs_dir(),
    done_file = nil,
    log_file = nil,
    started_at = r.time_precise(),
  }
  launch_next_zpwords_job()
end

local function refresh_track_json_status()
  local tracks, tr_seen, wav_seen = {}, {}, {}
  local missing = 0
  local n_sel = r.CountSelectedMediaItems(0)
  for i = 0, n_sel - 1 do
    local it = r.GetSelectedMediaItem(0, i)
    local tr = it and r.GetMediaItemTrack(it)
    if tr and not tr_seen[tr] then tr_seen[tr] = true; tracks[#tracks + 1] = tr end
  end
  if #tracks == 0 then
    local n_tr = r.CountSelectedTracks(0)
    for i = 0, n_tr - 1 do
      local tr = r.GetSelectedTrack(0, i)
      if tr and not tr_seen[tr] then tr_seen[tr] = true; tracks[#tracks + 1] = tr end
    end
  end
  for _, tr in ipairs(tracks) do
    local n_it = r.CountTrackMediaItems(tr)
    for j = 0, n_it - 1 do
      local it = r.GetTrackMediaItem(tr, j)
      local tk = it and r.GetActiveTake(it)
      if tk and not r.TakeIsMIDI(tk) then
        local src = r.GetMediaItemTake_Source(tk)
        local wav = src and r.GetMediaSourceFileName(src, "") or ""
        if wav ~= "" and not wav_seen[wav] then
          wav_seen[wav] = true
          local out_json = wav:gsub("%.[^%.\\/]+$", "") .. ".zpwords.json"
          if not file_exists(out_json) then missing = missing + 1 end
        end
      end
    end
  end
  S.track_missing_json = missing
  if missing == 0 then S.transcribe_track = false end
end

local function poll_zpwords_transcription(now)
  local tr = S.transcribe
  if not tr or not tr.done_file then return end
  if not file_exists(tr.done_file) then
    local elapsed = math.floor(math.max(0, now - (tr.started_at or now)))
    if elapsed > 3600 then
      os.remove(tr.done_file)
      if tr.log_file then os.remove(tr.log_file) end
      S.transcribe = nil
      S.status = "ZP Speech: timeout trascrizione."
    else
      S.status = string.format("ZP Speech (%d/%d, %s): trascrivo %s (.zpwords.json) — %ds...",
        tr.idx, tr.total, tr.cur_lang or "it", tr.cur_bn or "", elapsed)
    end
    return
  end

  local txt = read_all(tr.done_file) or ""
  local log_txt = tr.log_file and (read_all(tr.log_file) or "") or ""
  os.remove(tr.done_file)
  if tr.log_file then os.remove(tr.log_file) end
  local code = tonumber(txt:match("%d+")) or 1
  local cur = tr.queue[tr.idx]
  if cur then
    S.words_cache[cur.wav] = nil
    if code == 0 and file_exists(cur.out_json) then
      tr.ok = tr.ok + 1
    else
      tr.fail = tr.fail + 1
      if log_txt ~= "" then
        r.ShowConsoleMsg("[ZP De-Breath / ZP Speech] Errore su " .. cur.wav .. ":\n" .. log_txt:sub(-800) .. "\n")
      end
    end
  end

  tr.idx = tr.idx + 1
  if tr.idx <= tr.total then
    launch_next_zpwords_job()
    return
  end

  local ok_n, fail_n = tr.ok, tr.fail
  S.transcribe = nil
  if ok_n > 0 then
    S.words_cache = {}
    if S.mode == "blind" then S.mode = "guided"; save_user_prefs() end
    S.sel_sig = ""
    refresh_selected_items(not S.analyzed)
    if S.live_env and S.env_applied then write_envelope_now(false) end
    S.status = string.format("ZP Speech OK: %d .zpwords.json creati%s · modalita' GUIDATA attiva!",
      ok_n, fail_n > 0 and string.format(" (%d errori)", fail_n) or "")
  else
    S.status = "ZP Speech: trascrizione non riuscita (verifica l'installazione da 33 ZP Benvenuto)."
  end
end

---------------------------------------------------------------------------
-- DISEGNO GUI (colori allineati all'automazione Take Volume Envelope!)
---------------------------------------------------------------------------
local W, H = 720, 612

-- Palette coerente con l'automazione Take Volume di REAPER:
--   Riduzione (Take Vol) = Rosso/Magenta (#E53E5D)
--   Sensibilita'         = Azzurro (#3B9BF5)
--   Fade S-curve         = Verde acqua (#35D49B)
--   Tail-Guard (code)    = Ambra/Oro (#F0A432)
--   Head-Guard (attacco) = Lavanda/Viola (#B880FA)
local COL_RED  = { 0.90, 0.25, 0.38 }
local COL_SENS = { 0.24, 0.64, 0.96 }
local COL_FADE = { 0.22, 0.84, 0.60 }
local COL_TAIL = { 0.94, 0.64, 0.20 }
local COL_HEAD = { 0.72, 0.50, 0.98 }

local function hit(mx, my, x, y, w, h)
  return mx >= x and mx <= x + w and my >= y and my <= y + h
end

local function draw_border(x, y, w, h)
  gfx.rect(x, y, w, 1, 1); gfx.rect(x, y + h - 1, w, 1, 1)
  gfx.rect(x, y, 1, h, 1); gfx.rect(x + w - 1, y, 1, h, 1)
end

local function draw_centered(x, y, w, str)
  local tw = gfx.measurestr(str)
  gfx.x = x + math.max(3, math.floor((w - tw) * 0.5))
  gfx.y = y
  gfx.drawstr(str)
end

local function draw_btn(mx, my, click, x, y, w, h, lbl, active, ar, ag, ab, help_txt)
  local hov = hit(mx, my, x, y, w, h)
  if hov and help_txt and help_txt ~= "" and not S.help_open and not S.input_modal and not S.confirm_modal then
    S.hover_help = help_txt
  end
  if active then
    gfx.set(ar * 0.30, ag * 0.30, ab * 0.34, 1); gfx.rect(x, y, w, h, 1)
    gfx.set(ar, ag, ab, 0.55); gfx.rect(x + 1, y + 1, w - 2, 1, 1)
    gfx.set(ar, ag, ab, 0.92); draw_border(x, y, w, h)
  elseif hov then
    gfx.set(0.18, 0.21, 0.28, 1); gfx.rect(x, y, w, h, 1)
    gfx.set(0.36, 0.42, 0.52, 1); draw_border(x, y, w, h)
  else
    gfx.set(0.13, 0.15, 0.19, 1); gfx.rect(x, y, w, h, 1)
    gfx.set(0.22, 0.25, 0.32, 1); draw_border(x, y, w, h)
  end
  gfx.setfont(1, "Arial", 12, string.byte("b"))
  if active then gfx.set(0.98, 0.99, 1, 1) else gfx.set(0.80, 0.85, 0.92, 1) end
  draw_centered(x, y + math.floor((h - 13) * 0.5), w, lbl)
  return click and hov
end

local function draw_slider(id, mx, my, down, click, x, y, w, lbl, val, min_v, max_v, fmt, col, help_txt)
  if (hit(mx, my, x, y, w, 32) or S.drag_id == id) and help_txt and help_txt ~= "" and not S.help_open and not S.input_modal and not S.confirm_modal then
    S.hover_help = help_txt
  end
  local ar, ag, ab = col[1], col[2], col[3]
  gfx.setfont(1, "Arial", 11, string.byte("b"))
  gfx.set(ar * 0.85 + 0.15, ag * 0.85 + 0.15, ab * 0.85 + 0.15, 1)
  gfx.x, gfx.y = x, y; gfx.drawstr(lbl)
  local vs = string.format(fmt, val)
  local tw = gfx.measurestr(vs)
  gfx.set(0.96, 0.98, 1, 1)
  gfx.x, gfx.y = x + w - tw, y; gfx.drawstr(vs)

  local by = y + 17
  local bh = 12
  gfx.set(0.06, 0.07, 0.10, 1); gfx.rect(x, by, w, bh, 1)
  gfx.set(0.22, 0.26, 0.34, 1); draw_border(x, by, w, bh)
  local norm = math.max(0, math.min(1, (val - min_v) / (max_v - min_v)))
  gfx.set(ar, ag, ab, 0.92); gfx.rect(x + 1, by + 2, math.max(2, math.floor((w - 2) * norm)), bh - 4, 1)

  if click and hit(mx, my, x, by - 4, w, bh + 8) then
    S.drag_id = id
    S.drag_start_x = mx
    S.drag_start_val = val
  end
  if S.drag_id == id and down then
    if (gfx.mouse_cap & 8) == 8 and S.drag_start_x and S.drag_start_val then
      -- Shift + drag: regolazione fine 4x per lavorare al singolo millisecondo
      local dx = (mx - S.drag_start_x) / (w * 4.0)
      return math.max(min_v, math.min(max_v, S.drag_start_val + dx * (max_v - min_v))), true
    end
    local n = math.max(0, math.min(1, (mx - x) / w))
    return min_v + n * (max_v - min_v), true
  end
  return val, false
end

local function fmt_ts(sec)
  local m = math.floor(sec / 60)
  local s = sec - m * 60
  return string.format("%02d:%05.2f", m, s)
end

-- Forma d'onda originale / scalata dagli inviluppi (2026-12-16, richiesta di Paolo).
-- E' la preferenza di REAPER "Scale peaks by pre-fx volume/pan and per-take envelopes"
-- (Preferenze > Aspetto > Picchi/Forme d'onda), bit 512 di "peaksedges": 0 = scala, 512 = onda originale.
-- Vale per tutta REAPER. Si legge e si scrive solo con SWS (SNM_*IntConfigVar); senza SWS il pulsante
-- spiega dove cambiarla a mano. Con l'onda originale si vede che cosa e' stato abbassato.
local PEAKS_VAR, PEAKS_BIT = "peaksedges", 512
local function peaks_api_ok()
  return r.SNM_GetIntConfigVar ~= nil and r.SNM_SetIntConfigVar ~= nil
end
local function peaks_original()
  if not peaks_api_ok() then return nil end
  local v = math.floor(r.SNM_GetIntConfigVar(PEAKS_VAR, -1))
  if v < 0 then return nil end
  return (v & PEAKS_BIT) ~= 0
end
local function toggle_peaks_original()
  if not peaks_api_ok() then
    r.MB("Per cambiarla da qui serve l'estensione SWS.\n\nA mano: Preferenze > Aspetto > Picchi/Forme d'onda,\n" ..
      "\"Scala i picchi in base al volume/pan pre-FX e agli inviluppi del take\".", "ZP De-Breath", 0)
    return
  end
  local v = math.floor(r.SNM_GetIntConfigVar(PEAKS_VAR, -1))
  if v < 0 then return end
  local orig = (v & PEAKS_BIT) == 0          -- dopo il cambio
  r.SNM_SetIntConfigVar(PEAKS_VAR, orig and (v | PEAKS_BIT) or (v & ~PEAKS_BIT))
  r.UpdateArrange()
  -- tiene allineata la spia dell'azione autonoma, se l'hai messa in una toolbar
  local act = SCRIPT_DIR .. SEP .. "ZP Onda originale (attiva-disattiva).lua"
  local fa = io.open(act, "rb")
  if fa then
    fa:close()
    local id = r.AddRemoveReaScript(true, 0, act, true)
    if id and id > 0 then r.SetToggleCommandState(0, id, orig and 1 or 0); r.RefreshToolbar2(0, id) end
  end
  S.status = orig and "Forma d'onda ORIGINALE: vedi l'audio intero, la linea dell'envelope dice dove e quanto abbassa."
    or "Forma d'onda scalata dagli envelope: mostra il volume risultante."
end

local _, _, _, SELF_CMD_ID = r.get_action_context()

local function lookup_script_cmd_id(filename)
  if filename == "41_ZP_DeBreath.lua" and SELF_CMD_ID and SELF_CMD_ID > 0 then
    return SELF_CMD_ID
  end
  if not r.GetResourcePath or not r.NamedCommandLookup then return nil end
  local kb_path = r.GetResourcePath() .. SEP .. "reaper-kb.ini"
  local f = io.open(kb_path, "rb")
  if not f then return nil end
  local target_low = filename:lower()
  local found_rs = nil
  for line in f:lines() do
    local rs_id, rest = line:match("^SCR%s+%d+%s+0%s+(%S+)%s+(.*)$")
    if rs_id and rest and rest:lower():find(target_low, 1, true) then
      found_rs = rs_id
      break
    end
  end
  f:close()
  if not found_rs then return nil end
  local cmd = r.NamedCommandLookup("_" .. found_rs)
  return (cmd and cmd > 0) and cmd or nil
end

local function shortcuts_desc_for_cmd(cmd_id)
  if not (r.CountActionShortcuts and r.GetActionShortcutDesc) then
    return "(richiede REAPER 7+)"
  end
  if not (cmd_id and cmd_id > 0) then
    return "(azione non registrata)"
  end
  local n = r.CountActionShortcuts(0, cmd_id) or 0
  local list = {}
  for i = 0, n - 1 do
    local ok, desc = r.GetActionShortcutDesc(0, cmd_id, i)
    if ok and desc and desc ~= "" then
      list[#list + 1] = desc
    end
  end
  if #list == 0 then return "(non assegnata)" end
  return table.concat(list, "  /  ")
end

local function refresh_help_shortcuts()
  S.help_shortcuts = {
    main   = shortcuts_desc_for_cmd(lookup_script_cmd_id("41_ZP_DeBreath.lua")),
    reopen = shortcuts_desc_for_cmd(lookup_script_cmd_id("ZP De-Breath - Riapri Razor (0 dB).lua")),
    close  = shortcuts_desc_for_cmd(lookup_script_cmd_id("ZP De-Breath - Chiudi Razor (4 punti).lua")),
  }
end

local function fmt_global_sc(desc)
  if not desc or desc == "" or desc:sub(1, 1) == "(" then return "" end
  return " · globale: " .. desc
end

local function loop_ui()
  S.hover_help = nil
  local L = {}
  L.win_h = math.max(460, math.floor((gfx.h or H) + 0.5))
  L.bar_w = math.max(W, math.floor((gfx.w or W) + 0.5))
  L.footer_h = 36
  L.footer_y = L.win_h - L.footer_h
  L.ly = 278
  L.lh = math.max(130, L.footer_y - L.ly - 10)
  L.row_h = 26
  L.max_rows = math.max(3, math.floor((L.lh - 28) / L.row_h))
  L.tot_b = #S.all_breaths
  L.max_scroll = math.max(0, L.tot_b - L.max_rows)
  if S.scroll > L.max_scroll then S.scroll = L.max_scroll end

  local function select_and_play_breath(idx)
    if L.tot_b == 0 then return end
    idx = math.max(1, math.min(L.tot_b, idx))
    S.sel_idx = idx
    if idx < S.scroll + 1 then
      S.scroll = idx - 1
    elseif idx > S.scroll + L.max_rows then
      S.scroll = idx - L.max_rows
    end
    preview_breath(idx)
  end

  local ch = gfx.getchar()
  if ch < 0 then return end
  if ch == 27 and not S.input_modal and not S.confirm_modal then
    if S.help_open then S.help_open = false else return end
  elseif not S.input_modal and not S.confirm_modal and not S.help_open then
    if ch == 82 or ch == 114 then -- R: Riapri Razor / Time Selection
      reopen_time_selection_zone()
      S.has_razor = (#get_active_razor_edits() > 0)
    elseif ch == 67 or ch == 99 then -- C: Chiudi Razor / Time Selection (4 punti)
      close_selection_zone()
      S.has_razor = (#get_active_razor_edits() > 0)
    elseif ch == 79 or ch == 111 then -- O: forma d'onda originale / scalata dagli envelope
      toggle_peaks_original()
    elseif ch == 1685026670 and L.tot_b > 0 then -- Freccia Giu': prossima zona e ascolta
      local next_idx = (not S.sel_idx or S.sel_idx < 1 or S.sel_idx > L.tot_b)
        and math.min(L.tot_b, S.scroll + 1)
        or math.min(L.tot_b, S.sel_idx + 1)
      select_and_play_breath(next_idx)
    elseif ch == 30064 and L.tot_b > 0 then -- Freccia Su': zona precedente e ascolta
      local prev_idx = (not S.sel_idx or S.sel_idx < 1 or S.sel_idx > L.tot_b)
        and math.min(L.tot_b, S.scroll + L.max_rows)
        or math.max(1, S.sel_idx - 1)
      select_and_play_breath(prev_idx)
    elseif ch == 32 then -- Spazio: Play/Stop zona selezionata
      if (r.GetPlayState() & 1) == 1 then
        r.OnStopButton()
        S.preview_stop_at = nil
      elseif S.sel_idx and S.sel_idx >= 1 and S.sel_idx <= L.tot_b then
        preview_breath(S.sel_idx)
      end
    end
  end

  if S.preview_stop_at then
    if (r.GetPlayState() & 1) == 1 then
      if r.GetPlayPosition() >= S.preview_stop_at then
        r.OnStopButton()
        S.preview_stop_at = nil
      end
    else
      S.preview_stop_at = nil
    end
  end

  local now = r.time_precise()
  if S.boot_pending then
    if (S.boot_frames or 0) >= 3 then
      S.boot_pending = false
      refresh_selected_items(S.boot_from_live)
      refresh_track_json_status()
      refresh_help_shortcuts()
      if S.boot_from_live then
        save_user_prefs()
        S.status = "Parametri importati da ZP De-Breath Live (in BYPASS) · " .. S.status
      end
      S.has_razor = (#get_active_razor_edits() > 0)
      S.last_poll = now
    end
  elseif now - S.last_poll > 0.35 then
    S.last_poll = now
    if S.transcribe then poll_zpwords_transcription(now) end
    refresh_selected_items(false)
    refresh_track_json_status()
    selection_apply_state(true)
    S.has_razor = (#get_active_razor_edits() > 0)
  end

  local mx, my = gfx.mouse_x, gfx.mouse_y
  local down = (gfx.mouse_cap & 1) == 1
  local raw_click = down and ((S.last_cap & 1) == 0)
  local click = (S.help_open or S.input_modal ~= nil or S.confirm_modal ~= nil) and false or raw_click
  if not down then
    S.drag_id = 0
    if S.pending_prefs or S.pending_recompute or S.pending_env then
      if S.pending_prefs then save_user_prefs(); S.pending_prefs = false end
      if S.pending_recompute then
        if S.analyzed then recompute_breaths() end
        S.pending_recompute = false
      end
      if S.pending_env then
        if S.live_env and (S.env_applied or any_existing_envelope()) then write_envelope_now(false) end
        S.pending_env = false
      end
    end
  end
  S.last_cap = gfx.mouse_cap

  if gfx.mouse_wheel ~= 0 and not S.help_open and not S.input_modal and not S.confirm_modal then
    local step = gfx.mouse_wheel > 0 and -2 or 2
    S.scroll = math.max(0, math.min(L.max_scroll, S.scroll + step))
    gfx.mouse_wheel = 0
  end

  -- Sfondo uniforme ZP Studio Suite (ZP_UI.lua)
  if ZP_UI and ZP_UI.fill_background then
    ZP_UI.fill_background()
  else
    gfx.set(0.07, 0.07, 0.09, 1); gfx.rect(0, 0, L.bar_w, L.win_h, 1)
  end

  -- Header uniforme ZP Studio Suite (icona + titolo avorio + firma Lato Cardioide + item + ?)
  gfx.set(0.095, 0.095, 0.13, 1); gfx.rect(0, 0, W, 54, 1)
  gfx.set(COL_RED[1], COL_RED[2], COL_RED[3], 0.92); gfx.rect(0, 0, W, 2, 1)
  gfx.set(0.30, 0.29, 0.40, 1); gfx.rect(0, 53, W, 1, 1)

  -- Icona onda/respiro
  gfx.set(0.28, 0.12, 0.17, 1); gfx.rect(16, 11, 32, 32, 1)
  gfx.set(COL_RED[1], COL_RED[2], COL_RED[3], 0.85); draw_border(16, 11, 32, 32)
  gfx.set(0.95, 0.88, 0.82, 1)
  gfx.line(21, 27, 25, 27); gfx.line(25, 27, 28, 18); gfx.line(28, 18, 32, 35); gfx.line(32, 35, 36, 23); gfx.line(36, 23, 40, 27); gfx.line(40, 27, 43, 27)

  gfx.setfont(1, "Arial", 18, string.byte("b")); gfx.set(0.92, 0.88, 0.78, 1)
  gfx.x, gfx.y = 58, 9; gfx.drawstr("ZP De-Breath")

  gfx.set(0.24, 0.12, 0.16, 1); gfx.rect(188, 11, 48, 17, 1)
  gfx.set(COL_RED[1], COL_RED[2], COL_RED[3], 0.85); draw_border(188, 11, 48, 17)
  gfx.setfont(1, "Arial", 10, string.byte("b")); gfx.set(0.98, 0.74, 0.80, 1)
  draw_centered(188, 13, 48, "v1.1.8")

  if ZP_UI and ZP_UI.draw_credit then
    ZP_UI.draw_credit(58, 33, 11)
  else
    gfx.setfont(1, "Arial", 11); gfx.set(0.56, 0.72, 0.86, 1)
    gfx.x, gfx.y = 58, 33; gfx.drawstr("ZP Studio Suite · latocardioide.it · dubbertools.com")
  end

  gfx.setfont(1, "Arial", 11, string.byte("b")); gfx.set(0.76, 0.84, 0.94, 1)
  local it_lbl = S.header_label
  if #it_lbl > 36 then it_lbl = it_lbl:sub(1, 33) .. "..." end
  local tw_it = gfx.measurestr(it_lbl)
  gfx.x, gfx.y = math.max(246, W - 62 - tw_it), 13; gfx.drawstr(it_lbl)

  if draw_btn(mx, my, raw_click, W - 48, 12, 32, 28, "?", S.help_open, COL_SENS[1], COL_SENS[2], COL_SENS[3],
      "Apri/chiudi Guida Rapida e scorciatoie [Esc chiude" .. fmt_global_sc(S.help_shortcuts and S.help_shortcuts.main) .. "]") then
    S.help_open = not S.help_open
    if S.help_open then refresh_help_shortcuts() end
  end

  -- Riga 1: Modalita' + Gate Pause + Preset rapidi (y = 60..86)
  if draw_btn(mx, my, click, 16, 60, 68, 26, "AUTO", S.mode == "auto", 0.24, 0.80, 0.60,
      "Modalita' AUTO: usa GUIDATA se trova .zpwords.json accanto al WAV, altrimenti ACUSTICA.") then
    S.mode = "auto"; save_user_prefs(); if S.analyzed then recompute_breaths(); if S.live_env and S.env_applied then write_envelope_now(false) end end
  end
  if draw_btn(mx, my, click, 88, 60, 78, 26, "GUIDATA", S.mode == "guided", 0.24, 0.64, 0.96,
      "Modalita' GUIDATA: usa i tempi parola-per-parola (.zpwords.json) per proteggere le parole.") then
    S.mode = "guided"; save_user_prefs(); if S.analyzed then recompute_breaths(); if S.live_env and S.env_applied then write_envelope_now(false) end end
  end
  if draw_btn(mx, my, click, 170, 60, 78, 26, "ACUSTICA", S.mode == "blind", 0.92, 0.58, 0.20,
      "Modalita' ACUSTICA: analisi diretta del segnale (RMS+ZCR+HF) con guardia doppie consonanti.") then
    S.mode = "blind"; save_user_prefs(); if S.analyzed then recompute_breaths(); if S.live_env and S.env_applied then write_envelope_now(false) end end
  end
  if draw_btn(mx, my, click, 256, 60, 118, 26, S.gate_pauses and "GATE PAUSE: ON" or "GATE PAUSE: OFF", S.gate_pauses, 0.24, 0.78, 0.72,
      "Attenua anche le pause di silenzio tra le frasi insieme ai respiri (non solo i fiati).") then
    S.gate_pauses = not S.gate_pauses; save_user_prefs(); if S.analyzed then recompute_breaths(); if S.live_env and S.env_applied then write_envelope_now(false) end end
  end
  local po = peaks_original()
  local po_lbl = (po == nil) and "ONDA: ?" or (po and "ONDA: ORIGINALE" or "ONDA: CON ENV")
  -- in testata, seconda riga a destra (la riga 1 e' piena: a 590 c'e' + SALVA)
  if draw_btn(mx, my, click, W - 174, 30, 120, 20, po_lbl, po == true, 0.96, 0.84, 0.36,
      "Mostra onda originale (vedi cosa e' abbassato) o scalata dagli envelope [tasto O]") then
    toggle_peaks_original()
  end

  local cur_preset_lbl = active_preset_label()
  if #cur_preset_lbl > 18 then cur_preset_lbl = cur_preset_lbl:sub(1, 16) .. "…" end
  if draw_btn(mx, my, click, 386, 60, 198, 26, cur_preset_lbl .. "  ▾", cur_preset_lbl ~= "Preset", COL_TAIL[1], COL_TAIL[2], COL_TAIL[3],
      "Scegli un preset di fabbrica o personale, riprendi i settaggi dall'item o elimina un preset.") then
    local user_list = load_user_presets(true)
    local cur_sig = current_settings_sig()
    local parts, slot_actions = {}, {}
    local slot = 0
    local function add_menu(label, act_obj)
      parts[#parts + 1] = label
      -- In REAPER gfx.showmenu: "" (separatore) e ">" (titolo sottomenu) NON contano;
      -- "#" (intestazione disabilitata) e tutte le voci normali avanzano slot di 1.
      if label ~= "" and label:sub(1, 1) ~= ">" then
        slot = slot + 1
        if act_obj ~= nil then slot_actions[slot] = act_obj end
      end
    end

    add_menu("#Preset di fabbrica", nil)
    for _, p in ipairs(FACTORY_PRESETS) do
      add_menu(((p.sig == cur_sig) and "!" or "") .. p.name, { kind = "apply", name = p.name, sig = p.sig })
    end
    if #user_list > 0 then
      add_menu("", nil)
      add_menu("#I tuoi preset salvati", nil)
      for _, p in ipairs(user_list) do
        add_menu(((p.sig == cur_sig) and "!" or "") .. p.name, { kind = "apply_user", name = p.name, sig = p.sig })
      end
      if S.last_user_preset and S.last_user_preset ~= "" then
        add_menu("", nil)
        add_menu("Sovrascrivi «" .. S.last_user_preset .. "» con i settaggi attuali", { kind = "overwrite", name = S.last_user_preset })
      end
    end
    local item_sig = (#S.items > 0) and get_item_applied_sig(S.items[1].item) or ""
    if item_sig ~= "" then
      add_menu("", nil)
      add_menu("Riprendi settaggi da questo item", { kind = "from_item", sig = item_sig })
    end
    if #user_list > 0 then
      add_menu("", nil)
      add_menu(">Elimina preset", nil)
      for i, p in ipairs(user_list) do
        add_menu((i == #user_list and "<" or "") .. p.name, { kind = "delete", idx = i })
      end
    end
    gfx.x, gfx.y = 386, 88
    local chosen = gfx.showmenu(table.concat(parts, "|"))
    local act = (chosen and chosen > 0) and slot_actions[chosen] or nil
    if act then
      if act.kind == "apply" or act.kind == "apply_user" then
        apply_settings_sig(act.sig, act.name)
        if act.kind == "apply_user" then S.last_user_preset = act.name end
        if #S.items > 0 then
          apply_to_take_envelope()
          S.status = "Preset «" .. act.name .. "» applicato su " .. tostring(#S.items) .. " item · " .. S.status
        else
          S.status = "Preset «" .. act.name .. "» caricato sugli slider (seleziona un item per applicarlo)."
        end
      elseif act.kind == "overwrite" then
        request_save_preset(act.name)
      elseif act.kind == "from_item" then
        apply_settings_sig(act.sig, nil)
        local pname = preset_name_for_sig(act.sig)
        S.status = pname and ("Ripresi i settaggi del preset «" .. pname .. "» dall'item.") or "Settaggi recuperati dall'item selezionato."
        if S.analyzed then recompute_breaths() end
      elseif act.kind == "delete" then
        request_delete_preset(act.idx)
      end
    end
  end
  if draw_btn(mx, my, click, 590, 60, 114, 26, "+ SALVA", false, COL_FADE[1], COL_FADE[2], COL_FADE[3],
      "Salva o sovrascrivi i settaggi attuali come preset personale.") then
    if ZP_UI and ZP_UI.draw_input_modal then
      local prefill = (S.last_user_preset and S.last_user_preset ~= "") and S.last_user_preset
        or (cur_preset_lbl ~= "Preset" and cur_preset_lbl or "")
      local existing = {}
      for _, up in ipairs(load_user_presets(true)) do
        existing[#existing + 1] = up.name
      end
      S.input_modal = {
        title             = "ZP De-Breath — Salva o sovrascrivi preset",
        label             = "Nome del settaggio (stesso nome = sovrascrive):",
        value             = prefill,
        ok_label          = "Salva preset",
        overwrite_label   = "Sovrascrivi",
        suggestions       = existing,
        suggestions_label = "Preset già salvati (clicca per sovrascrivere o farne una variante):",
        on_submit = function(val)
          request_save_preset(val)
        end,
      }
    end
  end

  -- Pannello Parametri (5 slider + Time Selection chirurgica, y = 96..226)
  gfx.set(0.10, 0.115, 0.145, 1); gfx.rect(16, 96, W - 32, 130, 1)
  gfx.set(0.19, 0.22, 0.28, 1); draw_border(16, 96, W - 32, 130)

  local total_sel_len = 0
  for _, e in ipairs(S.items) do total_sel_len = total_sel_len + (e.len or 0) end
  local defer_drag = down and (total_sel_len > 120)

  local nv, chg
  nv, chg = draw_slider(1, mx, my, down, click, 28, 106, 320, "RIDUZIONE RESPIRI (Take Vol 0..-60 dB)", S.reduction_db, -60, 0, "%.1f dB", COL_RED,
      "Attenuazione in dB su respiri e pause [Shift+drag: regolazione fine]")
  if chg then
    local nr = math.floor(nv * 2 + 0.5) * 0.5
    if nr ~= S.reduction_db then
      S.reduction_db = nr
      if defer_drag then
        S.pending_prefs, S.pending_env = true, true
      else
        save_user_prefs()
        if S.live_env and (S.env_applied or any_existing_envelope()) then write_envelope_now(false) end
      end
    end
  end

  nv, chg = draw_slider(2, mx, my, down, click, 372, 106, 320, "SENSIBILITA' RILEVAMENTO", S.sensitivity, 0, 100, "%.0f%%", COL_SENS,
      "Piu' alta rileva respiri piu' leggeri; piu' bassa e' piu' prudente [Shift+drag: fine]")
  if chg then
    local ns = math.floor(nv + 0.5)
    if ns ~= S.sensitivity then
      S.sensitivity = ns
      if defer_drag then
        S.pending_prefs, S.pending_recompute, S.pending_env = true, true, (S.live_env and S.env_applied)
      else
        save_user_prefs()
        if S.analyzed then
          recompute_breaths()
          if S.live_env and S.env_applied then write_envelope_now(false) end
        end
      end
    end
  end

  nv, chg = draw_slider(3, mx, my, down, click, 28, 146, 320, "FADE MORBIDO S-CURVE (Discesa/Risalita)", S.fade_ms, 30, 300, "%.0f ms", COL_FADE,
      "Durata delle rampe S-curve in ingresso e uscita dal taglio [Shift+drag: fine 1 ms]")
  if chg then
    local nf = math.floor(nv + 0.5)
    if nf ~= S.fade_ms then
      S.fade_ms = nf
      if defer_drag then
        S.pending_prefs, S.pending_env = true, (S.live_env and S.env_applied)
      else
        save_user_prefs()
        if S.live_env and S.env_applied then write_envelope_now(false) end
      end
    end
  end

  nv, chg = draw_slider(4, mx, my, down, click, 372, 146, 320, "GUARDIA CODE PAROLE (Tail-Guard 20-250 ms)", S.tail_guard_ms, 20, 250, "%.0f ms", COL_TAIL,
      "Margine di sicurezza dopo la fine parola per salvare consonanti finali [Shift+drag: fine 1 ms]")
  if chg then
    local ng = math.floor(nv + 0.5)
    if ng ~= S.tail_guard_ms then
      S.tail_guard_ms = ng
      if defer_drag then
        S.pending_prefs, S.pending_recompute, S.pending_env = true, true, (S.live_env and S.env_applied)
      else
        save_user_prefs()
        if S.analyzed then
          recompute_breaths()
          if S.live_env and S.env_applied then write_envelope_now(false) end
        end
      end
    end
  end

  nv, chg = draw_slider(5, mx, my, down, click, 28, 186, 320, "GUARDIA ATTACCO (Head-Guard 10-200)", S.head_guard_ms, 10, 200, "%.0f ms", COL_HEAD,
      "Margine prima della parola successiva per salvare attacchi deboli [Shift+drag: fine 1 ms]")
  if chg then
    local nh = math.floor(nv + 0.5)
    if nh ~= S.head_guard_ms then
      S.head_guard_ms = nh
      if defer_drag then
        S.pending_prefs, S.pending_recompute, S.pending_env = true, true, (S.live_env and S.env_applied)
      else
        save_user_prefs()
        if S.analyzed then
          recompute_breaths()
          if S.live_env and S.env_applied then write_envelope_now(false) end
        end
      end
    end
  end

  -- Correzione chirurgica su Razor Edit (prioritario) o Time Selection: RIAPRI (0 dB) | CHIUDI (4 punti)
  local has_ts = (get_active_time_sel() ~= nil)
  local has_rz = S.has_razor
  local rz_open_lbl  = has_rz and "RIAPRI RAZOR (0 dB)" or (has_ts and "RIAPRI TIME (0 dB)" or "RIAPRI (0 dB)")
  local rz_close_lbl = has_rz and "CHIUDI RAZOR" or (has_ts and "CHIUDI TIME SEL" or "CHIUDI SELEZIONE")
  if draw_btn(mx, my, click, 372, 190, 156, 28, rz_open_lbl, (has_rz or has_ts), COL_FADE[1], COL_FADE[2], COL_FADE[3],
      "Spiana a 0 dB la selezione Razor Edit o Time Selection [tasto R" .. fmt_global_sc(S.help_shortcuts and S.help_shortcuts.reopen) .. "]") then
    reopen_time_selection_zone()
    S.has_razor = (#get_active_razor_edits() > 0)
  end
  if draw_btn(mx, my, click, 536, 190, 156, 28, rz_close_lbl, (has_rz or has_ts), COL_RED[1], COL_RED[2], COL_RED[3],
      "Inserisce 4 punti S-curve sulla selezione Razor Edit o Time Selection [tasto C" .. fmt_global_sc(S.help_shortcuts and S.help_shortcuts.close) .. "]") then
    close_selection_zone()
    S.has_razor = (#get_active_razor_edits() > 0)
  end

  -- Barra Azioni Principali (y = 236..268)
  if draw_btn(mx, my, click, 16, 236, 134, 32, S.analyzed and "RIANALIZZA" or "1 · ANALIZZA", (not S.analyzed) and #S.items > 0, COL_SENS[1], COL_SENS[2], COL_SENS[3],
      "Analizza gli item selezionati e aggiorna l'elenco di respiri e pause.") then
    refresh_selected_items(true)
  end
  local app_st = selection_apply_state()
  local app_lbl, app_active, app_col
  if S.only_time_sel then
    app_lbl, app_active, app_col = "2 · APPLICA IN TIME SEL", (#S.all_breaths > 0), COL_RED
  elseif app_st == "synced" then
    app_lbl, app_active, app_col = "✓ APPLICATO (OK)", false, COL_FADE
  elseif app_st == "outdated" then
    app_lbl, app_active, app_col = "2 · AGGIORNA ENVELOPE", (#S.items > 0), COL_TAIL
  else
    app_lbl, app_active, app_col = "2 · APPLICA ENVELOPE", (#S.all_breaths > 0), COL_RED
  end
  local app_tip = (app_st == "outdated")
    and "Rianalizza gli item selezionati, aggiorna l'elenco zone sotto e riscrive la Take Volume Envelope."
    or "Scrive o aggiorna la Take Volume Envelope sugli item selezionati con le zone attive [X]."
  if draw_btn(mx, my, click, 156, 236, 192, 32, app_lbl, app_active, app_col[1], app_col[2], app_col[3], app_tip) then
    apply_to_take_envelope(app_st == "outdated")
  end
  if draw_btn(mx, my, click, 354, 236, 104, 32, "PULISCI ENV", false, 0.72, 0.34, 0.36,
      "Rimuove la Take Volume Envelope creata sugli item selezionati (ripristino via Undo).") then
    clear_take_envelopes()
  end
  if draw_btn(mx, my, click, 464, 236, 78, 32, "AZZERA", false, 0.50, 0.54, 0.62,
      "Azzera la cache di analisi ZPB3 degli item selezionati per forzare una rilettura pulita.") then
    clear_cache_for_selected()
    S.status = "Cache analisi azzerata per gli item selezionati."
  end
  local tr_lbl, tr_act, tr_r, tr_g, tr_b = "TRASCRIVI", false, 0.62, 0.48, 0.94
  if S.transcribe then
    tr_lbl, tr_act = "TRASCRIVO...", true
  elseif #S.items > 0 then
    local n_ok = 0
    for _, e in ipairs(S.items) do
      if e.words_src == "zpwords" then n_ok = n_ok + 1 end
    end
    if n_ok == #S.items then
      tr_lbl, tr_act, tr_r, tr_g, tr_b = "TRASCRITTO", true, 0.22, 0.78, 0.58
    elseif n_ok > 0 then
      tr_lbl, tr_act, tr_r, tr_g, tr_b = string.format("TRASCR. %d/%d", n_ok, #S.items), true, 0.92, 0.62, 0.22
    end
  end
  if draw_btn(mx, my, click, 548, 236, 94, 32, tr_lbl, tr_act, tr_r, tr_g, tr_b,
      "Genera .zpwords.json via ZP Speech in background per la modalita' GUIDATA [Shift+clic: rigenera]") then
    start_zpwords_transcription((gfx.mouse_cap & 8) ~= 0)
  end
  -- Flag compatto "[x] Tutti" (abilitato solo se sulla traccia mancano ancora file .zpwords.json)
  do
    local fx, fy, fw, fh = 646, 236, 58, 32
    local can_flag = (S.track_missing_json or 0) > 0 and (S.transcribe == nil)
    local f_on = can_flag and (S.transcribe_track == true)
    local hov_any = hit(mx, my, fx, fy, fw, fh)
    local hov = can_flag and hov_any
    if hov_any and not S.help_open and not S.input_modal and not S.confirm_modal then
      S.hover_help = can_flag
        and string.format("Se attivo, TRASCRIVI elabora tutti i %d WAV mancanti della traccia (non solo gli item selezionati).", S.track_missing_json)
        or "Tutti i WAV della traccia hanno gia' il file .zpwords.json (o trascrizione in corso)."
    end
    local bx, by, bs = fx + 2, fy + 9, 14
    if f_on then
      gfx.set(0.62 * 0.35, 0.48 * 0.35, 0.94 * 0.40, 1); gfx.rect(bx, by, bs, bs, 1)
      gfx.set(0.68, 0.54, 0.98, 0.95); draw_border(bx, by, bs, bs)
      -- spunta
      gfx.set(0.98, 0.99, 1, 1)
      gfx.line(bx + 3, by + 7, bx + 6, by + 10)
      gfx.line(bx + 6, by + 10, bx + 11, by + 4)
    elseif can_flag then
      gfx.set(hov and 0.19 or 0.12, hov and 0.22 or 0.14, hov and 0.29 or 0.19, 1); gfx.rect(bx, by, bs, bs, 1)
      gfx.set(hov and 0.56 or 0.34, hov and 0.50 or 0.38, hov and 0.80 or 0.46, 1); draw_border(bx, by, bs, bs)
    else
      gfx.set(0.09, 0.10, 0.13, 1); gfx.rect(bx, by, bs, bs, 1)
      gfx.set(0.20, 0.22, 0.27, 1); draw_border(bx, by, bs, bs)
    end
    gfx.setfont(1, "Arial", 11, string.byte("b"))
    if f_on then
      gfx.set(0.94, 0.90, 1.0, 1)
    elseif can_flag then
      gfx.set(0.78, 0.82, 0.90, 1)
    else
      gfx.set(0.36, 0.40, 0.46, 1)
    end
    gfx.x, gfx.y = bx + bs + 5, fy + 10
    gfx.drawstr("Tutti")
    if click and hov then
      S.transcribe_track = not S.transcribe_track
      S.status = S.transcribe_track
        and string.format("Flag Tutti attivo: TRASCRIVI elaborera' tutti i %d WAV mancanti della traccia.", S.track_missing_json)
        or "Flag Tutti spento: TRASCRIVI agira' solo sugli item selezionati."
    end
  end

  -- Lista Unificata Respiri / Pause (dinamica fino alla barra di stato in fondo)
  local ly, lh, row_h, max_rows, tot_b, max_scroll = L.ly, L.lh, L.row_h, L.max_rows, L.tot_b, L.max_scroll

  gfx.set(0.085, 0.098, 0.125, 1); gfx.rect(16, ly, W - 32, lh, 1)
  gfx.set(0.19, 0.22, 0.28, 1); draw_border(16, ly, W - 32, lh)

  gfx.set(0.12, 0.14, 0.18, 1); gfx.rect(17, ly + 1, W - 34, 24, 1)
  gfx.setfont(1, "Arial", 11, string.byte("b")); gfx.set(0.62, 0.70, 0.80, 1)
  gfx.x, gfx.y = 28,  ly + 6; gfx.drawstr("ON")
  gfx.x, gfx.y = 64,  ly + 6; gfx.drawstr("#")
  gfx.x, gfx.y = 98,  ly + 6; gfx.drawstr("TIMELINE")
  gfx.x, gfx.y = 186, ly + 6; gfx.drawstr("DURATA")
  gfx.x, gfx.y = 266, ly + 6; gfx.drawstr("TIPO")
  gfx.x, gfx.y = 376, ly + 6; gfx.drawstr("PICCO")
  gfx.x, gfx.y = 466, ly + 6; gfx.drawstr("CONF.")
  draw_centered(582, ly + 6, 96, "PREASCOLTO")

  local row_w = W - 54
  if tot_b == 0 then
    gfx.setfont(1, "Arial", 13); gfx.set(0.52, 0.60, 0.70, 1)
    draw_centered(16, ly + math.floor(lh * 0.5), W - 32, S.analyzed and "Nessun respiro rilevato con queste soglie (prova ad alzare Sensibilita' o abbassare Tail-Guard)." or "Seleziona 1 o piu' item voce e premi '1 · ANALIZZA'.")
  else
    for vis = 1, max_rows do
      local idx = S.scroll + vis
      local w = S.all_breaths[idx]
      if not w then break end
      local b = w.b
      local ry = ly + 26 + (vis - 1) * row_h
      if idx == S.sel_idx then
        gfx.set(0.16, 0.22, 0.30, 1); gfx.rect(18, ry, row_w, row_h - 2, 1)
      elseif vis % 2 == 0 then
        gfx.set(0.10, 0.115, 0.145, 1); gfx.rect(18, ry, row_w, row_h - 2, 1)
      end

      -- Checkbox ON/OFF (rosso/magenta come Take Volume quando attivo!)
      local cx, cy = 28, ry + 5
      if b.enabled then gfx.set(COL_RED[1], COL_RED[2], COL_RED[3], 1) else gfx.set(0.16, 0.18, 0.22, 1) end
      gfx.rect(cx, cy, 16, 15, 1)
      gfx.set(0.32, 0.38, 0.46, 1); draw_border(cx, cy, 16, 15)
      if b.enabled then
        gfx.setfont(1, "Arial", 11, string.byte("b")); gfx.set(1, 0.96, 0.98, 1)
        draw_centered(cx, cy + 1, 16, "X")
      end
      if hit(mx, my, cx - 2, cy - 2, 22, 20) and not S.help_open and not S.input_modal and not S.confirm_modal then
        S.hover_help = "Attiva o esclude questa zona dall'envelope (aggiorna subito se applicato)."
      end
      if click and hit(mx, my, cx - 2, cy - 2, 22, 20) then
        b.enabled = not b.enabled
        if S.live_env and S.env_applied then write_envelope_now(true) end
      end

      gfx.setfont(1, "Arial", 12)
      if b.enabled then gfx.set(0.92, 0.96, 1, 1) else gfx.set(0.46, 0.52, 0.60, 1) end
      gfx.x, gfx.y = 64,  ry + 5; gfx.drawstr(tostring(idx))
      gfx.x, gfx.y = 98,  ry + 5; gfx.drawstr(fmt_ts(w.tl_s))
      gfx.x, gfx.y = 186, ry + 5; gfx.drawstr(string.format("%d ms", math.floor(b.dur * 1000 + 0.5)))
      if b.kind == "PAUSA" then gfx.set(COL_SENS[1], COL_SENS[2], COL_SENS[3], 1) else gfx.set(COL_TAIL[1], COL_TAIL[2], COL_TAIL[3], 1) end
      gfx.x, gfx.y = 266, ry + 5; gfx.drawstr(b.kind or "RESPIRO")
      if b.enabled then gfx.set(0.86, 0.92, 0.98, 1) else gfx.set(0.46, 0.52, 0.60, 1) end
      gfx.x, gfx.y = 376, ry + 5; gfx.drawstr(string.format("%.1f dB", b.rms_db))

      local bx = 466
      gfx.set(0.06, 0.07, 0.10, 1); gfx.rect(bx, ry + 7, 74, 10, 1)
      gfx.set(COL_FADE[1], COL_FADE[2], COL_FADE[3], 0.9); gfx.rect(bx + 1, ry + 8, math.max(2, math.floor(72 * (b.score or 0.5))), 8, 1)
      gfx.setfont(1, "Arial", 10); gfx.set(0.74, 0.82, 0.90, 1)
      gfx.x, gfx.y = bx + 80, ry + 6; gfx.drawstr(string.format("%d%%", math.floor((b.score or 0.5) * 100 + 0.5)))

      local is_playing_row = (idx == S.sel_idx and S.preview_stop_at ~= nil)
      local row_hov = hit(mx, my, 52, ry, 524, row_h - 2)
      if row_hov and not S.help_open and not S.input_modal and not S.confirm_modal then
        S.hover_help = "Ascolta questa zona [Clic: play · ↑/↓: scorri e ascolta · Spazio: Play/Stop]"
      end
      if draw_btn(mx, my, click, 582, ry + 2, 96, 20, "▶ ASCOLTA", is_playing_row, COL_SENS[1], COL_SENS[2], COL_SENS[3],
          "Ascolta questa zona [Clic: play · ↑/↓: scorri e ascolta · Spazio: Play/Stop]")
        or (click and row_hov) then
        select_and_play_breath(idx)
      end
    end

    -- Barra di scorrimento laterale destra (trascinabile + clic sul binario)
    local sbx, sby, sbw, sbh = 686, ly + 28, 12, math.max(24, lh - 34)
    gfx.set(0.06, 0.07, 0.10, 1); gfx.rect(sbx, sby, sbw, sbh, 1)
    gfx.set(0.18, 0.21, 0.27, 1); draw_border(sbx, sby, sbw, sbh)
    if max_scroll > 0 then
      local thumb_h = math.max(24, math.floor(sbh * (max_rows / tot_b)))
      local travel = math.max(1, sbh - thumb_h)
      local thumb_y = sby + math.floor((S.scroll / max_scroll) * travel + 0.5)
      local hov_sb = hit(mx, my, sbx - 3, sby, sbw + 6, sbh)
      if click and hov_sb then S.drag_id = 99 end
      if S.drag_id == 99 and down then
        local norm = math.max(0, math.min(1, (my - sby - thumb_h * 0.5) / travel))
        S.scroll = math.floor(norm * max_scroll + 0.5)
        thumb_y = sby + math.floor((S.scroll / max_scroll) * travel + 0.5)
      end
      if S.drag_id == 99 or hov_sb then
        gfx.set(COL_SENS[1], COL_SENS[2], COL_SENS[3], 0.98)
      else
        gfx.set(COL_SENS[1] * 0.78, COL_SENS[2] * 0.78, COL_SENS[3] * 0.85, 0.85)
      end
      gfx.rect(sbx + 2, thumb_y + 1, sbw - 4, thumb_h - 2, 1)
    end
  end

  -- Barra stato fissa in fondo alla finestra (con contatore righe a destra, zero sovrapposizioni)
  gfx.set(0.095, 0.095, 0.13, 1); gfx.rect(0, L.footer_y, L.bar_w, L.footer_h, 1)
  gfx.set(0.30, 0.29, 0.40, 1); gfx.rect(0, L.footer_y, L.bar_w, 1, 1)
  gfx.setfont(1, "Arial", 11, string.byte("b"))
  local cnt_w = 0
  if tot_b > 0 then
    local v_from = S.scroll + 1
    local v_to = math.min(tot_b, S.scroll + max_rows)
    local cnt_s = tot_b > max_rows and string.format("%d-%d / %d", v_from, v_to, tot_b) or string.format("%d zone", tot_b)
    cnt_w = gfx.measurestr(cnt_s) + 18
    if tot_b > max_rows then gfx.set(COL_SENS[1], COL_SENS[2], COL_SENS[3], 1) else gfx.set(0.55, 0.62, 0.72, 1) end
    gfx.x, gfx.y = W - 16 - gfx.measurestr(cnt_s), L.footer_y + 12; gfx.drawstr(cnt_s)
  end
  local showing_help = (S.hover_help ~= nil and S.hover_help ~= "" and not S.input_modal and not S.confirm_modal)
  local status_txt = tostring(showing_help and S.hover_help or (S.status or ""))
  local status_max_w = math.max(120, W - 32 - cnt_w)
  if gfx.measurestr(status_txt) > status_max_w then
    while #status_txt > 4 and gfx.measurestr(status_txt .. "...") > status_max_w do
      status_txt = status_txt:sub(1, -2)
    end
    status_txt = status_txt .. "..."
  end
  if showing_help then gfx.set(0.98, 0.90, 0.64, 1) else gfx.set(0.74, 0.86, 0.96, 1) end
  gfx.x, gfx.y = 16, L.footer_y + 12; gfx.drawstr(status_txt)

  -- Overlay Guida Rapida (?)
  if S.help_open then
    if not S.help_shortcuts then refresh_help_shortcuts() end
    local sc = S.help_shortcuts or { main = "(non assegnata)", reopen = "(non assegnata)", close = "(non assegnata)" }
    local hx, hy, hw, hh = 26, 40, W - 52, math.min(544, L.win_h - 68)
    gfx.set(0.05, 0.055, 0.08, 0.96); gfx.rect(hx, hy, hw, hh, 1)
    gfx.set(COL_SENS[1], COL_SENS[2], COL_SENS[3], 0.95); gfx.rect(hx, hy, hw, 3, 1)
    gfx.set(0.34, 0.36, 0.48, 1); draw_border(hx, hy, hw, hh)

    gfx.setfont(1, "Arial", 16, string.byte("b")); gfx.set(0.92, 0.88, 0.78, 1)
    gfx.x, gfx.y = hx + 18, hy + 14; gfx.drawstr("ZP De-Breath — Guida Rapida")

    local y0 = hy + 44
    local function hsec(title, col, lines)
      gfx.setfont(1, "Arial", 12, string.byte("b")); gfx.set(col[1], col[2], col[3], 1)
      gfx.x, gfx.y = hx + 18, y0; gfx.drawstr(title); y0 = y0 + 17
      gfx.setfont(1, "Arial", 11); gfx.set(0.86, 0.89, 0.94, 1)
      for _, ln in ipairs(lines) do
        gfx.x, gfx.y = hx + 22, y0; gfx.drawstr(ln); y0 = y0 + 15
      end
      y0 = y0 + 8
    end

    hsec("1. MODALITA' AUTO / GUIDATA (WHISPER) / ACUSTICA", COL_SENS, {
      "· ACUSTICA: istantanea, lavora sull'audio (RMS+ZCR+HF) e protegge le doppie italiane (< 150 ms).",
      "· GUIDATA (ZP Speech .zpwords.json): premi TRASCRIVI per generare i tempi parola-per-parola in background",
      "  (Shift+clic su TRASCRIVI per rigenerarlo); protegge vocali sussurrate, doppie e finali s/f/t/p/k/c/z.",
      "· AUTO: usa GUIDATA se trova .zpwords.json accanto al WAV, altrimenti passa subito ad ACUSTICA."
    })
    hsec("2. GUARDIE (HEAD / TAIL) E FADE S-CURVE", COL_TAIL, {
      "· TAIL-GUARD (20-250 ms): protegge la coda parola (puoi lasciare un accenno naturale di fiato).",
      "· HEAD-GUARD (10-200 ms): protegge l'attacco parola (consonanti deboli s/f/p/h).",
      "· Se Head + Tail superano lo spazio di un respiro, quel respiro viene saltato (priorita' alla parola)."
    })
    hsec("3. CORREZIONE CHIRURGICA SU RAZOR EDIT / TIME SELECTION", COL_HEAD, {
      "· RIAPRI RAZOR (0 dB) [tasto R]: spiana a 0.0 dB la zona Razor Edit (o Time Selection) con raccordi 15 ms.",
      "· CHIUDI RAZOR (4 punti) [tasto C]: inserisce 4 punti S-curve con Attenuazione e Rampa correnti."
    })
    hsec("4. RITOCCHI A MANO SULLA TAKE VOLUME ENVELOPE (REAPER)", COL_FADE, {
      "· Tasto destro + trascina attorno ai punti -> seleziona un buco -> trascina o premi Canc per toglierlo.",
      "· Shift + Click sulla linea = nuovo punto · Option + Click sul punto = elimina · Cache ZPB3 automatica."
    })
    hsec("5. FORMA D'ONDA ORIGINALE O SCALATA [tasto O]", COL_SENS, {
      "· ONDA: ORIGINALE = audio intero; la linea dell'envelope dice dove e quanto abbassa (vedi i punti sospetti).",
      "· ONDA: CON ENV = la forma d'onda segue il volume risultante. Vale per tutta REAPER (serve SWS)."
    })
    hsec("6. SCORCIATOIE RILEVATE (FINESTRA + ACTION LIST REAPER)", COL_HEAD, {
      "· Finestra attiva: [↑/↓] Scorri e ascolta  ·  [Spazio] Play/Stop  ·  [R] Riapri  ·  [C] Chiudi  ·  [O] Onda",
      "· Globali REAPER (anche a finestra chiusa):",
      "    Apri / Chiudi De-Breath: " .. sc.main,
      "    Riapri Razor (0 dB): " .. sc.reopen,
      "    Chiudi Razor (4 punti): " .. sc.close,
    })

    if ZP_UI and ZP_UI.open_help then
      if draw_btn(mx, my, raw_click, hx + 18, hy + hh - 42, 224, 28, "APRI GUIDA HTML COMPLETA", false, COL_SENS[1], COL_SENS[2], COL_SENS[3]) then
        ZP_UI.open_help("tool-41")
      end
    end
    if draw_btn(mx, my, raw_click, hx + hw - 110, hy + hh - 42, 92, 28, "CHIUDI", true, COL_RED[1], COL_RED[2], COL_RED[3]) then
      S.help_open = false
    end
  end

  if S.input_modal and ZP_UI and ZP_UI.draw_input_modal then
    local mw_val = gfx.mouse_wheel or 0
    if mw_val ~= 0 then gfx.mouse_wheel = 0 end
    local act, val = ZP_UI.draw_input_modal(S.input_modal, raw_click, ch, mw_val)
    if act then
      local cb = S.input_modal.on_submit
      S.input_modal = nil
      if act == "ok" and cb then cb(val) end
    end
  elseif S.confirm_modal and ZP_UI and ZP_UI.draw_confirm_modal then
    local mw_val = gfx.mouse_wheel or 0
    if mw_val ~= 0 then gfx.mouse_wheel = 0 end
    local choice = ZP_UI.draw_confirm_modal(S.confirm_modal, raw_click, mw_val, ch)
    if choice then
      local cb = S.confirm_modal.on_confirm
      S.confirm_modal = nil
      if choice == "ok" and cb then cb() end
    end
  end

  gfx.update()
  if S.boot_pending then S.boot_frames = (S.boot_frames or 0) + 1 end
  r.defer(loop_ui)
end

load_user_prefs()
gfx.init("ZP Studio Suite - ZP De-Breath (v1.1.8)", W, H)
S.boot_from_live = import_from_live_jsfx()
S.boot_pending = true
S.boot_frames = 0
S.status = "Caricamento selezione..."
loop_ui()
