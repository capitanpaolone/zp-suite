-- @noindex
-- ZP Suite by Paolo Balestri

-- ZP Studio Suite for REAPER
-- 43 ZP Strumenti: una finestrella che raccoglie gli strumenti che si usano meno spesso, cosi'
-- nella toolbar ZP occupano un solo pulsante (decisione di Paolo, 2026-12-15).
-- Ogni riga: icona della toolbar, nome, una riga di spiegazione e la spia verde se lo strumento e'
-- gia' aperto (stato toggle dell'azione). Un clic lo apre, o lo chiude se e' aperto, come dalla
-- toolbar. "Chiudi dopo l'avvio" (disattivato per impostazione predefinita, ricordato) permette di chiudere la finestrella appena hai scelto.
-- Gli strumenti non installati (pacchetti ReaPack separati, es. 36 e 42) restano grigi.

local sep = package.config:sub(1, 1)
local here = (debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\][^/\\]+$") or ".")
local BASE_W, BASE_H = 420, 709
local gfx = gfx
local initial_scale = 1
do
  local gs = here .. sep .. "ZP_GfxScale.lua"
  local f = io.open(gs, "rb")
  if f then
    f:close()
    ZP_GFX_SCALE_FN = function(w, h) return math.max(0.7, math.min(3.0, math.min(w / BASE_W, h / BASE_H))) end
    local scale = dofile(gs)
    initial_scale = scale.OPEN_SCALE or 1
    gfx = scale.wrap(gfx)
  end
end
local UI = dofile(here .. sep .. "ZP_UI.lua")
local T = UI.T or function(s) return s end

local SECTION = "ZP_STRUMENTI"
local SUITE_EXT = "ZP_STUDIO_SUITE"
local IS_WIN = (reaper.GetOS and reaper.GetOS() or ""):match("Win") ~= nil
local TEAL = { 0.10, 0.74, 0.60, 1 }

local SPEECH_ENGINES = {
  { id = "auto", label = "Automatico: il primo pronto" },
  { id = "macwhisper", label = "MacWhisper" },
  { id = "openai-whisper", label = "OpenAI Whisper locale" },
}
local SPEECH_LANGS = {
  { code = "it", label = "Italiano" },
  { code = "en", label = "Inglese" },
  { code = "fr", label = "Francese" },
  { code = "de", label = "Tedesco" },
  { code = "es", label = "Spagnolo" },
  { code = "pt", label = "Portoghese" },
}

local function model_label(model)
  if not model or model == "" then return "predefinito" end
  local m = model:match(":(.+)$") or model
  m = m:gsub("^openai_whisper%-", ""):gsub("^nvidia_", ""):gsub("%-v%d%d%d%d%d%d%d%d$", ""):gsub("_%d+MB$", "")
  return m
end

local function parse_models(json)
  local list = {}
  local block = tostring(json or ""):match('"models"%s*:%s*%[(.-)%]')
  for m in (block or ""):gmatch('"([^"]+)"') do list[#list + 1] = m end
  return list
end

local function read_speech_prefs()
  local engine = reaper.GetExtState(SUITE_EXT, "PanelSpeechEngine") or ""
  if engine ~= "macwhisper" and engine ~= "openai-whisper" then engine = "auto" end
  local model = reaper.GetExtState(SUITE_EXT, "PanelSpeechModel") or ""
  local lang = reaper.GetExtState(SUITE_EXT, "PanelSpeechLang") or ""
  if lang == "" then lang = "it" end
  return engine, model, lang
end

local function query_speech_models(engine)
  local url = (os.getenv("ZP_SPEECH_URL") or "http://127.0.0.1:8770"):gsub("/+$", "") .. "/api/v1/capabilities"
    .. (engine ~= "auto" and ("?engine=" .. engine) or "")
  local cmd = IS_WIN
    and ('curl.exe -s --max-time 2 "' .. url .. '" 2>nul')
    or ("/usr/bin/curl -s --max-time 2 '" .. url:gsub("'", "'\\''") .. "' 2>/dev/null")
  local p = io.popen(cmd, "r")
  if not p then return {} end
  local out = p:read("*a")
  p:close()
  return parse_models(out)
end

local function open_speech_model_menu(mx, my)
  local engine, model = read_speech_prefs()
  local models = query_speech_models(engine)
  local items, parts = { "" }, { (model == "" and "!" or "") .. T("Predefinito del motore") }
  for _, m in ipairs(models) do
    items[#items + 1] = m
    parts[#parts + 1] = (m == model and "!" or "") .. model_label(m)
  end
  if #items == 1 then
    parts[#parts + 1] = "#" .. T("(ZP Speech non risponde: nessun elenco)")
    items[#items + 1] = false
  end
  parts[#parts + 1] = ""
  parts[#parts + 1] = ">" .. T("Motore")
  local shown = {}
  for _, e in ipairs(SPEECH_ENGINES) do
    if e.id ~= "macwhisper" or not IS_WIN then shown[#shown + 1] = e end
  end
  for i, e in ipairs(shown) do
    parts[#parts + 1] = (i == #shown and "<" or "") .. (e.id == engine and "!" or "") .. T(e.label)
    items[#items + 1] = { engine = e }
  end
  gfx.x, gfx.y = mx, my
  local choice = gfx.showmenu(table.concat(parts, "|"))
  if choice > 0 and type(items[choice]) == "table" then
    reaper.SetExtState(SUITE_EXT, "PanelSpeechEngine", items[choice].engine.id, true)
    reaper.SetExtState(SUITE_EXT, "PanelSpeechModel", "", true)
  elseif choice > 0 and items[choice] then
    reaper.SetExtState(SUITE_EXT, "PanelSpeechModel", items[choice], true)
  end
end

local function open_speech_lang_menu(mx, my)
  local _, _, lang = read_speech_prefs()
  local parts = {}
  for i, l in ipairs(SPEECH_LANGS) do
    parts[i] = (l.code == lang and "!" or "") .. T(l.label)
  end
  gfx.x, gfx.y = mx, my
  local choice = gfx.showmenu(table.concat(parts, "|"))
  if choice > 0 and SPEECH_LANGS[choice] then
    reaper.SetExtState(SUITE_EXT, "PanelSpeechLang", SPEECH_LANGS[choice].code, true)
  end
end

-- file, nome, spiegazione, icona (Data/toolbar_icons)
local TOOLS = {
  { "36_ZP_Montaggio_Parlato.lua", "Montaggio Parlato", "Montaggio del parlato guidato dalla trascrizione.", "ZP_tbB_36_Montaggio_Parlato.png" },
  { "46_ZP_Glue_Across_Lanes.lua", "ZP Glue Across Lanes", "Somma gli item selezionati in un solo item.", "ZP_tbB_46_Glue_Across_Lanes.png", instant = true },
  { "47_ZP_Spazia_Item.lua", "Spazia Item", "Imposta la distanza tra item selezionati tenendo uniti i gruppi.", "ZP_tbB_47_Spazia_Item.png" },
  { "23_ZP_Chain_Builder.lua", "Chain Builder", "Crea, verifica e ripara bus e catene ZP del progetto.", "ZP_tbB_23_Chain_Builder.png" },
  { "24_ZP_Probe_Guard.lua", "Probe Guard", "Tiene le Probe in fondo ai bus: finestra aperta = attivo.", "ZP_tbB_24_Probe_Guard.png" },
  { "34_ZP_Set_Comandi.lua", "Set Comandi", "Set di scorciatoie da tastiera da scegliere con un clic.", "ZP_tbB_34_Set_Comandi.png" },
  { "42_ZP_Monitor_Tally.lua", "Monitor Tally", "Spia dell'ascolto simulato in Monitor FX, con A/B.", "ZP_tbB_42_Monitor_Tally.png" },
  { "45_ZP_XML_Sidecar.lua", "XML Sidecar", "Schede XML per progetto o per regione.", "ZP_tbB_45_XML_Sidecar.png" },
  { "07_Note_Personaggio.lua", "Actor / Note", "Note personaggio e ruoli in timeline.", "ZP_tbB_07_Actor_Note.png" },
  { nil, "Finestra Video", "Apre o chiude la finestra video di REAPER.", "ZP_tbB_Video.png", cmd = 50125 },
  { nil, "Video da tab in sfondo", "Mostra il video del progetto in sfondo se questa tab non ne ha.", "ZP_tbB_Video_Sfondo.png", cmd = 42653 },
}

local function exists(p) local f = io.open(p, "rb"); if f then f:close() return true end return false end

-- Icone: quelle installate in REAPER (Data/toolbar_icons/200, tre stati da 60x60), altrimenti quelle
-- del pacchetto accanto allo script.
local icon_dirs = {
  reaper.GetResourcePath() .. sep .. "Data" .. sep .. "toolbar_icons" .. sep .. "200" .. sep,
  here .. sep .. "icons" .. sep .. "200" .. sep,
}
local function load_icon(slot, name)
  for _, d in ipairs(icon_dirs) do
    if exists(d .. name) then
      local id = gfx.loadimg(slot, d .. name)
      if id and id >= 0 then return id end
    end
  end
  return nil
end
local HEAD_ICON = load_icon(20, "ZP_tbB_43_Strumenti.png")

-- Registra (o ritrova) le azioni una volta sola: serve l'id per avviarle e per leggerne lo stato.
for i, t in ipairs(TOOLS) do
  if t.cmd then
    t.installed = true
  else
    t.path = here .. sep .. t[1]
    t.installed = exists(t.path)
  end
  t.icon = load_icon(i, t[4])
end
do
  local todo = {}
  for _, t in ipairs(TOOLS) do if not t.cmd and t.installed then todo[#todo + 1] = t end end
  for i, t in ipairs(todo) do
    local id = reaper.AddRemoveReaScript(true, 0, t.path, i == #todo)
    t.cmd = (id and id > 0) and id or nil
  end
end

local S = { last_cap = 0, close_after = reaper.GetExtState(SECTION, "chiudi_dopo") == "1", hover = nil, hover_text = nil, quit = false }

local function is_open(t)
  if t.instant or not t.cmd then return false end
  return reaper.GetToggleCommandStateEx(0, t.cmd) == 1
end

local function text(s, x, y, size, col, bold)
  gfx.setfont(1, "Arial", size, bold and "b" or nil)
  UI.set_color(col or UI.colors.text)
  gfx.x, gfx.y = x, y
  gfx.drawstr(s)
end

-- Riga di uno strumento. Restituisce true se cliccata.
local function tool_row(t, x, y, w, h, clicked)
  local enabled = t.installed and t.cmd ~= nil
  local open = enabled and is_open(t)
  local hover = enabled and UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, x, y, w, h)
  UI.set_color(open and { 0.07, 0.20, 0.17, 1 } or (hover and { 0.16, 0.16, 0.22, 1 } or UI.colors.panel))
  UI.fill_round(x, y, w, h, 6)
  UI.set_color(open and TEAL or (hover and { 0.80, 0.82, 0.88, 1 } or UI.colors.panel_border))
  gfx.roundrect(x, y, w - 1, h - 1, 6, true)
  local s = h - 10
  if t.icon then
    gfx.a = enabled and 1 or 0.35
    gfx.blit(t.icon, 1, 0, (open and 2 or (hover and 1 or 0)) * 60, 0, 60, 60, x + 5, y + 5, s, s)
    gfx.a = 1
  end
  local tx = x + s + 14
  local right = 18
  gfx.setfont(1, "Arial", 15, "b")
  text(UI.fit_text(T(t[2]), w - (tx - x) - right - (open and 70 or 0)), tx, y + 5, 15,
    enabled and (open and TEAL or UI.colors.text) or UI.colors.disabled, true)
  gfx.setfont(1, "Arial", 12)
  local desc = enabled and T(t[3]) or T("Non installato: aggiungilo con ReaPack.")
  text(UI.fit_text(desc, w - (tx - x) - right), tx, y + 24, 12, enabled and UI.colors.muted or UI.colors.disabled)
  if open then
    gfx.setfont(1, "Arial", 11, "b")
    local lbl = T("APERTO")
    local lw = gfx.measurestr(lbl)
    gfx.set(0.25, 0.95, 0.45, 0.25); gfx.circle(x + w - lw - 26, y + 16, 7, true, true)
    gfx.set(0.30, 0.95, 0.48, 1); gfx.circle(x + w - lw - 26, y + 16, 4, true, true)
    text(lbl, x + w - lw - 14, y + 10, 11, TEAL, true)
  end
  if hover then S.hover = t end
  return clicked and hover
end

local function draw()
  UI.fill_background()
  local clicked = gfx.mouse_cap & 1 == 1 and S.last_cap & 1 == 0
  S.last_cap = gfx.mouse_cap
  S.hover = nil
  S.hover_text = nil
  local pad = 14
  UI.draw_header({ x = pad, y = 12, icon_id = HEAD_ICON, icon_src_size = 60, icon_size = 34,
    title = T("ZP Strumenti"), title_size = 20 })
  UI.draw_help_button({ x = gfx.w - pad - 34, y = 14, w = 34, h = 28 }, clicked, "tool-43")

  local y, rh = 62, 44
  for _, t in ipairs(TOOLS) do
    if tool_row(t, pad, y, gfx.w - 2 * pad, rh, clicked) then
      reaper.Main_OnCommand(t.cmd, 0)
      if S.close_after then S.quit = true end
    end
    y = y + rh + 5
  end

  -- Trascrizione condivisa (vale per 29 Trascrizione, 41 De-Breath, 36 Montaggio Parlato)
  do
    local pw, ph = gfx.w - 2 * pad, 56
    local px, py = pad, y + 2
    UI.set_color(UI.colors.panel)
    UI.fill_round(px, py, pw, ph, 6)
    UI.set_color(UI.colors.panel_border)
    gfx.roundrect(px, py, pw - 1, ph - 1, 6, true)

    local engine, model, lang = read_speech_prefs()
    text(T("Trascrizione (tutta la Suite)"), px + 10, py + 6, 12, UI.colors.muted, true)
    if engine ~= "auto" then
      local elbl = (engine == "macwhisper") and "MacWhisper" or "Whisper"
      gfx.setfont(1, "Arial", 11, "b")
      local ew = gfx.measurestr(elbl)
      text(elbl, px + pw - ew - 10, py + 7, 11, TEAL, true)
    end

    local gap = 6
    local inner_w = pw - 20
    local mw = math.floor(inner_w * 0.68)
    local lw = inner_w - mw - gap
    local mr = { x = px + 10, y = py + 24, w = mw, h = 24, font = 13 }
    local lr = { x = mr.x + mw + gap, y = py + 24, w = lw, h = 24, font = 13 }
    local mlbl = UI.fit_text(T("Modello:") .. " " .. T(model_label(model)) .. " ▾", mw - 10)
    local llbl = UI.fit_text(T("Lingua:") .. " " .. lang:upper() .. " ▾", lw - 10)
    if UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, mr.x, mr.y, mr.w, mr.h)
      or UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, lr.x, lr.y, lr.w, lr.h) then
      S.hover_text = T("Vale per Trascrizione, De-Breath e Montaggio")
    end
    if UI.draw_button(mr, mlbl, false, true, clicked, "neutral") then
      open_speech_model_menu(mr.x, mr.y + mr.h)
    end
    if UI.draw_button(lr, llbl, false, true, clicked, "neutral") then
      open_speech_lang_menu(lr.x, lr.y + lr.h)
    end
  end

  local tr = { x = pad, y = y + 66, w = 210, h = 26 }
  if UI.draw_toggle(tr, T("Chiudi dopo l'avvio"), S.close_after, true, clicked) then
    S.close_after = not S.close_after
    reaper.SetExtState(SECTION, "chiudi_dopo", S.close_after and "1" or "0", true)
  end
  if S.hover_text or S.hover then
    gfx.setfont(1, "Arial", 12)
    local hint = S.hover_text or (S.hover.instant and T("Clic: unisci gli item") or is_open(S.hover) and T("Clic: chiude lo strumento") or T("Clic: apre lo strumento"))
    text(UI.fit_text(hint, gfx.w - tr.w - 3 * pad), tr.x + tr.w + pad, tr.y + 6, 12, UI.colors.muted)
  end
end

local function save_window()
  reaper.SetExtState(SECTION, "righe", tostring(#TOOLS) .. "_sp", true)
  reaper.SetExtState(SECTION, "finestra", table.concat({ gfx.dock(-1, 0, 0, 0, 0) }, ","), true)
end

local function loop()
  local c = gfx.getchar()
  if c < 0 or c == 27 or S.quit then
    save_window()
    gfx.quit()
    return
  end
  draw()
  gfx.update()
  reaper.defer(loop)
end

if reaper.set_action_options then reaper.set_action_options(1 | 4); reaper.atexit(function() reaper.set_action_options(8) end) end
local d, px, py, pw, ph = (reaper.GetExtState(SECTION, "finestra") .. ","):match("([^,]*),([^,]*),([^,]*),([^,]*),([^,]*)")
-- Le versioni a cinque o sei righe memorizzavano solo le dimensioni.
local previous = reaper.GetExtState(SECTION, "righe")
local cur_layout = tostring(#TOOLS) .. "_sp"
if tonumber(ph) and tonumber(pw) and previous ~= cur_layout then
  local prev_n = tonumber(previous)
  local zoom = prev_n and tonumber(ph) / (120 + 60 * prev_n) or tonumber(pw) / BASE_W
  ph = math.max(tonumber(ph), math.floor(BASE_H * math.min(initial_scale, zoom) + 0.5))
end
-- gfx.dock restituisce le dimensioni reali. Lo zoom iniziale si applica una sola volta.
local w = tonumber(pw) and tonumber(pw) / initial_scale or BASE_W
local h = tonumber(ph) and tonumber(ph) / initial_scale or BASE_H
gfx.init(T("ZP Strumenti"), w, h, tonumber(d) or 0, tonumber(px) or 260, tonumber(py) or 160)
loop()
