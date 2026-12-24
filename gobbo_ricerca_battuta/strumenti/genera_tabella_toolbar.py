"""Rifa' la tabella dei pulsanti in help/toolbar.html e help/en/toolbar.html dall'ordine della toolbar ZP
(M.LAYOUT di 32_Installa_Toolbar_ZP.lua, riordinata il 2026-12-17), con le icone vere in base64.
Le descrizioni stanno qui sotto, in italiano e in inglese. Se cambi la toolbar, cambia anche ORDINE.
Lancio dalla radice del repo:  python3 gobbo_ricerca_battuta/strumenti/genera_tabella_toolbar.py
"""
import base64, os, re, sys

SUITE = "ZP Studio Suite"
ICONS = os.path.join(SUITE, "icons")

# (gruppo IT, gruppo EN, [ (num, icona, nome IT, nome EN, cosa fa IT, cosa fa EN) ])
ORDINE = [
 ("Progetto e report", "Project and reports", [
  ("18", "ZP_tbB_18_Project_Viewer.png", "Project Viewer", "Project Viewer",
   "Mostra marker e regioni in ordine cronologico, su righe separate. Da guardare prima di ogni export o render complesso.",
   "Shows markers and regions in chronological order on separate rows. Check it before any complex export or render."),
  ("17", "ZP_tbB_17_Gestore_Progetto.png", "Gestore Progetto", "Project Manager",
   "Nomina e organizza le regioni di export, gestisce le sezioni marker e prepara il mixdown. Le lane decidono le cartelle.",
   "Names and organizes export regions, manages marker sections, and prepares the mixdown. Lanes decide the folders."),
  ("19", "ZP_tbB_19_Report_Minuti.png", "Report minuti voce", "Voice Minutes Report",
   "Calcola minuti e parole stimate per voce o personaggio. Serve per i consuntivi e per le stime.",
   "Computes spoken minutes and word counts per voice or character. Used for delivery billing and estimates."),
 ]),
 ("Gobbi", "Teleprompters", [
  ("02", "ZP_tbB_02_Gobbo_Verticale.png", "Gobbo verticale", "Vertical Teleprompter",
   "Impila le battute: il formato per il doppiaggio e per tutto quello che ha più voci. Timecode, temi, flusso testi (anche più flussi insieme), punto lettura.",
   "Stacked dialogue layout: standard for dubbing and multi-voice productions. Timecode, themes, text flows (also several combined), reading guide."),
  ("03", "ZP_tbB_03_Gobbo_Orizzontale.png", "Gobbo orizzontale", "Horizontal Teleprompter",
   "Srotola il testo lungo il tempo, usando la timeline come riferimento di posizione.",
   "Scrolls text horizontally over time, using the timeline as position reference."),
 ]),
 ("Trascrizione e respiri", "Transcription and breaths", [
  ("29", "ZP_tbB_29_Trascrizione.png", "ZP Trascrizione", "ZP Transcription",
   "La strada dall'audio al Gobbo: trascrivi con Whisper, abbina un SRT (anche tradotto), marker di progetto o cue del WAV, porta i testi nel Gobbo e falli seguire tagli e spostamenti.",
   "The path from audio to Teleprompter: transcribe with Whisper, match an SRT, project markers, or WAV cues, and follow edits automatically."),
  ("41", "ZP_tbB_41_DeBreath.png", "ZP De-Breath", "ZP De-Breath",
   "Abbassa i respiri sull'inviluppo del take, senza toccare l'audio: tutto reversibile. Modalità acustica o guidata dalla trascrizione, correzioni su Razor Edit.",
   "Lowers breaths on the take volume envelope without touching the audio: fully reversible. Acoustic or transcript-guided mode, Razor Edit fixes."),
 ]),
 ("Registrazione e pulizia", "Recording and cleanup", [
  ("25", "ZP_tb_25_SOLO_Recorder.png", "SOLO Recorder", "SOLO Recorder",
   "Pannello di registrazione: esclusività delle tracce, numerazione automatica dei take, telecomando del trasporto. Guida completa <a href=\"solo_recorder.html\">qui</a>.",
   "Dedicated recording control panel: track exclusivity, automatic take numbering, remote transport controls. Full guide <a href=\"solo_recorder.html\">here</a>."),
  ("22", "ZP_tbB_22_Voice_Cleaner.png", "Voice Cleaner", "Voice Cleaner",
   "Analizza un item audio, riconosce le parti sonore e prepara gli split. Prima ANALIZZA, poi PREVIEW e APPLICA.",
   "Analyzes audio items, detects speech segments, and prepares splits. Workflow: ANALYZE, PREVIEW, APPLY."),
 ]),
 ("Importazione, SRT e marker", "Import, SRT and markers", [
  ("20", "ZP_tbB_20_Importa_Cartelle.png", "Importa cartelle", "Import Folders",
   "Ricorda le cartelle del progetto e crea marker per le cartelle e regioni per i file.",
   "Remembers project folders and creates folder markers and file regions."),
  ("30", "ZP_tbB_30_ZP_SRT.png", "ZP SRT", "ZP SRT",
   "Tutto quello che si fa con gli SRT, in una finestra: porta dentro (video+SRT, sostituisci, aggiungi lingua, collega a un audio, da testo o traduzione), controlla, porta fuori (esporta, SRT dall'audio).",
   "Everything SRT in one window: import (video+SRT, replace, add language, link to audio, from text or translation), verify, export."),
  ("04", "ZP_tbB_04_Marker.png", "Marker", "Markers",
   "Due schede: crea marker all'inizio degli item selezionati (vuoti, con nome o numerati), oppure fissa negli item i marker di progetto che ci cadono dentro, così seguono tagli e spostamenti.",
   "Two tabs: creates markers at the start of selected items (empty, named, or numbered), or embeds timeline project markers into takes to follow edits."),
 ]),
 ("ZP Remote", "ZP Remote", [
  ("", "ZP_Remote_Crea_Pacchetto.png", "ZP Remote · Pacchetto", "ZP Remote · Package",
   "Crea i pacchetti e importa le consegne da Dubbertools.",
   "Creates packages and imports deliveries from Dubbertools."),
 ]),
 ("Consegna e strumenti", "Delivery and tools", [
  ("", "ZP_RenderCopy.png", "ZP Render &amp; Copy", "ZP Render &amp; Copy",
   "Pannello di render e copia automatica delle consegne.",
   "Render panel with automatic copying of deliveries."),
  ("37", "ZP_tbB_37_Consolidate.png", "ZP Consolidate", "ZP Consolidate",
   "Raccoglie in Media le sorgenti dei take e gli SRT/VTT registrati nel progetto, mantenendo montaggio e originali (dettagli sotto).",
   "Collects the project's media and SRT/VTT files into Media, keeping the edit and the originals (details below)."),
  ("43", "ZP_tbB_43_Strumenti.png", "ZP Strumenti", "ZP Tools",
   "Finestrella con gli strumenti usati meno e i comandi rapidi: Montaggio Parlato, Glue Across Lanes, Spazia Item, Chain Builder, Probe Guard, Set Comandi, Monitor Tally, XML Sidecar, Actor / Note, Finestra Video, Video da tab (<a href=\"#strumenti\">sotto</a>).",
   "Small window with less frequently used tools and quick commands: Montaggio Parlato, Glue Across Lanes, Space Items, Chain Builder, Probe Guard, Command Sets, Monitor Tally, XML Sidecar, Actor / Notes, Video Window, Background Video (<a href=\"#strumenti\">below</a>)."),
  ("35", "ZP_tbB_35_Colori.png", "ZP Colori", "ZP Colors",
   "Apre la tavolozza con sei modi: scegli un modo, seleziona, poi clicca un colore.",
   "Opens the palette with six modes: choose a mode, select objects, then click a color."),
  ("00", "ZP_tbB_00_Help.png", "Help", "Help",
   "Apre questa guida e la documentazione completa della Suite.",
   "Opens this page and complete suite documentation."),
 ]),
]

def b64(icon):
    with open(os.path.join(ICONS, icon), "rb") as f:
        return base64.b64encode(f.read()).decode("ascii")

def tbody(lang):
    out = ["<tbody>"]
    for g_it, g_en, rows in ORDINE:
        out.append(f'<tr class="gruppo"><td></td><th scope="rowgroup" colspan="2">{g_it if lang == "it" else g_en}</th></tr>')
        for num, icon, n_it, n_en, d_it, d_en in rows:
            name = n_it if lang == "it" else n_en
            num_html = f'<span class="num">{num}</span>' if num else ""
            out.append('<tr><td class="c-ico"><span class="ico" aria-hidden="true" style="background-image:url(data:image/png;base64,'
                       f'{b64(icon)})"></span></td><th scope="row">{name}{num_html}</th><td>{d_it if lang == "it" else d_en}</td></tr>')
    out.append("</tbody>")
    return "\n".join(out)

def main():
    n = sum(len(r) for _, _, r in ORDINE)
    for path, lang in ((os.path.join(SUITE, "help", "toolbar.html"), "it"), (os.path.join(SUITE, "help", "en", "toolbar.html"), "en")):
        t = open(path, encoding="utf-8").read()
        t = re.sub(r"<tbody>.*?</tbody>", lambda m: tbody(lang), t, count=1, flags=re.S)
        open(path, "w", encoding="utf-8").write(t)
    print(f"{n} pulsanti in help/toolbar.html e help/en/toolbar.html")
    return 0

if __name__ == "__main__":
    sys.exit(main())
