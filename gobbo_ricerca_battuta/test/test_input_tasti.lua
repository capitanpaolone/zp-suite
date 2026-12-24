-- Real input branches from 04/05/07: special keys, Unicode and Shift.
local UI = dofile("ZP Studio Suite/ZP_UI.lua")
for _, spec in ipairs({{"04_Crea_Marker_Item.lua", "ch"}, {"05_Aggiorna_SRT_Video.lua", "ch"}, {"07_Note_Personaggio.lua", "char"}}) do
  local f = assert(io.open("ZP Studio Suite/" .. spec[1]))
  local source = f:read("a"); f:close()
  local var = spec[2]
  local branch = assert(source:match(var .. " >= 32 then(.-local typed = ZP_UI%.char_from_code%(" .. var .. "%)%s*\n)"))
  local env = setmetatable({ZP_UI = UI, caps_lock_on = function() return false end, gfx = {mouse_cap = 0}}, {__index = _G})
  local decode = assert(load("return function(" .. var .. ") " .. branch .. " return typed end", "@" .. spec[1], "t", env))()
  for _, code in ipairs({0x6631, 0x663130, 0x663132, 6909555, 30064}) do
    assert(decode(code) == nil, spec[1] .. ": special key inserted text")
  end
  assert(decode(97) == "a", spec[1] .. ": ASCII")
  assert(decode(0x20AC) == "€", spec[1] .. ": euro")
  assert(decode(0x75000000 + 0xE8) == "è", spec[1] .. ": tagged Unicode")
  env.gfx.mouse_cap = 8
  assert(decode(97) == "A", spec[1] .. ": Shift")
end
print("TUTTI OK")
