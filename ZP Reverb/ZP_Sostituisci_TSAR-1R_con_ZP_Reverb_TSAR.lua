-- @description ZP - Sostituisci TSAR-1R con ZP Reverb TSAR (JSFX)
-- @author ZP Suite by Paolo Balestri
-- @version 1.2.0
-- @changelog
--   Trova ZP Reverb TSAR sia nella cartella della ZP Suite (Effects/ZP Suite/ZP Reverb, installazione ReaPack)
--   sia nella vecchia cartella Effects/ZP Reverb.
--   Inserisce ZP Reverb TSAR (il riverbero ora si chiama cosi'); riconosce come gia' convertite anche le istanze del vecchio ZP Reverb 1R.
--   Riconosce il TSAR-1R dall'identificativo del plugin e non confonde ZP Reverb TSAR con l'originale.
--   Si puo' rilanciare: le istanze gia' convertite vengono saltate.
--   Il nuovo riverbero eredita bypass e Wet del TSAR-1R; lo stato salvato si ritrova anche per nome preset.
--   Controlla prima di iniziare che ZP Reverb TSAR sia installato e segnala i TSAR-1R negli FX di take/ingresso.
-- @about
--   Cerca nel progetto aperto ogni istanza del Softube TSAR-1R Reverb, inserisce subito dopo
--   "ZP Reverb TSAR" (JSFX) con i parametri convertiti e lascia l'originale BYPASSATO e OFFLINE
--   nella catena (niente viene cancellato). Tutto in un unico passo di Undo.
--   Ordine dei valori: 1) parametri letti dal plugin se e' online, 2) stato salvato noto
--   (per FXID o per nome preset, tabelle in testa allo script),
--   3) valori di fabbrica + avviso.
--   Il nuovo ZP Reverb TSAR eredita dal TSAR-1R: bypass attivo/disattivo e manopola Wet della catena.
--   ZP Suite by Paolo Balestri.

local TITLE = "ZP Reverb TSAR"
-- Percorsi relativi a <risorse REAPER>/Effects, in ordine di preferenza:
-- prima l'installazione della ZP Suite (ReaPack / sincronizza_reaper.sh), poi la vecchia cartella sciolta.
local JS_FILES = {
  "ZP Suite/ZP Reverb/ZP Reverb TSAR.jsfx",
  "ZP Reverb/ZP Reverb TSAR.jsfx",
}
local JS_CANDIDATES = {} -- riempito da main() con il percorso trovato

-- Stati TSAR-1R normalizzati (0..1) noti.
-- Decodificati dal chunk VST3 di un progetto di lavoro (preset "Salotto reverberato").
-- Il chunk Softube e' compresso (zstd): non si decodifica da Lua, per questo serve questa tabella.
local SALOTTO = {
  label = "Salotto reverberato",
  pre = 0.32619035, time = 0.31976151, color = 0.0, mix = 0.22500032, out = 0.75,
}
-- Chiave: FXID dell'istanza ("{...}" maiuscolo). Vuota nel repo pubblico: identificherebbe progetti di clienti.
local KNOWN_BY_FXID = {
}
-- Chiave: nome preset in minuscolo. Vale anche se l'FX e' stato copiato in un altro progetto (FXID nuovo).
local KNOWN_BY_PRESET = {
  ["salotto reverberato"] = SALOTTO,
}
local TSAR_DEFAULTS = { label = "default TSAR-1R", pre = 0.0, time = 0.25, color = 0.5, mix = 1.0, out = 0.75 }

-- Conversioni normalizzato TSAR -> unita' ZP Reverb TSAR.
-- Tarate sui preset di fabbrica Softube (5/10/50 ms, Studio/Room/Hall/Large Hall): approssimate.
local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end
local function conv_pre(x)   return clamp(138 * (math.max(0, x) ^ 1.465), 0, 200) end -- ms
local function conv_time(x)  return clamp(0.25 * 32 ^ x, 0.2, 10) end                 -- s
local function conv_color(x) return clamp((x - 0.5) * 200, -100, 100) end             -- -100..+100
local function conv_mix(x)   return clamp(x * 100, 0, 100) end                        -- %
local function conv_out(x)   return clamp((x - 0.75) * 32, -24, 12) end               -- dB

local function msg(s) reaper.ShowConsoleMsg(tostring(s) .. "\n") end

local function num_in(s)
  if not s then return nil end
  local n = s:gsub(",", "."):match("[-+]?%d*%.?%d+")
  return n and tonumber(n) or nil
end

local function fx_name(tr, fx)
  local _, name = reaper.TrackFX_GetFXName(tr, fx, "")
  return name or ""
end

local function fx_ident(tr, fx)
  local ok, ident = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_ident")
  return ok and ident or ""
end

-- Riconosce ZP Reverb TSAR e anche il vecchio nome ZP Reverb 1R (istanze gia' convertite).
local function is_zp_reverb(tr, fx)
  local s = (fx_ident(tr, fx) .. " " .. fx_name(tr, fx)):lower()
  return s:find("zp reverb tsar", 1, true) ~= nil or s:find("zp reverb 1r", 1, true) ~= nil
end

local function looks_like_tsar(s)
  s = s:lower()
  return s:find("tsar%-1r") ~= nil or s:find("tsar_1r") ~= nil or s:find("ts1r") ~= nil
end

-- Il TSAR-1R si riconosce dall'identificativo del plugin (file .vst3/.component),
-- che non cambia se l'FX viene rinominato. Il nome serve solo come ripiego.
-- Esclude i JSFX: la descrizione di ZP Reverb TSAR contiene "TSAR-1R".
local function is_tsar(tr, fx)
  local ident = fx_ident(tr, fx)
  if ident:lower():find("^js:") or ident:lower():find("%.jsfx") or is_zp_reverb(tr, fx) then return false end
  if ident ~= "" then return looks_like_tsar(ident) end
  local name = fx_name(tr, fx)
  if name:find("^JS") then return false end
  return looks_like_tsar(name)
end

-- Gia' convertito da una corsa precedente: TSAR offline e subito dopo c'e' ZP Reverb TSAR.
local function already_converted(tr, fx)
  return reaper.TrackFX_GetOffline(tr, fx)
     and fx + 1 < reaper.TrackFX_GetCount(tr)
     and is_zp_reverb(tr, fx + 1)
end

-- Dal chunk della traccia: blocco dell'FX con quel FXID -> nome preset e Wet.
local function chunk_info(tr, guid)
  local info = {}
  if guid == "" then return info end
  local ok, chunk = reaper.GetTrackStateChunk(tr, "", false)
  if not ok then return info end
  local at = chunk:find("FXID " .. guid, 1, true)
  if not at then return info end
  -- Il blocco di un FX va dalla sua riga BYPASS fino alla BYPASS successiva (o fine catena).
  local start, pos = 1, 1
  while true do
    local b = chunk:find("\n%s*BYPASS ", pos)
    if not b or b > at then break end
    start, pos = b, b + 1
  end
  -- ...e si ferma alla riga WAK che chiude l'FX, cosi' non sconfina negli item della traccia.
  local wak = chunk:find("\n%s*WAK ", at)
  local stop = (wak and (chunk:find("\n", wak + 1) or #chunk)) or chunk:find("\n%s*BYPASS ", at) or #chunk
  local block = chunk:sub(start, stop)
  local preset = block:match('\n%s*PRESETNAME "([^"]*)"') or block:match("\n%s*PRESETNAME ([^\r\n]+)")
  if preset then info.preset = preset:gsub("%s+$", "") end
  local wet = block:match("\n%s*WET ([-%d%.]+)")
  if wet then info.wet = tonumber(wet) end
  return info
end

-- Legge i parametri dal plugin vivo (se e' online). Ritorna tabella in unita' JSFX o nil.
local function read_live(tr, fx)
  if reaper.TrackFX_GetOffline(tr, fx) then return nil end
  local n = reaper.TrackFX_GetNumParams(tr, fx)
  if n < 5 then return nil end -- plugin non caricato (licenza/PACE): niente parametri veri
  local by = {}
  for p = 0, n - 1 do
    local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "")
    local _, fv = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
    local key = (pn or ""):lower():gsub("%s+$", "")
    by[key] = { norm = reaper.TrackFX_GetParamNormalized(tr, fx, p), fmt = fv or "" }
  end
  local function get(key, idx)
    if by[key] then return by[key] end
    return { norm = reaper.TrackFX_GetParamNormalized(tr, fx, idx), fmt = "" }
  end
  local P, T, C, M, O = get("predelay", 0), get("reverb time", 1), get("color", 2), get("reverb mix", 3), get("output vol", 4)
  local v, src = {}, {}
  -- Predelay
  local pf, n1 = P.fmt:lower(), num_in(P.fmt)
  if n1 and pf:find("ms") then v.pre = n1; src.pre = "display"
  elseif n1 and pf:find("s") then v.pre = n1 * 1000; src.pre = "display"
  else v.pre = conv_pre(P.norm); src.pre = "stima" end
  -- Time
  local tf, n2 = T.fmt:lower(), num_in(T.fmt)
  if n2 and tf:find("ms") then v.time = n2 / 1000; src.time = "display"
  elseif n2 and tf:find("s") then v.time = n2; src.time = "display"
  else v.time = conv_time(T.norm); src.time = "stima" end
  -- Color, Mix, Out
  v.color = conv_color(C.norm)
  local n4 = num_in(M.fmt)
  if n4 and M.fmt:find("%%") then v.mix = n4 else v.mix = conv_mix(M.norm) end
  local of, n5 = O.fmt:lower(), num_in(O.fmt)
  if of:find("inf") then v.out = -24; src.out = "display"
  elseif n5 and of:find("db") then v.out = n5; src.out = "display"
  else v.out = conv_out(O.norm); src.out = "stima" end
  v.pre  = clamp(v.pre, 0, 200)
  v.time = clamp(v.time, 0.2, 10)
  v.mix  = clamp(v.mix, 0, 100)
  v.out  = clamp(v.out, -24, 12)
  v.label = string.format("letto dal plugin (pre %s, time %s, out %s)", src.pre, src.time, src.out)
  return v
end

local function from_norm(st)
  return { pre = conv_pre(st.pre), time = conv_time(st.time), color = conv_color(st.color),
           mix = conv_mix(st.mix), out = conv_out(st.out), label = st.label }
end

local function add_js(tr, pos)
  for _, name in ipairs(JS_CANDIDATES) do
    local idx = reaper.TrackFX_AddByName(tr, name, false, -1000 - pos)
    if idx and idx >= 0 then
      if is_zp_reverb(tr, idx) then return idx end
      reaper.TrackFX_Delete(tr, idx) -- inserito qualcosa di diverso: annulla
    end
  end
  return -1
end

local function set_and_check(tr, js, p, val)
  reaper.TrackFX_SetParam(tr, js, p, val)
  local got = reaper.TrackFX_GetParam(tr, js, p)
  return math.abs(got - val) <= math.max(0.01, math.abs(val) * 0.001)
end

local function track_label(tr)
  if tr == reaper.GetMasterTrack(0) then return "MASTER" end
  local _, name = reaper.GetTrackName(tr)
  local num = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER"))
  return string.format("%d \"%s\"", num, name)
end

-- ------------------------------------------------------------------ main
local function main()
  reaper.ClearConsole()

  local js_file
  for _, rel in ipairs(JS_FILES) do
    if reaper.file_exists(reaper.GetResourcePath() .. "/Effects/" .. rel) then js_file = rel; break end
  end
  if not js_file then
    reaper.ShowMessageBox("ZP Reverb TSAR non e' installato.\n\nInstallalo con ReaPack (ZP Suite, categoria ZP Reverb)" ..
      " oppure copia \"ZP Reverb TSAR.jsfx\" in:\n" ..
      reaper.GetResourcePath() .. "/Effects/ZP Suite/ZP Reverb/\n\npoi rilancia lo script.", TITLE, 0)
    return
  end
  JS_CANDIDATES = { "JS:" .. js_file, "JS:" .. (js_file:gsub("%.jsfx$", "")), "ZP Reverb TSAR" }

  local found, skipped, elsewhere = {}, 0, 0
  for t = -1, reaper.CountTracks(0) - 1 do
    local tr = (t < 0) and reaper.GetMasterTrack(0) or reaper.GetTrack(0, t)
    -- dall'ultimo al primo: inserire dopo un FX non sposta quelli che lo precedono
    for fx = reaper.TrackFX_GetCount(tr) - 1, 0, -1 do
      if is_tsar(tr, fx) then
        if already_converted(tr, fx) then skipped = skipped + 1
        else found[#found + 1] = { tr = tr, fx = fx } end
      end
    end
    -- FX di ingresso (registrazione/monitoraggio): solo segnalati
    for fx = 0, reaper.TrackFX_GetRecCount(tr) - 1 do
      if is_tsar(tr, 0x1000000 + fx) then elsewhere = elsewhere + 1 end
    end
  end
  -- FX di take: solo segnalati
  for i = 0, reaper.CountMediaItems(0) - 1 do
    local item = reaper.GetMediaItem(0, i)
    for k = 0, reaper.CountTakes(item) - 1 do
      local take = reaper.GetTake(item, k)
      if take then
        for fx = 0, reaper.TakeFX_GetCount(take) - 1 do
          local _, name = reaper.TakeFX_GetFXName(take, fx, "")
          if looks_like_tsar(name or "") and not (name or ""):find("^JS") then elsewhere = elsewhere + 1 end
        end
      end
    end
  end

  local note = ""
  if skipped > 0 then note = note .. string.format("\n\n%d istanze gia' convertite verranno saltate.", skipped) end
  if elsewhere > 0 then
    note = note .. string.format("\n\nATTENZIONE: %d TSAR-1R negli FX di take o di ingresso: " ..
      "questi NON vengono toccati, vanno sostituiti a mano.", elsewhere)
  end

  if #found == 0 then
    reaper.ShowMessageBox("Nessuna istanza di TSAR-1R da convertire nelle catene FX delle tracce." .. note, TITLE, 0)
    return
  end

  local lines = {}
  for i, f in ipairs(found) do
    if i > 12 then lines[#lines + 1] = string.format("  ... e altre %d", #found - 12); break end
    lines[#lines + 1] = string.format("  Traccia %s, FX %d", track_label(f.tr), f.fx + 1)
  end
  local ok = reaper.ShowMessageBox(
    string.format("Trovate %d istanze di TSAR-1R:\n%s\n\nPer ognuna verra' inserito ZP Reverb TSAR subito dopo, " ..
      "con i parametri convertiti, e il TSAR-1R restera' nella catena BYPASSATO e OFFLINE.%s\n\nProcedere?",
      #found, table.concat(lines, "\n"), note),
    TITLE, 1)
  if ok ~= 1 then return end

  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local done, failed, warned = 0, 0, 0
  msg("ZP Reverb TSAR - sostituzione TSAR-1R")
  msg(string.rep("-", 60))
  for _, f in ipairs(found) do
    local tr, fx = f.tr, f.fx
    local tname = track_label(tr)
    local guid = (reaper.TrackFX_GetFXGUID(tr, fx) or ""):upper()
    local was_enabled = reaper.TrackFX_GetEnabled(tr, fx)
    local info = chunk_info(tr, guid)

    local v = read_live(tr, fx)
    if not v then
      local st = KNOWN_BY_FXID[guid] or (info.preset and KNOWN_BY_PRESET[info.preset:lower()])
      if st then v = from_norm(st)
      else
        v = from_norm(TSAR_DEFAULTS)
        v.label = v.label .. "  !! plugin offline e stato non noto: CONTROLLARE A ORECCHIO"
        warned = warned + 1
      end
    end

    local js = add_js(tr, fx + 1)
    if js < 0 then
      failed = failed + 1
      msg(string.format("[ERRORE] Traccia %s: impossibile caricare ZP Reverb TSAR (controlla Effects/ZP Suite/ZP Reverb/).", tname))
    else
      local bad = {}
      local vals = { v.pre, v.time, v.color, v.mix, v.out }
      local names = { "Predelay", "Time", "Color", "Mix", "Out" }
      for p = 0, 4 do
        if not set_and_check(tr, js, p, vals[p + 1]) then bad[#bad + 1] = names[p + 1] end
      end
      -- eredita la manopola Wet della catena e lo stato di bypass
      if info.wet and info.wet < 0.9999 then
        local wi = reaper.TrackFX_GetParamFromIdent and reaper.TrackFX_GetParamFromIdent(tr, js, ":wet") or -1
        if wi and wi >= 0 then reaper.TrackFX_SetParam(tr, js, wi, info.wet) end
      end
      reaper.TrackFX_SetEnabled(tr, js, was_enabled)
      reaper.TrackFX_SetEnabled(tr, fx, false)
      reaper.TrackFX_SetOffline(tr, fx, true)
      done = done + 1

      msg(string.format("Traccia %s  FX #%d  %s", tname, fx + 1, guid))
      if info.preset then msg(string.format("   preset TSAR: %s", info.preset)) end
      msg(string.format("   origine valori: %s", v.label))
      msg(string.format("   Predelay %.1f ms | Time %.2f s | Color %+.0f | Mix %.1f %% | Out %+.1f dB",
        v.pre, v.time, v.color, v.mix, v.out))
      if info.wet and info.wet < 0.9999 then msg(string.format("   Wet catena: %.0f %%", info.wet * 100)) end
      if not was_enabled then msg("   Il TSAR-1R era bypassato: anche ZP Reverb TSAR e' inserito bypassato.") end
      if #bad > 0 then
        warned = warned + 1
        msg("   !! valori non applicati correttamente: " .. table.concat(bad, ", "))
      end
      msg("   TSAR-1R lasciato in catena: bypass + offline.")
    end
  end
  msg(string.rep("-", 60))
  msg(string.format("Fatto: %d sostituiti, %d errori, %d da controllare, %d gia' convertiti saltati.",
    done, failed, warned, skipped))
  if elsewhere > 0 then msg(string.format("ATTENZIONE: %d TSAR-1R in FX di take/ingresso non toccati.", elsewhere)) end
  msg("Ctrl/Cmd+Z annulla tutto.")
  reaper.PreventUIRefresh(-1)
  reaper.TrackList_AdjustWindows(false)
  reaper.Undo_EndBlock("ZP: sostituisci TSAR-1R con ZP Reverb TSAR", done > 0 and -1 or 0)
end

main()
