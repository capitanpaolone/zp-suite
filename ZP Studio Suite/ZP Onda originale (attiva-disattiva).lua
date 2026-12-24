-- @description ZP Onda originale (attiva-disattiva)
-- @version 1.0
-- @author ZP Suite by Paolo Balestri
-- @license GPL-3.0-or-later
-- @about
--   Passa la forma d'onda degli item fra ORIGINALE (l'audio intero, con sopra la linea degli envelope che
--   dice dove e quanto si abbassa) e SCALATA dagli envelope (mostra il volume risultante).
--   E' la preferenza di REAPER "Scale peaks by pre-fx volume/pan and per-take envelopes"
--   (Preferenze > Aspetto > Picchi/Forme d'onda): vale per tutta REAPER e non cambia l'audio.
--   Pulsante acceso = onda originale. Da mettere su un tasto o in una toolbar. Serve l'estensione SWS.
--   EN. Toggles REAPER's "Scale peaks by pre-fx volume/pan and per-take envelopes": lit = original waveform.

-- ZP Suite by Paolo Balestri. Stessa logica del pulsante "ONDA" di 41 ZP De-Breath:
-- bit 512 di "peaksedges" in reaper.ini: 0 = picchi scalati dagli envelope, 512 = onda originale.

local r = reaper
local VAR, BIT = "peaksedges", 512
local _, _, section, cmd = r.get_action_context()

if not (r.SNM_GetIntConfigVar and r.SNM_SetIntConfigVar) then
  r.MB("Serve l'estensione SWS.\n\nA mano: Preferenze > Aspetto > Picchi/Forme d'onda,\n" ..
    "\"Scala i picchi in base al volume/pan pre-FX e agli inviluppi del take\".", "ZP Onda originale", 0)
  return
end

local v = math.floor(r.SNM_GetIntConfigVar(VAR, -1))
if v < 0 then return end
local original = (v & BIT) == 0            -- stato dopo il cambio
r.SNM_SetIntConfigVar(VAR, original and (v | BIT) or (v & ~BIT))
r.SetToggleCommandState(section, cmd, original and 1 or 0)
r.RefreshToolbar2(section, cmd)
r.UpdateArrange()
