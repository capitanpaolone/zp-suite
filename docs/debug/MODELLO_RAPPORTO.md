# Debug ZP Suite <versione> — <GG/MM/AAAA>

| | |
|---|---|
| Ramo | `release/<versione>` |
| Base (ultimo debug) | `<commit>` — da `REGISTRO.md` |
| Codice esaminato | `<commit>` (<n> commit) |
| Ampiezza | <n> file, +<n> / −<n> righe |
| Correzioni | <n file / nessuna> — <commit oppure «non ancora in un commit»> |
| Controlli automatici | `docs/debug/<data>_controlli.md` |

## 1. Esito in breve

- Difetti: <n> (<n> alti, <n> medi, <n> bassi, <n> doc, <n> note).
- Corretti: <n>. Aperti: <n>.
- Stesso tipo di difetto trovato in file non cambiati: <sì/no, quali>.
- Difetti aperti dei debug precedenti ricontrollati: <elenco con esito>.

## 2. Controlli automatici

| Controllo | Esito |
|---|---|
| `run_all.sh` | |
| `fumo_tutte.sh` | |
| Finestre fuori dalla prova di avvio | |
| Variabili globali | |
| Slider JSFX rispetto alla base | |
| `@version` rispetto a `index.xml` | |
| Repo contro REAPER (`--prova`) | |

Righe `ATTENZIONE` dello script e loro spiegazione (difetto n. / falso positivo perché…):

- 

## 3. Mappa del rischio

| Fascia | File |
|---|---|
| A (nuovi, dati, installatori, DSP) | |
| B (funzioni nuove, moduli comuni) | |
| C (grafica, testi, help) | |

## 4. Difetti

| # | Gravità | Dove (file:riga) | Cosa succede all'utente | Stato |
|---|---|---|---|---|
| 1 | | | | |

Per ogni difetto, se serve, un paragrafo con: causa, altri file colpiti (fase 4), correzione proposta.

## 5. Letti senza difetti

- 

## 6. Da verificare a mano

- [ ] REAPER (Mac):
- [ ] Windows:
- [ ] Ascolto:

## 7. Cosa ha insegnato questo debug

Voci da aggiungere a `PROCEDURA_DEBUG.md` o a `tools/debug_controlli.py`:

- 

## 8. Archivio

- Prima: `Archivio_Storico_ZP/ZP Suite/<cartella>/pre-change_<commit>/`
- Dopo: `.../final_<nome>/`
- SHA-256 dei pacchetti:
