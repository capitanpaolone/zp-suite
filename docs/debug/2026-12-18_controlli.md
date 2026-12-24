# Controlli automatici di debug — 2026-12-18

Ramo `release/2.7.0`, HEAD `82c8eac` + modifiche non committate, base `e721676`.
Generato da `tools/debug_controlli.py` (fase 1 di `docs/debug/PROCEDURA_DEBUG.md`). Ogni ATTENZIONE va spiegata nel rapporto.

## 1. File cambiati e fascia di rischio proposta

Base `e721676` → worktree attuale. 58 files changed, 5960 insertions(+), 1375 deletions(-).

| Stato | Fascia | File |
|---|---|---|
| modificato | C | `AGENTS.md` |
| modificato | C | `CHANGELOG.md` |
| modificato | C | `README.it.md` |
| modificato | C | `README.md` |
| modificato | A/B (JSFX: DSP o grafica?) | `ZP Lab/ZP BrownSlope Dynamic Guard.jsfx` |
| modificato | A/B (JSFX: DSP o grafica?) | `ZP Misura/ZP BrownSlope Prism.jsfx` |
| modificato | B | `ZP Studio Suite/00_Apri_Help_ZP_Studio_Suite.lua` |
| modificato | B | `ZP Studio Suite/02_Gobbo_Verticale.lua` |
| modificato | B | `ZP Studio Suite/03_Gobbo_Orizzontale.lua` |
| modificato | B | `ZP Studio Suite/08_Esporta_SRT.lua` |
| modificato | B | `ZP Studio Suite/17_Crea_Regioni_Export_da_Item_Nominati.lua` |
| modificato | B | `ZP Studio Suite/18_Project_Viewer.lua` |
| modificato | B | `ZP Studio Suite/20_Importa_Cartelle_Video_Mixdown.lua` |
| modificato | B | `ZP Studio Suite/23_ZP_Chain_Builder.lua` |
| modificato | B | `ZP Studio Suite/25_ZP_SOLO_Recorder.lua` |
| modificato | B | `ZP Studio Suite/29_ZP_Trascrizione.lua` |
| modificato | B | `ZP Studio Suite/30_ZP_SRT.lua` |
| modificato | A (installatore) | `ZP Studio Suite/32_Installa_Toolbar_ZP.lua` |
| modificato | B | `ZP Studio Suite/34_ZP_Set_Comandi.lua` |
| modificato | B | `ZP Studio Suite/35_ZP_Colori.lua` |
| modificato | B | `ZP Studio Suite/36_ZP_Montaggio_Parlato.lua` |
| modificato | B | `ZP Studio Suite/37_ZP_Consolidate.lua` |
| modificato | B | `ZP Studio Suite/39_ZP_Telemetry_Engine.lua` |
| modificato | B | `ZP Studio Suite/43_ZP_Strumenti.lua` |
| nuovo | A (nuovo) | `ZP Studio Suite/44_ZP_Prism_Carica_Riferimento.lua` |
| nuovo | A (nuovo) | `ZP Studio Suite/45_ZP_XML_Sidecar.lua` |
| nuovo | A (nuovo) | `ZP Studio Suite/46_ZP_Glue_Across_Lanes.lua` |
| modificato | C | `ZP Studio Suite/README.txt` |
| modificato | B (modulo comune) | `ZP Studio Suite/ZP_Editor_Copione.lua` |
| modificato | B (modulo comune) | `ZP Studio Suite/ZP_GfxScale.lua` |
| modificato | B (modulo comune) | `ZP Studio Suite/ZP_UI.lua` |
| modificato | C | `ZP Studio Suite/help/en/index.html` |
| modificato | C | `ZP Studio Suite/help/en/lab.html` |
| modificato | C | `ZP Studio Suite/help/en/toolbar.html` |
| modificato | C | `ZP Studio Suite/help/index.html` |
| modificato | C | `ZP Studio Suite/help/lab.html` |
| modificato | C | `ZP Studio Suite/help/toolbar.html` |
| nuovo | C | `ZP Studio Suite/icons/200/ZP_tbB_45_XML_Sidecar.png` |
| nuovo | C | `ZP Studio Suite/icons/200/ZP_tbB_46_Glue_Across_Lanes.png` |
| nuovo | C | `ZP Studio Suite/icons/ZP_tbB_45_XML_Sidecar.png` |
| nuovo | C | `ZP Studio Suite/icons/ZP_tbB_46_Glue_Across_Lanes.png` |
| modificato | C | `ZP Studio Suite/lang/en.txt` |
| modificato | B (modulo comune) | `ZP Studio Suite/render_copy/ZP_RenderCopy.lua` |
| modificato | B (template) | `ZP Studio Suite/templates/ZP_Setup_Mix_Spot_8LUFS.RPP` |
| modificato | B (template) | `ZP Studio Suite/templates/ZP_Setup_VoiceOver_18LUFS.RPP` |
| modificato | A/B (JSFX: DSP o grafica?) | `ZP Voce/ZP BUS Chain.jsfx` |
| modificato | B | `ZP Voce/ZP Harmonic Space Carver Cue Navigator.lua` |
| modificato | A/B (JSFX: DSP o grafica?) | `ZP Voce/ZP Voiceover Unified Chain.jsfx` |
| nuovo | C | `docs/PROVENIENZA_2.7.0.md` |
| non tracciato | C | `docs/debug/` |
| modificato | C | `gobbo_ricerca_battuta/strumenti/genera_icone_toolbar_B.py` |
| modificato | C | `gobbo_ricerca_battuta/strumenti/genera_tabella_toolbar.py` |
| modificato | B | `gobbo_ricerca_battuta/test/fumo_finestre.lua` |
| modificato | A (installatore) | `gobbo_ricerca_battuta/test/fumo_tutte.sh` |
| modificato | B | `gobbo_ricerca_battuta/test/test_gfx_scale.lua` |
| nuovo | A (nuovo) | `gobbo_ricerca_battuta/test/test_glue_across_lanes.lua` |
| non tracciato | A (nuovo) | `gobbo_ricerca_battuta/test/test_gobbo_tasti.lua` |
| modificato | A (installatore) | `gobbo_ricerca_battuta/test/test_installa_toolbar.lua` |
| nuovo | A (nuovo) | `gobbo_ricerca_battuta/test/test_xml_sidecar.lua` |
| nuovo | A (nuovo) | `gobbo_ricerca_battuta/test/test_zp_strumenti.lua` |
| non tracciato | C | `tools/debug_controlli.py` |

## 2. Test automatici

- `run_all.sh`: TUTTO OK
- `fumo_tutte.sh`: FINESTRE: TUTTE OK (it + en + cambio scheda)

## 3. Finestre fuori dalla prova di avvio (`fumo_tutte.sh`)

- tutte coperte

## 4. Lua: schemi di errore già incontrati

File esaminati: 26 (solo i cambiati; --tutto per tutto il repo).

- **INFO** `ZP Studio Suite/00_Apri_Help_ZP_Studio_Suite.lua` comandi di sistema alle righe 430, 434 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/02_Gobbo_Verticale.lua` comandi di sistema alle righe 4358, 4360 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/02_Gobbo_Verticale.lua` Undo_Begin/End 17/18, PreventUIRefresh +1/−1 0/0: controllare i percorsi di errore
- **INFO** `ZP Studio Suite/02_Gobbo_Verticale.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/03_Gobbo_Orizzontale.lua` Undo_Begin/End 4/5, PreventUIRefresh +1/−1 0/0: controllare i percorsi di errore
- **INFO** `ZP Studio Suite/08_Esporta_SRT.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/17_Crea_Regioni_Export_da_Item_Nominati.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/18_Project_Viewer.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/20_Importa_Cartelle_Video_Mixdown.lua` comandi di sistema alle righe 615, 665, 809, 811 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/20_Importa_Cartelle_Video_Mixdown.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/23_ZP_Chain_Builder.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/25_ZP_SOLO_Recorder.lua` comandi di sistema alle righe 1687, 1689 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/25_ZP_SOLO_Recorder.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/29_ZP_Trascrizione.lua` comandi di sistema alle righe 598 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/30_ZP_SRT.lua` comandi di sistema alle righe 1809, 1811 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/34_ZP_Set_Comandi.lua` comandi di sistema alle righe 380, 530, 531, 536, 537 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/36_ZP_Montaggio_Parlato.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?
- **INFO** `ZP Studio Suite/37_ZP_Consolidate.lua` Undo_Begin/End 2/3, PreventUIRefresh +1/−1 1/1: controllare i percorsi di errore
- **INFO** `ZP Studio Suite/45_ZP_XML_Sidecar.lua` comandi di sistema alle righe 448, 473, 476, 478 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/ZP_UI.lua` comandi di sistema alle righe 291, 293 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Studio Suite/render_copy/ZP_RenderCopy.lua` comandi di sistema alle righe 708, 710 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Voce/ZP Harmonic Space Carver Cue Navigator.lua` comandi di sistema alle righe 437 (il file controlla il sistema operativo): provarli su Windows se toccati
- **INFO** `ZP Voce/ZP Harmonic Space Carver Cue Navigator.lua` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?

## 5. Variabili globali lette ma mai assegnate (solo Lua cambiati)

- nessuna

## 6. JSFX: slider, versioni, notifiche oltre il 64

**ZP BrownSlope Dynamic Guard.jsfx**
- versione: base 0.5.3-assist-dev → attuale 0.6.0-assist-dev; pubblicata 0.5.2-assist-dev

**ZP BrownSlope Prism.jsfx**
- versione: base 1.2.1 → attuale 1.3.1; pubblicata 1.2

**ZP BUS Chain.jsfx**
- slider aggiunti: slider84
- versione: base 1.3.9 → attuale 1.3.9; pubblicata 1.3.7

**ZP Voiceover Unified Chain.jsfx**
- slider aggiunti: slider67, slider68, slider69, slider70, slider71, slider72, slider73
- versione: base 4.1.11 → attuale 4.2.0; pubblicata 4.1.10

## 7. Script con `@version` propria

- `ZP Studio Suite/00_Apri_Help_ZP_Studio_Suite.lua`: base 2.7.0 → attuale 2.7.0; pubblicata 2.6.9.1
- `ZP Studio Suite/36_ZP_Montaggio_Parlato.lua`: base 0.2.2 → attuale 0.2.2; pubblicata 0.2.1
- `ZP Voce/ZP Harmonic Space Carver Cue Navigator.lua`: base 1.18 → attuale 1.18; pubblicata 1.17

## 8. Script nuovi: @provides e help

- `44_ZP_Prism_Carica_Riferimento.lua`: @provides, help IT e EN presenti
- `45_ZP_XML_Sidecar.lua`: @provides, help IT e EN presenti
- `46_ZP_Glue_Across_Lanes.lua`: @provides, help IT e EN presenti

## 9. Template di progetto: plugin citati

- 2 template, tutti i plugin citati esistono

## 10. Installatori

- `.bat` nel repo: 0; pacchetto esterno: /Volumes/DiscoM28T/Progetti e siti web/ZP/ZP-Suite-2.7.0-Beta-Windows-2026-12-18

## 11. Repo contro REAPER installato

- **INFO** REAPER diverso dal repo: Aggiornati: 10   Nuovi: 0   Già uguali: 457   Errori: 0

## Riepilogo

- ATTENZIONE: 0
- INFO: 24
