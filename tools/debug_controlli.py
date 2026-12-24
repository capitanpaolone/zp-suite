#!/usr/bin/env python3
"""Controlli meccanici per il debug della ZP Suite (fase 1 di docs/debug/PROCEDURA_DEBUG.md).

Legge soltanto: non corregge nulla, non scrive nel repo salvo il file indicato con --out.

Uso dalla radice del repo:
  python3 tools/debug_controlli.py                      # base presa da docs/debug/REGISTRO.md
  python3 tools/debug_controlli.py --base e721676 --out docs/debug/2026-12-18_controlli.md
  python3 tools/debug_controlli.py --rapido             # senza run_all.sh e fumo_tutte.sh
  python3 tools/debug_controlli.py --pacchetto "/percorso/cartella o .bat"   # controlla anche un installatore esterno

Ogni riga ATTENZIONE va spiegata nel rapporto: difetto oppure falso positivo con il motivo.
"""
import argparse
import os
import re
import subprocess
import sys
from datetime import date

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SUITE = "ZP Studio Suite"
REAPER_DEFAULT = os.path.expanduser("~/Library/Application Support/REAPER")
# Finestre lasciate fuori da fumo_tutte.sh di proposito (motivo accanto).
FUMO_ESCLUSI = {
    "05_worker_Gestione_SRT": "lavoro in background lanciato da 05, non una finestra da usare",
}
SKIP_DIRS = ("gobbo_ricerca_battuta/backup/", "archivio_prototipi/", ".git/")

out_lines = []
counts = {"ATTENZIONE": 0, "INFO": 0}


def say(s=""):
    out_lines.append(s)


def flag(kind, text):
    counts[kind] = counts.get(kind, 0) + 1
    say(f"- **{kind}** {text}")


def git(*args, check=True):
    r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise SystemExit(f"git {' '.join(args)}: {r.stderr.strip()}")
    return r.stdout


def read(path):
    try:
        with open(os.path.join(ROOT, path), encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def at_rev(rev, path):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=ROOT, capture_output=True, text=True, errors="replace")
    return r.stdout if r.returncode == 0 else None


def tracked_files():
    return [f for f in git("ls-files").splitlines() if not f.startswith(SKIP_DIRS)]


# ---------------------------------------------------------------- base
def base_from_registro():
    txt = read("docs/debug/REGISTRO.md") or ""
    rows = [l for l in txt.splitlines() if re.match(r"\|\s*\d{4}-\d{2}-\d{2}\s*\|", l)]
    if not rows:
        return None
    cols = [c.strip() for c in rows[-1].strip("|").split("|")]
    # colonne: Data | Versione | Base | Esaminato | Correzioni | ...
    for col in (cols[4] if len(cols) > 4 else "", cols[3] if len(cols) > 3 else ""):
        m = re.findall(r"`([0-9a-f]{7,40})`", col)
        if m:
            return m[-1]
    return None


# ---------------------------------------------------------------- utilità
def vtuple(v):
    parts = re.findall(r"\d+|[a-zA-Z]+", v or "")
    return tuple((0, int(p)) if p.isdigit() else (-1, p) for p in parts)


def version_of(text):
    m = re.search(r"^\s*(?://|--)\s*@version\s+(\S+)", text or "", re.M)
    return m.group(1) if m else None


def is_noindex(text):
    return re.search(r"^\s*(?://|--)\s*@noindex", text or "", re.M) is not None


def published_versions():
    idx = at_rev("origin/master", "index.xml") or ""
    pub = {}
    for m in re.finditer(r'<reapack name="([^"]+)"[^>]*>(.*?)</reapack>', idx, re.S):
        name = m.group(1).replace("&amp;", "&")
        vers = re.findall(r'<version name="([^"]+)"', m.group(2))
        if vers:
            pub[name] = max(vers, key=vtuple)
    return pub


def run(cmd, timeout=900):
    try:
        r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=timeout)
        return r.returncode, (r.stdout + r.stderr)
    except subprocess.TimeoutExpired:
        return 124, "TIMEOUT"


# ---------------------------------------------------------------- sezioni
def sezione_file(base):
    say("## 1. File cambiati e fascia di rischio proposta")
    say()
    rows = []
    for line in git("diff", "--name-status", "-M", base).splitlines():
        parts = line.split("\t")
        st, path = parts[0][0], parts[-1]
        rows.append((st, path))
    for line in git("status", "--porcelain").splitlines():
        if line.startswith("??"):
            rows.append(("N", line[3:].strip().strip('"')))
    stat = git("diff", "--shortstat", base).strip()
    say(f"Base `{base}` → worktree attuale. {stat or 'nessuna differenza nei file tracciati'}.")
    say()
    say("| Stato | Fascia | File |")
    say("|---|---|---|")
    changed = []
    for st, path in sorted(rows, key=lambda r: r[1]):
        ext = os.path.splitext(path)[1].lower()
        name = os.path.basename(path)
        if st in "AN" and ext in (".lua", ".jsfx"):
            fascia = "A (nuovo)"
        elif ext in (".bat", ".sh", ".command", ".ps1") or "install" in name.lower():
            fascia = "A (installatore)"
        elif ext == ".jsfx":
            fascia = "A/B (JSFX: DSP o grafica?)"
        elif ext == ".lua" and (name.startswith("ZP_") or "/" not in path.replace(SUITE + "/", "", 1)) and not re.match(r"\d\d_", name):
            fascia = "B (modulo comune)"
        elif ext == ".lua":
            fascia = "B"
        elif ext in (".rpp",):
            fascia = "B (template)"
        else:
            fascia = "C"
        stato = {"A": "nuovo", "M": "modificato", "D": "tolto", "R": "rinominato", "N": "non tracciato"}.get(st, st)
        say(f"| {stato} | {fascia} | `{path}` |")
        if st != "D":
            changed.append(path)
    say()
    return changed, rows


def sezione_test(rapido):
    say("## 2. Test automatici")
    say()
    if rapido:
        say("Saltati (`--rapido`).")
        say()
        return
    rc, txt = run(["bash", "gobbo_ricerca_battuta/test/run_all.sh"])
    last = [l for l in txt.strip().splitlines() if l.strip()][-1:] or ["(nessun output)"]
    errs = [l for l in txt.splitlines() if re.search(r"ERRORE|FAIL|FALLIT", l)]
    (flag("ATTENZIONE", f"`run_all.sh` codice {rc}: {last[0]}") if rc else say(f"- `run_all.sh`: {last[0]}"))
    for e in errs[:15]:
        say(f"  - `{e.strip()}`")
    rc, txt = run(["bash", "gobbo_ricerca_battuta/test/fumo_tutte.sh"])
    last = [l for l in txt.strip().splitlines() if l.strip()][-1:] or ["(nessun output)"]
    (flag("ATTENZIONE", f"`fumo_tutte.sh` codice {rc}: {last[0]}") if rc else say(f"- `fumo_tutte.sh`: {last[0]}"))
    say()


def sezione_fumo():
    say("## 3. Finestre fuori dalla prova di avvio (`fumo_tutte.sh`)")
    say()
    fumo = read("gobbo_ricerca_battuta/test/fumo_tutte.sh") or ""
    covered = set(re.findall(r"\b(\d\d_[A-Za-z0-9_]+)\b", fumo)) | set(re.findall(r"[a-z_]+/(ZP_[A-Za-z0-9_]+)", fumo))
    missing = []
    for f in tracked_files():
        if not f.endswith(".lua") or "/test/" in f:
            continue
        txt = read(f) or ""
        if not re.search(r"\bgfx\.init\b", txt):
            continue
        stem = os.path.splitext(os.path.basename(f))[0]
        if stem in covered or stem in FUMO_ESCLUSI:
            continue
        if not re.match(r"\d\d_", stem) and not f.startswith(SUITE + "/render_copy") and not f.startswith(SUITE + "/remote"):
            continue  # moduli comuni: si provano attraverso gli script che li usano
        missing.append(f)
    if missing:
        for f in missing:
            flag("INFO", f"`{f}` apre una finestra ma non è in `fumo_tutte.sh`")
        say("  Provarli a mano: `cd \"ZP Studio Suite\" && lua ../gobbo_ricerca_battuta/test/fumo_finestre.lua it <script>.lua 120`")
    else:
        say("- tutte coperte")
    say()


def lua_files(changed):
    return [f for f in changed if f.endswith(".lua") and not f.startswith(SKIP_DIRS) and "/test/" not in f]


def sezione_lua(changed, all_lua_scan):
    say("## 4. Lua: schemi di errore già incontrati")
    say()
    targets = lua_files(tracked_files()) if all_lua_scan else lua_files(changed)
    say(f"File esaminati: {len(targets)} ({'tutto il repo' if all_lua_scan else 'solo i cambiati; --tutto per tutto il repo'}).")
    say()
    found = False
    ok_prev_end = re.compile(r"([=,({\[]|\.\.|\band|\bor|\bnot|\bthen|\bdo|\belse|\breturn|\bin|[-+*/%^<>~])\s*$")
    sys_cmd = re.compile(r"(os\.execute|io\.popen)\s*\(.*?(osascript|\btest -|\bopen\b|xdg-open|explorer|cmd(?:\.exe)? /c|powershell|\bls\b|\bfind\b|\bwhere\b|\bwhich\b)")
    for f in targets:
        txt = read(f)
        if txt is None:
            continue
        lines = txt.splitlines()
        prev = ""
        in_long = False
        for i, l in enumerate(lines, 1):
            s = l.strip()
            if "[[" in s and "]]" not in s:
                in_long = True
            if in_long:
                if "]]" in s:
                    in_long = False
                continue
            if s.startswith("(") and prev and not ok_prev_end.search(prev):
                found = True
                flag("ATTENZIONE", f"`{f}:{i}` la riga comincia con `(`: Lua la legge come chiamata della riga prima")
            if s and not s.startswith("--"):
                prev = re.sub(r"--.*$", "", s).rstrip()
        # tasti speciali inseriti come caratteri
        if re.search(r"<=\s*(0x10FFFF|1114111)", txt) and not re.search(r"all_ascii|UI\.char_from_code", txt):
            found = True
            ln = next(i for i, l in enumerate(lines, 1) if re.search(r"<=\s*(0x10FFFF|1114111)", l))
            flag("ATTENZIONE", f"`{f}:{ln}` inserisce codici fino a 0x10FFFF senza filtrare i tasti speciali (usa `UI.char_from_code`)")
        # riapertura finestra con misura salvata senza init_saved
        saves_size = re.search(r"gfx\.dock\(\s*-1|_real\.w|_real\.h", txt)
        if saves_size and "ZP_GfxScale" in txt and re.search(r"gfx\.init\s*\([^)\n]*tonumber", txt) \
                and "init_saved" not in txt and "initial_scale" not in txt:
            found = True
            ln = next(i for i, l in enumerate(lines, 1) if re.search(r"gfx\.init\s*\(", l))
            flag("ATTENZIONE", f"`{f}:{ln}` riapre con la misura salvata ma usa `gfx.init`: la finestra cresce di OPEN_SCALE a ogni apertura (usa `gfx.init_saved`)")
        # comandi di un solo sistema
        if sys_cmd.search(txt):
            guarded = re.search(r"GetOS\s*\(|package\.config", txt)
            hits = [str(i) for i, l in enumerate(lines, 1) if sys_cmd.search(l)]
            found = True
            if guarded:
                flag("INFO", f"`{f}` comandi di sistema alle righe {', '.join(hits)} (il file controlla il sistema operativo): provarli su Windows se toccati")
            else:
                flag("ATTENZIONE", f"`{f}` comandi di sistema alle righe {', '.join(hits)} senza controllo del sistema operativo")
        if "%ERRORLEVEL%" in txt:
            found = True
            flag("ATTENZIONE", f"`{f}` usa `%ERRORLEVEL%`: dentro `cmd /c \"...\"` viene espanso subito (usa `&&` / `||`)")
        # Undo / PreventUIRefresh
        ub, ue = len(re.findall(r"Undo_BeginBlock", txt)), len(re.findall(r"Undo_EndBlock", txt))
        p1, p0 = len(re.findall(r"PreventUIRefresh\(\s*1\s*\)", txt)), len(re.findall(r"PreventUIRefresh\(\s*-1\s*\)", txt))
        if ub != ue or p1 != p0:
            found = True
            flag("INFO", f"`{f}` Undo_Begin/End {ub}/{ue}, PreventUIRefresh +1/−1 {p1}/{p0}: controllare i percorsi di errore")
        if re.search(r"SetProjExtState\s*\(\s*0\s*,", txt) and re.search(r"reaper\.defer", txt):
            found = True
            flag("INFO", f"`{f}` scrive ProjExtState sul progetto 0 da una finestra persistente: cambio di scheda progetto?")
    if not found:
        say("- nessuno schema noto trovato")
    say()


LUA_BUILTINS = set("""_G _ENV _VERSION assert collectgarbage dofile error getmetatable ipairs load loadfile next pairs pcall
print rawequal rawget rawlen rawset require select setmetatable tonumber tostring type xpcall warn coroutine debug io math
os package string table utf8 reaper gfx arg""".split())


def sezione_globali(changed):
    say("## 5. Variabili globali lette ma mai assegnate (solo Lua cambiati)")
    say()
    luac = "luac"
    any_found = False
    for f in lua_files(changed):
        r = subprocess.run([luac, "-l", "-l", "-p", os.path.join(ROOT, f)], capture_output=True, text=True)
        if r.returncode != 0:
            flag("ATTENZIONE", f"`{f}` luac: {r.stderr.strip()[:200]}")
            continue
        gets = set(re.findall(r'GETTABUP\s.*?_ENV "([A-Za-z_]\w*)"', r.stdout))
        sets = set(re.findall(r'SETTABUP\s.*?_ENV "([A-Za-z_]\w*)"', r.stdout))
        src = read(f) or ""
        sets |= set(re.findall(r"^\s*function\s+([A-Za-z_]\w*)\s*\(", src, re.M))
        sets |= set(re.findall(r"^\s*([A-Za-z_]\w*)\s*=", src, re.M))
        undef = sorted(g for g in gets - sets - LUA_BUILTINS if not g.isupper())
        if undef:
            any_found = True
            flag("INFO", f"`{f}`: {', '.join(undef[:25])}{' …' if len(undef) > 25 else ''} (verificare: possono venire da altri moduli)")
    if not any_found:
        say("- nessuna")
    say()


def parse_sliders(text):
    out = {}
    for m in re.finditer(r"^slider(\d+):([^\n]*)", text or "", re.M):
        body = m.group(2)
        var = re.match(r"\s*([A-Za-z_]\w*)\s*=", body)
        lst = re.search(r"\{([^}]*)\}", body)
        out[int(m.group(1))] = (var.group(1) if var else None, [x.strip() for x in lst.group(1).split(",")] if lst else None)
    return out


def sezione_jsfx(base, changed, pub):
    say("## 6. JSFX: slider, versioni, notifiche oltre il 64")
    say()
    targets = [f for f in changed if f.endswith(".jsfx")]
    if not targets:
        say("- nessun JSFX cambiato")
        say()
        return
    for f in targets:
        new, old = read(f) or "", at_rev(base, f)
        name = os.path.basename(f)
        say(f"**{name}**")
        sn, so = parse_sliders(new), parse_sliders(old) if old else {}
        for idx, (var, lst) in so.items():
            if idx not in sn:
                flag("ATTENZIONE", f"slider{idx} (`{var}`) tolto: i progetti esistenti perdono il valore")
                continue
            nvar, nlst = sn[idx]
            if var and nvar and var != nvar:
                flag("INFO", f"slider{idx} cambia variabile `{var}` → `{nvar}`: stesso significato?")
            if lst and nlst and nlst[:len(lst)] != lst:
                flag("ATTENZIONE", f"slider{idx}: valori della lista cambiati o riordinati ({', '.join(lst)} → {', '.join(nlst)})")
        added = sorted(set(sn) - set(so))
        if added:
            say(f"- slider aggiunti: {', '.join('slider%d' % i for i in added)}")
            if old and so and min(added) <= max(so):
                flag("ATTENZIONE", "slider aggiunti in mezzo e non in coda")
            for i in (a for a in added if a > 64):
                if not re.search(rf"sliderchange\(\s*slider{i}\s*\)", new):
                    flag("INFO", f"slider{i} > 64: nessun `sliderchange(slider{i})` (con la maschera non viene notificato)")
        vb, vh = version_of(old), version_of(new)
        vp = pub.get(name)
        noidx = is_noindex(new)
        say(f"- versione: base {vb or '—'} → attuale {vh or '—'}; pubblicata {vp or '—'}{' (@noindex)' if noidx else ''}")
        if not noidx and vp and vh and vtuple(vh) <= vtuple(vp):
            flag("ATTENZIONE", f"`@version` {vh} non supera la versione pubblicata {vp}: ReaPack non lo aggiornerebbe")
        elif not noidx and old is not None and vb == vh and not vp:
            flag("INFO", f"cambiato con `@version` uguale alla base ({vh}) e mai pubblicato: va bene se non è ancora uscito")
        handles_hi = re.search(r"sliderchange\(\s*slider\(", new)
        for i, l in enumerate(new.splitlines(), 1):
            if not handles_hi and re.search(r"slider_automate\(\s*-1\s*\)|sliderchange\(\s*-1\s*\)", l) and max(sn or {0: 0}) > 64:
                flag("INFO", f"riga {i}: notifica con maschera -1 ma il plugin ha slider oltre il 64")
                break
        if not re.search(r"^author:\s*ZP Suite by Paolo Balestri", new, re.M):
            flag("ATTENZIONE", "manca la riga `author: ZP Suite by Paolo Balestri`")
        say()


def sezione_versioni_lua(base, changed, pub):
    say("## 7. Script con `@version` propria")
    say()
    any_row = False
    for f in [x for x in changed if x.endswith(".lua")]:
        new, old = read(f) or "", at_rev(base, f)
        vh = version_of(new)
        if not vh or is_noindex(new):
            continue
        any_row = True
        vb, vp = version_of(old), pub.get(os.path.basename(f))
        say(f"- `{f}`: base {vb or '—'} → attuale {vh}; pubblicata {vp or '—'}")
        if vp and vtuple(vh) <= vtuple(vp):
            flag("ATTENZIONE", f"`{f}`: `@version` {vh} non supera la pubblicata {vp}")
        elif old is not None and vb == vh and not vp:
            flag("INFO", f"`{f}` cambiato con `@version` uguale alla base e mai pubblicato")
    if not any_row:
        say("- nessuno (gli script della Suite sono distribuiti dal metapacchetto 00)")
    say()


def sezione_nuovi(rows):
    say("## 8. Script nuovi: @provides e help")
    say()
    provides = read(f"{SUITE}/00_Apri_Help_ZP_Studio_Suite.lua") or ""
    help_it = read(f"{SUITE}/help/index.html") or ""
    help_en = read(f"{SUITE}/help/en/index.html") or ""
    nuovi = [p for st, p in rows if st in "AN" and p.startswith(SUITE + "/") and re.match(r"\d\d_.*\.lua$", os.path.basename(p))]
    if not nuovi:
        say("- nessuno script numerato nuovo")
    for p in nuovi:
        fn = os.path.basename(p)
        nn = fn[:2]
        ok_prov = fn in provides
        ok_it = f'id="tool-{nn}"' in help_it
        ok_en = f'id="tool-{nn}"' in help_en
        if ok_prov and ok_it and ok_en:
            say(f"- `{fn}`: @provides, help IT e EN presenti")
        else:
            flag("ATTENZIONE", f"`{fn}`: @provides {'sì' if ok_prov else 'NO'}, help IT {'sì' if ok_it else 'NO'}, EN {'sì' if ok_en else 'NO'}")
    say()


def sezione_template():
    say("## 9. Template di progetto: plugin citati")
    say()
    tmpl = [f for f in tracked_files() if f.lower().endswith(".rpp")]
    bad = False
    for f in tmpl:
        for js in sorted(set(re.findall(r'<JS "ZP Suite/([^"]+)"', read(f) or ""))):
            if not os.path.exists(os.path.join(ROOT, js)):
                bad = True
                flag("ATTENZIONE", f"`{f}` usa `{js}`, che non c'è nel repo")
    if not bad:
        say(f"- {len(tmpl)} template, tutti i plugin citati esistono")
    say()


def check_bat(path, label):
    try:
        with open(path, encoding="utf-8", errors="replace", newline="") as fh:
            txt = fh.read()
    except OSError:
        return
    if "wmic" in txt and "Get-Date" not in txt:
        flag("ATTENZIONE", f"{label}: usa `wmic`, tolto da Windows 11 (usa PowerShell `Get-Date`)")
    if re.search(r"set \"STAMP=backup\"", txt):
        flag("ATTENZIONE", f"{label}: cartella di backup fissa: una seconda installazione sovrascrive il backup degli originali")
    if "\r\n" not in txt:
        flag("ATTENZIONE", f"{label}: fine riga non CRLF")
    if "%ERRORLEVEL%" in txt:
        flag("INFO", f"{label}: `%ERRORLEVEL%` — dentro un blocco tra parentesi va usato `if errorlevel` o `!ERRORLEVEL!`")
    # Dentro un blocco tra parentesi (if/for) cmd.exe chiude il blocco al primo ")" non preceduto da ^,
    # anche dentro il testo di un echo; e %VAR% viene sostituito prima di leggere il blocco, quindi un
    # percorso come "C:\Program Files (x86)" lo chiude allo stesso modo (C270-01 e C270-04, 18/12).
    depth = 0
    for n, line in enumerate(txt.splitlines(), 1):
        s = line.strip()
        if not s or re.match(r"(?i)^(rem\b|::)", s):
            continue
        if s.startswith(")"):
            depth = max(0, depth - 1)
        if depth > 0 and re.match(r"(?i)^@?echo[\s.(:]", s):
            body = s.replace("^)", "")
            if ")" in body[5:]:
                flag("ATTENZIONE", f"{label}: riga {n}, `)` nel testo di un echo dentro un blocco: chiude il blocco (scrivi `^)` o togli le parentesi)")
            if re.search(r"(?<!%)%[A-Za-z_][A-Za-z0-9_]*(:[^%]*)?%(?!%)", body):
                flag("ATTENZIONE", f"{label}: riga {n}, `%VAR%` in un echo dentro un blocco: un percorso con `)` chiude il blocco (usa `!VAR!`)")
        if s.endswith("("):
            depth += 1
    if "INSTALLAZIONE COMPLETATA" in txt and "INCOMPLETA" not in txt:
        flag("ATTENZIONE", f"{label}: il riepilogo dice COMPLETATA anche quando alcuni file non sono stati copiati")
    if re.search(r"(?i)ERRORE backup[^\n]*lasciato", txt):
        flag("ATTENZIONE", f"{label}: dopo un errore di backup l'installazione continua: si ferma solo quel file (C270-02)")


def sezione_installatori(pacchetto):
    say("## 10. Installatori")
    say()
    bats = [f for f in tracked_files() if f.lower().endswith(".bat")]
    for f in bats:
        check_bat(os.path.join(ROOT, f), f"`{f}`")
    if pacchetto:
        paths = [pacchetto] if os.path.isfile(pacchetto) else [
            os.path.join(d, n) for d, _, ns in os.walk(pacchetto) for n in ns if n.lower().endswith(".bat")]
        for p in paths:
            check_bat(p, f"`{p}`")
            if os.path.isdir(pacchetto):
                bang = [os.path.join(d, n) for d, _, ns in os.walk(pacchetto) for n in ns if "!" in n]
                for b in bang[:5]:
                    flag("ATTENZIONE", f"`{b}`: `!` nel nome rompe i `.bat` con EnableDelayedExpansion")
                pct = [os.path.join(d, n) for d, _, ns in os.walk(pacchetto) for n in ns if "%" in n]
                for b in pct[:5]:
                    flag("ATTENZIONE", f"`{b}`: `%` nel nome rompe i `.bat`")
        if os.path.isdir(pacchetto):
            nomi = [n.lower() for n in os.listdir(pacchetto)]
            if any(n.startswith("installa") and n.endswith(".bat") for n in nomi) and not any(
                    n.startswith("ripristina") and n.endswith(".bat") for n in nomi):
                flag("ATTENZIONE", f"`{pacchetto}`: c'e' l'installatore ma non lo script di ripristino del backup (C270-03)")
    say(f"- `.bat` nel repo: {len(bats)}; pacchetto esterno: {pacchetto or '—'}")
    say()


def sezione_sync(reaper):
    say("## 11. Repo contro REAPER installato")
    say()
    if not os.path.isfile(os.path.join(reaper, "reaper.ini")):
        say(f"- cartella REAPER non trovata: `{reaper}`")
        say()
        return
    rc, txt = run(["bash", "tools/sincronizza_reaper.sh", "--prova", reaper], timeout=300)
    last = [l for l in txt.splitlines() if "Aggiornati:" in l]
    line = last[-1].strip() if last else txt.strip()[-200:]
    m = re.search(r"Aggiornati:\s*(\d+)\s+Nuovi:\s*(\d+)", line)
    if m and (int(m.group(1)) or int(m.group(2))):
        flag("INFO", f"REAPER diverso dal repo: {line}")
    else:
        say(f"- {line}")
    say()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--base", help="commit dell'ultimo debug (default: da docs/debug/REGISTRO.md)")
    ap.add_argument("--out", help="file Markdown dove scrivere l'esito (default: solo a schermo)")
    ap.add_argument("--rapido", action="store_true", help="salta run_all.sh e fumo_tutte.sh")
    ap.add_argument("--tutto", action="store_true", help="schemi Lua su tutto il repo, non solo sui file cambiati")
    ap.add_argument("--pacchetto", help="cartella o .bat di un installatore esterno da controllare")
    ap.add_argument("--reaper", default=REAPER_DEFAULT, help="cartella risorse REAPER per il confronto")
    a = ap.parse_args()

    base = a.base or base_from_registro()
    if not base:
        raise SystemExit("Base non trovata: passa --base <commit>")
    git("rev-parse", "--verify", base + "^{commit}")
    head = git("rev-parse", "--short", "HEAD").strip()
    branch = git("rev-parse", "--abbrev-ref", "HEAD").strip()

    say(f"# Controlli automatici di debug — {date.today().isoformat()}")
    say()
    say(f"Ramo `{branch}`, HEAD `{head}`{' + modifiche non committate' if git('status', '--porcelain').strip() else ''}, base `{base}`.")
    say("Generato da `tools/debug_controlli.py` (fase 1 di `docs/debug/PROCEDURA_DEBUG.md`). Ogni ATTENZIONE va spiegata nel rapporto.")
    say()
    changed, rows = sezione_file(base)
    pub = published_versions()
    sezione_test(a.rapido)
    sezione_fumo()
    sezione_lua(changed, a.tutto)
    sezione_globali(changed)
    sezione_jsfx(base, changed, pub)
    sezione_versioni_lua(base, changed, pub)
    sezione_nuovi(rows)
    sezione_template()
    sezione_installatori(a.pacchetto)
    sezione_sync(a.reaper)
    say("## Riepilogo")
    say()
    say(f"- ATTENZIONE: {counts.get('ATTENZIONE', 0)}")
    say(f"- INFO: {counts.get('INFO', 0)}")

    text = "\n".join(out_lines) + "\n"
    if a.out:
        with open(os.path.join(ROOT, a.out) if not os.path.isabs(a.out) else a.out, "w", encoding="utf-8") as fh:
            fh.write(text)
        print(f"Scritto {a.out} — ATTENZIONE {counts.get('ATTENZIONE', 0)}, INFO {counts.get('INFO', 0)}")
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main()
