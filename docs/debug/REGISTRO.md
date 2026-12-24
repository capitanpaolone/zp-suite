# Registro dei debug ZP Suite

Metodo: [PROCEDURA_DEBUG.md](PROCEDURA_DEBUG.md). Ogni debug nuovo parte dalla **base** dell'ultima riga e ricontrolla i **difetti aperti**.

## Debug fatti

| Data | Versione | Base | Esaminato | Correzioni | Difetti (A/M/B/doc/nota) | Rapporto |
|---|---|---|---|---|---|---|
| 2026-11-09 | 2.6.6 → 2.6.7 | `v2.6.6` | candidata 2.6.7 | — | solo confronto | [AUDIT_PLUGIN_REAPER_2026-11-09](../AUDIT_PLUGIN_REAPER_2026-11-09.md) |
| 2026-12-16 | 2.7.0 | `v2.6.9` | `bc6c22b` | `6d39fe8`, poi confluito in `e721676` | 2/4/6/–/– più il n. 13 trovato dopo | [AUDIT_2.7.0_2026-12-16](../AUDIT_2.7.0_2026-12-16.md) |
| 2026-12-18 | 2.7.0 | `e721676` | `82c8eac` | **non ancora in un commit** | 2/4/6/1/1 | [2026-12-18_debug_2.7.0](2026-12-18_debug_2.7.0.md) |
| 2026-12-18 | 2.7.0 collaudo | `v2.6.9` | `82c8eac` + correzioni | pacchetto Windows (`d803b924…`) | 1/2/1/–/2 oss. (C270-01…04) | [sezione 7](2026-12-18_debug_2.7.0.md#7-collaudo-indipendente-1812-pomeriggio) |
| 2026-12-24 | 2.7.0 pre-release | `v2.6.9` | pre-squash `release/2.7.0` | rilasciata in `v2.7.0` | 0/0/0/–/– | Preflight finale: `run_all.sh` TUTTO OK (168 Lua, 69 JSFX), `fumo_tutte.sh` OK, `prova_installazione.sh` 138 pacchetti / 0 errori; pronti merge e tag `v2.7.0` |

**Base del prossimo debug:** il commit che conterrà le correzioni del 18/12. Finché non esiste, usare `82c8eac` e
considerare già esaminati i 16 file dell'archivio `final_correzioni`.

## Difetti aperti

| Dal | # | Gravità | Dove | Difetto | Cosa serve |
|---|---|---|---|---|---|
| 2026-12-18 | 8 | BASSA | 45 XML Sidecar (Windows) | Senza js_ReaScriptAPI la cartella si sceglie selezionando un file al suo interno | Decidere: chiedere js_ReaScriptAPI, oppure un campo di testo per il percorso |
| 2026-12-18 | 9 | BASSA | 44 Carica Riferimento | Con file non WAV il progetto può risultare modificato (traccia temporanea) | Nessuna API REAPER per leggere un file senza traccia; eventualmente decodifica con ffmpeg |
| 2026-12-18 | 11 | BASSA | 20 Importa Cartelle | `dir_exists` usa `test -d` (non esiste su Windows; oggi chiamato solo su Mac). Lane del righello fisse 0/1 | Rendere `dir_exists` multipiattaforma; scegliere le lane per nome |
| 2026-12-18 | C270-01…04 | ALTA/MEDIA/BASSA | Installatore Windows | Parentesi nei testi e nei percorsi chiudono i blocchi; backup fallito non ferma; nessun ripristino | **Corretti nel pacchetto, da provare su Windows** (istruzioni nel LEGGIMI) |
| 2026-12-18 | O-1 | NOTA | Unified Chain, BUS Chain | Render non identici bit per bit nella stessa sessione (−84 dBFS), anche nella 2.6.9 | Capire la causa (Shared Bus?) prima di usare i confronti senza tolleranza |
| 2026-12-18 | 12 | NOTA | 46 Glue Across Lanes | Deseleziona gli item fuori dalla selezione temporale; dopo un errore il file incollato resta su disco | Valutare con Paolo |

## Da verificare a mano (ancora da spuntare)

Riportate dal rapporto del 18/12, sezione 5:
- REAPER (Mac): 45, 34/35/37 e 44; Gobbo 02/03 (F1 nel campo di ricerca e nella modifica in linea non scrive nulla);
  cambio di scheda con la finestra aperta in 18, 20, 36, 02, 23 e 08 (difetto 14; 17 e 25 provati nel collaudo);
  46 con più tracce: Conferma, Annulla e poi Annulla di REAPER.
- Windows: installatore (due volte, ripristino con SHA-256, backup forzato a fallire, cartella con parentesi), 45, 20, 41, 46.
- Ascolto: Unified Chain e BUS Chain.

Il 16/12 erano state lasciate da provare anche:
- 41 De-Breath su Windows (esito della trascrizione);
- l'ascolto di M-S Phase Matrix.
