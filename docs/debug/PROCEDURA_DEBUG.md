# Procedura di debug ZP Suite

Scopo: ogni debug parte dallo stesso punto, segue gli stessi passi e lascia le stesse tracce.
Così non dipende da cosa viene in mente quel giorno.
Vale per Paolo e per qualunque agente (Claude, Codex).

File di questa cartella:

| File | A cosa serve |
|---|---|
| `PROCEDURA_DEBUG.md` | questo metodo |
| `REGISTRO.md` | elenco dei debug fatti, base di ciascuno, difetti ancora aperti |
| `MODELLO_RAPPORTO.md` | lo scheletro da copiare per ogni nuovo rapporto |
| `AAAA-MM-GG_debug_<versione>.md` | i rapporti |
| `../../tools/debug_controlli.py` | i controlli meccanici, in un solo comando |

---

## Le 7 fasi

### Fase 0 — Preparazione (5 minuti)

1. Leggi `REGISTRO.md`.
   - La **base** è il commit dell'ultimo debug chiuso: si esamina solo quello che è cambiato dopo.
   - Ricopia nel nuovo rapporto i **difetti aperti**: vanno ricontrollati.
2. Controlla che il worktree sia pulito (`git status`). Se non lo è, chiedi a Paolo se il lavoro in corso fa parte del debug.
3. Copia il modello: `cp docs/debug/MODELLO_RAPPORTO.md docs/debug/AAAA-MM-GG_debug_<versione>.md`.
4. Nessuna modifica al codice in questa fase e nelle fasi 1–4: **il debug legge, non corregge**.

### Fase 1 — Controlli automatici (un comando)

```bash
python3 tools/debug_controlli.py --base <commit-base> --out docs/debug/AAAA-MM-GG_controlli.md
```

Lo script:
- elenca i file cambiati per tipo;
- lancia `run_all.sh` e `fumo_tutte.sh`;
- esegue i controlli statici della sezione «Controlli dello script».

Ogni riga `ATTENZIONE` va spiegata nel rapporto: o è un difetto, o un falso positivo con il motivo scritto.

### Fase 2 — Mappa del rischio

Prima di leggere il codice, ordina i file cambiati in tre fasce. Si legge dalla prima:

| Fascia | Cosa ci finisce | Come si legge |
|---|---|---|
| **A** | script e plugin **nuovi**; codice che scrive su disco, sul progetto o nella cronologia Undo; installatori; DSP che cambia il suono | riga per riga, tutto |
| **B** | funzioni nuove in file esistenti; moduli comuni (`ZP_UI`, `ZP_GfxScale`, `ZP_SRT_Engine`…) perché li usano molti script | il diff, più le funzioni toccate per intero |
| **C** | sola grafica, testi, help, icone, changelog | il diff |

Un modulo comune cambiato è sempre almeno fascia **B**, anche se la modifica sembra piccola.

### Fase 3 — Lettura con checklist

Per ogni file si scorre la checklist del suo tipo (sezione «Checklist»). Se una voce non si applica, si va avanti senza scriverla.

### Fase 4 — Allargare ogni difetto

Per **ogni** difetto trovato, prima di scriverlo:

1. Chiediti qual è il *tipo* di errore, non il caso singolo. Esempio: «il campo di testo accetta i codici dei tasti speciali».
2. Cerca lo stesso schema in **tutto** il repository, anche nei file non cambiati.
3. Nel rapporto scrivi tutti i file colpiti, segnando quali c'erano già prima.

Il 18/12 questa fase ha trovato il difetto in 5 file in più. È il passo che rende il debug completo invece che casuale.

### Fase 5 — Rapporto

- Ogni difetto ha:
  - gravità;
  - file e riga;
  - cosa succede all'utente;
  - correzione proposta;
  - stato.
- **Gravità:**
  - **ALTA**: perdita di dati, funzione rotta in uso normale, audio sbagliato;
  - **MEDIA**: risultato sbagliato o fastidio ricorrente;
  - **BASSA**: caso raro, estetica, robustezza;
  - **DOC**: guida o testi non allineati al comportamento;
  - **NOTA**: osservazione senza difetto.
- Sezione «Letti senza difetti»: dice cosa è stato coperto, così il debug dopo non lo rifà.
- Sezione «Da verificare a mano»: tutto quello che serve REAPER vero, Windows o l'ascolto, come caselle da spuntare.
- Il rapporto si **consegna a Paolo** e ci si ferma: si corregge solo dopo il suo via, anche solo su una parte.

### Fase 6 — Correzioni (solo dopo il via di Paolo)

1. **Archivio prima:** copia dei file da toccare in `Archivio_Storico_ZP/ZP Suite/<data>_<nome>/pre-change_<commit>/` con `SHA256.txt`.
2. Correggi un difetto alla volta.
   - Dove si può, aggiungi un test in `gobbo_ricerca_battuta/test/` che fallirebbe senza la correzione.
   - Se una funzione pura serve al test, spostala prima di `if not reaper then return M end`.
3. Rilancia la fase 1. Tutto deve tornare OK.
4. Sincronizza: `bash tools/sincronizza_reaper.sh "<REAPER>"` e poi `--prova`, che deve dire 0 da aggiornare.
5. Se c'è un pacchetto (Windows o altro), rifallo dal repo, mai a mano.
6. **Archivio dopo:** `final_<nome>/` con file corretti, `git diff` e `SHA256.txt`.
7. Aggiorna il rapporto: colonna Stato e «Da verificare a mano».
8. Commit solo se Paolo lo chiede.

### Fase 7 — Chiusura

- In `REGISTRO.md` aggiungi una riga:
  - data;
  - base;
  - commit esaminato;
  - commit delle correzioni (quando esiste);
  - numero di difetti.
- Aggiorna l'elenco dei **difetti aperti**.
- La base del prossimo debug è il commit che contiene le correzioni. Se non sono ancora in un commit, scrivilo nel registro.
- Se il debug ha insegnato un errore nuovo, aggiungilo alla checklist qui sotto o allo script. Così la procedura migliora a ogni giro.

---

## Checklist

### Script Lua (REAPER)

**Struttura**
- [ ] `luac -p` OK. Il chunk principale ha meno di 200 `local` (limite di Lua).
- [ ] Nessuna riga che comincia con `(`: Lua la legge come chiamata della riga prima, e `luac -p` non se ne accorge.
- [ ] Le variabili globali usate sono definite (scansione dello script). Le API REAPER sempre con `reaper.`.
- [ ] Funzioni dei moduli (`UI.`, `ENG.`…) esistenti nel modulo caricato.

**Progetto e Undo**
- [ ] Ogni `Undo_BeginBlock` ha il suo `Undo_EndBlock` anche nei percorsi di errore (`pcall`). Lo stesso vale per `PreventUIRefresh(1)` / `(-1)`.
- [ ] Uno script che non deve creare un punto di Undo termina con `reaper.defer(function() end)`.
- [ ] ProjExtState:
  - si scrive nel progetto da cui si è letto (puntatore da `EnumProjects(-1)`, non `0`);
  - si scrive solo se il valore è cambiato, altrimenti il progetto risulta modificato;
  - si gestisce il cambio di scheda progetto con la finestra aperta: si confronta `EnumProjects(-1)` con il progetto letto all'apertura e, se è cambiato, si rileggono i dati (e si annullano modifiche in corso, conferme aperte, analisi), oppure si chiude la finestra con un avviso;
  - al rileggere, i valori mancanti nel progetto nuovo tornano ai predefiniti, non a quelli del progetto di prima;
  - un lavoro in background annota il risultato nel progetto che lo ha avviato, non in quello attivo alla fine.
- [ ] I valori ricavati dal progetto (nome, durata, render) si aggiornano se il progetto cambia: non vanno congelati al primo salvataggio.
- [ ] Durata, frequenza e formato di un file da consegnare vengono dalle impostazioni di **render** (`RENDER_BOUNDSFLAG`, `RENDER_SRATE`, `RENDER_FORMAT`), non dal progetto.

**File e sistema**
- [ ] Scrivere su un file esistente chiede conferma, oppure è dichiarato.
- [ ] Prima di sovrascrivere dati dell'utente se ne fa una copia.
- [ ] Testo scritto in XML, JSON o SRT ripulito: escape e caratteri di controllo.
- [ ] Comandi di sistema:
  - `os.execute` / `io.popen` con `osascript`, `test`, `open`, `xdg-open`, `explorer`, `cmd` sono protetti da un controllo del sistema operativo;
  - su Windows preferire `reaper.ExecProcess` o `CF_ShellExecute`: niente console, percorsi UTF-8.
- [ ] Percorsi con spazi, accenti, `&`, `'`: virgolette corrette per il sistema.
- [ ] Mai `%ERRORLEVEL%` dentro un blocco tra parentesi in `cmd`: usare `&&` / `||`.

**Interfaccia gfx**
- [ ] Tastiera:
  - i codici dei tasti speciali di `gfx.getchar` (freccia su = 30064, F1–F12, Ins…) non vengono inseriti come caratteri;
  - per i caratteri usare `UI.char_from_code`.
- [ ] Finestre che riaprono alla misura salvata usano `gfx.init_saved`. Con `ZP_GfxScale`, `gfx.init` aggiunge l'ingrandimento di apertura.
- [ ] Testi e suggerimenti specifici di un sistema (Cmd, Option, «Finder») mostrati solo su quel sistema.
- [ ] Mouse e modificatori: 4 = Cmd/Ctrl, 8 = Shift, 16 = Alt, 32 = Win/Ctrl.

**Distribuzione**
- [ ] Script nuovo:
  - dichiarato in `@provides` di `00_Apri_Help_ZP_Studio_Suite.lua`;
  - ancora `tool-NN` nell'help IT e EN;
  - icona 1x e 200 se va in toolbar;
  - aggiunto alla lista di `fumo_tutte.sh` se apre una finestra.
- [ ] Script con `@version` propria: versione aumentata rispetto a `index.xml` pubblicato.

### JSFX

**Compatibilità con i progetti esistenti**
- [ ] Slider:
  - nessun indice rinumerato o tolto;
  - i nuovi slider solo in coda;
  - a un `{lista}` si aggiungono valori in fondo, senza cambiare quelli esistenti.
- [ ] `@serialize`: il formato vecchio si legge ancora. Ogni nuovo blocco ha un marcatore e una versione.
- [ ] Con le impostazioni predefinite il percorso audio è identico alla versione prima: confronta il vecchio blocco con il nuovo, `diff -w`.

**Codice**
- [ ] Slider oltre il 64:
  - si notificano con `sliderchange(sliderNN)` / `slider_automate(sliderNN)`, non con la maschera;
  - vale anche nel ciclo di incolla di CPY|PST.
- [ ] Il codice che deve conservare lo stato al Play è protetto in `@init` (`ext_noinit` o una guardia).
- [ ] Cambio di frequenza di campionamento (`srate != last_srate`) gestito in `@block`.
- [ ] Ogni array in memoria ha una base assegnata. `gmem`: nuove celle registrate in `docs/SHARED_BUS_V3.md` senza sovrapposizioni.
- [ ] Coefficienti ricalcolati solo quando servono (`@slider`, `@block`), non a ogni campione.
- [ ] Comportamento dichiarato in `@about` / help uguale a quello che fa il DSP.

**Distribuzione**
- [ ] `@version` aumentata rispetto a `origin/master:index.xml` se il pacchetto è già pubblicato.
- [ ] Riga `author: ZP Suite by Paolo Balestri` subito dopo `desc:`.
- [ ] Template `.RPP` che usano il plugin: numero di slider coerente, plugin presenti nel pacchetto.

### Installatori e pacchetti (`.bat`, `.sh`, `.command`, ZIP)

- [ ] Il contenuto viene dal repo (`sincronizza_reaper.sh` su una cartella di prova), mai copiato a mano.
- [ ] Ogni installazione ha un backup tutto suo: mai riusare la cartella di un'installazione precedente.
- [ ] Prima la copia di sicurezza di **tutti** i file da sostituire, poi la copia: se un backup fallisce ci si ferma
  senza cambiare niente (non basta saltare quel file: la Suite resterebbe mista).
- [ ] Il riepilogo distingue COMPLETATA da INCOMPLETA e il codice d'uscita è diverso da 0 in caso di errori.
- [ ] C'è uno script di ripristino che rimette i file e li verifica (`fc /b`), e l'installatore scrive l'elenco dei file aggiunti.
- [ ] Nessun comando scomparso:
  - `wmic` è stato tolto da Windows 11;
  - preferire PowerShell `Get-Date`.
- [ ] `.bat`:
  - fine riga CRLF;
  - nessun file con `!` nel nome se c'è `EnableDelayedExpansion`;
  - virgolette su tutti i percorsi;
  - dentro un blocco `if (...)` / `for ... do (...)` una `)` chiude il blocco anche nel testo di un `echo`:
    niente parentesi nei testi (o `^)`), percorsi con `!VAR!` e non `%VAR%` (un percorso con `(x86)` rompe il blocco);
    meglio una parte interattiva con `goto` e senza blocchi;
  - `for /r` non accetta `!VAR!` come radice.
- [ ] Prova reale in una macchina Windows: due installazioni, ripristino con confronto SHA-256, backup forzato a fallire
  (`icacls ... /deny %USERNAME%:R`), cartella REAPER con parentesi nel nome.
- [ ] Il LEGGIMI dice da quale commit viene il pacchetto e cosa provare.

### Help, testi, LangPack

- [ ] Le ancore aperte dagli script esistono in IT e EN.
- [ ] Il testo descrive cosa fa il software **adesso** (stile changelog ZP).
- [ ] Termini DAW in inglese (track, item, marker, region, render…). «Timeline», mai «linea del tempo».

---

## Controlli dello script (`tools/debug_controlli.py`)

| Controllo | Cosa cerca |
|---|---|
| File cambiati | elenco per tipo e fascia di rischio proposta (A per i file nuovi) |
| `run_all.sh`, `fumo_tutte.sh` | esito completo; `fumo_tutte.sh` prova ogni finestra in italiano, in inglese e con un cambio di scheda progetto a metà (due progetti finti: segnala dati del primo scritti nel secondo) |
| Finestre fuori dalla prova di avvio | script con `gfx.init` non elencati in `fumo_tutte.sh` |
| Righe che cominciano con `(` | chiamate ambigue in Lua |
| Tasti speciali | inserimento di caratteri con `<= 0x10FFFF` / `1114111` senza il filtro |
| Riapertura finestre | `gfx.init` con misure salvate senza `init_saved` |
| Comandi di sistema | `os.execute` / `io.popen` con comandi di un solo sistema |
| Slider JSFX | indici tolti o rinumerati rispetto alla base; nuovi slider oltre il 64 |
| Versioni | `@version` di Lua e JSFX cambiati rispetto alla base e a `index.xml` pubblicato |
| Script nuovi | `@provides`, ancora `tool-NN` IT/EN |
| Template | plugin citati presenti nel repo |
| Installatori | `wmic`, `%ERRORLEVEL%` dentro parentesi, `)` e `%VAR%` negli `echo` dentro i blocchi, backup che non ferma l'installazione, riepilogo senza INCOMPLETA, script di ripristino mancante, `!` o `%` nei nomi del pacchetto |
| REAPER del Mac | `sincronizza_reaper.sh --prova` |

Lo script **non corregge nulla** e non sostituisce la lettura: trova i casi già incontrati, così la lettura umana si concentra su quelli nuovi.
