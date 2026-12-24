-- Test logica pura di ZP_DeBreath.lua v0.2.0 (nessuna dipendenza reaper.*)
local dir = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")
local root = dir .. "/../../ZP Studio Suite/"
local DB = dofile(root .. "ZP_DeBreath.lua")

local function assert_eq(a, b, msg)
  if a ~= b then
    error(string.format("%s: atteso %s, ottenuto %s", msg or "assert_eq", tostring(b), tostring(a)), 2)
  end
end

-- Timeline sintetica 5.0 s a step di 10 ms:
--   0.00..0.30: silenzio (-65 dB)
--   0.30..0.65: RESPIRO 1 (-34 dB, ZCR 0.18, HF 0.55) -> fuso con silenzio iniziale = valle unica!
--   0.70..1.80: PAROLA 1 "casas" (-16 dB) + coda fricativa "s" 1.80..1.84 (-30 dB)
--   1.85..2.00: silenzio (-65 dB)
--   2.00..2.18: RESPIRO 2 (-35 dB) -> fuso con silenzio 1.85..2.00 = valle unica 1.85..2.18!
--   2.22..3.20: PAROLA 2 "piano" (-17 dB)
--   3.20..3.70: PAUSA LUNGA silenziosa (500 ms, -65 dB) -> gate-ata se gate_pauses=true!
--   3.70..4.40: PAROLA 3 "fine" (-16 dB)
local frames = {}
for i = 0, 449 do
  local t = i * 0.01
  local f = { t = t, dur = 0.01, rms_db = -65, zcr = 0.02, hf_ratio = 0.10 }
  if t >= 0.30 and t < 0.65 then
    f.rms_db, f.zcr, f.hf_ratio = -34, 0.18, 0.55
  elseif t >= 0.70 and t < 1.80 then
    f.rms_db, f.zcr, f.hf_ratio = -16, 0.04, 0.14
  elseif t >= 1.80 and t < 1.84 then
    f.rms_db, f.zcr, f.hf_ratio = -30, 0.25, 0.70
  elseif t >= 2.00 and t < 2.18 then
    f.rms_db, f.zcr, f.hf_ratio = -35, 0.16, 0.50
  elseif t >= 2.22 and t < 3.20 then
    f.rms_db, f.zcr, f.hf_ratio = -17, 0.04, 0.15
  elseif t >= 3.70 and t < 4.40 then
    f.rms_db, f.zcr, f.hf_ratio = -16, 0.04, 0.14
  end
  frames[#frames + 1] = f
end

local words = {
  { s = 0.70, e = 1.80, text = "casas" },
  { s = 2.22, e = 3.20, text = "piano" },
  { s = 3.70, e = 4.40, text = "fine" },
}

-- 1. GUIDATA esatta (.zpwords.json) + gate_pauses=true: deve trovare 3 valli (respiro1, respiro2, pausa lunga)
local b_g, info_g = DB.detect_breaths(frames, words, { mode = "auto", words_exact = true, sensitivity = 60, gate_pauses = true })
assert_eq(info_g.mode_used, "guided", "auto con parole esatte usa guided")
assert_eq(#b_g, 3, "deve trovare 2 respiri + 1 pausa lunga")
assert_eq(b_g[3].kind, "PAUSA", "terza valle deve essere PAUSA")
-- La coda "s" di "casas" (1.80..1.84) deve essere protetta: valle 2 inizia dopo 1.84
assert(b_g[2].s >= 1.84, "tail-guard deve proteggere la fricativa finale 's'")

-- 2. Modalita' ACUSTICA / SRT (words_exact = false): deve comunque trovare tutte e 3 le valli!
local b_b, info_b = DB.detect_breaths(frames, words, { mode = "auto", words_exact = false, sensitivity = 60, gate_pauses = true })
assert_eq(info_b.mode_used, "blind", "SRT senza parole esatte usa analisi acustica")
assert_eq(#b_b, 3, "acustica deve trovare tutte e 3 le valli (respiri + pausa)")

-- 3. Punti envelope con fade morbidi asimmetrici e ordine crescente
local pts = DB.build_envelope_points(b_g, { reduction_db = -14, fade_ms = 90, item_len = 4.5 })
assert(#pts >= 12, "3 valli devono generare punti envelope morbidi")
for i = 2, #pts do
  assert(pts[i].t >= pts[i - 1].t, "tempi envelope devono essere crescenti")
end
-- Fade di discesa deve essere piu' dolce (lungo) della risalita
local dn1 = pts[2].t - pts[1].t
local up1 = pts[4].t - pts[3].t
assert(dn1 > up1, "fade discesa deve essere piu' lento della risalita")

-- 4. Protezione doppia consonante occlusiva intra-parola ("dappertutt - o"):
--    0.00..0.40: "dappertu-" (-16 dB)
--    0.40..0.72: occlusione muta "-tt-" (320 ms, -65 dB)
--    0.72..0.85: rilascio + vocale finale "-to" (130 ms, -18 dB)
--    0.85..1.50: pausa vera dopo la parola (650 ms, -65 dB)
--    1.50..2.10: parola successiva (-16 dB)
local gframes = {}
for i = 0, 209 do
  local t = i * 0.01
  local f = { t = t, dur = 0.01, rms_db = -65, zcr = 0.02, hf_ratio = 0.10 }
  if t < 0.40 then f.rms_db, f.zcr, f.hf_ratio = -16, 0.04, 0.14
  elseif t >= 0.72 and t < 0.85 then f.rms_db, f.zcr, f.hf_ratio = -18, 0.05, 0.16
  elseif t >= 1.50 then f.rms_db, f.zcr, f.hf_ratio = -16, 0.04, 0.14
  end
  gframes[#gframes + 1] = f
end
local bg_gem = DB.detect_breaths(gframes, nil, { mode = "blind", sensitivity = 60, gate_pauses = true, tail_guard_ms = 30, lead_guard_ms = 20 })
assert_eq(#bg_gem, 1, "deve ignorare l'occlusione 'dappertutt-o' e gate-are solo la pausa vera dopo la parola")
assert(bg_gem[1].s >= 0.85, "l'envelope deve stare solo dopo la vocale finale '-to'")

-- 5. Protezione doppia consonante in mezzo alla frase ("il carret [130 ms] to passa") anche con preset stretto (Head 10 / Tail 32):
--    0.00..0.45: "il carret-" (-16 dB)
--    0.45..0.58: occlusione "-tt-" (130 ms, lieve soffio/rumore -38 dB)
--    0.58..1.20: "-to passa subito" (-16 dB, nessuna pausa dopo "-to")
--    1.20..1.80: pausa vera dopo la frase (600 ms, -65 dB)
--    1.80..2.20: frase successiva (-16 dB)
local mframes = {}
for i = 0, 219 do
  local t = i * 0.01
  local f = { t = t, dur = 0.01, rms_db = -16, zcr = 0.04, hf_ratio = 0.14 }
  if t >= 0.45 and t < 0.58 then
    f.rms_db, f.zcr, f.hf_ratio = -38, 0.16, 0.48
  elseif t >= 1.20 and t < 1.80 then
    f.rms_db, f.zcr, f.hf_ratio = -65, 0.02, 0.10
  end
  mframes[#mframes + 1] = f
end
local bg_mid = DB.detect_breaths(mframes, nil, { mode = "blind", sensitivity = 55, gate_pauses = true, tail_guard_ms = 32, lead_guard_ms = 10 })
assert_eq(#bg_mid, 1, "deve ignorare la doppia 'carret-to' (130 ms) in mezzo alla frase e tenere solo la pausa finale")
assert(bg_mid[1].s >= 1.20, "la doppia 'carret-to' non deve mai ricevere un'envelope")

print("TUTTI OK")
