-- @noindex
-- ZP Suite by Paolo Balestri

-- ZP Studio Suite for REAPER
-- 14 Marker da timeline a item
--
-- Di norma copia negli item selezionati solo i marker di progetto selezionati
-- sulla timeline. Tiene nome, posizione e colore, anche quando il marker non ha nome.
--
-- Con piu' item selezionati chiede se lavorare su tutti o solo sul primo.
-- Non duplica: un marker gia' presente nell'item (stesso punto, stesso nome)
-- viene saltato, quindi lo script si puo' rilanciare senza danni.
-- Alla fine propone di cancellare dalla timeline i marker di progetto ormai
-- fissati negli item; se rispondi No restano dove sono, come prima.
--
-- Il tempo dei take marker e' quello della sorgente, non della timeline:
-- la conversione tiene conto di start offset e playrate del take.
--
-- Marker operativi: una registrazione puo' partire prima di un marker e portarselo
-- dentro. NON si copiano e NON si cancellano mai:
--   - segnaposto: nome che comincia con "#" (es. "#scena 2", "#riprendere da qui")
--   - azioni di marker di REAPER: nome che comincia con "!"
--   - marker del SOLO Recorder: SOLO_MARK_001, OK_001, BAD_001, ALT_001, NOISE_001, INSERT_001

local M = {}
local TITLE = "Project Markers -> Take Markers"
local SAME_POS = 0.001   -- secondi: entro 1 ms e' lo stesso punto della sorgente

---------------------------------------------------------------------------
-- LOGICA PURA (collaudabile con lua fuori da REAPER)
---------------------------------------------------------------------------

-- Riconosce i marker operativi (vedi sopra). Restituisce il motivo, oppure nil.
local SOLO_PREFIXES = { "SOLO_MARK", "OK", "BAD", "ALT", "NOISE", "INSERT" }
function M.service_reason(name)
  name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name:sub(1, 1) == "#" then return "segnaposto" end
  if name:sub(1, 1) == "!" then return "azione" end
  for _, p in ipairs(SOLO_PREFIXES) do
    if name:match("^" .. p .. "_%d+$") then return "SOLO" end
  end
  return nil
end

-- Filtro Fixed Item Lanes (REAPER 7):
--   lane_filter: nil / "" / "all" -> tutte le lane
--   numero (es. 1, 2, 3 o "4" o "lane 2") -> corrispondenza sul numero lane 1-based
--   stringa testo (es. "Mario", "Note") -> sottostringa case-insensitive sul nome lane
--   item_info: { lane_num = 1..N, lane_name = "...", has_fixed_lanes = bool }
function M.item_matches_lane(item_info, lane_filter)
  if lane_filter == nil then return true end
  local f = tostring(lane_filter):gsub("^%s+", ""):gsub("%s+$", "")
  if f == "" or f:lower() == "all" or f:lower() == "tutte" then return true end
  local lane_num = (item_info and tonumber(item_info.lane_num)) or 1
  local lane_name = tostring((item_info and item_info.lane_name) or "")
  local num = tonumber(f) or tonumber(f:lower():match("^lane%s*(%d+)$"))
  if num then
    return lane_num == math.floor(num + 0.5)
  end
  if lane_name == "" then return false end
  return lane_name:lower():find(f:lower(), 1, true) ~= nil
end

-- items:   { {pos, len, startoffs, rate, existing = { {src, name}, ... }}, ... }
-- markers: { {pos, name, id, color}, ... }  marker di progetto selezionati (non regioni)
-- opts:    { first_marker_only = bool }     se true fissa solo il 1° marker valido per ogni item
-- Restituisce per ogni item i marker da aggiungere e quanti sono gia' presenti,
-- e l'elenco degli id dei marker di progetto fissati in almeno un item.
-- I marker operativi dentro gli item vanno in skipped (id unici) e non si toccano.
function M.plan(items, markers, opts)
  opts = opts or {}
  local first_only = opts.first_marker_only == true
  local sorted_markers = {}
  for i, m in ipairs(markers or {}) do sorted_markers[i] = m end
  table.sort(sorted_markers, function(a, b)
    if (a.pos or 0) ~= (b.pos or 0) then return (a.pos or 0) < (b.pos or 0) end
    return (a.id or 0) < (b.id or 0)
  end)

  local result, fixed, fixed_seen = {}, {}, {}
  local skipped, skipped_seen = {}, {}
  for i, it in ipairs(items) do
    local rate = (it.rate and it.rate > 0) and it.rate or 1
    local add, already = {}, 0
    local present = {}
    for _, e in ipairs(it.existing or {}) do present[#present + 1] = e end
    local item_done = false
    for _, m in ipairs(sorted_markers) do
      -- [inizio, fine): un marker sul bordo appartiene all'item che comincia li'
      local inside = (m.pos >= it.pos and m.pos < it.pos + it.len)
      local reason = inside and M.service_reason(m.name) or nil
      if reason then
        if not skipped_seen[m.id] then skipped_seen[m.id] = true; skipped[#skipped + 1] = { id = m.id, name = m.name, reason = reason } end
      elseif inside and not item_done then
        local src = it.startoffs + (m.pos - it.pos) * rate
        local name = m.name or ""
        local dup = false
        for _, e in ipairs(present) do
          if math.abs(e.src - src) <= SAME_POS and (e.name or "") == name then dup = true; break end
        end
        if dup then
          already = already + 1
        else
          add[#add + 1] = { src = src, name = name, color = m.color }
          present[#present + 1] = { src = src, name = name }
        end
        if not fixed_seen[m.id] then fixed_seen[m.id] = true; fixed[#fixed + 1] = m.id end
        if first_only then item_done = true end
      end
    end
    result[i] = { add = add, already = already }
  end
  return result, fixed, skipped
end

if not reaper then return M end

---------------------------------------------------------------------------
-- PARTE REAPER
---------------------------------------------------------------------------

-- Lanciato da un'altra finestra (29 ZP Trascrizione, 04 Marker):
--   _G.ZP_14_ALL    true = tutti gli item selezionati, false = solo il primo, senza chiedere
--   _G.ZP_14_REMOVE true/false = cancella o no dalla timeline, senza chiedere
--                   (se manca, la domanda resta: e' una scelta tua)
--   _G.ZP_14_SELECTED_ONLY false = importa tutti i marker (compatibilita' ZP Trascrizione)
--   _G.ZP_14_QUIET  restituisce il riepilogo invece di mostrarlo
local function report(message)
  if _G.ZP_14_QUIET then return message end
  reaper.MB(message, TITLE, 0)
end

local count = reaper.CountSelectedMediaItems(0)
if count == 0 then
  return report("Seleziona un item e rilancia lo script.")
end

local use = 1
if count > 1 and _G.ZP_14_ALL ~= nil then
  use = _G.ZP_14_ALL and count or 1
elseif count > 1 then
  local answer = reaper.MB(string.format(
    "Ci sono %d item selezionati.\n\nSì: fissa i marker in tutti.\nNo: solo nel primo.\nAnnulla: esci senza modifiche.", count),
    TITLE, 3)
  if answer == 2 then return end
  use = answer == 6 and count or 1
end

local function get_item_lane_info(item)
  local tr = reaper.GetMediaItem_Track(item)
  local has_fixed = tr and (math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_FREEMODE") + 0.5) == 2) or false
  local lane_idx = has_fixed and math.floor(reaper.GetMediaItemInfo_Value(item, "I_FIXEDLANE") + 0.5) or 0
  local lane_name = ""
  if has_fixed and tr then
    local ok, nm = reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. tostring(lane_idx), "", false)
    if ok and nm then lane_name = nm end
  end
  return { lane_num = lane_idx + 1, lane_name = lane_name, has_fixed_lanes = has_fixed }
end

local lane_filter = _G.ZP_14_LANE_FILTER
local first_marker_only = (_G.ZP_14_FIRST_MARKER_ONLY == true)

-- item e take da lavorare, con i take marker che hanno gia'
local items, takes, no_take = {}, {}, 0
for i = 0, use - 1 do
  local item = reaper.GetSelectedMediaItem(0, i)
  if item and M.item_matches_lane(get_item_lane_info(item), lane_filter) then
    local take = reaper.GetActiveTake(item)
    if take then
      local existing = {}
      for j = 0, reaper.GetNumTakeMarkers(take) - 1 do
        local src, name = reaper.GetTakeMarker(take, j)
        existing[#existing + 1] = { src = src, name = name }
      end
      items[#items + 1] = {
        pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION"),
        len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH"),
        startoffs = reaper.GetMediaItemTakeInfo_Value(take, "D_STARTOFFS"),
        rate = reaper.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE"),
        existing = existing,
      }
      takes[#takes + 1] = take
    else
      no_take = no_take + 1
    end
  end
end
if #items == 0 then
  return report((lane_filter and tostring(lane_filter) ~= "" and tostring(lane_filter):lower() ~= "all")
    and "Nessun item selezionato corrisponde alla lane scelta."
    or "L'item selezionato non ha un take attivo.")
end

local selected_ids = {}
local selected_only = _G.ZP_14_SELECTED_ONLY ~= false
if selected_only then
  if not (reaper.GetNumRegionsOrMarkers and reaper.GetRegionOrMarker and
      reaper.GetRegionOrMarkerInfo_Value) then
    return report("Questa versione di REAPER non permette di leggere la selezione dei marker.")
  end
  for i = 0, reaper.GetNumRegionsOrMarkers(0) - 1 do
    local marker = reaper.GetRegionOrMarker(0, i, "")
    if marker and reaper.GetRegionOrMarkerInfo_Value(0, marker, "B_ISREGION") == 0 and
        reaper.GetRegionOrMarkerInfo_Value(0, marker, "B_UISEL") ~= 0 then
      local id = tonumber(reaper.GetRegionOrMarkerInfo_Value(0, marker, "I_NUMBER"))
      if id then selected_ids[math.floor(id + 0.5)] = true end
    end
  end
end

local markers = {}
local _, num_markers, num_regions = reaper.CountProjectMarkers(0)
for i = 0, num_markers + num_regions - 1 do
  local retval, is_region, pos, _, name, id, color = reaper.EnumProjectMarkers3(0, i)
  if retval > 0 and not is_region and (not selected_only or (id and selected_ids[id])) then
    markers[#markers + 1] = { pos = pos, name = name, id = id, color = color }
  end
end

if selected_only and #markers == 0 then
  return report("Seleziona sulla timeline uno o più marker di progetto da fissare negli item.")
end

local plan, fixed, skipped = M.plan(items, markers, { first_marker_only = first_marker_only })
local skipped_note = ""
if #skipped > 0 then
  local names = {}
  for k, sk in ipairs(skipped) do
    if k > 6 then names[#names + 1] = "..."; break end
    names[#names + 1] = (sk.name ~= "" and sk.name or "(senza nome)")
  end
  skipped_note = string.format("\nMarker di servizio lasciati in timeline e non copiati: %d (%s)", #skipped, table.concat(names, ", "))
end
local to_add, already = 0, 0
for _, p in ipairs(plan) do to_add = to_add + #p.add; already = already + p.already end

if #fixed == 0 then
  return report((selected_only and "Nessun marker selezionato e trasferibile dentro " or "Nessun marker trasferibile dentro ") ..
    (#items > 1 and "gli item selezionati." or "l'item selezionato.") .. skipped_note)
end

-- Tutte le domande prima di modificare: un Annulla non lascia lavori a meta'.
local remove = (_G.ZP_14_REMOVE == true and 6) or (_G.ZP_14_REMOVE == false and 7) or reaper.MB(string.format(
  "Marker da fissare negli item: %d\nGia' presenti negli item (saltati): %d" .. skipped_note .. "\n\nCancellare dalla timeline i %d marker di progetto fissati negli item?\n\nSì: cancella dalla timeline.\nNo: lasciali anche in timeline.\nAnnulla: esci senza modifiche.",
  to_add, already, #fixed), TITLE, 3)
if remove == 2 then return end

reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)

for i, p in ipairs(plan) do
  for _, m in ipairs(p.add) do
    reaper.SetTakeMarker(takes[i], -1, m.name, m.src, m.color)
  end
end

local removed = 0
if remove == 6 then
  for _, id in ipairs(fixed) do
    if reaper.DeleteProjectMarker(0, id, false) then removed = removed + 1 end
  end
end

reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()
reaper.Undo_EndBlock("Copia Project Markers come Take Markers", -1)

return report(string.format(
  "Item lavorati: %d%s\nMarker fissati: %d\nGia' presenti, saltati: %d\nCancellati dalla timeline: %d",
  #items, no_take > 0 and string.format(" (%d senza take, saltati)", no_take) or "",
  to_add, already, removed) .. skipped_note)
