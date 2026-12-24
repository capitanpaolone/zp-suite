-- @noindex
-- ZP Suite by Paolo Balestri
-- ZP Studio Suite — ZP De-Breath: logica pura (nessuna dipendenza reaper.*, collaudabile con lua5.4).
-- Rilevamento unificato Respiri + Pause (v0.2.0):
--   * Fonde pause silenziose e respiri contigui in un'unica valle continua (niente "spilli" verticali!).
--   * Modalita' GUIDATA (con .zpwords.json parola-per-parola): protegge l'interno delle parole con
--     tail-guard fonetico sulle consonanti finali.
--   * Modalita' AL BUIO / ACUSTICA (o quando c'e' solo .srt di frase): rileva direttamente dall'audio
--     tutte le zone non-parlato (respiri + pause) tra una parola e l'altra, anche dentro cue SRT lunghi.
--   * Genera punti Take Volume Envelope con fade morbidi asimmetrici (discesa lenta dopo la parola che
--     sfuma nel fiato, risalita pronta ma morbida prima dell'attacco successivo) e curva S-curve (shape=5).

local M = {}

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function M.db_to_lin(db)
  if db <= -120 then return 0.0 end
  return 10 ^ (db / 20.0)
end

function M.lin_to_db(x)
  if x <= 1e-12 then return -120.0 end
  return 20.0 * math.log(x, 10)
end

local function median(vals)
  if #vals == 0 then return -24.0 end
  local cp = {}
  for i = 1, #vals do cp[i] = vals[i] end
  table.sort(cp)
  local mid = math.floor(#cp / 2)
  if #cp % 2 == 1 then return cp[mid + 1] end
  return 0.5 * (cp[mid] + cp[mid + 1])
end

local function percentile(vals, p)
  if #vals == 0 then return -60.0 end
  local cp = {}
  for i = 1, #vals do cp[i] = vals[i] end
  table.sort(cp)
  local idx = clamp(math.floor((#cp - 1) * p + 1.5), 1, #cp)
  return cp[idx]
end

local function has_soft_tail(word_text)
  if not word_text or word_text == "" then return false end
  local clean = tostring(word_text):lower():gsub("[%p%s]+$", "")
  local last = clean:sub(-1)
  return last == "s" or last == "f" or last == "t" or last == "p" or last == "k"
      or last == "c" or last == "z" or last == "x" or last == "h" or last == "d"
end

-- Maschera parole usata SOLO quando abbiamo timestamp reali parola-per-parola (.zpwords.json).
-- Complessita' O(W + F) tramite indicizzazione diretta sui frame (istantanea anche su 1+ ora di audio).
-- Restituisce:
--   word_mask: true sui frame coperti da una parola trascritta (senza estenderla sui fiati pre-parola)
--   soft_tail_mask: true attorno alla fine di parole con consonante finale delicata (s/f/t/p/k/c/z/x/h/d)
local function build_word_mask(frames, words, opts)
  local mask, soft_tail = {}, {}
  local nf = frames and #frames or 0
  if nf == 0 or not words or #words == 0 then return mask, soft_tail end
  local t0 = frames[1].t or 0
  local fd = frames[1].dur or 0.01
  if fd <= 0 then fd = 0.01 end
  local inv_fd = 1.0 / fd

  for _, w in ipairs(words) do
    local ws = w.s or 0
    local we = w.e or 0
    if we > ws then
      local i0 = math.floor((ws - t0) * inv_fd) + 1
      local i1 = math.ceil((we - t0) * inv_fd)
      if i0 < 1 then i0 = 1 end
      if i1 > nf then i1 = nf end
      for i = i0, i1 do
        local f = frames[i]
        if (f.t + f.dur) > ws and f.t < we then
          mask[i] = true
        end
      end
    end
    if has_soft_tail(w.text) then
      local s0 = we - 0.12
      local s1 = we + 0.18
      local j0 = math.floor((s0 - t0) * inv_fd) + 1
      local j1 = math.ceil((s1 - t0) * inv_fd)
      if j0 < 1 then j0 = 1 end
      if j1 > nf then j1 = nf end
      for j = j0, j1 do
        local f = frames[j]
        if (f.t + f.dur) > s0 and f.t < s1 then
          soft_tail[j] = true
        end
      end
    end
  end
  return mask, soft_tail
end

function M.estimate_levels(frames)
  local all_db, loud_db = {}, {}
  local nf = frames and #frames or 0
  -- Su file lunghi (es. 45 min = 270k frame) campiona in modo uniforme ~8000 frame:
  -- stessi percentili/mediana entro 0.1 dB ma 100x piu' veloce!
  local stride = (nf > 12000) and math.max(1, math.floor(nf / 8000)) or 1
  for i = 1, nf, stride do
    local d = frames[i].rms_db or -120
    if d > -110 then
      all_db[#all_db + 1] = d
    end
  end
  if #all_db == 0 then
    return -72.0, -18.0
  end
  local floor_db = percentile(all_db, 0.12)
  local p85 = percentile(all_db, 0.85)
  for _, d in ipairs(all_db) do
    if d >= p85 - 12.0 then
      loud_db[#loud_db + 1] = d
    end
  end
  local speech_db = #loud_db > 0 and median(loud_db) or math.max(floor_db + 18.0, -20.0)
  if speech_db < floor_db + 10.0 then
    speech_db = floor_db + 18.0
  end
  return floor_db, speech_db
end

-- Rileva respiri e pause lunghe come valli continue.
-- opts:
--   mode: "auto" | "guided" | "blind"
--   words_exact: boolean (true per .zpwords.json parola-per-parola; false per .srt di frase)
--   sensitivity: 0..100 (default 60)
--   gate_pauses: boolean (default true — abbassa anche le pause silenziose/lunghe insieme ai respiri)
--   min_dur_ms: durata minima di una valle respiro/pausa (default 110 ms)
--   tail_guard_ms: guardia sulle code/attacchi di parola (default 45 ms)
function M.detect_breaths(frames, words, opts)
  opts = opts or {}
  if not frames or #frames == 0 then
    return {}, { mode_used = "blind", floor_db = -72, speech_db = -18 }
  end

  local exact_words = (words and #words > 0) and (opts.words_exact ~= false)
  local req_mode = opts.mode or "auto"
  local use_guided = (req_mode == "guided" and exact_words) or (req_mode == "auto" and exact_words)
  local gate_pauses = (opts.gate_pauses ~= false)
  local sens = clamp(opts.sensitivity or 60, 0, 100) / 100.0
  local frame_dur = frames[1].dur or 0.01

  local floor_db, speech_db = M.estimate_levels(frames)
  local word_mask, soft_tail_mask = {}, {}
  if use_guided then
    word_mask, soft_tail_mask = build_word_mask(frames, words, opts)
  end

  -- Soglia sotto la quale un frame e' considerato NON-PARLATO (respiro o pausa):
  -- Con sensitivity 0% -> speech_db - 18 dB (molto cauto)
  -- Con sensitivity 60% -> speech_db - 12 dB (equilibrato)
  -- Con sensitivity 100% -> speech_db - 7.5 dB (prende anche respiri forti vicino al parlato)
  local valley_thr = speech_db - (18.0 - sens * 10.5)
  local breath_floor = math.max(floor_db + (4.5 - sens * 2.5), -70.0)

  -- Espandi la maschera parlato con tail_guard dopo (fino a 250 ms) e lead_guard/head_guard prima (fino a 200 ms)
  local speech_pad_frames = math.max(1, math.floor((math.min(250, (opts.tail_guard_ms or 60)) / 1000.0) / frame_dur + 0.5))
  local lead_pad_frames   = math.max(1, math.floor((math.min(200, (opts.lead_guard_ms or 30)) / 1000.0) / frame_dur + 0.5))
  local fric_extra_frames = math.max(1, math.floor(0.025 / frame_dur + 0.5))

  local is_speech = {}
  for i, f in ipairs(frames) do
    local d = f.rms_db or -120
    local z = f.zcr or 0
    local hf = f.hf_ratio or 0
    -- Un respiro vero su microfono da studio e' rumore d'aria debole (< speech_db - 11.5 dB),
    -- MAI una sibilante forte ('S', 'SC', 'Z', es. "SMS", "sulla", "secondo") che sta a -3..-9 dB dal parlato.
    local pure_hiss = (d < speech_db - 11.5) and (z > 0.16) and (hf > 0.45)
    local acoustic_speech = (d > valley_thr) and (not pure_hiss)
    if use_guided then
      -- In GUIDATA (Whisper / WhisperKit): i timestamp parola possono anticipare di 200-600 ms
      -- inglobando il fiato pre-parola, oppure incollare parole contigue senza gap.
      -- L'audio decide sempre dove inizia/finisce la voce (cosi' si prendono i fiati pre-parola e tutti i fiati
      -- piccoli tra parole); Whisper protegge vocali/sussurri vocalizzati (bassa ZCR/HF) dentro la parola.
      local soft_voiced_in_word = word_mask[i] and (z >= 0.012 and z < 0.08) and (hf < 0.18)
        and (d > valley_thr - 5.0) and (d > floor_db + 10.0)
      is_speech[i] = acoustic_speech or soft_voiced_in_word
    else
      is_speech[i] = acoustic_speech
    end
  end

  -- Espandi la maschera parlato con tail_guard dopo (+25 ms su finali s/f/t/p/k/c/z/x/h/d in guidata) e lead_guard prima
  local protected = {}
  for i = 1, #frames do
    if is_speech[i] then
      protected[i] = true
      local tail_pad = speech_pad_frames + ((use_guided and soft_tail_mask[i]) and fric_extra_frames or 0)
      for k = math.max(1, i - lead_pad_frames), math.min(#frames, i + tail_pad) do
        protected[k] = true
      end
    end
  end

  -- Raggruppa i frame NON protetti in valli continue (pause + respiri contigui fusi insieme!)
  local raw = {}
  local cur_s, cur_e, max_db, sum_db, sum_z, sum_hf, breath_cnt, cnt = nil, nil, -120, 0, 0, 0, 0, 0
  for i, f in ipairs(frames) do
    if not protected[i] then
      local d = f.rms_db or -120
      local z = f.zcr or 0
      local hf = f.hf_ratio or 0
      if not cur_s then
        cur_s = f.t
        max_db, sum_db, sum_z, sum_hf, breath_cnt, cnt = -120, 0, 0, 0, 0, 0
      end
      cur_e = f.t + f.dur
      if d > max_db then max_db = d end
      sum_db = sum_db + d
      sum_z  = sum_z + z
      sum_hf = sum_hf + hf
      if d >= breath_floor then breath_cnt = breath_cnt + 1 end
      cnt = cnt + 1
    elseif cur_s then
      raw[#raw + 1] = {
        s = cur_s, e = cur_e,
        max_db = max_db,
        rms_db = sum_db / cnt,
        zcr = sum_z / cnt,
        hf = sum_hf / cnt,
        has_breath = (breath_cnt >= 3),
      }
      cur_s = nil
    end
  end
  if cur_s then
    raw[#raw + 1] = {
      s = cur_s, e = cur_e,
      max_db = max_db,
      rms_db = sum_db / cnt,
      zcr = sum_z / cnt,
      hf = sum_hf / cnt,
      has_breath = (breath_cnt >= 3),
    }
  end

  -- Unisci micro-valli molto vicine (< 50 ms)
  local merge_gap = (opts.merge_gap_ms or 50) / 1000.0
  local merged = {}
  for _, seg in ipairs(raw) do
    local prev = merged[#merged]
    if prev and (seg.s - prev.e) <= merge_gap then
      prev.e = seg.e
      prev.max_db = math.max(prev.max_db, seg.max_db)
      prev.rms_db = math.max(prev.rms_db, seg.rms_db)
      prev.has_breath = prev.has_breath or seg.has_breath
      prev.zcr = math.max(prev.zcr, seg.zcr)
      prev.hf = math.max(prev.hf, seg.hf)
    else
      merged[#merged + 1] = seg
    end
  end

  -- Helper per misurare la durata dell'isola di parlato subito prima o subito dopo una valle
  -- (serve a distinguere una pausa vera tra frasi da un'occlusione di doppia consonante muta
  -- o sillaba finale soffiata intra-parola, es. "dappertutt-o", "fa-tto", "a-ppena").
  local function speech_island_before(seg_s)
    local idx = math.floor(seg_s / frame_dur + 0.5)
    local j = math.min(#frames, idx)
    -- Salta eventuale pad tail_guard fino al vero parlato (is_speech)
    local max_back = math.max(1, j - speech_pad_frames - 4)
    while j >= max_back and not is_speech[j] do j = j - 1 end
    if j < max_back or not is_speech[j] then return 0.0 end
    local run = 0
    while j >= 1 and is_speech[j] do
      run = run + 1
      j = j - 1
    end
    return run * frame_dur
  end

  local function speech_island_after(seg_e)
    local idx = math.floor(seg_e / frame_dur + 0.5) + 1
    local j = math.max(1, idx)
    local max_fwd = math.min(#frames, j + lead_pad_frames + 4)
    while j <= max_fwd and not is_speech[j] do j = j + 1 end
    if j > max_fwd or not is_speech[j] then return 0.0, false end
    local run = 0
    while j <= #frames and is_speech[j] do
      run = run + 1
      j = j + 1
    end
    -- Verifica se dopo questa sillaba segue una pausa/silenzio (tipica sillaba finale di parola, es. "-to" di "dappertutto")
    local silent_tail = 0
    local k = j
    while k <= #frames and k < j + 12 and not is_speech[k] do
      silent_tail = silent_tail + 1
      k = k + 1
    end
    local ends_word = (j > #frames) or (silent_tail >= 6)
    return run * frame_dur, ends_word
  end

  local min_breath_dur = (opts.min_dur_ms or 150) / 1000.0
  local min_pause_dur  = (opts.min_pause_ms or 300) / 1000.0
  local breaths = {}

  -- Helper guidata O(log W): verifica se una valle breve cade interamente DENTRO una singola parola Whisper
  local nw = (use_guided and words) and #words or 0
  local function strictly_inside_one_word(seg_s, seg_e)
    if nw == 0 then return false end
    -- Ricerca binaria sull'ultima parola con w.s < seg_s
    local lo, hi, cand = 1, nw, 0
    while lo <= hi do
      local mid = math.floor((lo + hi) * 0.5)
      if (words[mid].s or 0) < seg_s then
        cand = mid
        lo = mid + 1
      else
        hi = mid - 1
      end
    end
    for k = math.max(1, cand - 1), math.min(nw, cand + 1) do
      local w = words[k]
      if w.s and w.e and (seg_s > w.s + 0.08) and (seg_e < w.e - 0.08) then
        return true
      end
    end
    return false
  end

  for _, seg in ipairs(merged) do
    local dur = seg.e - seg.s
    local keep = false
    local kind = "RESPIRO"

    -- Protezione intra-parola (doppie consonanti occlusive -tt-/-pp-/-cc- e sillabe finali soffiate):
    -- 1) Se la valle e' breve (< 160 ms) e incastrata tra due segmenti parlati (es. "carret - to" anche in mezzo alla frase),
    --    e' un'occlusione geminata italiana (90-145 ms), NON un respiro.
    -- 2) In GUIDATA, se cade strettamente dentro una singola parola Whisper (< 200 ms), e' intra-parola.
    -- 3) Se la valle e' breve/media (< 380 ms) e subito dopo c'e' solo una sillaba finale isolata (es. "dappertutt - o"),
    --    NON e' una pausa tra frasi e NON va messa alcuna envelope in mezzo alla parola!
    local is_intraword_closure = false
    if dur < 0.38 then
      local prev_sp = speech_island_before(seg.s)
      local next_sp, next_ends_word = speech_island_after(seg.e)
      if prev_sp >= 0.08 and next_sp > 0.015 then
        if dur < 0.16 and (not seg.has_breath or dur < 0.15) then
          -- Occlusione geminata intra-parola anche in mezzo a una frase ("il carret-to passa")
          is_intraword_closure = true
        elseif use_guided and dur < 0.20 and strictly_inside_one_word(seg.s, seg.e) then
          -- Occlusione confermata da Whisper dentro una singola parola
          is_intraword_closure = true
        elseif prev_sp >= 0.10 and (not seg.has_breath) and next_sp <= 0.24 and next_ends_word then
          -- Occlusione muta prima della vocale/sillaba finale di parola ("dappertutt - o", "fa - tto")
          is_intraword_closure = true
        elseif prev_sp >= 0.10 and seg.has_breath and dur < 0.22 and next_sp <= 0.18 and next_ends_word then
          -- Rilascio soffiato/aspirato prima della sillaba finale
          is_intraword_closure = true
        end
      end
    end

    if not is_intraword_closure then
      if seg.has_breath and dur >= min_breath_dur then
        keep = true
        kind = dur >= 0.70 and "PAUSA+FIATO" or "RESPIRO"
      elseif gate_pauses and dur >= min_pause_dur then
        keep = true
        kind = "PAUSA"
      end
    end
    if keep then
      local snr_sc = clamp((seg.max_db - floor_db) / 20.0, 0.25, 1.0)
      local dur_sc = clamp(dur / 0.40, 0.35, 1.0)
      local score  = clamp(0.55 * snr_sc + 0.45 * dur_sc, 0, 1)
      breaths[#breaths + 1] = {
        s = seg.s,
        e = seg.e,
        dur = dur,
        rms_db = seg.max_db,
        kind = kind,
        score = score,
        enabled = true,
      }
    end
  end

  return breaths, {
    mode_used = use_guided and "guided" or "blind",
    floor_db = floor_db,
    speech_db = speech_db,
    valley_thr = valley_thr,
  }
end

-- Genera punti Take Volume Envelope con fade morbidi asimmetrici:
--   * fade_in_dip (discesa dopo fine parola) = fade_ms (es. 90 ms — morbido se la parola sfuma nel fiato)
--   * fade_out_dip (risalita prima della parola successiva) = 0.55 * fade_ms (min 30 ms — pronto ma senza click)
--   * Se la valle e' piu' corta dei due fade, scala i fade proporzionalmente dentro la valle (mai tagli netti).
function M.build_envelope_points(breaths, opts)
  opts = opts or {}
  local red_db = clamp(opts.reduction_db or -14.0, -60.0, 0.0)
  local att_lin = M.db_to_lin(red_db)
  local fade_dn = clamp((opts.fade_ms or 100) / 1000.0, 0.025, 0.350)
  local fade_up = math.max(0.030, fade_dn * 0.50)
  local item_len = opts.item_len or 1e9

  local active = {}
  for _, b in ipairs(breaths or {}) do
    if b.enabled ~= false and b.e > b.s then
      active[#active + 1] = { s = math.max(0, b.s), e = math.min(item_len, b.e) }
    end
  end
  table.sort(active, function(a, b) return a.s < b.s end)
  if #active == 0 then return {} end

  -- Unisci valli che si sovrapporrebbero con i fade
  local merged = {}
  for _, a in ipairs(active) do
    local prev = merged[#merged]
    if prev and (a.s - prev.e) < (fade_up + fade_dn * 0.4) then
      prev.e = math.max(prev.e, a.e)
    else
      merged[#merged + 1] = { s = a.s, e = a.e }
    end
  end

  local pts = {}
  for _, b in ipairs(merged) do
    -- Il fade di discesa parte dal bordo valle (gia' protetto da Tail-Guard) e scende dolcemente per fade_dn;
    -- quello di risalita apre dolcemente per fade_up fino al bordo parola successiva.
    local ext_dn = math.min(fade_dn * 0.25, 0.040)
    local ext_up = math.min(fade_up * 0.30, 0.025)
    local t0 = math.max(0.0, b.s - ext_dn)
    local t3 = math.min(item_len, b.e + ext_up)
    local span = t3 - t0

    local f_dn = fade_dn
    local f_up = fade_up
    if f_dn + f_up > span * 0.90 then
      local sc = (span * 0.90) / (f_dn + f_up)
      f_dn = f_dn * sc
      f_up = f_up * sc
    end

    local t1 = t0 + f_dn
    local t2 = t3 - f_up

    pts[#pts + 1] = { t = t0, gain = 1.0 }
    pts[#pts + 1] = { t = t1, gain = att_lin }
    if t2 > t1 + 0.002 then
      pts[#pts + 1] = { t = t2, gain = att_lin }
    end
    pts[#pts + 1] = { t = t3, gain = 1.0 }
  end
  return pts
end

return M
