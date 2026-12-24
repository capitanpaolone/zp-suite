-- @description ZP De-Breath - Riapri Razor (0 dB)
-- @version 1.0
-- @author ZP Suite by Paolo Balestri
-- @license GPL-3.0-or-later
-- @about
--   Riapre a 0.0 dB la Take Volume Envelope sulla zona Razor Edit (o sulla Time Selection sugli item selezionati),
--   con raccordi S-curve morbidi da 15 ms e un solo blocco Undo.
--   Da assegnare a una scorciatoia da tastiera o a un controller MIDI/OSC: funziona direttamente dall'Arrange
--   anche con la finestra di ZP De-Breath chiusa.

local r = reaper
if not r then return end

local function get_active_razor_edits()
  local zones = {}
  local ntr = r.CountTracks(0)
  for i = 0, ntr - 1 do
    local tr = r.GetTrack(0, i)
    if tr then
      local ok, raw = r.GetSetMediaTrackInfo_String(tr, "P_RAZOREDITS", "", false)
      if ok and raw and raw ~= "" then
        local toks = {}
        for tok in raw:gmatch("%S+") do toks[#toks + 1] = tok end
        for k = 1, #toks, 3 do
          local zs, ze = tonumber(toks[k]), tonumber(toks[k + 1])
          if zs and ze and ze > zs + 0.005 then
            zones[#zones + 1] = { track = tr, s = zs, e = ze }
          end
        end
      end
    end
  end
  return zones
end

local function flatten_take_env_zone(item, take, item_pos, item_len, z_s, z_e)
  if not item or not r.ValidatePtr(item, "MediaItem*") then return false end
  if not take or not r.ValidatePtr(take, "MediaItem_Take*") then return false end
  local rel_s = math.max(0.0, z_s - item_pos)
  local rel_e = math.min(item_len, z_e - item_pos)
  if rel_e <= rel_s + 0.005 then return false end
  local env = r.GetTakeEnvelopeByName(take, "Volume")
  if not env then return false end
  local scale_mode = r.GetEnvelopeScalingMode(env)
  local unity = r.ScaleToEnvelopeMode(scale_mode, 1.0)
  local pad = 0.015
  local _, vb = r.Envelope_Evaluate(env, math.max(0.0, rel_s - pad), 48000, 1)
  local _, va = r.Envelope_Evaluate(env, math.min(item_len, rel_e + pad), 48000, 1)
  r.DeleteEnvelopePointRange(env, rel_s - 0.0001, rel_e + 0.0001)
  if rel_s > pad then r.InsertEnvelopePoint(env, rel_s - pad, vb, 5, 0, false, true) end
  r.InsertEnvelopePoint(env, rel_s, unity, 5, 0, false, true)
  r.InsertEnvelopePoint(env, rel_e, unity, 5, 0, false, true)
  if rel_e < item_len - pad then r.InsertEnvelopePoint(env, rel_e + pad, va, 5, 0, false, true) end
  r.Envelope_SortPoints(env)
  return true
end

local razors = get_active_razor_edits()
if #razors > 0 then
  r.PreventUIRefresh(1)
  r.Undo_BeginBlock()
  for _, rz in ipairs(razors) do
    local nit = r.CountTrackMediaItems(rz.track)
    for j = 0, nit - 1 do
      local it = r.GetTrackMediaItem(rz.track, j)
      local tk = it and r.GetActiveTake(it)
      if tk and not r.TakeIsMIDI(tk) then
        local pos = r.GetMediaItemInfo_Value(it, "D_POSITION")
        local len = r.GetMediaItemInfo_Value(it, "D_LENGTH")
        if pos + len > rz.s + 0.005 and pos < rz.e - 0.005 then
          flatten_take_env_zone(it, tk, pos, len, rz.s, rz.e)
        end
      end
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock("ZP De-Breath: riapri zona Razor Edit a 0 dB", -1)
  return
end

local ts_s, ts_e = r.GetSet_LoopTimeRange(false, false, 0, 0, false)
if ts_e > ts_s + 0.005 then
  local nsel = r.CountSelectedMediaItems(0)
  if nsel > 0 then
    r.PreventUIRefresh(1)
    r.Undo_BeginBlock()
    for i = 0, nsel - 1 do
      local it = r.GetSelectedMediaItem(0, i)
      local tk = it and r.GetActiveTake(it)
      if tk and not r.TakeIsMIDI(tk) then
        local pos = r.GetMediaItemInfo_Value(it, "D_POSITION")
        local len = r.GetMediaItemInfo_Value(it, "D_LENGTH")
        flatten_take_env_zone(it, tk, pos, len, ts_s, ts_e)
      end
    end
    r.PreventUIRefresh(-1)
    r.UpdateArrange()
    r.Undo_EndBlock("ZP De-Breath: riapri zona Time Selection a 0 dB", -1)
  end
end
