-- @description ZP Spazia Item
-- @noindex
-- ZP Suite by Paolo Balestri · 47 · 1.0.0
-- @author ZP Suite by Paolo Balestri
-- @about
--   IT — Imposta la distanza in secondi (standard 10 s) tra gli item selezionati,
--   considerando come un unico blocco ogni gruppo di item raggruppati (anche su piu' tracce
--   o selezionati parzialmente). Modalita' In sequenza o Per traccia. Un solo Undo, senza SWS.
--   EN — Sets the gap in seconds (default 10 s) between selected items while keeping every
--   grouped cluster together as a single unit (including multi-track and partially selected
--   groups). Sequence or Per-track mode. Single Undo, no SWS required.

local M = {}

function M.parse_gap(s)
  local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub(",", ".")
  if t == "" then return nil end
  local v = tonumber(t)
  if not v or v ~= v or v == math.huge or v == -math.huge or v < 0 then return nil end
  return v
end

function M.format_gap(v)
  if not v then return "10" end
  local r = math.floor(v + 0.5)
  if math.abs(v - r) < 1e-6 then return string.format("%d", r) end
  local s = string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", "")
  return s
end

local function sort_units(units)
  table.sort(units, function(a, b)
    if math.abs(a.start - b.start) > 1e-9 then return a.start < b.start end
    if math.abs(a.finish - b.finish) > 1e-9 then return a.finish < b.finish end
    if a.min_track_num ~= b.min_track_num then return a.min_track_num < b.min_track_num end
    return a.orig_idx < b.orig_idx
  end)
end

-- selected_items / all_items: list of { id, ref, pos, len, group_id, track_id, track_num, locked }
function M.build_units(selected_items, all_items)
  all_items = all_items or selected_items or {}
  selected_items = selected_items or {}

  local sel_groups = {}
  local sel_seen = {}
  local idx = 0
  for _, it in ipairs(selected_items) do
    local gid = math.floor(tonumber(it.group_id) or 0)
    if gid > 0 then
      sel_groups[gid] = true
    else
      local key = it.id or it
      if not sel_seen[key] then sel_seen[key] = true end
    end
  end

  local group_units = {}
  local units = {}
  local added = {}

  for _, it in ipairs(all_items) do
    local gid = math.floor(tonumber(it.group_id) or 0)
    local key = it.id or it
    if gid > 0 and sel_groups[gid] and not added[key] then
      added[key] = true
      idx = idx + 1
      local u = group_units[gid]
      local p = tonumber(it.pos) or 0
      local e = p + math.max(0, tonumber(it.len) or 0)
      local tnum = tonumber(it.track_num) or 0
      if not u then
        u = {
          group_id = gid,
          start = p,
          finish = e,
          members = { it },
          track_id = it.track_id,
          multi_track = false,
          min_track_num = tnum,
          locked = it.locked and true or false,
          orig_idx = idx,
        }
        group_units[gid] = u
        units[#units + 1] = u
      else
        u.members[#u.members + 1] = it
        if p < u.start then u.start = p end
        if e > u.finish then u.finish = e end
        if it.track_id ~= u.track_id then u.multi_track = true end
        if tnum < u.min_track_num then u.min_track_num = tnum end
        if it.locked then u.locked = true end
      end
    end
  end

  for _, it in ipairs(selected_items) do
    local gid = math.floor(tonumber(it.group_id) or 0)
    local key = it.id or it
    if gid <= 0 and not added[key] then
      added[key] = true
      idx = idx + 1
      local p = tonumber(it.pos) or 0
      local e = p + math.max(0, tonumber(it.len) or 0)
      units[#units + 1] = {
        group_id = 0,
        start = p,
        finish = e,
        members = { it },
        track_id = it.track_id,
        multi_track = false,
        min_track_num = tonumber(it.track_num) or 0,
        locked = it.locked and true or false,
        orig_idx = idx,
      }
    end
  end

  sort_units(units)
  return units
end

local function append_sequence_moves(list, gap_sec, moves)
  local cursor = list[1].finish + gap_sec
  for i = 2, #list do
    local u = list[i]
    local dx = cursor - u.start
    if math.abs(dx) > 1e-9 then
      for _, m in ipairs(u.members) do
        local old_pos = tonumber(m.pos) or 0
        moves[#moves + 1] = { id = m.id or m, ref = m.ref, old_pos = old_pos, new_pos = old_pos + dx }
      end
    end
    cursor = cursor + (u.finish - u.start) + gap_sec
  end
end

function M.compute_moves(units, gap_sec, mode)
  mode = mode or "sequence"
  if type(gap_sec) ~= "number" or gap_sec ~= gap_sec or gap_sec == math.huge or gap_sec < 0 then
    return nil, "invalid_gap"
  end

  local groups_count, items_count = 0, 0
  for _, u in ipairs(units) do
    if u.locked then return nil, "locked" end
    if u.group_id > 0 then groups_count = groups_count + 1 end
    items_count = items_count + #u.members
  end

  local moves = {}
  if mode == "per_track" then
    for _, u in ipairs(units) do
      if u.multi_track then return nil, "multi_track_group" end
    end
    local by_track = {}
    local track_order = {}
    for _, u in ipairs(units) do
      local tk = u.track_id
      if not by_track[tk] then
        by_track[tk] = {}
        track_order[#track_order + 1] = tk
      end
      by_track[tk][#by_track[tk] + 1] = u
    end
    local spaced_tracks = 0
    for _, tk in ipairs(track_order) do
      local list = by_track[tk]
      if #list >= 2 then
        sort_units(list)
        append_sequence_moves(list, gap_sec, moves)
        spaced_tracks = spaced_tracks + 1
      end
    end
    if spaced_tracks == 0 then return nil, "too_few" end
  else
    if #units < 2 then return nil, "too_few" end
    append_sequence_moves(units, gap_sec, moves)
  end

  return moves, {
    units_count = #units,
    groups_count = groups_count,
    items_count = items_count,
    moved_items = #moves,
  }
end

if _G.ZP_SPAZIA_LIB_ONLY then return M end

-- ============================================================================
-- INTERFACCIA REAPER (ZP_UI + ZP_GfxScale)
-- ============================================================================
local sep = package.config:sub(1, 1)
local here = (debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\][^/\\]+$") or ".")
local BASE_W, BASE_H = 420, 276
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
_G.gfx = gfx
local UI = dofile(here .. sep .. "ZP_UI.lua")
local T = UI.T
local SECTION = "ZP_SPAZIA_ITEM"
local TEAL = { 0.16, 0.78, 0.64, 1 }

local PRESETS = { 0, 2, 5, 10, 15, 30 }

local function exists(p)
  local f = io.open(p, "rb")
  if f then f:close() return true end
  return false
end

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
local HEAD_ICON = load_icon(1, "ZP_tbB_47_Spazia_Item.png")

-- ---- Clipboard UTF-8 (CF_GetClipboard se presente, fallback macOS pbpaste/pbcopy) ----
local function get_clipboard()
  if reaper.CF_GetClipboard then
    local ok, s = pcall(reaper.CF_GetClipboard)
    if ok and type(s) == "string" then return s end
  end
  if package.config:sub(1, 1) == "/" then
    local p = io.popen("pbpaste 2>/dev/null", "r")
    if p then
      local s = p:read("*a") or ""
      p:close()
      return s
    end
  end
  return ""
end

local function set_clipboard(s)
  s = tostring(s or "")
  if reaper.CF_SetClipboard then
    pcall(reaper.CF_SetClipboard, s)
    return
  end
  if package.config:sub(1, 1) == "/" then
    local p = io.popen("pbcopy 2>/dev/null", "w")
    if p then
      p:write(s)
      p:close()
    end
  end
end

-- ---- Lettura item dal progetto corrente ----
local function read_project_items()
  local proj = 0
  local all, sel = {}, {}
  local n_all = reaper.CountMediaItems(proj)
  for i = 0, n_all - 1 do
    local it = reaper.GetMediaItem(proj, i)
    local tr = reaper.GetMediaItem_Track(it)
    local tr_num = tr and math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) or 0
    local entry = {
      id = it,
      ref = it,
      pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION"),
      len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH"),
      group_id = math.floor(reaper.GetMediaItemInfo_Value(it, "I_GROUPID")),
      track_id = tr or 0,
      track_num = tr_num,
      locked = (math.floor(reaper.GetMediaItemInfo_Value(it, "C_LOCK")) & 1) ~= 0,
    }
    all[#all + 1] = entry
    if reaper.IsMediaItemSelected(it) then
      sel[#sel + 1] = entry
    end
  end
  return sel, all
end

local saved_gap = reaper.GetExtState(SECTION, "gap_sec")
if not M.parse_gap(saved_gap) then saved_gap = "10" end
local saved_mode = reaper.GetExtState(SECTION, "mode")
if saved_mode ~= "per_track" then saved_mode = "sequence" end

local S = {
  gap_text = saved_gap,
  mode = saved_mode,
  cursor = #saved_gap + 1,
  select_all = false,
  focused = true,
  last_click_t = 0,
  last_cap = 0,
  status = "",
  status_kind = "info",
  hover_text = nil,
}

local function set_status(msg, kind)
  S.status = msg or ""
  S.status_kind = kind or "info"
end

local function save_prefs()
  local g = M.parse_gap(S.gap_text)
  if g then
    reaper.SetExtState(SECTION, "gap_sec", M.format_gap(g), true)
  end
  reaper.SetExtState(SECTION, "mode", S.mode, true)
end

local function apply_spacing()
  local gap = M.parse_gap(S.gap_text)
  if not gap then
    set_status(T("Inserisci una distanza valida (numero ≥ 0)."), "error")
    return
  end
  local sel, all = read_project_items()
  local units = M.build_units(sel, all)
  local moves, info = M.compute_moves(units, gap, S.mode)
  if not moves then
    if info == "locked" then
      set_status(T("Un item o un gruppo selezionato è bloccato (Lock)."), "error")
    elseif info == "multi_track_group" then
      set_status(T("C'è un gruppo su più tracce: usa la modalità In sequenza."), "error")
    else
      set_status(T("Seleziona almeno due item o gruppi diversi."), "error")
    end
    return
  end
  save_prefs()
  if #moves == 0 then
    set_status(T("Gli item sono già distanziati correttamente."), "ok")
    return
  end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  for _, mv in ipairs(moves) do
    reaper.SetMediaItemInfo_Value(mv.ref, "D_POSITION", mv.new_pos)
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock(string.format("ZP Spazia Item (%s s)", M.format_gap(gap)), -1)
  set_status(string.format(T("Applicato: %d blocchi (%d gruppi uniti, %d item spostati)."),
    info.units_count, info.groups_count, info.moved_items), "ok")
end

-- ---- Input testo numerico (solo cifre, virgola o punto) ----
local function replace_input(str)
  S.gap_text = str
  S.cursor = math.min(S.cursor, #S.gap_text + 1)
  if S.cursor < 1 then S.cursor = 1 end
  S.select_all = false
end

local function insert_char(ch)
  if not ch:match("[0-9.,]") then return end
  if S.select_all then
    S.gap_text = ""
    S.cursor = 1
    S.select_all = false
  end
  if (ch == "." or ch == ",") and S.gap_text:find("[.,]") then return end
  local before = S.gap_text:sub(1, S.cursor - 1)
  local after = S.gap_text:sub(S.cursor)
  S.gap_text = before .. ch .. after
  S.cursor = S.cursor + 1
end

local function handle_key(c)
  if c == 27 then return "quit" end
  if c == 13 then apply_spacing(); return nil end
  if not S.focused then return nil end

  -- Cmd/Ctrl shortcuts (macOS Ctrl/Cmd + A/C/X/V arrived as 1/3/24/22 or gfx.mouse_cap bit)
  local mod = (gfx.mouse_cap & (4 | 32)) ~= 0
  if c == 1 or (mod and (c == 97 or c == 65)) then
    S.select_all = (#S.gap_text > 0)
    S.cursor = #S.gap_text + 1
    return nil
  elseif c == 3 or (mod and (c == 99 or c == 67)) then
    set_clipboard(S.gap_text)
    return nil
  elseif c == 24 or (mod and (c == 120 or c == 88)) then
    set_clipboard(S.gap_text)
    replace_input("")
    return nil
  elseif c == 22 or (mod and (c == 118 or c == 86)) then
    local clip = get_clipboard():gsub("^%s+", ""):gsub("%s+$", ""):gsub(",", ".")
    local num = clip:match("^[0-9]+%.?[0-9]*") or clip:match("^%.[0-9]+")
    if num then
      S.gap_text = num
      S.cursor = #num + 1
      S.select_all = false
    end
    return nil
  elseif c == 8 then -- Backspace
    if S.select_all then
      replace_input("")
    elseif S.cursor > 1 then
      S.gap_text = S.gap_text:sub(1, S.cursor - 2) .. S.gap_text:sub(S.cursor)
      S.cursor = S.cursor - 1
    end
    return nil
  elseif c == 6579564 then -- Delete
    if S.select_all then
      replace_input("")
    elseif S.cursor <= #S.gap_text then
      S.gap_text = S.gap_text:sub(1, S.cursor - 1) .. S.gap_text:sub(S.cursor + 1)
    end
    return nil
  elseif c == 1818584692 then -- Left arrow
    S.select_all = false
    S.cursor = math.max(1, S.cursor - 1)
    return nil
  elseif c == 1919379572 then -- Right arrow
    S.select_all = false
    S.cursor = math.min(#S.gap_text + 1, S.cursor + 1)
    return nil
  elseif c == 1752132965 then -- Home
    S.select_all = false
    S.cursor = 1
    return nil
  elseif c == 6647396 then -- End
    S.select_all = false
    S.cursor = #S.gap_text + 1
    return nil
  elseif c >= 32 and c <= 126 then
    insert_char(string.char(c))
  end
  return nil
end

local function text(s, x, y, size, col, bold)
  gfx.setfont(1, "Arial", size, bold and "b" or nil)
  UI.set_color(col or UI.colors.text)
  gfx.x, gfx.y = x, y
  gfx.drawstr(s)
end

local function draw()
  UI.fill_background()
  local clicked = gfx.mouse_cap & 1 == 1 and S.last_cap & 1 == 0
  S.last_cap = gfx.mouse_cap
  S.hover_text = nil
  local pad = 14
  local inner_w = gfx.w - 2 * pad

  UI.draw_header({ x = pad, y = 12, icon_id = HEAD_ICON, icon_src_size = 60, icon_size = 34,
    title = T("ZP Spazia Item"), title_size = 20 })
  UI.draw_help_button({ x = gfx.w - pad - 34, y = 14, w = 34, h = 28 }, clicked, "tool-43")

  -- Riepilogo selezione live (con espansione gruppi)
  local sel, all = read_project_items()
  local units = M.build_units(sel, all)
  local grp_count, tot_items = 0, 0
  for _, u in ipairs(units) do
    if u.group_id > 0 then grp_count = grp_count + 1 end
    tot_items = tot_items + #u.members
  end
  local sy, sh = 58, 34
  UI.set_color(UI.colors.panel)
  UI.fill_round(pad, sy, inner_w, sh, 6)
  UI.set_color(UI.colors.panel_border)
  gfx.roundrect(pad, sy, inner_w - 1, sh - 1, 6, true)
  local sum_txt
  if #units == 0 then
    sum_txt = T("Nessun item selezionato.")
  elseif #units == 1 then
    sum_txt = string.format(T("Selezione: %d item → 1 blocco (servono almeno 2)."), tot_items)
  else
    sum_txt = string.format(T("Selezione: %d item → %d blocchi (%d gruppi uniti)."), tot_items, #units, grp_count)
  end
  text(UI.fit_text(sum_txt, inner_w - 20), pad + 10, sy + 9, 13, #units >= 2 and TEAL or UI.colors.muted, #units >= 2)

  -- Campo numerico distanza (secondi)
  local ly = sy + sh + 12
  text(T("Distanza (secondi)"), pad, ly, 13, UI.colors.text, true)
  local iy, ih, iw = ly + 20, 30, 128
  local in_hov = UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, pad, iy, iw, ih)
  if clicked then
    if in_hov then
      local now = reaper.time_precise()
      S.focused = true
      if (now - S.last_click_t) < 0.45 then
        S.select_all = (#S.gap_text > 0)
        S.cursor = #S.gap_text + 1
      else
        S.select_all = false
        gfx.setfont(1, "Arial", 15, "b")
        local rel_x = gfx.mouse_x - (pad + 10)
        local best = #S.gap_text + 1
        for k = 0, #S.gap_text do
          local tw = gfx.measurestr(S.gap_text:sub(1, k))
          if tw >= rel_x then best = k + 1 break end
        end
        S.cursor = best
      end
      S.last_click_t = now
    else
      S.focused = false
      S.select_all = false
    end
  end
  if in_hov then S.hover_text = T("Solo numero in secondi (doppio clic seleziona tutto, Invio applica).") end

  UI.set_color({ 0.08, 0.09, 0.12, 1 })
  UI.fill_round(pad, iy, iw, ih, 5)
  UI.set_color(S.focused and TEAL or (in_hov and { 0.72, 0.75, 0.82, 1 } or UI.colors.panel_border))
  gfx.roundrect(pad, iy, iw - 1, ih - 1, 5, true)
  gfx.setfont(1, "Arial", 15, "b")
  if S.select_all and #S.gap_text > 0 then
    local tw = gfx.measurestr(S.gap_text)
    gfx.set(0.16, 0.56, 0.50, 0.55)
    gfx.rect(pad + 8, iy + 5, math.min(iw - 16, tw + 4), ih - 10, true)
  end
  text(S.gap_text, pad + 10, iy + 7, 15, UI.colors.text, true)
  if S.focused and not S.select_all and math.floor(reaper.time_precise() * 2) % 2 == 0 then
    local cx = pad + 10 + gfx.measurestr(S.gap_text:sub(1, S.cursor - 1))
    UI.set_color(TEAL)
    gfx.rect(cx, iy + 6, 2, ih - 12, true)
  end

  -- Preset rapidi: 0 / 2 / 5 / 10 / 15 / 30
  local px = pad + iw + 10
  local p_gap = 5
  local p_w = math.floor((inner_w - iw - 10 - p_gap * (#PRESETS - 1)) / #PRESETS)
  local cur_gap = M.parse_gap(S.gap_text)
  for i, pv in ipairs(PRESETS) do
    local pr = { x = px + (i - 1) * (p_w + p_gap), y = iy + 2, w = p_w, h = ih - 4, font = 13 }
    local active = cur_gap ~= nil and math.abs(cur_gap - pv) < 1e-6
    if UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, pr.x, pr.y, pr.w, pr.h) then
      S.hover_text = string.format(T("Imposta %d secondi tra un blocco e l'altro."), pv)
    end
    if UI.draw_button(pr, tostring(pv), active, true, clicked, "neutral") then
      replace_input(tostring(pv))
      S.cursor = #S.gap_text + 1
      save_prefs()
    end
  end

  -- Modalita' (In sequenza | Per traccia)
  local my = iy + ih + 14
  local mw = math.floor((inner_w - 8) * 0.5)
  local mr1 = { x = pad, y = my, w = mw, h = 28, font = 13 }
  local mr2 = { x = pad + mw + 8, y = my, w = inner_w - mw - 8, h = 28, font = 13 }
  if UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, mr1.x, mr1.y, mr1.w, mr1.h) then
    S.hover_text = T("Ordina tutti i blocchi selezionati in sequenza (supporta gruppi su più tracce).")
  elseif UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, mr2.x, mr2.y, mr2.w, mr2.h) then
    S.hover_text = T("Spazia ogni traccia separatamente tenendo uniti i gruppi sulla stessa traccia.")
  end
  if UI.draw_button(mr1, T("In sequenza"), S.mode == "sequence", true, clicked, "neutral") then
    S.mode = "sequence"
    save_prefs()
  end
  if UI.draw_button(mr2, T("Per traccia"), S.mode == "per_track", true, clicked, "neutral") then
    S.mode = "per_track"
    save_prefs()
  end

  -- Pulsante Applica
  local ay = my + 40
  local ar = { x = pad, y = ay, w = inner_w, h = 34, font = 15 }
  if UI.point_in_rect(gfx.mouse_x, gfx.mouse_y, ar.x, ar.y, ar.w, ar.h) then
    S.hover_text = T("Applica la distanza impostata (un solo Undo). Tasto rapido: Invio.")
  end
  if UI.draw_button(ar, T("Applica distanza"), #units >= 2, true, clicked, "primary") then
    apply_spacing()
  end

  -- Barra di stato / help in basso
  local by = gfx.h - 28
  UI.set_color({ 0.08, 0.09, 0.12, 1 })
  gfx.rect(0, by, gfx.w, 28, true)
  UI.set_color(UI.colors.panel_border)
  gfx.rect(0, by, gfx.w, 1, true)
  local msg = S.hover_text or S.status
  if msg == "" then
    msg = T("I gruppi restano uniti anche se selezioni un solo item del gruppo.")
  end
  local col = S.hover_text and UI.colors.muted
    or (S.status_kind == "error" and { 0.96, 0.42, 0.36, 1 }
    or (S.status_kind == "ok" and TEAL or UI.colors.muted))
  text(UI.fit_text(msg, inner_w), pad, by + 7, 12, col)
end

local function save_window()
  save_prefs()
  reaper.SetExtState(SECTION, "finestra", table.concat({ gfx.dock(-1, 0, 0, 0, 0) }, ","), true)
end

local function loop()
  local c = gfx.getchar()
  while c > 0 do
    if handle_key(c) == "quit" then
      save_window()
      gfx.quit()
      return
    end
    c = gfx.getchar()
  end
  if c < 0 then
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
local w = tonumber(pw) and tonumber(pw) / initial_scale or BASE_W
local h = tonumber(ph) and tonumber(ph) / initial_scale or BASE_H
gfx.init(T("ZP Spazia Item"), w, h, tonumber(d) or 0, tonumber(px) or 320, tonumber(py) or 220)
loop()
