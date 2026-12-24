# Audit ZP Suite 2.7.0 — 2026-12-16

Audit in sola lettura del ramo `release/2.7.0` (commit `bc6c22b`, candidata non pubblicata).
Nessun file del plugin modificato durante l'audit, nessun commit.

**Aggiornamento stesso giorno:** su richiesta di Paolo sono stati corretti i difetti **1, 2 e 3** (vedi stato in fondo).

## Cosa è stato verificato

- `gobbo_ricerca_battuta/test/run_all.sh`: **TUTTO OK** (156 file Lua, 36 test di logica, JSFX parentesi/funzioni/maiuscole, langpack, SOLO Web).
  `reapack-index --check` non eseguito: lo strumento non è installato su questo Mac.
- Versioni ReaPack: tutti i pacchetti cambiati rispetto a `v2.6.9` hanno `@version` aumentata; nuovi pacchetti con versione propria.
- `@provides` del metapacchetto: tutti i file esistono; i nuovi 40/43 e le icone 41/42/43 ci sono.
- Ancore degli help aperti dagli script (`open_help`): tutte presenti in IT e EN.
- Riferimenti a funzioni di moduli (`ENG.`, `UI.`, `MONT.`, `DB.`): tutti definiti.
- Variabili globali lette ma mai definite (scansione `luac -l` su tutti gli script).
- Repo contro REAPER installato (`sincronizza_reaper.sh --prova`): 457 file identici, 0 da aggiornare.
- Lettura del DSP dei JSFX nuovi (Phase & Time Align, M-S Phase Matrix, De-Breath Live, Reverb TSAR) e del CPY|PST.

## Difetti trovati

### ALTA

**1. ZP SRT — il pulsante "⇄ Unisci #n + #n+1" va in errore**
`ZP Studio Suite/ZP_SRT_Engine.lua:2552` — `M.merge_two_items` chiama `merge_item_group(...)`, che non esiste
(esiste solo `merge_item_group_in_place`, riga 2463). Clic → conferma → errore Lua
"attempt to call a nil value (global 'merge_item_group')", la finestra 30 si chiude e restano aperti
`Undo_BeginBlock` e `PreventUIRefresh(1)`. Codice nuovo della 2.7.0, non coperto da test.
Correzione probabile: `local ok, merged = merge_item_group_in_place({ item_a, item_b })`.

**2. ZP Phase & Time Align 1.0.1 — la rotazione di fase quasi non agisce**
`ZP Master/ZP Phase & Time Align.jsfx:150` — il coefficiente all-pass è
`ap_a = (1 - t_piv*t_tan) / (1 + t_piv*t_tan)`, mentre il commento due righe sopra indica quello giusto
`(t_piv - t_tan) / (t_piv + t_tan)`. Verifica numerica a 48 kHz, pivot 400 Hz:

| Manopola | Fase al pivot (codice) | Fase al pivot (formula corretta) |
|---|---|---|
| 45° | −0,03° | −45° |
| 90° | −0,08° | −90° |
| 135° | −0,19° | −135° |

Restano funzionanti solo 0°/180°/360° (casi speciali senza filtro) e il micro-delay.
Il plugin si vende proprio sull'allineamento di fase: da correggere prima di pubblicare.

### MEDIA

**3. ZP Monitor Tally 1.1.0 — nomi dei profili altoparlante sbagliati**
`ZP Studio Suite/42_ZP_Monitor_Tally.lua:56` usa `{FLAT, SOFFITTO, PHONE, AUTO}`, ma in
`ZP Audition Noise Monitor.jsfx` (slider6) l'ordine è `Studio Flat, Auto / Furgone, Soffitto / Ufficio, Cuffiette Open`.
La spia mostra "SOFFITTO" quando è attivo Auto, "PHONE" per Soffitto e "AUTO" per le Cuffiette.
Anche `@about` cita "Smartphone", profilo che non esiste più.

**4. CPY|PST (Master Pro 2.53, BUS Chain 1.3.9) — gli slider oltre il 64 non vengono notificati**
`ZP Master/ZP Master Pro.jsfx:4805`, `ZP Voce/ZP BUS Chain.jsfx:6558` — dopo l'incolla si usa
`sliderchange(-1); slider_automate(-1)`, che con la maschera copre solo gli slider 1–64.
Master Pro ha 74 slider (65–74 = navigator e tutto il profilo TRANSPARENT), BUS Chain 83
(65–83 = ANA, Routing, invii paralleli, caratteri). Il valore cambia in memoria ma REAPER non lo registra
(undo, automazione, parametri host). Le stesse funzioni `set_ui_slider` dei due plugin gestiscono già
correttamente `>64`: basta riusarle nel ciclo di incolla.
Inoltre l'incolla copia anche stato di interfaccia o di misura dell'altra istanza: in Master Pro
`slider32/33` (calibrazione Auto dB), `slider65/66` (navigator, che il codice stesso dice di non far passare da `@slider`);
in BUS Chain `slider47` (pagina JSFX) e `slider53` (maschera blocchi GUI).

**5. ZP De-Breath Live 1.0.0 — il detector è più semplice di quanto dichiarato**
`ZP Voce/ZP De-Breath Live.jsfx:172-175` — `@about` parla di "doppio detector spettrale con auto-tracking del
livello vocale", ma `speech_ref_db` viene solo assegnato e mai usato: la decisione è un gate di livello con soglia fissa
più 3,5 dB se il rapporto fruscio/corpo supera 0,45. Effetti: un respiro sopra soglia passa come voce; le code
sibilanti (s, f, sc), che hanno alto rapporto fruscio, ricevono la soglia più alta e rischiano di essere abbassate
come respiri. In più la tenuta dopo fine parola vale `max(22 ms, 0,35·Smooth)` ma l'audio è ritardato di 15 ms:
in uscita restano solo 7–15 ms di protezione della coda.

**6. Gobbo Verticale — `current_theme` non esiste**
`ZP Studio Suite/02_Gobbo_Verticale.lua:5576` — il colore delle righe "copione originale" sotto le battute modificate
controlla `current_theme == 2`, variabile mai definita (il tema è `theme_mode` = "dark"/"medium"/"light").
Si usa sempre il grigio 0.56: sul tema chiaro il testo originale ha poco contrasto.

### BASSA

**7. Gobbo Orizzontale — `GetItemTrack` senza `reaper.`**
`ZP Studio Suite/03_Gobbo_Orizzontale.lua:386` — `GetItemTrack and GetItemTrack(item)` è sempre nil:
il ripiego "colore della traccia" per item senza colore non scatta mai (serve `reaper.GetMediaItem_Track`).

**8. De-Breath (41) su Windows — esito della trascrizione sempre "0"**
`ZP Studio Suite/41_ZP_DeBreath.lua:1333` — `echo %ERRORLEVEL%` dentro `cmd /c "..."` viene espanso
quando cmd legge la riga, prima di eseguire `zp-speech`: il file `done` riceve sempre il codice precedente.
Windows è già dichiarato sperimentale.

**9. M-S Phase Matrix 1.0.0 — scatto all'accensione del Vocal Cut**
`ZP Master/ZP M-S Phase Matrix.jsfx:211-217` — i filtri LR4 lavorano solo quando `sm_vcut > 0.0001`: a ogni
accensione ripartono con stato vecchio e il Mid passa di colpo da segnale diretto a segnale filtrato (che è un
all-pass, non identico). Possibile click. Tenere i filtri sempre in calcolo o fare crossfade.
Anche la banda bassa non passa dall'all-pass del secondo crossover: il commento "somma coerente di fase" non è esatto
(effetto trascurabile con 80 Hz / 6,5 kHz).

**10. Zona gmem del CPY|PST non documentata**
`gmem[60000..60084]` (Magic Voice LAB, Spoken Finish Pro, BUS Chain, Master Pro) non è in `docs/SHARED_BUS_V3.md`
e cade dentro l'intervallo `4032..8378476` dichiarato per il Carver. Con l'indirizzamento legacy del Cue Navigator
(`4096 + (traccia+2)·4096 + fx·72`) si sovrappone solo per un Carver sulla traccia 12 in posizione FX ≥ 37:
caso quasi impossibile, ma la mappa va aggiornata. Anche `3684..3700` (Audition Noise / Tally A/B) e
`3690..3694` (De-Breath Live → 41) mancano dalla tabella.

**11. Toolbar di riserva superata ma ancora distribuita**
`ZP Studio Suite/toolbar/ZP_StudioSuite.ReaperMenu` (in `@provides`, citata in `help/index.html:752`) ha 15 pulsanti
con icone vecchie `ZP_tb_*`, ID `_RS…` di questo Mac e senza 37/41/43; la toolbar vera (32) ne ha 21.
Chi la importa ottiene pulsanti vuoti o vecchi.

**12. Calcolo per campione evitabile**
Phase & Time Align, M-S Phase Matrix e De-Breath Live calcolano `lin2db` (log) e `sqrt` dei meter a ogni campione
e `update_dsp()` a ogni blocco. Funziona, ma costa CPU senza motivo: spostare in `@block`/`@gfx`.

### Installazione locale (non nel repo)

**Correzione (2026-12-16): non sono copie vecchie ma rimandi a `ZP Voce/`; Ctrl+\\ passa dal rimando di Riallinea. Non vanno cancellati.** In `REAPER/Scripts/ZP Suite/` (radice) restano tre file del 5 ottobre senza `@version`:
`ZP Harmonic Space Carver Cue Navigator.lua`, `ZP HSC - Mostra tracce voce.lua`, `ZP HSC Cue - Riallinea.lua`.
Le ultime due sono ancora registrate nell'Action List (`reaper-kb.ini` righe 9112–9113): una scorciatoia legata a
quegli ID avvia il codice vecchio. Il `__startup.lua` punta correttamente alla copia in `ZP Voce/`.

### Note sugli strumenti di verifica

- `luac` locale è Lua 5.5, REAPER usa Lua 5.4: nessun costrutto solo-5.5 trovato, ma il controllo sintattico non
  è identico a quello di REAPER.
- `run_all.sh` non scopre funzioni locali chiamate ma mai definite (difetti 1, 6, 7): conviene aggiungere la
  scansione delle globali lette e mai scritte (`luac -l`, istruzioni `GETTABUP _ENV`).

## Stato correzioni (2026-12-16)

| # | Difetto | Stato |
|---|---|---|
| 1 | ZP SRT «⇄ Unisci» | **Corretto**: `merge_item_group_in_place` in `pcall`; test 6b in `test_zp_srt_engine.lua` |
| 2 | Phase & Time Align, coefficiente all-pass | **Corretto**: fase al pivot esatta a 44,1-192 kHz, pivot 60-4000 Hz; limite ±0.999999 |
| 3 | Monitor Tally, nomi profili | **Corretto**: FLAT, AUTO/FURG, SOFFITTO, CUFFIETTE; @about e help IT/EN allineati |
| 4 | PST Master Pro / BUS Chain | **Corretto**: slider >64 notificati, stato di finestra/misura escluso, preset Brown non ricaricato sopra i valori incollati. Poi esteso: gli appunti copiano anche lo stato non-slider che cambia il suono (BUS Chain 33 valori, Master Pro 5) |
| 13 | BUS Chain: preset Brown alla riapertura | **Corretto**: salvati in @serialize con marcatore (vecchi progetti invariati fino al nuovo salvataggio). Era: i valori interni del preset Brown (non slider, non in @serialize) tornano ai default di @init alla riapertura del progetto |
| 5 | De-Breath Live | **Corretto**: coda parola compensata sul lookahead, lookahead ricalcolato al cambio sample rate, descrizione allineata al detector reale (auto-tracking non implementato, tolto dal testo) |
| 6 | Gobbo Verticale `current_theme` | **Corretto** (era silenzioso: colore del testo originale sempre uguale) |
| 7 | Gobbo Orizzontale `GetItemTrack` | **Corretto** (era silenzioso: colore traccia mai usato) |
| 8 | 41 DeBreath, esito su Windows | **Corretto**: `&& / ||` al posto di `%ERRORLEVEL%`; da provare su Windows |
| 9 | M-S Phase Matrix | **Corretto**: niente click (filtri sempre attivi + dissolvenza), somma esatta (passa-tutto sulla banda bassa), passa-basso non piu' limitato a 100 Hz (+1,3 dB a 80 Hz); da ascoltare |
| 10 | Mappa gmem | **Corretto**: `SHARED_BUS_V3.md` §8 e §9 |
| 11 | Template toolbar superato | **Corretto**: tolto dal pacchetto, rimandi alla 32 |
| 12 | Calcoli ripetuti | **Corretto**: coefficienti solo al cambio slider, meter in @block |

`run_all.sh` TUTTO OK. Sincronizzato in REAPER, hash identici. Backup e snapshot con SHA-256 in
`Archivio_Storico_ZP/ZP Suite/2026-12-16_Audit_2.7.0_Fix/`. Da provare in REAPER.

Collaudo in REAPER (Paolo, 2026-12-16): BUS Chain CPY|PST esteso e Brown alla riapertura del progetto OK.

Aggiunta su richiesta (2026-12-16): AUTO VOCE in De-Breath Live (soglia relativa al livello della voce, slider9). Simulazione offline: stessa resa a livelli di registrazione diversi; da collaudare all'ascolto.
