-- @noindex
-- ZP Suite by Paolo Balestri

-- ZP Studio Suite shared UI helpers
-- Small gfx primitives shared by ZP Studio Suite Lua windows.

-- Zoom proporzionale: se lo script chiamante ha impostato ZP_GFX_SCALE_FN, "gfx" in questo
-- file diventa l'involucro di ZP_GfxScale.lua; altrimenti e' la tabella gfx di REAPER, come prima.
local gfx = gfx
if rawget(_G, "ZP_GFX_SCALE_FN") then
  local dir = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")
  local load_ok, chunk = pcall(loadfile, dir .. package.config:sub(1, 1) .. "ZP_GfxScale.lua")
  if load_ok and chunk then
    local run_ok, mod = pcall(chunk)
    if run_ok and type(mod) == "table" and mod.wrap then gfx = mod.wrap(gfx) end
  end
end

local UI = {}

UI.VERSION = "v1.0.0"

-- Punti in piu' per le finestre che NON passano da ZP_GfxScale (i due Gobbo lo impostano a 2).
-- Nelle finestre con zoom proporzionale resta 0: li' ci pensa ZP_GfxScale.FONT_BONUS.
UI.font_bonus = 0

-- Firma della Suite (stile "2" scelto da Paolo il 2026-10-09): marchio Lato Cardioide piccolo +
-- "ZP Studio Suite <versione> · Lato Cardioide". La versione si legge dalla @version del 00,
-- cosi' non resta indietro. Il marchio e' img/lato_cardioide.png (96x96, dal favicon del sito).
local UI_DIR = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")
local LOGO_IMG = 1023   -- slot gfx alto: gli script usano quelli bassi
local logo_state = nil  -- nil = da caricare, false = assente, true = pronto

function UI.suite_version()
  if UI._suite_version == nil then
    local f = io.open(UI_DIR .. "/00_Apri_Help_ZP_Studio_Suite.lua", "r")
    local head = f and f:read(4000) or ""
    if f then f:close() end
    UI._suite_version = head:match("@version%s+([%w%.%-]+)") or ""
  end
  return UI._suite_version
end

function UI.credit_text()
  local v = UI.suite_version()
  return "ZP Studio Suite" .. (v ~= "" and (" " .. v) or "") .. " · ", "latocardioide.it · dubbertools.com"
end

-- Marchio Lato Cardioide quadrato di lato s a x,y. Restituisce false se l'immagine manca.
function UI.draw_logo(x, y, s)
  if logo_state == nil and gfx.loadimg then
    logo_state = (gfx.loadimg(LOGO_IMG, UI_DIR .. "/img/lato_cardioide.png") or -1) >= 0
  end
  if logo_state then gfx.blit(LOGO_IMG, 1, 0, 0, 0, 96, 96, x, y, s, s) end
  return logo_state
end

-- Disegna la firma a x,y (marchio alto come il testo + due parti di testo). Restituisce la larghezza.
function UI.draw_credit(x, y, size)
  size = size or 13
  local x0 = x
  if UI.draw_logo(x, y - 1, size + 3) then x = x + size + 8 end
  local a, b = UI.credit_text()
  gfx.setfont(1, "Arial", size)
  local c = UI.colors.credit       -- gfx.set diretto: set_color e' definita piu' in basso
  gfx.set(c[1], c[2], c[3], 1)
  gfx.x, gfx.y = x, y
  gfx.drawstr(a)
  x = x + gfx.measurestr(a)
  c = UI.colors.gold
  gfx.set(c[1], c[2], c[3], 1)
  gfx.x, gfx.y = x, y
  gfx.drawstr(b)
  return x + gfx.measurestr(b) - x0
end

UI.colors = {
  bg = {0.07, 0.07, 0.09, 1},
  panel = {0.10, 0.10, 0.14, 1},
  panel_border = {0.32, 0.31, 0.42, 1},
  title = {0.92, 0.88, 0.78, 1},
  credit = {0.56, 0.72, 0.86, 1},
  gold = {0.85, 0.70, 0.48, 1},          -- oro del marchio Lato Cardioide (#d8b37a)
  text = {0.92, 0.91, 0.94, 1},
  muted = {0.68, 0.66, 0.74, 1},
  disabled = {0.48, 0.48, 0.50, 1},
  blue = {0.16, 0.42, 0.60, 1},
  green = {0.12, 0.50, 0.25, 1},
  red = {0.55, 0.10, 0.10, 1}
}

local function set_color(c)
  gfx.set(c[1], c[2], c[3], c[4] or 1)
end

local function brighten(c, amount)
  return {
    math.min(1, (c[1] or 0) + amount),
    math.min(1, (c[2] or 0) + amount),
    math.min(1, (c[3] or 0) + amount),
    c[4] or 1
  }
end

function UI.set_color(c)
  set_color(c)
end

function UI.point_in_rect(x, y, rx, ry, rw, rh)
  return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

function UI.fit_text(text, max_w)
  text = tostring(text or "")
  if gfx.measurestr(text) <= max_w then return text end
  local suffix = "..."
  local suffix_w = gfx.measurestr(suffix)
  local out = ""
  for i = 1, #text do
    local next_byte=text:byte(i+1)
    if not next_byte or next_byte<128 or next_byte>=192 then
    local candidate = text:sub(1, i)
    if gfx.measurestr(candidate) + suffix_w > max_w then break end
    out = candidate
    end
  end
  return (out ~= "" and out:gsub("%s+$", "") or "") .. suffix
end

function UI.fill_background()
  set_color(UI.colors.bg)
  gfx.rect(0, 0, gfx.w, gfx.h, true)
end

local function draw_rect(rect, filled)
  if filled then
    UI.fill_round(rect.x, rect.y, rect.w, rect.h, rect.r or 4)
  elseif gfx.roundrect then
    gfx.roundrect(rect.x, rect.y, rect.w, rect.h, rect.r or 4, true)
  else
    gfx.rect(rect.x, rect.y, rect.w, rect.h, false)
  end
end

-- Stile piatto uniforme (come ZP SRT, deciso il 2026-11-26): fondo pieno, bordo da 1 px, nessun
-- riflesso. Normale = grigio-blu scuro; acceso = blu con bordo azzurro e testo bold chiaro;
-- "verde" per azioni pronte (salva/copia/play); rosso per stop/pericolo; ambra per avvisi.
local function button_colors(style)
  local colors = {
    normal = {0.13, 0.14, 0.19, 1},
    hover = {0.20, 0.24, 0.33, 1},
    active = {0.11, 0.35, 0.54, 1},
    border = {0.30, 0.32, 0.40, 1},
    border_hover = {0.56, 0.68, 0.86, 1},
    border_active = {0.48, 0.84, 1.00, 1},
    text = {0.86, 0.88, 0.93, 1},
    bold = false
  }
  if style == "copy" or style == "save" or style == "play" or style == "play_now" or style == "green" then
    colors.normal = {0.09, 0.36, 0.19, 1}
    colors.hover = {0.14, 0.50, 0.26, 1}
    colors.active = {0.14, 0.50, 0.26, 1}
    colors.border = {0.36, 0.80, 0.48, 1}
    colors.border_hover = {0.52, 0.96, 0.64, 1}
    colors.border_active = {0.52, 0.96, 0.64, 1}
    colors.text = {0.97, 0.98, 1.00, 1}
    colors.bold = true
  elseif style == "stop" or style == "danger" then
    colors.normal = {0.42, 0.10, 0.10, 1}
    colors.hover = {0.62, 0.15, 0.13, 1}
    colors.active = {0.78, 0.16, 0.12, 1}
    colors.border = {0.86, 0.42, 0.36, 1}
    colors.border_hover = {1.00, 0.56, 0.48, 1}
    colors.border_active = {1.00, 0.56, 0.48, 1}
    colors.text = {0.99, 0.95, 0.94, 1}
    colors.bold = true
  elseif style == "warning" then
    colors.normal = {0.26, 0.17, 0.06, 1}
    colors.hover = {0.40, 0.26, 0.07, 1}
    colors.active = {0.40, 0.26, 0.07, 1}
    colors.border = {0.80, 0.58, 0.20, 1}
    colors.border_hover = {0.95, 0.70, 0.26, 1}
    colors.border_active = {0.95, 0.70, 0.26, 1}
    colors.text = {0.99, 0.95, 0.86, 1}
  elseif style == "play_select" or style == "play_click" then
    colors.normal = {0.11, 0.22, 0.34, 1}
    colors.hover = {0.16, 0.34, 0.52, 1}
  end
  return colors
end

-- Opzione con led, per distinguere le scelte dai pulsanti di comando. style = "flag" (opzione
-- on/off, led verde) oppure "radio" (una sola scelta tra piu', led azzurro). Led acceso = attivo.
-- Il riquadro e' incassato (piu' scuro e a spigoli vivi), il pulsante e' rialzato e arrotondato.
function UI.draw_flag(rect, label, on, enabled, clicked, style)
  enabled = enabled ~= false
  local hover = enabled and UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h)
  gfx.set(0.055, 0.065, 0.085, 1)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, true)
  gfx.set(hover and 0.46 or 0.24, hover and 0.58 or 0.27, hover and 0.76 or 0.34, 1)
  gfx.rect(rect.x, rect.y, rect.w, rect.h, false)
  gfx.set(0.02, 0.025, 0.035, 1)
  gfx.line(rect.x + 1, rect.y + 1, rect.x + rect.w - 2, rect.y + 1)
  local cx, cy = rect.x + 14, rect.y + math.floor(rect.h / 2)
  local r, g, b = 0.32, 0.92, 0.52
  if style == "radio" then r, g, b = 0.36, 0.78, 1.00 end
  if not enabled then r, g, b = 0.3, 0.3, 0.32 end
  if on then
    gfx.set(r, g, b, 0.22)
    gfx.circle(cx, cy, 8, true)
    gfx.set(r, g, b, 1)
    gfx.circle(cx, cy, 5, true)
    gfx.set(1, 1, 1, 0.55)
    gfx.circle(cx - 1, cy - 1, 1.6, true)
  else
    gfx.set(0.10, 0.11, 0.14, 1)
    gfx.circle(cx, cy, 5, true)
    gfx.set(0.36, 0.39, 0.46, 1)
    gfx.circle(cx, cy, 5, false)
  end
  gfx.setfont(1, "Arial", (rect.font or 13) + UI.font_bonus, on and "b" or "")
  if not enabled then gfx.set(0.44, 0.46, 0.52, 1)
  elseif on then gfx.set(0.97, 0.98, 1.00, 1)
  else gfx.set(0.70, 0.74, 0.82, 1) end
  local fit = UI.fit_text(label, rect.w - 32)
  local _, th = gfx.measurestr(fit)
  gfx.x = rect.x + 28
  gfx.y = rect.y + math.floor((rect.h - th) / 2)
  gfx.drawstr(fit)
  return clicked and hover or false
end

function UI.draw_button(rect, label, active, enabled, clicked, style)
  enabled = enabled ~= false
  rect.r = rect.r or 5
  local hover = enabled and UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h)
  local colors = button_colors(style)
  local fill = active and colors.active or (hover and colors.hover or colors.normal)
  local border = active and colors.border_active or (hover and colors.border_hover or colors.border)
  if not enabled then
    fill = {0.085, 0.09, 0.11, 1}
    border = {0.20, 0.21, 0.25, 1}
  elseif active and hover then
    fill = brighten(fill, 0.03)
  end
  set_color(fill)
  UI.fill_round(rect.x, rect.y, rect.w, rect.h, rect.r)
  set_color(border)
  if gfx.roundrect then gfx.roundrect(rect.x, rect.y, rect.w - 1, rect.h - 1, rect.r, true)
  else gfx.rect(rect.x, rect.y, rect.w, rect.h, false) end

  local text_x = rect.x + 10
  local text_w = rect.w - 20
  local cy = rect.y + math.floor(rect.h * 0.5)
  local icon_dim = enabled and 1.0 or 0.42
  if rect.no_icon then
    text_x = rect.x + 4
    text_w = rect.w - 8
  elseif style == "copy" then
    gfx.set(enabled and 0.86 or 0.42, enabled and 0.94 or 0.42, enabled and 1.0 or 0.42, 1)
    gfx.rect(rect.x + 10, cy - 7, 10, 12, false)
    gfx.rect(rect.x + 14, cy - 3, 10, 12, false)
    text_x = rect.x + 30
    text_w = rect.w - 38
  elseif style == "play_select" or style == "play_click" then
    local ix = rect.x + 9
    gfx.set(enabled and 0.98 or 0.42, enabled and 0.82 or 0.42, enabled and 0.42 or 0.42, 1)
    gfx.line(ix, cy - 8, ix, cy + 8)
    gfx.triangle(ix + 1, cy - 8, ix + 1, cy - 2, ix + 10, cy - 5, true)
    gfx.set(enabled and 0.86 or 0.42, enabled and 0.94 or 0.42, enabled and 1.0 or 0.42, 1)
    gfx.triangle(ix + 15, cy - 6, ix + 15, cy + 6, ix + 26, cy, true)
    text_x = rect.x + 39
    text_w = rect.w - 45
  elseif style == "play" or style == "play_now" then
    gfx.set(enabled and 0.86 or 0.42, enabled and 0.94 or 0.42, enabled and 1.0 or 0.42, 1)
    gfx.triangle(rect.x + 11, cy - 6, rect.x + 11, cy + 6, rect.x + 22, cy, true)
    text_x = rect.x + 30
    text_w = rect.w - 38
  elseif style == "stop" then
    gfx.set(enabled and 1.0 or 0.42, enabled and 0.86 or 0.42, enabled and 0.82 or 0.42, 1)
    gfx.rect(rect.x + 12, cy - 6, 12, 12, true)
    text_x = rect.x + 32
    text_w = rect.w - 40
  elseif style == "save" then
    local ix = rect.x + 10
    local iy = cy - 8
    gfx.set(enabled and 0.90 or 0.42, enabled and 0.98 or 0.42, enabled and 0.90 or 0.42, 1)
    gfx.rect(ix, iy, 15, 16, false)
    gfx.rect(ix + 3, iy + 2, 8, 5, true)
    gfx.rect(ix + 4, iy + 10, 8, 4, false)
    text_x = rect.x + 31
    text_w = rect.w - 38
  end

  local font_size = (rect.font or 13) + UI.font_bonus   -- rect.font: dimensione scelta dalla finestra
  local bold = (active or colors.bold) and "b" or ""
  gfx.setfont(1, "Arial", font_size, bold)
  if not enabled then gfx.set(0.44, 0.46, 0.52, 1)
  elseif active or hover then gfx.set(0.97, 0.98, 1.00, 1)
  else gfx.set(colors.text[1], colors.text[2], colors.text[3], 1) end
  local fit = UI.fit_text(label, text_w)
  local tw, th = gfx.measurestr(fit)
  gfx.x = rect.align_left and text_x or (text_x + math.max(0, math.floor((text_w - tw) * 0.5)))
  gfx.y = rect.y + math.floor((rect.h - th) * 0.5)
  gfx.drawstr(fit)
  return clicked and enabled and hover
end


local function script_dir_from_debug()
  local info = debug.getinfo(2, "S") or debug.getinfo(1, "S")
  local source = info and info.source or ""
  source = source:gsub("^@", "")
  return source:match("^(.*)[/\\]") or "."
end

-- Indirizzo file:// codificato: con il percorso "nudo" su macOS il comando open cerca un file
-- chiamato letteralmente "index.html#sezione" e non apre niente.
function UI.help_url(path, anchor)
  path = tostring(path):gsub("\\", "/")
  if not path:match("^/") then path = "/" .. path end          -- Windows: C:/... -> /C:/...
  local encoded = path:gsub("[^%w%-%._~/:]", function(c) return string.format("%%%02X", c:byte()) end)
  local suffix = (anchor and anchor ~= "") and ("#" .. tostring(anchor):gsub("#", "")) or ""
  return "file://" .. encoded .. suffix
end

function UI.open_url(url)
  local os_name = reaper.GetOS and reaper.GetOS() or ""
  if os_name:match("Win") then
    os.execute('start "" "' .. url .. '"')
  elseif os_name:match("OSX") or os_name:match("macOS") then
    os.execute("open " .. string.format("%q", url))
  else
    os.execute("xdg-open " .. string.format("%q", url) .. " >/dev/null 2>&1 &")
  end
end

local Lingua
pcall(function()
  local dir = script_dir_from_debug()
  Lingua = dofile(dir .. "/ZP_Lingua.lua")
end)

function UI.T(s)
  if Lingua and Lingua.T then return Lingua.T(s) end
  return s
end

function UI.get_lingua()
  if Lingua and Lingua.get_lingua then return Lingua.get_lingua() end
  return "it"
end

function UI.set_lingua(l)
  if Lingua and Lingua.set_lingua then return Lingua.set_lingua(l) end
  return l
end

if not _G.T then
  _G.T = UI.T
end

function UI.open_help(anchor, page)
  local base_dir = script_dir_from_debug()
  local target_page = page or "index.html"
  local lang = UI.get_lingua()
  if lang and lang ~= "it" then
    local localized = base_dir .. "/help/" .. lang .. "/" .. target_page
    local f = io.open(localized, "r")
    if f then
      f:close()
      target_page = lang .. "/" .. target_page
    end
  end
  UI.open_url(UI.help_url(base_dir .. "/help/" .. target_page, anchor))
end

function UI.draw_help_button(rect, clicked, anchor)
  rect = rect or { x = gfx.w - 54, y = 18, w = 34, h = 28 }
  local hit = UI.draw_button(rect, "?", false, true, clicked, "tab")
  if hit then UI.open_help(anchor) end
  return hit
end

function UI.draw_header(opts)
  opts = opts or {}
  local x = opts.x or 22
  local y = opts.y or 16
  local icon_size = opts.icon_size or 34
  if opts.icon_id and opts.icon_id >= 0 then
    gfx.blit(opts.icon_id, 1, 0, 0, 0, opts.icon_src_size or 30, opts.icon_src_size or 30, x, y, icon_size, icon_size)
  elseif opts.fallback_icon then
    opts.fallback_icon(x, y, icon_size)
  end

  gfx.setfont(1, "Arial", opts.title_size or 21)
  set_color(UI.colors.title)
  gfx.x = x + icon_size + 10
  gfx.y = y + 2
  gfx.drawstr(opts.title or "")

  -- firma: quella comune della Suite; opts.credit_own = una firma propria (es. altri autori)
  if opts.credit_own then
    gfx.setfont(1, "Arial", opts.credit_size or 12)
    set_color(UI.colors.credit)
    gfx.x, gfx.y = x + icon_size + 10, y + (opts.credit_offset or 28)
    gfx.drawstr(opts.credit_own)
  else
    UI.draw_credit(x + icon_size + 10, y + (opts.credit_offset or 28), math.max(13, opts.credit_size or 13))
  end

  if opts.description and opts.description ~= "" then
    gfx.setfont(1, "Arial", opts.description_size or 15)
    set_color(UI.colors.muted)
    gfx.x = x
    gfx.y = y + 52
    gfx.drawstr(UI.fit_text(opts.description, gfx.w - (x * 2)))
  end
end

---------------------------------------------------------------------------
-- Controlli "a tema": pannelli di zona, interruttori con LED, pulsanti tondi
-- del trasporto, pomelli. Disegno immediato come draw_button: si chiamano a ogni
-- giro e restituiscono se sono stati usati.
---------------------------------------------------------------------------

-- Rettangolo pieno con gli angoli tondi (gfx.roundrect disegna solo il contorno).
function UI.fill_round(x, y, w, h, r)
  r = math.max(0, math.min(r or 6, math.floor(math.min(w, h) / 2)))
  if r < 2 then gfx.rect(x, y, w, h, true) return end
  gfx.rect(x + r, y, w - 2 * r, h, true)
  gfx.rect(x, y + r, r, h - 2 * r, true)
  gfx.rect(x + w - r, y + r, r, h - 2 * r, true)
  gfx.circle(x + r, y + r, r, true, true)
  gfx.circle(x + w - r - 1, y + r, r, true, true)
  gfx.circle(x + r, y + h - r - 1, r, true, true)
  gfx.circle(x + w - r - 1, y + h - r - 1, r, true, true)
end

-- Pannello di una zona: fondo appena piu' chiaro, bordo, titolo piccolo in alto.
-- Restituisce il rettangolo utile, sotto il titolo.
function UI.draw_panel(rect, title, opts)
  opts = opts or {}
  local fill = opts.fill or {0.085, 0.090, 0.110, 1}
  set_color(fill)
  UI.fill_round(rect.x, rect.y, rect.w, rect.h, 7)
  set_color(opts.border or {0.22, 0.23, 0.28, 1})
  if gfx.roundrect then gfx.roundrect(rect.x, rect.y, rect.w - 1, rect.h - 1, 7, true)
  else gfx.rect(rect.x, rect.y, rect.w, rect.h, false) end
  local top = 8
  if title and title ~= "" then
    gfx.setfont(1, "Arial", 11, "b")
    gfx.set(0.58, 0.62, 0.70, 1)
    gfx.x, gfx.y = rect.x + 10, rect.y + 5
    gfx.drawstr(UI.fit_text(title, rect.w - 20))
    top = 22
  end
  return { x = rect.x + 10, y = rect.y + top, w = rect.w - 20, h = rect.h - top - 8 }
end

-- Interruttore: pulsante con una spia a sinistra (verde = acceso).
function UI.draw_toggle(rect, label, on, enabled, clicked)
  enabled = enabled ~= false
  local hover = enabled and UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h)
  local fill = hover and {0.20, 0.21, 0.27, 1} or {0.13, 0.13, 0.17, 1}
  if not enabled then fill = {0.08, 0.08, 0.10, 1} end
  set_color(fill)
  UI.fill_round(rect.x, rect.y, rect.w, rect.h, 5)
  gfx.set(0.36, 0.38, 0.46, enabled and 1 or 0.5)
  if gfx.roundrect then gfx.roundrect(rect.x, rect.y, rect.w - 1, rect.h - 1, 5, true)
  else gfx.rect(rect.x, rect.y, rect.w, rect.h, false) end
  local cx, cy, r = rect.x + 13, rect.y + math.floor(rect.h / 2), 5
  if on and enabled then
    gfx.set(0.25, 0.95, 0.45, 0.25); gfx.circle(cx, cy, r + 3, true, true)
    gfx.set(0.30, 0.95, 0.48, 1)
  else
    gfx.set(0.22, 0.24, 0.28, 1)
  end
  gfx.circle(cx, cy, r, true, true)
  gfx.setfont(1, "Arial", (rect.font or 13) + UI.font_bonus, on and "b" or "")
  local v = enabled and (on and 0.96 or 0.78) or 0.45
  gfx.set(v, v, v + 0.02, 1)
  local text = UI.fit_text(label, rect.w - 32)
  local _, th = gfx.measurestr(text)
  gfx.x, gfx.y = rect.x + 25, rect.y + math.floor((rect.h - th) / 2)
  gfx.drawstr(text)
  return clicked and enabled and hover
end

-- Simboli disegnati (niente font di icone in gfx).
function UI.draw_symbol(kind, cx, cy, s)
  if kind == "rec" then
    gfx.circle(cx, cy, s * 0.42, true, true)
  elseif kind == "stop" then
    local h = math.floor(s * 0.70)
    gfx.rect(cx - h / 2, cy - h / 2, h, h, true)
  elseif kind == "pause" then
    local h, w = math.floor(s * 0.62), math.max(2, math.floor(s * 0.20))
    gfx.rect(cx - w - math.floor(w * 0.6), cy - h / 2, w, h, true)
    gfx.rect(cx + math.floor(w * 0.6), cy - h / 2, w, h, true)
  elseif kind == "play" then
    local h = s * 0.42
    gfx.triangle(cx - h * 0.75, cy - h, cx - h * 0.75, cy + h, cx + h * 0.95, cy)
  elseif kind == "prev" or kind == "next" then
    local h, d = s * 0.32, (kind == "prev") and -1 or 1
    -- due triangoli e una sbarra: indietro / avanti
    gfx.triangle(cx - d * h * 0.9, cy - h, cx - d * h * 0.9, cy + h, cx + d * h * 0.1, cy)
    gfx.triangle(cx + d * h * 0.1, cy - h, cx + d * h * 0.1, cy + h, cx + d * h * 1.1, cy)
    gfx.rect((d < 0) and (cx - h * 1.25) or (cx + h * 1.1), cy - h, math.max(2, s * 0.08), h * 2, true)
  elseif kind == "left" or kind == "right" then
    local h, d = s * 0.30, (kind == "left") and -1 or 1
    gfx.triangle(cx - d * h * 0.6, cy - h, cx - d * h * 0.6, cy + h, cx + d * h * 0.7, cy)
  elseif kind == "start" then
    local h = s * 0.30
    gfx.rect(cx - h * 1.0, cy - h, math.max(2, s * 0.08), h * 2, true)
    gfx.triangle(cx + h * 0.9, cy - h, cx + h * 0.9, cy + h, cx - h * 0.6, cy)
  end
end

-- Lucchetto: chiuso (acceso) o aperto.
function UI.draw_lock(cx, cy, s, locked)
  local bw, bh = math.floor(s * 0.62), math.floor(s * 0.46)
  local bx, by = cx - bw / 2, cy - bh / 2 + s * 0.14
  gfx.rect(bx, by, bw, bh, true)
  local r = bw * 0.32
  local ax = locked and cx or (cx + bw * 0.30)
  for t = 0, 1 do   -- archetto spesso 2 px
    if gfx.arc then gfx.arc(ax, by - 1, r - t, -math.pi / 2, math.pi / 2, true)
    else gfx.circle(ax, by - 1, r - t, false, true) end
  end
  if locked then gfx.line(ax - r, by - 1, ax - r, by); gfx.line(ax + r - 1, by - 1, ax + r - 1, by) end
end

-- Pulsante tondo del trasporto. kind: rec, stop, play, prev, next.
-- opts.caption: testo sotto il cerchio (dentro rect.h). Restituisce clic.
local ROUND_COLORS = {
  rec  = { normal = {0.62, 0.07, 0.06, 1}, hover = {0.82, 0.12, 0.10, 1}, active = {1.00, 0.16, 0.12, 1}, icon = {1, 0.93, 0.92, 1} },
  play = { normal = {0.08, 0.38, 0.18, 1}, hover = {0.12, 0.56, 0.26, 1}, active = {0.20, 0.82, 0.38, 1}, icon = {0.93, 1, 0.94, 1} },
  stop = { normal = {0.17, 0.18, 0.22, 1}, hover = {0.27, 0.28, 0.34, 1}, active = {0.40, 0.42, 0.50, 1}, icon = {0.95, 0.95, 0.97, 1} },
  -- pausa: grigia; accesa (in pausa) ambra
  pause = { normal = {0.17, 0.18, 0.22, 1}, hover = {0.27, 0.28, 0.34, 1}, active = {0.86, 0.58, 0.12, 1}, icon = {0.95, 0.95, 0.97, 1} },
}
function UI.draw_round_button(rect, kind, active, enabled, clicked, opts)
  opts = opts or {}
  enabled = enabled ~= false
  local cap_h = opts.caption and 16 or 0
  local d = math.min(rect.w, rect.h - cap_h)
  local r = math.floor(d / 2)
  local cx, cy = rect.x + math.floor(rect.w / 2), rect.y + r
  local mx, my = gfx.mouse_x - cx, gfx.mouse_y - cy
  local hover = enabled and (mx * mx + my * my) <= r * r
  local pal = ROUND_COLORS[kind] or ROUND_COLORS.stop
  local fill = active and pal.active or (hover and pal.hover or pal.normal)
  if not enabled then fill = {0.09, 0.09, 0.11, 1} end
  gfx.set(0, 0, 0, 0.45); gfx.circle(cx + 1, cy + 2, r, true, true)
  set_color(fill); gfx.circle(cx, cy, r, true, true)
  gfx.set(1, 1, 1, active and 0.75 or (hover and 0.45 or 0.22)); gfx.circle(cx, cy, r, false, true)
  if active then gfx.set(1, 1, 1, 0.35); gfx.circle(cx, cy, r + 3, false, true) end
  local ic = enabled and pal.icon or {0.45, 0.45, 0.47, 1}
  set_color(ic)
  UI.draw_symbol(kind, cx, cy, d * 0.62)
  if opts.caption then
    gfx.setfont(1, "Arial", opts.caption_size or 11, "b")
    gfx.set(0.70, 0.73, 0.80, 1)
    local t = UI.fit_text(opts.caption, rect.w + 16)
    local tw = gfx.measurestr(t)
    gfx.x, gfx.y = cx - tw / 2, rect.y + d + 3
    gfx.drawstr(t)
  end
  return clicked and enabled and hover
end

-- Pomello. k = { id, value, min, max, default, step, label, text, enabled, pressed }
--   pressed: il tasto del mouse e' appena sceso (lo sa chi chiama).
-- Si usa trascinando in su/giu', con la rotella, doppio clic = valore di partenza.
-- Restituisce il nuovo valore e se e' cambiato.
UI._knob = { drag = nil, last_press = {} }
function UI.draw_knob(rect, k)
  local enabled = k.enabled ~= false
  local lo, hi = k.min or 0, k.max or 1
  local step = k.step or ((hi - lo) / 100)
  local value = math.max(lo, math.min(hi, tonumber(k.value) or lo))
  -- inline: cerchio a sinistra e scritte a destra (per le strisce basse)
  local d = k.inline and (rect.h - 2) or math.min(rect.w, rect.h - 30)
  local r = math.floor(d / 2)
  local cx, cy = rect.x + math.floor(rect.w / 2), rect.y + r + 1
  if k.inline then cx, cy = rect.x + r + 1, rect.y + math.floor(rect.h / 2) end
  local hover = enabled and UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, cx - r - 4, cy - r - 4, 2 * r + 8, 2 * r + 8)
  local down = (gfx.mouse_cap & 1) == 1
  local new = value
  local function snap(v)
    v = lo + math.floor((v - lo) / step + 0.5) * step
    return math.max(lo, math.min(hi, v))
  end
  local drag = UI._knob.drag
  if enabled and not k.readonly then
    if k.pressed and hover then
      local now = reaper.time_precise()
      local last = UI._knob.last_press[k.id]
      if last and now - last < 0.35 and k.default ~= nil then
        new = k.default
        UI._knob.last_press[k.id] = nil
      else
        UI._knob.last_press[k.id] = now
        UI._knob.drag = { id = k.id, y0 = gfx.mouse_y, v0 = value }
      end
    elseif drag and drag.id == k.id then
      if down then
        -- 160 pixel = tutta la corsa; con Shift dieci volte piu' fine
        local span = ((gfx.mouse_cap & 8) == 8) and 1600 or 160
        new = snap(drag.v0 + (drag.y0 - gfx.mouse_y) * (hi - lo) / span)
      else
        UI._knob.drag = nil
      end
    end
    if hover and gfx.mouse_wheel ~= 0 then
      new = snap(value + ((gfx.mouse_wheel > 0) and step or -step))
      gfx.mouse_wheel = 0
    end
  end

  local a0, a1 = -math.pi * 0.75, math.pi * 0.75
  local frac = (hi > lo) and (new - lo) / (hi - lo) or 0
  local av = a0 + (a1 - a0) * frac
  local function pt(a, rr) return cx + rr * math.sin(a), cy - rr * math.cos(a) end
  -- corona: binario spento e parte accesa fino al valore
  local function arc(from, to, rr)
    local n = math.max(2, math.floor(math.abs(to - from) / 0.08))
    local px, py = pt(from, rr)
    for i = 1, n do
      local x2, y2 = pt(from + (to - from) * i / n, rr)
      gfx.line(px, py, x2, y2, 1)
      px, py = x2, y2
    end
  end
  gfx.set(0.20, 0.21, 0.26, 1)
  for t = 0, 2 do arc(a0, a1, r + 2 - t) end
  if enabled then
    gfx.set(0.25, 0.68, 1.00, 1)
    for t = 0, 2 do arc(a0, av, r + 2 - t) end
  end
  local active = drag and drag.id == k.id
  gfx.set(0, 0, 0, 0.45); gfx.circle(cx + 1, cy + 2, r - 4, true, true)
  if not enabled then gfx.set(0.09, 0.09, 0.11, 1)
  elseif active then gfx.set(0.30, 0.32, 0.40, 1)
  elseif hover then gfx.set(0.24, 0.25, 0.31, 1)
  else gfx.set(0.17, 0.18, 0.22, 1) end
  gfx.circle(cx, cy, r - 4, true, true)
  gfx.set(1, 1, 1, enabled and 0.25 or 0.1); gfx.circle(cx, cy, r - 4, false, true)
  local x1, y1 = pt(av, (r - 4) * 0.25)
  local x2, y2 = pt(av, r - 6)
  gfx.set(1, 1, 1, enabled and 0.95 or 0.35)
  gfx.line(x1, y1, x2, y2, 1); gfx.line(x1 + 1, y1, x2 + 1, y2, 1)

  if k.inline then
    local tx = rect.x + d + 8
    gfx.setfont(1, "Arial", 11)
    gfx.set(0.62, 0.66, 0.74, 1)
    gfx.x, gfx.y = tx, rect.y + math.floor(rect.h / 2) - 13
    gfx.drawstr(UI.fit_text(k.label or "", rect.x + rect.w - tx))
    gfx.setfont(1, "Arial", 12, "b")
    gfx.set(enabled and 0.95 or 0.5, enabled and 0.95 or 0.5, enabled and 0.97 or 0.5, 1)
    gfx.x, gfx.y = tx, rect.y + math.floor(rect.h / 2)
    gfx.drawstr(UI.fit_text(k.text or tostring(new), rect.x + rect.w - tx))
    return new, new ~= value, hover or active
  end
  gfx.setfont(1, "Arial", 12, "b")
  gfx.set(enabled and 0.95 or 0.5, enabled and 0.95 or 0.5, enabled and 0.97 or 0.5, 1)
  local text = UI.fit_text(k.text or tostring(new), rect.w + 10)
  local tw = gfx.measurestr(text)
  gfx.x, gfx.y = cx - tw / 2, rect.y + d + 3
  gfx.drawstr(text)
  gfx.setfont(1, "Arial", 11)
  gfx.set(0.62, 0.66, 0.74, 1)
  local lb = UI.fit_text(k.label or "", rect.w + 10)
  tw = gfx.measurestr(lb)
  gfx.x, gfx.y = cx - tw / 2, rect.y + d + 17
  gfx.drawstr(lb)
  return new, new ~= value, hover or active
end

-- Testo a capo nella larghezza data. Restituisce le righe.
function UI.wrap_text(text, max_w)
  local lines = {}
  for para in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
    local line = ""
    for word in para:gmatch("%S+") do
      local cand = (line == "") and word or (line .. " " .. word)
      if gfx.measurestr(cand) <= max_w or line == "" then line = cand
      else lines[#lines + 1] = line; line = word end
    end
    lines[#lines + 1] = line
  end
  return lines
end

-- Finestra modale scrollabile di anteprima/conferma riutilizzabile in tutti gli script ZP.
-- modal = { title, subtitle, rows = { "riga" | { idx, left, right, right_tone } }, note, buttons = { { id, label, style } }, scroll }
-- Restituisce l'id del pulsante scelto oppure nil mentre resta aperta.
function UI.draw_confirm_modal(modal, pressed, wheel, ch)
  if not modal then return nil end
  local W, H = gfx.w, gfx.h
  local full = modal.fullscreen == true
  local mw = full and W or math.max(420, math.min(W - 36, 860))
  local mh = full and H or math.max(300, math.min(H - 36, 560))
  local mx = full and 0 or math.floor((W - mw) * 0.5)
  local my = full and 0 or math.floor((H - mh) * 0.5)

  -- Sfondo oscurato (solo quando sovrapposto a una finestra esistente)
  if not full then
    gfx.set(0.03, 0.04, 0.06, 0.80)
    gfx.rect(0, 0, W, H, 1)
  end

  -- Cornice finestra modale
  gfx.set(0.09, 0.11, 0.15, 1.0)
  gfx.rect(mx, my, mw, mh, 1)
  if not full then
    gfx.set(0.28, 0.42, 0.62, 0.95)
    gfx.rect(mx, my, mw, mh, 0)
  end
  gfx.set(0.22, 0.48, 0.78, 1.0)
  gfx.rect(mx, my, mw, 3, 1)

  local pad = 18
  local inner_w = mw - pad * 2
  local y = my + 16

  -- Titolo + contatore elementi
  gfx.setfont(1, "Arial", 17, "b")
  gfx.set(0.95, 0.97, 1.0, 1.0)
  gfx.x, gfx.y = mx + pad, y
  gfx.drawstr(UI.fit_text(modal.title or "Conferma", inner_w - 150))

  local rows = modal.rows or {}
  local badge = modal.badge or string.format("%d elementi", #rows)
  gfx.setfont(1, "Arial", 12, "b")
  local bw = gfx.measurestr(badge) + 16
  gfx.set(0.14, 0.24, 0.36, 1.0)
  gfx.rect(mx + mw - pad - bw, y + 1, bw, 20, 1)
  gfx.set(0.32, 0.58, 0.84, 0.90)
  gfx.rect(mx + mw - pad - bw, y + 1, bw, 20, 0)
  gfx.set(0.84, 0.93, 1.0, 1.0)
  gfx.x, gfx.y = mx + mw - pad - bw + 8, y + 4
  gfx.drawstr(badge)
  y = y + 28

  -- Sottotitolo con ritorno a capo
  if modal.subtitle and modal.subtitle ~= "" then
    gfx.setfont(1, "Arial", 13)
    gfx.set(0.76, 0.81, 0.89, 1.0)
    local sub_lines = UI.wrap_text(modal.subtitle, inner_w)
    for i = 1, math.min(3, #sub_lines) do
      gfx.x, gfx.y = mx + pad, y
      gfx.drawstr(sub_lines[i])
      y = y + 17
    end
    y = y + 6
  end

  local note_h = (modal.note and modal.note ~= "") and 22 or 0
  local btn_bar_h = 46
  local list_x = mx + pad
  local list_y = y
  local list_w = inner_w
  local list_h = math.max(96, (my + mh - pad - btn_bar_h - note_h) - list_y)
  local row_h = 24
  local vis_rows = math.max(1, math.floor((list_h - 6) / row_h))
  local max_scroll = math.max(0, #rows - vis_rows)

  modal.scroll = modal.scroll or 0
  if wheel and wheel ~= 0 then
    local step = wheel > 0 and -3 or 3
    modal.scroll = modal.scroll + step
  end
  if ch == 30064 then modal.scroll = modal.scroll - 1          -- Up
  elseif ch == 1685026670 then modal.scroll = modal.scroll + 1 -- Down
  elseif ch == 1885828464 then modal.scroll = modal.scroll - vis_rows -- PgUp
  elseif ch == 1885824110 then modal.scroll = modal.scroll + vis_rows -- PgDn
  elseif ch == 1752132965 then modal.scroll = 0                -- Home
  elseif ch == 6647396 then modal.scroll = max_scroll          -- End
  end
  modal.scroll = math.max(0, math.min(max_scroll, math.floor(modal.scroll + 0.5)))

  -- Contenitore elenco
  gfx.set(0.06, 0.07, 0.10, 1.0)
  gfx.rect(list_x, list_y, list_w, list_h, 1)
  gfx.set(0.20, 0.25, 0.34, 1.0)
  gfx.rect(list_x, list_y, list_w, list_h, 0)

  local sb_w = max_scroll > 0 and 12 or 0
  local text_w = list_w - sb_w - 14
  local ry = list_y + 3
  for i = modal.scroll + 1, math.min(#rows, modal.scroll + vis_rows) do
    local r = rows[i]
    if (i % 2) == 0 then
      gfx.set(0.085, 0.105, 0.145, 1.0)
      gfx.rect(list_x + 1, ry, list_w - sb_w - 2, row_h, 1)
    end
    if type(r) == "table" then
      local idx_txt = tostring(r.idx or i) .. "."
      gfx.setfont(1, "Arial", 12, "b")
      gfx.set(0.54, 0.62, 0.74, 1.0)
      gfx.x, gfx.y = list_x + 8, ry + 5
      gfx.drawstr(idx_txt)
      local col_x = list_x + 38
      local rem_w = text_w - 30
      if r.right and r.right ~= "" then
        local lw = math.floor(rem_w * 0.50)
        local rw = rem_w - lw - 10
        gfx.setfont(1, "Arial", 13)
        gfx.set(0.92, 0.95, 0.99, 1.0)
        gfx.x, gfx.y = col_x, ry + 4
        gfx.drawstr(UI.fit_text(r.left or "", lw))
        if r.right_tone == "green" then
          gfx.set(0.48, 0.88, 0.62, 1.0)
        elseif r.right_tone == "amber" then
          gfx.set(0.95, 0.76, 0.38, 1.0)
        else
          gfx.set(0.68, 0.78, 0.92, 1.0)
        end
        gfx.x, gfx.y = col_x + lw + 10, ry + 4
        gfx.drawstr(UI.fit_text(r.right, rw))
      else
        gfx.setfont(1, "Arial", 13)
        gfx.set(0.92, 0.95, 0.99, 1.0)
        gfx.x, gfx.y = col_x, ry + 4
        gfx.drawstr(UI.fit_text(r.left or "", rem_w))
      end
    else
      gfx.setfont(1, "Arial", 13)
      gfx.set(0.92, 0.95, 0.99, 1.0)
      gfx.x, gfx.y = list_x + 10, ry + 4
      gfx.drawstr(UI.fit_text(tostring(r), text_w))
    end
    ry = ry + row_h
  end

  -- Scrollbar trascinabile
  if max_scroll > 0 then
    local sbx = list_x + list_w - sb_w - 2
    local sby = list_y + 3
    local sbh = list_h - 6
    gfx.set(0.11, 0.13, 0.18, 1.0)
    gfx.rect(sbx, sby, sb_w, sbh, 1)
    local thumb_h = math.max(24, math.floor(sbh * (vis_rows / math.max(1, #rows))))
    local track_h = math.max(1, sbh - thumb_h)
    local thumb_y = sby + math.floor((modal.scroll / max_scroll) * track_h)
    local down = (gfx.mouse_cap & 1) == 1
    if pressed and gfx.mouse_x >= sbx - 4 and gfx.mouse_x <= sbx + sb_w + 4 and gfx.mouse_y >= sby and gfx.mouse_y <= sby + sbh then
      modal.sb_drag = true
    end
    if not down then modal.sb_drag = false end
    if modal.sb_drag then
      local ratio = math.max(0, math.min(1, (gfx.mouse_y - sby - thumb_h * 0.5) / track_h))
      modal.scroll = math.floor(ratio * max_scroll + 0.5)
      thumb_y = sby + math.floor((modal.scroll / max_scroll) * track_h)
    end
    gfx.set(modal.sb_drag and 0.45 or 0.30, modal.sb_drag and 0.68 or 0.46, modal.sb_drag and 0.92 or 0.68, 1.0)
    gfx.rect(sbx + 2, thumb_y, sb_w - 4, thumb_h, 1)
  end

  -- Nota inferiore (opzionale)
  local ny = list_y + list_h + 6
  if note_h > 0 then
    gfx.setfont(1, "Arial", 12)
    gfx.set(0.92, 0.78, 0.42, 1.0)
    gfx.x, gfx.y = mx + pad, ny
    gfx.drawstr(UI.fit_text(modal.note, inner_w))
  end

  -- Barra pulsanti in basso
  local btns = modal.buttons or {
    { id = "cancel", label = "Annulla", style = "default" },
    { id = "ok",     label = "Procedi", style = "green" },
  }
  local by = my + mh - pad - 34
  local bx = mx + mw - pad
  local choice = nil

  -- Scorciatoie tastiera: Esc = annulla, Invio = azione primaria (ultimo pulsante)
  if ch == 27 then return "cancel" end
  if ch == 13 and #btns > 0 then return btns[#btns].id end

  gfx.setfont(1, "Arial", 13, "b")
  for i = #btns, 1, -1 do
    local b = btns[i]
    local lbl = b.label or b.id
    local w_b = math.max(108, math.floor(gfx.measurestr(lbl)) + 30)
    bx = bx - w_b
    local r = { x = bx, y = by, w = w_b, h = 34 }
    local hov = gfx.mouse_x >= r.x and gfx.mouse_x <= r.x + r.w and gfx.mouse_y >= r.y and gfx.mouse_y <= r.y + r.h
    if b.style == "green" then
      gfx.set(hov and 0.16 or 0.12, hov and 0.56 or 0.46, hov and 0.32 or 0.26, 1.0)
    elseif b.style == "blue" then
      gfx.set(hov and 0.18 or 0.14, hov and 0.48 or 0.40, hov and 0.76 or 0.64, 1.0)
    else
      gfx.set(hov and 0.22 or 0.16, hov and 0.26 or 0.20, hov and 0.34 or 0.27, 1.0)
    end
    gfx.rect(r.x, r.y, r.w, r.h, 1)
    if b.style == "green" then
      gfx.set(0.34, 0.80, 0.50, 1.0)
    elseif b.style == "blue" then
      gfx.set(0.38, 0.70, 0.96, 1.0)
    else
      gfx.set(0.34, 0.40, 0.50, 1.0)
    end
    gfx.rect(r.x, r.y, r.w, r.h, 0)
    gfx.set(0.96, 0.98, 1.0, 1.0)
    local tw, th = gfx.measurestr(lbl)
    gfx.x, gfx.y = r.x + math.floor((r.w - tw) * 0.5), r.y + math.floor((r.h - th) * 0.5)
    gfx.drawstr(lbl)
    if hov and pressed then choice = b.id end
    bx = bx - 10
  end

  if max_scroll > 0 then
    gfx.setfont(1, "Arial", 11)
    gfx.set(0.55, 0.62, 0.74, 1.0)
    gfx.x, gfx.y = mx + pad, by + 10
    gfx.drawstr("Scorri con rotella o barra a destra · Invio conferma · Esc annulla")
  end

  return choice
end

-- Apre una finestra autonoma scrollabile ZP Studio Suite (al posto di ShowMessageBox per riepiloghi/elenchi lunghi).
-- Chiude da sola alla scelta e richiama on_choice(choice_id) se fornito.
function UI.show_scrollable_dialog(spec, on_choice)
  if not spec then return end
  if not gfx or not gfx.init then
    local lines = {}
    if spec.subtitle and spec.subtitle ~= "" then lines[#lines + 1] = spec.subtitle; lines[#lines + 1] = "" end
    for _, r in ipairs(spec.rows or {}) do
      if type(r) == "table" then
        lines[#lines + 1] = (r.idx and (tostring(r.idx) .. ". ") or "") .. tostring(r.left or "") .. (r.right and ("  " .. tostring(r.right)) or "")
      else
        lines[#lines + 1] = tostring(r)
      end
    end
    if spec.note and spec.note ~= "" then lines[#lines + 1] = ""; lines[#lines + 1] = spec.note end
    if reaper and reaper.ShowMessageBox then
      reaper.ShowMessageBox(table.concat(lines, "\n"), spec.title or "ZP Studio Suite", 0)
    end
    if on_choice then on_choice("ok") end
    return
  end

  spec.fullscreen = true
  spec.scroll = spec.scroll or 0
  local w = spec.width or 760
  local h = spec.height or 500
  gfx.init(spec.title or "ZP Studio Suite", w, h)
  local last_down = false

  local function dialog_loop()
    local ch = gfx.getchar()
    if ch < 0 then
      gfx.quit()
      if on_choice then on_choice("cancel") end
      return
    end
    local down = (gfx.mouse_cap & 1) == 1
    local pressed = down and not last_down
    last_down = down
    local wheel = gfx.mouse_wheel or 0
    gfx.mouse_wheel = 0

    local choice = UI.draw_confirm_modal(spec, pressed, wheel, ch)
    if choice then
      gfx.quit()
      if on_choice then on_choice(choice) end
      return
    end
    gfx.update()
    reaper.defer(dialog_loop)
  end

  dialog_loop()
end

-- Finestra modale ZP per input di testo singolo (sostituisce il vecchio GetUserInputs grigio di REAPER).
-- modal = { title, subtitle, label, value, placeholder, ok_label, overwrite_label, cancel_label, fullscreen, cursor, suggestions, suggestions_label, scroll }
-- Restituisce (action, value): action = "ok" | "cancel" | nil mentre resta aperta.
-- Carattere da un codice di gfx.getchar, oppure nil per i tasti speciali.
function UI.char_from_code(code)
  if code >= 0x75000000 and code < 0x76000000 then code = code - 0x75000000
  elseif code >= 256 then
    -- Tasti speciali di gfx.getchar = lettere ASCII impacchettate ('up', 'f1', 'f10', 'ins'...)
    local n, all_ascii = code, true
    while n > 0 do
      local b = n % 256
      if b < 0x30 or b > 0x7A then all_ascii = false; break end
      n = (n - b) // 256
    end
    if all_ascii then return nil end
  end
  if code < 32 or code > 0x10FFFF or code == 127 or (code > 126 and code < 160) then return nil end
  if code < 128 then return string.char(code) end
  local ok, s = pcall(utf8.char, code)
  return ok and s or nil
end

function UI.draw_input_modal(modal, pressed, ch, wheel)
  if not modal then return nil, nil end
  local W, H = gfx.w, gfx.h
  local full = modal.fullscreen == true
  local sugg = (type(modal.suggestions) == "table" and #modal.suggestions > 0) and modal.suggestions or nil
  local row_h = 26
  local vis_rows = sugg and math.min(#sugg, 6) or 0
  local list_extra = sugg and (24 + vis_rows * row_h + 12) or 0
  local mw = full and W or math.max(380, math.min(W - 44, 540))
  local mh = full and H or math.max(190, math.min(H - 44, 214 + list_extra))
  local mx = full and 0 or math.floor((W - mw) * 0.5)
  local my = full and 0 or math.floor((H - mh) * 0.5)

  modal.value = tostring(modal.value or "")
  if modal.cursor == nil then modal.cursor = #modal.value end
  modal.cursor = math.max(0, math.min(#modal.value, modal.cursor))

  -- Gestione tastiera (caratteri stampabili, Backspace, Delete, frecce, Home/End, Cmd/Ctrl+V)
  if ch and ch > 0 then
    if ch == 27 then
      return "cancel", nil
    elseif ch == 13 then
      return "ok", modal.value
    elseif ch == 8 then -- Backspace
      if modal.cursor > 0 then
        local pos = modal.cursor
        -- Elimina un carattere UTF-8 intero
        local prev = pos - 1
        while prev > 0 and (modal.value:byte(prev + 1) & 0xC0) == 0x80 do prev = prev - 1 end
        modal.value = modal.value:sub(1, prev) .. modal.value:sub(pos + 1)
        modal.cursor = prev
      end
    elseif ch == 6579564 then -- Delete
      if modal.cursor < #modal.value then
        local pos = modal.cursor + 1
        local nxt = pos + 1
        while nxt <= #modal.value and (modal.value:byte(nxt) & 0xC0) == 0x80 do nxt = nxt + 1 end
        modal.value = modal.value:sub(1, pos - 1) .. modal.value:sub(nxt)
      end
    elseif ch == 1818584692 then -- Left
      if modal.cursor > 0 then
        local prev = modal.cursor - 1
        while prev > 0 and (modal.value:byte(prev + 1) & 0xC0) == 0x80 do prev = prev - 1 end
        modal.cursor = prev
      end
    elseif ch == 1919379572 then -- Right
      if modal.cursor < #modal.value then
        local nxt = modal.cursor + 1
        while nxt < #modal.value and (modal.value:byte(nxt + 1) & 0xC0) == 0x80 do nxt = nxt + 1 end
        modal.cursor = nxt
      end
    elseif ch == 1752132965 then -- Home
      modal.cursor = 0
    elseif ch == 6647396 then -- End
      modal.cursor = #modal.value
    elseif ch == 22 then -- Ctrl/Cmd+V (paste)
      if reaper and reaper.CF_GetClipboard then
        local clip = tostring(reaper.CF_GetClipboard("") or ""):gsub("[\r\n]+", " ")
        if clip ~= "" then
          modal.value = modal.value:sub(1, modal.cursor) .. clip .. modal.value:sub(modal.cursor + 1)
          modal.cursor = modal.cursor + #clip
        end
      end
    elseif ch == 1 then -- Ctrl/Cmd+A -> cursore in fondo / seleziona per pulizia rapida con Backspace
      modal.cursor = #modal.value
    elseif ch >= 32 then
      -- Caratteri ASCII e accentati UTF-8; i tasti speciali (freccia su, F1-F12, Ins) non scrivono nulla
      local ins = UI.char_from_code(ch)
      if ins then
        modal.value = modal.value:sub(1, modal.cursor) .. ins .. modal.value:sub(modal.cursor + 1)
        modal.cursor = modal.cursor + #ins
      end
    end
  end

  if not full then
    gfx.set(0.03, 0.04, 0.06, 0.78)
    gfx.rect(0, 0, W, H, 1)
  end

  gfx.set(0.09, 0.11, 0.15, 1.0)
  gfx.rect(mx, my, mw, mh, 1)
  if not full then
    gfx.set(0.28, 0.42, 0.62, 0.95)
    gfx.rect(mx, my, mw, mh, 0)
  end
  gfx.set(0.22, 0.48, 0.78, 1.0)
  gfx.rect(mx, my, mw, 3, 1)

  local pad = 18
  local inner_w = mw - pad * 2
  local y = my + 16

  gfx.setfont(1, "Arial", 16, "b")
  gfx.set(0.95, 0.97, 1.0, 1.0)
  gfx.x, gfx.y = mx + pad, y
  gfx.drawstr(UI.fit_text(modal.title or "Inserisci valore", inner_w))
  y = y + 26

  if modal.label and modal.label ~= "" then
    gfx.setfont(1, "Arial", 13)
    gfx.set(0.74, 0.80, 0.88, 1.0)
    gfx.x, gfx.y = mx + pad, y
    gfx.drawstr(UI.fit_text(modal.label, inner_w))
    y = y + 22
  end

  -- Casella di input con bordo blu attivo e cursore lampeggiante
  local bx, by_in, bw, bh = mx + pad, y, inner_w, 36
  gfx.set(0.05, 0.06, 0.09, 1.0)
  gfx.rect(bx, by_in, bw, bh, 1)
  gfx.set(0.34, 0.62, 0.92, 1.0)
  gfx.rect(bx, by_in, bw, bh, 0)

  gfx.setfont(1, "Arial", 15)
  local txt_x = bx + 10
  local txt_y = by_in + 9
  local disp = modal.value
  if disp == "" and modal.placeholder and modal.placeholder ~= "" then
    gfx.set(0.45, 0.50, 0.60, 1.0)
    gfx.x, gfx.y = txt_x, txt_y
    gfx.drawstr(UI.fit_text(modal.placeholder, bw - 20))
  else
    gfx.set(0.96, 0.98, 1.0, 1.0)
    gfx.x, gfx.y = txt_x, txt_y
    gfx.drawstr(UI.fit_text(disp, bw - 20))
  end

  -- Caret lampeggiante
  local now = reaper and reaper.time_precise and reaper.time_precise() or os.clock()
  if math.floor(now * 2) % 2 == 0 then
    local pre = modal.value:sub(1, modal.cursor)
    local pre_w = gfx.measurestr(pre)
    local cx = txt_x + math.min(bw - 22, pre_w)
    gfx.set(0.42, 0.78, 1.0, 0.95)
    gfx.rect(cx, by_in + 7, 2, bh - 14, 1)
  end

  -- Pulsantino "Pulisci" a destra dentro il campo se c'e' testo
  if modal.value ~= "" then
    local clr_x, clr_y, clr_w, clr_h = bx + bw - 26, by_in + 6, 20, 24
    local hov_c = gfx.mouse_x >= clr_x and gfx.mouse_x <= clr_x + clr_w and gfx.mouse_y >= clr_y and gfx.mouse_y <= clr_y + clr_h
    gfx.setfont(1, "Arial", 13, "b")
    gfx.set(hov_c and 0.96 or 0.58, hov_c and 0.50 or 0.64, hov_c and 0.50 or 0.74, 1.0)
    gfx.x, gfx.y = clr_x + 5, clr_y + 4
    gfx.drawstr("×")
    if hov_c and pressed then
      modal.value = ""
      modal.cursor = 0
    end
  end

  -- Elenco opzionale di voci esistenti cliccabili (es. preset gia' salvati: click per sovrascrivere o creare variante)
  local is_overwrite = false
  local val_trim_lo = tostring(modal.value or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
  if sugg then
    for _, s_name in ipairs(sugg) do
      if tostring(s_name):lower() == val_trim_lo and val_trim_lo ~= "" then
        is_overwrite = true
        break
      end
    end

    local ly = by_in + bh + 12
    gfx.setfont(1, "Arial", 11, "b")
    gfx.set(0.62, 0.70, 0.82, 1.0)
    gfx.x, gfx.y = mx + pad, ly
    gfx.drawstr(UI.fit_text(modal.suggestions_label or "Esistenti (clicca per riempire):", inner_w))
    ly = ly + 18

    local btn_top = my + mh - pad - 34
    local list_h = math.max(row_h, math.min(vis_rows * row_h, btn_top - ly - 10))
    local max_vis = math.max(1, math.floor(list_h / row_h))
    local max_scroll = math.max(0, #sugg - max_vis)
    modal.scroll = math.max(0, math.min(max_scroll, modal.scroll or 0))

    local in_list = gfx.mouse_x >= bx and gfx.mouse_x <= bx + bw and gfx.mouse_y >= ly and gfx.mouse_y <= ly + list_h
    if in_list and wheel and wheel ~= 0 and max_scroll > 0 then
      modal.scroll = math.max(0, math.min(max_scroll, modal.scroll + (wheel > 0 and -1 or 1)))
    end

    gfx.set(0.055, 0.068, 0.095, 1.0)
    gfx.rect(bx, ly, bw, list_h, 1)
    gfx.set(0.22, 0.28, 0.38, 1.0)
    gfx.rect(bx, ly, bw, list_h, 0)

    local sb_w = max_scroll > 0 and 8 or 0
    for i = 1, max_vis do
      local idx = modal.scroll + i
      local item = sugg[idx]
      if not item then break end
      local ry = ly + (i - 1) * row_h
      local rh = row_h
      local is_match = (val_trim_lo ~= "" and tostring(item):lower() == val_trim_lo)
      local hov_r = gfx.mouse_x >= bx + 1 and gfx.mouse_x <= bx + bw - sb_w - 2 and gfx.mouse_y >= ry and gfx.mouse_y < ry + rh
      if is_match then
        gfx.set(0.26, 0.20, 0.09, 1.0)
        gfx.rect(bx + 1, ry + 1, bw - sb_w - 2, rh - 1, 1)
      elseif hov_r then
        gfx.set(0.14, 0.20, 0.30, 1.0)
        gfx.rect(bx + 1, ry + 1, bw - sb_w - 2, rh - 1, 1)
      elseif (i % 2) == 0 then
        gfx.set(0.072, 0.088, 0.120, 1.0)
        gfx.rect(bx + 1, ry + 1, bw - sb_w - 2, rh - 1, 1)
      end

      gfx.setfont(1, "Arial", 13, is_match and "b" or 0)
      gfx.set(is_match and 0.98 or 0.88, is_match and 0.82 or 0.92, is_match and 0.42 or 0.97, 1.0)
      local tag_w = is_match and 92 or 0
      gfx.x, gfx.y = bx + 10, ry + 5
      gfx.drawstr(UI.fit_text(tostring(item), bw - sb_w - 20 - tag_w))

      if is_match then
        gfx.setfont(1, "Arial", 11, "b")
        gfx.set(0.96, 0.72, 0.26, 1.0)
        local tlbl = "sovrascrive"
        local ttw = gfx.measurestr(tlbl)
        gfx.x, gfx.y = bx + bw - sb_w - 10 - ttw, ry + 6
        gfx.drawstr(tlbl)
      end

      if hov_r and pressed then
        modal.value = tostring(item)
        modal.cursor = #modal.value
      end
    end

    if max_scroll > 0 then
      local tr_x = bx + bw - 6
      gfx.set(0.14, 0.18, 0.25, 1.0)
      gfx.rect(tr_x, ly + 2, 4, list_h - 4, 1)
      local th_h = math.max(16, math.floor((max_vis / #sugg) * (list_h - 4)))
      local th_y = ly + 2 + math.floor((modal.scroll / max_scroll) * (list_h - 4 - th_h))
      gfx.set(0.42, 0.56, 0.76, 0.9)
      gfx.rect(tr_x, th_y, 4, th_h, 1)
    end
  end

  -- Barra pulsanti in basso
  local btn_y = my + mh - pad - 34
  local ok_lbl = (is_overwrite and modal.overwrite_label) and modal.overwrite_label or (modal.ok_label or "Conferma")
  local ca_lbl = modal.cancel_label or "Annulla"
  gfx.setfont(1, "Arial", 13, "b")
  local ok_w = math.max(108, math.floor(gfx.measurestr(ok_lbl)) + 30)
  local ca_w = math.max(96,  math.floor(gfx.measurestr(ca_lbl)) + 28)
  local ok_x = mx + mw - pad - ok_w
  local ca_x = ok_x - 10 - ca_w

  local hov_ok = gfx.mouse_x >= ok_x and gfx.mouse_x <= ok_x + ok_w and gfx.mouse_y >= btn_y and gfx.mouse_y <= btn_y + 34
  if is_overwrite and modal.overwrite_label then
    gfx.set(hov_ok and 0.64 or 0.52, hov_ok and 0.44 or 0.35, hov_ok and 0.12 or 0.08, 1.0)
    gfx.rect(ok_x, btn_y, ok_w, 34, 1)
    gfx.set(0.95, 0.72, 0.28, 1.0)
    gfx.rect(ok_x, btn_y, ok_w, 34, 0)
  else
    gfx.set(hov_ok and 0.16 or 0.12, hov_ok and 0.56 or 0.46, hov_ok and 0.32 or 0.26, 1.0)
    gfx.rect(ok_x, btn_y, ok_w, 34, 1)
    gfx.set(0.34, 0.80, 0.50, 1.0)
    gfx.rect(ok_x, btn_y, ok_w, 34, 0)
  end
  gfx.set(0.96, 0.98, 1.0, 1.0)
  local tw, th = gfx.measurestr(ok_lbl)
  gfx.x, gfx.y = ok_x + math.floor((ok_w - tw) * 0.5), btn_y + math.floor((34 - th) * 0.5)
  gfx.drawstr(ok_lbl)

  local hov_ca = gfx.mouse_x >= ca_x and gfx.mouse_x <= ca_x + ca_w and gfx.mouse_y >= btn_y and gfx.mouse_y <= btn_y + 34
  gfx.set(hov_ca and 0.22 or 0.16, hov_ca and 0.26 or 0.20, hov_ca and 0.34 or 0.27, 1.0)
  gfx.rect(ca_x, btn_y, ca_w, 34, 1)
  gfx.set(0.34, 0.40, 0.50, 1.0)
  gfx.rect(ca_x, btn_y, ca_w, 34, 0)
  gfx.set(0.92, 0.95, 1.0, 1.0)
  tw, th = gfx.measurestr(ca_lbl)
  gfx.x, gfx.y = ca_x + math.floor((ca_w - tw) * 0.5), btn_y + math.floor((34 - th) * 0.5)
  gfx.drawstr(ca_lbl)

  gfx.setfont(1, "Arial", 11)
  gfx.set(0.54, 0.61, 0.72, 1.0)
  gfx.x, gfx.y = mx + pad, btn_y + 10
  gfx.drawstr("Invio conferma · Esc annulla")

  if pressed and hov_ok then return "ok", modal.value end
  if pressed and hov_ca then return "cancel", nil end
  return nil, nil
end

-- Versione autonoma della modale input ZP (apre una piccola finestra dedicata e richiama on_submit(val)).
function UI.show_input_dialog(spec, on_submit)
  if not spec then return end
  if not gfx or not gfx.init then
    if reaper and reaper.GetUserInputs then
      local ok, val = reaper.GetUserInputs(spec.title or "ZP Studio Suite", 1, (spec.label or "Valore:") .. ",extrawidth=260", tostring(spec.value or ""))
      if ok and on_submit then on_submit(val) end
    end
    return
  end
  spec.fullscreen = true
  gfx.init(spec.title or "ZP Studio Suite", spec.width or 500, spec.height or 196)
  local last_down = false
  local function inp_loop()
    local ch = gfx.getchar()
    if ch < 0 then gfx.quit(); return end
    local down = (gfx.mouse_cap & 1) == 1
    local pressed = down and not last_down
    last_down = down
    local act, val = UI.draw_input_modal(spec, pressed, ch)
    if act then
      gfx.quit()
      if act == "ok" and on_submit then on_submit(val) end
      return
    end
    gfx.update()
    reaper.defer(inp_loop)
  end
  inp_loop()
end

-- Benvenuto: ReaPack non puo' eseguire niente dopo l'installazione, quindi la prima volta che
-- uno strumento ZP carica questa libreria si apre "33 Benvenuto" (controllo installazione).
-- Una volta sola: la spunta resta in ExtState ZP_STUDIO_SUITE/benvenuto_visto.
do
  if reaper and reaper.GetExtState and reaper.GetExtState("ZP_STUDIO_SUITE", "benvenuto_visto") == "" then
    reaper.SetExtState("ZP_STUDIO_SUITE", "benvenuto_visto", "1", true)
    local path = script_dir_from_debug() .. "/33_Benvenuto_Controllo_Installazione.lua"
    local f = io.open(path, "r")
    if f and reaper.AddRemoveReaScript then
      f:close()
      local id = reaper.AddRemoveReaScript(true, 0, path, true)
      if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
    end
  end
end

return UI
