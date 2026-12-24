-- Gobbo Verticale: combinare piu' flussi (tracce "Rythmo Band Testi ...") deve leggerli tutti insieme
-- e mostrare quali. Prima della correzione (2026-12-15) GetRythmoTrack(), chiamata da UpdateItems e a ogni
-- frame, riportava la scelta a un flusso solo: la combinazione non funzionava e l'etichetta mostrava un nome.
local n = 0
local function eq(a, b, label) n = n + 1; assert(a == b, 'FAIL ' .. (label or tostring(n)) .. ': ' .. tostring(a) .. ' ~= ' .. tostring(b)) end

gfx = { w = 1000, h = 700, mouse_x = -10, mouse_y = -10, mouse_cap = 0,
  setfont = function() end, measurestr = function(t) return (utf8.len(t) or #t) * 8, 16 end,
  set = function() end, rect = function() end, roundrect = function() end, circle = function() end,
  line = function() end, drawstr = function() end }

local tracks = {
  { name = "Rythmo Band Testi", guid = "{A}" },
  { name = "Rythmo Band Testi Inglese", guid = "{B}" },
  { name = "Rythmo Band Testi Francese", guid = "{C}" },
  { name = "Voce", guid = "{V}" },
}
local proj_ext, ext = {}, {}
reaper = {
  GetExtState = function(s, k) return ext[s .. "/" .. k] or "" end,
  SetExtState = function(s, k, v) ext[s .. "/" .. k] = v end,
  GetProjExtState = function(_, s, k) local v = proj_ext[s .. "/" .. k]; return v and 1 or 0, v or "" end,
  SetProjExtState = function(_, s, k, v) proj_ext[s .. "/" .. k] = v end,
  GetOS = function() return "OSX64" end, time_precise = function() return 1 end,
  CountTracks = function() return #tracks end,
  GetTrack = function(_, i) return tracks[i + 1] end,
  GetTrackGUID = function(t) return t.guid end,
  GetSetMediaTrackInfo_String = function(t, key) if key == "P_NAME" then return true, t.name end return true, "" end,
  ValidatePtr2 = function() return true end,
  CountProjectMarkers = function() return 0, 0, 0 end,
}

local path = 'ZP Studio Suite/02_Gobbo_Verticale.lua'
local f = assert(io.open(path)); local src = f:read('*a'); f:close()
src = src:gsub('\nLoad%w*Settings%(%)%s*\nInitGUI%(%)%s*\nDrawGUI%(%)%s*$', '\nreturn true\n')
local env = setmetatable({}, { __index = _G }); env._G = env
assert(load(src, '@' .. path, 't', env))()
env.UpdateItems = function() end

-- flusso singolo "Principale", poi si spunta "Inglese" in "Combina piu' flussi"
env.SelectTextFlow("{A}")
env.ToggleMultiFlowGuid("{B}")
env.GetRythmoTrack()                      -- quello che fanno UpdateItems e il disegno a ogni frame
eq(env.CurrentTextFlowLabel(true), "Principale + Inglese", "dopo GetRythmoTrack restano combinati")
eq(env.GetRythmoTrack(), tracks[1], "i testi nuovi vanno nella traccia principale fra quelle lette")
eq(env.CurrentTextFlowLabel(true), "Principale + Inglese", "la scelta non cambia")

-- terzo flusso: etichetta compatta e elenco completo
env.ToggleMultiFlowGuid("{C}")
env.GetRythmoTrack()
eq(env.CurrentTextFlowLabel(), "3 flussi", "etichetta compatta del pulsante")
eq(env.CurrentTextFlowLabel(true), "Principale + Inglese + Francese", "elenco completo (titolo, screen reader)")
eq(table.concat(env.ActiveTextFlowNames(), ","), "Principale,Inglese,Francese", "nomi nell'ordine delle tracce")

-- la combinazione resta salvata nel progetto
eq(proj_ext["ZP_GOBBO_FLOW/mode"], "MULTI", "modo salvato nel progetto")
eq(proj_ext["ZP_GOBBO_FLOW/multi_guids"], "{A}\t{B}\t{C}", "flussi salvati nel progetto")

-- combinazione senza la principale: i testi nuovi vanno nella prima fra quelle lette
env.ToggleMultiFlowGuid("{A}")
eq(env.GetRythmoTrack(), tracks[2], "senza principale: prima traccia letta")
eq(env.CurrentTextFlowLabel(true), "Inglese + Francese")

-- ne resta uno: torna flusso singolo
env.ToggleMultiFlowGuid("{C}")
eq(env.CurrentTextFlowLabel(true), "Inglese", "un solo flusso spuntato = flusso singolo")

-- accorciamento a larghezza senza spezzare le lettere
eq(env.FitTextToWidth("Principale", 1000), "Principale")
eq(env.FitTextToWidth("àèìòù àèìòù", 6 * 8), "àèìòù…", "taglio UTF-8 con puntini")

print("TUTTI OK")
