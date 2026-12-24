"""Anti-regressione JSFX per i fix DSP (Magic Voice LAB v1.2.10) e UI
(switch tema unico sole/luna e pulsanti COPIA/INCOLLA con icone) della 2.7.0.

Lancio diretto:
  python3 gobbo_ricerca_battuta/test/test_jsfx_antiregressione.py
Eseguito automaticamente da run_all.sh (passo 3f).
"""
import math
import re
import sys

checks = 0
failures = []


def check(cond, msg):
    global checks
    checks += 1
    if not cond:
        failures.append(msg)


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def strip_comments(src):
    out = re.sub(r"//[^\n]*", "", src)
    return re.sub(r"/\*.*?\*/", "", out, flags=re.S)


# ============================================================================
# 1. ZP Magic Voice LAB — anti-regressione DSP (attacchi e mediobasse)
# ============================================================================
mvl_path = "ZP Voce/ZP Magic Voice LAB.jsfx"
mvl_raw = read(mvl_path)
mvl = strip_comments(mvl_raw)

# 1a. tp_isp4_chan deve includere il campione corrente x3 (altrimenti ritardo 1-2 campioni sui picchi)
m_isp = re.search(r"function\s+tp_isp4_chan\s*\([^)]*\).*?\((.*?)\);", mvl, flags=re.S)
check(
    m_isp is not None and "abs(x3)" in m_isp.group(1),
    "Magic Voice LAB: tp_isp4_chan deve includere abs(x3) (campione corrente)"
)

# 1b. Hold anti-ripple e smoothing su tutti gli stadi dinamici (zero PDC)
for tok, desc in [
    ("pre_hold_cnt", "Preamp hold anti-ripple"),
    ("pre_hold_n", "Preamp durata hold"),
    ("opt_hold_cnt", "Peak Leveler Opto hold anti-ripple"),
    ("rc_hold_cnt", "Peak Leveler RComp hold anti-ripple"),
    ("pk_gr_sm", "Peak Leveler smoothing GR"),
    ("this.drc_hold_n", "DRC hold adattivo per frequenza"),
    ("this.drc_att", "DRC attacco adattivo per frequenza"),
    ("this.drc_rel", "DRC rilascio adattivo per frequenza"),
    ("drc_hold_a", "DRC A hold"),
    ("drc_hold_b", "DRC B hold"),
    ("drc_hold_c", "DRC C hold"),
    ("drc_hold_d", "DRC D hold"),
    ("drc_gr_sm_a", "DRC A smoothing GR"),
    ("drc_gr_sm_b", "DRC B smoothing GR"),
    ("drc_gr_sm_c", "DRC C smoothing GR"),
    ("drc_gr_sm_d", "DRC D smoothing GR"),
    ("deq_hn0", "DynEQ band 0 hold count"),
    ("deq_h0", "DynEQ band 0 hold counter"),
    ("deq_g0_sm", "DynEQ band 0 gain smoothing"),
    ("deq_g4_sm", "DynEQ band 4 gain smoothing"),
    ("dbal_lo_pk", "DynBal peak-guard low"),
    ("dbal_mid_pk", "DynBal peak-guard mid"),
    ("dbal_hi_pk", "DynBal peak-guard high"),
    ("dbal_glo_sm", "DynBal gain smoothing low"),
    ("db_sh_w", "DynBal peso bilancio spento in pausa"),
    ("tp_hold_cnt", "Safety Limiter micro-hold"),
    ("tp_hold_n", "Safety Limiter durata hold"),
]:
    check(tok in mvl, f"Magic Voice LAB DSP: manca {tok} ({desc})")

# 1c. DynEQ: attacco coerente rapido tra bande (evita ritardo 15ms bassi vs 5ms alti)
check(
    bool(re.search(r"deq_att_lo\s*=\s*exp\(-1\.0\s*/\s*\(sr\s*\*\s*0\.0018\)\)", mvl))
    and bool(re.search(r"deq_att_mid\s*=\s*exp\(-1\.0\s*/\s*\(sr\s*\*\s*0\.0018\)\)", mvl))
    and bool(re.search(r"deq_att_hi\s*=\s*exp\(-1\.0\s*/\s*\(sr\s*\*\s*0\.0018\)\)", mvl)),
    "Magic Voice LAB DSP: DynEQ deve avere attacco coerente 1.8 ms su low/mid/hi"
)

# 1d. Soft-knee su Peak Leveler e DRC + fade del lift a vuoto nel silenzio
check("sqrt(pk_xo * pk_xo + 16.0)" in mvl and "sqrt(pk_xr * pk_xr + 16.0)" in mvl,
      "Magic Voice LAB DSP: manca soft-knee 4 dB sul Peak Leveler")
check("sqrt(drc_ova * drc_ova + 16.0)" in mvl,
      "Magic Voice LAB DSP: manca soft-knee 4 dB sul DRC")
check("deq_el0 < -42.0" in mvl,
      "Magic Voice LAB DSP: manca fade del lift DynEQ nel silenzio (deq_el0 < -42.0)")
check("L_db < -40.0" in mvl,
      "Magic Voice LAB DSP: manca fade del boost DynBal nel silenzio (L_db < -40.0)")
check("dbal_lo_pk * 0.45" in mvl,
      "Magic Voice LAB DSP: manca peak-guard calibrato 0.45x su DynBal")
check("tp_ceiling * 0.85" in mvl,
      "Magic Voice LAB DSP: soft-knee limiter deve essere anticipato a tp_ceiling * 0.85")

# 1e. Calibrazione av_Q0..4 in @block allineata ai fattori hold in @sample (niente 1.42 residuo)
check(
    "deq_e0 * 1.42" not in mvl
    and "deq_e0 * 1.14" in mvl
    and "deq_e2 * 1.18" in mvl
    and "deq_e3 * 1.24" in mvl,
    "Magic Voice LAB DSP: calibrazione av_Q0..4 in @block deve essere 1.14/1.14/1.18/1.24/1.24 (niente 1.42)"
)

# 1f. Zero PDC preservato
check(not re.search(r"\bpdc_delay\s*=", mvl),
      "Magic Voice LAB DSP: pdc_delay non deve essere introdotto (deve restare 0 PDC)")

# 1g. Verifica numerica rapida: impulso su x3 rilevato + THD/IM mediobasse basse sotto sforzo
def tp_isp4_py(x0, x1, x2, x3):
    pk = max(abs(x3), max(abs(x1), abs(x2)))
    c0 = x1
    c1 = 0.5 * (x2 - x0)
    c2 = x0 - 2.5 * x1 + 2.0 * x2 - 0.5 * x3
    c3 = 0.5 * (x3 - x0) + 1.5 * (x1 - x2)
    for u in (0.25, 0.5, 0.75):
        y = ((c3 * u + c2) * u + c1) * u + c0
        if abs(y) > pk:
            pk = abs(y)
    return pk

check(tp_isp4_py(0.0, 0.0, 0.0, 0.95) >= 0.95,
      "Simulazione tp_isp4_chan: non ha intercettato l'impulso sul campione corrente x3")

def verify_attack_thd():
    sr = 48000
    def db2lin(db): return 10.0 ** (db * 0.05)
    def lin2db(lin): return 20.0 * math.log10(max(lin, 0.0000001))
    def clamp(v, mn, mx): return max(mn, min(mx, v))
    n = int(sr * 0.40)
    sig = [0.0] * n
    i0 = int(sr * 0.12)
    for i in range(i0, int(sr * 0.37)):
        t = (i - i0) / sr
        env = min(1.0, t / 0.004)
        s = (0.55 * math.sin(2 * math.pi * 140 * t)
             + 0.34 * math.sin(2 * math.pi * 280 * t + 0.3)
             + 0.14 * math.sin(2 * math.pi * 2100 * t))
        sig[i] = clamp(s * env * 0.85, -0.95, 0.95)

    in_drive_db = 5.0
    in_drive_lin = db2lin(in_drive_db)
    opt_env = rc_env = pk_gr_sm = 0.0
    opt_h = rc_h = 0
    opt_a = math.exp(-1.0 / (sr * 0.010)); opt_r = math.exp(-1.0 / (sr * 0.240))
    rc_a = math.exp(-1.0 / (sr * 0.0012)); rc_r = math.exp(-1.0 / (sr * 0.105))
    pk_sm_a = math.exp(-1.0 / (sr * 0.0008)); pk_sm_r = math.exp(-1.0 / (sr * 0.010))
    pk_thr = -9.5 - 0.70 * 23.0
    pk_mu = min(5.0, 0.10 + 0.70 * 2.2 + clamp(-in_drive_db, -4, 6) * 0.08)

    dbal_c_lo = 1.0 - math.exp(-2 * math.pi * 280 / sr)
    dbal_c_hi = 1.0 - math.exp(-2 * math.pi * 2800 / sr)
    dbal_env_c = 1.0 - math.exp(-1.0 / (sr * 0.065))
    dbal_pka = math.exp(-1.0 / (sr * 0.0015)); dbal_pkr = math.exp(-1.0 / (sr * 0.090))
    db_hn = int(sr * 0.010)
    db_lo = db_top = 0.0; le = me = he = 0.01; lpk = mpk = hpk = 0.0; lhd = mhd = hhd = 0
    glo_sm = gmid_sm = ghi_sm = 1.0
    db_ga = 1.0 - math.exp(-1.0 / (sr * 0.0015)); db_gr = 1.0 - math.exp(-1.0 / (sr * 0.020))

    def dbal_c(ldb, tilt):
        bt = 0.65; u2 = (bt - 0.18) / 0.82; sh = 1.0 - math.exp(-3.2 * (u2 ** 1.35))
        lift = 9.65 * sh; sl = (0.14 + 0.60 * (u2 ** 1.1)) * 1.12; shi = (0.46 + 0.18 * u2) * 1.12
        d26 = ldb + 26.0
        comp = max(-14, d26) * (0.35 * (u2 ** 1.4)) if d26 <= 0 else (-d26 * sl if d26 <= 8 else -8 * sl - (d26 - 8) * shi)
        g_out = clamp(lift + comp + tilt * min(1, bt * 1.5), -12, 14.5)
        if g_out > 0 and ldb < -40.0:
            g_out *= clamp((ldb + 56.0) / 16.0, 0.0, 1.0)
        return g_out

    out = [0.0] * n
    for i, x in enumerate(sig):
        ia = abs(x) * in_drive_lin
        if ia > opt_env:
            opt_env = opt_a * opt_env + (1 - opt_a) * ia; opt_h = int(sr * 0.008)
        elif opt_h > 0:
            opt_h -= 1
        else:
            opt_env = opt_r * opt_env + (1 - opt_r) * ia
        if ia > rc_env:
            rc_env = rc_a * rc_env + (1 - rc_a) * ia; rc_h = int(sr * 0.008)
        elif rc_h > 0:
            rc_h -= 1
        else:
            rc_env = rc_r * rc_env + (1 - rc_r) * ia
        xo = lin2db(opt_env * 0.92) - pk_thr; go = max(0.0, 0.5 * (xo + math.sqrt(xo * xo + 16.0)) - 2.0) * 0.48
        xr = lin2db(rc_env * 0.92) - (pk_thr + 2.5); gr = max(0.0, 0.5 * (xr + math.sqrt(xr * xr + 16.0)) - 2.0) * 0.62
        tgt = min(16.0, go * 0.55 + gr * 0.45)
        pk_gr_sm = pk_sm_a * pk_gr_sm + (1 - pk_sm_a) * tgt if tgt > pk_gr_sm else pk_sm_r * pk_gr_sm + (1 - pk_sm_r) * tgt
        x *= db2lin(-pk_gr_sm + pk_mu)

        db_lo += dbal_c_lo * (x - db_lo); db_top += dbal_c_hi * (x - db_top)
        blo = db_lo; bmid = db_top - db_lo; bhi = x - db_top
        alo, amid, ahi = abs(blo), abs(bmid), abs(bhi)
        le += dbal_env_c * (alo - le); me += dbal_env_c * (amid - me); he += dbal_env_c * (ahi - he)
        if alo > lpk: lpk = dbal_pka * lpk + (1 - dbal_pka) * alo; lhd = db_hn
        elif lhd > 0: lhd -= 1
        else: lpk = dbal_pkr * lpk + (1 - dbal_pkr) * alo
        if amid > mpk: mpk = dbal_pka * mpk + (1 - dbal_pka) * amid; mhd = db_hn
        elif mhd > 0: mhd -= 1
        else: mpk = dbal_pkr * mpk + (1 - dbal_pkr) * amid
        if ahi > hpk: hpk = dbal_pka * hpk + (1 - dbal_pka) * ahi; hhd = db_hn
        elif hhd > 0: hhd -= 1
        else: hpk = dbal_pkr * hpk + (1 - dbal_pkr) * ahi
        le_u = max(le, lpk * 0.45); me_u = max(me, mpk * 0.45); he_u = max(he, hpk * 0.45)
        te = max(0.0005, le_u + me_u + he_u)
        sh_w = clamp((le_u + me_u + he_u - 0.0008) / 0.004, 0, 1)
        glo_t = db2lin(clamp(dbal_c(lin2db(le_u * 2.4 * in_drive_lin) + 3.3, 0.35) + ((0.31 - le_u / te) * 4.5) * 0.65 * sh_w, -12, 14.5))
        gmid_t = db2lin(clamp(dbal_c(lin2db(me_u * 2.1 * in_drive_lin) + 3.3, 0.20) + ((0.43 - me_u / te) * 3.8) * 0.65 * sh_w, -12, 14.5))
        ghi_t = db2lin(clamp(dbal_c(lin2db(he_u * 3.2 * in_drive_lin) + 3.3, -0.45) + ((0.26 - he_u / te) * 4.8) * 0.65 * sh_w, -12, 14.5))
        glo_sm += (db_ga if glo_t < glo_sm else db_gr) * (glo_t - glo_sm)
        gmid_sm += (db_ga if gmid_t < gmid_sm else db_gr) * (gmid_t - gmid_sm)
        ghi_sm += (db_ga if ghi_t < ghi_sm else db_gr) * (ghi_t - ghi_sm)
        out[i] = blo * glo_sm + bmid * gmid_sm + bhi * ghi_sm

    seg = out[i0 + int(sr * 0.10):i0 + int(sr * 0.23)]
    ns = len(seg)
    def dft(f):
        re_s = im_s = 0.0
        for k, v in enumerate(seg):
            w = 0.5 - 0.5 * math.cos(2 * math.pi * k / (ns - 1))
            a = 2 * math.pi * f * k / sr
            re_s += v * w * math.cos(a); im_s -= v * w * math.sin(a)
        return math.hypot(re_s, im_s)
    thd = lin2db(math.hypot(dft(420), dft(560), dft(700)) / max(0.000000001, dft(140)))
    im = lin2db(math.hypot(dft(1960), dft(2240)) / max(0.000000001, dft(2100)))
    return thd, im

thd_db, im_db = verify_attack_thd()
check(thd_db < -55.0, f"Magic Voice LAB simulazione THD troppo alta: {thd_db:.1f} dB (atteso < -55 dB)")
check(im_db < -60.0, f"Magic Voice LAB simulazione IM troppo alta: {im_db:.1f} dB (atteso < -60 dB)")

# 1h. Guardia transitori rapida a release breve (v1.2.11) su Peak Leveler e Dynamic Balance
for tok, desc in [
    ("pk_fast_env", "Peak Leveler detector transitori rapido"),
    ("pk_fast_hold", "Peak Leveler hold transitori rapido"),
    ("dbal_tr_lo", "DynBal guardia transitori low"),
    ("dbal_tr_mid", "DynBal guardia transitori mid"),
    ("dbal_tr_hi", "DynBal guardia transitori high"),
]:
    check(tok in mvl, f"Magic Voice LAB DSP v1.2.11: manca {tok} ({desc})")
check("pk_fast_env > opt_env * 1.45" in mvl,
      "Magic Voice LAB DSP v1.2.11: manca soglia impulsiva pk_fast_env > opt_env * 1.45")

# ============================================================================
# 2. Magic Voice LAB — UI testata (switch tema unico + COPIA/INCOLLA + bordi)
# ============================================================================
check("draw_icon_sun(" in mvl and "draw_icon_moon(" in mvl and "ui_icon_btn_face(" in mvl,
      "Magic Voice LAB UI: mancano helper icone sole/luna/COPIA/INCOLLA")
check("ui_tab_btn(42," not in mvl,
      "Magic Voice LAB UI: ricomparsi i vecchi doppi pulsanti CHIARO/SCURO (ui_tab_btn(42,...))")
check("rx + 236, 20, 24, 24" in mvl and "rx + 178, 50, 82, 25" in mvl,
      "Magic Voice LAB UI: la testata destra deve chiudere esattamente a rx+260 = x 1070 (dentro il pannello 1084)")
check("active_info_id == 227" in mvl and "active_info_id == 228" in mvl,
      "Magic Voice LAB UI: mancano tooltip dedicati COPIA (227) / INCOLLA (228)")
check("_ci != 25 && _ci != 39 && _ci != 42 && _ci != 43 && (_ci < 45 || _ci > 52)" in mvl,
      "Magic Voice LAB UI: INCOLLA deve preservare Solo/DELTA/tema/vista/monitor locali")
check("prev_osara_preset = floor(slider44 + 0.5)" in mvl and "ab_on = 0; ab_cur = 1;" in mvl,
      "Magic Voice LAB UI: INCOLLA deve sincronizzare prev_osara_preset e resettare ab_on")

# ============================================================================
# 3. Altri 5 JSFX — switch tema unico sole/luna e COPIA/INCOLLA con icone
# ============================================================================
hsc = strip_comments(read("ZP Voce/ZP Harmonic Space Carver.jsfx"))
check("hsc_draw_sun(" in hsc and "hsc_draw_moon(" in hsc and "ui_theme_switch_btn(" in hsc,
      "Harmonic Space Carver: manca switch tema unico con icone sole/luna")
check("ui_tab_button(4," not in hsc,
      "Harmonic Space Carver: ricomparsi i doppi pulsanti CHIARO/SCURO")
check("rx - 224 - 384 - 10" in hsc,
      "Harmonic Space Carver: ban_w deve sfruttare lo spazio liberato (rx - 224)")

sfp = strip_comments(read("ZP Voce/ZP Spoken Finish Pro.jsfx"))
check("sf_icon_sun(" in sfp and "sf_icon_moon(" in sfp and "sf_icon_copy(" in sfp and "sf_icon_paste(" in sfp,
      "Spoken Finish Pro: mancano icone sole/luna/COPIA/INCOLLA")
check("active_info_id == 162" in sfp and "active_info_id == 163" in sfp,
      "Spoken Finish Pro: mancano tooltip COPIA (162) / INCOLLA (163)")
check("(_cp_i != 8 && (_cp_i < 16 || _cp_i > 27) && _cp_i != 29 && _cp_i != 30 && _cp_i != 32)" in sfp,
      "Spoken Finish Pro: INCOLLA deve preservare DELTA (8), [Read] (16..25, 32), vista (26), Solo (27) e preset OSARA (29/30)")
check("head_w >= 896" in sfp and "head_w - 636" in sfp,
      "Spoken Finish Pro: la pillola DELTA deve gestire le larghezze < 896 px senza sovrapporsi a COPIA/INCOLLA")

cas = strip_comments(read("ZP Lab/ZP Click & Attack Softener.jsfx"))
cas_raw = read("ZP Lab/ZP Click & Attack Softener.jsfx")
check("cas_draw_sun(" in cas and "cas_draw_moon(" in cas and "ui_theme_btn(" in cas,
      "Click & Attack Softener: manca switch tema sole/luna (ui_theme_btn)")
check("v1.6.1:" in cas_raw and "v1.6.2:" in cas_raw,
      "Click & Attack Softener: manca voce @changelog per v1.6.1 o v1.6.2")
check("slider9:1200<180,3500,10>" in cas_raw and "att_fc = max(180, min(3500, slider9))" in cas,
      "Click & Attack Softener v1.6.2: slider9/att_fc devono partire da 180 Hz (default 1200 Hz)")

bc = strip_comments(read("ZP Voce/ZP BUS Chain.jsfx"))
bc_init, bc_gfx = bc.split("@gfx", 1)
check("function bc_draw_frame(" in bc_init and "function bc_icon_copy(" in bc_init,
      "BUS Chain: bc_draw_frame/bc_icon_* devono essere definite in @init")
check("bc_icon_copy(" in bc and "bc_icon_paste(" in bc and "bc_icon_check(" in bc,
      "BUS Chain: mancano icone COPIA/INCOLLA/OK")
check("ui_hover_id==104" in bc and "ui_hover_id==105" in bc,
      "BUS Chain: mancano tooltip COPIA (104) / INCOLLA (105)")
bc_pos_hov = bc_gfx.find("ui_hover_id = 104;")
bc_pos_bar = bc_gfx.find("draw_tip_bar();")
check(0 <= bc_pos_hov < bc_pos_bar,
      "BUS Chain: ui_hover_id = 104/105 devono essere impostati PRIMA di draw_tip_bar() (altrimenti sempre 0)")

mp = strip_comments(read("ZP Master/ZP Master Pro.jsfx"))
mp_init, mp_gfx = mp.split("@gfx", 1)
check("function mp_draw_frame(" in mp_init and "function mp_icon_copy(" in mp_init,
      "Master Pro: mp_draw_frame/mp_icon_* devono essere definite in @init (mai dentro @gfx annidato)")
check("function mp_draw_frame(" not in mp_gfx and "function mp_icon_" not in mp_gfx,
      "Master Pro: nessuna funzione mp_draw_frame/mp_icon_* deve stare dentro @gfx")
check("ui_hover_id==1061" in mp and "ui_hover_id==1062" in mp,
      "Master Pro: mancano tooltip COPIA (1061) / INCOLLA (1062)")

if failures:
    print(f"FALLITI {len(failures)} / {checks} controlli:")
    for msg in failures:
        print(f"  - {msg}")
    sys.exit(1)

print(f"TUTTI OK ({checks} controlli)")
