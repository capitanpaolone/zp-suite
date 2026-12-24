-- Gobbo 02/03: i tasti speciali (F1-F12, Ins...) non devono scrivere caratteri nei campi di testo
-- (ricerca e modifica in linea). Estrae TextCharFromCode da ciascun Gobbo e la prova con ZP_UI vero.
-- Lancio dalla radice del repo.
local UI = dofile("ZP Studio Suite/ZP_UI.lua")
local fails = 0
local function check(name, cond)
  print((cond and "ok   " or "FAIL ") .. name)
  if not cond then fails = fails + 1 end
end

local cases = {
  {0x6631, nil, "F1"}, {0x663132, nil, "F12"}, {0x663130, nil, "F10"}, {6909555, nil, "Ins"},
  {97, "a", "a"}, {65, "A", "A"}, {224, "à", "à"}, {0x20AC, "€", "euro"},
  {0x75000000 + 0xE8, "è", "forma 'u' è"}, {0x75000000 + 0x4E30, "丰", "forma 'u' ideogramma"},
  {0x1F600, "😀", "emoji"}, {31, nil, "carattere di controllo"},
}

for _, f in ipairs({"02_Gobbo_Verticale.lua", "03_Gobbo_Orizzontale.lua"}) do
  local fh = assert(io.open("ZP Studio Suite/" .. f))
  local src = fh:read("a"); fh:close()
  local body = src:match("(function TextCharFromCode%(char%).-\n    return ch\nend)")
  check(f .. ": TextCharFromCode trovata", body ~= nil)
  if body then
    local env = setmetatable({ZP_UI = UI, CapsLockOn = function() return false end, gfx = {mouse_cap = 0}},
                             {__index = _G})
    load(body, f, "t", env)()
    for _, c in ipairs(cases) do
      check(f .. ": " .. c[3], env.TextCharFromCode(c[1]) == c[2])
    end
  end
end

print(fails == 0 and "TUTTI OK" or ("FALLITI: " .. fails))
os.exit(fails == 0 and 0 or 1)
