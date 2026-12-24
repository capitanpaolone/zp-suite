-- Test della logica pura di ZP Montaggio Parlato (ZP_Montaggio.lua). Dalla radice del repo:
--   lua gobbo_ricerca_battuta/test/test_montaggio.lua
local M = dofile("ZP Studio Suite/ZP_Montaggio.lua")
local failures = 0
local function eq(label, a, b)
  if a ~= b then failures = failures + 1; io.stderr:write("FAIL ", label, ": ", tostring(a), " ~= ", tostring(b), "\n") end
end
local function near(label, a, b, tol)
  if not a or math.abs(a - b) > (tol or 0.02) then failures = failures + 1; io.stderr:write("FAIL ", label, ": ", tostring(a), " ~= ", tostring(b), "\n") end
end

-- testo
eq("accenti e maiuscole", table.concat(M.tokens("Sarà PERCHÉ d’Autunno"), " "), "sara perche d autunno")
eq("numeri detti = scritti", table.concat(M.tokens("il Primo novembre, trentuno"), " "), "il 1 novembre 31")
eq("simili: una lettera", M.simili("prepara", "prepare"), true)
eq("simili: lettera in piu'", M.simili("palato", "parlato"), true)
eq("simili: parole corte no", M.simili("del", "nel"), false)
local fr = M.parse_copione("Prepara il palato… ritorna la Sagra! Gusterai i cappellacci.\nSabato 31 ci sarà la strega")
eq("frasi del copione", #fr, 4)
eq("prima frase", fr[1].text, "Prepara il palato")

-- json di ZP Speech
local doc = M.json_decode('{"segments":[{"words":[{"start_ms":1000,"end_ms":1500,"text":"Ciao"},{"start_ms":1500,"end_ms":2000,"text":"\\u00e8 l\\"uno"}]}],"x":[true,false,null,-1.5e2]}')
local w = M.words_from_transcript(doc, 10)
eq("parole lette", #w, 2); near("offset", w[1].s, 11); eq("escape", w[2].text, 'è l"uno')

-- parole finte: una lettura con rifacimento a voce
local function words_of(list)
  local out, t = {}, 0
  for _, x in ipairs(list) do
    if type(x) == "number" then t = t + x else out[#out + 1] = { s = t, e = t + 0.3, text = x }; t = t + 0.35 end
  end
  return out
end
local words = words_of({ "Allora", 1, "il", "30", "e", "31", "ottobre", 0.5, "Rifaccio", 1, "Il", "30", "e", "31", "ottobre", "e", "il", "primo", "novembre", 2,
                         "alternativa", 1, "il", "30", "e", "31", "ottobre", "e", "il", "1", "novembre" })
local frasi = M.parse_copione("Il 30 e 31 ottobre e il Primo novembre")
local p = M.plan({ words = words, frasi = frasi, len = 20 })
local tipi = {}
for _, iv in ipairs(p.interventi) do tipi[#tipi + 1] = iv.tipo end
eq("interventi", table.concat(tipi, ","), "fuori,rifacimento,comando,comando,alternativa")
local rif
for _, iv in ipairs(p.interventi) do if iv.tipo == "rifacimento" then rif = iv end end
near("rifacimento: inizio = prima versione", rif.s, words[2].s)
near("rifacimento: fine = attacco seconda", rif.e, words[8].s)
eq("un solo tratto tenuto", #p.keep, 1)
near("tenuto parte esattamente dalla seconda versione", p.keep[1].s, words[8].s)
eq("alternativa in corsia", #p.alt, 1)
-- cambiare idea: tengo il rifacimento
M.set_tieni(p, rif, true)
eq("tenendo il rifacimento, il comando resta fuori", p.stato[7], "comando")
M.set_tieni(p, rif, false)
eq("di nuovo tolto", p.stato[2], "rifatto")

-- senza copione: il rifacimento si trova lo stesso (stesse parole dopo il segnale)
local p2 = M.plan({ words = words, frasi = {}, len = 20 })
local found
for _, iv in ipairs(p2.interventi) do if iv.tipo == "rifacimento" then found = iv end end
near("senza copione: inizio", found and found.s, words[2].s)

-- comandi: dizionario e numeri
local dz = M.dizionario_da_testo("rifaccio = rifai\n# commento\nsilenzio di N secondi = silenzio\n")
eq("dizionario da testo", #dz, 2); eq("numero", dz[2][3], "#")
local tk = M.token_list(words_of({ "silenzio", "di", "quindici", "secondi" }))
local c = M.find_commands(tk, nil, {})
eq("silenzio di N", c[1] and c[1].azione, "silenzio"); eq("N", c[1] and c[1].n, 15)

-- click forti a gruppo, energia finta
local env = { hop = 0.005, pk = {}, rms = {} }
for k = 1, 2000 do env.pk[k] = -60; env.rms[k] = -62 end
for _, k in ipairs({ 1000, 1030, 1080 }) do env.pk[k] = -4 end
env.pk[1500] = -25 -- troppo debole: non e' un click
local g = M.find_clicks(env)
eq("un gruppo", #g, 1); eq("tre click", g[1] and g[1].n, 3); near("inizio gruppo", g[1] and g[1].s, 999 * 0.005)
-- attacco: salto di energia dopo il tempo di Whisper
for k = 1, 2000 do env.pk[k] = -60 end
for k = 415, 500 do env.pk[k] = -10 end
near("attacco vero", M.attack(env, 2.0), 414 * 0.005 - 0.004, 0.006)

-- frammenti: le parole affidabili restano, la parola stirata se ne va
local base = { { s = 1, e = 1.5, text = "ottobre" }, { s = 1.6, e = 5.8, text = "e" }, { s = 6, e = 6.3, text = "il" } }
local merged = M.merge_fragment(base, { { s = 1.1, e = 1.4, text = "x" }, { s = 3, e = 3.3, text = "Il" } }, { s = 1, e = 5.9 })
local t = {}; for _, x in ipairs(merged) do t[#t + 1] = x.text end
eq("frammento riempie solo i buchi", table.concat(t, " "), "ottobre Il il")

-- WAV: scrivo, leggo l'energia, taglio un frammento
local tmp = os.tmpname()
local sr, n = 8000, 8000
local body = {}
for i = 1, n do body[i] = string.pack("<i2", (i > 4000 and i < 4100) and 20000 or 0) end
local data = table.concat(body)
local fmt = string.pack("<I2I2I4I4I2I2", 1, 1, sr, sr * 2, 2, 16)
local f = io.open(tmp, "wb")
f:write("RIFF", string.pack("<I4", 4 + 8 + #fmt + 8 + #data), "WAVE", "fmt ", string.pack("<I4", #fmt), fmt, "data", string.pack("<I4", #data), data)
f:close()
local info = assert(M.wav_open(tmp))
eq("frame", info.frames, n); near("durata", info.len, 1)
local e2 = M.env_new(info.sr, 0.005)
while M.wav_read_env(info, e2, 1000) > 0 do end
M.wav_close(info)
eq("finestre", #e2.pk, 200)
near("picco nel punto giusto", e2.pk[101], M.db(20000 / 32768), 0.1)
local frag = tmp .. "_f.wav"
assert(M.wav_fragment(tmp, frag, 0.25, 0.75))
local fi = assert(M.wav_open(frag)); eq("frammento lungo mezzo secondo", fi.frames, 4000); M.wav_close(fi)
os.remove(tmp); os.remove(frag)

-- riuso SRT esistente + taglio manuale dal testo + persistenza tagli
local srt = "1\n00:00:01,000 --> 00:00:02,000\nCiao mondo nuovo\n\n2\n00:00:03,000 --> 00:00:04,000\nAltra frase\n"
local sw = M.words_from_srt(srt)
eq("SRT -> parole", #sw, 5)
near("SRT prima parola", sw[1].s, 1.0)
near("SRT ultima parola fine", sw[5].e, 4.0)
local pm = M.plan({ words = words_of({ "prima", "parola", "da", "togliere", "subito", "fine" }), frasi = {}, len = 10 })
eq("inizialmente 1 blocco tenuto", #pm.keep, 1)
M.set_manual_cut(pm, 3, 4, true)
eq("stato manuale impostato", pm.stato[3] == "manuale" and pm.stato[4] == "manuale", true)
eq("keep diviso in 2 blocchi", #pm.keep, 2)
local ser = M.serialize_manual_cuts(pm)
eq("serializzazione tagli manuali", ser, "3-4")
M.set_manual_cut(pm, 3, 4, false)
eq("ripristino manuale", pm.stato[3], "testo")
eq("restore tagli manuali", M.restore_manual_cuts(pm, ser), 1)
eq("stato ripristinato da stringa", pm.stato[4], "manuale")

-- conversioni .zpwords.json -> cue / SRT / testo Gobbo
local tdoc = M.json_decode('{"segments":[{"start_ms":1000,"end_ms":2500,"text":"Prima battuta."},{"words":[{"start_ms":4000,"end_ms":4300,"text":"Seconda"},{"start_ms":4350,"end_ms":4900,"text":"battuta."}]}]}')
local cues = M.cues_from_transcript(tdoc)
eq("cues da segments", #cues, 2)
near("cue 1 start", cues[1].start, 1.0)
near("cue 1 stop", cues[1].stop, 2.5)
eq("cue 2 testo ricomposto da words", cues[2].text, "Seconda battuta.")
near("cue 2 start", cues[2].start, 4.0)
near("cue 2 stop", cues[2].stop, 4.9)

local srt_out = M.srt_from_transcript(tdoc)
eq("srt_from_transcript include header 1 e timestamp", srt_out:find("1\n00:00:01,000 %-%-> 00:00:02,500\nPrima battuta%.") ~= nil, true)
eq("srt_from_transcript include header 2 e timestamp", srt_out:find("2\n00:00:04,000 %-%-> 00:00:04,900\nSeconda battuta%.") ~= nil, true)

local txt_out = M.text_from_transcript(tdoc)
eq("text_from_transcript aggiunge riga vuota su pausa >= 1.2s", txt_out, "Prima battuta.\n\nSeconda battuta.")

-- fallback doc.words senza doc.segments
local wdoc = M.json_decode('{"words":[{"start_ms":0,"end_ms":300,"text":"Uno"},{"start_ms":350,"end_ms":600,"text":"due"},{"start_ms":2000,"end_ms":2400,"text":"tre"}]}')
local wcues = M.cues_from_transcript(wdoc)
eq("cues da doc.words con pausa > 0.7s", #wcues, 2)
eq("wcue 1", wcues[1].text, "Uno due")
eq("wcue 2", wcues[2].text, "tre")

-- split intelligente di un segmento lungo (es. WhisperKit 25s+ con seg.words)
do
  local long_tokens = {
    "In", "questa", "lezione", "del", "corso", "analizzeremo", "in", "modo", "integrato", "i", "dati", "sociodemografici", "di", "sfondo,",
    "il", "dimensionamento", "dei", "fabbisogni", "assistenziali,", "i", "costi", "economici", "sostenuti", "dalle", "famiglie.",
    "Inoltre", "vedremo", "le", "asimmetrie", "territoriali", "e", "la", "condizione", "dei", "caregiver,",
    "delineando", "le", "linee", "guida", "per", "modelli", "integrati."
  }
  local ws, t_ms = {}, 1000
  for i, tok in ipairs(long_tokens) do
    local d_ms = 480
    ws[#ws + 1] = string.format('{"start_ms":%d,"end_ms":%d,"text":"%s"}', t_ms, t_ms + d_ms, tok)
    t_ms = t_ms + d_ms + ((i == 25 or i == 35) and 650 or 40)
  end
  local ljson = string.format('{"segments":[{"start_ms":1000,"end_ms":%d,"text":"%s","words":[%s]}]}',
    t_ms, table.concat(long_tokens, " "), table.concat(ws, ","))
  local ldoc = M.json_decode(ljson)
  local lcues = M.cues_from_transcript(ldoc)
  eq("segmento lungo spezzato in piu' cue", #lcues >= 4, true)
  local rejoined, max_dur, prev_s = {}, 0, -1
  for i, c in ipairs(lcues) do
    if c.start < prev_s then error("ordine temporale errato al cue " .. i) end
    prev_s = c.start
    local d = (c.stop or c.start) - c.start
    if d > max_dur then max_dur = d end
    for wtok in c.text:gmatch("%S+") do rejoined[#rejoined + 1] = wtok end
  end
  eq("nessuna parola persa o duplicata nello split", table.concat(rejoined, " "), table.concat(long_tokens, " "))
  eq("durata max cue <= 6.5s", max_dur <= 6.5, true)
end

-- segmento breve con seg.words resta intero
do
  local sdoc = M.json_decode('{"segments":[{"start_ms":200,"end_ms":1800,"text":"Va bene? Ciao.","words":[{"start_ms":200,"end_ms":400,"text":"Va"},{"start_ms":420,"end_ms":800,"text":"bene?"},{"start_ms":900,"end_ms":1800,"text":"Ciao."}]}]}')
  local scues = M.cues_from_transcript(sdoc)
  eq("segmento breve resta intero", #scues, 1)
  eq("testo segmento breve", scues[1].text, "Va bene? Ciao.")
end

-- apostrofi separati da WhisperKit ("l", "'assetto") non generano spazio prima dell'apostrofo
do
  local adoc = M.json_decode('{"segments":[{"start_ms":0,"end_ms":7500,"text":"x","words":[{"start_ms":0,"end_ms":200,"text":"per"},{"start_ms":250,"end_ms":400,"text":"l"},{"start_ms":400,"end_ms":900,"text":"\'assetto"},{"start_ms":950,"end_ms":7500,"text":"sociale."}]}]}')
  local acues = M.cues_from_transcript(adoc)
  eq("apostrofo unito senza spazio", acues[1].text, "per l'assetto sociale.")
end

if failures > 0 then error(failures .. " test falliti") end
print("TUTTI OK")
