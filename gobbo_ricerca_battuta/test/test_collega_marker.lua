-- Test della scelta per item di 28_Collega_Marker.lua (Abbina da > SRT accanto). Lancio dalla radice del repo.
local C = dofile("ZP Studio Suite/28_Collega_Marker.lua")
local fails = 0
local function check(n, c) print((c and "ok   " or "FAIL ") .. n); if not c then fails = fails + 1 end end

-- decide(existing, has_srt, skip_existing, quiet)
check("item nuovo con SRT accanto: abbina", C.decide(0, true, false, true) == "link")
check("dalla strada, file glued (marker, niente SRT): niente Finder, resta com'e'",
  C.decide(12, false, false, true) == "skip_linked")
check("dalla strada, niente marker e niente SRT: elencato, niente Finder", C.decide(0, false, false, true) == "missing")
check("Percorri la strada: item gia' collegato saltato senza cercare l'SRT", C.decide(5, false, true, true) == "skip_linked")
check("marker + SRT accanto: chiede se sostituire", C.decide(5, true, false, true) == "ask_replace")
check("28 lanciato da solo: senza SRT chiede il file come prima", C.decide(0, false, false, false) == "ask_file")

check("elenco nomi: ogni file una volta",
  C.name_list({ "a.wav", "a.wav", "b.wav" }) == "a.wav, b.wav")
check("elenco nomi: oltre 3 dice quanti altri",
  C.name_list({ "a", "b", "c", "d", "e" }) == "a, b, c e altri 2")

-- pick_sidecar e filtro sorgente SRT / JSON
local both_ex = function(p) return p == "/d/clip.srt" or p == "/d/clip.zpwords.json" end
local json_ex = function(p) return p == "/d/clip.zpwords.json" end
local srt_ex  = function(p) return p == "/d/clip.srt" end
local none_ex = function() return false end

check("sidecar_json costruisce percorso corretto", C.sidecar_json("/d/clip.wav") == "/d/clip.zpwords.json")
check("pick_sidecar auto: entrambi -> vince SRT", C.pick_sidecar("/d/clip.wav", "auto", both_ex) == "/d/clip.srt")
check("pick_sidecar auto: solo JSON -> usa JSON", C.pick_sidecar("/d/clip.wav", "auto", json_ex) == "/d/clip.zpwords.json")
check("pick_sidecar auto: nessuno -> nil", C.pick_sidecar("/d/clip.wav", "auto", none_ex) == nil)
check("pick_sidecar srt_only: solo JSON -> nil", C.pick_sidecar("/d/clip.wav", "srt_only", json_ex) == nil)
check("pick_sidecar srt_only: entrambi -> SRT", C.pick_sidecar("/d/clip.wav", "srt_only", both_ex) == "/d/clip.srt")
check("pick_sidecar json_only: solo SRT -> nil", C.pick_sidecar("/d/clip.wav", "json_only", srt_ex) == nil)
check("pick_sidecar json_only: entrambi -> JSON", C.pick_sidecar("/d/clip.wav", "json_only", both_ex) == "/d/clip.zpwords.json")

print(fails == 0 and "\nTUTTI OK" or ("\nFALLITI: " .. fails)); os.exit(fails == 0 and 0 or 1)
