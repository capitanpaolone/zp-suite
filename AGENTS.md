# ZP Suite — memoria operativa agenti

Aggiornata: 2026-09-09

## Percorsi e vincoli

- Percorso risorse REAPER corrente: `/Users/paolob/Library/Application Support/REAPER`.
- Non usare il vecchio percorso `Reaper26` salvo richiesta esplicita per installazioni legacy.
- Per i file JSFX preservare ordine delle sezioni, indici degli slider pubblici e compatibilità con progetti REAPER esistenti.
- Non eseguire commit o push senza richiesta esplicita.
- **Versioni, sincronizzazione, pubblicazione e prodotti in beta:** regola di Paolo (2026-10-18) in
  `gobbo_ricerca_battuta/ANTI_REGRESSIONE.md`, sezione «Versioni, sincronizzazione e pubblicazione». Leggerla prima di
  toccare versioni o pubblicare. Elenco dei prodotti non conclusi: `docs/IN_MATURAZIONE.md`. Se non si riesce a
  sincronizzare, dirlo nella prima riga del messaggio finale.
- Archivio storico di sicurezza obbligatorio: `/Volumes/DISCO LACIE/Archivio_Storico_ZP`.
- Dopo ogni fase significativa, prima di interventi rischiosi e prima di sostituire una baseline funzionante, conservare nell'archivio una copia identificabile tramite data/fase e SHA-256.
- Preferire un report Markdown con stato consolidato, risultati, hash, percorsi e istruzioni di ricostruzione quando non serve duplicare il plugin.
- Quando il plugin cambia realmente, conservare anche uno snapshot immutabile del `.jsfx`; non sovrascrivere né eliminare snapshot precedenti validi.
- Non scartare lavoro funzionante per rifacimenti estetici o sperimentali. Ripartire dall'ultima baseline verificata salvo errori grossolani dimostrati.

## ZP Stagekeeper Dialogue Director

File principale:

`ZP Voce/ZP Stagekeeper Dialogue Director.jsfx`

Stato corrente: versione sorgente `2.5.0`, con rifacimento DSP della Dominance Engine (fader smoothing in dB, Softness continua, timing asimmetrico corretto).

Decisioni implementate:

- Il monitor operativo è lo slider 34: `MIX | CHECK L | CHECK R`.
- `MIX` è lo stato iniziale e fail-safe.
- `CHECK L/R` duplica sulle due uscite il relativo canale dopo `gate_l/gate_r`; Master e limiter restano a valle.
- Entrambi gli ingressi continuano a pilotare la dominance durante CHECK: Gate Off permette il confronto integro, Gate On fa ascoltare quando e quanto il canale selezionato viene attenuato dall'altro microfono.
- Gli slider 31 e 32 sono mantenuti agli stessi indici come legacy, ma vengono neutralizzati e non pilotano più l'audio.
- [STATO STORICO — SUPERATO dalla Fase A del 2026-09-09, vedi "STATO CORRENTE CONSOLIDATO" in fondo al file] Il formato storico dei preset era di 33 celle per slot e i preset applicativi salvavano/caricavano soltanto gli slider audio 1–30 (le vecchie celle 31/32 venivano ignorate e azzerate in salvataggio). Dalla Fase A: `preset_size`=32, `num_preset_sliders`=31, e la mappa preset corrente include anche Output L/R (slider36/37) — Engine (slider5) e Link (slider38) restano esclusi.
- Il caricamento di qualunque preset applicativo forza il monitor a `MIX` e ripristina `slider35` (Reduction Softness) al default `50%`.
- Durante CHECK compare un banner testuale globale; Full, Compact e JSFX mantengono un ritorno immediato a MIX.
- La telemetria distingue `PROCESS` da `MONITOR`; durante CHECK i meter finali sono identificati come monitor.
- Dominance Engine v2.5.0 & Redesign GUI Full View:
  - Lo smoothing opera sulla riduzione normalizzata $x \in [0, 1]$ con guadagno logaritmico esatto $10^{x \cdot \text{depth\_db} / 20}$, eliminando lo scatto non lineare in apertura.
  - Asimmetria corretta: la voce attiva (takeover o sovrapposizione) apre con Attack (e lookahead); il rientro alla quiete dopo Hold usa Release (lento, ambiente naturale).
  - Profilo AUTO ritarato: Attack 12 ms / Release 200 ms.
  - Nuovo `slider35: Reduction Softness (%)` (0% HARD a 1 polo $\leftrightarrow$ 100% SMOOTH a 2 poli criticamente smorzati), con normalizzazione a tempo nominale invariante (fattore 0.55 per il 2-pole).
  - Buffer lookahead riallocato a 100.000 campioni per canale (da 10.000 a 210.000, ben sotto i preset a 1010000), supportando nativamente 192 kHz senza alcun clamp artificiale.
  - Redesign Full View:
    - Versione 2.5.0 visualizzata nell'header.
    - Dominance Engine riorganizzata dall'alto al basso: RILEVAMENTO -> STATO MIC L / MIC R (due channel strip affiancate con terminologia `Speech Detect` e `Background`) -> DECISIONE (bipolare L/R con neutral deadband in Delta, testo stabile in Absolute) -> RISPOSTA & TIMING (5 knob: Attack, Release, Hold, Lookahead, Softness 0-100% con lettura `HARD ↔ SMOOTH`).
    - Taratura matematica threshold: `f(x) = (x + 80) / 80` perfettamente coerente tra valore numerico, tacca del knob, detector ring del knob e marker linea sul ladder meter per l'intero range [-80, 0] dB.
    - Meter ladder segmentati per tutti i meter del plugin (Input, Output, Speech Detect, Reduction, Limiter GR).
    - Contrasto tipografico migliorato (`sub_r/g/b = 0.62/0.68/0.76`), stringa AUTO 12/200 ms e tooltip footer dedicati (incluso Softness info 240).
    - Geometria stabile `dom_h = 478 px` con scrolling verticale naturale, senza alterazioni a DSP, slider indices, preset o Monitor.
    - Rifinitura GUI Full View v2.5.0 (layout & compattazione):
      - Risolto overlap in Live State su `PROCESS GATE / Absolute`: righe 0 (`MONITOR STATE`) e 1 (`PROCESS GATE`) a tutta larghezza (332 px), righe 2–5 su 2 colonne (161 px ciascuna) per le 10 celle di telemetria; etichetta a sinistra, valore a destra con guardrail dinamico anti-collisione `max(x + 8 + tw + 6, x + w - vw - 8)`.
      - Separazione verticale Softness: scala `HARD ◄──●──► SMOOTH` con indicatore dinamico di posizione posizionata a `soft_sy + 36`, separata dalla lettura percentuale a `soft_sy + 19..32`.
      - Knob Delta in modalità Absolute disabilitato graficamente tramite `ui_disabled_knob` (knob e lettura attenuati in `0.42, 0.46, 0.52`, click/drag inibiti, tooltip hover attivo) senza salti di layout.
      - Recupero di 86 px di altezza complessiva nelle sezioni inferiori: `input_h` da 322 a 264 px (-58 px), `output_h` da 322 a 264 px (-58 px), `live_h` e `bank_h` uniformati a 216 px (-28 px su riga inferiore); `content_bottom` sceso da 1232 px a 1146 px.
      - Preset Bank ottimizzato: delta `d X.X` allineato a destra, etichetta scena ad alto contrasto (`0.82, 0.86, 0.92`), guida slot nel footer del pannello.
    - Intuitività Dominance Engine:
      - Convenzione coerente segno/direzione Delta documentata: `diff_db = db_l - db_r`. Quando L domina (`diff_db > 0`), il cursore si sposta a sinistra verso "L" (Cyan). Quando R domina (`diff_db < 0`), il cursore si sposta a destra verso "R" (Amber).
      - Testi di stato e formattazione coerenti: `MIC L leads (+X.X dB)` (Cyan), `MIC R leads (+X.X dB)` (Amber, risolto doppio meno `--X.X dB`), `Neutral (L +X.X dB)` / `Neutral (R +X.X dB)` / `Neutral (0.0 dB diff)` al centro (Green).
      - Deadband centrale esplicita con pill protettiva ad alto contrasto: etichetta `NO SWITCH ±X dB` aggiornata dinamicamente con `slider9`.
      - Catena Response esplicitata nell'header: `Speech -> Attack (open) -> Hold (wait) -> Release (to bkg)`. Micro-label funzionali sotto i 5 knob (`OPEN`, `TO BKG`, `WAIT`, `PRE-DET`, `HARD ◄──●──► SMOOTH`).
      - Tooltip footer resi operativi (Hold, Release, Delta, Attack, Lookahead, Background) e chiarito modello mentale nel footer predefinito: `Trim: bilanciamento | Speech Detect: soglie voce | Delta: margine switch | Background: attenuazione`. [STATO STORICO — SUPERATO dalla UI CLEANUP PASS del 2026-09-09: il footer predefinito è stato poi semplificato a "STAGEKEEPER v2.5.0"; questo glossario permanente non è più a schermo].

Verifiche già eseguite:

- Parentesi, graffe, apici e indici bilanciati (0 errori di sintassi).
- Test suite DSP automatizzata (15 scenari su 15 superati):
  1. L solo: OK
  2. R solo: OK
  3. Alternanza L -> R (takeover rapido): OK
  4. Alternanza R -> L (takeover simmetrico): OK
  5. Brevi pause fra parole (tenuta Hold): OK
  6. Sovrapposizione L+R: OK
  7. Rumore sotto soglia: OK
  8. Onset forte dopo silenzio: OK
  9. Consonanti/transienti rapidi: OK
  10. Depth moderato (-12 dB): OK
  11. Depth forte (-40 dB): OK
  12. Depth quasi gate (-80 dB): OK
  13. Lookahead 0 ms: OK
  14. Lookahead 15 ms: OK
  15. Valori estremi timing: OK
- File sincronizzato in `/Users/paolob/Library/Application Support/REAPER/Effects/ZP Suite/ZP Voce/ZP Stagekeeper Dialogue Director.jsfx`.
- Nessun commit e nessun push effettuato.

### Audit Authority / Learn / Metering — 2026-09-08

Vincolo della fase: audit in sola lettura. Non sono state apportate modifiche al plugin durante l'analisi.

Baseline consolidata:

- La baseline da cui proseguire è `ZP Voce/ZP Stagekeeper Dialogue Director.jsfx`, versione 2.5.0.
- SHA-256 osservato: `eb1f02bbb4382e8368285dfde8b0a06e1829810b4bb578d2b9dfe545a6a354b8`.
- La copia installata in `/Users/paolob/Library/Application Support/REAPER/Effects/ZP Suite/ZP Voce/ZP Stagekeeper Dialogue Director.jsfx` era identica byte per byte alla baseline.
- Il file sciolto `/Users/paolob/Library/Application Support/REAPER/Effects/ZP Suite/ZP%20Stagekeeper%20Dialogue%20Director%20v2.5.0%20truth-pass.jsfx` è un prototipo sperimentale successivo (`truth indicators & causal feedback`), non è la baseline e non deve sostituire automaticamente la copia nella cartella ZP Suite.

Conclusioni DSP:

- Il detector corrente usa un RMS esponenziale della potenza con costante nominale di 100 ms, dopo Trim, Phase e Low/High Tilt.
- Absolute confronta indipendentemente RMS L/R con Speech Detect L/R.
- Delta usa essenzialmente `diff_db = db_l - db_r`, insieme ai due Speech Detect come noise floor.
- Non vengono ancora usati correlazione, lag, onset, spettro, rapporto direct/bleed appreso o una authority confidence esplicita.
- Se entrambi i detector sono attivi, entrambi i canali restano aperti; questo non distingue una vera sovrapposizione dal bleed della stessa voce.
- Hold stabilizza lo stato ma non migliora la classificazione della sorgente.
- Softness modifica soltanto la forma temporale del fader (blend 1-pole/2-pole) e deve restare concettualmente separata dal riconoscimento overlap/authority.
- In AUTO i tempi effettivi sono Attack 12 ms e Release 200 ms. Attack governa chiusura, takeover e apertura causata da voce attiva; Release governa il ritorno alla quiete dopo la fine dell'Hold.

Monitor operativo e sicurezza:

- CHECK L/R è realmente post-gate: il canale scelto, dopo `gate_l/gate_r`, viene duplicato sulle due uscite.
- Entrambi gli ingressi continuano a comandare la dominance durante CHECK.
- Gate Off consente il confronto integro; Gate On permette di sentire se e quando il canale controllato viene attenuato mentre l'altro è autorevole.
- Il caricamento di un preset applicativo forza MIX, ma `slider34` è un normale parametro del progetto REAPER: non esistono ancora timeout o ritorno automatico a MIX su trasporto. Una sessione può quindi restare accidentalmente in CHECK.
- Sviluppo successivo: mostrare insieme, in modo inequivocabile, CHECK L/R, Gate On/Off e riduzione corrente; valutare un fail-safe che impedisca di dimenticare il preascolto attivo.

Problemi di telemetria/GUI individuati:

- La GUI legge `det_la_l` e `det_la_r`, ma nel sorgente analizzato il detector assegna `det_la` e `det_ra`: l'accensione istantanea dei ladder può non rappresentare fedelmente il detector.
- Il live ring Delta controlla `delta_mode`, variabile non alimentata nel sorgente analizzato, invece dello stato reale `slider6`/`trigger_delta`.
- I valori numerici Input Pk/RMS sono troppo ravvicinati e possono sovrapporsi.
- Peak e RMS visualizzati usano dinamiche troppo rapide per una lettura numerica affidabile.
- Lo stato GUI `SPEECH ACTIVE` può essere dedotto dal semplice canale aperto (`gate > 0.98`) anche quando nessuno sta parlando.
- La telemetria deve essere corretta senza alterare il comportamento DSP.

Metering futuro:

- Mantenere separati `DETECTOR RMS` e `DISPLAY RMS`.
- Non rallentare l'RMS da 100 ms usato dalla dominance per rendere leggibile la GUI.
- Per la lettura numerica valutare Display RMS 400–700 ms, aggiornamento 4–8 Hz e peak hold di circa 2 secondi seguito da decadimento 10–15 dB/s; possibile reset aggiuntivo su STOP -> PLAY.
- I ring Speech Detect L/R sono matematicamente coerenti con knob e ladder sul dominio -80..0 dB.
- Il ring Delta è concettualmente coerente sul dominio 0..20 dB usando `abs(diff)`, ma è affetto dalla variabile di modalità errata indicata sopra.
- I ring Limiter Threshold e Ceiling richiedono telemetria dedicata e un significato esplicito; il Ceiling -6..0 dB è matematicamente coerente ma poco informativo per segnali normali molto sotto -6 dBFS.

Direzione consigliata per Authority Detector:

- Stati distinti: `IDLE`, `SINGLE L`, `SINGLE R`, `OVERLAP`, `UNCERTAIN`.
- Prima scelta tecnica: combinare margine RMS normalizzato dal Learn, rapporto direct/bleed appreso, correlazione normalizzata a corto lag, onset e stabilità temporale.
- Correlazione alta può indicare la stessa sorgente, ma non determina da sola quale microfono sia autorevole.
- `OVERLAP` e `UNCERTAIN` devono inizialmente avere comportamento fail-safe aperto o con riduzione molto moderata.
- Non partire da FFT/GCC-PHAT finché una correlazione breve e meno costosa non sia stata validata insufficiente su audio reale.

Learn concettuale:

- Preferire un Learn guidato: ambiente, più interventi di A, più interventi di B, cambi di turno e un breve overlap.
- Minimo realistico 15–20 secondi soltanto se gli eventi richiesti sono presenti; durata consigliata 30–60 secondi.
- Stati previsti: `LEARNING`, `INSUFFICIENT DATA`, `UNSTABLE`, `GOOD SEPARATION`, `DIFFICULT ROOM`, `READY`.
- Può applicare con limiti conservativi noise floor/Speech Detect, Delta iniziale, authority margin, Hold e statistiche interne direct/bleed/correlazione.
- Deve soltanto suggerire Depth aggressivo, Attack/Release, Trim, tone, Phase Invert, Dual Mono e limiter.
- Phase Invert non corregge il ritardo e il comb filtering; non applicarlo automaticamente. Al massimo proporre un audition se un miglioramento di coerenza è forte, multibanda e stabile.

Materiale di test:

- Nel repository `zp-suite` non sono stati trovati file audio dual-mic adatti a validare authority, overlap, correlazione o lag.
- Non usare registrazioni generiche dell'archivio come test Stagekeeper senza conferma del routing L/R e del contenuto.

Roadmap approvabile per fasi:

1. Metering e verità GUI, incluso fail-safe CHECK, senza cambiare la dominance.
2. Authority telemetry only, validata su registrazioni dual-mic reali.
3. Learn in modalità advisory.
4. Authority-assisted gating con fallback al detector corrente.
5. Auto setup controllato e reversibile per i soli parametri sicuri.

### Phase B.1 Authority Detector telemetry-only — 2026-09-08

- Implementato in `ZP Voce/ZP Stagekeeper Dialogue Director.jsfx` come ramo parallelo diagnostico; il gate audio e lo Shadow A.6 restano invariati.
- Baseline A.6 verificata prima dell'edit: SHA-256 `e98c6eae21ae9e829eaef68e192eaa948629377491f9538187bf22ecfceafbb4`.
- Sorgente B.1 corrente: SHA-256 `c96a18a3766bde241d09ff1addfb67ca180a81aed02241f6aa671f9c4d419162`.
- Backup pre-change e snapshot finale conservati in `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/Phase B.1/`; report `ZP Stagekeeper Phase B.1 report 2026-09-08.md`.
- Authority usa `ctrl_in_l/r` post Trim/Phase/Tilt e pre-gate, decimazione nominale 8 kHz, finestra 40 ms, lag ±2 ms, refresh 10 ms e storia 120 ms. Convenzione: lag positivo = R dopo L = L-direct; lag negativo = L dopo R = R-direct.
- Stati diagnostici: `IDLE`, `SINGLE L`, `SINGLE R`, `OVERLAP`, `UNCERTAIN`; confidence L/R/overlap e lag signed/absolute esposti nella sezione GUI scrollabile.
- OVERLAP richiede speech valido su entrambi, livello entro 8 dB e storia bidirezionale del lag; soglia `auth_overlap_conf >= 0.12` sperimentale, da rivalidare su altri setup.
- Validazione offline corpus A.7: 232,566729 s, Shadow 53 flip (2,28/10 s), Authority intera registrazione IDLE 6,61%, SINGLE L 59,00%, SINGLE R 20,01%, OVERLAP 1,10%, UNCERTAIN 13,29%; caso debole 197,25 s: Authority SINGLE R 197,524 s, Shadow R 197,634 s.
- Polarity R invertita: lag/stati/confidence invariati, solo correlazione signed invertita; nessuna Phase automatica.
- Static proof: Authority non assegna `det_la/det_ra/hold_l/hold_r/tgt_l/tgt_r/gate_l/gate_r/spl0/spl1`; il percorso legacy non legge `auth_*`. `speech-engine/` invariato. Nessun commit/push.

### Shadow Detector A.6 e validazione reale A.7 — 2026-09-08 [STATO STORICO — superato da B.3a-LITE, vedi sezione "CURRENT STATE AFTER B.3a-LITE" sotto]

- **Nota 2026-09-08**: al momento di questa fase (A.6/A.7) lo Shadow era esclusivamente diagnostico. Da B.3a-LITE questo non è più vero: Shadow controlla il percorso audio. La riga sotto resta come registrazione storica della fase A.6, non come stato corrente.
- La sorgente Stagekeeper, all'epoca di questa fase (A.6/A.7), includeva il detector Shadow A.6 esclusivamente diagnostico: non controllava il gate. [STATO STORICO — SUPERATO da B.3a-LITE, vedi nota sopra e "STATO CORRENTE CONSOLIDATO" in fondo al file].
- Baseline/snapshot A.6 SHA-256: `e98c6eae21ae9e829eaef68e192eaa948629377491f9538187bf22ecfceafbb4`.
- Snapshot durevole: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/Phase A.6/ZP Stagekeeper Dialogue Director Phase A.6 e98c6eae.jsfx`.
- Corpus dual-mic reale autorizzato e sincronizzato, 48 kHz float 32 bit, durata 232,567 s:
  - L: `/Volumes/DiscoM28T/AudioSSD/FalcoMultimedia_2026/Tabilia 2026/09_Tabilia_Settembre/09_Tabilia_ENI_Test_TEC_2.4.2_Documento Storyboard su cluster Approccio Responsabile/Tabilia_ENI_Test_TEC_2.4.2_Documento Storyboard su cluster Approccio Responsabile prj/Media/03-L1-260907_1340.wav`;
  - R: `/Volumes/DiscoM28T/AudioSSD/FalcoMultimedia_2026/Tabilia 2026/09_Tabilia_Settembre/09_Tabilia_ENI_Test_TEC_2.4.2_Documento Storyboard su cluster Approccio Responsabile/Tabilia_ENI_Test_TEC_2.4.2_Documento Storyboard su cluster Approccio Responsabile prj/Media/04-TLM103-260907_1340.wav`.
- Con noise floor -40 dBFS e Delta 4 dB, sull'intera registrazione i flip sono scesi da 522 Legacy (22,45/10 s) a 53 Shadow 100 ms (2,28/10 s).
- Release Shadow offline: 70 ms = 59 flip; 100 ms = 53; 140 ms = 45. Tenere 100 ms come candidato corrente: 140 ms riduce i flip ma può rallentare molto gli onset deboli.
- Lo Shadow elimina gran parte del chatter e dei dropout, ma non risolve overlap, bleed quasi paritario o onset con margine insufficiente. Nel caso A->B debole intorno a 197,25 s conferma R dopo circa 380 ms.
- Priming A.6: nessuno stato stale o lato errato su STOP/PLAY, seek e loop; un seek dentro materiale poco discriminante può richiedere 105–263 ms prima della conferma corretta.

### Authority Feature Study B.0 — 2026-09-08

Vincolo della fase: analisi offline in sola lettura. Nessuna modifica a Stagekeeper, Shadow A.6 o `speech-engine/`; nessun collegamento al gate.

Risultati fisici sul corpus reale:

- Il setup è fortemente asimmetrico:
  - SINGLE L: RMS L -26,3 dBFS, RMS R -38,8 dBFS, margine globale +12,4 dB; Delta 40 ms mediano +13,3 dB (IQR +11,7..+14,9).
  - SINGLE R: RMS L -27,4 dBFS, RMS R -23,3 dBFS, margine globale R/L 4,1 dB; Delta 40 ms mediano -4,7 dB (IQR -5,6..-3,6).
  - Overlap/scambio rapido 14,8..17,9 s: Delta globale +1,9 dB; mediana 40 ms +0,4 dB con IQR -1,8..+6,7.
- Convenzione lag: positivo = R arriva dopo L; negativo = L arriva dopo R.
- Cross-correlazione normalizzata, finestra 40 ms e ricerca a lag breve:
  - SINGLE L: correlazione massima mediana 0,720; lag +0,708 ms (~+34 campioni), segno coerente 95,7%, IQR lag +0,625..+0,750 ms.
  - SINGLE R: correlazione massima mediana 0,850; lag -0,521 ms (~-25 campioni), segno coerente 99,3%, IQR lag -0,542..-0,479 ms.
  - Overlap/scambio: correlazione massima mediana 0,720, quindi il coefficiente da solo non separa l'overlap; il lag è instabile, IQR -0,464..+0,583 ms e segno coerente soltanto 66,4%.
- Le finestre 20/40/60 ms danno risultati simili. 40 ms è il miglior punto di partenza: più stabile di 20 ms senza il costo decisionale di 60 ms.
- L'onset direct anticipa spesso il bleed di 1–22 ms e in alcuni casi di più, ma non è universale. Pendenza e onset lead non sono affidabili come prova autonoma; usarli soltanto come acceleratore a peso ridotto.
- I rapporti spettrali presence/low-mid e high/presence non separano stabilmente direct e bleed e sono confusi dalle differenze L1/TLM103. Non introdurre FFT o GCC-PHAT in B.1.
- Caso A->B debole ~197,25 s:
  - onset forte rilevabile intorno a 197,409 s, senza anticipo R misurabile e con margine iniziale di circa 3,3 dB;
  - tra 197,30 e 197,34 s il Delta è ancora circa -2,7/-3,4 dB, ma correlazione 0,67..0,76 e lag stabile -0,458 ms mostrano già la firma R;
  - Shadow passa L->NEUTRAL intorno a 197,337 s e conferma R intorno a 197,630 s;
  - una Authority basata sul lag può plausibilmente anticipare la conferma di circa 150–250 ms, ma non può decidere prima che esista evidenza fisica.

Ranking consolidato delle feature:

1. Molto utile: Delta/RMS validato dal noise floor.
2. Molto utile: segno e stabilità temporale del lag.
3. Utile come supporto: correlazione massima combinata con il lag.
4. Utile come supporto: onset a peso ridotto.
5. Debole: peak iniziale e correlazione a lag zero.
6. Non utile per la prima Authority: rapporti spettrali, FFT e GCC-PHAT.

Direzione minima per Phase B.1 telemetry-only:

- Stati diagnostici: `IDLE`, `SINGLE L`, `SINGLE R`, `OVERLAP`, `UNCERTAIN`; non forzare sempre L o R.
- Evidenza minima: level Shadow + correlazione normalizzata a lag breve + segno/stabilità del lag + onset secondario.
- Confidence continue separate: `L authority`, `R authority`, `same-source probability`, `overlap probability`.
- Invalidare la decisione sotto noise floor e usare `UNCERTAIN` quando level e lag si contraddicono.
- Implementazione iniziale consigliata: analisi decimata 6–8 kHz, ricerca circa +/-1,5..2 ms, 19–33 lag candidati, finestra 40 ms, refresh 5–10 ms, stabilità 80–150 ms.
- Costo atteso JSFX basso-moderato, senza latenza audio perché telemetry-only; confidence iniziale 20–40 ms, overlap stabile 80–150 ms.
- B.1 deve esporre almeno: `auth_corr_max`, `auth_lag_samples/ms`, `auth_lag_sign_stability`, `auth_same_source_conf`, `auth_l_conf`, `auth_r_conf`, `auth_overlap_conf`, stato e motivo della decisione.
- Benchmark obbligatorio a 44,1/48/96/192 kHz e regressione obbligatoria sul caso 197,25 s. Nessun controllo del gate in B.1.

============================================================
ZP STAGEKEEPER — CURRENT STATE AFTER B.3a-LITE
2026-09-08
============================================================

[Nota: questa sezione descrive il comportamento Shadow/Authority stabilito con B.3a-LITE ed è tuttora valido — non è contraddetta da nulla di successivo. Il titolo "CURRENT STATE" è però storico: la baseline SHA corrente e i controlli aggiunti dopo (Background curve, Output L/R+Link, Engine ON/OFF, preset estesi, UI Cleanup) sono nelle sezioni successive e riassunti in "STATO CORRENTE CONSOLIDATO" in fondo al file.]

Sorgente canonica:
ZP Voce/ZP Stagekeeper Dialogue Director.jsfx

Stato corrente:

- Shadow A.6 NON è più telemetry-only.
- Da B.3a-LITE `nd_delta_state` controlla il percorso audio
  attraverso `tgt_l/tgt_r`.
- L_DOM → L open / R Background
- R_DOM → R open / L Background
- NEUTRAL → OPEN BOTH
- takeover opposto Shadow non viene bloccato dal vecchio Hold.
- resta una sola macchina gain/smoothing.

Authority B.1:

- resta TELEMETRY ONLY;
- non scrive tgt_l/tgt_r;
- non controlla gate_l/gate_r;
- non controlla spl0/spl1;
- non può fare veto sullo Shadow;
- possibile futuro uso solo come assistenza conservativa
  nei takeover deboli, se l'ascolto lo giustifica.

Cross Analysis:

- mapping .RPP verificato:
  POSITION 278.946310
  SOFFS 19.942056
  PLAYRATE 1

- "libellula" ≈ 28.275s:
  Legacy perde R;
  Shadow mantiene R ~270ms più a lungo e copre il marker.

- "grazie" ≈ 29.806s:
  vero takeover R→L;
  Shadow acquisisce L ~29.904s;
  Authority resta temporaneamente stale su R;
  OPEN BOTH durante incertezza è comportamento corretto.

- weak takeover ~197.25s:
  Authority R ~197.524s;
  Shadow R ~197.634s;
  vantaggio Authority ~110ms,
  non ancora dimostrato percettivamente necessario.

Decisione corrente:
SHADOW FIRST è stata implementata.
Non implementare Authority full-control.
Non allungare globalmente Hold.
Non usare auth_state come veto.

Stato percettivo preliminare:
Paolo riferisce che il DSP Shadow Control gli piace molto,
anche con configurazione volutamente stressata.

Catena SHA:

B.1:
c96a18a3766bde241d09ff1addfb67ca180a81aed02241f6aa671f9c4d419162

B.3a-LITE:
6847f8e5228ce5f11665d26b3d0a089733efbe86f7efb15bc9a6b92f0a48d81b

UI PASS 1:
a17a605d9367672f6d724fbdde437c0053137e3a52be23f47911aeef14730f99

UI PASS 2A:
78828e7ecf2ba6b3275b70d1546d1ad8b3e221ef255e3e04823f5179ad838cf5

UI PASS 2B [STATO STORICO — SUPERATO, non più la baseline corrente]:
d5cac8e84313cfc2187dbd3ce7e953e703a670374e35d00b1fd6e3f85fc2e925

Allineamento verificato 2026-09-09:

- Sorgente canonica, copia runtime REAPER e snapshot storico UI PASS 2B sono identici.
- SHA-256 comune: `d5cac8e84313cfc2187dbd3ce7e953e703a670374e35d00b1fd6e3f85fc2e925`.
- Runtime: `/Users/paolob/Library/Application Support/REAPER/Effects/ZP Suite/ZP Voce/ZP Stagekeeper Dialogue Director.jsfx`.
- Snapshot immutabile: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI PASS 2B/final/ZP Stagekeeper UI PASS 2B d5cac8e8.jsfx`.
- Rapporto: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI PASS 2B/ZP Stagekeeper UI PASS 2B alignment report 2026-09-09.md`.
- La sincronizzazione non ha modificato la sorgente canonica né `speech-engine/`; nessun commit o push.

Per dettagli, marker e storia completa fare riferimento a:

/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/ZP_STAGEKEEPER_WORKLOG.md

============================================================
ZP STAGEKEEPER — CONTROLS / DSP PASS, FASE A (mechanical)
2026-09-09
============================================================

Sorgente canonica:
ZP Voce/ZP Stagekeeper Dialogue Director.jsfx

Baseline verificata prima della Fase A:
d5cac8e84313cfc2187dbd3ce7e953e703a670374e35d00b1fd6e3f85fc2e925

Ambito Fase A (SOLO controlli meccanici, NESSUNA Authority Assist):

- Background (slider15/16): reintrodotta SOLO la curva di interazione della manopola
  (funzioni `bg_db_to_t`/`bg_t_to_db`, `bg_t_split=0.25`, `bg_db_split=-24`):
  ~75% della corsa copre 0..-24dB (zona musicale), il restante ~25% copre -24..-80dB
  (plunge verso il gate). Il significato DSP del valore memorizzato (dB di attenuazione
  del mic non dominante, usato invariato nella formula `gate_l = exp(x_l*depth_l_coeff)`)
  NON è cambiato: cambia solo il mapping mouse→valore e la lettura a schermo (dB + %).
  Disegnata come funzione dedicata `ui_knob_bg` (non tocca `ui_knob` condivisa da ~20
  altre manopole).
- Output L/R (nuovi slider36/slider37, ±12dB, gain lineare `2^(dB/6)` come Master):
  inseriti in `@sample` subito DOPO la moltiplicazione per `master_cur` e PRIMA del
  downmix Dual Mono e del Limiter. Stessa macchina di smoothing one-pole di Master
  (`ctrl_smooth`), nessuna seconda macchina di gain. Non toccano detector, Speech
  Detect, Delta, Shadow o Authority.
- LINK (nuovo slider38, toggle): a delta costante, non a valore identico. Implementato
  in `ui_knob_linked`: ad ogni variazione (drag, doppio click, tasto destro) calcola
  `delta = new_val - old_val` e, solo se LINK è attivo, applica lo stesso delta
  all'altro canale (clampato al range). Esempio verificato: L+1.5/R-0.5 con LINK
  attivato e poi abbassati di 2dB → L-0.5/R-2.5 (offset preservato, non snap).
- Engine ON/OFF (slider5): default cambiato a 1 (ON) come da richiesta Factory.
  Il comportamento "Engine Off = zero attenuazione del Dialogue Engine, resto della
  catena (Trim, tono, Phase, Monitor, Output L/R, Output Mode, Limiter) invariato,
  telemetria Shadow/Authority sempre calcolata" era GIÀ il comportamento esistente
  del blocco gate/dominanza in `@sample` (verificato leggendo il codice: il ramo
  else di `slider5 ?(...)` già poneva `gate_l=gate_r=1` senza toccare s0/s1, e il
  calcolo di `nd_delta_state`/`auth_state` avviene prima ed è incondizionato).
  Cambiati solo: valore di default, disegno del pulsante (icona power a primitive
  via `gfx_arc`+`gfx_line`, funzione dedicata `ui_engine_button`, niente glifi font),
  ed esclusione dai preset (vedi sotto).
- Master: MANTENUTO per questa fase, non rimosso, per esplicita decisione di Paolo.
  Motivazione DSP: Output L/R bilanciano i due interlocutori tra loro; Master sposta
  l'intero mix risultante rispetto al Limiter; non sono ridondanti nella catena
  attuale. Valutare l'eventuale rimozione solo dopo uso reale.

Preset P1-P9 (formato esteso, non retrocompatibile per scelta esplicita — nessun
preset legacy da proteggere):

- `num_preset_sliders` 30→31, `preset_size` 33→32, `preset_used_offset` 32→31.
- Salvati nei preset: Output L (slider36), Output R (slider37) — modificano il
  suono e devono essere richiamabili.
- ESCLUSI dai preset: Engine (slider5) e LINK (slider38) — un richiamo preset non
  deve accendere/spegnere l'Engine né alterare lo stato LINK.
- LINK è persistente a livello di progetto/sessione REAPER (stato JSFX normale),
  non a livello di preset P1-P9.
- `preset_slider_map` ricostruita esplicitamente (31 voci): rimuovere slider5 dal
  mezzo del vecchio range 1-30 sposta la posizione di storage di tutti gli slider
  successivi; `set_factory_preset` e le 3 chiamate P1/P2/P3 sono state riderivate
  per intero (non semplice append). Corretti anche due offset hardcoded nella UI
  del banco preset (`preset_mem[p_base+8]`→`+7` per il readout Delta Threshold;
  `+4` non è più "Gate on/off" ma "Delta mode"/"Absolute mode", perché quello slot
  ora corrisponde a Trigger Mode/slider6). P3 rinominato "Stereo (gate manuale)":
  non forza più Engine OFF al richiamo, va impostato manualmente.

SHA dopo Fase A:
be3cb80af3884c775760d3ec655ce333fc0b869547864ddf0d115d94597d8a87

Snapshot:
- pre-change: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/Fase A/pre-change/ZP Stagekeeper pre-Fase-A d5cac8e8.jsfx`
- final: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/Fase A/final/ZP Stagekeeper Fase A be3cb80a.jsfx`
- report: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/Fase A/ZP Stagekeeper Fase A report 2026-09-09.md`

Verifiche statiche eseguite (non sostituiscono l'ascolto REAPER):
- diff riga per riga contro il backup pre-Fase-A: 21 hunk, tutti fuori dai blocchi
  di calcolo Shadow (`nd_delta_state`) e Authority (`auth_state`).
- una sola macchina di gain/smoothing, nessun doppio gain.
- ordine DSP confermato: Master → Output Trim L/R → Output Mode (Dual Mono) → Limiter.
- `git diff --check` pulito, `git status --short` mostra solo il file del plugin
  modificato (più `AGENTS.md` non tracciato). Nessun commit, nessun push.

Non ancora fatto al momento della Fase A (2026-09-09) — [STATO STORICO, vedi
aggiornamenti successivi]:
- Fase B (Authority Assist): NON iniziata all'epoca. **Resta vero oggi**:
  Authority Assist non è ancora implementata (fase separata, da avviare solo
  dopo esplicita richiesta).
- Ascolto REAPER della Fase A: [STATO STORICO — SUPERATO] al momento della
  Fase A non era ancora stato fatto; Paolo lo ha poi eseguito e approvato
  (vedi "STATO CORRENTE CONSOLIDATO" in fondo al file).
- Help overlay: [STATO STORICO — SUPERATO] al momento della Fase A non era
  stato riscritto; è stato poi aggiornato nella UI CLEANUP PASS (Engine,
  Background, Output L/R/Link/Master in pagina OUTPUT) e non è più pending.

Per dettagli, marker e storia completa fare riferimento a:

/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/ZP_STAGEKEEPER_WORKLOG.md

============================================================

============================================================
ZP STAGEKEEPER — UI CLEANUP PASS (less text / more instrument)
2026-09-09
============================================================

Sorgente canonica:
ZP Voce/ZP Stagekeeper Dialogue Director.jsfx

Baseline verificata prima di questo pass:
be3cb80af3884c775760d3ec655ce333fc0b869547864ddf0d115d94597d8a87 (= Fase A corrente)

Ambito: SOLO @gfx (grafica, layout, testo, mouseover, Help). Nessun nuovo slider,
nessuna modifica a preset/Shadow/Authority/DSP. Tutte le 16 modifiche di questo
pass ricadono nell'area @init (funzioni di disegno, non calcolo) o in @gfx —
confermato per diff riga per riga contro il backup pre-pass: nessuna riga tocca
@slider/@block/@sample/@serialize.

Modifiche principali:

- Engine: da rettangolo con testo ENGINE ON/OFF a solo simbolo power (icona a
  primitive invariata, `ui_engine_button` ora a firma centro+raggio come
  `ui_phase_dot`), stessi slider5/hitbox comoda (+6px di margine), nessuna
  modifica alla semantica gia' approvata in Fase A.
- Background: knob NON toccato (curva, `bg_db_to_t`/`bg_t_to_db`, percentuale
  invariati per esplicita richiesta di Paolo — la semantica 100%=0dB/0%=-80dB
  era gia' corretta). Corretto invece il meter SCENE/BACKGROUND
  (`draw_channel_reduction_bar`): prima si normalizzava rispetto alla propria
  profondita' configurata (sempre ~100% a regime, qualunque fosse il valore di
  Background), ora usa la stessa `bg_db_to_t()` del knob — OPEN=100%, Background
  stabile=stessa percentuale del knob, in transizione segue live il gain reale
  sulla stessa curva. Per questo `bg_db_to_t`/`bg_t_to_db` sono state spostate
  (corpo invariato) prima di `draw_channel_reduction_bar`, che le richiama.
- Output panel: rimossi header/divider "OUTPUT TRIM (post engine, pre
  limiter)" e il grande pulsante LINKED/UNLINKED; Output L/R spostati subito a
  sinistra del Master (stessa riga, knob piccoli, anello blu/cyan — colore
  `grp_in_r/g/b` gia' usato per Trim/Hi, riutilizzato per coerenza visiva),
  con solo le lettere "L"/"R" come etichetta. Link ora e' un piccolo simbolo a
  catena (`ui_link_button`, due anelli a primitive) centrato sotto L/R.
  `output_h` tornato a 264 (era cresciuto a 350 in Fase A). Slider/logica
  invariati (36/37/38), solo riposizionamento grafico.
- Text cleanup: rimossa la narrativa MANUAL/AUTO ridondante sotto RESPONSE
  (tenuto solo il valore utile "AUTO: 12 / 200 ms", altrimenti invisibile);
  semplificato il testo di default del footer a "STAGEKEEPER v2.5.0" (era un
  glossario permanente Trim/Speech Detect/Delta/Background); rimosso l'hint
  "Left-click to recall * Right-click to save/clear" nel banco preset, gia'
  duplicato dal mouseover esistente (info 222).
- Help overlay: aggiornato senza riscrittura completa. ENGINE ora spiega ON/OFF
  e cosa resta attivo con Engine Off; BACKGROUND ora esplicita 100%/0%/dB;
  OUTPUT (pagina 2) ora include Output L/R, Link e Master (prima non li
  menzionava affatto).
- Mouseover: riformulato 205 (Engine) per allinearsi alla nuova semantica
  richiesta mantenendo i dettagli tecnici (telemetria, esclusione preset);
  aggiunta la clausola "Non influenza il detector" a 251/252 (Output L/R).

SHA dopo questo pass:
68b8185491198ca450316002519dbbfff9281869500b371b46c60c4bb6124d8a

Hotfix sintassi REAPER 2026-09-09:

- REAPER segnalava `@gfx:3038: syntax error: '<!> : ('` perché il cleanup aveva lasciato vuoto il ramo MANUAL del ternario che mostra `AUTO: 12 / 200 ms`.
- Correzione minima: il ternario vuoto è stato sostituito da `!reaction_manual ? gfx_drawstr("AUTO: 12 / 200 ms");`.
- Nessun cambiamento a DSP, slider, preset, Shadow o Authority.
- SHA corrente dopo hotfix: `210b85433d858c55dcc18ace1f733ddc8829f25614225d70751ccc871c93833e`.
- Snapshot e report: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI Cleanup Pass Syntax Fix/`.

Stato consolidato e approvato 2026-09-09:

- Dopo il syntax fix è stato applicato un ultimo aggiustamento esclusivamente grafico: Output L/R e Link riequilibrati fra meter GR e Master; Master ingrandito da raggio 15 a 17,25.
- Paolo ha confermato positivamente sia la resa grafica sia il comportamento DSP in REAPER.
- Nuova baseline corrente: SHA-256 `48507bacb255be73101e386bb9d6703513295cb8f467a50d7c7dcfe35a907c7e`.
- Sorgente canonica, copia runtime REAPER e snapshot storico sono identici.
- Snapshot: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI Cleanup Geometry Adjustment/final/ZP Stagekeeper UI Cleanup Geometry 48507bac.jsfx`.
- Rapporto: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI Cleanup Geometry Adjustment/ZP Stagekeeper UI Cleanup Geometry approval 2026-09-09.md`.
- Posizione DSP confermata dei trim Output L/R: dopo Master, prima di Stereo/Dual Mono e prima del Limiter. La collocazione grafica a sinistra del Master non rappresenta l'ordine DSP.
- Authority Assist resta fuori scope e non è stata iniziata. Nessun commit o push.

Snapshot:
- pre-change: `Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI Cleanup Pass/pre-change/ZP Stagekeeper pre-UI-Cleanup be3cb80a.jsfx`
- final: `Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI Cleanup Pass/final/ZP Stagekeeper UI Cleanup Pass 68b81854.jsfx`
- report: `Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI Cleanup Pass/ZP Stagekeeper UI Cleanup Pass report 2026-09-09.md`

Verifiche statiche eseguite:
- diff contro il backup pre-pass: 16 hunk, tutti fuori da @slider/@block/@sample/@serialize.
- slider invariati (ancora 1-38, nessuno aggiunto/rimosso); preset layout
  invariato (31 slider gestiti / 32 celle); Engine/Link ancora esclusi dai
  preset P1-P9 come da Fase A.
- Shadow/Authority non toccati (nessuna riga nel loro range).
- `git diff --check` pulito, `git status --short` mostra solo il plugin
  modificato. Nessun commit, nessun push, `speech-engine/` non toccato.

[STATO STORICO — SUPERATO] Al momento di questo report la verifica visiva in
REAPER e l'ascolto erano ancora da fare; Paolo li ha poi eseguiti ed
approvati entrambi (vedi "Stato consolidato e approvato 2026-09-09" sopra e
"STATO CORRENTE CONSOLIDATO" in fondo al file) — non serve rifarli salvo
regressione dimostrata.

Per dettagli, marker e storia completa fare riferimento a:

/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/ZP_STAGEKEEPER_WORKLOG.md

============================================================

============================================================
ZP STAGEKEEPER — STATO CORRENTE CONSOLIDATO (BASELINE APPROVATA)
2026-09-09
============================================================

Questa sezione è il riferimento UNICO per lo stato corrente. Qualunque altra
sezione più sopra in questo file che sembri in contraddizione con quanto
segue va letta come [STATO STORICO — SUPERATO] rispetto a questa.

Sorgente canonica:
ZP Voce/ZP Stagekeeper Dialogue Director.jsfx (versione sorgente 2.5.0)

Runtime REAPER:
/Users/paolob/Library/Application Support/REAPER/Effects/ZP Suite/ZP Voce/ZP Stagekeeper Dialogue Director.jsfx

Snapshot storico:
/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Stagekeeper/UI Cleanup Geometry Adjustment/final/ZP Stagekeeper UI Cleanup Geometry 48507bac.jsfx

Baseline approvata (sorgente, runtime e snapshot identici byte per byte):
SHA-256 48507bacb255be73101e386bb9d6703513295cb8f467a50d7c7dcfe35a907c7e

Comportamento Shadow/Authority:
- Shadow A.6 controlla realmente l'audio dalla fase B.3a-LITE (non più telemetry-only).
- `nd_delta_state` pilota `tgt_l`/`tgt_r`.
- L_DOM -> L open / R Background.
- R_DOM -> R open / L Background.
- NEUTRAL -> OPEN BOTH.
- Authority B.1 resta TELEMETRY ONLY: non scrive tgt_l/tgt_r, non controlla
  gate_l/gate_r/spl0/spl1, non può fare veto sullo Shadow.
- Authority Assist NON è ancora implementata (fase separata, non iniziata).

Catena DSP corrente:
Engine/Gate -> CHECK -> Master -> Output L/R -> Stereo/Dual Mono -> Limiter -> Output

Output L/R:
- slider36 / slider37, ±12 dB.
- post Master, pre Stereo/Dual Mono, pre Limiter.

LINK:
- slider38.
- mantiene l'offset L/R: applica lo stesso delta dalla GUI ad ogni variazione.
- persistente nel progetto/sessione REAPER, escluso dai preset P1-P9.

Engine:
- slider5, default ON, escluso da P1-P9.
- OFF = OPEN BOTH (non è un bypass totale del plugin: Input, Output, Monitor
  e Limiter restano attivi).

Preset — stato CORRENTE (sostituisce qualunque numero riportato più sopra):
- num_preset_sliders = 31
- preset_size = 32
- preset_used_offset = 31
- Mappa preset corrente: 1,2,3,4, 6,7,8,9,10,11,12,13,14,15,16,17,18,
  19,20,21,22,23,24,25,26,27,28,29,30, 36,37.
- Engine (slider5) ESCLUSO; Output L/R (slider36/37) INCLUSI; Link (slider38) ESCLUSO.
- Le vecchie frasi "33 celle per slot" e "salva slider audio 1-30" (sezione
  "ZP Stagekeeper Dialogue Director" più sopra) sono [STATO STORICO —
  SUPERATO dalla Fase A del 2026-09-09].

UI corrente (consolidato):
- Engine rappresentato da sola icona power.
- Phase L/R rappresentata da simboli Ø.
- Dominance Decision ripulita dai mini-meter ridondanti; fascia evidenziata.
- Output L/R compatti accanto al Master, riequilibrati fra meter GR e Master;
  Master ingrandito (raggio 15 -> 17.25).
- Link rappresentato da piccola icona a catena.
- Background: 100% = 0 dB / nessuna attenuazione, 0% = -80 dB / gate profondo;
  il meter SCENE/BACKGROUND usa la stessa scala del knob.
- Help overlay interno aggiornato (Engine, Background, Output L/R/Link/Master).
- Mouseover/footer verificati; narrativa inline ridondante rimossa (footer
  glossario permanente, narrativa Response MANUAL/AUTO, hint preset duplicato).
- [STATO STORICO — SUPERATO] Le vecchie descrizioni di Engine come rettangolo
  ENGINE ON/OFF, Output Trim come pannello separato, Help incompleto, footer
  glossario permanente e "verifica UI ancora da fare" (sezioni FASE A/UI
  CLEANUP PASS più sopra) non sono più lo stato corrente.

Approvazione umana:
2026-09-09: Paolo ha approvato in REAPER sia il comportamento DSP sia la
geometria/UI finale. Sorgente canonica, runtime REAPER e snapshot storico
sono identici. Questa è la baseline da cui deve partire qualunque fase futura.

Storia SHA (dalla più vecchia alla più recente; SOLO l'ultima è la baseline
corrente, nessun'altra va più chiamata "corrente"):
- B.1: c96a18a3766bde241d09ff1addfb67ca180a81aed02241f6aa671f9c4d419162
- B.3a-LITE: 6847f8e5228ce5f11665d26b3d0a089733efbe86f7efb15bc9a6b92f0a48d81b
- UI PASS 1: a17a605d9367672f6d724fbdde437c0053137e3a52be23f47911aeef14730f99
- UI PASS 2A: 78828e7ecf2ba6b3275b70d1546d1ad8b3e221ef255e3e04823f5179ad838cf5
- UI PASS 2B: d5cac8e84313cfc2187dbd3ce7e953e703a670374e35d00b1fd6e3f85fc2e925
- Fase A (mechanical): be3cb80af3884c775760d3ec655ce333fc0b869547864ddf0d115d94597d8a87
- UI Cleanup: 68b8185491198ca450316002519dbbfff9281869500b371b46c60c4bb6124d8a
- Syntax Fix: 210b85433d858c55dcc18ace1f733ddc8829f25614225d70751ccc871c93833e
- UI Cleanup Geometry APPROVATA (BASELINE CORRENTE): 48507bacb255be73101e386bb9d6703513295cb8f467a50d7c7dcfe35a907c7e

Pending — stato reale:
1. Authority Assist: fase separata, non iniziata. Shadow First resta principio
   fondamentale; Authority può solo eventualmente anticipare un takeover
   opposto robusto — mai veto, mai ritardo, mai full control.
2. Factory / Stress profiles: progettati ma non implementati.
3. Quick Scenes: idea futura, non implementata.
4. Help HTML esterno: da aggiornare alla fine, quando il comportamento
   definitivo del plugin sarà congelato.

Help overlay interno e mouseover sono GIÀ aggiornati: non sono pending.

Nessuna necessità di riaprire B.2/B.3a/UI Cleanup salvo regressione dimostrata.

============================================================

## ZP Speech Engine

Directory principale:

`speech-engine/`

Stato consolidato:

- Fase 0, contratto provider-neutral ZP Speech API/Schema v1: commit `efd8908` sul branch `codex/zp-speech-phase-0`.
- Fase 1, MacWhisper Provider Adapter: commit `39a5fca` sul branch `codex/zp-speech-phase-1-macwhisper`.
- La Fase 1 usa esclusivamente la CLI pubblica MacWhisper `/Applications/MacWhisper.app/Contents/MacOS/mw` oppure `mw` risolto dal `PATH`.
- Non leggere o modificare il database SQLite privato di MacWhisper e non usare `--persist`.
- Il raw output del provider deve sempre essere adattato al contratto ZP; non modificare il contratto pubblico per rispecchiare dettagli specifici di MacWhisper.
- Identità sorgente v1: `sha256:<digest>` calcolato sui byte esatti del file sorgente.
- Tutti i timestamp pubblici sono millisecondi interi e intervalli half-open `[start_ms, end_ms)`.
- Invariante: `word_timestamps=true` implica sempre `segment_timestamps=true`.
- L'SRT canonico viene generato dal transcript ZP normalizzato; l'SRT grezzo MacWhisper è soltanto una fixture di confronto.

Capability MacWhisper verificate realmente con la versione 14.8.1:

- segment timestamp e word timestamp disponibili;
- selezione automatica lingua e streaming osservati;
- input verificato conservativamente: WAV;
- output verificati: JSON, SRT e TXT;
- diarizzazione non dichiarata: `--speakers` non ha prodotto etichette neppure con un campione sintetico a due voci;
- il JSON raw contiene `segments` e `text`, ma non espone versione provider, modello o lingua automaticamente rilevata.

Componenti della Fase 1:

- `speech-engine/src/zp_speech/providers/macwhisper.py`: detection, capability probe, processo CLI, normalizzazione ed error mapping.
- `speech-engine/src/zp_speech/exporters/srt.py`: esportazione SRT dal transcript normalizzato.
- `speech-engine/src/zp_speech/cli.py`: comandi minimi `doctor` e `transcribe`.
- `speech-engine/tests/fixtures/macwhisper/14.8.1/`: output reali JSON/SRT, sintetici e privi di percorsi personali.

Comandi di verifica dalla directory `speech-engine/`:

```bash
.venv/bin/pytest --cov=zp_speech --cov-branch --cov-report=term-missing --cov-fail-under=100
.venv/bin/ruff check src tests
.venv/bin/ruff format --check src tests
.venv/bin/basedpyright
.venv/bin/ty check
.venv/bin/python -m build --wheel
```

Ultimo risultato verificato: 95 test passati, line coverage 100%, branch coverage 100%, Ruff/format OK, basedpyright strict OK, ty OK, wheel build OK; schema ed entry point inclusi nella wheel.

Fuori ambito finché non viene aperta una fase dedicata:

- server HTTP e API browser;
- client o integrazione REAPER e modifiche a `26_SRT_Tools.lua`;
- whisper.cpp, fallback provider e download/gestione generale dei modelli;
- resolver source-to-project timeline, Gobbo, Solo Recorder, ricerca FTS/fuzzy/semantica e provider cloud.

### Preparazione release 2.6.7 — integrazione ZP Speech

Lo stato aggiornato del candidato `release/2.6.7`, la baseline verificata sul Mac (MacWhisper 15.10 + servizio attivo), l'implementazione di `OpenAIWhisperProvider`, il selettore `auto | macwhisper | openai-whisper`, gli installatori per macOS/Linux/Windows e gli aggiornamenti a `33_Benvenuto` / `29_ZP_Trascrizione` sono documentati in `docs/PIANO_INTEGRAZIONE_ZP_SPEECH.md`. Windows e Linux restano sperimentali finché non vengono collaudati sui rispettivi sistemi.

Collaudo del 2026-11-09 sul Mac di riferimento (dettagli nel piano, sezione 3):

- Python: 203 test passati, coverage line+branch 98,45% (soglia attuale `fail_under = 95` in `pyproject.toml`; la soglia 100% sopra vale per la sola Fase 1 storica), Ruff check/format OK, basedpyright strict 0 errori, ty OK, wheel OK. Nuovi test: `tests/test_service.py`, `tests/test_client.py`.
- Lua: `test_benvenuto.lua` (74 OK) e `test_trascrizione.lua` (33 OK); `luac -p` OK su 33 e 29.
- End-to-end macOS: `install_macos.sh --with-openai-whisper --model small` OK (venv Whisper su Python 3.11.16, `openai-whisper 20250625`, `torch 2.15.0`, `small.pt` con checksum ufficiale). `doctor --engine auto` sceglie macwhisper quando MacWhisper è pronto. Trascrizione italiana JSON (schema ZP v1, `word_timestamps=true`) e SRT coerenti; funziona senza rete con modello già presente; un modello non scaricato restituisce `unsupported_model` senza download.
- Invariante: la trascrizione non deve mai scaricare modelli. Il download avviene solo con `zp-speech download-model` o con l'installatore e `--model`.
- Ambiente di sviluppo: `uv` non è installato sul Mac; i controlli sono stati eseguiti con un venv Python 3.11 esterno al repo. `ty` e `basedpyright` vanno lanciati con quel venv attivo, altrimenti cercano i pacchetti nel Python 3.15 di Homebrew e segnalano falsi errori d'import.
- Non ancora fatto: copia di 33/29 nell'installazione REAPER e prova dall'interno di REAPER; collaudo Windows/Linux.

## Stato del worktree osservato

- Branch corrente: `codex/zp-speech-phase-1-macwhisper`.
- Il commit Speech `39a5fca` contiene esclusivamente modifiche sotto `speech-engine/`.
- `ZP Voce/ZP Stagekeeper Dialogue Director.jsfx` presenta modifiche non committate e indipendenti: non ripristinarle, sovrascriverle o includerle in commit Speech.
- `AGENTS.md` è memoria locale di progetto; aggiornarlo quando cambiano decisioni consolidate, percorsi, branch o gate.

## Private Regions — implementazione iniziale 2026-09-09

- Protocollo comune: `ZP Studio Suite/ZP_Private_Regions.lua`; specifica e stato
  verifiche in `ZP Studio Suite/PRIVATE_REGIONS.md`.
- Ownership da GUID Ruler Lane registrato in Project ExtState
  `ZP_PRIVATE_REGIONS_V1`, chiave `lane:{GUID}` -> owner. Mai da posizione/colore.
- Primo owner STAGEKEEPER, azioni 28 SPACE e 29 IGNORE; annotazioni soltanto,
  Authority Assist ancora non implementata. DSP Stagekeeper non modificato.
- Project Viewer e consumatori editoriali filtrano tutte le lane registrate,
  inclusi owner futuri. Render Suite con Private Regions usa selezione nativa
  esplicita; la coda non cancella/ricrea le regioni private.
- 13 test Lua con API simulate e sintassi di 32 script verificati. Validazione
  reale REAPER ancora da fare; nessuna installazione, commit o pubblicazione.
- Archivio pre-change/final con SHA-256 sotto
  `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Private Regions/2026-09-09_181607`.


## Private Regions — due lane Stagekeeper persistenti, 2026-09-09

- Stato corrente: 28 crea/riusa solo SPACE; 29 crea/riusa solo IGNORE.
- Registro progetto `ZP_PRIVATE_REGIONS_V1`: `lane:{GUID}` -> owner invariato;
  `role:{GUID}` -> ruolo immutabile. Risoluzione per coppia owner/ruolo e GUID,
  mai per posizione, nome o colore. Le lane vengono create su richiesta una volta.
- Lane registrata mancante: errore esplicito con indicazione Undo, nessuna
  ricreazione/appropriazione né modifica del registro. Ripristinare il GUID originale.
- Registrazioni legacy senza ruolo o duplicati ambigui: creazione bloccata;
  nessuna migrazione automatica basata sul nome. Restano escluse dai flussi editoriali.
- Per lane con ruolo, `read.type` deriva dal ruolo; `update` rifiuta cambi di tipo.
- 22 test Lua superati, comprese le azioni 28/29 eseguite con API simulate.
  Undo/Redo e salvataggio/riapertura reali REAPER restano da validare.
- DSP Stagekeeper 2.5.0 invariato byte per byte rispetto all'inizio della fase:
  SHA-256 `48507bacb255be73101e386bb9d6703513295cb8f467a50d7c7dcfe35a907c7e`.
- Archivio pre/final e manifest SHA-256:
  `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/Private Regions/2026-09-09_persistent_roles`.
- Nessuna installazione REAPER, commit, push o modifica dell'indice ReaPack.


## Solo Recorder — Solo traccia e peak meter, 2026-10-16

- Aggiunto il pulsante `S` sul bordo basso-sinistro del REC: commuta `I_SOLO` della traccia di destinazione; in Telecomando agisce sulla prima armata.
- Rifinitura grafica: S e PRE centrati; S usa il riempimento neutro del lucchetto/PRE da spento e il giallo da acceso.
- Il peak hold del meter è azzurro, mentre il valore resta bianco e viene disegnato sopra l’indicatore.
- Guide IT/EN aggiornate; script e guide installati nel REAPER principale.
- Backup pre-change e hash in `REAPER/ZP_StudioSuite_Backups/solo_recorder_solo_peak_20261016/` e nell’Archivio Storico ZP; report `docs/AVANZAMENTO_solo_recorder_solo_peak_2026-10-16.md`.


## REAPER Italiano (ZP) — Stato traduzione e memoria operativa, 2026-10-18

- **Memoria dedicata**: `REAPER_Italiano/MEMORIA_TRADUZIONE_REAPER.md` (oltre al registro cronologico in `gobbo_ricerca_battuta/MEMORIA.md`).
- **File principali**:
  - `REAPER_Italiano/Italiano (ZP).ReaperLangPack` (SHA-256: `dd851a8d886382608ae23e7e537c02404e37743a68a7b570b1a7fbe2d5e38993`)
  - `REAPER_Italiano/catalogo_reaper_it.txt` (**11.753** voci uniche tradotte)
  - `gobbo_ricerca_battuta/strumenti/genera_langpack.py` (generatore con preservazione automatica dei tag ReaPack `; @version 1.0`, ecc.)
  - `gobbo_ricerca_battuta/test/test_langpack.py` (test automatico di integrità)
- **Vincoli obbligatori**:
  - Le 10 sezioni `ACTION_SECTIONS` (`actions`, `midi_actions`, `explorer_actions`, `xfade_actions`, `actions_fmt`, `actions_sub`, `customaction`, `actionlist`, `actiondialog`, `actionlist_synonyms`) restano al **100% commentate (`;`) in inglese** (0/3.689 tradotte).
  - I 16 termini tecnici DAW (`item`, `take`, `marker`, `take marker`, `region`, `track`, `render`, `ripple`, `trim`, `loop`, `edit`, `FX`, `bus`, `send`, `toolbar`, `SRT`) restano **sempre in inglese** (0 occorrenze residue di *traccia/tracce*, *marcatore/marcatori*, *regione/regioni*, *mandata/mandate*, *barra degli strumenti*).
- **Copertura raggiunta su template REAPER 7.82**:
  - `MENU_*` e `*_MENU_*`: **3.579 / 3.579 (100,0%)**
  - `DLG_*` e `*_DLG_*`: **4.367 / 4.367 (100,0%)**
  - `prefs_*_help`: **723 / 723 (100,0%)**
  - `[common]`: **1.970 / 2.028 (97,1%)**
  - Sezioni UI operative (`track`, `item*`, `env*`, `fx*`, `render*`, `routing`, `send*`, `midi*`, `explorer*`, `projbay`, `prefs*`, `toolbar`, `tooltip`, `transport*`, `ruler`, `marker`, `region`, `regmgr*`, `nudge`, `xfade`, `fade*`, `cpumeter`, `screenset`, `glue`, `import`, `saveas`, `missfile`, `projload`, `projsave`, `projsettings`, `recordmode`, `recmenu`, `trackmgr*`, `undohist`, `undoinfo`, `video*`, `wave*`, `vst`, `au`, `clap`, `lv2`, `jsfx*`, `about`, `splash`, `mbox`, `kb*`): **100% tradotte** (7.058 chiavi).
  - Totale chiavi tradotte e scommentate: **17.697 / 22.026 (80,3%)** delle righe non-action.
## Layout locale e ciclo release — 2026-11-09

Memoria condivisa per entrambi i checkout: `../AGENTS.md`. Consultarla prima di operare sulla 2.6.6 online o di preparare una release successiva.

- `ZP/zp-suite-2.6.6-online` è il worktree pulito e detached al tag immutabile `v2.6.6`; usarlo solo come riferimento della release pubblicata.
- `ZP/zp-suite-2.6.7` è il checkout principale, ramo locale `release/2.6.7`, derivato da `v2.6.6`. La REAPER locale è la sorgente beta di riferimento per i file aggiornati; importare le differenze verificate e registrarle in `docs/PROVENIENZA_2.6.7.md`.
- Gli altri checkout e il backup precedente sono archiviati in `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/2026-11-09_Consolidamento/`, con bundle Git e snapshot del lavoro non committato.
- Dopo la pubblicazione della 2.6.7, conservare il tag `v2.6.6` come riferimento storico; creare il ramo di preparazione 2.6.8 dal nuovo tag `v2.6.7` e importare soltanto le differenze dei componenti modificati. Le versioni dei singoli componenti ReaPack restano indipendenti dalla versione della Suite.
- Procedura dettagliata per i cicli successivi: `docs/RELEASE_WORKFLOW.md`.
- Nessun commit, push, tag o aggiornamento ReaPack senza richiesta esplicita di Paolo.

## Decisione di Paolo — 2026-11-19

- ZP Magic Voice LAB.jsfx 1.2.0-lab3 è la versione corretta e destinata alla distribuzione.
- ZP Magic Voice.jsfx 1.2.0 è un prototipo archiviato in archivio_prototipi/ e ignorato da ReaPack; non reimportarlo dalla copia installata in REAPER.
- SHA-256 del prototipo: eb94cf4d204cdae8dacc671442e6a465c9fcc7504163af541c764d99348b4ddb. Snapshot indipendente sul LaCie nella cartella 2026-11-18_MagicVoice_LAB3_e_Zoom_JSFX/candidata_2.6.7_jsfx/.

## STORICO — ZP Magic Voice (v1.2.0 / LAB 3) e Grafica Zoomabile su tutta la Suite JSFX — 2026-11-18

- **`ZP Magic Voice LAB.jsfx` (`1.2.0-lab3`) e `ZP Magic Voice.jsfx` (`1.2.0`)**:
  - Tarati sulle misure strumentali dirette dell'Audio Unit `MagicFlow` (vedi rapporto e JSON in `../zp-jsfx-lab/misure/2026-11-18_MagicFlow_Dynamic_EQ/` e memoria in `../zp-jsfx-lab/MEMORIA_MAGIC_VOICE_LAB.md`) e validati da Paolo in produzione sul podcast:
    - `Input Level` (`-24.0 .. 0.0 dB`, default `-18.0 dB`, `MAGIC 1 = -14.7 dB`) auto-compensato sul percorso lineare (pilota il drive dei detector senza cali di volume lineare e senza il picco spurio da +13 dB / 213 ms dell'AU originale).
    - `Dynamic EQ` a 5 bande coerenti di fase (2 SVF), `Tone EQ` (`A..D`) + `Mid Bump` fittati sull'AU, `Dynamic Balance` (`A/B`) upward/downward leveler multibanda misurato sull'AU.
    - `DRC` con 4 colonne separate graficamente e `SOLO A..D` a molla (attivo solo su banda accesa, preascolto mentre si toccano i 3 rotori `THR / HP / LP`, sgancio automatico a 10s).
    - Vista `JSFX` scorrevole dentro `@gfx` con barra `FULL | MINI | JSFX` sempre fissa in alto.
- **Grafica zoomabile proporzionale (`zp_sc`) su tutti i 15 file JSFX della `ZP Suite 2.6.7` (`ZP Voce`, `ZP Master`, `ZP Misura`, `ZP Lab`)**:
  - Tutte le sezioni DSP (`@slider`, `@block`, `@sample`) sono rimaste bit-identiche al 100% agli originali pre-zoom.
  - Allineati i file tra `zp-suite-2.6.7` e `/Users/paolob/Library/Application Support/REAPER/Effects/ZP Suite/`.
  - Backup pre-zoom, snapshot candidata e `SHA256.txt` archiviati in `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/2026-11-18_MagicVoice_LAB3_e_Zoom_JSFX/`.

## Zoom proporzionale Lua (ZP_GfxScale.lua), restyling Project Viewer e icone toolbar — 2026-11-19

- **Zoom proporzionale su 24 finestre Lua (`ZP Studio Suite/ZP_GfxScale.lua` + `ZP Studio Suite/ZP_UI.lua`)**:
  - Modulo comune `ZP_GfxScale.lua` (`-- @noindex`, dichiarato `[nomain] ZP_GfxScale.lua` nel `@provides` di `00_Apri_Help_ZP_Studio_Suite.lua`). Se `ZP_GFX_SCALE_FN(w, h)` è definita, avvolge `gfx` traducendo coordinate, dimensioni, mouse e font logici rispetto alla scala della finestra; a fattore `1` (o assenza di `ZP_GFX_SCALE_FN`) restituisce direttamente `real` / comportamento nativo identico. Espone `gfx._real` per lettura/salvataggio dimensioni reali in `ExtState` (`17`, `25`, `36`) e wrappa `gfx.setclip` solo se presente in `real`.
  - **24 script abilitati allo zoom**: `01_Importa_Video_SRT.lua`, `04_Crea_Marker_Item.lua`, `05_Aggiorna_SRT_Video.lua`, `07_Note_Personaggio.lua`, `08_Esporta_SRT.lua`, `13_Info_Item_SRT.lua`, `17_Crea_Regioni_Export_da_Item_Nominati.lua` (rimosso lo snap-back fisso a `980x620`), `18_Project_Viewer.lua` (`lo = zp_docked and 1.0 or 0.8` su base `920x620`), `19_Report_Minuti_Voce.lua`, `20_Importa_Cartelle_Video_Mixdown.lua`, `22_Pulisci_Code_Silenzi_e_Separa_Item.lua`, `23_ZP_Chain_Builder.lua`, `24_ZP_Probe_Guard.lua`, `25_ZP_SOLO_Recorder.lua`, `29_ZP_Trascrizione.lua`, `30_ZP_SRT.lua`, `31_SRT_da_Marker_Audio.lua`, `33_Benvenuto_Controllo_Installazione.lua`, `34_ZP_Set_Comandi.lua`, `35_ZP_Colori.lua`, `36_ZP_Montaggio_Parlato.lua`, `37_ZP_Consolidate.lua`, `render_copy/ZP_RenderCopy.lua`, `remote/ZP_Remote_Crea_Pacchetto.lua`.
  - **4 script con `gfx.init` esclusi intenzionalmente**: `02_Gobbo_Verticale.lua` e `03_Gobbo_Orizzontale.lua` (già fluidi/fullscreen con `master_font_size`), `05_worker_Gestione_SRT.lua` (`@noindex`, worker batch), `ZP_Xlsx_Copione.lua` (helper `0x0` invisibile per `gfx.showmenu`).
  - **Invariante Lua 200 locali su `25_ZP_SOLO_Recorder.lua`**: le 6 costanti `MINI_W..EXPANDED_H` sono state raccolte nella tabella `WIN_SIZE` e `ok_ui` è stata chiusa in un blocco `do ... end`, scendendo a 196/200 locali nel chunk principale e preservando l'ancoraggio al bordo superiore macOS nei cambi vista (`set_mode`) tramite `gfx._real`.
- **Restyling `18_Project_Viewer.lua`**:
  - Griglia pulsanti compatta **3×2** (`Refresh`, `Dock`/`Float`, `Spazio` su riga 1; `Click`, `Marker`, `Regioni` su riga 2); rimosso il pulsante `Scroll` e lo stato morto `invert_h_scroll` (causa della mancata inversione verticale corretta separatamente). Pulsante `?` adattivo senza sovrapposizioni fino a dock stretti (`320 px`), credit `ZP_UI` spostato sotto riga 2 (`credit_offset = 65`) e barra info blue pulita sopra la tabella.
  - Colonna **`Tipo`** fissa a sinistra (`94 px` scalati) con separatore verticale; scorrono orizzontalmente solo `Nome | Start | End | Durata` con clipping UTF-8 carattere per carattere (`draw_scroll_text`) e clipping rettangoli (`draw_scroll_rect`). Larghezze auto-adattate sui nomi visibili (`140..440 px`) e ridimensionabili trascinando i separatori nell'intestazione (doppio clic reset ad auto, persistenza `ExtState` `col_*_w`).
- **Fix Actor/Note e icone toolbar**:
  - `07_Note_Personaggio.lua`: corretta sovrapposizione verticale sotto il sottotitolo.
  - `tools/sincronizza_reaper.sh` + `32_Installa_Toolbar_ZP.lua`: mirroring automatico dei `.png` in `ZP Studio Suite/icons/` (1× e `200/`, esclusi `.svg`) dentro `Data/toolbar_icons/`, e copia non distruttiva delle icone mancanti in `install_missing_icons` del 32 (inclusa `ZP_tbB_37_Consolidate.png`).
- **Verifiche e stato release**:
  - Regressione `gobbo_ricerca_battuta/test/test_gfx_scale.lua` (35 controlli) integrata in `run_all.sh`; `run_all.sh` e `fumo_tutte.sh` superati dopo la promozione; archivio pre/post con `SHA256.txt` in `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/2026-11-19_Zoom_Lua_e_Project_Viewer/`.
  - Candidata `2.6.7` su `release/2.6.7` consolidata e pronta al lancio (sincronizzata con REAPER locale; pubblicazione/merge su `master`, tag `v2.6.7` e `reapack-index` in attesa del via esplicito `"pubblica"` di Paolo).

## Preparazione ZP Studio Suite 2.6.8 (`release/2.6.8`) — 2026-11-20

- **Componenti aggiornati/aggiunti su `release/2.6.8` e sincronizzati nel REAPER locale (byte-identici via `SHA-256`)**:
  1. `ZP Misura/ZP BrownSlope Prism.jsfx` (`1.1`, SHA-256 `ac5d71847022b695879bd29cce2e7f33d772edc8332a48fdb6a18bc95df2c13e`): restyling comunicativo (`±1,5 / ±3 dB` corridoio verde, curva smussata, traccia `Live`, barre bipolari per zona, livella pendenza, griglia adattiva, Scuro/Chiaro; DSP/slider/serialize intatti). Rimossa da REAPER la copia duplicata obsoleta in `ZP Lab/` (`2e2ba9c6`) con migrazione preset/FXChain/ProjectTemplates (`2026-11-20_Rimozione_Duplicato_ZPLab`).
  2. `ZP Voce/ZP Magic Voice LAB.jsfx` (`1.2.3`, SHA-256 `43a8d2f1e9d58d8451a20ff6af68d7d25226ff5dda81d2e20ca5512c3b92f70c`): rotori DRC `FREQ` + `OCT` retrocompatibili sugli slider `HP/LP`, monitor reali continui su `DRC` (con linea verticale `fc` evidenziata sul colore del modulo e punto apice attivo), `DYN EQ` (`±5 / ±12 dB`) e `DYN BAL` (`±6 / ±12 dB`). Allineato anche in `zp-jsfx-lab/`.
  3. `ZP Lab/ZP Click & Attack Softener.jsfx` (`0.1`, `@noindex`, SHA-256 `a5ddc3f1e8295ea58e99294245ecc4fd6fde7ee6c5bac749ee5af654fbb6e057`): prototipo de-click/softener in lavorazione, escluso da ReaPack (`ZP Lab/LEGGIMI.txt`, `docs/IN_MATURAZIONE.md`), sincronizzato in `ZP Lab/` e `zp-jsfx-lab/`.
  4. `ZP Misura/ZP Loudness Meter Multichannel.jsfx` (`45.0`, SHA-256 `5825415bcb833b1cd2b90f830dad0bdb4bf45a948b843c205e861504dd2db893`): nuova GUI vertical-first anti-deriva (`268×580`, leggibile fino a `180 px`), `TARGET` libero + `SEGUI QUI` (`LOCK NOW`), 4 scorciatoie (`-23/-18/-16/-14`), `LUFS-I` hero + livella `±6 LU`, griglia 2×2 sempre visibile (`TRUE PK` cliccabile reset picchi/clip), meter con peak-hold + `TP RED`, colonna `S/I` con fascia verde, nastro `DERIVA 60s` congelato in pausa, 4 viste responsive (incluso embedded `LUFS-I/TP`), cassetto impostazioni e Scuro/Chiaro; DSP BS.1770-4 / True Peak / slider `1..42` / `@serialize` invariati.
  5. `ZP Studio Suite/render_copy/ZP_RenderCopy.lua` (SHA-256 `d6d9cfb5ac07384e61b0c93bc8df887d8bd590af14aad7811802d477fc66d1a9`): pannello `STATO` ora scorrevole con rotella/trackpad, tastiera, scrollbar interattiva, contatore salto in cima e posizione salvata per tab (+ unit test in `gobbo_ricerca_battuta/test/test_render_copy.lua`).
- **Guide & Archivi LaCie**: aggiornati `00_Apri_Help_ZP_Studio_Suite.lua`, `CHANGELOG.md`, `README.md`, `README.it.md`, `help/index.html`, `help/en/index.html`, `help/magic_voice_lab.html`, `help/en/magic_voice_lab.html` e salvate tutte le baseline/snapshot pre- e post-intervento in `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/` (`BrownSlope Prism/2026-11-20_*`, `Magic Voice LAB/2026-11-20_*`, `Click Attack Softener/2026-11-20_*`, `Loudness Meter/2026-11-20_Restyling_v45.0/`).
- **Stato e temi aperti**: `zp-suite-2.6.7` intatto su disco; nessun push, tag o modifica a `index.xml` (si pubblica solo su esplicito `"pubblica"` di Paolo). Resta aperto il confronto richiesto da Paolo per il Master (`ZP Master Pro` vs eventuale `ZP Magic Bus LAB` in `ZP Lab/`).

## ZP Shared Bus v3 — 2026-11-22 (`release/2.6.9`)

- **Specifica**: `docs/SHARED_BUS_V3.md` (`gmem[1000..3583]` su `ZPVoiceoverSharedBus`, retrocompatibile al 100% con v2.20 `0..606` e HSC/Help `3800..`).
- **9 JSFX produttori** (zero tocchi a `@sample`/slider, tutti i nuovi identificatori `zp3_*` minuscoli): `ZP Magic Voice LAB` (`1.2.4`), `ZP Spoken Finish` (`3.10.2`), `ZP BUS Chain` (`1.3.3`), `ZP Voiceover Unified Chain` (`4.1.9`), `ZP Voice-Music Probe` (`1.4`), `ZP Harmonic Space Carver` (`2.6.12`), `ZP Stagekeeper Dialogue Director` (`2.5.3`), `ZP Click & Attack Softener` (`0.2`), `ZP BrownSlope Dynamic Guard` (`0.5.1-assist-dev`).
- **Arricchimento Cue Navigator (`1.16`)**: modulo puro `TeleDir`, Track Directory (`3072..3583`) e Open-FX mailbox (`1008..1012`).
- **Lettore / Vista `CATENA` in `ZP Master Pro` (`2.48`)**: aggregazione ordinata monte->valle, alert `DELTA/SOLO/CHECK`, contesto `Music Probe` / `Carver`, integrazione Target Engine (`finding 6` / `nav_primary_code 7`), apertura FX con clic su riga (se Cue Navigator attivo).
- **Test & Archivi**: `gobbo_ricerca_battuta/test/test_shared_bus_v3.lua`, archivio LaCie pre/final in `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/2026-11-22_Shared_Bus_v3/`. Nessun commit/push/tag/modifica `index.xml`.

## ZP Telemetry Engine e Shared Bus v3.1 — 2026-11-23 (`release/2.6.9`)

- **Servizio dedicato (Cue Navigator intatto)**: `ZP Studio Suite/ZP_Telemetry_Engine.lua` (logica pura) + `ZP Studio Suite/39_ZP_Telemetry_Engine.lua` (UI zoomabile `ZP_GfxScale`, ciclo lento `4 Hz`), registrati nel `@provides` di `00_Apri_Help_ZP_Studio_Suite.lua`. Pubblica sintesi su `gmem[3600..3619]` e subentra per Track Directory/Open-FX solo se Cue Navigator non è attivo.
- **Metro fisso + precedenza Master Tone**: base **Brown `-4.5 dB/oct ±10%`** (`±0.45 dB/oct`, 4 zone `±1.5 / ±3.0 dB`) se `Tone Guard` su Master Pro è spento; se acceso, segue l'orizzonte di `Master Pro` (`gmem[410..425]` + nodo `ptype=13`).
- **JSFX v3.1**: `ZP Voice-Music Probe 1.6` (sganciata da `BUS Chain`, profili `VOICE 85-14k + rumble <80` vs `FULL/MUS+FX 40-14k`), `ZP BrownSlope Prism 1.2` (`ptype=11`), `ZP Loudness Meter Multichannel 45.1` (`ptype=12`), `ZP Master Pro 2.49` (fix `nav_conn_state` senza `BUS Chain`, `ptype=13`, `gmem[410..425]`, badge `TE`). Auto-adattamento `VOICE_ONLY` / `FULL_MIX` e consulenza mascheramento agganciata a `ZP Harmonic Space Carver` (`ptype=8`) senza toccare `Cue Navigator`.
- **Test & Archivi**: `gobbo_ricerca_battuta/test/test_telemetry_engine.lua` (36 verifiche), `test_shared_bus_v3.lua` aggiornato; archivio LaCie in `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/2026-11-23_Telemetry_Engine/`. Nessun push/tag/modifica `index.xml`.

## ZP Master Pro 2.50 (`TRANSPARENT + ENHANCE`) & ZP Audition Noise Monitor 1.0 — 2026-11-24 (`release/2.6.9`)

- **`ZP Master/ZP Audition Noise Monitor.jsfx` (`1.0`)**: simulatore Monitor FX (mai renderizzato, con avviso rosso su tracce ordinarie), 4 profili calibrati (`Auto Città`, `Autostrada`, `Ambiente Rosa`, `Treno/Aereo`), SNR riferito al target LUFS, gate allo stop e ponte `gmem[3670..3683]` con `Master Pro`.
- **`ZP Master/ZP Master Pro.jsfx` (`2.50`)**: switch **`ANALOG | TRANSP`** (`slider67..73`, `slider1..66` e profilo `ANALOG` intatti), nuovo motore originale **Transparent Precision Limiter + `ENHANCE`** (upward-density con gate anti-soffio, Soft Knee, Dual-Stage Auto-Release, True Peak 4× ISP, grafico curva live) + telecomando Monitor FX `NOISE` nella testata. Archivio LaCie: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/2026-11-24_Master_Transparent_AuditionNoise/`.

## Hardening PDC/Lookahead/SR, Rilevamento Comb Cepstrale & Audition Noise 1.1 — 2026-11-24 (`release/2.6.9`)

- **`ZP Master/ZP Audition Noise Monitor.jsfx` (`1.1`)**: calibrazione `norm_g` a 0 dBFS RMS reale (`5.90, 4.01, 8.75, 3.81`), SNR esteso fino a `+6 dB` (`slider3`, tasti `-18..+3 dB`, `gmem[3674]` `-24..+6 dB`), simulatore diffusori Monitor FX su `slider6` (`Studio Flat`, `Auto / Furgone`, `Soffitto Mono`, `Cuffiette Open` con attenuazione passiva `-3.5 dB @ 2.5 kHz` sul rumore esterno), soft-limiter protettivo `-1.0..-0.3 dBFS`, banner ambra e check `srate != last_srate`. UI `Master Pro 2.50` invariata (ampliato solo clamp `aud_send_cmd()`).
- **Hardening Lookahead / PDC / Sample Rate**: `Harmonic Space Carver 2.6.13` (`pdc_delay = 0` con slider a 0; PDC fisso 20 ms quando attivo + dual-tap ring buffer per musica/voice-return e detector SC), `Stagekeeper 2.5.4` (capacità fisse `G_BUF_CAP = 100000`, `LIM_BUF_CAP = 2048` disgiunti `0/2048`, `memset` e `pdc_delay` onesto in `refresh_runtime()`), `Master Pro 2.50` (`max_look_spl=12000;`, `clear_lim_peak_buf()` senza azzerare audio al solo drag lookahead, K-weighting e `lra_tick_rate` al cambio `srate`), più check `srate != last_srate` su `Magic Voice LAB 1.2.5`, `Click & Attack Softener 0.3`, `BUS Chain 1.3.4`, `Voiceover Unified Chain 4.1.10`.
- **Comb Cepstrale (`BrownSlope Prism 1.2`) + `Telemetry Engine`**: analisi cepstrale passiva (`0.33-8 ms`, `gmem[zp3_b+30/+31]`), `rebuild_sr_tables()`, pillola `COMB`, griglia modernizzata con crosshair mouse; `Telemetry Engine` verifica `chain_pdc_mode == 2` con `pdc > 0` e alert `comb:` da Prism. Archivio LaCie: `/Volumes/DISCO LACIE/Archivio_Storico_ZP/ZP Suite/2026-11-24_PDC_Comb_AuditionNoise/`.

## Debug strutturato — 2026-12-18

- Ogni debug segue `docs/debug/PROCEDURA_DEBUG.md` (7 fasi: preparazione, controlli automatici, mappa del rischio,
  checklist per tipo di file, allargare ogni difetto a tutto il repo, rapporto, correzioni solo dopo il via di Paolo, chiusura).
- Partire da `docs/debug/REGISTRO.md`: dà la **base** (commit dell'ultimo debug) e i **difetti aperti** da ricontrollare.
- Fase 1 in un comando: `python3 -I tools/debug_controlli.py --base <commit> --out docs/debug/<data>_controlli.md`
  (file cambiati per fascia, `run_all.sh`, `fumo_tutte.sh`, schemi di errore già incontrati, slider/versioni JSFX,
  `@provides`/help degli script nuovi, template, installatori, confronto con REAPER). Legge soltanto.
- Rapporto da `docs/debug/MODELLO_RAPPORTO.md`. Ogni errore nuovo imparato va aggiunto alla checklist o allo script.
- `fumo_tutte.sh` prova ora 31 finestre, in italiano, in inglese e con un cambio di scheda progetto a metà
  (`ZP_FUMO_SCHEDE=1` in `fumo_finestre.lua`): ogni script nuovo con finestra va aggiunto alla lista.
- Ogni finestra che legge dati del progetto deve seguire il cambio di scheda (difetto 14 del 18/12, 9 script corretti):
  vedi la checklist «Progetto e Undo» della procedura.
