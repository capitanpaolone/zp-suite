_G.ZP_SPAZIA_LIB_ONLY = true
local M = dofile("ZP Studio Suite/47_ZP_Spazia_Item.lua")
_G.ZP_SPAZIA_LIB_ONLY = nil

local function approx(a, b, msg)
  assert(math.abs(a - b) < 1e-9, string.format("%s (atteso %.6f, ottenuto %.6f)", msg, b, a))
end

local function by_id(moves)
  local map = {}
  for _, mv in ipairs(moves) do map[mv.id] = mv.new_pos end
  return map
end

-- 1. parse_gap & format_gap
approx(M.parse_gap("10"), 10, "parse_gap 10")
approx(M.parse_gap(" 2,5 "), 2.5, "parse_gap virgola")
approx(M.parse_gap("0"), 0, "parse_gap 0")
approx(M.parse_gap("1.25"), 1.25, "parse_gap punto")
assert(M.parse_gap("") == nil, "parse_gap vuoto")
assert(M.parse_gap("-1") == nil, "parse_gap negativo")
assert(M.parse_gap("abc") == nil, "parse_gap testo")
assert(M.format_gap(10) == "10", "format_gap 10")
assert(M.format_gap(2.5) == "2.5", "format_gap 2.5")

-- 2. Item non raggruppati: default 10 s, chiusura a 0 s, avvicinamento se distanza > target
local plain = {
  { id = "a", pos = 5, len = 3, group_id = 0, track_id = "T1", track_num = 1, locked = false },
  { id = "b", pos = 10, len = 2, group_id = 0, track_id = "T1", track_num = 1, locked = false },
  { id = "c", pos = 40, len = 4, group_id = 0, track_id = "T1", track_num = 1, locked = false },
}
local u_plain = M.build_units(plain, plain)
local mv10, st10 = M.compute_moves(u_plain, 10, "sequence")
assert(mv10 and st10.units_count == 3 and st10.groups_count == 0, "stats 10s errati")
local map10 = by_id(mv10)
assert(map10.a == nil, "il primo blocco deve restare fermo")
approx(map10.b, 18, "b a 5+3+10=18")
approx(map10.c, 30, "c avvicinato a 18+2+10=30")

local mv0 = M.compute_moves(u_plain, 0, "sequence")
local map0 = by_id(mv0)
approx(map0.b, 8, "gap 0 chiude lo spazio su b")
approx(map0.c, 10, "gap 0 chiude lo spazio su c")

-- 3. Gruppi multi-traccia con selezione parziale (seleziono SOLO g1_a, deve trascinare g1_b e g1_c)
local all_grp = {
  { id = "g1_a", pos = 2.0, len = 3.0, group_id = 7, track_id = "T1", track_num = 1, locked = false },
  { id = "g1_b", pos = 3.5, len = 4.0, group_id = 7, track_id = "T2", track_num = 2, locked = false }, -- finisce a 7.5
  { id = "g1_c", pos = 4.0, len = 1.0, group_id = 7, track_id = "T3", track_num = 3, locked = false },
  { id = "solo", pos = 10.0, len = 2.0, group_id = 0, track_id = "T1", track_num = 1, locked = false },
  { id = "g2_a", pos = 15.0, len = 1.5, group_id = 9, track_id = "T2", track_num = 2, locked = false },
  { id = "g2_b", pos = 16.0, len = 2.0, group_id = 9, track_id = "T2", track_num = 2, locked = false }, -- finisce a 18.0
}
local sel_partial = { all_grp[1], all_grp[4], all_grp[5] } -- solo 1 membro per gruppo!
local u_grp = M.build_units(sel_partial, all_grp)
assert(#u_grp == 3, "devono risultare 3 blocchi (2 gruppi + 1 solo)")
local mv_grp, st_grp = M.compute_moves(u_grp, 10, "sequence")
assert(mv_grp and st_grp.groups_count == 2 and st_grp.items_count == 6, "selezione parziale deve includere tutti i 6 item")
local mg = by_id(mv_grp)
-- g1 [2.0 .. 7.5] resta fermo -> solo va a 17.5 (+7.5) -> solo [17.5 .. 19.5] -> g2 va a 29.5 (dx = +14.5)
assert(mg.g1_a == nil and mg.g1_b == nil and mg.g1_c == nil, "gruppo 1 resta fermo")
approx(mg.solo, 17.5, "solo spostato dopo la fine reale del gruppo 1 (7.5 + 10)")
approx(mg.g2_a, 29.5, "g2_a spostato a 19.5 + 10 = 29.5")
approx(mg.g2_b, 30.5, "g2_b conserva offset +1.0 s dentro il gruppo 2")

-- 4. Modalita' Per traccia: accetta gruppi su stessa traccia, rifiuta gruppi multi-traccia
local _, err_mt = M.compute_moves(u_grp, 10, "per_track")
assert(err_mt == "multi_track_group", "per_track deve rifiutare gruppi multi-traccia")

local pt_items = {
  { id = "t1_1", pos = 1, len = 2, group_id = 0, track_id = "T1", track_num = 1, locked = false },
  { id = "t1_2", pos = 4, len = 3, group_id = 0, track_id = "T1", track_num = 1, locked = false },
  { id = "t2_g1", pos = 10, len = 2, group_id = 4, track_id = "T2", track_num = 2, locked = false },
  { id = "t2_g2", pos = 11, len = 3, group_id = 4, track_id = "T2", track_num = 2, locked = false }, -- fine 14
  { id = "t2_3", pos = 15, len = 1, group_id = 0, track_id = "T2", track_num = 2, locked = false },
}
local mv_pt = M.compute_moves(M.build_units({ pt_items[1], pt_items[2], pt_items[3], pt_items[5] }, pt_items), 10, "per_track")
local mpt = by_id(mv_pt)
approx(mpt.t1_2, 13, "T1 indipendente: 1+2+10=13")
approx(mpt.t2_3, 24, "T2 indipendente dopo gruppo [10..14]: 14+10=24")

-- 5. Rifiuti di sicurezza: item bloccato e < 2 blocchi (anche con 3 item nello stesso gruppo)
local locked_it = {
  { id = "l1", pos = 0, len = 2, group_id = 0, track_id = "T1", track_num = 1, locked = true },
  { id = "l2", pos = 5, len = 2, group_id = 0, track_id = "T1", track_num = 1, locked = false },
}
local _, err_lk = M.compute_moves(M.build_units(locked_it, locked_it), 10, "sequence")
assert(err_lk == "locked", "deve rifiutare se un item e' bloccato")

local one_grp = { all_grp[1], all_grp[2], all_grp[3] }
local _, err_few = M.compute_moves(M.build_units(one_grp, one_grp), 10, "sequence")
assert(err_few == "too_few", "un solo gruppo selezionato equivale a 1 blocco")

print("TUTTI OK")
