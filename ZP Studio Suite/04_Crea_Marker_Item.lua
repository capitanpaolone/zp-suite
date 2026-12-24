-- @noindex

-- CREA MARKER ITEM - LAUNCHER
-- Linea: ZP Paolo Balestri
-- Suite: ZP Studio Suite for REAPER v1.0.6
-- Distribuzione gratuita.
-- Finestra ponte moderna. Raccoglie le opzioni, si chiude, poi lancia
-- 04_worker_Crea_Marker_Item.lua che crea realmente i marker.
--
-- Seconda scheda "Fissa negli item": copia negli item selezionati i marker di
-- progetto selezionati sulla timeline, saltando quelli operativi.

-- Zoom proporzionale (ZP_GfxScale.lua): finestra di partenza 640x456; ingrandendola cresce tutto insieme.
local gfx = gfx
do
  local zp_dir = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\]") or ".")
  local zp_chunk = loadfile(zp_dir .. package.config:sub(1, 1) .. "ZP_GfxScale.lua")
  if zp_chunk then
    ZP_GFX_SCALE_FN = function(w, h) return math.max(0.6, math.min(3.0, math.min(w / 640, h / 456))) end
    gfx = zp_chunk().wrap(gfx)
  end
end
local SCRIPT_DIR = (debug.getinfo(1, "S").source:sub(2):match("^(.*[/\\])") or "")
local WORKER_PATH = SCRIPT_DIR .. "04_worker_Crea_Marker_Item.lua"
local FIX_PATH = SCRIPT_DIR .. "14_Marker_da_Timeline_a_Item.lua"
local ZP_UI = dofile(SCRIPT_DIR .. "ZP_UI.lua")

local function trim(s)
  return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function fix_service_reason(name)
  name = trim(name)
  if name:sub(1, 1) == "#" then return "segnaposto" end
  if name:sub(1, 1) == "!" then return "azione" end
  for _, prefix in ipairs({ "SOLO_MARK", "OK", "BAD", "ALT", "NOISE", "INSERT" }) do
    if name:match("^" .. prefix .. "_%d+$") then return "SOLO" end
  end
  return nil
end

local function file_exists(path)
  local f = io.open(path, "rb")
  if f then f:close() return true end
  return false
end

local function osara_active()
  return type(reaper.osara_outputMessage) == "function"
end

local function point_in_rect(x, y, rx, ry, rw, rh)
  return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

local function fit_text(text, max_w)
  text = tostring(text or "")
  if gfx.measurestr(text) <= max_w then return text end
  local suffix = "..."
  local suffix_w = gfx.measurestr(suffix)
  local out = ""
  for i = 1, #text do
    local candidate = text:sub(1, i)
    if gfx.measurestr(candidate) + suffix_w > max_w then break end
    out = candidate
  end
  out = out:gsub("%s+$", "")
  if out == "" then return suffix end
  return out .. suffix
end

local function utf8_prev(s, pos)
  pos = math.max(1, math.min(pos or (#s + 1), #s + 1))
  if pos <= 1 then return 1 end
  local i = pos - 1
  while i > 1 do
    local b = s:byte(i)
    if not b or b < 128 or b >= 192 then break end
    i = i - 1
  end
  return i
end

local function utf8_next(s, pos)
  pos = math.max(1, math.min(pos or 1, #s + 1))
  if pos > #s then return #s + 1 end
  local i = pos + 1
  while i <= #s do
    local b = s:byte(i)
    if not b or b < 128 or b >= 192 then break end
    i = i + 1
  end
  return i
end

local function get_clip()
  if reaper.CF_GetClipboard then
    local _, clip = reaper.CF_GetClipboard("")
    if clip then return clip end
  end
  if (reaper.GetOS and reaper.GetOS() or ""):find("OSX") then
    local p = io.popen("pbpaste 2>/dev/null", "r")
    if p then local s = p:read("*a"); p:close(); return s or "" end
  end
  return ""
end

local function set_clip(s)
  s = tostring(s or "")
  if reaper.CF_SetClipboard then
    reaper.CF_SetClipboard(s)
    return
  end
  if (reaper.GetOS and reaper.GetOS() or ""):find("OSX") then
    local p = io.popen("pbcopy 2>/dev/null", "w")
    if p then p:write(s); p:close() end
  end
end

local function caps_lock_on()
  if reaper.JS_VKeys_GetState then
    for _, cutoff in ipairs({-2, -1, 0}) do
      local ok, state = pcall(reaper.JS_VKeys_GetState, cutoff)
      if ok and type(state) == "string" then
        for _, key in ipairs({0x14, 57}) do
          local b = state:byte(key + 1)
          if b and b ~= 0 then return true end
        end
      end
    end
  end
  return false
end

local function draw_button(rect, label, active, enabled, clicked, style)
  return ZP_UI.draw_button(rect, label, active, enabled, clicked, style)
end

local function draw_input(rect, text, active, clicked, cursor_pos, select_all, placeholder_text)
  local x, y, w, h = rect.x, rect.y, rect.w, rect.h
  local hover = point_in_rect(gfx.mouse_x, gfx.mouse_y, x, y, w, h)
  if active then
    gfx.set(0.96, 0.97, 1.00, 1)
  elseif hover then
    gfx.set(0.90, 0.92, 0.97, 1)
  else
    gfx.set(0.84, 0.86, 0.92, 1)
  end
  gfx.rect(x, y, w, h, true)
  gfx.set(active and 0.95 or 0.42, active and 0.68 or 0.48, active and 0.18 or 0.62, 1)
  gfx.rect(x, y, w, h, false)
  local placeholder = text == ""
  local display = placeholder and (active and "" or (placeholder_text or "NOME")) or text
  if active and select_all and text ~= "" then
    local sw = gfx.measurestr(text)
    gfx.set(0.18, 0.44, 0.95, 0.55)
    gfx.rect(x + 8, y + 5, math.min(sw + 6, w - 16), h - 10, true)
  end
  if placeholder then
    gfx.set(0.46, 0.47, 0.52, 1)
  elseif active and select_all then
    gfx.set(1.0, 1.0, 1.0, 1)
  else
    gfx.set(0.04, 0.05, 0.08, 1)
  end
  gfx.x = x + 8
  gfx.y = y + math.floor((h - 16) * 0.5)
  gfx.drawstr(fit_text(display, w - 16))
  if active and not select_all and math.floor(reaper.time_precise() * 2) % 2 == 0 then
    cursor_pos = math.max(1, math.min(cursor_pos or (#text + 1), #text + 1))
    local tw = gfx.measurestr(text:sub(1, cursor_pos - 1))
    gfx.set(0.04, 0.05, 0.08, 1)
    gfx.rect(x + 9 + math.min(tw, w - 18), y + 6, 2, h - 12, true)
  end
  return clicked and hover
end

local function cursor_from_mouse(text, rect)
  text = tostring(text or "")
  local target_x = gfx.mouse_x - (rect.x + 10)
  if target_x <= 0 then return 1 end
  if target_x >= gfx.measurestr(text) then return #text + 1 end

  local best_pos = 1
  local best_dist = math.huge
  for pos = 1, #text + 1 do
    local w = gfx.measurestr(text:sub(1, pos - 1))
    local dist = math.abs(target_x - w)
    if dist < best_dist then
      best_dist = dist
      best_pos = pos
    end
  end
  return best_pos
end

local function run_worker(config)
  if not file_exists(WORKER_PATH) then
    reaper.ShowMessageBox("Worker marker non trovato:\n" .. WORKER_PATH, "ZP Studio Suite", 0)
    return
  end
  _G.RYTHMOBAND_MARKER_CONFIG = config
  local ok, err = pcall(dofile, WORKER_PATH)
  _G.RYTHMOBAND_MARKER_CONFIG = nil
  if not ok then
    reaper.ShowMessageBox("Errore marker:\n\n" .. tostring(err), "ZP Studio Suite", 0)
  end
end

local function item_matches_lane(item, lane_filter)
  if lane_filter == nil then return true end
  local f = trim(tostring(lane_filter))
  if f == "" or f:lower() == "all" or f:lower() == "tutte" then return true end
  local tr = reaper.GetMediaItem_Track(item)
  local has_fixed = tr and (math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_FREEMODE") + 0.5) == 2) or false
  local lane_idx = has_fixed and math.floor(reaper.GetMediaItemInfo_Value(item, "I_FIXEDLANE") + 0.5) or 0
  local lane_num = lane_idx + 1
  local num = tonumber(f) or tonumber(f:lower():match("^lane%s*(%d+)$"))
  if num then return lane_num == math.floor(num + 0.5) end
  if not has_fixed or not tr then return false end
  local ok, lane_name = reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. tostring(lane_idx), "", false)
  if not ok or not lane_name or lane_name == "" then return false end
  return lane_name:lower():find(f:lower(), 1, true) ~= nil
end

local function detect_lane_labels()
  local labels = { "Lane 1", "Lane 2", "Lane 3" }
  local tr = nil
  if reaper.CountSelectedMediaItems(0) > 0 then
    local it = reaper.GetSelectedMediaItem(0, 0)
    if it then tr = reaper.GetMediaItem_Track(it) end
  elseif reaper.CountSelectedTracks(0) > 0 then
    tr = reaper.GetSelectedTrack(0, 0)
  end
  if tr and math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_FREEMODE") + 0.5) == 2 then
    for i = 0, 2 do
      local ok, nm = reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. tostring(i), "", false)
      nm = trim(nm)
      if ok and nm ~= "" then
        labels[i + 1] = tostring(i + 1) .. ": " .. nm
      end
    end
  end
  return labels
end

local function open_marker_bridge()
  if not gfx or not gfx.init then return false end

  local tab = 1                  -- 1 crea marker dagli item, 2 fissa i marker negli item (14)
  local lane_mode = "all"        -- "all", "1", "2", "3", "custom"
  local custom_lane = ""
  local first_marker_only = false
  local fix_remove = false
  local fix_status = ""
  local info_t = -1
  local sel_total, sel_lane = 0, 0
  local fix_selected_inside, fix_markers, fix_service = 0, 0, 0
  local fix_selection_ok, fix_selection_error = true, nil
  local lane_labels = { "Lane 1", "Lane 2", "Lane 3" }

  local mode = 2
  local base_name = "NOME"
  local add_video_tc = true
  local active_input = nil       -- nil | "base" | "lane"
  local input_cursor = #base_name + 1
  local input_select_all = false
  local input_last_click_time = 0
  local input_last_click_field = nil
  local last_mouse_down = false

  local function current_lane_filter()
    if lane_mode == "custom" then
      local v = trim(custom_lane)
      return v ~= "" and v or "all"
    end
    return lane_mode
  end

  local function get_active_text()
    if active_input == "base" then return base_name end
    if active_input == "lane" then return custom_lane end
    return ""
  end

  local function set_active_text(v)
    if active_input == "base" then base_name = v
    elseif active_input == "lane" then custom_lane = v; info_t = -1 end
  end

  -- toolbar: icona accesa finche' la finestra e' aperta; un altro clic sull'icona la chiude (REAPER 7.03+)
  if reaper.set_action_options then reaper.set_action_options(1 | 4); reaper.atexit(function() reaper.set_action_options(8) end) end
  gfx.init("ZP Studio Suite v2.7.0 - Marker", 640, 456)
  gfx.setfont(1, "Arial", 15)

  local function edit_input_char(ch)
    local cur = get_active_text()
    local mod = ((gfx.mouse_cap & 4) ~= 0) or ((gfx.mouse_cap & 32) ~= 0)
    if ch == 13 then
      active_input = nil
      input_select_all = false
      return
    elseif ch == 1 or (mod and (ch == 97 or ch == 65)) then
      input_select_all = (cur ~= "")
      input_cursor = #cur + 1
    elseif ch == 3 or (mod and (ch == 99 or ch == 67)) then
      if cur ~= "" then set_clip(cur) end
    elseif ch == 24 or (mod and (ch == 120 or ch == 88)) then
      if cur ~= "" then
        set_clip(cur)
        cur = ""
        input_cursor = 1
        input_select_all = false
      end
    elseif ch == 22 or (mod and (ch == 118 or ch == 86)) then
      local clip = get_clip()
      if input_select_all then
        cur = ""
        input_cursor = 1
        input_select_all = false
      end
      local paste = tostring(clip or ""):gsub("[\r\n,;]+", " ")
      if paste ~= "" then
        cur = cur:sub(1, input_cursor - 1) .. paste .. cur:sub(input_cursor)
        input_cursor = input_cursor + #paste
      end
    elseif ch == 8 then
      if input_select_all then
        cur = ""
        input_cursor = 1
        input_select_all = false
      elseif input_cursor > 1 then
        local p = utf8_prev(cur, input_cursor)
        cur = cur:sub(1, p - 1) .. cur:sub(input_cursor)
        input_cursor = p
      end
    elseif ch == 6579564 or ch == 127 then
      if input_select_all then
        cur = ""
        input_cursor = 1
        input_select_all = false
      elseif input_cursor <= #cur then
        local nx = utf8_next(cur, input_cursor)
        cur = cur:sub(1, input_cursor - 1) .. cur:sub(nx)
      end
    elseif ch == 1818584692 then
      input_cursor = input_select_all and 1 or utf8_prev(cur, input_cursor)
      input_select_all = false
    elseif ch == 1919379572 then
      input_cursor = input_select_all and (#cur + 1) or utf8_next(cur, input_cursor)
      input_select_all = false
    elseif ch == 1752132965 then
      input_cursor = 1
      input_select_all = false
    elseif ch == 6647396 then
      input_cursor = #cur + 1
      input_select_all = false
    elseif not mod and ch >= 32 then
      if (caps_lock_on() or (gfx.mouse_cap & 8) == 8) and ch >= 97 and ch <= 122 then
        ch = ch - 32
      end
      local typed = ZP_UI.char_from_code(ch)
      if typed and #cur < 64 and typed:match("[^,]") then
        if input_select_all then
          cur = ""
          input_cursor = 1
          input_select_all = false
        end
        cur = cur:sub(1, input_cursor - 1) .. typed .. cur:sub(input_cursor)
        input_cursor = input_cursor + #typed
      end
    end
    set_active_text(cur)
  end

  local function refresh_live_counts()
    local lf = current_lane_filter()
    lane_labels = detect_lane_labels()
    sel_total = reaper.CountSelectedMediaItems(0)
    local ranges = {}
    for i = 0, sel_total - 1 do
      local it = reaper.GetSelectedMediaItem(0, i)
      if it and item_matches_lane(it, lf) then
        local pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
        ranges[#ranges + 1] = { pos, pos + reaper.GetMediaItemInfo_Value(it, "D_LENGTH") }
      end
    end
    sel_lane = #ranges

    if tab ~= 2 then return end
    fix_selected_inside, fix_markers, fix_service = 0, 0, 0
    fix_selection_ok = reaper.GetNumRegionsOrMarkers and reaper.GetRegionOrMarker and
      reaper.GetRegionOrMarkerInfo_Value
    fix_selection_error = nil
    if not fix_selection_ok then fix_selection_error = "REAPER non espone la selezione dei marker." end
    local selected_ids = {}
    if fix_selection_ok then
      for i = 0, reaper.GetNumRegionsOrMarkers(0) - 1 do
        local marker = reaper.GetRegionOrMarker(0, i, "")
        if marker and reaper.GetRegionOrMarkerInfo_Value(0, marker, "B_ISREGION") == 0 and
            reaper.GetRegionOrMarkerInfo_Value(0, marker, "B_UISEL") ~= 0 then
          local id = tonumber(reaper.GetRegionOrMarkerInfo_Value(0, marker, "I_NUMBER"))
          if id then selected_ids[math.floor(id + 0.5)] = true end
        end
      end
    end
    local sel_markers = {}
    local _, nm, nr = reaper.CountProjectMarkers(0)
    for i = 0, nm + nr - 1 do
      local rv, isrgn, pos, _, name, id = reaper.EnumProjectMarkers3(0, i)
      if rv > 0 and not isrgn and id and selected_ids[id] then
        sel_markers[#sel_markers + 1] = { pos = pos, name = name, id = id }
      end
    end
    table.sort(sel_markers, function(a, b) return a.pos < b.pos end)
    local item_counted = {}
    for _, m in ipairs(sel_markers) do
      for ri, r in ipairs(ranges) do
        if m.pos >= r[1] and m.pos < r[2] then
          fix_selected_inside = fix_selected_inside + 1
          if fix_service_reason(m.name) then
            fix_service = fix_service + 1
          elseif (not first_marker_only) or (not item_counted[ri]) then
            fix_markers = fix_markers + 1
            item_counted[ri] = true
          end
          break
        end
      end
    end
  end

  local function loop()
    local ch = gfx.getchar()
    if ch < 0 then gfx.quit() return end
    if ch == 27 then
      if active_input then active_input = nil else gfx.quit() return end
    elseif active_input then
      edit_input_char(ch)
    end

    local mouse_down = (gfx.mouse_cap & 1) == 1
    local clicked = mouse_down and not last_mouse_down
    last_mouse_down = mouse_down
    local help_text = ""

    local now = reaper.time_precise()
    if now - info_t > 0.45 then
      info_t = now
      refresh_live_counts()
    end

    ZP_UI.fill_background()

    -- Intestazione
    gfx.set(0.10, 0.42, 0.48, 1)
    gfx.rect(22, 14, 34, 34, true)
    gfx.set(0.92, 0.88, 0.70, 1)
    gfx.line(33, 21, 33, 41)
    gfx.triangle(34, 21, 34, 32, 48, 26, true)
    gfx.set(0.92, 0.88, 0.78, 1)
    gfx.x, gfx.y = 66, 15
    gfx.setfont(1, "Arial", 20)
    gfx.drawstr("Marker")

    gfx.setfont(1, "Arial", 12)
    gfx.set(0.56, 0.72, 0.86, 1)
    gfx.x, gfx.y = 66, 38
    gfx.drawstr("ZP Studio Suite · latocardioide.it · dubbertools.com")
    ZP_UI.draw_help_button({ x = gfx.w - 56, y = 16, w = 34, h = 28 }, clicked, tab == 1 and "tool-04" or "tool-14")

    -- 1 · COSA VUOI FARE
    gfx.setfont(1, "Arial", 13)
    gfx.set(0.86, 0.82, 0.70, 1)
    gfx.x, gfx.y = 22, 60
    gfx.drawstr("1 · Cosa vuoi fare")

    local r_tab1 = { x = 22, y = 78, w = 292, h = 34 }
    local r_tab2 = { x = 326, y = 78, w = 292, h = 34 }
    if point_in_rect(gfx.mouse_x, gfx.mouse_y, r_tab1.x, r_tab1.y, r_tab1.w, r_tab1.h) then
      help_text = "Crea nuovi marker di progetto all'inizio di ogni item selezionato."
    elseif point_in_rect(gfx.mouse_x, gfx.mouse_y, r_tab2.x, r_tab2.y, r_tab2.w, r_tab2.h) then
      help_text = "Copia i marker di progetto selezionati dentro gli item (Take Marker) perche' li seguano."
    end
    gfx.setfont(1, "Arial", 14)
    if draw_button(r_tab1, "Crea marker dagli item", tab == 1, true, clicked, "tab") then
      tab = 1; info_t = -1
    end
    if draw_button(r_tab2, "Fissa marker negli item", tab == 2, true, clicked, "tab") then
      tab = 2; if active_input == "base" then active_input = nil end; info_t = -1
    end

    gfx.setfont(1, "Arial", 12)
    gfx.set(0.68, 0.66, 0.74, 1)
    gfx.x, gfx.y = 22, 118
    gfx.drawstr(tab == 1
      and "Scrive un marker di progetto all'inizio di ogni item che corrisponde al filtro lane."
      or "Solo i marker selezionati sulla timeline: seguono l'item; #HSC e operativi restano in timeline.")

    -- 2 · QUALI ITEM (LANE)
    gfx.setfont(1, "Arial", 13)
    gfx.set(0.86, 0.82, 0.70, 1)
    gfx.x, gfx.y = 22, 144
    gfx.drawstr("2 · Quali item (Fixed Item Lanes)")

    gfx.setfont(1, "Arial", 13)
    local r_lall = { x = 22,  y = 162, w = 72, h = 32 }
    local r_l1   = { x = 100, y = 162, w = 84, h = 32 }
    local r_l2   = { x = 190, y = 162, w = 84, h = 32 }
    local r_l3   = { x = 280, y = 162, w = 84, h = 32 }
    local r_lcst = { x = 370, y = 162, w = 90, h = 32 }
    local r_linp = { x = 466, y = 162, w = 152, h = 32 }

    if point_in_rect(gfx.mouse_x, gfx.mouse_y, r_lall.x, r_lall.y, r_lall.w, r_lall.h) then
      help_text = "Lavora su tutti gli item selezionati, indipendentemente dalla lane."
    elseif point_in_rect(gfx.mouse_x, gfx.mouse_y, r_l1.x, r_l1.y, r_l1.w, r_l1.h) or
           point_in_rect(gfx.mouse_x, gfx.mouse_y, r_l2.x, r_l2.y, r_l2.w, r_l2.h) or
           point_in_rect(gfx.mouse_x, gfx.mouse_y, r_l3.x, r_l3.y, r_l3.w, r_l3.h) then
      help_text = "Filtra gli item selezionati prendendo solo quelli sulla lane scelta (mostra il nome lane se definito)."
    elseif point_in_rect(gfx.mouse_x, gfx.mouse_y, r_lcst.x, r_lcst.y, r_lcst.w, r_lcst.h) or
           point_in_rect(gfx.mouse_x, gfx.mouse_y, r_linp.x, r_linp.y, r_linp.w, r_linp.h) then
      help_text = "Inserisci un numero di lane (es. 4) oppure parte del nome personalizzato della lane (es. Mario o Note)."
    end

    if draw_button(r_lall, "Tutte", lane_mode == "all", true, clicked, "tab") then lane_mode = "all"; if active_input == "lane" then active_input = nil end; info_t = -1 end
    if draw_button(r_l1, fit_text(lane_labels[1], 74), lane_mode == "1", true, clicked, "tab") then lane_mode = "1"; if active_input == "lane" then active_input = nil end; info_t = -1 end
    if draw_button(r_l2, fit_text(lane_labels[2], 74), lane_mode == "2", true, clicked, "tab") then lane_mode = "2"; if active_input == "lane" then active_input = nil end; info_t = -1 end
    if draw_button(r_l3, fit_text(lane_labels[3], 74), lane_mode == "3", true, clicked, "tab") then lane_mode = "3"; if active_input == "lane" then active_input = nil end; info_t = -1 end
    if draw_button(r_lcst, "Specifica", lane_mode == "custom", true, clicked, "tab") then
      lane_mode = "custom"
      active_input = "lane"
      input_cursor = #custom_lane + 1
      input_select_all = false
      info_t = -1
    end

    local clicked_lane_input = false
    if lane_mode == "custom" then
      if draw_input(r_linp, custom_lane, active_input == "lane", clicked, input_cursor, input_select_all, "n° o nome lane") then
        clicked_lane_input = true
        if input_last_click_field == "lane" and (now - input_last_click_time) < 0.45 then
          input_select_all = (custom_lane ~= "")
          input_cursor = #custom_lane + 1
        else
          input_select_all = false
          input_cursor = cursor_from_mouse(custom_lane, r_linp)
        end
        input_last_click_field = "lane"
        input_last_click_time = now
        active_input = "lane"
      end
    else
      gfx.set(0.14, 0.13, 0.18, 0.65)
      gfx.rect(r_linp.x, r_linp.y, r_linp.w, r_linp.h, true)
      gfx.set(0.42, 0.40, 0.50, 1)
      gfx.x, gfx.y = r_linp.x + 8, r_linp.y + 8
      gfx.drawstr(fit_text(lane_mode == "all" and "Tutte le lane" or ("Solo " .. lane_labels[tonumber(lane_mode)]), r_linp.w - 16))
    end

    -- 3 · COME (opzioni specifiche della modalita')
    gfx.setfont(1, "Arial", 13)
    gfx.set(0.86, 0.82, 0.70, 1)
    gfx.x, gfx.y = 22, 212

    local clicked_base_input = false
    if tab == 2 then
      gfx.drawstr("3 · Come fissare i marker negli item")
      gfx.setfont(1, "Arial", 14)
      local r_mall   = { x = 22,  y = 232, w = 292, h = 34 }
      local r_mfirst = { x = 326, y = 232, w = 292, h = 34 }
      if point_in_rect(gfx.mouse_x, gfx.mouse_y, r_mall.x, r_mall.y, r_mall.w, r_mall.h) then
        help_text = "Copia nell'item tutti i marker di progetto selezionati che cadono al suo interno."
      elseif point_in_rect(gfx.mouse_x, gfx.mouse_y, r_mfirst.x, r_mfirst.y, r_mfirst.w, r_mfirst.h) then
        help_text = "Copia solo il 1° marker valido di ogni item e salta gli eventuali marker intermedi."
      end
      if draw_button(r_mall, "Tutti i marker selezionati", not first_marker_only, true, clicked, "tab") then
        first_marker_only = false; info_t = -1
      end
      if draw_button(r_mfirst, "Solo il 1° marker per item", first_marker_only, true, clicked, "tab") then
        first_marker_only = true; info_t = -1
      end

      local r_rm = { x = 22, y = 282, w = 596, h = 34 }
      if point_in_rect(gfx.mouse_x, gfx.mouse_y, r_rm.x, r_rm.y, r_rm.w, r_rm.h) then
        help_text = "ON: i marker di progetto copiati spariscono dalla timeline. OFF: restano anche li'. Si annulla con un Undo."
      end
      if draw_button(r_rm, fix_remove and "Dopo: Cancella i marker fissati dalla timeline (ON)" or "Dopo: Lascia i marker anche in timeline (OFF)", fix_remove, true, clicked, "tab") then
        fix_remove = not fix_remove
      end

      -- 4 · Riepilogo + Azione (Tab 2)
      gfx.setfont(1, "Arial", 13)
      gfx.set(0.74, 0.72, 0.80, 1)
      gfx.x, gfx.y = 22, 336
      gfx.drawstr(fit_text(string.format("Item: %d/%d nella lane   Marker selezionati dentro: %d   Fissabili: %d   Operativi esclusi: %d",
        sel_lane, sel_total, fix_selected_inside, fix_markers, fix_service), gfx.w - 44))

      gfx.set(0.92, 0.88, 0.78, 1)
      gfx.x, gfx.y = 22, 360
      local status = fix_status
      if status == "" then
        if not fix_selection_ok then status = fix_selection_error
        elseif sel_total == 0 then status = "Seleziona gli item e i marker di progetto da fissare."
        elseif sel_lane == 0 then status = "Nessun item selezionato corrisponde alla lane scelta."
        elseif fix_selected_inside == 0 then status = "Seleziona sulla timeline un marker di progetto dentro l'item."
        elseif fix_markers == 0 then status = "I marker selezionati sono operativi e restano in timeline."
        else status = "Pronto: si copiano solo i marker selezionati; i duplicati vengono saltati." end
      end
      gfx.drawstr(fit_text(help_text ~= "" and help_text or status, gfx.w - 44))

      gfx.setfont(1, "Arial", 15)
      if draw_button({ x = 394, y = 398, w = 108, h = 38 }, "Fissa", false,
          fix_selection_ok and sel_lane > 0 and fix_markers > 0, clicked, "save") then
        _G.ZP_14_ALL = true
        _G.ZP_14_REMOVE = fix_remove
        _G.ZP_14_SELECTED_ONLY = true
        _G.ZP_14_QUIET = true
        _G.ZP_14_LANE_FILTER = current_lane_filter()
        _G.ZP_14_FIRST_MARKER_ONLY = first_marker_only
        local ok, res = pcall(dofile, FIX_PATH)
        _G.ZP_14_ALL, _G.ZP_14_REMOVE, _G.ZP_14_SELECTED_ONLY, _G.ZP_14_QUIET = nil, nil, nil, nil
        _G.ZP_14_LANE_FILTER, _G.ZP_14_FIRST_MARKER_ONLY = nil, nil
        fix_status = ok and (tostring(res or "Nessuna modifica."):gsub("\n", "   ")) or ("Errore: " .. tostring(res))
        info_t = -1
      end
      if draw_button({ x = 510, y = 398, w = 108, h = 38 }, "Chiudi", false, true, clicked) then
        gfx.quit()
        return
      end
    else
      gfx.drawstr("3 · Come nominare i nuovi marker")
      gfx.setfont(1, "Arial", 14)
      local modes = {
        { id = 0, label = "Vuoto", help = "Crea marker senza nome. Se TC video e' ON, il marker prende solo il timecode." },
        { id = 1, label = "Nome fisso", help = "Crea tutti i marker con lo stesso nome base." },
        { id = 2, label = "Numerati", help = "Crea marker progressivi: NOME 001, NOME 002, NOME 003..." }
      }
      for i, info in ipairs(modes) do
        local rect = { x = 22 + ((i - 1) * 202), y = 232, w = 192, h = 34 }
        if point_in_rect(gfx.mouse_x, gfx.mouse_y, rect.x, rect.y, rect.w, rect.h) then help_text = info.help end
        if draw_button(rect, info.label, mode == info.id, true, clicked, "tab") then mode = info.id end
      end

      local input_rect = { x = 22, y = 282, w = 360, h = 34 }
      if mode == 0 then
        gfx.set(0.14, 0.13, 0.18, 0.75)
        gfx.rect(input_rect.x, input_rect.y, input_rect.w, input_rect.h, true)
        gfx.set(0.46, 0.44, 0.52, 1)
        gfx.x, gfx.y = input_rect.x + 10, input_rect.y + 8
        gfx.drawstr("Nome base non usato con marker vuoti")
      else
        if point_in_rect(gfx.mouse_x, gfx.mouse_y, input_rect.x, input_rect.y, input_rect.w, input_rect.h) then
          help_text = "Nome nei marker · Doppio clic o Ctrl/⌘+A seleziona tutto · Ctrl/⌘+C/X/V copia/taglia/incolla."
        end
        if draw_input(input_rect, base_name, active_input == "base", clicked, input_cursor, input_select_all, "NOME") then
          clicked_base_input = true
          if input_last_click_field == "base" and (now - input_last_click_time) < 0.45 then
            input_select_all = (base_name ~= "")
            input_cursor = #base_name + 1
          elseif active_input ~= "base" and base_name == "NOME" then
            input_select_all = true
            input_cursor = #base_name + 1
          else
            input_select_all = false
            input_cursor = cursor_from_mouse(base_name, input_rect)
          end
          input_last_click_field = "base"
          input_last_click_time = now
          active_input = "base"
        end
      end

      local tc_rect = { x = 396, y = 282, w = 222, h = 34 }
      if point_in_rect(gfx.mouse_x, gfx.mouse_y, tc_rect.x, tc_rect.y, tc_rect.w, tc_rect.h) then
        help_text = "Aggiunge al nome marker il timecode relativo al video o alla regione corrente."
      end
      if draw_button(tc_rect, add_video_tc and "TC video: ON" or "TC video: OFF", add_video_tc, true, clicked, "tab") then
        add_video_tc = not add_video_tc
      end

      -- 4 · Riepilogo + Azione (Tab 1)
      gfx.setfont(1, "Arial", 13)
      gfx.set(0.74, 0.72, 0.80, 1)
      gfx.x, gfx.y = 22, 336
      gfx.drawstr(fit_text(string.format("Item selezionati: %d   Corrispondenti alla lane: %d", sel_total, sel_lane), gfx.w - 44))

      gfx.set(0.92, 0.88, 0.78, 1)
      gfx.x, gfx.y = 22, 360
      local status1 = sel_total == 0 and "Seleziona gli item in timeline su cui creare i marker."
        or (sel_lane == 0 and "Nessun item selezionato corrisponde alla lane scelta."
        or "Pronto: i marker verranno creati all'inizio di ogni item filtrato.")
      gfx.drawstr(fit_text(help_text ~= "" and help_text or status1, gfx.w - 44))

      gfx.setfont(1, "Arial", 15)
      local ready = sel_lane > 0 and (mode == 0 or trim(base_name) ~= "")
      if draw_button({ x = 394, y = 398, w = 108, h = 38 }, "Crea", false, ready, clicked, "save") then
        local config = {
          mode = mode,
          base_name = trim(base_name ~= "" and base_name or "Marker"),
          add_video_tc = add_video_tc,
          lane_filter = current_lane_filter(),
        }
        gfx.quit()
        run_worker(config)
        return
      end
      if draw_button({ x = 510, y = 398, w = 108, h = 38 }, "Chiudi", false, true, clicked) then
        gfx.quit()
        return
      end
    end

    if clicked and not clicked_base_input and not clicked_lane_input and active_input then
      -- Se l'utente clicca fuori dai campi testo (escluso il pulsante "Specifica" appena gestito)
      if not point_in_rect(gfx.mouse_x, gfx.mouse_y, r_lcst.x, r_lcst.y, r_lcst.w, r_lcst.h) then
        active_input = nil
      end
    end

    gfx.update()
    reaper.defer(loop)
  end

  reaper.defer(loop)
  return true
end

local function main()
  if osara_active() then
    run_worker(nil)
    return
  end
  if not open_marker_bridge() then run_worker(nil) end
end

main()
