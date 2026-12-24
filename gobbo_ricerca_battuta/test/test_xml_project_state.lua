-- Exercise the real load/save functions with a simulated REAPER project.
local file = assert(io.open('ZP Studio Suite/45_ZP_XML_Sidecar.lua', 'rb'))
local source = file:read('a'); file:close()
local functions = assert(source:match('(local AUTO_FIELDS =.-)\n%-%- Rilegge il progetto;'))
local M = dofile('ZP Studio Suite/45_ZP_XML_Sidecar.lua')
local values, writes = {}, {}
local project = {}
local env = setmetatable({
  M = M, EXT_SECTION = 'ZP_XML', state = { fields = {} },
  trim = function(s) return (s or ''):match('^%s*(.-)%s*$') end,
  read_project_context = function()
    return { proj = project, default_stem = 'Episodio', default_file = 'Episodio.wav',
      default_spec = 'WAV PCM 2ch 24bit', out_dir = '/tmp/Media' }
  end,
  reaper = {
    ValidatePtr2 = function(_, p) return p == project end,
    GetProjExtState = function(_, _, key)
      return values[key] and 1 or 0, values[key] or ''
    end,
    SetProjExtState = function(p, _, key, value)
      assert(p == project, 'wrong project'); values[key] = value
      writes[#writes + 1] = key
    end,
  },
}, { __index = _G })
local api = assert(load(functions .. '\nreturn {load = load_state_from_project, save = save_state_to_project}', '@xml_state', 't', env))()
api.load(); api.save()
assert(#writes == 0, 'opening/closing an unchanged empty project wrote ' .. #writes .. ' keys')
env.state.fields.episodio = 'Nome manuale'
api.save(); assert(#writes > 0 and values.f_episodio == 'Nome manuale', 'manual changes not saved')
local n = #writes
api.save(); assert(#writes == n, 'unchanged second save wrote project state')
api.load(); api.save(); assert(#writes == n, 'reopening saved state wrote project state')
values.f_episodio = 'Episodio'
api.load(); api.save()
assert(values.f_episodio == '', 'legacy automatic field not normalized')

assert(source:find('exported_snapshot', 1, true), 'missing exported_snapshot tracking')
assert(source:find('✓ XML esportato', 1, true), 'missing exported button label')
assert(source:find('already_exported and "neutral" or "save"', 1, true), 'export button style not toggled')
local header_pos = assert(source:find('-- Info tecnica letta in automatico', 1, true), 'missing tech info block')
local bar_pos = assert(source:find('-- Barra profili locali', 1, true), 'missing profile bar block')
assert(header_pos < bar_pos, 'tech info still inside profile bar')
assert(source:find('pill_x', 1, true), 'missing header pill positioning for tech info')

print('TUTTI OK')
