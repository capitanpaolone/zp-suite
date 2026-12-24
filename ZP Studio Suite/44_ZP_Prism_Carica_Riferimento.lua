-- @noindex
-- ZP Suite by Paolo Balestri

-- ZP Studio Suite for REAPER
-- 44 ZP Prism Carica Riferimento:
-- Analizza offline un file audio (WAV/AIFF/FLAC/MP3/ecc.) con la stessa matematica
-- di ZP BrownSlope Prism (FFT 8192 Hann, densita' spettrale per Hz, media L/R,
-- 63 bande da 1/6 di ottava compensate +4.5 dB/oct) e invia la curva di riferimento
-- via gmem (ZPVoiceoverSharedBus, slot 7005..7070) all'istanza di ZP BrownSlope Prism.

local N = 8192
local HALF = N / 2
local NB = 63
local KMIN = -36
local TINY = 1e-30
local SILENCE = 1e-8
local LOG2 = math.log(2)
local TWO_PI = 2 * math.pi

local GMEM_BUS = "ZPVoiceoverSharedBus"
local GMEM_REQ_TGT = 7002
local GMEM_MAGIC = 7005
local GMEM_SEQ = 7006
local GMEM_TGT = 7007
local GMEM_BANDS = 7008
local MAGIC_VAL = 905711

-- Finestra di Hann simmetrica identica a ZP BrownSlope Prism
local function build_hann(n)
  local w = {}
  local wsum2 = 0.0
  local denom = n - 1
  for i = 0, n - 1 do
    local v = 0.5 - 0.5 * math.cos(TWO_PI * i / denom)
    w[i + 1] = v
    wsum2 = wsum2 + v * v
  end
  return w, wsum2
end

-- FFT complessa radix-2 iterativa in-place (indici 1..n)
-- Tabelle bit-reversal e twiddle precalcolate per prestazioni ottimali.
local function make_fft(n)
  local bitrev = {}
  local bits = math.floor(math.log(n) / LOG2 + 0.5)
  for i = 0, n - 1 do
    local x = i
    local r = 0
    for _ = 1, bits do
      r = r * 2 + (x % 2)
      x = math.floor(x / 2)
    end
    bitrev[i + 1] = r + 1
  end

  local tw_cos, tw_sin = {}, {}
  local len = 2
  while len <= n do
    local half_len = len / 2
    local ang = -TWO_PI / len
    local tc, ts = {}, {}
    for j = 0, half_len - 1 do
      local a = ang * j
      tc[j + 1] = math.cos(a)
      ts[j + 1] = math.sin(a)
    end
    tw_cos[len] = tc
    tw_sin[len] = ts
    len = len * 2
  end

  return function(re, im)
    for i = 1, n do
      local j = bitrev[i]
      if j > i then
        re[i], re[j] = re[j], re[i]
        im[i], im[j] = im[j], im[i]
      end
    end

    local l = 2
    while l <= n do
      local hl = l / 2
      local tc = tw_cos[l]
      local ts = tw_sin[l]
      for i = 1, n, l do
        for j = 1, hl do
          local u_idx = i + j - 1
          local v_idx = u_idx + hl
          local wr = tc[j]
          local wi = ts[j]
          local vr = re[v_idx]
          local vi = im[v_idx]
          local tr = wr * vr - wi * vi
          local ti = wr * vi + wi * vr
          local ur = re[u_idx]
          local ui = im[u_idx]
          re[u_idx] = ur + tr
          im[u_idx] = ui + ti
          re[v_idx] = ur - tr
          im[v_idx] = ui - ti
        end
      end
      l = l * 2
    end
  end
end

-- Lettore WAV diretto (PCM 16/24/32-bit e IEEE Float 32-bit):
-- non tocca tracce del progetto ne' cronologia Undo.
local function open_wav_reader(path)
  local f = io.open(path, "rb")
  if not f then return nil end

  local hdr = f:read(12)
  if not hdr or #hdr < 12 or hdr:sub(1, 4) ~= "RIFF" or hdr:sub(9, 12) ~= "WAVE" then
    f:close()
    return nil
  end

  local fmt_tag, ch, sr, bps
  local data_pos, data_size

  while true do
    local chdr = f:read(8)
    if not chdr or #chdr < 8 then break end
    local cid = chdr:sub(1, 4)
    local csz = string.unpack("<I4", chdr, 5)
    local cpos = f:seek()

    if cid == "fmt " and csz >= 16 then
      local fbuf = f:read(csz)
      if not fbuf or #fbuf < 16 then break end
      fmt_tag, ch, sr = string.unpack("<I2I2I4", fbuf, 1)
      bps = string.unpack("<I2", fbuf, 15)
      if fmt_tag == 0xFFFE and #fbuf >= 26 then
        local subfmt = string.unpack("<I2", fbuf, 25)
        fmt_tag = subfmt
      end
    elseif cid == "data" then
      data_pos = cpos
      data_size = csz
    end

    local next_pos = cpos + csz + (csz % 2)
    f:seek("set", next_pos)
    if fmt_tag and data_pos then break end
  end

  if not (fmt_tag and data_pos and data_size and ch and ch >= 1 and sr and sr >= 8000) then
    f:close()
    return nil
  end
  if not ((fmt_tag == 1 and (bps == 16 or bps == 24 or bps == 32)) or (fmt_tag == 3 and bps == 32)) then
    f:close()
    return nil
  end

  local bytes_per_sample = bps / 8
  local block_align = bytes_per_sample * ch
  local total_frames = math.floor(data_size / block_align)
  if total_frames < N then
    f:close()
    return nil
  end

  local function read_frame(start_frame, n_frames)
    local byte_off = data_pos + start_frame * block_align
    f:seek("set", byte_off)
    local raw = f:read(n_frames * block_align)
    if not raw or #raw < n_frames * block_align then return nil, nil end
    local outL, outR = {}, {}
    local pos = 1
    if fmt_tag == 1 and bps == 16 then
      local scale = 1.0 / 32768.0
      for i = 1, n_frames do
        local s1 = string.unpack("<i2", raw, pos) * scale
        local s2 = (ch >= 2) and (string.unpack("<i2", raw, pos + 2) * scale) or s1
        outL[i] = s1
        outR[i] = s2
        pos = pos + block_align
      end
    elseif fmt_tag == 1 and bps == 24 then
      local scale = 1.0 / 8388608.0
      for i = 1, n_frames do
        local s1 = string.unpack("<i3", raw, pos) * scale
        local s2 = (ch >= 2) and (string.unpack("<i3", raw, pos + 3) * scale) or s1
        outL[i] = s1
        outR[i] = s2
        pos = pos + block_align
      end
    elseif fmt_tag == 1 and bps == 32 then
      local scale = 1.0 / 2147483648.0
      for i = 1, n_frames do
        local s1 = string.unpack("<i4", raw, pos) * scale
        local s2 = (ch >= 2) and (string.unpack("<i4", raw, pos + 4) * scale) or s1
        outL[i] = s1
        outR[i] = s2
        pos = pos + block_align
      end
    elseif fmt_tag == 3 and bps == 32 then
      for i = 1, n_frames do
        local s1 = string.unpack("<f", raw, pos)
        local s2 = (ch >= 2) and string.unpack("<f", raw, pos + 4) or s1
        outL[i] = s1
        outR[i] = s2
        pos = pos + block_align
      end
    end
    return outL, outR
  end

  return {
    sr = sr,
    total_frames = total_frames,
    read_frame = read_frame,
    close = function() f:close() end
  }
end

-- Fallback universale REAPER per MP3 / FLAC / AIFF / OGG / M4A / video audio.
-- REAPER legge i campioni solo da un take: serve una traccia temporanea muta in fondo al progetto,
-- tolta subito dopo l'analisi. Non resta nulla nel progetto e (vedi la fine dello script) nessun
-- punto di Undo; il progetto puo' pero' risultare "modificato" (asterisco nel titolo).
local function open_reaper_reader(path)
  local src = reaper.PCM_Source_CreateFromFile(path)
  if not src then return nil end
  local sr = reaper.GetMediaSourceSampleRate(src)
  if not sr or sr < 8000 then sr = 48000 end
  local len_sec, is_qn = reaper.GetMediaSourceLength(src)
  if is_qn then
    len_sec = reaper.TimeMap2_QNToTime(0, len_sec)
  end
  if not len_sec or len_sec <= 0 then
    reaper.PCM_Source_Destroy(src)
    return nil
  end
  local total_frames = math.floor(len_sec * sr)
  if total_frames < N then
    reaper.PCM_Source_Destroy(src)
    return nil
  end

  reaper.PreventUIRefresh(1)
  local track_idx = reaper.CountTracks(0)
  reaper.InsertTrackAtIndex(track_idx, false)
  local tr = reaper.GetTrack(0, track_idx)
  reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", 1)
  local item = reaper.AddMediaItemToTrack(tr)
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", 0.0)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", len_sec)
  local take = reaper.AddTakeToMediaItem(item)
  reaper.SetMediaItemTake_Source(take, src)
  local accessor = reaper.CreateTakeAudioAccessor(take)
  local buf = reaper.new_array(N * 2)

  local function read_frame(start_frame, n_frames)
    buf.clear()
    local t = start_frame / sr
    local rv = reaper.GetAudioAccessorSamples(accessor, sr, 2, t, n_frames, buf)
    if rv <= 0 then return nil, nil end
    local tbl = buf.table(1, n_frames * 2)
    local outL, outR = {}, {}
    for i = 1, n_frames do
      local k = (i - 1) * 2
      outL[i] = tbl[k + 1] or 0.0
      outR[i] = tbl[k + 2] or outL[i]
    end
    return outL, outR
  end

  local function close_fn()
    if accessor then reaper.DestroyAudioAccessor(accessor) end
    if tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") then
      reaper.DeleteTrack(tr)
    end
    reaper.PreventUIRefresh(-1)
  end

  return {
    sr = sr,
    total_frames = total_frames,
    read_frame = read_frame,
    close = close_fn
  }
end

local function analyze_file(path)
  local reader = open_wav_reader(path)
  if not reader then
    reader = open_reaper_reader(path)
  end
  if not reader then
    return nil, "Impossibile leggere il file audio (formato non supportato o durata inferiore a 0,2 s)."
  end

  local ok, result_or_err = pcall(function()
    local sr = reader.sr
    local total_frames = reader.total_frames
    local win, wsum2 = build_hann(N)
    local fft = make_fft(N)
    local psd_scale = 2.0 / (sr * wsum2) * 0.5
    local binw = sr / N

    -- Campiona fino a 64 finestre da 8192 campioni distribuite uniformemente lungo tutto il file
    local max_start = total_frames - N
    local step = math.max(HALF, math.floor(max_start / 64))
    local starts = {}
    if max_start <= 0 then
      starts[1] = 0
    else
      local s = 0
      while s <= max_start and #starts < 72 do
        starts[#starts + 1] = s
        s = s + step
      end
    end

    local avg = {}
    for k = 1, HALF - 1 do avg[k] = 0.0 end
    local valid_frames = 0

    local re, im = {}, {}
    for _, st in ipairs(starts) do
      local L, R = reader.read_frame(st, N)
      if L and R then
        for i = 1, N do
          local w = win[i]
          re[i] = L[i] * w
          im[i] = R[i] * w
        end
        fft(re, im)

        -- Trucco reale->complesso: FFT(L + jR) => |FFT(L)[k]|^2 + |FFT(R)[k]|^2 = 0.5*(|X[k]|^2 + |X[N-k]|^2)
        local tot = 0.0
        local cur = {}
        for k = 1, HALF - 1 do
          local kp = k + 1
          local kn = N - k + 1
          local p1 = re[kp] * re[kp] + im[kp] * im[kp]
          local p2 = re[kn] * re[kn] + im[kn] * im[kn]
          local pk = 0.5 * (p1 + p2)
          cur[k] = pk
          tot = tot + pk
        end
        tot = tot * psd_scale * binw
        if tot > SILENCE then
          valid_frames = valid_frames + 1
          for k = 1, HALF - 1 do
            avg[k] = avg[k] + cur[k] * psd_scale
          end
        end
      end
    end

    if valid_frames == 0 then
      error("Il file selezionato risulta silenzioso (sotto -80 dB).")
    end

    local inv_f = 1.0 / valid_frames
    for k = 1, HALF - 1 do avg[k] = avg[k] * inv_f end

    -- Stesso raggruppamento in 63 bande da 1/6 di ottava di ZP BrownSlope Prism (+4.5 dB/oct)
    local bands = {}
    for b = 0, NB - 1 do
      local fc = 1000.0 * (2.0 ^ ((b + KMIN) / 6.0))
      local lo = math.max(1, math.ceil(fc * (2.0 ^ (-1.0 / 12.0)) / binw))
      local hi = math.min(HALF - 1, math.ceil(fc * (2.0 ^ (1.0 / 12.0)) / binw) - 1)
      if hi < lo then
        lo = math.max(1, math.min(HALF - 1, math.floor(fc / binw + 0.5)))
        hi = lo
      end
      local s = 0.0
      local cnt = 0
      for k = lo, hi do
        s = s + avg[k]
        cnt = cnt + 1
      end
      local mean_p = s / math.max(cnt, 1)
      local db = 10.0 * (math.log(math.max(mean_p, TINY)) / math.log(10.0)) + 4.5 * (math.log(fc / 1000.0) / LOG2)
      bands[b + 1] = db
    end

    return { bands = bands, frames = valid_frames, sr = sr }
  end)

  reader.close()
  if not ok then
    return nil, tostring(result_or_err):gsub("^.-:%d+:%s*", "")
  end
  return result_or_err, nil
end

local function main()
  reaper.gmem_attach(GMEM_BUS)
  local target = (reaper.gmem_read(GMEM_REQ_TGT) >= 0.5) and 1 or 0
  local tgt_label = (target == 0) and "-18 LUFS" or "-24 LUFS"

  local last_dir = reaper.GetExtState("ZP_BrownSlope_Prism", "last_ref_dir") or ""
  local ok, path = reaper.GetUserFileNameForRead(
    last_dir,
    "ZP BrownSlope Prism - Carica file audio di riferimento (" .. tgt_label .. ")",
    ""
  )
  if not ok or not path or path == "" then return end

  local dir = path:match("^(.*)[/\\][^/\\]+$")
  if dir and dir ~= "" then
    reaper.SetExtState("ZP_BrownSlope_Prism", "last_ref_dir", dir, true)
  end

  local res, err = analyze_file(path)
  if not res then
    reaper.ShowMessageBox(
      "Impossibile caricare il riferimento:\n" .. tostring(err),
      "ZP BrownSlope Prism - Carica riferimento",
      0
    )
    return
  end

  for b = 0, NB - 1 do
    reaper.gmem_write(GMEM_BANDS + b, res.bands[b + 1])
  end
  reaper.gmem_write(GMEM_TGT, target)
  reaper.gmem_write(GMEM_MAGIC, MAGIC_VAL)
  local next_seq = math.floor(reaper.gmem_read(GMEM_SEQ) + 0.5) + 1
  reaper.gmem_write(GMEM_SEQ, next_seq)

  local fname = path:match("([^/\\]+)$") or path
  reaper.SetExtState("ZP_BrownSlope_Prism", "last_ref_file", fname, true)
end

main()
-- Uno script che termina chiamando defer non crea il punto di Undo automatico
-- ("ReaScript: Run") per la traccia temporanea del lettore non WAV.
reaper.defer(function() end)
