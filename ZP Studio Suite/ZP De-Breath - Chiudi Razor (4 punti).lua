-- @description ZP De-Breath - Chiudi Razor (4 punti)
-- @version 1.0
-- @author ZP Suite by Paolo Balestri
-- @license GPL-3.0-or-later
-- @about
--   Chiude la zona Razor Edit (o la Time Selection sugli item selezionati) inserendo 4 punti S-curve
--   sulla Take Volume Envelope (0 dB -> attenuazione -> attenuazione -> 0 dB), usando attenuazione e rampa
--   correnti di ZP De-Breath (salvati in ExtState ZP_DEBREATH_PREFS).
--   Da assegnare a una scorciatoia da tastiera o a un controller MIDI/OSC: funziona direttamente dall'Arrange
--   anche con la finestra di ZP De-Breath chiusa.

local r = reaper
if not r then return end

local EXT_PREFS = "ZP_DEBREATH_PREFS"
local reduction_db = tonumber(r.GetExtState(EXT_PREFS, "reduction_db")) or -14.0
local fade_ms      = tonumber(r.GetExtState(EXT_PREFS, "fade_ms")) or 35.0
reduction_db = math.max(-60.0, math.min(0.0, reduction_db))
fade_ms      = math.max(5.0, math.min(300.0, fade_ms))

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

local function ensure_take_vol_env(item, take)
  local env = r.GetTakeEnvelopeByName(take, "Volume")
  if env then return env end
  local orig = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do orig[#orig + 1] = r.GetSelectedMediaItem(0, i) end
  r.SelectAllMediaItems(0, false)
  r.SetMediaItemSelected(item, true)
  r.Main_OnCommand(40693, 0) -- Take: Toggle take volume envelope
  r.SelectAllMediaItems(0, false)
  for _, it in ipairs(orig) do if r.ValidatePtr(it, "MediaItem*") then r.SetMediaItemSelected(it, true) end end
  return r.GetTakeEnvelopeByName(take, "Volume")
end

local function close_take_env_zone(item, take, item_pos, item_len, z_s, z_e)
  if not item or not r.ValidatePtr(item, "MediaItem*") then return false end
  if not take or not r.ValidatePtr(take, "MediaItem_Take*") then return false end
  local rel_s = math.max(0.0, z_s - item_pos)
  local rel_e = math.min(item_len, z_e - item_pos)
  if rel_e <= rel_s + 0.005 then return false end
  local env = ensure_take_vol_env(item, take)
  if not env then return false end
  local scale_mode = r.GetEnvelopeScalingMode(env)
  local unity = r.ScaleToEnvelopeMode(scale_mode, 1.0)
  local atten_lin = (reduction_db <= -59.5) and 0.0 or (10 ^ (reduction_db / 20.0))
  local atten_val = r.ScaleToEnvelopeMode(scale_mode, atten_lin)
  local dur = rel_e - rel_s
  local ramp = math.min(fade_ms / 1000.0, dur * 0.45)
  if ramp < 0.002 then ramp = math.min(0.002, dur * 0.45) end
  local t1, t2, t3, t4 = rel_s, rel_s + ramp, rel_e - ramp, rel_e
  r.DeleteEnvelopePointRange(env, rel_s - 0.0001, rel_e + 0.0001)
  r.InsertEnvelopePoint(env, t1, unity, 5, 0, false, true)
  r.InsertEnvelopePoint(env, t2, atten_val, 5, 0, false, true)
  r.InsertEnvelopePoint(env, t3, atten_val, 5, 0, false, true)
  r.InsertEnvelopePoint(env, t4, unity, 5, 0, false, true)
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
          close_take_env_zone(it, tk, pos, len, rz.s, rz.e)
        end
      end
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock("ZP De-Breath: chiudi zona Razor Edit (4 punti)", -1)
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
        close_take_env_zone(it, tk, pos, len, ts_s, ts_e)
      end
    end
    r.PreventUIRefresh(-1)
    r.UpdateArrange()
    r.Undo_EndBlock("ZP De-Breath: chiudi zona Time Selection (4 punti)", -1)
  end
end
