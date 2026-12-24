#!/bin/bash
# Collaudo a secco di tutte le finestre, in italiano e in inglese (REAPER finto: fumo_finestre.lua),
# con il mouse che passa su tutta la finestra, e una terza volta (italiano) con due progetti aperti e un
# cambio di scheda a meta': nessun dato del progetto di prima deve finire nel nuovo.
# Non tocca il REAPER vero. Lancio dalla radice del repo:
#   bash gobbo_ricerca_battuta/test/fumo_tutte.sh
cd "$(dirname "$0")/../../ZP Studio Suite" || exit 1
export ZP_FUMO_RES="${TMPDIR:-/tmp}/zp_fumo_res"
mkdir -p "$ZP_FUMO_RES/KeyMaps"
fail=0
for s in 02_Gobbo_Verticale 03_Gobbo_Orizzontale 04_Crea_Marker_Item 07_Note_Personaggio 13_Info_Item_SRT \
  17_Crea_Regioni_Export_da_Item_Nominati 18_Project_Viewer 19_Report_Minuti_Voce 20_Importa_Cartelle_Video_Mixdown \
  22_Pulisci_Code_Silenzi_e_Separa_Item 23_ZP_Chain_Builder 24_ZP_Probe_Guard 25_ZP_SOLO_Recorder 29_ZP_Trascrizione \
  30_ZP_SRT 31_SRT_da_Marker_Audio 33_Benvenuto_Controllo_Installazione 34_ZP_Set_Comandi 35_ZP_Colori 36_ZP_Montaggio_Parlato 43_ZP_Strumenti \
  01_Importa_Video_SRT 05_Aggiorna_SRT_Video 08_Esporta_SRT 37_ZP_Consolidate 39_ZP_Telemetry_Engine 41_ZP_DeBreath \
  42_ZP_Monitor_Tally 45_ZP_XML_Sidecar 47_ZP_Spazia_Item render_copy/ZP_RenderCopy remote/ZP_Remote_Crea_Pacchetto; do
  for l in it en schede; do
    lang=$l; schede=0
    [ "$l" = schede ] && { lang=it; schede=1; }
    out=$(ZP_FUMO_SCHEDE=$schede perl -e 'alarm 30; exec @ARGV' lua ../gobbo_ricerca_battuta/test/fumo_finestre.lua "$lang" "$s.lua" 120 2>/dev/null)
    rc=$?
    if [ $rc -ne 0 ]; then echo "${out:-TIMEOUT $l $s}" | head -6; fail=1; fi
  done
done
[ $fail = 0 ] && echo "FINESTRE: TUTTE OK (it + en + cambio scheda)" || echo "FINESTRE: CI SONO ERRORI (sopra)"
exit $fail
