# ZP Suite

Una raccolta gratuita e open source di strumenti per REAPER, pensata per voiceover, doppiaggio, podcast, e-learning e broadcast. Riunisce copione e gobbi, gestione SRT, preparazione del progetto, accessibilità e strumenti audio ZP.

**Preferisci l’inglese?** Leggi il [README in English](README.md). La Suite è disponibile in italiano e in inglese.

## 2.7.0 · novità dalla 2.6.9

- **[46 ZP Glue Across Lanes](ZP%20Studio%20Suite/help/index.html#tool-46)** si trova in **ZP Strumenti** sulla toolbar 32. Seleziona gli item e, se serve, un intervallo. La somma resta sulla traccia. Su più tracce controlli la destinazione prima di confermare.
- **[45 XML Sidecar](ZP%20Studio%20Suite/help/index.html#tool-45)** in **ZP Strumenti** esporta una scheda XML per progetto o per regione. I profili riutilizzabili restano sul computer.
- **[47 ZP Spazia Item](ZP%20Studio%20Suite/help/index.html#tool-47)** in **ZP Strumenti** inserisce una distanza uniforme in secondi fra gli item selezionati (default 10 s), tenendo uniti i gruppi interi anche su più tracce.
- La [toolbar](ZP%20Studio%20Suite/help/toolbar.html) parte dal progetto e dai gobbi. Tra i 18 pulsanti trovi **41 De-Breath**; **Actor / Note**, **Finestra Video**, **Video da tab in sfondo** e **42 Monitor Tally** si aprono da **43 ZP Strumenti**. De-Breath e Tally sono pacchetti separati.
- I gobbi consentono la lettura manuale e la modifica della ricerca. **20 Importa cartelle** memorizza più cartelle per progetto. **30 SRT** chiede conferma delle operazioni. **37 Consolidate** cerca anche gli altri file spostati sotto la stessa cartella.
- **44 Carica riferimento** analizza un file per BrownSlope Prism. Si aggiungono De-Breath Live, M-S Phase Matrix, Phase & Time Align e Reverb TSAR. Cambiano anche le catene vocali, i template VoiceOver e Mix-Spot e gli ascolti di controllo. [Tutte le modifiche e le versioni dei componenti](CHANGELOG.md).

## Scegliere la lingua

Dopo l’installazione o un aggiornamento, apri **33 Benvenuto** dalla Action List di REAPER. Alla voce **Lingua della Suite**, scegli **Italiano** o **English**. La scelta viene salvata ed è indipendente dalla lingua di REAPER. I pulsanti `?` aprono la guida nella lingua selezionata.

## Installazione con ReaPack

1. In REAPER, scegli **Extensions → ReaPack → Import repositories**.
2. Aggiungi questo indirizzo del repository:

   `https://github.com/capitanpaolone/zp-suite/raw/master/index.xml`

3. Scegli **Extensions → ReaPack → Browse packages**, cerca **ZP** e installa **ZP Studio Suite** e gli effetti ZP che ti servono.
4. Sincronizza i pacchetti per ricevere gli aggiornamenti.

> **Aggiornamento dalla 2.6.9:** la 2.7.0 introduce **10 nuovi pacchetti separati** (tra cui `41 ZP De-Breath`, `42 ZP Monitor Tally`, `ZP De-Breath Live`, `ZP M-S Phase Matrix`, `ZP Phase & Time Align` e la nuova categoria `ZP Reverb` con `ZP Reverb TSAR`). In ReaPack, `Synchronize packages` non scarica automaticamente i pacchetti nuovi: attiva **Install new packages when synchronizing** nelle opzioni del repository (oppure selezionali da **Browse packages** cercando `ZP`), poi rilancia **`32 Installa Toolbar ZP`** (18 pulsanti, con backup automatico del menu; catene e preset personali restano intatti) e aggiorna **ZP Speech** da **`33 Benvenuto`**.

La Suite funziona anche con un’installazione pulita di REAPER. SWS, js_ReaScriptAPI e OSARA sono facoltativi: aggiungono funzioni quando disponibili.

## Contenuto

- **ZP Studio Suite** — gobbi, import/export e reference SRT, strumenti di progetto, preparazione mixdown, report minuti voce, Voice Cleaner e flussi accessibili.
- **ZP Voce** — catene vocali, strumenti per dialoghi e gestione voce/musica.
- **ZP Master** — strumenti per mastering e confronto timbrico.
- **ZP Misura** — loudness meter, oscilloscopio, sonde passive del segnale e ZP BrownSlope Prism, analizzatore passivo della pendenza brown.
- **ZP Reverb** — ZP Reverb TSAR, riverbero algoritmico ispirato al Softube TSAR-1R (non affiliato a Softube), e l'azione che sostituisce i Softube TSAR-1R di un progetto (dalla 2.7.0).

La 2.6.6 estende la copia automatica e Sincronizza ora di Render & Copy a Windows (serve js_ReaScriptAPI) e Linux (servono find e stat). La 2.6.5 aggiorna la guida del Solo Recorder per chiarire il collegamento tra i pacchetti creati con ZP Remote e Dubbertools. La 2.6.4 ha aggiunto Render & Copy, il collegamento Dubbertools in SOLO Web e il tool REAPER di ZP Remote per esportare pacchetti e importare consegne. Per l’export ZP Remote servono Python 3 e ffmpeg.


La 2.6.7 distribuisce **ZP Magic Voice LAB 1.2.0-lab3**, l’unica versione corretta, come effetto separato della categoria **ZP Voce**. **ZP Magic Voice 1.2.0** senza suffisso LAB è un prototipo archiviato ed escluso dal pacchetto. Per installarlo, seleziona ZP Magic Voice LAB in ReaPack insieme a ZP Studio Suite. [Guida pratica](ZP%20Studio%20Suite/help/magic_voice_lab.html).

La versione 2.6.8 include: **Fissa negli item** trasferirà solo i marker selezionati sulla timeline; quelli operativi, come i cue `#HSC` di Harmonic Space Carver, resteranno al loro posto. Include inoltre **ZP Magic Voice LAB 1.2.3** (rotori DRC `FREQ` centro + `OCT` ottave retrocompatibili, monitor reali continui su `DRC`, `DYN EQ` `±5 / ±12 dB` e `DYN BAL` `±6 / ±12 dB`, delta globale lampeggiante con auto-off a 30 s, `D·MOLLA` esteso per singolo stadio, suggerimenti su blocchi da 4 s di parlato attivo, tema solo cromatico `CHIARO / SCURO` e controlli DRC sempre visibili), **ZP BrownSlope Prism 1.1** (corridoio verde `±1,5 / ±3 dB`, riempimento differenziale caldo/freddo, traccia `Live`, barre bipolari per zona, livella pendenza e tema Scuro/Chiaro), **ZP Loudness Meter Multichannel 45.0** (GUI vertical-first anti-deriva con `TARGET` libero + `SEGUI QUI` / `LOCK NOW`, fascia verde `±LU`, nastro `DERIVA 60s` congelato in pausa, peak-hold reale, 4 viste responsive incluso embedded TCP/MCP con `LUFS-I`/`TP` e tema Scuro/Chiaro) e lo **storico scorrevole** nel pannello `STATO` di **ZP Render & Copy**.

La versione 2.6.9 introduce lo **ZP Shared Bus v3.1**, il nuovo **`39 ZP Telemetry Engine`**, il nuovo **`ZP Spoken Finish Pro 1.0.0`** (affiancato al classico `ZP Spoken Finish 3.10.2` con modulo `MAGIC` `VELVET · AIR SILK · 3D FOCUS`), **`30 ZP SRT 2.0`** (stazione sottotitoli unificata a 4 schede con `Accorpa item brevi`), due **Project Templates** calibrati (`-18 LUFS` VoiceOver e `-8 LUFS` Mix-Spot), **`ZP Master Pro 2.52`** (profilo trasparente `TRANSP` + `ENHANCE` + `PRECLIP 2×` + preset `SPT -8 LUFS` e scheda **CATENA**), **`ZP BUS Chain 1.3.7`** (`LA2 GRAY` calibrato su Teletronix LA-2A Gray + `PAD -6` + oversampling `2×`), **`ZP Magic Voice LAB 1.2.7`** (trasparenza lineare `20 kHz` con 2× sul solo residuo e 5 cartucce hardware calibrate su riferimenti UAD), **`ZP Click & Attack Softener 1.4`** (stadio spettrale STFT `MICRO-CLICK` a tasche locali `~940 Hz`, controllo continuo `Freq Skew` `Low ↔ Air` e `Micro %` automatizzabile), **`ZP Loudness Meter Multichannel 45.3`**, **`ZP BrownSlope Prism 1.2`** (rilevamento comb filtering cepstrale), **`ZP Audition Noise Monitor 1.1`** (Monitor FX) e l'identità grafica unificata di prodotto (`latocardioide.it · dubbertools.com`) su tutte le finestre Lua, JSFX e guide IT/EN.

La ZP Studio Suite 2.6.7 aggiunge ZP Consolidate, che raccoglie in Media le sorgenti dei take e gli SRT/VTT registrati nel progetto senza convertire i media. L’elenco completo delle modifiche è nel [changelog](CHANGELOG.md).

## Pacchetti separati

Dalla versione 2.6.9 questi pacchetti sono usciti dalla BETA (2026-11-26); requisiti e limiti restano quelli indicati.

- **ZP Clean & Paint**: ReaPack installa le action REAPER. Il motore ZP Voice Model Lab, l'ambiente Python, i preset e i modelli restano esterni; servono installazione e percorso configurato.
- **ZP Montaggio Parlato**: richiede ZP Studio Suite e ZP Speech dal 33 Benvenuto; la versione corrente è collaudata su macOS. PDF: `pdftotext` (Poppler). Incolla: SWS.
- **ZP BrownSlope Dynamic Guard** e **ZP Click & Attack Softener**: effetti separati, da provare su sessioni e copie di lavoro. Il Cue Navigator serve solo per il pulsante `?` e la guida.

ZP Speech (il motore di trascrizione usato da Trascrivi, 29) non è nel pacchetto ReaPack: si installa dal Benvenuto (33), che lo scarica da GitHub. Su macOS usa MacWhisper o OpenAI Whisper; su Windows e Linux usa OpenAI Whisper locale ed è ancora **sperimentale**.

## Guide e sorgenti

- [Guida italiana della Suite](ZP%20Studio%20Suite/help/index.html)
- [Guida dei pacchetti separati](ZP%20Studio%20Suite/help/lab.html)
- [English Suite guide](ZP%20Studio%20Suite/help/en/index.html)
- [Lato Cardioide — Strumenti](https://latocardioide.it/strumenti/)
- [Indice del repository ReaPack](https://github.com/capitanpaolone/zp-suite/raw/master/index.xml)

La descrizione del pacchetto ReaPack e le note di rilascio sono in italiano e in inglese. Il README principale di GitHub è in inglese; chi preferisce l’italiano può scegliere questo file e impostare la lingua della Suite da **33 Benvenuto**.

## Licenze e manleva di responsabilità

La maggior parte dei componenti è distribuita con licenza **GPL-3.0-or-later**; alcuni meter derivati da REAPER sono **LGPL-2.1-or-later**. Vedi [LICENSE](LICENSE), [LICENSE-LGPL-2.1.txt](LICENSE-LGPL-2.1.txt) e [NOTICE.md](NOTICE.md).

**Esclusione di garanzia (software fornito «così com'è»):** la ZP Suite è software gratuito e open source distribuito **senza alcuna garanzia**, espressa o implicita, incluse le garanzie implicite di commerciabilità o idoneità a uno scopo particolare (ai sensi delle sez. 15–16 della GNU GPLv3). L'uso in produzione avviene sotto la responsabilità dell'utente: prima di operare su sessioni o consegne importanti, conserva sempre copie di sicurezza dei progetti e verifica i file esportati. L'autore non risponde di eventuali danni diretti o indiretti, interruzioni di lavoro o perdite di dati derivanti dall'uso o dall'impossibilità d'uso della Suite.
