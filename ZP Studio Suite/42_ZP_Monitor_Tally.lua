-- @description ZP Monitor Tally (Spia persistente stile Big Clock per Monitor FX)
-- @version 1.1.0
-- @author ZP Suite by Paolo Balestri
-- @license GPL-3.0-or-later
-- @about
--   IT. Finestrella persistente compatta (sempre in primo piano) che legge via Shared Bus lo stato di
--   ZP Audition Noise Monitor nel Monitor FX: resta discreta in verde quando sei in FLAT · STEREO e si illumina
--   in ambra/rosso ad alto contrasto appena e' attivo un ascolto simulato (Auto / Furgone, Soffitto / Ufficio,
--   Cuffiette Open, Mono, Side, Controfase ØR o Rumore Ambiente). Include il tasto A/B per confrontare istantaneamente FLAT <-> profilo attivo.
--   EN. Compact always-on-top tally window for ZP Audition Noise Monitor with instant FLAT <-> simulated A/B toggle.
-- @changelog
--   1.1.0: Aggiunto tasto A/B istantaneo tra FLAT e l'ultimo profilo simulato attivo (gmem[3695..3700]),
--     troncatura pulita fit_text anti-sovrapposizione e layout compatto 344x74.
--   1.0.0: Prima release nella ZP Studio Suite 2.7.0 — spia persistente con 1-clic FLAT e Always-On-Top.

local r = reaper
if not r then return end

local TITLE = "ZP Monitor Tally"
local EXT_SEC = "ZP_MONITOR_TALLY"
local BASE_W, BASE_H = 344, 74

if r.gmem_attach then r.gmem_attach("ZPVoiceoverSharedBus") end
if r.set_action_options then
  r.set_action_options(1 | 4)
  r.atexit(function()
    if r.gmem_write then r.gmem_write(3696, 0) end
    r.set_action_options(8)
  end)
end

local saved_x = tonumber(r.GetExtState(EXT_SEC, "x")) or 1180
local saved_y = tonumber(r.GetExtState(EXT_SEC, "y")) or 106
local saved_dock = tonumber(r.GetExtState(EXT_SEC, "dock")) or 0
local pinned = (r.GetExtState(EXT_SEC, "pinned") ~= "0")

gfx.ext_retina = 1
gfx.init(TITLE, BASE_W, BASE_H, saved_dock, saved_x, saved_y)

local function apply_topmost()
  if not r.JS_Window_Find then return end
  local hwnd = r.JS_Window_Find(TITLE, true)
  if hwnd and r.JS_Window_SetZOrder then
    r.JS_Window_SetZOrder(hwnd, pinned and "TOPMOST" or "NOTOPMOST")
  end
end

local topmost_done = false
local last_cap = 0
local last_save_t = 0

-- Memoria ultimo profilo simulato attivo per il tasto A/B istantaneo
local mem_valid = false
local mem_spk, mem_mon, mem_noise_on, mem_noise_prof = 0, 0, 0, 0

-- Stesso ordine di slider6 (spk_profile) di ZP Audition Noise Monitor:
-- 0 Studio Flat, 1 Auto / Furgone, 2 Soffitto / Ufficio, 3 Cuffiette Open.
local SPK_NAMES = { [0] = "FLAT", [1] = "AUTO/FURG", [2] = "SOFFITTO", [3] = "CUFFIETTE" }
local MON_NAMES = { [0] = "STEREO", [1] = "MONO", [2] = "SIDE", [3] = "ØR", [4] = "SOLO L", [5] = "SOLO R", [6] = "SWAP" }
local NOISE_NAMES = { [0] = "CITTA'", [1] = "AUTOSTR.", [2] = "ROSA", [3] = "TRENO" }

local function build_profile_label(spk, mon, noise_on, noise_prof)
  local parts = {}
  if spk > 0 then parts[#parts + 1] = SPK_NAMES[spk] end
  if mon > 0 then parts[#parts + 1] = MON_NAMES[mon] end
  if noise_on == 1 then parts[#parts + 1] = "NOISE " .. NOISE_NAMES[noise_prof] end
  return table.concat(parts, " · ")
end

local function fit_px(str, max_px)
  if gfx.measurestr(str) <= max_px then return str end
  local ell = "..."
  local ew = gfx.measurestr(ell)
  local out = ""
  for i = 1, #str do
    local cand = str:sub(1, i)
    if gfx.measurestr(cand) + ew > max_px then break end
    out = cand
  end
  return (out:gsub("%s+$", "")) .. ell
end

local function save_pos_if_needed(now)
  if now - last_save_t < 1.5 then return end
  last_save_t = now
  local dock, x, y = gfx.dock(-1, 0, 0, 0, 0)
  if x and y then
    r.SetExtState(EXT_SEC, "x", tostring(math.floor(x + 0.5)), true)
    r.SetExtState(EXT_SEC, "y", tostring(math.floor(y + 0.5)), true)
    r.SetExtState(EXT_SEC, "dock", tostring(dock or 0), true)
  end
end

local function loop()
  local ch = gfx.getchar()
  if ch < 0 or ch == 27 then
    local dock, x, y = gfx.dock(-1, 0, 0, 0, 0)
    if x and y then
      r.SetExtState(EXT_SEC, "x", tostring(math.floor(x + 0.5)), true)
      r.SetExtState(EXT_SEC, "y", tostring(math.floor(y + 0.5)), true)
      r.SetExtState(EXT_SEC, "dock", tostring(dock or 0), true)
    end
    gfx.quit()
    return
  end

  if not topmost_done then
    apply_topmost()
    topmost_done = true
  end

  local now = r.time_precise()
  if r.gmem_write then r.gmem_write(3696, now) end
  save_pos_if_needed(now)

  local w, h = gfx.w, gfx.h
  local sc = math.max(0.65, math.min(4.0, math.min(w / BASE_W, h / BASE_H)))
  local function P(v) return math.floor(v * sc + 0.5) end
  local mx, my = gfx.mouse_x / sc, gfx.mouse_y / sc
  local down = (gfx.mouse_cap & 1) == 1
  local click = down and ((last_cap & 1) == 0)
  local rclick = ((gfx.mouse_cap & 2) == 2) and ((last_cap & 2) == 0)
  last_cap = gfx.mouse_cap

  if rclick then
    pinned = not pinned
    r.SetExtState(EXT_SEC, "pinned", pinned and "1" or "0", true)
    apply_topmost()
  end

  -- Lettura stato live da ZP Audition Noise Monitor via gmem[3678..3689]
  local alive = false
  local noise_on, noise_prof, spk, mon, corr = 0, 0, 0, 0, 1.0
  if r.gmem_read then
    local magic = math.floor(r.gmem_read(3678) + 0.5)
    local hb = r.gmem_read(3679)
    if magic == 905368 and (now - hb) <= 3.5 then
      alive = true
      noise_on = r.gmem_read(3680) >= 0.5 and 1 or 0
      noise_prof = math.max(0, math.min(3, math.floor(r.gmem_read(3681) + 0.5)))
      spk = math.max(0, math.min(3, math.floor(r.gmem_read(3686) + 0.5)))
      if math.floor(r.gmem_read(3688) + 0.5) == 905369 then
        mon = math.max(0, math.min(6, math.floor(r.gmem_read(3687) + 0.5)))
        corr = r.gmem_read(3689)
      end
    end
  end

  local is_alert = alive and (spk > 0 or mon > 0 or noise_on == 1)
  local is_crit = alive and (mon == 3 or spk > 0)

  -- Aggiorna memoria A/B ogni volta che c'e' un profilo simulato attivo
  if is_alert then
    mem_valid = true
    mem_spk, mem_mon, mem_noise_on, mem_noise_prof = spk, mon, noise_on, noise_prof
  end

  -- Sfondo
  if not alive then
    gfx.set(0.08, 0.085, 0.10, 1); gfx.rect(0, 0, w, h, 1)
    gfx.set(0.24, 0.26, 0.32, 1);  gfx.rect(0, 0, w, P(2), 1)
  elseif is_alert then
    local pulse = 0.5 + 0.5 * math.sin(now * 4.5)
    if is_crit then
      gfx.set(0.30 + 0.08 * pulse, 0.085, 0.075, 1)
    else
      gfx.set(0.26 + 0.07 * pulse, 0.16, 0.05, 1)
    end
    gfx.rect(0, 0, w, h, 1)
    if is_crit then gfx.set(0.98, 0.30, 0.24, 0.95) else gfx.set(0.98, 0.68, 0.18, 0.95) end
    gfx.rect(0, 0, w, P(3), 1)
    gfx.rect(0, h - P(2), w, P(2), 1)
    gfx.rect(0, 0, P(2), h, 1)
    gfx.rect(w - P(2), 0, P(2), h, 1)
  else
    gfx.set(0.075, 0.09, 0.105, 1); gfx.rect(0, 0, w, h, 1)
    gfx.set(0.22, 0.80, 0.52, 0.85); gfx.rect(0, 0, w, P(2), 1)
  end

  local function draw_pill_btn(bx, by, bw, bh, lbl, bg_r, bg_g, bg_b, fg_r, fg_g, fg_b)
    local hov = mx >= bx and mx <= bx + bw and my >= by and my <= by + bh
    local br = hov and math.min(1, bg_r + 0.10) or bg_r
    local bg = hov and math.min(1, bg_g + 0.10) or bg_g
    local bb = hov and math.min(1, bg_b + 0.10) or bg_b
    gfx.set(br, bg, bb, 1); gfx.rect(P(bx), P(by), P(bw), P(bh), 1)
    gfx.set(1, 1, 1, hov and 0.45 or 0.22)
    gfx.rect(P(bx), P(by), P(bw), P(1), 1)
    gfx.rect(P(bx), P(by + bh - 1), P(bw), P(1), 1)
    gfx.rect(P(bx), P(by), P(1), P(bh), 1)
    gfx.rect(P(bx + bw - 1), P(by), P(1), P(bh), 1)
    gfx.setfont(1, "Arial", math.max(9, P(12)), string.byte("b"))
    gfx.set(fg_r, fg_g, fg_b, 1)
    local tw, th = gfx.measurestr(lbl)
    gfx.x = P(bx) + math.floor((P(bw) - tw) * 0.5)
    gfx.y = P(by) + math.floor((P(bh) - th) * 0.5)
    gfx.drawstr(lbl)
    return click and hov
  end

  if not alive then
    gfx.setfont(1, "Arial", math.max(9, P(12)), string.byte("b"))
    gfx.set(0.56, 0.60, 0.68, 1)
    gfx.x, gfx.y = P(14), P(16); gfx.drawstr("MONITOR FX: NON RILEVATO")
    gfx.setfont(1, "Arial", math.max(8, P(10)))
    gfx.set(0.42, 0.46, 0.54, 1)
    gfx.x, gfx.y = P(14), P(39); gfx.drawstr("Inserisci ZP Audition Noise Monitor in Monitor FX")
  elseif not is_alert then
    -- LED verde + stato FLAT
    gfx.set(0.22, 0.88, 0.54, 0.25); gfx.circle(P(18), P(37), P(8), 1, 1)
    gfx.set(0.26, 0.94, 0.58, 1);    gfx.circle(P(18), P(37), P(4.5), 1, 1)

    local text_max = P(mem_valid and (BASE_W - 116) or (BASE_W - 44))
    gfx.setfont(1, "Arial", math.max(10, P(14)), string.byte("b"))
    gfx.set(0.86, 0.96, 0.90, 1)
    gfx.x, gfx.y = P(34), P(14); gfx.drawstr(fit_px("MONITOR: FLAT", text_max))

    gfx.setfont(1, "Arial", math.max(8, P(10.5)))
    gfx.set(0.56, 0.72, 0.66, 1)
    local sub = mem_valid
      and ("B: " .. build_profile_label(mem_spk, mem_mon, mem_noise_on, mem_noise_prof))
      or string.format("STEREO · CORR %+.2f%s", corr, pinned and " · PIN" or "")
    gfx.x, gfx.y = P(34), P(40); gfx.drawstr(fit_px(sub, text_max))

    -- Tasto A/B per rientrare subito nel profilo simulato salvato
    if mem_valid then
      if draw_pill_btn(BASE_W - 72, 16, 60, 42, "A / B", 0.20, 0.52, 0.72, 0.96, 0.98, 1.0) then
        if r.gmem_write then
          r.gmem_write(3697, mem_spk)
          r.gmem_write(3698, mem_mon)
          r.gmem_write(3699, mem_noise_on)
          r.gmem_write(3700, mem_noise_prof)
          r.gmem_write(3695, 905371)
        end
      end
    end
  else
    -- Stato di allarme: spazio testo rigorosamente limitato a sinistra del tasto A/B (mai sovrapposizioni!)
    local text_max = P(BASE_W - 92)
    local detail = build_profile_label(spk, mon, noise_on, noise_prof)

    gfx.setfont(1, "Arial", math.max(8.5, P(10.5)), string.byte("b"))
    gfx.set(1.0, 0.86, 0.68, 0.95)
    gfx.x, gfx.y = P(12), P(12); gfx.drawstr(fit_px("ASCOLTO SIMULATO ATTIVO", text_max))

    gfx.setfont(1, "Arial", math.max(10, P(14)), string.byte("b"))
    gfx.set(1.0, 0.98, 0.96, 1)
    gfx.x, gfx.y = P(12), P(34); gfx.drawstr(fit_px(detail, text_max))

    -- Tasto A/B (porta subito in FLAT tenendo in memoria il profilo per tornare indietro!)
    if draw_pill_btn(BASE_W - 72, 16, 60, 42, "A / B", 0.90, 0.92, 0.95, 0.12, 0.08, 0.08) then
      if r.gmem_write then r.gmem_write(3695, 905370) end
    end
  end

  gfx.update()
  r.defer(loop)
end

loop()
