-- Render & Copy con piu' progetti aperti in tab: a quale progetto appartiene cosa.
local path = 'ZP Studio Suite/render_copy/ZP_RenderCopy.lua'
local f = assert(io.open(path, 'rb')); local src = f:read('a'); f:close()
local fails = 0
local function check(name, cond) print((cond and 'ok   ' or 'FAIL ') .. name); if not cond then fails = fails + 1 end end

local projects, active = {}, 1
local env = setmetatable({}, {__index = _G}); env._G = env
env.ZP_RENDER_COPY_TEST = true
local Lingua = dofile('ZP Studio Suite/ZP_Lingua.lua')
env.dofile = function() return { T = Lingua.T } end
env.reaper = {
  GetResourcePath = function() return '/risorse' end,
  GetOS = function() return 'macOS-arm64' end,
  get_action_context = function() return false, '', 0, 0 end,
  EnumProjects = function(i)
    local p = projects[i == -1 and active or (i + 1)]
    if p then return p.id, p.fn end
  end,
}
local M = assert(load(src, '@' .. path, 't', env))()

local A = {'A', '/lavori/Spot Falco/Spot Falco.rpp'}
local B = {'B', '/lavori/EP02/EP02 MASTER.RPP'}
local C = {'C', '/lavori/EP02/MASTER.rpp'}
check('coda: trova il progetto dal nome del file accodato',
  M.queued_owner('/r/QueuedRenders/qrender_261116_101500_Spot Falco.rpp', {A, B}) == A)
check('coda: fra due nomi che chiudono il file vince il piu\' lungo',
  M.queued_owner('/r/QueuedRenders/qrender_261116_101500_EP02 MASTER.rpp', {C, B}) == B)
check('coda: un nome che e\' solo la coda di un altro non basta',
  M.queued_owner('/r/QueuedRenders/qrender_261116_101500_GRANDMASTER.rpp', {C}) == nil)
check('coda: nessun progetto aperto corrisponde', M.queued_owner('/r/QueuedRenders/qrender_1_2_Altro.rpp', {A, B}) == nil)
check('coda: progetto non salvato ignorato', M.queued_owner('/r/QueuedRenders/qrender_1_2_X.rpp', {{'U', ''}}) == nil)

check('chiave: percorso del file', M.project_key('A', 'C:\\lavori\\x.rpp') == M.project_key('Z', 'C:/lavori/x.rpp'))
check('chiave: progetti non salvati distinti', M.project_key('P1', '') ~= M.project_key('P2', ''))
check('nome: senza estensione', M.project_label('/a/b/EP02 MASTER.RPP') == 'EP02 MASTER')
check('nome: non salvato', M.project_label('') == 'progetto non salvato')
check('dentro la consegna', M.is_inside('/consegne/EP02/a.wav', '/consegne/EP02') and not M.is_inside('/consegne/EP02 bis/a.wav', '/consegne/EP02'))

-- Progetto di lavoro: in primo piano un progetto normale = quello; in primo piano un
-- progetto accodato = il suo progetto d'origine, anche se l'ultimo usato era un altro.
projects = {{id = 'A', fn = A[2]}, {id = 'B', fn = B[2]}, {id = 'Q', fn = '/r/QueuedRenders/qrender_261116_101500_EP02 MASTER.rpp'}}
active = 1
local p, fn, q = M.work_project(); check('tab 1 in primo piano', p == 'A' and q == nil)
active = 3
p, fn, q = M.work_project(); check('coda del progetto 2 mentre l\'ultimo usato era il progetto 1', p == 'B' and q == 'Q')
active = 2
p = M.work_project(); check('passo al progetto 2', p == 'B')
projects[3].fn = '/r/QueuedRenders/qrender_261116_101500_Sconosciuto.rpp'; active = 3
p, fn, q = M.work_project(); check('coda senza corrispondenza: resta l\'ultimo progetto usato', p == 'B' and q == 'Q')

-- Versioni dei file con lo stesso nome in consegna
check('versione 1 = nome com\'e\'', M.version_path('/c/Spot.wav', 1) == '/c/Spot.wav')
check('versione 2 prima dell\'estensione', M.version_path('/c/Spot.wav', 2) == '/c/Spot (vers 2).wav')
check('nome con punti e cartella con punto', M.version_path('/c/v1.2/Spot.mix.wav', 3) == '/c/v1.2/Spot.mix (vers 3).wav')
check('senza estensione', M.version_path('/c/v1.2/Spot', 2) == '/c/v1.2/Spot (vers 2)')
do
  local present = {['/c/A.wav'] = true, ['/c/A (vers 2).wav'] = true, ['/c/A (vers 3).wav'] = true, ['/c/B (vers 2).wav'] = true}
  local function exists(path) return present[path] == true end
  local last, n = M.latest_version('/c/A.wav', exists)
  check('ultima versione presente', last == '/c/A (vers 3).wav' and n == 3)
  check('la prossima e\' la 4', M.version_path('/c/A.wav', n + 1) == '/c/A (vers 4).wav')
  last, n = M.latest_version('/c/Nuovo.wav', exists)
  check('nessun file con quel nome: si copia col nome suo', last == nil and n == 0)
  last, n = M.latest_version('/c/B.wav', exists)
  check('senza il file senza numero si riparte dal nome suo', last == nil and n == 0)
end

-- Scorrimento storico messaggi nel pannello STATO
do
  local entries = {
    {text = 'riga A1', key = 'PA'},
    {text = 'riga B1 altro progetto', key = 'PB'},
    {text = 'riga globale', key = '*'},
    {text = 'riga A2 lunga', key = 'PA'},
  }
  local function fake_wrap(s, max_w)
    if #s > max_w then return {s:sub(1, max_w), s:sub(max_w + 1)} end
    return {s}
  end
  local linesA = M.collect_log_lines(entries, 'PA', fake_wrap, 8)
  check('storico filtra progetto + generali e wrappa in ordine',
    #linesA == 5 and linesA[1] == 'riga A1' and linesA[2] == 'riga glo' and linesA[3] == 'bale' and linesA[4] == 'riga A2 ' and linesA[5] == 'lunga')
  local linesB = M.collect_log_lines(entries, 'PB', fake_wrap, 40)
  check('storico altro progetto non vede righe di PA', #linesB == 2 and linesB[1] == 'riga B1 altro progetto' and linesB[2] == 'riga globale')

  local s0, m0 = M.clamp_log_scroll(3, 4, 5)
  check('clamp: niente scroll se tutte le righe entrano', s0 == 0 and m0 == 0)
  local s1, m1 = M.clamp_log_scroll(-4, 12, 5)
  check('clamp: non scende sotto 0', s1 == 0 and m1 == 7)
  local s2, m2 = M.clamp_log_scroll(99, 12, 5)
  check('clamp: si ferma esattamente in fondo', s2 == 7 and m2 == 7)
  local s3, m3 = M.clamp_log_scroll(3.6, 12, 5)
  check('clamp: posizione intermedia valida', s3 == 4 and m3 == 7)
end

-- Filtro tipi file: Audio / Video / Documenti
do
  local def = {audio = true, video = false, docs = false}
  check('filtro default: accetta wav e MP3', M.is_allowed_file('Spot.wav', def) and M.is_allowed_file('Spot.MP3', def))
  check('filtro default: esclude video', not M.is_allowed_file('Spot.mp4', def))
  check('filtro default: esclude documenti e sidecar',
    not M.is_allowed_file('Report.pdf', def) and not M.is_allowed_file('ep.xml', def) and not M.is_allowed_file('mix.csv', def))
  check('filtro default: esclude file di progetto e nascosti',
    not M.is_allowed_file('Progetto.rpp', def) and not M.is_allowed_file('.DS_Store', def) and not M.is_allowed_file('.hidden.wav', def))

  local vid = {audio = true, video = true, docs = false}
  check('filtro video: accetta mp4, MOV, mxf',
    M.is_allowed_file('clip.mp4', vid) and M.is_allowed_file('clip.MOV', vid) and M.is_allowed_file('master.mxf', vid))
  check('filtro video: esclude pdf e rpp',
    not M.is_allowed_file('doc.pdf', vid) and not M.is_allowed_file('proj.rpp', vid))

  local docs = {audio = false, video = false, docs = true}
  check('filtro documenti: accetta pdf, xml, csv, docx, srt, json, pages, pptx, html',
    M.is_allowed_file('a.pdf', docs) and M.is_allowed_file('b.xml', docs) and M.is_allowed_file('c.csv', docs)
    and M.is_allowed_file('d.docx', docs) and M.is_allowed_file('e.srt', docs) and M.is_allowed_file('f.json', docs)
    and M.is_allowed_file('g.pages', docs) and M.is_allowed_file('h.pptx', docs) and M.is_allowed_file('i.html', docs))
  check('filtro documenti: esclude rpp, reapeaks, zp-part e nascosti',
    not M.is_allowed_file('proj.rpp', docs) and not M.is_allowed_file('a.wav.reapeaks', docs)
    and not M.is_allowed_file('tmp.zp-part', docs) and not M.is_allowed_file('.note.txt', docs))
  check('file copiato con mtime vecchio ma ctime nuovo viene rilevato',
    M.file_seen_since({mtime = 100, ctime = 500, size = 10}, 400)
    and not M.file_seen_since({mtime = 100, ctime = 200, size = 10}, 400))
end

-- Guardia anti-file audio vuoto/silenzioso
do
  check('guardia: riconosce estensioni audio e ignora documenti/video',
    M.is_audio_file('P2.mp3') and M.is_audio_file('voce.WAV') and M.is_audio_file('mix.flac')
    and not M.is_audio_file('script.pdf') and not M.is_audio_file('clip.mp4') and not M.is_audio_file('.P2.wav'))
  check('guardia: formatta durate correttamente',
    M.format_dur(73.91) == '1:14' and M.format_dur(198.49) == '3:18' and M.format_dur(nil) == '?')

  local ff_sil = '  Duration: 00:03:18.49, start: 0.025057, bitrate: 128 kb/s\n[Parsed_volumedetect_0] mean_volume: -91.0 dB\n[Parsed_volumedetect_0] max_volume: -91.0 dB\n'
  local db1, dur1 = M.parse_ffmpeg_volumedetect(ff_sil)
  check('guardia: rileva MP3 silenzioso da volumedetect ffmpeg',
    db1 == -91.0 and db1 <= M.SILENCE_MAX_DB and dur1 ~= nil and math.abs(dur1 - 198.49) < 0.05)

  local ff_ok = '  Duration: 00:01:13.91, start: 0.025057, bitrate: 128 kb/s\n[Parsed_volumedetect_0] mean_volume: -19.9 dB\n[Parsed_volumedetect_0] max_volume: -3.3 dB\n'
  local db2, dur2 = M.parse_ffmpeg_volumedetect(ff_ok)
  check('guardia: riconosce MP3 valido sopra soglia da volumedetect ffmpeg',
    db2 == -3.3 and db2 > M.SILENCE_MAX_DB and dur2 ~= nil and math.abs(dur2 - 73.91) < 0.05)

  local function write_test_wav(p, samples)
    local sr, ch, bps = 48000, 1, 16
    local data_sz = #samples * 2
    local f = assert(io.open(p, 'wb'))
    f:write(string.pack('<c4I4c4c4I4I2I2I4I4I2I2c4I4',
      'RIFF', 36 + data_sz, 'WAVE', 'fmt ', 16, 1, ch, sr, sr * ch * 2, ch * 2, bps, 'data', data_sz))
    local buf = {}
    for i = 1, #samples do buf[i] = string.pack('<i2', samples[i]) end
    f:write(table.concat(buf))
    f:close()
  end
  local p_sil = '/tmp/zp_rc_test_sil.wav'
  local p_ok  = '/tmp/zp_rc_test_ok.wav'
  local sil_s, ok_s = {}, {}
  for i = 1, 4800 do sil_s[i] = 0; ok_s[i] = (i == 2400) and 16384 or 0 end
  write_test_wav(p_sil, sil_s)
  write_test_wav(p_ok, ok_s)
  local wdb1, wdur1 = M.check_wav_peak_db(p_sil)
  local wdb2, wdur2 = M.check_wav_peak_db(p_ok)
  os.remove(p_sil); os.remove(p_ok)
  check('guardia: WAV di soli zeri segnalato come silenzioso',
    wdb1 ~= nil and wdb1 <= M.SILENCE_MAX_DB and wdur1 ~= nil and math.abs(wdur1 - 0.1) < 0.01)
  check('guardia: WAV con impulso a -6 dBFS riconosciuto valido',
    wdb2 ~= nil and math.abs(wdb2 - (-6.02)) < 0.1 and wdb2 > M.SILENCE_MAX_DB and wdur2 ~= nil and math.abs(wdur2 - 0.1) < 0.01)
end

-- La scelta lingua deve tradurre i testi di sistema senza cambiare i nomi dei progetti.
Lingua.set_lingua('en')
check('lingua EN: progetto non salvato', M.project_label('') == 'unsaved project')
check('lingua EN: nome del progetto preservato', M.project_label('/lavori/Progetto italiano.rpp') == 'Progetto italiano')
local help = assert(src:match('local HELP = %[%[(.-)%]%]'))
local translated_help = Lingua.T(help)
check('lingua EN: aiuto completo nel catalogo', translated_help ~= help and translated_help:find('1. Choose the delivery folder', 1, true) == 1)
check('lingua EN: collegamento Gestore e conferme nell’aiuto', translated_help:find('Copy ON', 1, true) and translated_help:find('continue without copying', 1, true))
Lingua.set_lingua('it')
check('lingua IT: progetto non salvato', M.project_label('') == 'progetto non salvato')
check('lingua IT: aiuto originale', Lingua.T(help) == help)

print(fails == 0 and '\nTUTTI OK' or ('\nFALLITI: ' .. fails)); os.exit(fails == 0 and 0 or 1)
