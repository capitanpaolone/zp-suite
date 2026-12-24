-- Test della logica pura di 45_ZP_XML_Sidecar.lua. Lancio dalla radice del repo.
local M = dofile("ZP Studio Suite/45_ZP_XML_Sidecar.lua")
local fails = 0
local function check(name, cond)
  print((cond and "ok   " or "FAIL ") .. name)
  if not cond then fails = fails + 1 end
end

-- 1) Escape XML rigoroso
check("xml_escape entita' speciali",
  M.xml_escape([[A & B <C> "D" 'E']]) == "A &amp; B &lt;C&gt; &quot;D&quot; &apos;E&apos;")

-- 2) Sanitizzazione tag radice XML
check("sanitize_tag valido", M.sanitize_tag("consegna_podcast") == "consegna_podcast")
check("sanitize_tag spazi -> underscore", M.sanitize_tag("scheda consegna 2026") == "scheda_consegna_2026")
check("sanitize_tag vuoto/cifra/xml -> fallback",
  M.sanitize_tag("") == "consegna_audio"
  and M.sanitize_tag("123bad") == "consegna_audio"
  and M.sanitize_tag("xml_riservato") == "consegna_audio")

-- 3) Formattazione durata HH:MM:SS
check("format_hms", M.format_hms(0) == "00:00:00" and M.format_hms(65.4) == "00:01:05" and M.format_hms(3723) == "01:02:03")

-- 4) Roundtrip profilo locale (solo campi profilo, senza episodio/file_audio)
local prof_in = {
  root_tag = "consegna_custom",
  ente = "Committente & Co.",
  serie = "Serie Alfa",
  episodio = "non_deve_entrare_nel_profilo",
  autori = "Autore Uno, Autore Due",
  note_ai = "Nota tecnica",
}
local encoded = M.encode_profile(prof_in)
local decoded = M.decode_profile(encoded)
check("profile roundtrip preserva virgole e & ed esclude episodio",
  decoded.root_tag == "consegna_custom"
  and decoded.ente == "Committente & Co."
  and decoded.autori == "Autore Uno, Autore Due"
  and decoded.note_ai == "Nota tecnica"
  and decoded.episodio == nil)

-- 5) Generazione XML con omissione campi vuoti
local xml_min = M.build_xml(
  { root_tag = "consegna_audio", serie = "Progetto Test", episodio = "Ep01", file_audio = "Ep01.wav" },
  { durata_sec = 125.5, sample_rate = 48000, exported_at = "2026-12-18T12:00:00Z" },
  { omit_empty = true }
)
check("xml omette sezioni vuote e include dati tecnici",
  xml_min:find("<consegna_audio>", 1, true) ~= nil
  and xml_min:find("<durata_secondi>125.50</durata_secondi>", 1, true) ~= nil
  and xml_min:find("<durata_timecode>00:02:06</durata_timecode>", 1, true) ~= nil
  and xml_min:find("<sample_rate_hz>48000</sample_rate_hz>", 1, true) ~= nil
  and xml_min:find("<identificativi>", 1, true) == nil
  and xml_min:find("<crediti>", 1, true) == nil)

-- 6) Piano esportazione multi-regione con deduplica nomi
local regions = {
  { name = "Spot 01", start_pos = 0.0, end_pos = 30.0 },
  { name = "Spot 01", start_pos = 60.0, end_pos = 75.25 },
}
local plan = M.plan_exports(
  { root_tag = "consegna_spot", ente = "Agenzia X", file_audio = "master.mp3" },
  { durata_sec = 100, sample_rate = 48000, exported_at = "2026-12-18T12:00:00Z" },
  regions, true, "/tmp/out", { omit_empty = true }
)
check("plan_exports multi-regione deduplica nomi e conserva estensione e durata regione",
  #plan == 2
  and plan[1].filename == "Spot 01.xml"
  and plan[2].filename == "Spot 01_2.xml"
  and plan[1].xml:find("<durata_secondi>30.00</durata_secondi>", 1, true) ~= nil
  and plan[2].xml:find("<durata_secondi>15.25</durata_secondi>", 1, true) ~= nil
  and plan[2].xml:find("<file_audio>Spot 01_2.mp3</file_audio>", 1, true) ~= nil)

-- Caratteri di controllo tolti dall'XML (tab e a capo restano)
check("xml_escape toglie i caratteri di controllo",
  M.xml_escape("A\1B\27C\tD\nE\127") == "ABC\tD\nE")

-- Tasti speciali di gfx.getchar non diventano caratteri
check("char_from_code: lettere e accentate",
  M.char_from_code(65) == "A" and M.char_from_code(232) == "\u{E8}" and M.char_from_code(0x20AC) == "\u{20AC}")
check("char_from_code: freccia su, F1, F9, F10, Ins scartati",
  M.char_from_code(30064) == nil and M.char_from_code(0x6631) == nil and M.char_from_code(0x6639) == nil
  and M.char_from_code(0x663130) == nil and M.char_from_code(6909555) == nil)
check("char_from_code: forma 'u'<<24", M.char_from_code(0x75000000 + 0xE8) == "\u{E8}")

-- Formato di render letto dalla configurazione REAPER (RENDER_FORMAT in base64)
local wav_name, wav_bits = M.render_format_info("ZXZhdxgAAQ==")
check("render_format_info WAV 24 bit", wav_name == "WAV PCM" and wav_bits == 24)
local mp3_name, mp3_bits = M.render_format_info("bDNwbUAAAAAAAAAA")
check("render_format_info MP3", mp3_name == "MP3" and mp3_bits == nil)
check("render_format_info vuoto", M.render_format_info("") == nil)
check("default_spec",
  M.default_spec("WAV PCM", 2, 24, 48000) == "WAV PCM 2ch 24bit \u{B7} 48000 Hz"
  and M.default_spec("MP3", 1, nil, 44100) == "MP3 1ch \u{B7} 44100 Hz")

print(fails == 0 and "\nTUTTI OK" or ("\nFALLITI: " .. fails))
os.exit(fails == 0 and 0 or 1)
