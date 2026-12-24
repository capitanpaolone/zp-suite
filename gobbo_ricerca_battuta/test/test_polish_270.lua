-- Verifica anti-regressione delle rifiniture Lua/Help della ZP Suite 2.7.0:
--   1. Impostazioni ZP Speech unificate in ZP_STUDIO_SUITE tra 43/41/36/29
--   2. 43 ZP Strumenti: chiusura manuale di default + Actor/Note e Video integrati
--   3. 41 ZP De-Breath: footer fisso, lista allungabile, hover help, auto-play righe e scorciatoie live
--   4. Gobbi (02/03) e Sync: Tutti/SRT/JSON, coalesce_carry, timecode orizzontale protetto
--   5. Editing testo UTF-8 (doppio clic + Ctrl/Cmd+A/C/X/V) su 04/07/Remote e barra AIUTO/STATO
--   6. 25 SOLO Recorder: etichetta "Video" (no "Cinepresa") e finestra guida fissa scorrevole

local function read(path)
  local fh = assert(io.open(path, "rb"), "File mancante: " .. path)
  local s = fh:read("*a")
  fh:close()
  return s
end

local function has(haystack, needle, msg)
  assert(haystack:find(needle, 1, true), msg)
end

local function not_has(haystack, needle, msg)
  assert(not haystack:find(needle, 1, true), msg)
end

-- 1. Impostazioni ZP Speech unificate su tutta la Suite
local s43 = read("ZP Studio Suite/43_ZP_Strumenti.lua")
local s41 = read("ZP Studio Suite/41_ZP_DeBreath.lua")
local s36 = read("ZP Studio Suite/36_ZP_Montaggio_Parlato.lua")
local s29 = read("ZP Studio Suite/29_ZP_Trascrizione.lua")

for _, pair in ipairs({
  { "43_ZP_Strumenti.lua", s43 },
  { "41_ZP_DeBreath.lua", s41 },
  { "36_ZP_Montaggio_Parlato.lua", s36 },
  { "29_ZP_Trascrizione.lua", s29 },
}) do
  local name, src = pair[1], pair[2]
  has(src, "PanelSpeechModel", name .. ": deve usare PanelSpeechModel")
  has(src, "PanelSpeechEngine", name .. ": deve usare PanelSpeechEngine")
  has(src, "PanelSpeechLang", name .. ": deve usare PanelSpeechLang")
end
has(s43, '"ZP_STUDIO_SUITE"', "43_ZP_Strumenti: deve usare ZP_STUDIO_SUITE")
has(s36, '"ZP_STUDIO_SUITE"', "36_ZP_Montaggio_Parlato: deve usare ZP_STUDIO_SUITE")
not_has(s36, '"--language it"', "36_ZP_Montaggio_Parlato: non deve forzare '--language it'")
local pos_suite = s41:find('GetExtState("ZP_STUDIO_SUITE", "PanelSpeechLang")', 1, true)
local pos_legacy = s41:find('GetExtState("ZP_Trascrizione", "speech_lang")', 1, true)
assert(pos_suite and (not pos_legacy or pos_suite < pos_legacy),
  "41_ZP_DeBreath: deve leggere ZP_STUDIO_SUITE prima dell'eventuale fallback ZP_Trascrizione")

-- 2. 43 ZP Strumenti: chiusura manuale di default + strumenti spostati dalla toolbar
has(s43, 'GetExtState(SECTION, "chiudi_dopo") == "1"',
  "43_ZP_Strumenti: close_after deve restare OFF di default (chiusura manuale)")
has(s43, '"Actor / Note"', "43_ZP_Strumenti: deve includere Actor / Note")
has(s43, '"Spazia Item"', "43_ZP_Strumenti: deve includere Spazia Item")
has(s43, '"Finestra Video"', "43_ZP_Strumenti: deve includere Finestra Video")
has(s43, '"Video da tab in sfondo"', "43_ZP_Strumenti: deve includere Video da tab in sfondo")
local s47 = read("ZP Studio Suite/47_ZP_Spazia_Item.lua")
has(s47, 'saved_gap = "10"', "47_ZP_Spazia_Item: distanza standard deve essere 10 secondi")

-- 3. 41 ZP De-Breath: footer fisso, lista allungabile, hover help, scorciatoie live
has(s41, "L.footer_y = L.win_h - L.footer_h", "41_ZP_DeBreath: footer ancorato in basso")
has(s41, "L.lh = math.max(130, L.footer_y - L.ly - 10)", "41_ZP_DeBreath: elenco respiri deve allungarsi con gfx.h")
has(s41, "S.hover_help", "41_ZP_DeBreath: manca hover help nella barra in basso")
has(s41, "shortcuts_desc_for_cmd", "41_ZP_DeBreath: manca rilevamento scorciatoie REAPER live")

-- 4. Gobbi (02/03) e ZP_sincronizza_aggancio
local sync = read("ZP Studio Suite/ZP_sincronizza_aggancio.lua")
local g02 = read("ZP Studio Suite/02_Gobbo_Verticale.lua")
local g03 = read("ZP Studio Suite/03_Gobbo_Orizzontale.lua")

has(sync, "function M.coalesce_carry(", "ZP_sincronizza_aggancio: manca coalesce_carry")
has(sync, "wanted = M.coalesce_carry(wanted, 4.0)", "ZP_sincronizza_aggancio: coalesce_carry non chiamato")
has(g02, 'T("Sorgente")', "02_Gobbo_Verticale: mancano flag Sorgente (Tutti/SRT/JSON)")
has(g02, "Solo SRT (escludi JSON)", "02_Gobbo_Verticale: manca filtro Solo SRT")
has(g02, "Solo JSON (escludi SRT)", "02_Gobbo_Verticale: manca filtro Solo JSON")
has(g03, "local min_x, max_x = left_edge, src_x - 10 - tc_box_w",
  "03_Gobbo_Orizzontale: il timecode deve essere limitato prima dei pulsanti Sorgente")
has(g03, 'T("Tutti")', "03_Gobbo_Orizzontale: manca flag Tutti")

-- 5. Editing testo UTF-8 (doppio clic + appunti) e Remote UI rifinita
local m04 = read("ZP Studio Suite/04_Crea_Marker_Item.lua")
local n07 = read("ZP Studio Suite/07_Note_Personaggio.lua")
local rem = read("ZP Studio Suite/remote/ZP_Remote_Crea_Pacchetto.lua")

for _, pair in ipairs({
  { "04_Crea_Marker_Item.lua", m04 },
  { "07_Note_Personaggio.lua", n07 },
  { "ZP_Remote_Crea_Pacchetto.lua", rem },
}) do
  local name, src = pair[1], pair[2]
  has(src, "pbpaste", name .. ": manca fallback clipboard pbpaste")
  has(src, "pbcopy", name .. ": manca fallback clipboard pbcopy")
  has(src, "0.45", name .. ": manca selezione doppio clic (finestra 0.45 s)")
end
has(rem, "fit_text_scaled(", "ZP_Remote_Crea_Pacchetto: manca fit_text_scaled sui pulsanti")
has(rem, '"AIUTO"', "ZP_Remote_Crea_Pacchetto: manca fascia AIUTO")
has(rem, '"STATO"', "ZP_Remote_Crea_Pacchetto: manca fascia STATO")

-- 6. 25 ZP SOLO Recorder: etichetta "Video" e finestra guida fissa scorrevole
local solo = read("ZP Studio Suite/25_ZP_SOLO_Recorder.lua")
local solo_help = read("ZP Studio Suite/help/solo_recorder.html")
has(solo, 'key = "Video"', "25_ZP_SOLO_Recorder: il pulsante deve chiamarsi Video")
not_has(solo, 'key = "Cinepresa"', "25_ZP_SOLO_Recorder: non deve piu' chiamarsi Cinepresa")
has(solo, '"Guida completa"', "25_ZP_SOLO_Recorder: manca pulsante Guida completa nella guida fissa")
has(solo, '"Chiudi"', "25_ZP_SOLO_Recorder: manca pulsante Chiudi nella guida fissa")
not_has(solo_help, ">Cinepresa<", "solo_recorder.html: aggiornare Cinepresa -> Video")

-- 7. 41 ZP De-Breath: AGGIORNA ENVELOPE rianalizza e recompute_sig
local db41 = read("ZP Studio Suite/41_ZP_DeBreath.lua")
has(db41, "current_recompute_sig()", "41_ZP_DeBreath: manca current_recompute_sig()")
has(db41, "S.recompute_sig = current_recompute_sig()", "41_ZP_DeBreath: recompute_breaths non aggiorna recompute_sig")
has(db41, 'apply_to_take_envelope(app_st == "outdated")', "41_ZP_DeBreath: AGGIORNA ENVELOPE non forza la rianalisi")
has(db41, "if e.frames and #e.frames > 0 then", "41_ZP_DeBreath: conteggio cache parziale non protetto")
has(db41, "%s@%.3f:%.3f:%.3f:%.4f:%s", "41_ZP_DeBreath: sel_sig non include geometria/sorgente item")

-- 8. 17 Gestore Progetto: copia/taglia/incolla inline, selezione parziale, word-jump, undo, no ioreg
local g17 = read("ZP Studio Suite/17_Crea_Regioni_Export_da_Item_Nominati.lua")
has(g17, "is_paste_key", "17_Gestore_Progetto: manca is_paste_key")
has(g17, "is_copy_key", "17_Gestore_Progetto: manca is_copy_key")
has(g17, "is_cut_key", "17_Gestore_Progetto: manca is_cut_key")
has(g17, "set_clipboard(", "17_Gestore_Progetto: manca set_clipboard")
has(g17, "inline_clipboard_chunk(", "17_Gestore_Progetto: manca inline_clipboard_chunk")
has(g17, "#parse_names(raw) > 1", "17_Gestore_Progetto: manca distinzione singola parola vs lista in names")
not_has(g17, "ioreg", "17_Gestore_Progetto: non deve piu' lanciare ioreg durante la digitazione")
has(g17, "CLIP.prev_word", "17_Gestore_Progetto: manca CLIP.prev_word")
has(g17, "CLIP.next_word", "17_Gestore_Progetto: manca CLIP.next_word")
has(g17, "CLIP.delete_sel", "17_Gestore_Progetto: manca CLIP.delete_sel")
has(g17, "CLIP.draw_inline_text", "17_Gestore_Progetto: manca CLIP.draw_inline_text")
has(g17, "CLIP.is_undo_key", "17_Gestore_Progetto: manca CLIP.is_undo_key")
has(g17, "CLIP.undo_stack", "17_Gestore_Progetto: manca CLIP.undo_stack")
has(g17, "edit_name_source == \"names\" and mod_alt and (ch == KEY_UP or ch == KEY_DOWN)", "17_Gestore_Progetto: manca Alt+Su/Giu per spostare riga")

-- Test puro degli helper di parola e selezione parziale di CLIP (estratti dal sorgente reale di 17)
do
  local cur_block = assert(g17:match("(local function prev_cursor.-return math%.min%(#text %+ 1, cursor %+ 1%)%s*\nend)"), "blocco prev/next_cursor non trovato")
  local clip_block = assert(g17:match("(function CLIP%.prev_word.-function CLIP%.scroll_for_cursor)"), "blocco CLIP word/sel non trovato")
  clip_block = clip_block:gsub("function CLIP%.scroll_for_cursor$", "")
  local env = setmetatable({ CLIP = {} }, { __index = _G })
  assert(load(cur_block .. "\n" .. clip_block, "@clip_test", "t", env))()
  local C = env.CLIP
  assert(C.prev_word("Uno due tre", 12) == 9, "prev_word da fine riga")
  assert(C.prev_word("Uno due tre", 9) == 5, "prev_word a parola precedente")
  assert(C.next_word("Uno due tre", 1) == 5, "next_word da inizio riga")
  assert(C.next_word("Uno due tre", 5) == 9, "next_word a parola successiva")
  C.set_sel(5, 8, "Uno due tre")
  local nt, nc, nsa, del = C.delete_sel("Uno due tre", 8, false)
  assert(del and nt == "Uno  tre" and nc == 5 and nsa == false, "delete_sel parziale errato: " .. tostring(nt))
  local nt2, nc2, nsa2, del2 = C.delete_sel("Ciao mondo", 11, true)
  assert(del2 and nt2 == "" and nc2 == 1 and nsa2 == false, "delete_sel select_all errato")
end

-- 9. Documentazione 2.7.0: 47 Spazia Item e toolbar alleggerita (18 pulsanti)
local h_it = read("ZP Studio Suite/help/index.html")
local h_en = read("ZP Studio Suite/help/en/index.html")
local tb_it = read("ZP Studio Suite/help/toolbar.html")
local tb_en = read("ZP Studio Suite/help/en/toolbar.html")
has(h_it, 'id="tool-47"', "help/index.html: manca sezione tool-47")
has(h_en, 'id="tool-47"', "help/en/index.html: manca sezione tool-47")
has(tb_it, "I 18 pulsanti", "help/toolbar.html: caption non aggiornata a 18 pulsanti")
has(tb_en, "The 18 buttons", "help/en/toolbar.html: caption non aggiornata a 18 buttons")

-- 10. 17 Gestore Progetto: frecce su/giu senza ShowMessageBox + selezione item marker; RenderCopy documenti/ctime
has(g17, "notify_status(string.format(ZP_UI.T(\"Regione %02d:", "17_Gestore_Progetto: KEY_UP/DOWN usa ancora speak() modale invece di notify_status()")
has(g17, "advance_name_edit(groups, ch == KEY_UP and -1 or 1)", "17_Gestore_Progetto: frecce su/giu non gestite dentro inline_name")
has(g17, "CLIP.select_items_in_marker_section", "17_Gestore_Progetto: manca select_items_in_marker_section")
has(g17, "CLIP.select_items_all_markers", "17_Gestore_Progetto: manca select_items_all_markers")
has(g17, "gfx.showmenu(", "17_Gestore_Progetto: manca menu tasto destro selezione item")
local rc = read("ZP Studio Suite/render_copy/ZP_RenderCopy.lua")
has(rc, "-cmin -", "ZP_RenderCopy: scan_shell deve rilevare anche ctime (-cmin)")
has(rc, "file_seen_since(s, T0)", "ZP_RenderCopy: poll deve usare file_seen_since")
has(rc, "if copy_docs and dest and next(touched_dirs) ~= nil then", "ZP_RenderCopy: manca copia documenti sidecar nella cartella renderizzata")

print("TUTTI OK")
