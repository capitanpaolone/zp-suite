# ZP Studio Suite 2.7.0 in preparazione

## Verifica del 18 dicembre 2026

Il tag pubblico v2.6.9 e master puntano a c626c1a. La versione ReaPack del metapacchetto su quel tag è 2.6.9.1. Il ramo release/2.7.0 parte da questa base. Il commit e721676 contiene la prima candidata. Prima di intervenire, la sincronizzazione in prova ha trovato 462 destinazioni identiche, comprese le modifiche locali di XML Sidecar poi registrate in 09a8e3b.

| Provenienza | Contenuto nella candidata |
| --- | --- |
| Candidata locale, 15 file in c49e1b3 | Gobbi, editor, importazione, ordine della toolbar e relativo test, template, metapacchetto e azione 44. Prism 1.3.1, Dynamic Guard 0.6.0-assist-dev, Cue Navigator 1.18, BUS Chain 1.3.9 e Voiceover Unified Chain 4.2.0. |
| Modifiche locali della candidata, 09a8e3b | XML Sidecar 45, finestra 43, metapacchetto, generatore, due icone e test. I profili restano locali. |
| ZP Suite by Paolo Balestri, azione locale ZP Glue Across Lanes 1.0.0 del 18 dicembre | SHA-256 `c6941a9f47c6bafe3b85d975cbad88225d8e887ea7fdcaf1f5b9618ee88f521b`. La revisione interna 1.1.0 è l’azione 46 del metapacchetto 2.7.0. Usa ZP_UI, ZP_GfxScale e il catalogo inglese della Suite. |
| Generatori delle icone e delle guide | Icona 46 a tre stati nelle due risoluzioni. Le guide toolbar IT/EN seguono i 21 pulsanti del 32. Il 46 è nella finestra 43, senza nuove assegnazioni di tasti. |

## Verifiche e limiti

Su REAPER 7.86 per macOS, istanza e progetto temporanei, audio sintetico a 48 kHz. Casi di prova con lane, traccia ordinaria, tagli interni, silenzio ai bordi e nove frammenti alternati fra due tracce. Le risposte alle conferme sono simulate. Verificati anche annullamento, selezione cambiata, item in mute, intervallo vuoto e ripristino in caso di errore. Nessun materiale audio di produzione nel repository.

Il controllo di distribuzione non sostituisce le prove di ascolto dei singoli JSFX o le prove su Windows e Linux. L’indice pubblico viene aggiornato nel ciclo di pubblicazione.

Il controllo finale comprende 39 test Lua, compresa la simulazione del clic sulla seconda riga del 43 con dimensioni nuove e salvate. In REAPER 7.86 sono stati eseguiti 13 scenari di Glue. Per gli otto risultati audio sono stati controllati il numero di campioni e i livelli di riferimento. Controllo ReaPack 1.2.6 su 137 pacchetti senza errori.

## Pacchetti cambiati rispetto a v2.6.9

Versioni lette dai file del ramo e del tag. I moduli interni con `@noindex` seguono la versione del loro pacchetto. Per le funzioni e i dettagli di utilizzo vedi il [changelog](../CHANGELOG.md) e la [guida della Suite](../ZP%20Studio%20Suite/help/index.html).

| File del pacchetto | v2.6.9 | Candidata 2.7.0 |
| --- | --- | --- |
| `ZP Lab/ZP BrownSlope Dynamic Guard.jsfx` | 0.5.2-assist-dev | 0.6.0-assist-dev |
| `ZP Lab/ZP Click & Attack Softener.jsfx` | 1.4 | 1.6 |
| `ZP Master/ZP Audition Noise Monitor.jsfx` | 1.1 | 1.2 |
| `ZP Master/ZP M-S Phase Matrix.jsfx` | Nuovo | 1.0.0 |
| `ZP Master/ZP Master Pro.jsfx` | 2.52 | 2.53 |
| `ZP Master/ZP Phase & Time Align.jsfx` | Nuovo | 1.0.1 |
| `ZP Master/ZP Reference Tone Mirror EQ Pro.jsfx` | 1.0.0 | 1.0.1 |
| `ZP Misura/ZP BrownSlope Prism.jsfx` | 1.2 | 1.3.1 |
| `ZP Misura/ZP Loudness Meter Multichannel.jsfx` | 45.3 | 45.4 |
| `ZP Misura/ZP Oscilloscope 16ch.jsfx` | 12.3 | 12.3.1 |
| `ZP Misura/ZP Voice-Music Probe.jsfx` | 1.6 | 1.6.1 |
| `ZP Reverb/ZP Reverb TSAR.jsfx` | Nuovo | 1.1.0 |
| `ZP Reverb/ZP_Sostituisci_TSAR-1R_con_ZP_Reverb_TSAR.lua` | Nuovo | 1.2.0 |
| `ZP Studio Suite/00_Apri_Help_ZP_Studio_Suite.lua` | 2.6.9.1 | 2.7.0 |
| `ZP Studio Suite/36_ZP_Montaggio_Parlato.lua` | 0.2.1 | 0.2.2 |
| `ZP Studio Suite/41_ZP_DeBreath.lua` | Nuovo | 1.1.6 |
| `ZP Studio Suite/42_ZP_Monitor_Tally.lua` | Nuovo | 1.1.0 |
| `ZP Studio Suite/ZP De-Breath - Chiudi Razor (4 punti).lua` | Nuovo | 1.0 |
| `ZP Studio Suite/ZP De-Breath - Riapri Razor (0 dB).lua` | Nuovo | 1.0 |
| `ZP Studio Suite/ZP Onda originale (attiva-disattiva).lua` | Nuovo | 1.0 |
| `ZP Voce/ZP BUS Chain.jsfx` | 1.3.7 | 1.3.9 |
| `ZP Voce/ZP Clean & Paint.lua` | 1.0.2 | 1.0.3 |
| `ZP Voce/ZP De-Breath Live.jsfx` | Nuovo | 1.0.0 |
| `ZP Voce/ZP HSC - Mostra tracce voce.lua` | 1.1 | 1.2 |
| `ZP Voce/ZP HSC Cue - Aggiungi o togli.lua` | 1.3 | 1.4 |
| `ZP Voce/ZP HSC Cue - Annulla.lua` | 1.3 | 1.4 |
| `ZP Voce/ZP HSC Cue - Precedente.lua` | 1.2 | 1.3 |
| `ZP Voce/ZP HSC Cue - Riallinea.lua` | 1.1 | 1.2 |
| `ZP Voce/ZP HSC Cue - Successivo.lua` | 1.2 | 1.3 |
| `ZP Voce/ZP Harmonic Space Carver Cue Navigator.lua` | 1.17 | 1.18 |
| `ZP Voce/ZP Harmonic Space Carver.jsfx` | 2.6.13 | 2.6.14 |
| `ZP Voce/ZP Magic Voice LAB.jsfx` | 1.2.7 | 1.2.8 |
| `ZP Voce/ZP Spoken Finish Pro.jsfx` | 1.0.0 | 1.0.1 |
| `ZP Voce/ZP Spoken Finish.jsfx` | 3.10.2 | 3.10.2.1 |
| `ZP Voce/ZP Stagekeeper Dialogue Director.jsfx` | 2.5.4 | 2.5.5 |
| `ZP Voce/ZP Subliminal Presence Layer White.jsfx` | 3.2.4 | 3.2.5 |
| `ZP Voce/ZP Voiceover Unified Chain.jsfx` | 4.1.10 | 4.2.0 |
